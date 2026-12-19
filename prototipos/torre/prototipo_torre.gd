extends "res://scripts/dev_teste.gd"
## Protótipo da torre procedural (prototipos/torre/prototipo_torre.tscn, na página Protótipos do
## menu de mundos): o chão em grade do modo desenvolvedor com uma torre montada pelo
## TowerBuilder na frente do jogador, com a porta virada para ele. O painel da direita tem
## todos os parâmetros do TowerBuilder.SCHEMA; mexer num deles monta a torre de novo na hora.
## "Sortear torre" sorteia parâmetros e semente; "Nova semente" mantém os parâmetros e troca só
## os detalhes (larguras dos blocos, janelas, lado do desabamento, musgo). A torre tem colisão:
## dá para subir a escada e entrar. Nada é salvo; Esc volta ao menu de mundos.

## A torre fica a esta distância à frente de onde o jogador nasce (-Z).
const TOWER_DISTANCE := 34.0
const PANEL_WIDTH := 390.0
## Espera depois da última mudança antes de montar de novo: arrastar um controle não monta a
## torre a cada passo dele.
const REBUILD_DELAY := 0.12

var _values := TowerBuilder.defaults()
var _seed := 1
var _tower := MeshInstance3D.new()
## Hera, capim e flores: sem colisão e sem sombra, como no mundo.
var _vegetation := MeshInstance3D.new()
var _body := StaticBody3D.new()
var _shape := CollisionShape3D.new()
var _material := ShaderMaterial.new()
var _setters: Dictionary = {}
var _seed_box := SpinBox.new()
var _info := Label.new()
var _warning := Label.new()
var _rebuild_timer := -1.0


func _init() -> void:
	ground_size = 400.0


func _setup_test() -> void:
	# O mesmo material das torres do mundo: prop_toon com contorno só na silhueta.
	_material.shader = preload("res://shaders/prop_toon.gdshader")
	_material.set_shader_parameter("silhouette_only", true)
	_tower.name = "Torre"
	_tower.position = Vector3(0.0, 0.0, -TOWER_DISTANCE)
	add_child(_tower)
	_vegetation.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tower.add_child(_vegetation)
	_body.add_child(_shape)
	_tower.add_child(_body)
	_build_panel()
	_rebuild()


func _process(delta: float) -> void:
	if _rebuild_timer < 0.0:
		return
	_rebuild_timer -= delta
	if _rebuild_timer < 0.0:
		_rebuild()


## A faixa do modo desenvolvedor fica centrada na parte da tela que o painel não cobre.
func _build_hud() -> void:
	super()
	var layer := get_child(get_child_count() - 1) as CanvasLayer
	var hud := layer.get_child(0) as Control
	hud.offset_left -= PANEL_WIDTH * 0.5
	hud.offset_right -= PANEL_WIDTH * 0.5


func _hud_title() -> String:
	return "Protótipo: torre procedural"


func _hud_hint() -> String:
	return "%s andar  ·  %s voar  ·  painel à direita: parâmetros e sortear  ·  " \
			% [GameSettings.move_keys_name(), GameSettings.key_name("toggle_fly")] \
			+ "Esc volta aos mundos"


func _rebuild() -> void:
	var started := Time.get_ticks_usec()
	var result := TowerBuilder.build(_values, _seed)
	var mesh: ArrayMesh = result.mesh
	mesh.surface_set_material(0, _material)
	_tower.mesh = mesh
	var vegetation: ArrayMesh = result.vegetation
	if vegetation != null:
		vegetation.surface_set_material(0, _material)
	_vegetation.mesh = vegetation
	_shape.shape = mesh.create_trimesh_shape()
	assert(_shape.shape != null, "Torre sem colisão")
	var took := (Time.get_ticks_usec() - started) / 1000.0
	_info.text = "%d blocos  ·  %d triângulos  ·  %.1f m de altura  ·  montada em %.0f ms" \
			% [result.blocks, result.triangles, result.height, took]
	var warnings: PackedStringArray = result.warnings
	_warning.text = "\n".join(warnings)
	_warning.visible = not warnings.is_empty()


func _schedule() -> void:
	_rebuild_timer = REBUILD_DELAY


func _set_value(key: String, value: Variant) -> void:
	_values[key] = value
	_schedule()


func _randomize() -> void:
	_seed = randi() % 1000000
	_values = TowerBuilder.random_params(_seed, _values)
	_refresh_controls()
	_rebuild()


func _new_seed() -> void:
	_seed = randi() % 1000000
	_refresh_controls()
	_rebuild()


func _reset() -> void:
	_values = TowerBuilder.defaults()
	_seed = 1
	_refresh_controls()
	_rebuild()


## Põe os valores atuais nos controles sem disparar uma nova montagem por controle.
func _refresh_controls() -> void:
	_seed_box.set_value_no_signal(_seed)
	for key: String in _setters:
		(_setters[key] as Callable).call(_values[key])


# ---------- painel ----------

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = UiStyle.make_theme()
	var style := UiStyle.box(UiStyle.PANEL, 0)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -PANEL_WIDTH
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var title := Label.new()
	title.text = "Torre procedural"
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)

	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	column.add_child(seed_row)
	var seed_label := Label.new()
	seed_label.text = "Semente"
	seed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_row.add_child(seed_label)
	_seed_box.min_value = 0
	_seed_box.max_value = 999999
	_seed_box.custom_minimum_size.x = 130
	_seed_box.value = _seed
	_seed_box.value_changed.connect(func(value: float) -> void:
		_seed = int(value)
		# Devolve o teclado ao jogo depois de digitar a semente.
		_seed_box.get_line_edit().release_focus()
		_schedule())
	seed_row.add_child(_seed_box)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	column.add_child(buttons)
	_button(buttons, "Sortear torre", _randomize, true)
	_button(buttons, "Nova semente", _new_seed, false)
	_button(buttons, "Padrão", _reset, false)

	_info.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_info.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 3)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_info)
	_warning.add_theme_color_override("font_color", UiStyle.ACCENT)
	_warning.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning.visible = false
	column.add_child(_warning)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var group := ""
	for entry in TowerBuilder.SCHEMA:
		if entry.group != group:
			group = entry.group
			var header := Label.new()
			header.text = group
			header.add_theme_color_override("font_color", UiStyle.ACCENT)
			if list.get_child_count() > 0:
				header.custom_minimum_size.y = 34
				header.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			list.add_child(header)
		if entry.has("options"):
			_add_option(list, entry)
		elif entry.default is bool:
			_add_check(list, entry)
		else:
			_add_slider(list, entry)


func _button(parent: Control, text: String, action: Callable, primary: bool) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if primary:
		button.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.ACCENT.darkened(0.3), 8))
		button.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.ACCENT.darkened(0.15), 8))
	button.pressed.connect(action)
	parent.add_child(button)


func _row_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	return label


func _add_slider(parent: Control, entry: Dictionary) -> void:
	var key: String = entry.key
	var whole: bool = entry.step == 1
	var top := HBoxContainer.new()
	parent.add_child(top)
	var label := _row_label(entry.label)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(label)
	var value_label := _row_label("")
	value_label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	top.add_child(value_label)
	var slider := HSlider.new()
	slider.min_value = entry.min
	slider.max_value = entry.max
	slider.step = entry.step
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size.y = 18
	parent.add_child(slider)
	var show := func(value: float) -> void:
		value_label.text = str(int(value)) if whole else "%.2f" % value
	slider.value_changed.connect(func(value: float) -> void:
		show.call(value)
		_set_value(key, int(value) if whole else value))
	_setters[key] = func(value: Variant) -> void:
		slider.set_value_no_signal(float(value))
		show.call(float(value))
	_setters[key].call(_values[key])


func _add_check(parent: Control, entry: Dictionary) -> void:
	var key: String = entry.key
	var check := CheckBox.new()
	check.text = entry.label
	check.focus_mode = Control.FOCUS_NONE
	check.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	check.toggled.connect(func(on: bool) -> void: _set_value(key, on))
	parent.add_child(check)
	_setters[key] = func(value: Variant) -> void: check.set_pressed_no_signal(bool(value))
	_setters[key].call(_values[key])


func _add_option(parent: Control, entry: Dictionary) -> void:
	var key: String = entry.key
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := _row_label(entry.label)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	for text: String in entry.options:
		option.add_item(text)
	option.item_selected.connect(func(index: int) -> void: _set_value(key, index))
	row.add_child(option)
	_setters[key] = func(value: Variant) -> void: option.select(int(value))
	_setters[key].call(_values[key])
