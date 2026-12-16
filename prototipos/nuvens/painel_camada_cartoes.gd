extends Control
## Protótipo (prototipos/nuvens/painel_camada_cartoes.tscn, F6 no editor): a camada de hoje
## inteira, mais cartões de nuvem pintada em pé sobre as partes grossas dela (dois planos
## cruzados a 90°, ou um virado para a câmera). Duas vistas: o horizonte e olhando para cima.
## O painel da direita muda as nuvens e os cartões; Esc volta ao menu.

const Hybrid := preload("res://prototipos/nuvens/painel_hibrido.gd")
const Params := preload("res://prototipos/nuvens/parametros_nuvem.gd")

const W := 1600
const H := 1010
const VIEW := Vector2i(510, 290)
const SUN := Vector3(-48.0, 35.0, 0.0)
const YAW := 120.0
## Raio da área onde os cartões são procurados, em metros.
const AREA := 13000.0
## Parâmetros que mudam a forma da camada: com eles os cartões são recolocados.
const SHAPE_KEYS := ["cloud_coverage", "cloud_size", "cloud_variation", "cloud_weight_big",
		"cloud_weight_medium", "cloud_weight_small", "cloud_scale_medium", "cloud_scale_small",
		"card_thick", "card_cell", "card_width_min", "card_width_max", "cloud_height"]
## Os do protótipo, no formato do TerrainParams.schema().
const EXTRA: Array[Dictionary] = [
	{"key": "layer_bias", "label": "Folga do horizonte (0: os cartões pousam certo; o jogo usa 0,05)",
			"default": 0.0, "min": 0.0, "max": 0.1, "step": 0.005},
	{"key": "card_thick", "label": "Espessura mínima da nuvem para ter cartão",
			"default": 0.09, "min": 0.0, "max": 0.3, "step": 0.01},
	{"key": "card_cell", "label": "Distância mínima entre cartões (m)",
			"default": 650.0, "min": 300.0, "max": 2000.0, "step": 50.0},
	{"key": "card_width_min", "label": "Largura do cartão na nuvem fina (m)",
			"default": 1000.0, "min": 200.0, "max": 5000.0, "step": 50.0},
	{"key": "card_width_max", "label": "Largura do cartão na nuvem grossa (m)",
			"default": 2600.0, "min": 200.0, "max": 6000.0, "step": 50.0},
]

var noise: Array[Image] = []
var sprites: Array[ImageTexture] = []
var sprite_images: Array[Image] = []
## [base no mundo, largura, qual pintura]
var cards: Array = []

var _params: Params
## Por vista com cartões: o nó que guarda os cartões e se eles giram para a câmera.
var _card_roots: Array[Array] = []
var _count_label := Label.new()
var _cards_dirty := false


func _ready() -> void:
	_run()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://world_menu.tscn")


func _process(_delta: float) -> void:
	# Arrastando uma barra chegam muitos valores: os cartões são refeitos uma vez por quadro.
	if _cards_dirty:
		_cards_dirty = false
		_place_cards()
		_rebuild_cards()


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
	for k in 3:
		var image := Hybrid.make_cloud(17 + k * 31)
		sprite_images.append(image)
		sprites.append(ImageTexture.create_from_image(image))
	_place_cards()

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
	_label(ui, "Nuvens: a camada de hoje + cartões pintados por cima", Vector2(30, 12), 28)

	var columns := [
		["Só a camada (com a folga do painel)", "today"],
		["Camada + dois planos cruzados a 90°", "crossed"],
		["Camada + um plano virado para a câmera", "facing"],
	]
	var rows := [["Olhando o horizonte", 6.0, 62.0], ["Olhando para cima (55°)", 55.0, 438.0]]
	for row: Array in rows:
		_label(ui, row[0], Vector2(30, row[2]), 20)
		for c in columns.size():
			var at := Vector2(30 + c * (VIEW.x + 15), row[2] + 30)
			_view(ui, columns[c][1], row[1], at)
			_label(ui, columns[c][0], Vector2(at.x, at.y + VIEW.y + 4), 15)
	_rebuild_cards()

	_label(ui, "Pinturas de exemplo (a arte final é sua)", Vector2(30, 812), 18)
	for k in 3:
		_image(ui, sprite_images[k], Vector2(30 + k * 190, 845), Vector2(176, 110))
	var text := Label.new()
	text.position = Vector2(620, 808)
	text.size = Vector2(950, 170)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", 15)
	text.add_theme_color_override("font_color", Color(0.88, 0.9, 0.93))
	text.text = "\n".join([
		"• A camada de hoje fica inteira, com a sombra no chão. Os cartões são um acréscimo: cada"
				+ " um nasce em pé, com a base reta em cima de uma parte grossa da camada, e o tamanho"
				+ " segue a espessura dela.",
		"• Vista de baixo, a camada fica na frente do cartão: onde o raio até ele cruza nuvem da"
				+ " camada, ele some. Assim o volume parece sair de dentro da nuvem.",
		"• Cruzados x virado: a mesma posição e a mesma pintura; só muda se o cartão fica parado"
				+ " em X ou gira para a câmera.",
	])
	ui.add_child(text)
	_count_label.position = Vector2(620, 975)
	_count_label.add_theme_font_size_override("font_size", 15)
	_count_label.add_theme_color_override("font_color", UiStyle.ACCENT)
	ui.add_child(_count_label)
	_update_count()


func _on_param(key: String, _value: Variant) -> void:
	if key == "" or key == "layer_bias":
		for material in _params.sky_materials:
			material.set_shader_parameter("layer_bias", _params.value("layer_bias"))
	if key == "" or key in SHAPE_KEYS:
		_cards_dirty = true


## Um cartão em cada parte grossa da camada: na grade, as células cuja densidade (média de
## cinco pontos) passa do corte pela espessura mínima e é a maior entre as vizinhas.
func _place_cards() -> void:
	cards.clear()
	var cell: float = _params.value("card_cell")
	var thick: float = _params.value("card_thick")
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
	var random := RandomNumberGenerator.new()
	random.seed = 9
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
			var width := lerpf(_params.value("card_width_min"), _params.value("card_width_max"),
					clampf((d - cut - thick) / 0.15, 0.0, 1.0))
			cards.append([Vector3(x, base, z), width, random.randi_range(0, 2)])
	_update_count()


func _update_count() -> void:
	_count_label.text = "%d cartões neste céu" % cards.size()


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
	# O céu de hoje com a folga do painel: com 0 a camada vista fica no lugar certo do mundo e
	# os cartões pousam nela.
	material.shader = load("res://prototipos/nuvens/sky_hybrid.gdshader")
	material.set_shader_parameter("layer_bias", _params.value("layer_bias"))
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
		_card_roots.append([holder, kind == "facing"])


func _rebuild_cards() -> void:
	for pair: Array in _card_roots:
		var holder: Node3D = pair[0]
		for child in holder.get_children():
			child.queue_free()
		for card: Array in cards:
			if pair[1]:
				_card(holder, card, true, 0.0)
			else:
				var turn := float(card[0].x) * 0.37
				_card(holder, card, false, turn)
				_card(holder, card, false, turn + PI * 0.5)


func _card(parent: Node, card: Array, facing: bool, turn: float) -> void:
	var width: float = card[1]
	var quad := QuadMesh.new()
	quad.size = Vector2(width, width * Hybrid.SPRITE.y / Hybrid.SPRITE.x)
	var material := ShaderMaterial.new()
	material.shader = load("res://prototipos/nuvens/nuvem_cartao.gdshader")
	material.set_shader_parameter("art", sprites[card[2]])
	material.set_shader_parameter("facing", facing)
	quad.material = material
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# O shader move o cartão com o vento: a caixa de corte precisa cobrir o caminho.
	node.extra_cull_margin = 16384.0
	# A base reta da pintura fica a 86% da altura da imagem: ela pousa na camada.
	node.position = card[0] + Vector3.UP * quad.size.y * 0.36
	node.rotation.y = turn
	parent.add_child(node)
