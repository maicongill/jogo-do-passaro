extends Node3D
## Cena de teste do desenvolvedor (dev_teste.tscn): sem geração de terreno. O chão é um plano
## em y = 0 com a grade de protótipo e colisão plana infinita, para olhar objetos de perto. O
## jogador e a câmera são os do jogo, sem terreno (manager nulo). Nada aqui é salvo. Esc volta
## ao menu de mundos.
##
## Quem testa algo põe os objetos dentro do nó "Pedras", que fica na frente de onde o jogador
## nasce. A cena de teste da construção (dev_construcao.gd) estende este script e troca
## _setup_test(), o tamanho do chão e o texto da faixa.

const WORLD_MENU := "res://world_menu.tscn"
const SKY_TOP := Color(0.28, 0.56, 0.86)
const SKY_HORIZON := Color(0.74, 0.88, 0.94)
const OUTLINE_PRIORITY := -1
## O jogador nasce na origem, e o nó "Pedras" fica esta distância à frente dele (-Z).
const TEST_DISTANCE := 8.0

## Lado do plano do chão, em metros. A colisão não tem borda; o desenho acaba aqui.
var ground_size := 2000.0
## Material da grade, também para outros objetos de teste (rampas, degraus).
var grid_material := ShaderMaterial.new()
var params := TerrainParams.new()
var settings := GameSettings.new()

@onready var _player: TestPlayer = $Player
@onready var _rig: OrbitCamera = $CameraRig
@onready var _sun: DirectionalLight3D = $Sun
@onready var _environment: WorldEnvironment = $WorldEnvironment
@onready var _camera: Camera3D = $CameraRig/Camera3D


func _ready() -> void:
	# Os ajustes do jogador (câmera, teclas, sol, contorno) valem aqui também.
	params.load_from_disk()
	settings.load_and_apply(params)
	_build_environment()
	_build_outline()
	_build_ground()
	_player.params = params
	_player.rig = _rig
	_rig.params = params
	_rig.target = _player
	_player.place_at(Vector3.ZERO)
	_setup_test()
	_rig.snap()
	_build_hud()
	_apply_visuals()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		var error := get_tree().change_scene_to_file(WORLD_MENU)
		assert(error == OK, "Não foi possível abrir %s (erro %d)" % [WORLD_MENU, error])


## O que é testado nesta cena: aqui, as pedras do nó "Pedras".
func _setup_test() -> void:
	($Pedras as Node3D).position = Vector3(0.0, 0.0, -TEST_DISTANCE)


## Plano com a grade (shaders/grade_prototipo.gdshader) e um chão de física sem borda.
func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * ground_size
	grid_material.shader = preload("res://shaders/grade_prototipo.gdshader")
	plane.material = grid_material
	var mesh := MeshInstance3D.new()
	mesh.name = "Chao"
	mesh.mesh = plane
	add_child(mesh)
	var body := StaticBody3D.new()
	body.name = "ColisaoChao"
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child(body)


func _build_environment() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://shaders/sky_anime.gdshader")
	sky_material.set_shader_parameter("top_color", SKY_TOP)
	sky_material.set_shader_parameter("horizon_color", SKY_HORIZON)
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.8, 0.92)
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_environment.environment = environment


## O mesmo contorno do jogo (terrain_demo.gd), para os objetos aparecerem como lá.
func _build_outline() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/outline_post.gdshader")
	material.render_priority = OUTLINE_PRIORITY
	material.set_shader_parameter("width_px", params.f("outline_width"))
	material.set_shader_parameter("skip_vegetation", not params.b("outline_vegetation"))
	quad.material = material
	var outline := MeshInstance3D.new()
	outline.name = "Contorno"
	outline.mesh = quad
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline.extra_cull_margin = 16384.0
	outline.visible = params.f("outline_width") > 0.0
	_camera.add_child(outline)


func _apply_visuals() -> void:
	_sun.rotation_degrees = Vector3(-params.f("sun_height"), params.f("sun_angle"), 0.0)
	_sun.light_energy = params.f("sun_energy")
	_sun.directional_shadow_max_distance = params.f("shadow_distance")
	_environment.environment.ambient_light_energy = params.f("ambient")


## Faixa no alto da tela dizendo onde se está, a escala da grade e as teclas.
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = UiStyle.make_theme()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PANEL, 6))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 12)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	margin.add_child(column)
	var title := Label.new()
	title.text = _hud_title()
	title.add_theme_color_override("font_color", UiStyle.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var hint := Label.new()
	hint.text = _hud_hint()
	hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	hint.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)


func _hud_title() -> String:
	return "Modo desenvolvedor"


func _hud_hint() -> String:
	return "Grade: 1 m por quadrado, linha forte a cada 5 m  ·  %s andar  ·  %s voar  ·  " \
			% [GameSettings.move_keys_name(), GameSettings.key_name("toggle_fly")] \
			+ "Esc volta aos mundos"
