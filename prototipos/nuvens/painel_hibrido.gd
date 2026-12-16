extends Control
## Protótipo (prototipos/nuvens/painel_hibrido.tscn, F6 no editor): céu de hoje x híbrido
## (camada em cima e nuvens pintadas viradas para a câmera no horizonte) x dois planos cruzados
## a 90°. Duas vistas: o horizonte e olhando para cima. O painel da direita muda as nuvens e os
## cartões; Esc volta ao menu.

const Params := preload("res://prototipos/nuvens/parametros_nuvem.gd")

const W := 1600
const H := 1010
const VIEW := Vector2i(510, 290)
const SPRITE := Vector2i(512, 320)
const SUN := Vector3(-48.0, 35.0, 0.0)
const YAW := 120.0
## Os do protótipo, no formato do TerrainParams.schema().
const EXTRA: Array[Dictionary] = [
	{"key": "horizon_start", "label": "Híbrido: a camada some abaixo desta altura na tela (0 a 1)",
			"default": 0.12, "min": 0.0, "max": 0.5, "step": 0.01},
	{"key": "horizon_end", "label": "Híbrido: e aparece inteira a partir desta",
			"default": 0.24, "min": 0.0, "max": 0.6, "step": 0.01},
	{"key": "ring_count", "label": "Nuvens pintadas no horizonte",
			"default": 22.0, "min": 0.0, "max": 80.0, "step": 1.0},
	{"key": "ring_near", "label": "Distância delas: mais perto (m)",
			"default": 5000.0, "min": 1000.0, "max": 20000.0, "step": 250.0},
	{"key": "ring_far", "label": "Distância delas: mais longe (m)",
			"default": 12000.0, "min": 1000.0, "max": 25000.0, "step": 250.0},
	{"key": "ring_width_min", "label": "Largura delas: menor (m)",
			"default": 1300.0, "min": 200.0, "max": 6000.0, "step": 50.0},
	{"key": "ring_width_max", "label": "Largura delas: maior (m)",
			"default": 2400.0, "min": 200.0, "max": 8000.0, "step": 50.0},
	{"key": "overhead_count", "label": "Cruzados: nuvens em cima",
			"default": 26.0, "min": 0.0, "max": 80.0, "step": 1.0},
]
## Parâmetros que mudam onde ficam as nuvens pintadas.
const PLACE_KEYS := ["ring_count", "ring_near", "ring_far", "ring_width_min", "ring_width_max",
		"overhead_count", "cloud_height"]
## As quatro cores toon do céu (sky_anime.gdshader), da luz para a sombra.
const COLORS := [Color(1.0, 1.0, 0.97), Color(0.92, 0.94, 1.0), Color(0.78, 0.8, 0.95),
		Color(0.62, 0.63, 0.85)]

var sprites: Array[ImageTexture] = []
var sprite_images: Array[Image] = []
## Onde ficam as nuvens: [posição da base, largura, qual sprite]. As do horizonte servem para os
## dois; as de cima só para os cruzados (no híbrido, em cima é a camada).
var ring: Array = []
var overhead: Array = []

var _params: Params
## Por vista com cartões: [nó dos cartões, "hybrid" ou "crossed"].
var _holders: Array[Array] = []
var _dirty := false


func _ready() -> void:
	_run()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://world_menu.tscn")


func _process(_delta: float) -> void:
	# Arrastando uma barra chegam muitos valores: os cartões são refeitos uma vez por quadro.
	if _dirty:
		_dirty = false
		_place()
		_rebuild()


func _on_param(key: String, _value: Variant) -> void:
	if key == "" or key.begins_with("horizon_"):
		for material in _params.sky_materials:
			if material.get_meta("hybrid", false):
				material.set_shader_parameter("horizon_cut", Vector2(
						_params.value("horizon_start"), _params.value("horizon_end")))
	if key == "" or key in PLACE_KEYS:
		_dirty = true


## Sorteia de novo onde ficam as nuvens pintadas, com os valores do painel.
func _place() -> void:
	ring.clear()
	overhead.clear()
	var base: float = _params.value("cloud_height")
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for k in int(_params.value("ring_count")):
		var angle := random.randf() * TAU
		var distance := random.randf_range(_params.value("ring_near"), _params.value("ring_far"))
		ring.append([Vector3(cos(angle) * distance, base, sin(angle) * distance),
				random.randf_range(_params.value("ring_width_min"), _params.value("ring_width_max")),
				random.randi_range(0, 2)])
	for k in int(_params.value("overhead_count")):
		var angle := random.randf() * TAU
		var distance := random.randf_range(400.0, 4800.0)
		overhead.append([Vector3(cos(angle) * distance, base, sin(angle) * distance),
				random.randf_range(900.0, 1600.0), random.randi_range(0, 2)])


func _rebuild() -> void:
	for pair: Array in _holders:
		var holder: Node3D = pair[0]
		for child in holder.get_children():
			child.queue_free()
		if pair[1] == "hybrid":
			for cloud: Array in ring:
				_card(holder, cloud, true, 0.0)
		else:
			for cloud: Array in ring + overhead:
				var turn := float(cloud[0].x) * 0.37
				_card(holder, cloud, false, turn)
				_card(holder, cloud, false, turn + PI * 0.5)


## Um cúmulo pintado: bolas sobre uma base reta, luz pela normal de cada bola e 4 faixas toon.
static func make_cloud(seed_value: int) -> Image:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var image := Image.create(SPRITE.x, SPRITE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var base := SPRITE.y * 0.86
	var balls: Array[Vector3] = []
	var count := random.randi_range(5, 7)
	for k in count:
		var t := (k + 0.5) / count
		# As do meio são maiores: o topo fica em cúpula.
		var r := SPRITE.x * lerpf(0.1, 0.2, 1.0 - absf(t - 0.5) * 1.6) * random.randf_range(0.85, 1.2)
		var x := SPRITE.x * lerpf(0.18, 0.82, t) + random.randf_range(-12, 12)
		balls.append(Vector3(x, base - r * random.randf_range(0.35, 0.8), r))
	balls.append(Vector3(SPRITE.x * 0.5, base - SPRITE.x * 0.2, SPRITE.x * 0.2))
	var sun := Vector3(-0.55, -0.65, 0.52).normalized()
	for y in SPRITE.y:
		if y > base:
			continue
		for x in SPRITE.x:
			var best := -1.0
			for ball in balls:
				var d := Vector2(x - ball.x, y - ball.y) / ball.z
				var d2 := d.length_squared()
				if d2 > 1.0:
					continue
				var n := Vector3(d.x, d.y, sqrt(1.0 - d2))
				# Mais claro em cima, mais escuro perto da base reta.
				var light := n.dot(sun) * 0.55 + 0.45 - smoothstep(base - 60.0, base, y) * 0.35
				best = maxf(best, light)
			if best < -0.5:
				continue
			var band := 3
			if best > 0.62:
				band = 0
			elif best > 0.42:
				band = 1
			elif best > 0.24:
				band = 2
			image.set_pixel(x, y, COLORS[band])
	return image


func _run() -> void:
	_params = Params.new()
	_params.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_params.offset_left = -Params.WIDTH
	add_child(_params)
	_params.setup(EXTRA)
	_params.changed.connect(_on_param)
	for k in 3:
		var image := make_cloud(17 + k * 31)
		sprite_images.append(image)
		sprites.append(ImageTexture.create_from_image(image))
	_place()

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
	_label(ui, "Nuvens: hoje × híbrido × planos cruzados", Vector2(30, 12), 28)

	var columns := [
		["Hoje: só a camada plana", "today"],
		["Híbrido: camada em cima + nuvem pintada virada para a câmera", "hybrid"],
		["Dois planos cruzados a 90° (em todo o céu)", "crossed"],
	]
	var rows := [["Olhando o horizonte", 6.0, 62.0], ["Olhando para cima (55°)", 55.0, 438.0]]
	for row: Array in rows:
		_label(ui, row[0], Vector2(30, row[2]), 20)
		for c in columns.size():
			var at := Vector2(30 + c * (VIEW.x + 15), row[2] + 30)
			_view(ui, columns[c][1], row[1], at)
			_label(ui, columns[c][0], Vector2(at.x, at.y + VIEW.y + 4), 15)

	_label(ui, "Nuvens pintadas de exemplo (a arte final é sua)", Vector2(30, 812), 18)
	for k in 3:
		_image(ui, sprite_images[k], Vector2(30 + k * 190, 845), Vector2(176, 110))

	var text := Label.new()
	text.position = Vector2(620, 808)
	text.size = Vector2(950, 200)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", 15)
	text.add_theme_color_override("font_color", Color(0.88, 0.9, 0.93))
	text.text = "\n".join([
		"• Híbrido: a camada de hoje continua em cima e some perto do horizonte; lá entram as"
				+ " nuvens pintadas, sempre de frente para a câmera (só giram em volta do eixo de pé)."
				+ " De cima para baixo nada muda, e a sombra no chão continua a da camada.",
		"• Cruzados: dois cartões em X com a mesma pintura. No horizonte, conforme o ângulo, aparece"
				+ " o X (duas nuvens atravessadas). Olhando para cima, os cartões ficam de quina e"
				+ " viram riscos.",
		"• Os dois desenham a nuvem com corte de alfa (sem meio-transparente): borda dura de toon e"
				+ " sem erro de ordem entre uma nuvem e outra. Custo: 1 ou 2 quadrados por nuvem.",
	])
	ui.add_child(text)
	_rebuild()



func _label(parent: Control, text: String, at: Vector2, font_size: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97))
	parent.add_child(label)


func _image(parent: Control, image: Image, at: Vector2, size: Vector2) -> void:
	var back := ColorRect.new()
	back.color = Color(0.36, 0.6, 0.86)
	back.position = at
	back.size = size
	parent.add_child(back)
	var rect := TextureRect.new()
	rect.texture = ImageTexture.create_from_image(image)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = at
	rect.size = size
	parent.add_child(rect)


func _view(parent: Control, kind: String, pitch: float, at: Vector2) -> void:
	var box := SubViewportContainer.new()
	box.position = at
	box.size = Vector2(VIEW)
	box.stretch = true
	parent.add_child(box)
	var view := SubViewport.new()
	view.size = VIEW
	view.own_world_3d = true
	box.add_child(view)

	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/sky_anime.gdshader" if kind == "today"
			else "res://prototipos/nuvens/sky_hybrid.gdshader")
	if kind == "hybrid":
		# Perto do horizonte a camada dá lugar às nuvens pintadas.
		material.set_meta("hybrid", true)
		material.set_shader_parameter("horizon_cut", Vector2(_params.value("horizon_start"),
				_params.value("horizon_end")))
	elif kind == "crossed":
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
	camera.position = Vector3(0.0, 40.0, 0.0)
	camera.rotation_degrees = Vector3(pitch, YAW, 0.0)
	camera.current = true
	view.add_child(camera)

	if kind != "today":
		var holder := Node3D.new()
		view.add_child(holder)
		_holders.append([holder, kind])


## Um cartão de nuvem: [base, largura, sprite]. `facing`: gira para a câmera em volta do eixo
## de pé; senão fica no ângulo `turn`.
func _card(parent: Node, cloud: Array, facing: bool, turn: float) -> void:
	var width: float = cloud[1]
	var quad := QuadMesh.new()
	quad.size = Vector2(width, width * SPRITE.y / SPRITE.x)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_texture = sprites[cloud[2]]
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if facing:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	quad.material = material
	var card := MeshInstance3D.new()
	card.mesh = quad
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A base reta da pintura fica a 86% da altura da imagem.
	card.position = cloud[0] + Vector3.UP * quad.size.y * 0.36
	card.rotation.y = turn
	parent.add_child(card)
