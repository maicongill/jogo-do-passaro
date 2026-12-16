extends Node3D
## Vitrine das pedras na cena de teste do desenvolvedor (dev_teste.tscn). Na frente, as
## pedras-base de RockGenerator.Base; no meio, uma grade de grupos feitos com os parâmetros do
## menu à direita; atrás, os tipos de pedra do mundo (RockGenerator.RECIPES) na altura do jogo.
## Mexer num parâmetro refaz os grupos na mesma semente; "Regerar" (ou a tecla R) troca a
## semente. Cada pedra tem colisão, para dar para subir.

const PILE_NAMES := {
	ChunkBuilder.Prop.ROCK: "Rocha", ChunkBuilder.Prop.ROCK_BOULDER: "Rochedo",
	ChunkBuilder.Prop.ROCK_GROUP: "Grupo", ChunkBuilder.Prop.ROCK_PEBBLES: "Seixos",
	ChunkBuilder.Prop.ROCK_SPIRE: "Menir", ChunkBuilder.Prop.ROCK_SLAB: "Laje",
	ChunkBuilder.Prop.ROCK_LEANING: "Encostadas",
}
## Grade de grupos do meio.
const GRID := 3
const GRID_GAP := 8.0
## Distância entre as pedras-base e entre os tipos do fundo, em metros.
const BASE_GAP := 4.0
const PILE_GAP := 7.0
## Onde fica cada fileira, para trás do nó (o jogador olha para -Z).
const BASES_Z := 0.0
const GRID_Z := -9.0
const PILES_Z := -36.0
## Largura do menu e onde ele começa, abaixo da faixa do modo desenvolvedor, em pixels.
const MENU_WIDTH := 340
const MENU_TOP := 112

var params := RockGenerator.DEFAULT_PARAMS.duplicate(true)
var _material := ShaderMaterial.new()
var _groups := Node3D.new()
var _random := RandomNumberGenerator.new()
var _seed := 0
var _seed_label := Label.new()
## Controles do menu, para o "Padrões" devolver os valores.
var _sliders := {}
var _base_checks := {}
var _main_picker := OptionButton.new()


func _ready() -> void:
	_material.shader = preload("res://shaders/prop_toon.gdshader")
	add_child(_groups)
	_build_bases()
	_build_world_piles()
	_build_menu()
	_random.randomize()
	regenerate()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		regenerate()


## Sorteia uma semente nova e refaz os grupos.
func regenerate() -> void:
	_seed = _random.randi()
	_rebuild_groups()


## Refaz a grade de grupos com os parâmetros atuais e a semente atual.
func _rebuild_groups() -> void:
	_seed_label.text = "Semente %d" % _seed
	for child in _groups.get_children():
		child.queue_free()
	for row in GRID:
		for column in GRID:
			var group_seed := hash([_seed, row, column])
			var stones := RockGenerator.group(params, group_seed)
			var at := Vector3((column - (GRID - 1) * 0.5) * GRID_GAP, 0.0, GRID_Z - row * GRID_GAP)
			_add_rock(RockGenerator.build(stones, PropMeshes.ROCK_BASE, group_seed), at, _groups)


func _build_bases() -> void:
	var bases := RockGenerator.BASE_NAMES.keys()
	for i in bases.size():
		var x := (i - (bases.size() - 1) * 0.5) * BASE_GAP
		var stones := [{"base": bases[i], "transform": Transform3D()}]
		var mesh := RockGenerator.build(stones, PropMeshes.ROCK_BASE, i)
		_add_rock(mesh, Vector3(x, 0.0, BASES_Z), self)
		_add_label(RockGenerator.BASE_NAMES[bases[i]], Vector3(x, mesh.get_aabb().end.y + 0.6,
				BASES_Z))


func _build_world_piles() -> void:
	var piles := PILE_NAMES.keys()
	for i in piles.size():
		var x := (i - (piles.size() - 1) * 0.5) * PILE_GAP
		var height: float = PropMeshes.ROCK_HEIGHTS[piles[i]]
		_add_rock(RockGenerator.pile(piles[i], height, PropMeshes.ROCK_BASE),
				Vector3(x, 0.0, PILES_Z), self)
		_add_label(PILE_NAMES[piles[i]] + " (mundo)", Vector3(x, height + 0.8, PILES_Z))


func _add_rock(mesh: ArrayMesh, at: Vector3, parent: Node) -> void:
	mesh.surface_set_material(0, _material)
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	body.add_child(view)
	parent.add_child(body)


func _add_label(text: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.01
	label.font_size = 48
	label.outline_size = 12
	add_child(label)


## Menu à direita, com um controle para cada parâmetro de RockGenerator.DEFAULT_PARAMS.
func _build_menu() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = UiStyle.make_theme()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PANEL, 10))
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -MENU_WIDTH - 16
	panel.offset_right = -16
	panel.offset_top = MENU_TOP
	panel.offset_bottom = -16
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)

	var title := Label.new()
	title.text = "Gerador de pedras"
	title.add_theme_color_override("font_color", UiStyle.ACCENT)
	outer.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	# Folga à direita para a barra de rolagem não cobrir os números.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_right", 14)
	scroll.add_child(room)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	room.add_child(column)

	_add_section(column, "Grupo")
	_add_range(column, "count", "Pedras por grupo", 1, 5, 1, "%d")
	_add_range(column, "main_size", "Altura da do meio", 0.3, 4.0, 0.05, "%.2f m")
	_add_range(column, "side_size", "Outras (× a do meio)", 0.1, 1.0, 0.01, "%.2f")
	_add_slider(column, "spread", "Distância entre as pedras", 0.3, 1.6, 0.01, "%.2f")

	_add_section(column, "Cada pedra")
	_add_slider(column, "stretch", "Esticar", 0.0, 0.6, 0.01, "%.2f")
	_add_slider(column, "tilt", "Inclinação máxima", 0.0, 45.0, 1.0, "%d°")
	_add_slider(column, "sink", "Enterrar (× a altura)", 0.0, 0.4, 0.01, "%.2f")

	_add_section(column, "Pedras-base")
	var main_row := HBoxContainer.new()
	var main_label := Label.new()
	main_label.text = "Pedra do meio"
	main_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_row.add_child(main_label)
	_main_picker.focus_mode = Control.FOCUS_NONE
	_main_picker.add_item("Sorteada", 0)
	for base: int in RockGenerator.BASE_NAMES:
		_main_picker.add_item(RockGenerator.BASE_NAMES[base], base + 1)
	_main_picker.item_selected.connect(func(index: int) -> void:
		params.main = _main_picker.get_item_id(index) - 1
		_rebuild_groups())
	main_row.add_child(_main_picker)
	column.add_child(main_row)
	var hint := Label.new()
	hint.text = "Podem sair no grupo:"
	hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	column.add_child(hint)
	var checks := GridContainer.new()
	checks.columns = 2
	for base: int in RockGenerator.BASE_NAMES:
		var check := CheckBox.new()
		check.text = RockGenerator.BASE_NAMES[base]
		check.focus_mode = Control.FOCUS_NONE
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		check.toggled.connect(_on_base_toggled.bind(base))
		_base_checks[base] = check
		checks.add_child(check)
	column.add_child(checks)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	var again := Button.new()
	again.text = "Regerar  (R)"
	again.focus_mode = Control.FOCUS_NONE
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(regenerate)
	buttons.add_child(again)
	var reset := Button.new()
	reset.text = "Padrões"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(_reset)
	buttons.add_child(reset)
	outer.add_child(buttons)
	_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seed_label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_seed_label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 3)
	outer.add_child(_seed_label)
	_show_params()


func _add_section(column: VBoxContainer, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", UiStyle.ACCENT.lerp(Color.WHITE, 0.4))
	column.add_child(label)


## Um parâmetro de um número só: nome e valor em cima, barra embaixo.
func _add_slider(column: VBoxContainer, key: String, text: String, low: float, high: float,
		step: float, format: String) -> void:
	var slider := _slider_row(column, text, low, high, step, format)
	slider.value_changed.connect(func(value: float) -> void:
		params[key] = value
		_rebuild_groups())
	_sliders[key] = [slider]


## Um parâmetro de faixa (mínimo e máximo): duas barras que não deixam o mínimo passar do
## máximo.
func _add_range(column: VBoxContainer, key: String, text: String, low: float, high: float,
		step: float, format: String) -> void:
	var low_slider := _slider_row(column, text + " (mín.)", low, high, step, format)
	var high_slider := _slider_row(column, text + " (máx.)", low, high, step, format)
	var apply := func(_value: float) -> void:
		var pair := Vector2(low_slider.value, high_slider.value)
		params[key] = Vector2i(pair) if params[key] is Vector2i else pair
		_rebuild_groups()
	low_slider.value_changed.connect(func(value: float) -> void:
		if value > high_slider.value:
			high_slider.value = value
		apply.call(value))
	high_slider.value_changed.connect(func(value: float) -> void:
		if value < low_slider.value:
			low_slider.value = value
		apply.call(value))
	_sliders[key] = [low_slider, high_slider]


func _slider_row(column: VBoxContainer, text: String, low: float, high: float, step: float,
		format: String) -> HSlider:
	var top := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	top.add_child(name_label)
	var value_label := Label.new()
	value_label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	value_label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	top.add_child(value_label)
	column.add_child(top)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = format % value)
	slider.set_meta("show", func() -> void: value_label.text = format % slider.value)
	column.add_child(slider)
	return slider


func _on_base_toggled(on: bool, base: int) -> void:
	var bases: Array = params.bases
	if on and not bases.has(base):
		bases.append(base)
	elif not on:
		# Sempre fica pelo menos uma pedra-base marcada.
		if bases.size() == 1 and bases[0] == base:
			_base_checks[base].set_pressed_no_signal(true)
			return
		bases.erase(base)
	_rebuild_groups()


## Põe os controles nos valores de `params`, sem disparar a regeração em cada um.
func _show_params() -> void:
	for key: String in _sliders:
		var sliders: Array = _sliders[key]
		var value = params[key]
		if sliders.size() == 1:
			sliders[0].set_value_no_signal(value)
		else:
			sliders[0].set_value_no_signal(value.x)
			sliders[1].set_value_no_signal(value.y)
		for slider: HSlider in sliders:
			slider.get_meta("show").call()
	for base: int in _base_checks:
		_base_checks[base].set_pressed_no_signal(params.bases.has(base))
	_main_picker.select(_main_picker.get_item_index(params.main + 1))


func _reset() -> void:
	params = RockGenerator.DEFAULT_PARAMS.duplicate(true)
	_show_params()
	_rebuild_groups()
