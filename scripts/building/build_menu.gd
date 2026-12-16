class_name BuildMenu
extends CanvasLayer
## Menu das peças de construção. Com o martelo na mão, a tecla da ação "build_menu" abre e
## fecha; Esc e o clique fora do painel também fecham. Em cima, o material (madeira ou pedra);
## embaixo, as peças por grupo, com miniatura e custo. Clicar numa peça escolhe e fecha.

signal toggled(open: bool)

const CARD_SIZE := Vector2(106, 164)
const THUMB_SIZE := 84.0
const COST_ICON := 20.0
const LACKING := Color(1.0, 0.45, 0.4)
## Os grupos de BuildPieces.GROUPS em cada linha do menu: em cima a estrutura, embaixo o que
## entra nela (aberturas, estações e móveis).
const ROWS := [["Base", "Telhado e escada"], ["Aberturas", "Estações e móveis"]]

var builder: Builder
var inventory: Inventory
var thumbnails: BuildThumbnails

var _catcher := Control.new()
var _cards := {}
var _thumbs := {}
var _costs: Array[Control] = []
var _material_buttons := {}
var _info_name := Label.new()
var _info_text := Label.new()
var _close_hint := Label.new()
var _hovered := ""


func setup(target_builder: Builder, target_inventory: Inventory,
		piece_thumbnails: BuildThumbnails) -> void:
	builder = target_builder
	inventory = target_inventory
	thumbnails = piece_thumbnails
	assert(InputMap.has_action("build_menu"), "A ação build_menu vem do GameSettings.ACTIONS")
	layer = 5
	_build()
	_catcher.visible = false
	builder.selection_changed.connect(_refresh)
	inventory.changed.connect(_refresh)
	thumbnails.baked.connect(_refresh)


func is_open() -> bool:
	return _catcher.visible


func set_open(open: bool) -> void:
	_catcher.visible = open
	_hovered = ""
	toggled.emit(open)
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh()


## A dica de fechar mostra a tecla atual, que o jogador pode trocar no menu de pausa.
func refresh_hint() -> void:
	_close_hint.text = "%s ou Esc fecha" % GameSettings.key_name("build_menu")


## Esc fecha o menu antes de chegar ao menu de pausa (este entra na árvore depois dele).
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if is_open() and key != null and key.pressed and not key.echo \
			and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		set_open(false)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("build_menu"):
		return
	if is_open():
		set_open(false)
	elif builder.holding_hammer() and not builder.blocked:
		set_open(true)
	else:
		return
	get_viewport().set_input_as_handled()


func _build() -> void:
	_catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_catcher.theme = UiStyle.make_theme()
	_catcher.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			set_open(false))
	add_child(_catcher)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.3)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catcher.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catcher.add_child(center)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)
	var title := Label.new()
	title.text = "Construção"
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var material_group := ButtonGroup.new()
	for material: String in BuildPieces.MATERIALS:
		var button := Button.new()
		button.text = BuildPieces.MATERIALS[material].name
		button.toggle_mode = true
		button.button_group = material_group
		button.custom_minimum_size = Vector2(110, 38)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: builder.select(builder.piece, material))
		header.add_child(button)
		_material_buttons[material] = button

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	column.add_child(rows)
	# Duas linhas (sete e nove cartões), para caber numa tela de 1152.
	for row_groups: Array in ROWS:
		var groups := HBoxContainer.new()
		groups.add_theme_constant_override("separation", 28)
		rows.add_child(groups)
		for group: String in row_groups:
			groups.add_child(_make_group(group))

	column.add_child(HSeparator.new())
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 4)
	info.custom_minimum_size.y = 64
	column.add_child(info)
	_info_name.add_theme_font_size_override("font_size", 18)
	info.add_child(_info_name)
	_info_text.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_info_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_info_text)
	_close_hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_close_hint.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	_close_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_close_hint)
	refresh_hint()


func _make_group(group: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var heading := Label.new()
	heading.text = group
	heading.add_theme_color_override("font_color", UiStyle.ACCENT)
	box.add_child(heading)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	box.add_child(cards)
	for id: String in BuildPieces.DATA:
		if BuildPieces.info(id).group == group:
			cards.add_child(_make_card(id))
	return box


## Cartão da peça: miniatura, nome e custo. Marcado (borda na cor de destaque) se é a escolhida.
func _make_card(id: String) -> Button:
	var card := Button.new()
	card.toggle_mode = true
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = CARD_SIZE
	var chosen := UiStyle.box(UiStyle.HOVER, 8, UiStyle.ACCENT)
	chosen.set_border_width_all(3)
	card.add_theme_stylebox_override("pressed", chosen)
	card.add_theme_stylebox_override("hover_pressed", chosen)
	card.pressed.connect(func() -> void:
		builder.select(id, builder.material)
		set_open(false))
	card.mouse_entered.connect(func() -> void:
		_hovered = id
		_update_info())
	card.mouse_exited.connect(func() -> void:
		if _hovered == id:
			_hovered = ""
			_update_info())
	var content := VBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 6
	content.offset_right = -6
	content.offset_top = 6
	content.offset_bottom = -6
	content.add_theme_constant_override("separation", 2)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(content)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2.ONE * THUMB_SIZE
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(thumb)
	var label := Label.new()
	label.text = BuildPieces.info(id).name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 13)
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(label)
	var price := Control.new()
	price.custom_minimum_size.y = COST_ICON + 2
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.draw.connect(_draw_cost.bind(price, id))
	content.add_child(price)
	_cards[id] = card
	_thumbs[id] = thumb
	_costs.append(price)
	return card


## Custo centrado no cartão: ícone e quantidade de cada item, em vermelho se falta.
func _draw_cost(control: Control, id: String) -> void:
	var font := ThemeDB.fallback_font
	var price := BuildPieces.cost(id, builder.material)
	if Crafting.creative or price.is_empty():
		var free := "Grátis"
		var width := font.get_string_size(free, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		control.draw_string(font, Vector2((control.size.x - width) * 0.5, 15), free,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiStyle.TEXT_DIM)
		return
	var entries: Array = []
	var total := 0.0
	for item: String in price:
		var text := str(price[item])
		var width := COST_ICON + 2 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		entries.append([item, text, width])
		total += width
	total += 10.0 * (entries.size() - 1)
	var x := (control.size.x - total) * 0.5
	for entry: Array in entries:
		ItemIcons.draw_icon(control, entry[0], Rect2(x, 0, COST_ICON, COST_ICON))
		var short: bool = inventory.count_of(entry[0]) < price[entry[0]]
		control.draw_string(font, Vector2(x + COST_ICON + 2, 16), entry[1],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, LACKING if short else Color.WHITE)
		x += entry[2] + 10.0


func _refresh() -> void:
	for material: String in _material_buttons:
		_material_buttons[material].set_pressed_no_signal(material == builder.material)
	for id: String in _cards:
		_cards[id].set_pressed_no_signal(id == builder.piece)
		_thumbs[id].texture = thumbnails.texture(id, builder.material)
	for price in _costs:
		price.queue_redraw()
	_update_info()


## A peça sob o mouse, ou a escolhida: nome, descrição e o que custa contra o que tem.
func _update_info() -> void:
	var id := _hovered if _hovered != "" else builder.piece
	_info_name.text = BuildPieces.display_name(id, builder.material)
	var cost_text := "Modo criativo: não gasta material."
	if not Crafting.creative:
		var parts: Array[String] = []
		var price := BuildPieces.cost(id, builder.material)
		for item: String in price:
			parts.append("%d %s (tem %d)" % [price[item], Items.info(item).name,
					inventory.count_of(item)])
		cost_text = "Custa " + ", ".join(parts) + "." if not price.is_empty() \
				else "Não gasta material."
		if BuildPieces.is_sized(id):
			var item: String = price.keys()[0]
			var per_meter: bool = BuildPieces.info(id).has("per_m")
			var rate: float = BuildPieces.info(id).per_m if per_meter else BuildPieces.info(id).per_m2
			cost_text = "Custa 1 %s a cada %s %s (tem %d). Uma de %s custa %d." % [
					Items.info(item).name, String.num(snappedf(1.0 / rate, 0.01)).replace(".", ","),
					"m" if per_meter else "m²", inventory.count_of(item),
					BuildPieces.size_text(id, {}), price[item]]
	_info_text.text = "%s\n%s" % [BuildPieces.info(id).description, cost_text]
