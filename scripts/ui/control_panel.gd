class_name ControlPanel
extends CanvasLayer
## Menu lateral. Os controles são montados a partir de TerrainParams.schema().
## Tab esconde o menu.

const WIDTH := 372.0
const FONT_SIZE := 13
const NEIGHBOR_NAMES: Dictionary = {
	Vector2i(0, -1): "N", Vector2i(1, 0): "L", Vector2i(0, 1): "S", Vector2i(-1, 0): "O",
}

var params: TerrainParams
var manager: ChunkManager
var player: TestPlayer

var _root := PanelContainer.new()
var _stats := Label.new()
var _chunk_info := Label.new()
var _map := TextureRect.new()
var _marker := ColorRect.new()
var _map_center := Vector2.ZERO
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _checks: Dictionary = {}
var _options: Dictionary = {}


func setup(terrain_params: TerrainParams, chunk_manager: ChunkManager, test_player: TestPlayer) -> void:
	params = terrain_params
	manager = chunk_manager
	player = test_player
	manager.map_ready.connect(_on_map_ready)
	params.changed.connect(_on_param_changed)
	_build()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_TAB:
		_root.visible = not _root.visible


func _build() -> void:
	_root.anchor_bottom = 1.0
	_root.offset_right = WIDTH
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.1, 0.12, 0.15, 0.94)
	_root.add_theme_stylebox_override("panel", background)
	add_child(_root)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	_root.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)

	_stats.add_theme_font_size_override("font_size", FONT_SIZE)
	column.add_child(_stats)

	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 8)
	column.add_child(map_row)
	_map.custom_minimum_size = Vector2.ONE * ChunkManager.MAP_SIZE
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	map_row.add_child(_map)
	_marker.size = Vector2(5, 5)
	_marker.color = Color(1, 0.15, 0.15)
	_map.add_child(_marker)
	_chunk_info.add_theme_font_size_override("font_size", FONT_SIZE - 1)
	_chunk_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chunk_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_row.add_child(_chunk_info)

	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	_add_button(buttons, "Nova seed", func() -> void:
		params.set_value("seed", float(randi_range(0, 999999)))
		_refresh_controls())
	_add_button(buttons, "Padrões", func() -> void:
		params.reset()
		_refresh_controls()
		_apply_everything())
	_add_button(buttons, "Salvar", params.save_to_disk)
	_add_button(buttons, "Carregar", func() -> void:
		if params.load_from_disk():
			_refresh_controls()
			_apply_everything())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	var section: VBoxContainer = null
	var current_group := ""
	for entry: Dictionary in TerrainParams.schema():
		if entry.group != current_group:
			current_group = entry.group
			section = _add_section(list, current_group)
		if entry.has("options"):
			_add_option(section, entry)
		elif entry.default is bool:
			_add_check(section, entry)
		else:
			_add_slider(section, entry)


func _add_button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	button.pressed.connect(action)
	parent.add_child(button)


func _add_section(parent: Control, title: String) -> VBoxContainer:
	var header := Button.new()
	header.toggle_mode = true
	header.text = "▸ " + title
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.focus_mode = Control.FOCUS_NONE
	parent.add_child(header)
	var body := VBoxContainer.new()
	body.visible = false
	parent.add_child(body)
	header.toggled.connect(func(open: bool) -> void:
		body.visible = open
		header.text = ("▾ " if open else "▸ ") + title)
	return body


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.tooltip_text = text
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.clip_text = true
	label.custom_minimum_size.x = 158
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	return label


func _add_slider(parent: Control, entry: Dictionary) -> void:
	var key: String = entry.key
	var row := HBoxContainer.new()
	row.add_child(_label(entry.label))
	var slider := HSlider.new()
	slider.min_value = entry.min
	slider.max_value = entry.max
	slider.step = entry.step
	slider.value = params.values[key]
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size.x = 52
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.add_theme_font_size_override("font_size", FONT_SIZE)
	row.add_child(value)
	parent.add_child(row)
	_sliders[key] = slider
	_value_labels[key] = value
	_update_value_label(key)
	slider.value_changed.connect(func(new_value: float) -> void:
		params.set_value(key, new_value)
		_update_value_label(key))


func _update_value_label(key: String) -> void:
	var slider: HSlider = _sliders[key]
	var label: Label = _value_labels[key]
	label.text = String.num(slider.value, maxi(_decimals(slider.step), 0))


func _decimals(step: float) -> int:
	var count := 0
	while step < 0.999 and count < 5:
		step *= 10.0
		count += 1
	return count


func _add_check(parent: Control, entry: Dictionary) -> void:
	var key: String = entry.key
	var check := CheckBox.new()
	check.text = entry.label
	check.button_pressed = params.values[key]
	check.focus_mode = Control.FOCUS_NONE
	check.add_theme_font_size_override("font_size", FONT_SIZE)
	parent.add_child(check)
	_checks[key] = check
	check.toggled.connect(func(on: bool) -> void: params.set_value(key, on))


func _add_option(parent: Control, entry: Dictionary) -> void:
	var key: String = entry.key
	var row := HBoxContainer.new()
	row.add_child(_label(entry.label))
	var option := OptionButton.new()
	for text: String in entry.options:
		option.add_item(text)
	option.selected = params.values[key]
	option.focus_mode = Control.FOCUS_NONE
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.add_theme_font_size_override("font_size", FONT_SIZE)
	row.add_child(option)
	parent.add_child(row)
	_options[key] = option
	option.item_selected.connect(func(index: int) -> void: params.set_value(key, index))


func _refresh_controls() -> void:
	for key: String in _sliders:
		_sliders[key].set_value_no_signal(params.values[key])
		_update_value_label(key)
	for key: String in _checks:
		_checks[key].set_pressed_no_signal(params.values[key])
	for key: String in _options:
		_options[key].selected = params.values[key]


func _apply_everything() -> void:
	params.changed.emit("", TerrainParams.Scope.RESET)
	params.changed.emit("", TerrainParams.Scope.VISUAL)


## A roda do mouse muda a distância da câmera por fora do menu.
func _on_param_changed(key: String, _scope: int) -> void:
	if _sliders.has(key):
		_sliders[key].set_value_no_signal(params.values[key])
		_update_value_label(key)


func _on_map_ready(texture: ImageTexture, center: Vector2) -> void:
	_map.texture = texture
	_map_center = center


func _process(_delta: float) -> void:
	if params == null or not _root.visible:
		return
	var position_3d := player.global_position
	_stats.text = "FPS %d   Chunks %d   Na fila %d\nX %.0f  Y %.0f  Z %.0f   %s" % [
		Engine.get_frames_per_second(), manager.chunks.size(), manager.pending_count(),
		position_3d.x, position_3d.y, position_3d.z,
		"voando" if player.flying else "andando",
	]
	var scale := ChunkManager.MAP_UNITS_PER_PIXEL
	var offset := (Vector2(position_3d.x, position_3d.z) - _map_center) / scale
	_marker.position = Vector2.ONE * ChunkManager.MAP_SIZE * 0.5 + offset - _marker.size * 0.5
	_chunk_info.text = _describe_chunk()


func _side_name(offset: Vector2i) -> String:
	var north_south: String = NEIGHBOR_NAMES.get(Vector2i(0, offset.y), "")
	var east_west: String = NEIGHBOR_NAMES.get(Vector2i(offset.x, 0), "")
	return north_south + east_west


## O que o chunk atual sabe dele e dos vizinhos.
func _describe_chunk() -> String:
	var chunk := manager.chunk_at(player.global_position.x, player.global_position.z)
	if chunk == null:
		return "Carregando..."
	var lines: PackedStringArray = [
		"Chunk %d, %d" % [chunk.coord.x, chunk.coord.y],
		"Bioma: " + WorldGen.BIOME_NAMES[chunk.biome],
	]
	for offset: Vector2i in NEIGHBOR_NAMES:
		var other: TerrainChunk = manager.chunks.get(chunk.coord + offset)
		if other != null:
			lines.append("%s: %s" % [NEIGHBOR_NAMES[offset], WorldGen.BIOME_NAMES[other.biome]])
	for port: Dictionary in chunk.ports:
		if port.from == chunk.coord:
			lines.append("Rio sai por %s, %s a %.0f m" % [
				_side_name(port.to - chunk.coord), port.goal, port.distance,
			])
			break
	return "\n".join(lines)
