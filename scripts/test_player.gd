class_name TestPlayer
extends CharacterBody3D
## Jogador de teste para andar pelo terreno. WASD anda, Shift corre, Espaço pula,
## F liga o voo (sem colisão) e, no voo, Espaço sobe e Ctrl desce. R volta ao início.
## Montado (ride), quem move o jogador é a montaria, e as teclas dele ficam paradas.

signal teleported

var params: TerrainParams
var manager: ChunkManager
var rig: OrbitCamera
var flying := false
var mount: Node3D = null

var _spawn := Vector3.ZERO
var _waiting_ground := true


func place_at_spawn() -> void:
	var point := manager.world.find_spawn()
	_spawn = Vector3(point.x, 0.0, point.y)
	global_position = _spawn + Vector3.UP * 60.0
	velocity = Vector3.ZERO
	_waiting_ground = true


func teleport_to(point: Vector2) -> void:
	var world := manager.world
	var ground := maxf(world.base_height(point.x, point.y), world.sea_level)
	global_position = Vector3(point.x, ground + (30.0 if flying else 2.0), point.y)
	velocity = Vector3.ZERO
	_waiting_ground = not flying
	# Sem isso a interpolação da física desenharia o jogador deslizando até o ponto novo.
	reset_physics_interpolation()
	rig.snap()
	teleported.emit()


## Sobe na montaria, ou desce com null. Montado ele não colide: segue a montaria.
func ride(new_mount: Node3D) -> void:
	mount = new_mount
	flying = false
	velocity = Vector3.ZERO
	$CollisionShape3D.disabled = mount != null


## Direção do movimento no plano, com Y do mapa sendo o Z do mundo.
func heading() -> Vector2:
	return Vector2(-sin(rotation.y), -cos(rotation.y))


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo or mount != null:
		return
	match key.physical_keycode:
		KEY_F:
			flying = not flying
			velocity = Vector3.ZERO
		KEY_R:
			global_position = _spawn + Vector3.UP * 60.0
			velocity = Vector3.ZERO
			_waiting_ground = true


func _physics_process(delta: float) -> void:
	if mount != null:
		return
	var input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var direction := Vector3(input.x, 0.0, input.y).limit_length().rotated(Vector3.UP, rig.yaw)
	var sprint := params.f("sprint_mult") if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	collision_mask = 0 if flying else 1
	if flying:
		_fly(direction, sprint)
	else:
		_walk(direction, sprint, delta)
	if direction.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), minf(delta * 12.0, 1.0))


func _fly(direction: Vector3, sprint: float) -> void:
	var climb := float(Input.is_physical_key_pressed(KEY_SPACE)) \
			- float(Input.is_physical_key_pressed(KEY_CTRL))
	velocity = (direction + Vector3.UP * climb) * params.f("fly_speed") * sprint
	move_and_slide()


func _walk(direction: Vector3, sprint: float, delta: float) -> void:
	var x := global_position.x
	var z := global_position.z
	# Sem colisão embaixo, espera o chunk carregar em vez de cair para sempre.
	if not manager.ground_ready(x, z):
		_waiting_ground = true
		velocity = Vector3.ZERO
		return
	var ground := manager.height_at(x, z)
	if _waiting_ground or global_position.y < ground - 0.5:
		# Também cobre o caso do terreno ser regerado por cima do jogador.
		_waiting_ground = false
		global_position.y = ground + 1.5
		velocity.y = 0.0
	var speed := params.f("walk_speed") * sprint
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	var sea := manager.world.sea_level
	if global_position.y < sea - 0.8:
		# Boia no mar.
		velocity.y = move_toward(velocity.y, 3.0, params.f("gravity") * delta)
	elif is_on_floor():
		velocity.y = params.f("jump_force") if Input.is_physical_key_pressed(KEY_SPACE) else 0.0
	else:
		velocity.y -= params.f("gravity") * delta
	move_and_slide()
