extends Control
## Protótipo (prototipos/nuvens/painel_malha.tscn, F6 no editor): só nuvens de malha 3D, sem a
## camada plana. Elas nascem onde a camada de hoje seria grossa (a mesma conta, feita na CPU). Cada nuvem é um bloco de esferas com a base
## reta; o shader (nuvem_malha.gdshader) ilumina o bloco inteiro como uma forma só, nas faixas
## de cor do céu. Três vistas: o horizonte, olhando para cima e mais perto da camada.
## O painel da direita muda as nuvens; Esc volta ao menu.

const Params := preload("res://prototipos/nuvens/parametros_nuvem.gd")

const W := 1600
const H := 1010
const SUN := Vector3(-48.0, 35.0, 0.0)
const YAW := 120.0
## Raio da área onde as nuvens são procuradas, em metros.
const AREA := 13000.0
## Parâmetros que mudam onde ficam as nuvens ou a forma delas: com eles o bloco é refeito.
const SHAPE_KEYS := ["cloud_coverage", "cloud_size", "cloud_variation", "cloud_weight_big",
		"cloud_weight_medium", "cloud_weight_small", "cloud_scale_medium", "cloud_scale_small",
		"cloud_height", "mesh_thick", "mesh_cell", "mesh_width_min", "mesh_width_max",
		"mesh_puffs", "mesh_puff_size", "mesh_tall", "mesh_seed"]
## Parâmetros que vão direto para o shader da malha.
const SHADER_KEYS := ["normal_blend", "bump", "bump_size", "bottom_dark", "ambient", "rim"]
## Os do protótipo, no formato do TerrainParams.schema().
const EXTRA: Array[Dictionary] = [
	{"key": "turn_speed", "label": "Girar a câmera (graus por segundo)",
			"default": 3.0, "min": 0.0, "max": 30.0, "step": 0.5},
	{"key": "mesh_thick", "label": "Espessura mínima da camada (invisível) para ter nuvem",
			"default": 0.06, "min": 0.0, "max": 0.3, "step": 0.01},
	{"key": "mesh_cell", "label": "Distância mínima entre nuvens (m)",
			"default": 650.0, "min": 300.0, "max": 2000.0, "step": 50.0},
	{"key": "mesh_width_min", "label": "Largura da nuvem na camada fina (m)",
			"default": 800.0, "min": 200.0, "max": 5000.0, "step": 50.0},
	{"key": "mesh_width_max", "label": "Largura da nuvem na camada grossa (m)",
			"default": 2200.0, "min": 200.0, "max": 6000.0, "step": 50.0},
	{"key": "mesh_puffs", "label": "Esferas por nuvem",
			"default": 11.0, "min": 3.0, "max": 40.0, "step": 1.0},
	{"key": "mesh_puff_size", "label": "Tamanho das esferas (fração da largura)",
			"default": 0.24, "min": 0.08, "max": 0.6, "step": 0.01},
	{"key": "mesh_tall", "label": "Altura das esferas (1: redondas; menos: achatadas)",
			"default": 0.85, "min": 0.3, "max": 1.5, "step": 0.05},
	{"key": "mesh_seed", "label": "Sorteio das formas",
			"default": 1.0, "min": 1.0, "max": 50.0, "step": 1.0},
	{"key": "normal_blend", "label": "Luz de forma só (0: cada esfera; 1: a nuvem inteira)",
			"default": 0.7, "min": 0.0, "max": 1.0, "step": 0.05},
	{"key": "bump", "label": "Ruído na superfície (fração do raio)",
			"default": 0.12, "min": 0.0, "max": 0.5, "step": 0.01},
	{"key": "bump_size", "label": "Tamanho do ruído (m)",
			"default": 180.0, "min": 20.0, "max": 1000.0, "step": 10.0},
	{"key": "bottom_dark", "label": "Base mais escura",
			"default": 0.25, "min": 0.0, "max": 1.0, "step": 0.01},
	{"key": "ambient", "label": "Luz no lado contra o sol",
			"default": 0.25, "min": 0.0, "max": 1.0, "step": 0.01},
	{"key": "rim", "label": "Borda clara (mais forte com o sol atrás)",
			"default": 0.6, "min": 0.0, "max": 1.0, "step": 0.01},
]

var noise: Array[Image] = []
## [centro da base no mundo, largura, densidade acima do corte]
var clouds: Array = []
## Uma só para as três vistas: refazer as esferas atualiza todas.
var puffs := MultiMesh.new()

var _params: Params
var _material := ShaderMaterial.new()
var _cameras: Array[Camera3D] = []
var _count_label := Label.new()
var _dirty := false


func _ready() -> void:
	_run()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://world_menu.tscn")


func _process(delta: float) -> void:
	for camera in _cameras:
		camera.rotation_degrees.y += float(_params.value("turn_speed")) * delta
	# Arrastando uma barra chegam muitos valores: as nuvens são refeitas uma vez por quadro.
	if _dirty:
		_dirty = false
		_place_clouds()
		_build_puffs()


func _run() -> void:
	_params = Params.new()
	_params.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_params.offset_left = -Params.WIDTH
	add_child(_params)
	_params.setup(EXTRA)
	_params.changed.connect(_on_param)

	for k in 3:
		var texture: NoiseTexture2D = load("res://textures/nuvem_perlin_%d.tres" % (k + 1))
		while texture.get_image() == null:
			await texture.changed
		noise.append(texture.get_image())

	var sphere := SphereMesh.new()
	sphere.radial_segments = 24
	sphere.rings = 12
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_custom_data = true
	puffs.mesh = sphere
	_material.shader = load("res://prototipos/nuvens/nuvem_malha.gdshader")
	_material.set_shader_parameter("sun_direction",
			Basis.from_euler(SUN * PI / 180.0).z)
	_params.sky_materials.append(_material)
	_params.apply_sky(_material)
	for key: String in SHADER_KEYS:
		_material.set_shader_parameter(key, _params.value(key))
	_place_clouds()
	_build_puffs()

	var canvas := SubViewport.new()
	canvas.size = Vector2i(W, H)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(canvas)
	# O painel é desenhado no tamanho dele e mostrado ajustado ao espaço ao lado dos parâmetros.
	var display := TextureRect.new()
	display.texture = canvas.get_texture()
	display.set_anchors_preset(Control.PRESET_FULL_RECT)
	display.offset_right = -Params.WIDTH
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(display)
	var ui := Control.new()
	ui.size = Vector2(W, H)
	canvas.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.12, 0.15)
	bg.size = Vector2(W, H)
	ui.add_child(bg)
	_label(ui, "Nuvens: só a malha 3D", Vector2(30, 12), 28)

	_view(ui, Vector2(30, 62), Vector2i(1540, 430), 40.0, 6.0,
			"Olhando o horizonte, do chão")
	_view(ui, Vector2(30, 560), Vector2i(762, 360), 40.0, 55.0,
			"Olhando para cima (55°)")
	_view(ui, Vector2(808, 560), Vector2i(762, 360), 900.0, 2.0,
			"Mais perto: a 900 m, um pouco abaixo da base das nuvens")

	_count_label.position = Vector2(30, 965)
	_count_label.add_theme_font_size_override("font_size", 15)
	_count_label.add_theme_color_override("font_color", UiStyle.ACCENT)
	ui.add_child(_count_label)
	_update_count()


func _on_param(key: String, _value: Variant) -> void:
	if key == "" or key in SHADER_KEYS:
		for shader_key: String in SHADER_KEYS:
			_material.set_shader_parameter(shader_key, _params.value(shader_key))
	if key == "" or key in SHAPE_KEYS:
		_dirty = true


## Uma nuvem em cada parte grossa da camada: na grade, as células cuja densidade (média de
## cinco pontos) passa do corte pela espessura mínima e é a maior entre as vizinhas.
func _place_clouds() -> void:
	clouds.clear()
	var cell: float = _params.value("mesh_cell")
	var thick: float = _params.value("mesh_thick")
	var cut := _params.cloud_cut()
	var base: float = _params.value("cloud_height")
	var side := int(AREA * 2.0 / cell)
	var field := PackedFloat32Array()
	field.resize(side * side)
	for j in side:
		for i in side:
			var x := -AREA + (i + 0.5) * cell
			var z := -AREA + (j + 0.5) * cell
			var sum := 0.0
			for offset: Vector2 in [Vector2.ZERO, Vector2(180, 0), Vector2(-180, 0),
					Vector2(0, 180), Vector2(0, -180)]:
				sum += _density(Vector2(x, z) + offset)
			field[j * side + i] = sum / 5.0
	for j in range(1, side - 1):
		for i in range(1, side - 1):
			var d := field[j * side + i]
			if d < cut + thick:
				continue
			var peak := true
			for dj in [-1, 0, 1]:
				for di in [-1, 0, 1]:
					if (di != 0 or dj != 0) and field[(j + dj) * side + i + di] > d:
						peak = false
			if not peak:
				continue
			var x := -AREA + (i + 0.5) * cell
			var z := -AREA + (j + 0.5) * cell
			if Vector2(x, z).length() > AREA:
				continue
			var width := lerpf(_params.value("mesh_width_min"), _params.value("mesh_width_max"),
					clampf((d - cut - thick) / 0.15, 0.0, 1.0))
			clouds.append([Vector3(x, base, z), width])


## As esferas de todas as nuvens. As do meio são maiores e mais altas, as da borda menores e
## rentes à camada: o bloco fica com o topo fofo e, com a base reta do shader, o fundo chato.
func _build_puffs() -> void:
	var count := int(_params.value("mesh_puffs"))
	var size: float = _params.value("mesh_puff_size")
	var tall: float = _params.value("mesh_tall")
	puffs.instance_count = clouds.size() * count
	var random := RandomNumberGenerator.new()
	var n := 0
	for cloud: Array in clouds:
		var base: Vector3 = cloud[0]
		var width: float = cloud[1]
		random.seed = hash(Vector2i(int(base.x), int(base.z))) + int(_params.value("mesh_seed"))
		var half := width * 0.5
		var spheres: Array = []
		var top := base.y
		for k in count:
			# A primeira fica no meio: ela é o topo da nuvem.
			var dist := 0.0 if k == 0 else half * 0.72 * sqrt(random.randf())
			var angle := random.randf() * TAU
			var middle := 1.0 - dist / half
			var radius := width * size * lerpf(0.55, 1.15, middle) * random.randf_range(0.85, 1.1)
			var at := base + Vector3(cos(angle), 0.0, sin(angle)) * dist
			at.y += radius * tall * lerpf(-0.35, 0.45, middle)
			spheres.append([at, radius])
			top = maxf(top, at.y + radius * tall)
		var center := Vector3(base.x, base.y + (top - base.y) * 0.3, base.z)
		for sphere: Array in spheres:
			var radius: float = sphere[1]
			var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(
					Vector3(radius, radius * tall, radius))
			puffs.set_instance_transform(n, Transform3D(basis, sphere[0]))
			puffs.set_instance_custom_data(n, Color(center.x, center.y, center.z, top - base.y))
			n += 1
	_update_count()


func _update_count() -> void:
	_count_label.text = "%d nuvens de malha, %d esferas neste céu" % [clouds.size(),
			puffs.instance_count]


## A mesma conta do clouds.gdshaderinc (cloud_density, sem o vento), na CPU, com os valores
## do painel.
func _density(world_xz: Vector2) -> float:
	var p := world_xz / float(_params.value("cloud_size"))
	var weights := Vector3(_params.value("cloud_weight_big"), _params.value("cloud_weight_medium"),
			_params.value("cloud_weight_small"))
	var big_a := _sample(0, p)
	var big_b := _sample(0, _turn(p, 2.4) * 0.713 + Vector2(0.37, 0.61))
	var big := (big_a + big_b - 1.0) * 0.7 + 0.5
	var medium := _sample(1, _turn(p, 0.83) * float(_params.value("cloud_scale_medium")))
	var small := _sample(2, _turn(p, 1.91) * float(_params.value("cloud_scale_small")))
	var total := maxf(weights.x + weights.y + weights.z, 0.001)
	var density := (big * weights.x + medium * weights.y + small * weights.z) / total
	var region := _sample(1, _turn(p, 4.2) * 0.137 + Vector2(0.19, 0.83))
	return density + (region - 0.5) * float(_params.value("cloud_variation"))


static func _turn(p: Vector2, angle: float) -> Vector2:
	return Vector2(cos(angle) * p.x - sin(angle) * p.y, sin(angle) * p.x + cos(angle) * p.y)


## Leitura bilinear com repetição, como o texture() do shader.
func _sample(k: int, uv: Vector2) -> float:
	var image := noise[k]
	var size := image.get_size()
	var fx := fposmod(uv.x, 1.0) * size.x - 0.5
	var fy := fposmod(uv.y, 1.0) * size.y - 0.5
	var x0 := floori(fx)
	var y0 := floori(fy)
	var tx := fx - x0
	var ty := fy - y0
	var a := image.get_pixel(posmod(x0, size.x), posmod(y0, size.y)).r
	var b := image.get_pixel(posmod(x0 + 1, size.x), posmod(y0, size.y)).r
	var c := image.get_pixel(posmod(x0, size.x), posmod(y0 + 1, size.y)).r
	var d := image.get_pixel(posmod(x0 + 1, size.x), posmod(y0 + 1, size.y)).r
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


func _label(parent: Control, text: String, at: Vector2, font_size: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97))
	parent.add_child(label)


func _view(parent: Control, at: Vector2, size: Vector2i, height: float, pitch: float,
		caption: String) -> void:
	var box := SubViewportContainer.new()
	box.position = at
	box.size = Vector2(size)
	box.stretch = true
	parent.add_child(box)
	_label(parent, caption, at + Vector2(0, size.y + 4), 15)
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	box.add_child(view)
	var material := ShaderMaterial.new()
	# O céu de hoje sem a camada plana: só o azul, o sol e o horizonte.
	material.shader = load("res://prototipos/nuvens/sky_hybrid.gdshader")
	material.set_shader_parameter("show_layer", false)
	_params.sky_materials.append(material)
	_params.apply_sky(material)
	var sky := Sky.new()
	sky.sky_material = material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = environment
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = SUN
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 30000.0
	camera.position = Vector3(0.0, height, 0.0)
	camera.rotation_degrees = Vector3(pitch, YAW, 0.0)
	camera.current = true
	view.add_child(camera)
	_cameras.append(camera)
	var node := MultiMeshInstance3D.new()
	node.multimesh = puffs
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# O shader move as esferas com o vento: a caixa de corte precisa cobrir o caminho.
	node.extra_cull_margin = 16384.0
	view.add_child(node)
