class_name TestPlayer
extends CharacterBody3D
## Jogador de teste para andar pelo terreno. As teclas são ações do InputMap (GameSettings):
## andar, correr, pular, ligar o voo (sem colisão), no voo subir e descer, e voltar ao início.
## Montado (ride), quem move o jogador é a montaria, e as teclas dele ficam paradas.

signal teleported

## Degrau mais alto que o jogador sobe só andando, em metros: pedrinhas, quinas do relevo, a
## borda de uma fundação baixa. Mais alto que isso é parede, e precisa pular.
const STEP_HEIGHT := 0.5
## Até onde à frente o degrau é procurado, para não parar nem um quadro antes de subir.
const STEP_PROBE := 0.1

var params: TerrainParams
## Terreno do mundo. Nulo na cena de teste do desenvolvedor (dev_teste.tscn), onde o chão é
## um plano só de física: aí o jogador começa com place_at().
var manager: ChunkManager
var rig: OrbitCamera
var flying := false
var mount: Node3D = null
## Corpo animado (models/jogador.glb); ele lê o estado daqui e escolhe a animação.
@onready var body: PlayerBody = $Body

var _spawn := Vector3.ZERO
var _waiting_ground := true


func place_at_spawn() -> void:
	var point := manager.world.find_spawn()
	_spawn = Vector3(point.x, 0.0, point.y)
	global_position = _spawn + Vector3.UP * 60.0
	velocity = Vector3.ZERO
	_waiting_ground = true


## Início num ponto fixo, sem terreno (manager nulo): o chão é o da física.
func place_at(point: Vector3) -> void:
	_spawn = point
	global_position = point + Vector3.UP
	velocity = Vector3.ZERO
	_waiting_ground = false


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


func save_state() -> Dictionary:
	return {"position": global_position, "yaw": rotation.y, "flying": flying}


## Volta para onde estava. Chamar depois de `place_at_spawn`, que define o ponto de início.
func load_state(data: Dictionary) -> void:
	global_position = data.position
	rotation.y = data.yaw
	flying = data.flying
	velocity = Vector3.ZERO
	# Fica na altura salva (pode ser em cima de uma construção) até o chão carregar.
	_waiting_ground = false
	reset_physics_interpolation()


## Sobe na montaria, ou desce com null. Montado ele não colide: segue a montaria.
func ride(new_mount: Node3D) -> void:
	mount = new_mount
	flying = false
	velocity = Vector3.ZERO
	$CollisionShape3D.disabled = mount != null


## Em primeira pessoa o corpo some da câmera, mas continua fazendo sombra no chão.
func show_body(on: bool) -> void:
	body.set_shadow_only(not on)


## Direção do movimento no plano, com Y do mapa sendo o Z do mundo.
func heading() -> Vector2:
	return Vector2(-sin(rotation.y), -cos(rotation.y))


func _unhandled_input(event: InputEvent) -> void:
	if mount != null:
		return
	if event.is_action_pressed("toggle_fly"):
		flying = not flying
		velocity = Vector3.ZERO
	elif event.is_action_pressed("respawn"):
		global_position = _spawn + Vector3.UP * 60.0
		velocity = Vector3.ZERO
		_waiting_ground = true


func _physics_process(delta: float) -> void:
	if mount != null:
		return
	var input := Vector2(
		Input.get_axis("move_left", "move_right"), Input.get_axis("move_forward", "move_back"))
	var direction := Vector3(input.x, 0.0, input.y).limit_length().rotated(Vector3.UP, rig.yaw)
	var sprint := params.f("sprint_mult") if Input.is_action_pressed("sprint") else 1.0
	collision_mask = 0 if flying else 1
	if flying:
		_fly(direction, sprint)
	else:
		_walk(direction, sprint, delta)
	if params.i("camera_mode") == OrbitCamera.Mode.FIRST_PERSON:
		# O corpo olha para onde a câmera olha, parado ou andando de lado.
		rotation.y = rig.yaw
	elif direction.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), minf(delta * 12.0, 1.0))


func _fly(direction: Vector3, sprint: float) -> void:
	var climb := Input.get_axis("descend", "jump")
	velocity = (direction + Vector3.UP * climb) * params.f("fly_speed") * sprint
	move_and_slide()


func _walk(direction: Vector3, sprint: float, delta: float) -> void:
	# Sem terreno (manager nulo) o chão é só o da física, sem chunks para esperar nem mar.
	var sea := -INF
	# Num túnel abaixo do nível do mar não há mar: não boia.
	var underground := false
	if manager != null:
		var x := global_position.x
		var z := global_position.z
		# Sem colisão embaixo, espera o chunk carregar em vez de cair para sempre.
		if not manager.ground_ready(x, z):
			_waiting_ground = true
			velocity = Vector3.ZERO
			return
		var ground := manager.height_at(x, z)
		# Nas colunas esculpidas pode haver túnel embaixo da superfície mais alta.
		var buried := global_position.y < ground - 0.5 and not manager.sculpt.is_sculpted(x, z)
		if _waiting_ground or buried:
			# Também cobre o caso do terreno ser regerado por cima do jogador.
			_waiting_ground = false
			global_position.y = ground + 1.5
			velocity.y = 0.0
		underground = manager.sculpt.is_sculpted(x, z) and global_position.y < ground - 0.5
		sea = manager.world.sea_level
	var speed := params.f("walk_speed") * sprint
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if global_position.y < sea - 0.8 and not underground:
		# Boia no mar.
		velocity.y = move_toward(velocity.y, 3.0, params.f("gravity") * delta)
	elif is_on_floor():
		velocity.y = params.f("jump_force") if Input.is_action_pressed("jump") else 0.0
		if velocity.y == 0.0:
			step_up(Vector3(velocity.x, 0.0, velocity.z) * delta)
	else:
		velocity.y -= params.f("gravity") * delta
	move_and_slide()


## Se o passo no plano (`motion`) bate numa quina baixa, ergue o jogador por cima dela antes do
## move_and_slide, e o encaixe no chão (floor_snap_length) desce ele em cima do degrau. Sozinho
## o CharacterBody3D para em qualquer quina mais inclinada que floor_max_angle, por menor que
## seja: na cápsula, uma borda de 40 cm já bate como parede.
func step_up(motion: Vector3) -> void:
	if not is_on_floor() or motion.length_squared() < 0.000001:
		return
	var probe := motion.normalized() * maxf(motion.length(), STEP_PROBE)
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, probe, hit) \
			or hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return
	var lift := Vector3.UP * STEP_HEIGHT
	# Teto em cima, ou ainda bloqueado lá no alto (parede de verdade): fica onde está.
	if test_move(global_transform, lift) or test_move(global_transform.translated(lift), probe):
		return
	global_position += lift
