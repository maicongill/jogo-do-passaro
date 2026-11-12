class_name QueroQuero
extends Node3D
## Quero-quero montável. Solto, ele passeia em volta de casa e para quando o jogador chega
## perto. Com E o jogador monta: WASD anda (direção da câmera), Shift corre e Espaço decola.
## No ar ele bate as asas: WASD voa, Espaço sobe, Ctrl desce e sem nada ele fica parado no ar.
## Subindo e parado no ar, também descendo sem sair do lugar, ele usa a animação `subindo`.
## As curvas são arcos: ele gira aos poucos e voa para onde está virado. Virando sem subir ele
## plana na curva; virando e subindo, a curva fica mais fechada e mais lenta.
## Q liga o modo planar: ele segue em frente descendo devagar, WASD vira, Espaço bate as asas
## para subir e Ctrl mergulha. No voo ele inclina o corpo para a subida, a descida e as curvas.
## Ao tocar o chão ele pousa. E de novo desce do pássaro, também no ar.
## O nó não usa física: o chão vem do ChunkManager.height_at, como o jogador.

enum State { IDLE, WALK, TAKE_OFF, FLY, CLIMB, GLIDE, LAND }

const MODEL := preload("res://models/quero_quero_anime.glb")
const SHADER := preload("res://shaders/quero_quero.gdshader")
## Animação de cada estado (nomes do glb).
const ANIMATIONS := {
	State.IDLE: "parado", State.WALK: "andando", State.TAKE_OFF: "decolando",
	State.FLY: "voando", State.CLIMB: "subindo", State.GLIDE: "planando",
	State.LAND: "pousando",
}
const LOOPED := ["parado", "andando", "voando", "subindo", "planando"]
## Transição de entrada em cada estado. Saindo de decolando ou pousando é 0: elas terminam
## exatamente na pose da próxima. Entre voando e subindo ela é curta (LEIAME).
const BLEND := {
	State.IDLE: 0.2, State.WALK: 0.2, State.TAKE_OFF: 0.2, State.FLY: 0.3, State.CLIMB: 0.2,
	State.GLIDE: 0.3, State.LAND: 0.3,
}
## Material de importação -> rampa do shaders/quero_quero.gdshader.
const RAMPS := {
	"QueroQuero_Branco": 0, "QueroQuero_Cinza": 1, "QueroQuero_Preto": 2, "QueroQuero_Oliva": 3,
	"QueroQuero_Bronze": 4, "QueroQuero_Vermelho": 5, "QueroQuero_Bico": 6,
	"QueroQuero_Pupila": 7,
}

## O modelo tem 1 m de altura; montável ele precisa ser bem maior que o jogador.
const MODEL_SCALE := 6.0
## `andando` avança 0,30 m/s na escala 1 (LEIAME). A animação acelera junto com o passo.
const ANIM_WALK_SPEED := 0.30
## Solto ele anda no ritmo da animação (1,8 m/s = 1×); montado, 2× andando e 4,4× correndo.
const WILD_WALK_SPEED := 1.8
const RIDE_WALK_SPEED := 3.6
const RIDE_RUN_SPEED := 8.0
const FLY_SPEED := 14.0
const FLY_FAST_SPEED := 26.0
const CLIMB_SPEED := 6.0
const DIVE_SPEED := 10.0
const GLIDE_SPEED := 18.0
const GLIDE_SINK := 1.5
## Subida automática logo depois de decolar, para ele não pousar de novo na hora.
const TAKE_OFF_CLIMB_TIME := 1.0
const GROUND_ACCEL := 8.0
## Freio ao decolar e pousar: chegando planando ele para em menos de um segundo.
const LAND_BRAKE := 30.0
const AIR_ACCEL := 3.0
const TURN_RATE := 6.0
## Giro máximo no ar, em rad/s: aberto planando, fechado batendo as asas para subir.
const AIR_TURN_RATE := 0.9
const CLIMB_TURN_RATE := 1.8
## Na curva fechada ele perde velocidade.
const CLIMB_TURN_SLOW := 0.5
## Diferença entre a direção pedida e a do bico a partir da qual ele está virando.
const TURN_ANGLE := deg_to_rad(20.0)
## Altura acima do chão em que ele começa a pousar.
const LAND_HEIGHT := 0.4
## No mar ele não pousa: fica no mínimo esta altura acima da água.
const SEA_CLEARANCE := 1.0
const MOUNT_DISTANCE := 7.0
## Solto, ele para de passear quando o jogador está a esta distância.
const CALM_DISTANCE := 12.0
const WANDER_RADIUS := 20.0
## Onde o jogador senta: acima do osso `corpo`.
const RIDER_LIFT := 2.0
const DISMOUNT_SIDE := 4.5
## No voo o corpo fica 0,35 m acima da origem (FLY_H do LEIAME): a inclinação gira em volta dele.
const BODY_HEIGHT := 0.35 * MODEL_SCALE
const MAX_PITCH := deg_to_rad(25.0)
const MAX_BANK := deg_to_rad(35.0)
## Inclinação lateral por velocidade de giro (rad por rad/s).
const BANK_PER_TURN := 0.5
## Abaixo desta velocidade no plano a subida e a descida não empinam tanto o corpo.
const PITCH_MIN_SPEED := 6.0
const TILT_SMOOTH := 3.0

var manager: ChunkManager
var player: TestPlayer
var rig: OrbitCamera
var state := State.IDLE

var _velocity := Vector3.ZERO
var _rider: TestPlayer = null
var _home := Vector3.ZERO
var _wander_target := Vector3.ZERO
var _wander_wait := 2.0
var _climb_time := 0.0
var _gliding := false
var _tilt := Node3D.new()
var _last_yaw := 0.0
var _rng := RandomNumberGenerator.new()
var _animation: AnimationPlayer
var _seat: BoneAttachment3D
var _prompt_box := PanelContainer.new()
var _prompt := Label.new()


func setup(chunk_manager: ChunkManager, test_player: TestPlayer, camera_rig: OrbitCamera) -> void:
	manager = chunk_manager
	player = test_player
	rig = camera_rig
	player.teleported.connect(_on_player_teleported)


func _ready() -> void:
	var model: Node3D = MODEL.instantiate()
	model.scale = Vector3.ONE * MODEL_SCALE
	model.position.y = -BODY_HEIGHT
	_tilt.position.y = BODY_HEIGHT
	add_child(_tilt)
	_tilt.add_child(model)
	_animation = model.find_child("AnimationPlayer") as AnimationPlayer
	assert(_animation != null, "quero_quero_anime.glb sem AnimationPlayer")
	for animation_name: String in ANIMATIONS.values():
		assert(_animation.has_animation(animation_name), "Falta a animação " + animation_name)
	for animation_name: String in LOOPED:
		_animation.get_animation(animation_name).loop_mode = Animation.LOOP_LINEAR
	_animation.animation_finished.connect(_on_animation_finished)
	_animation.play(ANIMATIONS[State.IDLE])
	var skeleton := model.find_child("Skeleton3D") as Skeleton3D
	assert(skeleton != null, "quero_quero_anime.glb sem Skeleton3D")
	_seat = BoneAttachment3D.new()
	_seat.bone_name = "corpo"
	skeleton.add_child(_seat)
	_apply_materials(model)
	_build_prompt()
	_home = global_position
	_wander_target = global_position


func _apply_materials(model: Node) -> void:
	var materials := {}
	for mesh_instance: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.mesh.surface_get_material(surface)
			assert(RAMPS.has(source.resource_name),
					"Material sem rampa no quero-quero: " + source.resource_name)
			if not materials.has(source.resource_name):
				var material := ShaderMaterial.new()
				material.shader = SHADER
				material.set_shader_parameter("ramp", RAMPS[source.resource_name])
				materials[source.resource_name] = material
			mesh_instance.set_surface_override_material(surface, materials[source.resource_name])


## Aviso de tecla no pé da tela, no mesmo estilo da legenda do menu.
func _build_prompt() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.1, 0.12, 0.15, 0.6)
	background.set_corner_radius_all(4)
	background.set_content_margin_all(8)
	_prompt_box.add_theme_stylebox_override("panel", background)
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_box.offset_top = -24
	_prompt_box.offset_bottom = -24
	_prompt.add_theme_font_size_override("font_size", 14)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_box.add_child(_prompt)
	_prompt_box.visible = false
	layer.add_child(_prompt_box)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_E:
			if _rider != null:
				_dismount()
			elif _can_mount():
				_mount()
			else:
				return
		KEY_SPACE:
			if _rider == null or state not in [State.IDLE, State.WALK]:
				return
			_set_state(State.TAKE_OFF)
		KEY_Q:
			if _rider == null or state not in [State.FLY, State.CLIMB, State.GLIDE]:
				return
			_gliding = not _gliding
		_:
			return
	get_viewport().set_input_as_handled()


func _can_mount() -> bool:
	return player.global_position.distance_to(_seat.global_position) < MOUNT_DISTANCE


func _mount() -> void:
	_rider = player
	player.ride(self)


func _dismount() -> void:
	var side := global_basis.x * DISMOUNT_SIDE
	_rider.global_position = _seat.global_position + side
	_rider.rotation = Vector3(0.0, rotation.y, 0.0)
	_rider.ride(null)
	_rider = null
	_gliding = false
	_home = global_position
	_wander_target = global_position
	_wander_wait = 3.0


## O menu teleporta o jogador: montado, o pássaro vai junto.
func _on_player_teleported() -> void:
	if _rider == null:
		return
	global_position = player.global_position
	reset_physics_interpolation()
	_velocity = Vector3.ZERO
	_set_state(State.IDLE)


func _physics_process(delta: float) -> void:
	if manager == null or not manager.ground_ready(global_position.x, global_position.z):
		return
	match state:
		State.IDLE, State.WALK:
			_walk(delta)
		State.TAKE_OFF, State.LAND:
			_velocity = _velocity.move_toward(Vector3.ZERO, LAND_BRAKE * delta)
			_move_on_ground(delta)
		State.FLY, State.CLIMB, State.GLIDE:
			_fly(delta)
	_update_tilt(delta)
	if _rider != null:
		# O jogador inclina junto com o pássaro.
		_rider.global_basis = _tilt.global_basis
		_rider.global_position = _seat.global_position + _tilt.global_basis.y * RIDER_LIFT
	_update_prompt()


## Direção do WASD no plano, girada pela câmera, como no TestPlayer.
func _ride_direction() -> Vector3:
	var input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	return Vector3(input.x, 0.0, input.y).limit_length().rotated(Vector3.UP, rig.yaw)


func _walk(delta: float) -> void:
	var wanted := Vector3.ZERO
	if _rider != null:
		var speed := RIDE_RUN_SPEED if Input.is_physical_key_pressed(KEY_SHIFT) else RIDE_WALK_SPEED
		wanted = _ride_direction() * speed
	else:
		wanted = _wander(delta)
	_velocity = _velocity.move_toward(wanted, GROUND_ACCEL * delta)
	_move_on_ground(delta)
	var speed := Vector2(_velocity.x, _velocity.z).length()
	if speed > 0.1:
		_face(_velocity, TURN_RATE * delta)
		_set_state(State.WALK)
		_animation.speed_scale = speed / (ANIM_WALK_SPEED * MODEL_SCALE)
	else:
		_set_state(State.IDLE)


## Anda no chão sem entrar no mar e sem passar para um chunk que ainda não carregou.
func _move_on_ground(delta: float) -> void:
	var next := global_position + Vector3(_velocity.x, 0.0, _velocity.z) * delta
	var blocked := not manager.ground_ready(next.x, next.z) \
			or manager.height_at(next.x, next.z) < manager.world.sea_level
	if blocked:
		_velocity = Vector3.ZERO
		next = global_position
	next.y = manager.height_at(next.x, next.z)
	global_position = next


## Passeio do pássaro solto: espera um pouco, anda até um ponto perto de casa e repete.
## Com o jogador perto ele fica parado, para dar tempo de montar.
func _wander(delta: float) -> Vector3:
	if player.global_position.distance_to(global_position) < CALM_DISTANCE:
		return Vector3.ZERO
	var to_target := _wander_target - global_position
	to_target.y = 0.0
	if to_target.length() > 0.5:
		return to_target.normalized() * WILD_WALK_SPEED
	_wander_wait -= delta
	if _wander_wait <= 0.0:
		_wander_wait = _rng.randf_range(2.0, 6.0)
		var angle := _rng.randf() * TAU
		var point := _home + Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(2.0, WANDER_RADIUS)
		if manager.ground_ready(point.x, point.z) \
				and manager.height_at(point.x, point.z) > manager.world.sea_level:
			_wander_target = point
	return Vector3.ZERO


func _fly(delta: float) -> void:
	var ground := manager.height_at(global_position.x, global_position.z)
	var sea := manager.world.sea_level
	var over_sea := ground < sea
	var floor_height := sea + SEA_CLEARANCE if over_sea else ground
	_climb_time -= delta
	var wanted := Vector3.ZERO
	var next_state := State.GLIDE
	var climbing := _climb_time > 0.0 or Input.is_physical_key_pressed(KEY_SPACE)
	var diving := Input.is_physical_key_pressed(KEY_CTRL)
	if _rider != null:
		var asked := _ride_direction()
		var forward := -global_basis.z
		var turning := asked != Vector3.ZERO and forward.angle_to(asked) > TURN_ANGLE
		var speed := 0.0
		if _gliding:
			# Planando ele nunca para: sem tecla segue para onde está virado.
			speed = GLIDE_SPEED
		elif asked != Vector3.ZERO:
			speed = FLY_FAST_SPEED if Input.is_physical_key_pressed(KEY_SHIFT) else FLY_SPEED
		var turn_rate := AIR_TURN_RATE
		if turning and climbing:
			turn_rate = CLIMB_TURN_RATE
			speed *= CLIMB_TURN_SLOW
		if asked != Vector3.ZERO:
			_turn_toward(asked, turn_rate * delta)
		wanted = -global_basis.z * speed
		if climbing:
			wanted.y = CLIMB_SPEED
		elif diving:
			wanted.y = -DIVE_SPEED
		elif _gliding or turning:
			wanted.y = -GLIDE_SINK
		# Subindo e parado no ar (sem WASD, mesmo descendo com Ctrl) ele usa a batida forte.
		var hovering := not _gliding and asked == Vector3.ZERO
		if climbing or hovering:
			next_state = State.CLIMB
		elif not (_gliding or turning):
			next_state = State.FLY
	elif over_sea:
		# Solto em cima do mar: volta batendo as asas para casa, que fica em terra.
		var to_home := _home - global_position
		to_home.y = 0.0
		wanted = to_home.normalized() * FLY_SPEED
		next_state = State.FLY
	else:
		wanted.y = -DIVE_SPEED * 0.5
	_velocity = _velocity.move_toward(wanted, AIR_ACCEL * FLY_SPEED * delta)
	var next := global_position + _velocity * delta
	next.y = maxf(next.y, floor_height)
	global_position = next
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	if _rider == null and flat.length() > 1.0:
		_turn_toward(flat, AIR_TURN_RATE * delta)
	if not over_sea and _velocity.y <= 0.0 and global_position.y - ground < LAND_HEIGHT:
		global_position.y = ground
		_velocity.y = 0.0
		_gliding = false
		_set_state(State.LAND)
	else:
		_set_state(next_state)


## No ar o corpo empina na subida, abaixa na descida e deita para dentro da curva. No chão,
## decolando e pousando ele volta reto, porque essas animações já mexem no corpo. O `subindo`
## já empina o corpo, então nele só entra a inclinação da curva.
func _update_tilt(delta: float) -> void:
	var pitch := 0.0
	var bank := 0.0
	if state in [State.FLY, State.CLIMB, State.GLIDE]:
		if state != State.CLIMB:
			var flat_speed := Vector2(_velocity.x, _velocity.z).length()
			pitch = clampf(atan2(_velocity.y, maxf(flat_speed, PITCH_MIN_SPEED)), -MAX_PITCH, MAX_PITCH)
		var turn_rate := angle_difference(_last_yaw, rotation.y) / delta
		bank = clampf(turn_rate * BANK_PER_TURN, -MAX_BANK, MAX_BANK)
	_last_yaw = rotation.y
	var weight := minf(TILT_SMOOTH * delta, 1.0)
	_tilt.rotation.x = lerpf(_tilt.rotation.x, pitch, weight)
	_tilt.rotation.z = lerpf(_tilt.rotation.z, bank, weight)


## Gira o bico para a direção sem passar de `max_step` radianos.
func _turn_toward(direction: Vector3, max_step: float) -> void:
	var target := atan2(-direction.x, -direction.z)
	rotation.y += clampf(angle_difference(rotation.y, target), -max_step, max_step)


func _face(direction: Vector3, weight: float) -> void:
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), minf(weight, 1.0))


func _set_state(next: State) -> void:
	if next == state:
		return
	var blend: float = BLEND[next]
	if state in [State.TAKE_OFF, State.LAND]:
		blend = 0.0
	elif state == State.CLIMB and next == State.FLY:
		blend = BLEND[State.CLIMB]
	state = next
	if state != State.WALK:
		_animation.speed_scale = 1.0
	_animation.play(ANIMATIONS[state], blend)


func _on_animation_finished(animation_name: StringName) -> void:
	match animation_name:
		ANIMATIONS[State.TAKE_OFF]:
			_climb_time = TAKE_OFF_CLIMB_TIME
			_velocity.y = CLIMB_SPEED
			_set_state(State.FLY)
		ANIMATIONS[State.LAND]:
			_set_state(State.IDLE)


func _update_prompt() -> void:
	var text := ""
	if _rider != null:
		match state:
			State.IDLE, State.WALK:
				text = "Espaço  decolar      Shift  correr      E  descer"
			State.FLY, State.CLIMB, State.GLIDE:
				if _gliding:
					text = "WASD  virar      Espaço  bater as asas      Ctrl  mergulhar      Q  parar de planar      E  saltar"
				else:
					text = "Espaço  subir      Ctrl  descer      Shift  voar rápido      Q  planar      E  saltar"
			State.TAKE_OFF, State.LAND:
				text = "E  descer"
	elif _can_mount():
		text = "E  montar no quero-quero"
	_prompt.text = text
	_prompt_box.visible = not text.is_empty()
