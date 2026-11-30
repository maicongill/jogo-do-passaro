class_name PlayerBody
extends Node3D
## Corpo animado do jogador (models/jogador.glb, animações do Mixamo montadas por
## fontes/jogador/jogador_mixamo.py).
## Fica dentro do TestPlayer e só lê o estado dele (velocidade, chão, voo, montaria) para escolher
## a animação; o movimento continua todo no TestPlayer. O golpe (`strike`) entra por cima do que
## as pernas estiverem fazendo, só no tronco e nos braços.

const SHADER := preload("res://shaders/jogador.gdshader")
## Animações que repetem. As outras tocam uma vez: pular passa para no_ar, aterrissar volta ao chão.
const LOOPS := ["parado", "andar", "correr"]
## Estes são um trecho curto da queda, que vai e volta enquanto o jogador estiver no ar.
const PINGPONG := ["no_ar", "no_ar_correndo"]
## O pulo tem duas versões: parado (sobe com os braços) e em movimento (passada no ar). A versão
## sai da velocidade na hora de decolar e de tocar o chão.
const STATES := ["parado", "andar", "correr", "pular", "no_ar", "aterrissar", "pular_correndo",
		"no_ar_correndo", "aterrissar_correndo"]
const MOVING_JUMP := "_correndo"
## Velocidade (m/s) em que cada ciclo foi animado: o pé de apoio não escorrega nela.
const WALK_SPEED := 1.31
const RUN_SPEED := 3.66
## Acima disto anda; acima de RUN_FROM corre.
const MOVE_FROM := 0.3
const RUN_FROM := 2.5
## O ritmo do ciclo acompanha a velocidade, até estes limites (mais que isso vira um borrão; o
## pé escorrega um pouco, mas a passada continua legível).
const MIN_RATE := 0.7
const MAX_RATE := 1.8
## Tempo no ar para contar como queda: menos que isso é só um degrau ou uma lombada.
const AIR_TIME := 0.18
const CROSSFADE := 0.12
## O golpe move a coluna e tudo o que sai dela (braços, mãos, cabeça). As pernas e o quadril ficam
## com a animação de baixo.
const STRIKE_ROOT := "Spine"
## O golpe do Mixamo tem 0,6 s (do machado no alto até o fim da descida): acelerado para caber no
## intervalo entre golpes (Harvester.SWING_TIME, 0,4 s). A lâmina desce aos ~0,2 s.
const STRIKE_RATE := 1.6

var _player: TestPlayer
var _tree := AnimationTree.new()
var _state := "parado"
var _air := 0.0
var _was_on_floor := true
## Segundos que faltam da animação de uma vez só (pular, aterrissar) em curso.
var _one_shot_left := 0.0


func _ready() -> void:
	_player = get_parent() as TestPlayer
	assert(_player != null, "PlayerBody precisa ser filho do TestPlayer")
	_apply_materials()
	var animations := find_child("AnimationPlayer") as AnimationPlayer
	assert(animations != null, "jogador.glb sem AnimationPlayer")
	for name: String in LOOPS:
		animations.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	for name: String in PINGPONG:
		animations.get_animation(name).loop_mode = Animation.LOOP_PINGPONG
	var skeleton := find_child("Skeleton3D") as Skeleton3D
	assert(skeleton != null, "jogador.glb sem Skeleton3D")
	_tree.name = "AnimationTree"
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(animations)
	_tree.tree_root = _build_tree(animations.get_animation("golpe"), _upper_body(skeleton))
	_tree.set("parameters/ritmo_golpe/scale", STRIKE_RATE)
	_tree.active = true


## Golpe da ferramenta (sinais do Harvester e do Builder).
func strike() -> void:
	_tree.set("parameters/golpe/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Em primeira pessoa o corpo some da câmera, mas continua fazendo sombra no chão.
func set_shadow_only(on: bool) -> void:
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _physics_process(delta: float) -> void:
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	var on_floor := _player.is_on_floor()
	_one_shot_left -= delta
	if _player.mount != null:
		_play("parado")
	elif _player.flying:
		_play("no_ar")
	elif not on_floor:
		_air += delta
		if _was_on_floor and _player.velocity.y > 0.5:
			_play("pular" + _jump_kind(speed))
			_air = AIR_TIME
		elif _state.begins_with("pular") and _one_shot_left > 0.0:
			pass
		elif _air >= AIR_TIME:
			_play("no_ar" + _jump_kind(speed))
	else:
		if _air >= AIR_TIME:
			_play("aterrissar" + _jump_kind(speed))
		_air = 0.0
		# A aterrissagem termina, a não ser que o jogador mude de parado para andando (ou o
		# contrário) no meio dela: aí o corpo segue o movimento.
		var landing := _state.begins_with("aterrissar") and _one_shot_left > 0.0 \
				and _state.ends_with(MOVING_JUMP) == (speed >= MOVE_FROM)
		if not landing:
			_locomotion(speed)
	_was_on_floor = on_floor


func _locomotion(speed: float) -> void:
	if speed < MOVE_FROM:
		_play("parado")
	elif speed < RUN_FROM:
		_play("andar")
		_tree.set("parameters/ritmo_andar/scale", clampf(speed / WALK_SPEED, MIN_RATE, MAX_RATE))
	else:
		_play("correr")
		_tree.set("parameters/ritmo_correr/scale", clampf(speed / RUN_SPEED, MIN_RATE, MAX_RATE))


## Sufixo da versão do pulo: em movimento ou parado.
func _jump_kind(speed: float) -> String:
	return MOVING_JUMP if speed >= MOVE_FROM else ""


func _play(state: String) -> void:
	if state == _state:
		return
	_state = state
	_tree.set("parameters/movimento/transition_request", state)
	if state.begins_with("pular") or state.begins_with("aterrissar"):
		var animations := _tree.get_node(_tree.anim_player) as AnimationPlayer
		_one_shot_left = animations.get_animation(state).length


## Nomes do STRIKE_ROOT e de todos os ossos abaixo dele.
func _upper_body(skeleton: Skeleton3D) -> Array[String]:
	var root := skeleton.find_bone(STRIKE_ROOT)
	assert(root != -1, "jogador.glb sem o osso %s" % STRIKE_ROOT)
	var names: Array[String] = []
	var pending := [root]
	while not pending.is_empty():
		var bone: int = pending.pop_back()
		names.append(skeleton.get_bone_name(bone))
		pending.append_array(skeleton.get_bone_children(bone))
	return names


func _build_tree(strike_animation: Animation, strike_bones: Array[String]) -> AnimationNodeBlendTree:
	var root := AnimationNodeBlendTree.new()
	var movement := AnimationNodeTransition.new()
	movement.xfade_time = CROSSFADE
	root.add_node("movimento", movement)
	for i in STATES.size():
		var state: String = STATES[i]
		movement.add_input(state)
		var clip := AnimationNodeAnimation.new()
		clip.animation = state
		root.add_node("anim_" + state, clip)
		if state == "andar" or state == "correr":
			root.add_node("ritmo_" + state, AnimationNodeTimeScale.new())
			root.connect_node("ritmo_" + state, 0, "anim_" + state)
			root.connect_node("movimento", i, "ritmo_" + state)
		else:
			root.connect_node("movimento", i, "anim_" + state)
	var strike_clip := AnimationNodeAnimation.new()
	strike_clip.animation = "golpe"
	root.add_node("anim_golpe", strike_clip)
	var strike_rate := AnimationNodeTimeScale.new()
	root.add_node("ritmo_golpe", strike_rate)
	root.connect_node("ritmo_golpe", 0, "anim_golpe")
	var strike_shot := AnimationNodeOneShot.new()
	strike_shot.fadein_time = 0.04
	strike_shot.fadeout_time = 0.15
	strike_shot.filter_enabled = true
	var filtered := 0
	for track in strike_animation.get_track_count():
		var path := strike_animation.track_get_path(track)
		if path.get_concatenated_subnames() in strike_bones:
			strike_shot.set_filter_path(path, true)
			filtered += 1
	assert(filtered > 0, "golpe sem trilhas dos ossos do tronco: o filtro não achou %s" % [strike_bones])
	root.add_node("golpe", strike_shot)
	root.connect_node("golpe", 0, "movimento")
	root.connect_node("golpe", 1, "ritmo_golpe")
	root.connect_node("output", 0, "golpe")
	return root


## O material do glb (Standard, com a textura pintada) vira o toon do jogo, com a mesma textura.
func _apply_materials() -> void:
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			assert(source != null and source.albedo_texture != null,
					"%s sem textura no jogador.glb" % mesh.name)
			var material := ShaderMaterial.new()
			material.shader = SHADER
			material.set_shader_parameter("albedo_tex", source.albedo_texture)
			mesh.set_surface_override_material(surface, material)
