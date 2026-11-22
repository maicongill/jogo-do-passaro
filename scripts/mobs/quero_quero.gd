class_name QueroQuero
extends Node3D
## Quero-quero montável. Solto, ele passeia em volta de casa e para quando o jogador chega
## perto. Com E o jogador monta: WASD anda (direção da câmera), Shift corre e Espaço decola.
## No ar ele bate as asas: WASD voa, Espaço sobe, Ctrl desce e sem nada ele fica parado no ar.
## A velocidade cresce e cai aos poucos, até um máximo.
## Subindo e parado no ar, também descendo sem sair do lugar, ele usa a animação `subindo`.
## As curvas são arcos: ele gira aos poucos e voa para onde está virado. Virando sem subir ele
## plana na curva; virando e subindo, a curva fica mais fechada e mais lenta.
## Q liga o modo planar, com sustentação simulada: sem bater as asas, a velocidade vira altura e
## a altura vira velocidade. Espaço empina (sobe e perde velocidade), Ctrl abaixa o bico (desce e
## ganha velocidade) e WASD vira. Lento demais ele perde a sustentação e o bico cai até ganhar
## velocidade de novo. No voo ele inclina o corpo para a subida, a descida e as curvas.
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
## exatamente na pose da próxima (LEIAME): decolando emenda em subindo e pousando em parado.
const BLEND := {
	State.IDLE: 0.2, State.WALK: 0.2, State.TAKE_OFF: 0.2, State.FLY: 0.3, State.CLIMB: 0.3,
	State.GLIDE: 0.3, State.LAND: 0.3,
}
## Material de importação -> rampa do shaders/quero_quero.gdshader.
const RAMPS := {
	"QueroQuero_Branco": 0, "QueroQuero_Cinza": 1, "QueroQuero_Preto": 2, "QueroQuero_Oliva": 3,
	"QueroQuero_Bronze": 4, "QueroQuero_Vermelho": 5, "QueroQuero_Bico": 6,
	"QueroQuero_Pupila": 7,
}

## Os números ajustáveis ficam no menu, na aba Quero-quero (TerrainParams, chaves "qq_*"), e
## são lidos a cada frame. Aqui ficam só os que vêm do modelo e das animações.
## `andando` avança 0,30 m/s na escala 1 (LEIAME). A animação acelera junto com o passo.
const ANIM_WALK_SPEED := 0.30
## No voo o corpo fica 0,35 m acima da origem, na escala 1 (FLY_H do LEIAME): a inclinação gira
## em volta dele.
const FLY_H := 0.35
## Solto ele volta para terra com esta aceleração (vezes a velocidade de voo).
const AIR_ACCEL := 3.0
## Altura acima do chão em que ele começa a pousar.
const LAND_HEIGHT := 0.4
## No mar ele não pousa: fica no mínimo esta altura acima da água.
const SEA_CLEARANCE := 1.0
## Abaixo desta velocidade no plano a subida e a descida não empinam tanto o corpo.
const PITCH_MIN_SPEED := 6.0

var manager: ChunkManager
var player: TestPlayer
var rig: OrbitCamera
var params: TerrainParams
var state := State.IDLE

var _velocity := Vector3.ZERO
var _rider: TestPlayer = null
var _home := Vector3.ZERO
var _wander_target := Vector3.ZERO
var _wander_wait := 2.0
var _climb_time := 0.0
var _gliding := false
## Velocidade de voo para a frente, ao longo do bico.
var _air_speed := 0.0
## Batendo as asas: velocidade vertical. Planando: ângulo da trajetória.
var _vertical_speed := 0.0
var _glide_pitch := 0.0
var _tilt := Node3D.new()
var _last_yaw := 0.0
var _rng := RandomNumberGenerator.new()
var _animation: AnimationPlayer
var _model: Node3D
var _seat: BoneAttachment3D
var _prompt_box := PanelContainer.new()
var _prompt := Label.new()


func setup(chunk_manager: ChunkManager, test_player: TestPlayer, camera_rig: OrbitCamera,
		terrain_params: TerrainParams) -> void:
	manager = chunk_manager
	player = test_player
	rig = camera_rig
	params = terrain_params
	player.teleported.connect(_on_player_teleported)
	params.changed.connect(_on_param_changed)


func _value(key: String) -> float:
	return params.f(key)


## Ângulos e giros ficam em graus no menu.
func _angle(key: String) -> float:
	return deg_to_rad(params.f(key))


func _ready() -> void:
	var model: Node3D = MODEL.instantiate()
	_model = model
	add_child(_tilt)
	_tilt.add_child(model)
	_apply_scale()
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


## O tamanho muda na hora pelo menu: o modelo cresce e o eixo da inclinação acompanha o corpo.
func _apply_scale() -> void:
	var size := _value("qq_scale")
	_model.scale = Vector3.ONE * size
	_model.position.y = -FLY_H * size
	_tilt.position.y = FLY_H * size


func _on_param_changed(key: String, _scope: int) -> void:
	if key == "qq_scale":
		_apply_scale()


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
	# Acima da hotbar (scripts/ui/hotbar.gd), que ocupa o pé da tela.
	_prompt_box.offset_top = -120
	_prompt_box.offset_bottom = -120
	_prompt.add_theme_font_size_override("font_size", 14)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_box.add_child(_prompt)
	_prompt_box.visible = false
	layer.add_child(_prompt_box)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("mount"):
		if _rider != null:
			_dismount()
		elif _can_mount():
			_mount()
		else:
			return
	elif event.is_action_pressed("jump"):
		if _rider == null or state not in [State.IDLE, State.WALK]:
			return
		_set_state(State.TAKE_OFF)
	elif event.is_action_pressed("glide"):
		if _rider == null or state not in [State.FLY, State.CLIMB, State.GLIDE]:
			return
		_set_gliding(not _gliding)
	else:
		return
	get_viewport().set_input_as_handled()


func _can_mount() -> bool:
	return player.global_position.distance_to(_seat.global_position) < _value("qq_mount_distance")


func _mount() -> void:
	_rider = player
	player.ride(self)


func _dismount() -> void:
	var side := global_basis.x * _value("qq_dismount_side")
	_rider.global_position = _seat.global_position + side
	_rider.rotation = Vector3(0.0, rotation.y, 0.0)
	_rider.ride(null)
	_rider = null
	_gliding = false
	_home = global_position
	_wander_target = global_position
	_wander_wait = 3.0


## Para o save do mundo (WorldSession). Voando, o pássaro volta pousado no chão embaixo de onde
## estava.
func save_state() -> Dictionary:
	return {"position": global_position, "yaw": rotation.y, "ridden": _rider != null}


## Chamar depois de entrar na árvore (o assento vem do `_ready`).
func load_state(data: Dictionary) -> void:
	global_position = data.position
	rotation.y = data.yaw
	_velocity = Vector3.ZERO
	_air_speed = 0.0
	_vertical_speed = 0.0
	_gliding = false
	_set_state(State.IDLE)
	_home = global_position
	_wander_target = global_position
	reset_physics_interpolation()
	if data.ridden:
		_mount()


## O menu teleporta o jogador: montado, o pássaro vai junto.
func _on_player_teleported() -> void:
	if _rider == null:
		return
	global_position = player.global_position
	reset_physics_interpolation()
	_velocity = Vector3.ZERO
	_air_speed = 0.0
	_vertical_speed = 0.0
	_gliding = false
	_set_state(State.IDLE)


func _physics_process(delta: float) -> void:
	if manager == null or not manager.ground_ready(global_position.x, global_position.z):
		return
	match state:
		State.IDLE, State.WALK:
			_walk(delta)
		State.TAKE_OFF, State.LAND:
			_velocity = _velocity.move_toward(Vector3.ZERO, _value("qq_land_brake") * delta)
			_move_on_ground(delta)
		State.FLY, State.CLIMB, State.GLIDE:
			_fly(delta)
	_update_tilt(delta)
	if _rider != null:
		# O jogador inclina junto com o pássaro.
		_rider.global_basis = _tilt.global_basis
		_rider.global_position = _seat.global_position + _tilt.global_basis.y * _value("qq_rider_lift")
	_update_prompt()


## Direção do WASD no plano, girada pela câmera, como no TestPlayer.
func _ride_direction() -> Vector3:
	var input := Vector2(
		Input.get_axis("move_left", "move_right"), Input.get_axis("move_forward", "move_back"))
	return Vector3(input.x, 0.0, input.y).limit_length().rotated(Vector3.UP, rig.yaw)


func _walk(delta: float) -> void:
	var wanted := Vector3.ZERO
	if _rider != null:
		var speed := _value("qq_run") if Input.is_action_pressed("sprint") else _value("qq_walk")
		wanted = _ride_direction() * speed
	else:
		wanted = _wander(delta)
	_velocity = _velocity.move_toward(wanted, _value("qq_ground_accel") * delta)
	_move_on_ground(delta)
	var speed := Vector2(_velocity.x, _velocity.z).length()
	if speed > 0.1:
		_face(_velocity, _value("qq_ground_turn") * delta)
		_set_state(State.WALK)
		_animation.speed_scale = speed / (ANIM_WALK_SPEED * _value("qq_scale"))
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
	if player.global_position.distance_to(global_position) < _value("qq_calm_distance"):
		return Vector3.ZERO
	var to_target := _wander_target - global_position
	to_target.y = 0.0
	if to_target.length() > 0.5:
		return to_target.normalized() * _value("qq_wild_walk")
	_wander_wait -= delta
	if _wander_wait <= 0.0:
		_wander_wait = _rng.randf_range(2.0, 6.0)
		var angle := _rng.randf() * TAU
		var point := _home + Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(2.0, _value("qq_wander_radius"))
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
	var next_state := State.GLIDE
	var climbing := _climb_time > 0.0 or Input.is_action_pressed("jump")
	var diving := Input.is_action_pressed("descend")
	if _rider != null:
		next_state = _glide(delta) if _gliding else _flap(delta, climbing, diving)
	else:
		var wanted := Vector3.ZERO
		if over_sea:
			# Solto em cima do mar: volta batendo as asas para casa, que fica em terra.
			var to_home := _home - global_position
			to_home.y = 0.0
			wanted = to_home.normalized() * _value("qq_fly")
			next_state = State.FLY
		else:
			wanted.y = -_value("qq_dive") * 0.5
		_velocity = _velocity.move_toward(wanted, AIR_ACCEL * _value("qq_fly") * delta)
	var next := global_position + _velocity * delta
	if next.y < floor_height and _gliding:
		# Rente ao mar o planeio não desce mais: sem isso ele ganharia velocidade sem fim.
		_glide_pitch = maxf(_glide_pitch, 0.0)
	next.y = maxf(next.y, floor_height)
	global_position = next
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	if _rider == null and flat.length() > 1.0:
		_turn_toward(flat, _angle("qq_air_turn") * delta)
	if not over_sea and _velocity.y <= 0.0 and global_position.y - ground < LAND_HEIGHT:
		global_position.y = ground
		_velocity.y = 0.0
		_gliding = false
		_air_speed = 0.0
		_vertical_speed = 0.0
		_set_state(State.LAND)
	else:
		_set_state(next_state)


## Voo batendo as asas: a velocidade para a frente e a vertical mudam aos poucos. Devolve o
## estado da animação.
func _flap(delta: float, climbing: bool, diving: bool) -> State:
	var asked := _ride_direction()
	var turning := asked != Vector3.ZERO and (-global_basis.z).angle_to(asked) > _angle("qq_turn_angle")
	var target := 0.0
	if asked != Vector3.ZERO:
		target = _value("qq_fly_fast") if Input.is_action_pressed("sprint") else _value("qq_fly")
	var turn_rate := _angle("qq_air_turn")
	if turning and climbing:
		turn_rate = _angle("qq_climb_turn")
		target *= _value("qq_climb_turn_slow")
	if asked != Vector3.ZERO:
		_turn_toward(asked, turn_rate * delta)
	var accel := _value("qq_flap_accel") if target > _air_speed else _value("qq_flap_brake")
	_air_speed = minf(move_toward(_air_speed, target, accel * delta), _value("qq_max_speed"))
	var vertical_target := 0.0
	if climbing:
		vertical_target = _value("qq_climb")
	elif diving:
		vertical_target = -_value("qq_dive")
	elif turning:
		vertical_target = -_value("qq_turn_sink")
	_vertical_speed = move_toward(_vertical_speed, vertical_target, _value("qq_vertical_accel") * delta)
	_velocity = -global_basis.z * _air_speed + Vector3.UP * _vertical_speed
	# Devagar, subindo ou parado no ar (sem WASD, mesmo descendo com Ctrl), ele usa a batida
	# forte. Rápido ele sobe batendo as asas normalmente.
	if (climbing or asked == Vector3.ZERO) and _air_speed < _value("qq_climb_anim_speed"):
		return State.CLIMB
	return State.GLIDE if turning else State.FLY


## Planeio com sustentação: o bico define o ângulo da trajetória e a gravidade troca altura por
## velocidade ao longo dela, com arrasto. Lento demais, o bico cai sozinho (estol).
func _glide(delta: float) -> State:
	var pitch_target := _angle("qq_glide_trim")
	if _stalled():
		pitch_target = _angle("qq_stall_pitch")
	elif Input.is_action_pressed("jump"):
		pitch_target = _angle("qq_glide_up")
	elif Input.is_action_pressed("descend"):
		pitch_target = _angle("qq_glide_down")
	_glide_pitch = move_toward(_glide_pitch, pitch_target, _angle("qq_glide_pitch_rate") * delta)
	var along := -_value("qq_gravity") * sin(_glide_pitch) - _value("qq_drag") * _air_speed * _air_speed
	_air_speed = clampf(_air_speed + along * delta, 0.0, _value("qq_max_speed"))
	var asked := _ride_direction()
	if asked != Vector3.ZERO:
		_turn_toward(asked, _angle("qq_air_turn") * delta)
	_velocity = (-global_basis.z * cos(_glide_pitch) + Vector3.UP * sin(_glide_pitch)) * _air_speed
	return State.GLIDE


func _stalled() -> bool:
	return _gliding and _air_speed < _value("qq_stall_speed")


## Troca entre bater as asas e planar mantendo o movimento que ele já tem.
func _set_gliding(on: bool) -> void:
	_gliding = on
	var flat_speed := Vector2(_velocity.x, _velocity.z).length()
	if on:
		_air_speed = _velocity.length()
		_glide_pitch = atan2(_velocity.y, flat_speed)
	else:
		_air_speed = flat_speed
		_vertical_speed = _velocity.y


## No ar o corpo empina na subida, abaixa na descida e deita para dentro da curva. No chão,
## decolando e pousando ele volta reto, porque essas animações já mexem no corpo. O `subindo`
## já empina o corpo, então nele só entra a inclinação da curva.
func _update_tilt(delta: float) -> void:
	var pitch := 0.0
	var bank := 0.0
	if state in [State.FLY, State.CLIMB, State.GLIDE]:
		if state != State.CLIMB:
			var flat_speed := Vector2(_velocity.x, _velocity.z).length()
			pitch = clampf(atan2(_velocity.y, maxf(flat_speed, PITCH_MIN_SPEED)), -_angle("qq_max_pitch"), _angle("qq_max_pitch"))
		var turn_rate := angle_difference(_last_yaw, rotation.y) / delta
		bank = clampf(turn_rate * _value("qq_bank_per_turn"), -_angle("qq_max_bank"), _angle("qq_max_bank"))
	_last_yaw = rotation.y
	var weight := minf(_value("qq_tilt_smooth") * delta, 1.0)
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
	state = next
	if state != State.WALK:
		_animation.speed_scale = 1.0
	_animation.play(ANIMATIONS[state], blend)


func _on_animation_finished(animation_name: StringName) -> void:
	match animation_name:
		ANIMATIONS[State.TAKE_OFF]:
			_climb_time = _value("qq_takeoff_climb")
			_velocity.y = _value("qq_climb")
			_air_speed = 0.0
			_vertical_speed = _value("qq_climb")
			_set_state(State.CLIMB)
		ANIMATIONS[State.LAND]:
			_set_state(State.IDLE)


func _update_prompt() -> void:
	var text := ""
	if _rider != null:
		match state:
			State.IDLE, State.WALK:
				text = "%s  decolar      %s  correr      %s  descer" % [
						_key("jump"), _key("sprint"), _key("mount")]
			State.FLY, State.CLIMB, State.GLIDE:
				if _gliding:
					text = "%s  virar      %s  empinar      %s  mergulhar      %s  bater as asas      %s  saltar" % [
							GameSettings.move_keys_name(), _key("jump"), _key("descend"), _key("glide"),
							_key("mount")]
				else:
					text = "%s  subir      %s  descer      %s  voar rápido      %s  planar      %s  saltar" % [
							_key("jump"), _key("descend"), _key("sprint"), _key("glide"), _key("mount")]
				text += "\n%d km/h   %+.1f m/s na vertical" % [roundi(_velocity.length() * 3.6), _velocity.y]
				if _stalled():
					text += "   SEM SUSTENTAÇÃO: o bico cai até ganhar velocidade"
			State.TAKE_OFF, State.LAND:
				text = "%s  descer" % _key("mount")
	elif _can_mount():
		text = "%s  montar no quero-quero" % _key("mount")
	_prompt.text = text
	# Sem sustentação o aviso fica laranja, para chamar atenção.
	_prompt.add_theme_color_override("font_color",
			Color(1.0, 0.68, 0.35) if _stalled() else Color(1.0, 1.0, 1.0))
	_prompt_box.visible = not text.is_empty()


## Nome da tecla da ação, que o jogador pode ter trocado no menu de pausa.
func _key(action: String) -> String:
	return GameSettings.key_name(action)
