class_name ControlPanel
extends CanvasLayer
## Painel do desenvolvedor. Os controles são montados a partir de TerrainParams.schema(), em
## quatro abas: terreno, vegetação, quero-quero e estruturas. A quinta, Criar, põe objetos no
## mundo (scripts/ui/resource_spawner.gd). Só aparece com o modo desenvolvedor ligado no menu de
## pausa, e aí a tecla da ação "dev_panel" (F1) esconde e mostra.
##
## A ajuda das teclas, no canto de baixo, aparece sempre. O botão Ocultar dela ou a tecla da ação
## "keys_help" (H) troca a ajuda por um botão pequeno que a mostra de novo; a escolha fica gravada
## nas configurações.

const WIDTH := 372.0
## Altura da ajuda das teclas acima do pé da tela com o painel aberto: passa da hotbar.
const KEYS_ABOVE_HOTBAR := 96.0
const FONT_SIZE := 13
const NEIGHBOR_NAMES: Dictionary = {
	Vector2i(0, -1): "N", Vector2i(1, 0): "L", Vector2i(0, 1): "S", Vector2i(-1, 0): "O",
}
const BIG_MAP_ZOOM := 1.4
const BIG_MAP_MIN_UNITS := 6.0
const BIG_MAP_MAX_UNITS := 96.0
const ARROW_SHAPE := [Vector2(0, -8), Vector2(6, 7), Vector2(0, 3), Vector2(-6, 7)]
## Grupo do schema que vai para a aba Vegetação, com os submenus virando seções.
const VEGETATION_GROUP := "Vegetação e rochas"
## Grupo do schema que vai para a aba Quero-quero.
const BIRD_GROUP := "Quero-quero"
## Grupo do schema que vai para a aba Estruturas (sessão Estruturas).
const STRUCTURES_GROUP := "Estruturas"

var params: TerrainParams
var manager: ChunkManager
var player: TestPlayer
## Cria objetos no mundo (scripts/ui/resource_spawner.gd); a cena põe antes do setup.
var spawner: ResourceSpawner
## Guarda se a ajuda das teclas está à mostra; a cena põe antes do setup.
var settings: GameSettings

var _root := PanelContainer.new()
var _stats := Label.new()
var _chunk_info := Label.new()
var _map := TextureRect.new()
var _arrow := _make_arrow()
var _map_center := Vector2.ZERO
var _notice := Label.new()
var _sections: Dictionary = {}
var _big_overlay := ColorRect.new()
var _big_map := TextureRect.new()
var _big_arrow := _make_arrow()
var _big_caption := Label.new()
var _big_center := Vector2.ZERO
var _big_units := 24.0
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _checks: Dictionary = {}
var _options: Dictionary = {}
var _colors: Dictionary = {}
var _keys_help := Label.new()
var _keys_box := PanelContainer.new()
var _keys_hide := Button.new()
## Fica no lugar da ajuda quando ela está escondida.
var _keys_show := Button.new()
var _dev_mode := false


func setup(terrain_params: TerrainParams, chunk_manager: ChunkManager, test_player: TestPlayer) -> void:
	params = terrain_params
	manager = chunk_manager
	player = test_player
	manager.map_ready.connect(_on_map_ready)
	manager.big_map_ready.connect(_on_big_map_ready)
	params.changed.connect(_on_param_changed)
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if _dev_mode and event.is_action_pressed("dev_panel"):
		_root.visible = not _root.visible
		_place_keys_help()
	elif event.is_action_pressed("keys_help"):
		_set_keys_help(not settings.keys_help)


func is_open() -> bool:
	return _root.visible


## Liga o painel junto com o modo desenvolvedor. Desligado, só a ajuda das teclas fica.
func set_dev_mode(on: bool) -> void:
	_dev_mode = on
	_root.visible = on
	if not on:
		_set_big_map_open(false)
	refresh_keys_help()
	_place_keys_help()


## A ajuda mostra as teclas atuais, que o jogador pode trocar no menu de pausa.
func refresh_keys_help() -> void:
	var lines: Array[String] = [
		"%s  andar" % GameSettings.move_keys_name(),
		"%s  correr" % GameSettings.key_name("sprint"),
		"%s  pular / subir no voo" % GameSettings.key_name("jump"),
		"%s  descer no voo" % GameSettings.key_name("descend"),
		"%s  ligar ou desligar o voo" % GameSettings.key_name("toggle_fly"),
		"%s  voltar ao início" % GameSettings.key_name("respawn"),
		"%s  montar no quero-quero / usar estação de trabalho" % GameSettings.key_name("mount"),
		"%s  planar no quero-quero" % GameSettings.key_name("glide"),
		"%s  golpear árvore ou pedra / cavar com a pá / aterrar com terra" \
				% GameSettings.key_name("attack"),
		"%s  inventário" % GameSettings.key_name("inventory"),
		"%s  mapa" % GameSettings.key_name("map"),
		"1 a 9 ou roda  espaço da hotbar",
		"%s  usar item da hotbar" % GameSettings.key_name("use_item"),
		"Botão direito  girar a câmera",
		"%s + roda  zoom" % GameSettings.key_name("zoom_modifier"),
		"Esc  menu",
	]
	if _dev_mode:
		lines.append("%s  esconder o painel" % GameSettings.key_name("dev_panel"))
	_keys_help.text = "\n".join(lines)
	_keys_hide.text = "Ocultar  %s" % GameSettings.key_name("keys_help")
	_keys_show.text = "Teclas  %s" % GameSettings.key_name("keys_help")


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
	_map.clip_contents = true
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	_map.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_map.tooltip_text = "Clique para ampliar"
	_map.gui_input.connect(_on_map_input)
	map_row.add_child(_map)
	_map.add_child(_arrow)
	_chunk_info.add_theme_font_size_override("font_size", FONT_SIZE - 1)
	_chunk_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chunk_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_row.add_child(_chunk_info)

	_build_teleports(column)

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

	# Duas linhas de abas: as cinco numa linha só não cabem na largura do painel.
	var tabs := GridContainer.new()
	tabs.columns = 3
	tabs.add_theme_constant_override("h_separation", 3)
	tabs.add_theme_constant_override("v_separation", 3)
	column.add_child(tabs)
	var tab_group := ButtonGroup.new()
	var terrain_list := _add_tab(column, tabs, tab_group, "Terreno")
	var vegetation_list := _add_tab(column, tabs, tab_group, "Vegetação")
	var bird_list := _add_tab(column, tabs, tab_group, "Quero-quero")
	var structures_list := _add_tab(column, tabs, tab_group, "Estruturas")
	_build_spawner(_add_tab(column, tabs, tab_group, "Criar"))
	tabs.get_child(0).button_pressed = true

	for entry: Dictionary in TerrainParams.schema():
		var group: String = entry.group
		var list := terrain_list
		if group.begins_with(VEGETATION_GROUP + "/"):
			list = vegetation_list
			group = group.trim_prefix(VEGETATION_GROUP + "/")
		elif group.begins_with(BIRD_GROUP + "/"):
			list = bird_list
			group = group.trim_prefix(BIRD_GROUP + "/")
		elif group.begins_with(STRUCTURES_GROUP + "/"):
			list = structures_list
			group = group.trim_prefix(STRUCTURES_GROUP + "/")
		var section := _section_for(list, group)
		if entry.has("options"):
			_add_option(section, entry)
		elif entry.default is bool:
			_add_check(section, entry)
		elif entry.default is Color:
			_add_color(section, entry)
		else:
			_add_slider(section, entry)
	if structures_list.get_child_count() == 0:
		_add_empty_state(structures_list, "Nenhuma estrutura configurável ainda",
				"Os parâmetros das ruínas, marcos e pontos de interesse aparecem aqui quando o " +
				"gerador de estruturas existir.")

	_build_keys_help()
	_build_big_map()


## Aba ainda sem parâmetros: título e explicação centralizados, em vez de uma lista em branco.
func _add_empty_state(list: Control, title: String, text: String) -> void:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	list.add_child(box)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 40
	box.add_child(spacer)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", FONT_SIZE + 2)
	box.add_child(heading)
	var body := Label.new()
	body.text = text
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = WIDTH - 60
	body.add_theme_font_size_override("font_size", FONT_SIZE)
	body.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78))
	box.add_child(body)


## Botão da aba e a lista de controles que ele mostra. Só a lista da aba marcada aparece.
func _add_tab(column: Control, tabs: Control, group: ButtonGroup, title: String) -> VBoxContainer:
	var button := Button.new()
	button.text = title
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", FONT_SIZE + 1)
	tabs.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.visible = false
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	button.toggled.connect(func(open: bool) -> void: scroll.visible = open)
	return list


## Aba Criar: um botão por tipo de objeto do mundo. O botão do tipo escolhido fica marcado
## enquanto o fantasma está na mira; clicar de novo sai.
func _build_spawner(body: Control) -> void:
	var hint := _label("Escolha e clique no mundo para colocar. Não fica salvo.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.clip_text = false
	hint.custom_minimum_size.x = 0
	hint.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78))
	body.add_child(hint)
	var buttons: Dictionary = {}
	for group: Array in ResourceSpawner.GROUPS:
		body.add_child(_label(group[0]))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 3)
		grid.add_theme_constant_override("v_separation", 3)
		body.add_child(grid)
		for kind: int in group[1]:
			var button := Button.new()
			button.text = ResourceSpawner.NAMES[kind]
			button.toggle_mode = true
			button.focus_mode = Control.FOCUS_NONE
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override("font_size", FONT_SIZE - 1)
			button.pressed.connect(spawner.choose.bind(kind))
			grid.add_child(button)
			buttons[kind] = button
	spawner.kind_changed.connect(func(chosen: int) -> void:
		for kind: int in buttons:
			(buttons[kind] as Button).set_pressed_no_signal(kind == chosen))


## Um botão por bioma, na cor dele no mapa.
func _build_teleports(parent: Control) -> void:
	var title := Label.new()
	title.text = "Teleportar para"
	title.add_theme_font_size_override("font_size", FONT_SIZE)
	parent.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	parent.add_child(row)
	for biome in WorldGen.BIOME_COUNT:
		var button := Button.new()
		button.text = WorldGen.BIOME_NAMES[biome]
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", FONT_SIZE - 2)
		button.add_theme_color_override("font_color", Color(0.05, 0.07, 0.1))
		button.add_theme_color_override("font_hover_color", Color(0.05, 0.07, 0.1))
		button.add_theme_color_override("font_pressed_color", Color(0.05, 0.07, 0.1))
		var color := WorldGen.BIOME_MAP_COLORS[biome].lightened(0.15)
		for state: String in ["normal", "hover", "pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = color.lightened(0.2) if state == "hover" else color
			style.set_corner_radius_all(3)
			style.content_margin_top = 4
			style.content_margin_bottom = 4
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(_teleport_to_biome.bind(biome))
		row.add_child(button)
	var places := HBoxContainer.new()
	places.add_theme_constant_override("separation", 3)
	parent.add_child(places)
	_add_button(places, "Cachoeira mais próxima", _teleport_to_fall)
	_add_button(places, "Estrutura mais próxima", _teleport_to_structure)
	_notice.add_theme_font_size_override("font_size", FONT_SIZE - 1)
	_notice.add_theme_color_override("font_color", Color(1.0, 0.75, 0.4))
	_notice.visible = false
	parent.add_child(_notice)


func _teleport_to_biome(biome: int) -> void:
	var position_3d := player.global_position
	var world := manager.world
	var here := world.biome_of(world.cell_of(position_3d.x, position_3d.z))
	# Já dentro do bioma, o clique leva para outra área dele.
	var first_ring := 3 if here == biome else 1
	var point: Variant = world.find_biome(biome, position_3d.x, position_3d.z, first_ring)
	if point == null:
		_show_notice("%s não existe por perto. Confira a quantidade nos biomas." \
				% WorldGen.BIOME_NAMES[biome])
		return
	_show_notice("")
	player.teleport_to(point)


func _teleport_to_fall() -> void:
	var rivers := manager.world.rivers
	var position_3d := player.global_position
	var fall: Variant = null
	if rivers != null:
		fall = rivers.nearest_fall(Vector2(position_3d.x, position_3d.z))
	if fall == null:
		_show_notice("Nenhuma cachoeira encontrada nesta área.")
		return
	_show_notice("")
	player.teleport_to(Vector2(fall.x, fall.z))


## Cai na frente da porta, a 10 m, e não em cima da estrutura. Numa área nova a busca pode
## levar alguns segundos, porque calcula os rios antes (scripts/structures/structure_sites.gd).
func _teleport_to_structure() -> void:
	var structures := manager.world.structures
	assert(structures != null, "WorldGen sem estruturas")
	var position_3d := player.global_position
	var site: Variant = structures.nearest(Vector2(position_3d.x, position_3d.z), 8)
	if site == null:
		_show_notice("Nenhuma estrutura encontrada nesta área.")
		return
	_show_notice("")
	var door := Basis(Vector3.UP, site.angle) * Vector3(0, 0, 1)
	player.teleport_to(Vector2(site.x, site.z) + Vector2(door.x, door.z) * 10.0)


func _show_notice(text: String) -> void:
	_notice.text = text
	_notice.visible = not text.is_empty()


func _build_keys_help() -> void:
	assert(settings != null, "ControlPanel sem settings: a cena põe antes do setup")
	var box := _keys_box
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.1, 0.12, 0.15, 0.6)
	background.set_corner_radius_all(4)
	background.set_content_margin_all(8)
	box.add_theme_stylebox_override("panel", background)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	box.add_child(column)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(header)
	var title := Label.new()
	title.text = "Teclas"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", FONT_SIZE)
	title.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78))
	header.add_child(title)
	_style_keys_button(_keys_hide)
	_keys_hide.pressed.connect(_set_keys_help.bind(false))
	header.add_child(_keys_hide)
	_keys_help.add_theme_font_size_override("font_size", FONT_SIZE - 1)
	column.add_child(_keys_help)
	_style_keys_button(_keys_show)
	_keys_show.pressed.connect(_set_keys_help.bind(true))
	for control: Control in [box, _keys_show]:
		control.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		control.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		control.grow_vertical = Control.GROW_DIRECTION_BEGIN
		control.offset_left = -12
		control.offset_right = -12
		add_child(control)
	_set_keys_help(settings.keys_help)


## Botão pequeno no mesmo fundo translúcido da ajuda, para não pesar sobre o jogo.
func _style_keys_button(button: Button) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", FONT_SIZE - 1)
	for state: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.1, 0.12, 0.15, 0.6) if state == "normal" \
				else Color(0.22, 0.26, 0.32, 0.85)
		style.set_corner_radius_all(4)
		style.content_margin_left = 8
		style.content_margin_right = 8
		style.content_margin_top = 3
		style.content_margin_bottom = 3
		button.add_theme_stylebox_override(state, style)


func _set_keys_help(on: bool) -> void:
	if on != settings.keys_help:
		settings.set_keys_help(on)
	_keys_box.visible = on
	_keys_show.visible = not on
	_place_keys_help()


## Com o painel aberto a hotbar vai para a direita (scripts/ui/hotbar.gd) e a ajuda sobe para
## ficar acima dela.
func _place_keys_help() -> void:
	var lift := -KEYS_ABOVE_HOTBAR if _root.visible else -12.0
	for control: Control in [_keys_box, _keys_show]:
		control.offset_top = lift
		control.offset_bottom = lift


## Mapa grande por cima de tudo. Clicar fecha e a roda do mouse muda a escala.
func _build_big_map() -> void:
	_big_overlay.color = Color(0, 0, 0, 0.6)
	_big_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_big_overlay.visible = false
	_big_overlay.gui_input.connect(_on_big_map_input)
	add_child(_big_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_overlay.add_child(center)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	_big_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_big_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_map.clip_contents = true
	column.add_child(_big_map)
	_big_map.add_child(_big_arrow)
	_big_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big_caption.add_theme_font_size_override("font_size", FONT_SIZE)
	column.add_child(_big_caption)


func _on_map_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		_set_big_map_open(true)


func _on_big_map_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null:
		return
	# O mapa ampliado cobre a tela: nada que acontece em cima dele chega ao jogo.
	_big_overlay.accept_event()
	if not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_LEFT:
			_set_big_map_open(false)
		MOUSE_BUTTON_WHEEL_UP:
			_zoom_big_map(1.0 / BIG_MAP_ZOOM)
		MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_big_map(BIG_MAP_ZOOM)


func _zoom_big_map(factor: float) -> void:
	manager.big_map_units = clampf(manager.big_map_units * factor, BIG_MAP_MIN_UNITS, BIG_MAP_MAX_UNITS)


func _set_big_map_open(open: bool) -> void:
	_big_overlay.visible = open
	manager.big_map_open = open
	if open:
		var side := minf(get_viewport().get_visible_rect().size.y - 70.0, 760.0)
		_big_map.custom_minimum_size = Vector2.ONE * side
		if _big_map.texture == null:
			# Enquanto o mapa grande é gerado, mostra o pequeno esticado.
			_big_map.texture = _map.texture
			_big_center = _map_center
			_big_units = ChunkManager.MAP_UNITS_PER_PIXEL * ChunkManager.MAP_SIZE \
					/ ChunkManager.BIG_MAP_SIZE


func _on_big_map_ready(texture: ImageTexture, center: Vector2, units_per_pixel: float) -> void:
	_big_map.texture = texture
	_big_center = center
	_big_units = units_per_pixel


func _make_arrow() -> Polygon2D:
	var arrow := Polygon2D.new()
	arrow.polygon = PackedVector2Array(ARROW_SHAPE)
	arrow.color = Color(1.0, 0.15, 0.12)
	var outline := Polygon2D.new()
	var bigger := PackedVector2Array()
	for point: Vector2 in ARROW_SHAPE:
		bigger.append(point * 1.45)
	outline.polygon = bigger
	outline.color = Color.WHITE
	outline.show_behind_parent = true
	arrow.add_child(outline)
	return arrow


## Coloca a seta no mapa. `span` é quantas unidades do mundo cabem na largura dele.
func _place_arrow(arrow: Polygon2D, map: Control, center: Vector2, span: float) -> void:
	var position_3d := player.global_position
	var offset := (Vector2(position_3d.x, position_3d.z) - center) / span
	arrow.position = map.size * (Vector2.ONE * 0.5 + offset)
	# A seta aponta para onde a câmera olha. O mapa tem o norte para cima, e girar a câmera
	# para a esquerda (yaw maior) gira a seta no sentido anti-horário.
	arrow.rotation = -player.rig.yaw


func _add_button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	button.pressed.connect(action)
	parent.add_child(button)


## Corpo da seção "Grupo" ou do submenu "Grupo/Sub", criando na primeira vez. Cada aba tem
## as próprias seções, então dois grupos com o mesmo nome em abas diferentes não se misturam.
func _section_for(list: Control, path: String) -> VBoxContainer:
	var key := "%d:%s" % [list.get_instance_id(), path]
	if _sections.has(key):
		return _sections[key]
	var names := path.split("/")
	var section: VBoxContainer
	if names.size() == 1:
		section = _add_section(list, path, false)
	else:
		var holder := MarginContainer.new()
		holder.add_theme_constant_override("margin_left", 12)
		_section_for(list, names[0]).add_child(holder)
		var column := VBoxContainer.new()
		holder.add_child(column)
		section = _add_section(column, names[1], true)
	_sections[key] = section
	return section


func _add_section(parent: Control, title: String, nested: bool) -> VBoxContainer:
	var header := Button.new()
	header.toggle_mode = true
	header.text = "▸ " + title
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.focus_mode = Control.FOCUS_NONE
	header.flat = nested
	if nested:
		header.add_theme_font_size_override("font_size", FONT_SIZE + 1)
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


func _add_color(parent: Control, entry: Dictionary) -> void:
	var key: String = entry.key
	var row := HBoxContainer.new()
	row.add_child(_label(entry.label))
	var picker := ColorPickerButton.new()
	picker.color = params.values[key]
	picker.edit_alpha = false
	picker.focus_mode = Control.FOCUS_NONE
	picker.custom_minimum_size.y = 22
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(picker)
	parent.add_child(row)
	_colors[key] = picker
	picker.color_changed.connect(func(color: Color) -> void: params.set_value(key, color))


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
	for key: String in _colors:
		_colors[key].color = params.values[key]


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
	# O FPS trava em 60 pela sincronia vertical. O tempo de GPU mostra o custo de verdade.
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(
			get_viewport().get_viewport_rid())
	var tiers := manager.tier_counts
	_stats.text = "FPS %d   GPU %.1f ms   Chunks %d   Fila %d\n" % [
		Engine.get_frames_per_second(), gpu, manager.chunks.size(), manager.pending_count(),
	] + "Perto %d   Longe %d   Muito longe %d\nX %.0f  Y %.0f  Z %.0f   %s" % [
		tiers[0], tiers[1], tiers[2], position_3d.x, position_3d.y, position_3d.z,
		"montado" if player.mount != null else "voando" if player.flying else "andando",
	]
	_place_arrow(_arrow, _map, _map_center,
			ChunkManager.MAP_UNITS_PER_PIXEL * ChunkManager.MAP_SIZE)
	if _big_overlay.visible:
		var span := _big_units * ChunkManager.BIG_MAP_SIZE
		_place_arrow(_big_arrow, _big_map, _big_center, span)
		_big_caption.text = "%.1f km de lado   |   roda do mouse: zoom   |   clique: fechar" \
				% (span / 1000.0)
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
