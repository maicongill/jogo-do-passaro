extends Control
## Protótipo (prototipos/nuvens/painel_volume.tscn, F6 no editor) das nuvens com volume: gera a
## imagem vertical e monta um painel com o céu de hoje e o céu com a imagem vertical, lado a
## lado, mais um corte de lado e a explicação. O painel da direita muda as nuvens e o volume;
## Esc volta ao menu.

const Params := preload("res://prototipos/nuvens/parametros_nuvem.gd")

const W := 1600
const H := 1000
const VIEW := Vector2i(760, 430)
const PROFILE_SIZE := Vector2i(64, 128)
const CUT := 0.531 # cloud_cut() com a quantidade padrão (0,45)
const CAMERA_PITCH := 13.0
const CAMERA_YAW := 120.0
const SUN := Vector3(-48.0, 35.0, 0.0)

## Os do protótipo, no formato do TerrainParams.schema().
const EXTRA: Array[Dictionary] = [
	{"key": "cloud_thickness", "label": "Espessura das nuvens (m)",
			"default": 700.0, "min": 100.0, "max": 3000.0, "step": 50.0},
	{"key": "cloud_steps", "label": "Passos do raio (mais: borda certa, mais pesado)",
			"default": 48.0, "min": 8.0, "max": 128.0, "step": 1.0},
]

var profile: Image
var _params: Params
var _volume := ShaderMaterial.new()


func _ready() -> void:
	_run()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://world_menu.tscn")


func _on_param(key: String, _value: Variant) -> void:
	if key == "" or key == "cloud_thickness":
		_volume.set_shader_parameter("cloud_thickness", _params.value("cloud_thickness"))
	if key == "" or key == "cloud_steps":
		_volume.set_shader_parameter("cloud_steps", int(_params.value("cloud_steps")))


## Altura (0 a 1) até onde a coluna sobe, pela densidade dela (0 na borda, 1 no miolo).
static func reach(h: float) -> float:
	# Base reta; o miolo sobe até o topo; ondas pequenas fazem os "repolhos" do cúmulo.
	return clampf(0.04 + 0.9 * pow(h, 1.4) + 0.05 * sin(h * 14.0) * h, 0.0, 1.0)


static func make_profile() -> Image:
	var image := Image.create(PROFILE_SIZE.x, PROFILE_SIZE.y, false, Image.FORMAT_RGBA8)
	for y in PROFILE_SIZE.y:
		var h := 1.0 - float(y) / (PROFILE_SIZE.y - 1)
		for x in PROFILE_SIZE.x:
			var core := float(x) / (PROFILE_SIZE.x - 1)
			var shape := smoothstep(-0.015, 0.015, core - reach(h))
			var light := 0.18 + 0.72 * pow(h, 0.6)
			image.set_pixel(x, y, Color(shape, light, 0.0, 1.0))
	return image


func _run() -> void:
	_params = Params.new()
	_params.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_params.offset_left = -Params.WIDTH
	add_child(_params)
	_params.setup(EXTRA)
	_params.changed.connect(_on_param)
	profile = make_profile()
	await get_tree().process_frame
	# O painel é desenhado fora da tela, no tamanho certo, mesmo que a janela seja menor.
	var canvas := SubViewport.new()
	canvas.size = Vector2i(W, H)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(canvas)
	# O painel é desenhado no tamanho dele e mostrado ajustado à janela.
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
	_label(ui, "Nuvens com volume: proposta da imagem vertical", Vector2(30, 14), 28)

	var flat := ShaderMaterial.new()
	flat.shader = load("res://shaders/sky_anime.gdshader")
	var volume := _volume
	volume.shader = load("res://prototipos/nuvens/sky_volume.gdshader")
	volume.set_shader_parameter("cloud_profile", ImageTexture.create_from_image(profile))
	for material in [flat, volume]:
		_params.sky_materials.append(material)
		_params.apply_sky(material)
	_on_param("", null)
	_sky_view(ui, flat, Vector2(30, 66))
	_sky_view(ui, volume, Vector2(810, 66))
	_label(ui, "Hoje: camada plana, sem espessura", Vector2(30, 502), 20)
	_label(ui, "Proposta: a mesma forma, com a imagem vertical (700 m de espessura)",
			Vector2(810, 502), 20)

	# A imagem vertical: canal R (forma) e canal G (luz), ampliados.
	_label(ui, "Imagem vertical (nuvem_perfil.png)", Vector2(30, 548), 19)
	var shape_img := Image.create(PROFILE_SIZE.x, PROFILE_SIZE.y, false, Image.FORMAT_RGBA8)
	var light_img := Image.create(PROFILE_SIZE.x, PROFILE_SIZE.y, false, Image.FORMAT_RGBA8)
	for y in PROFILE_SIZE.y:
		for x in PROFILE_SIZE.x:
			var c := profile.get_pixel(x, y)
			shape_img.set_pixel(x, y, Color(c.r, c.r, c.r))
			light_img.set_pixel(x, y, Color(0.08, 0.09, 0.11).lerp(Color(c.g, c.g, c.g), c.r))
	_image(ui, shape_img, Vector2(70, 610), Vector2(140, 280))
	_image(ui, light_img, Vector2(240, 610), Vector2(140, 280))
	_label(ui, "R: forma", Vector2(70, 584), 16)
	_label(ui, "G: luz", Vector2(240, 584), 16)
	_label(ui, "topo", Vector2(26, 610), 14)
	_label(ui, "base", Vector2(26, 872), 14)
	_label(ui, "borda ← densidade da coluna → miolo", Vector2(70, 898), 14)

	var cut := Control.new()
	cut.position = Vector2(420, 560)
	cut.size = Vector2(640, 370)
	cut.draw.connect(_draw_cut.bind(cut))
	ui.add_child(cut)

	var text := Label.new()
	text.position = Vector2(1090, 540)
	text.size = Vector2(480, 400)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", 15)
	text.add_theme_color_override("font_color", Color(0.88, 0.9, 0.93))
	text.text = "\n".join([
		"Como funciona",
		"",
		"• Vista de cima, a forma continua a de hoje (as três imagens de Perlin).",
		"• A camada ganha espessura: o céu segue o raio da câmera da base até o topo e para na"
				+ " primeira amostra que é nuvem.",
		"• Em cada altura, o canal R diz quanta densidade a coluna precisa para ainda ser nuvem:"
				+ " a borda fina fica baixa, o miolo denso sobe até o topo. A base sai reta e o topo"
				+ " arredondado, como um cúmulo.",
		"• O canal G é a luz por altura (base escura, topo claro). Mais 4 amostras na direção do"
				+ " sol fazem a nuvem sombrear a si mesma. As 4 cores toon continuam as mesmas.",
		"• Você pode pintar a imagem para mudar o perfil: mais pontuda, mais chata, em degraus.",
		"• A sombra no chão continua igual (pela forma vista de cima).",
		"• Custo: até 48 passos por pixel do céu, só onde o raio cruza a camada.",
	])
	ui.add_child(text)



func _label(parent: Control, text: String, at: Vector2, font_size: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97))
	parent.add_child(label)


func _image(parent: Control, image: Image, at: Vector2, size: Vector2) -> void:
	var rect := TextureRect.new()
	rect.texture = ImageTexture.create_from_image(image)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.position = at
	rect.size = size
	parent.add_child(rect)


func _sky_view(parent: Control, material: ShaderMaterial, at: Vector2) -> void:
	var box := SubViewportContainer.new()
	box.position = at
	box.size = Vector2(VIEW)
	box.stretch = true
	parent.add_child(box)
	var view := SubViewport.new()
	view.size = VIEW
	view.own_world_3d = true
	box.add_child(view)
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
	camera.position = Vector3(0.0, 40.0, 0.0)
	camera.rotation_degrees = Vector3(CAMERA_PITCH, CAMERA_YAW, 0.0)
	camera.current = true
	view.add_child(camera)


## Corte de lado das mesmas nuvens: hoje (uma folha) e com a imagem vertical (colunas).
func _draw_cut(cut: Control) -> void:
	var noise: FastNoiseLite = (load("res://textures/nuvem_perlin_1.tres") as NoiseTexture2D).noise
	var font := ThemeDB.fallback_font
	var w := cut.size.x
	var rows := [["Hoje, de lado", 30.0, false], ["Com a imagem vertical, de lado", 200.0, true]]
	for row: Array in rows:
		var top: float = row[1]
		cut.draw_string(font, Vector2(0, top), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17,
				Color(0.92, 0.94, 0.97))
		var area := Rect2(0, top + 10, w, 140)
		cut.draw_rect(area, Color(0.36, 0.6, 0.86))
		cut.draw_rect(Rect2(0, area.end.y - 14, w, 14), Color(0.42, 0.6, 0.3))
		var base := area.end.y - 52.0
		var thickness := 80.0
		cut.draw_line(Vector2(0, base), Vector2(w, base), Color(1, 1, 1, 0.25), 1.0)
		cut.draw_line(Vector2(0, base - thickness), Vector2(w, base - thickness),
				Color(1, 1, 1, 0.15), 1.0)
		for x in int(w):
			var density := _density(noise, x)
			if density < CUT:
				continue
			# Como no shader: a altura vem da forma borrada.
			var blurred := 0.0
			for k in range(-24, 25, 4):
				blurred += _density(noise, x + k) / 13.0
			var core := clampf((blurred - CUT + 0.05) / 0.25, 0.0, 1.0)
			if not row[2]:
				cut.draw_line(Vector2(x, base - 2), Vector2(x, base + 2), Color(0.95, 0.96, 1.0))
				continue
			# A altura da coluna: a maior altura em que a densidade ainda alcança o perfil.
			var top_h := 0.0
			for s in 64:
				var h := s / 63.0
				if core >= reach(h):
					top_h = h
			for s in int(top_h * thickness):
				var h := s / thickness
				var light := 0.18 + 0.72 * pow(h, 0.6)
				var color := Color(0.62, 0.63, 0.85).lerp(Color(1.0, 1.0, 0.97), light)
				cut.draw_primitive([Vector2(x, base - s)], [color], [])
		cut.draw_string(font, Vector2(w - 70, base - thickness - 4), "topo",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
		cut.draw_string(font, Vector2(w - 70, base + 14), "base", HORIZONTAL_ALIGNMENT_LEFT, -1,
				13, Color(1, 1, 1, 0.6))


static func _density(noise: FastNoiseLite, x: float) -> float:
	return clampf(noise.get_noise_2d(x * 0.55 + 40.0, 120.0) * 1.4 + 0.5, 0.0, 1.0)
