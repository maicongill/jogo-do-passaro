extends SceneTree
## Confere se o jogador passa por cima de relevos pequenos (borda, pedrinha, degrau baixo) e
## continua parando em parede alta, com a colisão de verdade:
## godot --headless --path . --script tests/test_movement.gd

const SPEED := 10.0

var _failures := 0
var _root := Node3D.new()


func _initialize() -> void:
	_run()


func _check(ok: bool, text: String) -> void:
	print(("ok    " if ok else "FALHA ") + text)
	if not ok:
		_failures += 1


func _run() -> void:
	root.add_child(_root)
	_add_box(Vector3(200, 2, 200), Vector3(0, -1, 0))
	# Uma raia por obstáculo, todas andando para -Z a partir de z = 0.
	_add_box(Vector3(2, 0.08, 1), Vector3(0, 0.04, -3))
	_add_sphere(0.35, Vector3(4, 0.0, -3))
	_add_box(Vector3(2, 0.4, 1), Vector3(8, 0.2, -3))
	_add_box(Vector3(2, 1.2, 1), Vector3(12, 0.6, -3))
	await _walk_lane(0.0, "borda de 8 cm", true)
	await _walk_lane(4.0, "pedrinha meio enterrada (35 cm de raio)", true)
	await _walk_lane(8.0, "degrau de 40 cm", true)
	await _walk_lane(12.0, "parede de 1,2 m", false)
	print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _add_box(size: Vector3, at: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	_add_body(box, at)


func _add_sphere(radius: float, at: Vector3) -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	_add_body(sphere, at)


func _add_body(shape: Shape3D, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = at
	_root.add_child(body)


## Anda dois segundos para -Z na raia `x` e confere se passou do obstáculo (em z = -3).
func _walk_lane(x: float, name: String, should_pass: bool) -> void:
	var player := TestPlayer.new()
	var capsule := CollisionShape3D.new()
	capsule.name = "CollisionShape3D"
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = 1.8
	capsule.shape = shape
	player.add_child(capsule)
	player.add_child(PlayerBodyTest.make_body())
	# Como em terrain_demo.tscn.
	player.floor_snap_length = 0.6
	player.position = Vector3(x, 0.95, 0)
	_root.add_child(player)
	# Sem chunks o jogador não anda sozinho: "montado", o _physics_process dele fica parado (e ele
	# continua colidindo), e o passo do andar é feito aqui.
	player.mount = _root
	for frame in 120:
		await physics_frame
		var delta := 1.0 / Engine.physics_ticks_per_second
		player.velocity.x = 0.0
		player.velocity.z = -SPEED
		player.velocity.y = 0.0 if player.is_on_floor() else player.velocity.y - 24.0 * delta
		player.step_up(Vector3(0, 0, -SPEED) * delta)
		player.move_and_slide()
	var passed := player.global_position.z < -4.5
	_check(passed == should_pass, "%s: %s (z = %.2f, y = %.2f)" % [name,
			"passa" if should_pass else "para", player.global_position.z, player.global_position.y])
	player.queue_free()
	await physics_frame
