class_name PlayerBodyTest
extends SceneTree
## Confere se o corpo do jogador escolhe a animação certa pelo estado do TestPlayer (parado,
## andando, correndo, pulo, queda, aterrissagem) e se o golpe toca por cima:
## godot --headless --path . --script tests/test_player_body.gd

const MODEL := preload("res://models/jogador.glb")

var _failures := 0
var _root := Node3D.new()
var _player: TestPlayer
var _speed := 0.0


## O corpo como em terrain_demo.tscn: o glb com o script PlayerBody, nos pés da cápsula.
static func make_body() -> Node3D:
	var body := MODEL.instantiate()
	body.set_script(PlayerBody)
	body.name = "Body"
	body.position.y = -0.9
	return body


func _initialize() -> void:
	_run()


func _check(ok: bool, text: String) -> void:
	print(("ok    " if ok else "FALHA ") + text)
	if not ok:
		_failures += 1


func _run() -> void:
	root.add_child(_root)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(400, 2, 400)
	floor_body.add_child(floor_shape)
	floor_body.position.y = -1.0
	_root.add_child(floor_body)
	_player = TestPlayer.new()
	var capsule := CollisionShape3D.new()
	capsule.name = "CollisionShape3D"
	capsule.shape = CapsuleShape3D.new()
	capsule.shape.radius = 0.45
	capsule.shape.height = 1.8
	_player.add_child(capsule)
	_player.add_child(make_body())
	_player.floor_snap_length = 0.6
	_player.position = Vector3(0, 0.95, 0)
	# Sem chunks o _physics_process do jogador não roda; o passo é feito aqui, como no
	# test_movement, e o corpo lê o resultado. Montado até o _ready, que religa a física.
	_player.mount = _root
	_root.add_child(_player)
	await process_frame
	_player.set_physics_process(false)
	_player.mount = null
	var body := _player.body
	var tree := body.get_node("AnimationTree") as AnimationTree
	var skeleton := body.find_child("Skeleton3D") as Skeleton3D
	_check(skeleton != null, "glb com Skeleton3D")

	await _steps(30)
	_check(_state(body) == "parado", "parado no chão (%s)" % _state(body))

	_speed = 1.2
	await _steps(20)
	_check(_state(body) == "andar", "andando a 1,2 m/s (%s)" % _state(body))
	var rate: float = tree.get("parameters/ritmo_andar/scale")
	_check(absf(rate - 1.2 / PlayerBody.WALK_SPEED) < 0.01, "ritmo do andar acompanha a velocidade (%.2f)" % rate)
	var thigh := skeleton.find_bone("LeftUpLeg")
	var before := skeleton.get_bone_pose_rotation(thigh)
	await _steps(8)
	var moved := skeleton.get_bone_pose_rotation(thigh).angle_to(before)
	_check(moved > 0.05, "a coxa se move no andar (%.1f°)" % rad_to_deg(moved))

	_speed = 10.0
	await _steps(20)
	_check(_state(body) == "correr", "correndo a 10 m/s (%s)" % _state(body))
	rate = tree.get("parameters/ritmo_correr/scale")
	_check(is_equal_approx(rate, PlayerBody.MAX_RATE), "ritmo da corrida no limite (%.2f)" % rate)

	_player.velocity.y = 9.0
	await _steps(2)
	_check(_state(body) == "pular_correndo", "correndo, decola com a passada no ar (%s)" % _state(body))
	var landed_running := false
	for i in 90:
		await _steps(1)
		if _state(body) == "aterrissar_correndo":
			landed_running = true
			break
	_check(landed_running, "correndo, aterrissa sem parar (%s)" % _state(body))
	await _steps(30)
	_check(_state(body) == "correr", "volta a correr depois de aterrissar (%s)" % _state(body))

	_speed = 0.0
	await _steps(10)
	_player.velocity.y = 9.0
	await _steps(2)
	_check(_state(body) == "pular", "decola com pular (%s)" % _state(body))
	await _steps(30)
	_check(_state(body) == "no_ar", "no ar depois da decolagem (%s)" % _state(body))
	var landed := false
	for i in 90:
		await _steps(1)
		if _state(body) == "aterrissar":
			landed = true
			break
	_check(landed, "aterrissa ao tocar o chão (%s)" % _state(body))
	await _steps(40)
	_check(_state(body) == "parado", "volta ao parado depois de aterrissar (%s)" % _state(body))

	var chest := skeleton.find_bone("Spine2")
	var leg := skeleton.find_bone("LeftLeg")
	var chest_before := skeleton.get_bone_pose_rotation(chest)
	var leg_before := skeleton.get_bone_pose_rotation(leg)
	body.strike()
	await _steps(4)
	_check(tree.get("parameters/golpe/active"), "golpe toca por cima")
	_check(skeleton.get_bone_pose_rotation(chest).angle_to(chest_before) > 0.05, "golpe gira o peito (Spine2)")
	_check(skeleton.get_bone_pose_rotation(leg).angle_to(leg_before) < 0.02, "golpe não mexe a perna")

	print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _state(body: PlayerBody) -> String:
	return body.get("_state")


## Passos da física com o jogador andando para -Z a `_speed`, com gravidade.
func _steps(count: int) -> void:
	for i in count:
		await physics_frame
		var delta := 1.0 / Engine.physics_ticks_per_second
		_player.velocity.x = 0.0
		_player.velocity.z = -_speed
		if not _player.is_on_floor() or _player.velocity.y > 0.0:
			_player.velocity.y -= 24.0 * delta
		else:
			_player.velocity.y = 0.0
		_player.move_and_slide()
