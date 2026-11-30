class_name ChestScreen
extends CanvasLayer
## Tela do baú: a grade do baú em cima e o inventário do jogador (mochila e hotbar) embaixo.
## Arrastar entre as grades troca ou junta (`Inventory.transfer`); Shift + clique manda a pilha
## inteira para o outro lado. Esc, a tecla do inventário e clicar fora fecham.
##
## Quem abre é o Builder (scripts/building/builder.gd, sessão Construção) com `chest_opened`, e
## `chest_left` fecha quando o jogador se afasta. Ao fechar por aqui, avisa o Builder com
## `close_chest`. O jogo continua com a tela aberta, como no inventário.

signal toggled(open: bool)

const COLUMNS := 8
const SLOT_SIZE := 56.0
const SLOT_GAP := 6
const GRID_WIDTH := COLUMNS * SLOT_SIZE + (COLUMNS - 1) * SLOT_GAP
const SLOT_COLOR := Color(0.15, 0.18, 0.22)
const SLOT_HOVER := Color(0.22, 0.26, 0.32)
const FULL_COLOR := Color(1.0, 0.55, 0.45)

var builder: Builder
var player_inventory: Inventory
## Conteúdo do baú aberto (null com a tela fechada).
var chest: Inventory

var _catcher := Control.new()
var _chest_grid := GridContainer.new()
var _chest_count := Label.new()
var _player_grid := GridContainer.new()
var _hotbar_row := HBoxContainer.new()
var _info := Label.new()
## Cada espaço desenhado: {"control", "inv", "index"}.
var _slots: Array[Dictionary] = []
var _hovered: Dictionary = {}
var _drag_from: Dictionary = {}


func setup(target_builder: Builder, target_inventory: Inventory) -> void:
	builder = target_builder
	player_inventory = target_inventory
	layer = 5
	_build()
	player_inventory.changed.connect(_refresh)
	player_inventory.selected_changed.connect(func(_k: int) -> void: _redraw())
	builder.chest_opened.connect(open)
	builder.chest_left.connect(func(_chest: Inventory) -> void: _close(false))
	_catcher.visible = false


func is_open() -> bool:
	return _catcher.visible


func open(target_chest: Inventory) -> void:
	assert(target_chest.hotbar_size == 0, "Baú com hotbar")
	# Outro baú aberto: sai da tela sem avisar o Builder, que já está com o novo.
	_close(false)
	chest = target_chest
	chest.changed.connect(_refresh)
	# A grade do baú é montada a cada abertura: cada baú pode ter outro tamanho.
	for child in _chest_grid.get_children():
		child.queue_free()
	for index in chest.size:
		_chest_grid.add_child(_make_slot(chest, index, SLOT_SIZE))
	_catcher.visible = true
	toggled.emit(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()


func _close(tell_builder: bool) -> void:
	if not is_open():
		return
	_catcher.visible = false
	_hovered = {}
	if chest != null:
		chest.changed.disconnect(_refresh)
		_slots = _slots.filter(func(slot: Dictionary) -> bool: return slot.inv != chest)
		chest = null
	if tell_builder:
		builder.close_chest()
	toggled.emit(false)


## Esc fecha antes de chegar ao menu de pausa: esta tela entra na árvore depois dele.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if is_open() and key != null and key.pressed and not key.echo \
			and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close(true)


## A tecla do inventário fecha o baú em vez de abrir o inventário por cima.
func _unhandled_input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		_close(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and not _drag_from.is_empty():
		_drag_from = {}
		_redraw()


func _build() -> void:
	var theme := UiStyle.make_theme()
	_catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_catcher.theme = theme
	_catcher.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			_close(true))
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
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)
	var icon := TextureRect.new()
	icon.texture = BuildThumbnails.ICONS.chest
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(icon)
	var title := Label.new()
	title.text = "Baú"
	title.add_theme_font_size_override("font_size", 24)
	header.add_child(title)
	_chest_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chest_count.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(_chest_count)
	var close_hint := Label.new()
	close_hint.text = "Esc fecha"
	close_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	close_hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	close_hint.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	header.add_child(close_hint)
	_setup_grid(_chest_grid)
	column.add_child(_chest_grid)

	column.add_child(_section_label("Inventário"))
	_setup_grid(_player_grid)
	column.add_child(_player_grid)
	for index in player_inventory.size:
		_player_grid.add_child(_make_slot(player_inventory, index, SLOT_SIZE))
	_hotbar_row.add_theme_constant_override("separation", SLOT_GAP)
	column.add_child(_hotbar_row)
	# A hotbar tem a mesma largura das grades.
	var hotbar_size := (GRID_WIDTH - (player_inventory.hotbar_size - 1) * SLOT_GAP) \
			/ player_inventory.hotbar_size
	for k in player_inventory.hotbar_size:
		_hotbar_row.add_child(_make_slot(player_inventory, player_inventory.hotbar_slot(k),
				hotbar_size))

	# Altura fixa: passar o mouse num item não muda o tamanho do painel.
	_info.custom_minimum_size = Vector2(GRID_WIDTH, 44)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_info.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	column.add_child(_info)


func _setup_grid(grid: GridContainer) -> void:
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", SLOT_GAP)
	grid.add_theme_constant_override("v_separation", SLOT_GAP)


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	return label


func _make_slot(inv: Inventory, index: int, size: float) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = Vector2.ONE * size
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	var entry := {"control": slot, "inv": inv, "index": index}
	slot.draw.connect(_draw_slot.bind(entry))
	slot.mouse_entered.connect(func() -> void:
		_hovered = entry
		_update_info()
		_redraw())
	slot.mouse_exited.connect(func() -> void:
		if _hovered == entry:
			_hovered = {}
		_update_info()
		_redraw())
	# Shift + clique: a pilha inteira vai para o outro lado (o que não couber fica).
	slot.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT \
				and button.shift_pressed:
			slot.accept_event()
			Inventory.transfer(inv, index, _other(inv), -1))
	slot.set_drag_forwarding(_get_drag.bind(entry), _can_drop.bind(entry), _drop.bind(entry))
	_slots.append(entry)
	return slot


func _other(inv: Inventory) -> Inventory:
	return player_inventory if inv == chest else chest


func _get_drag(_at: Vector2, entry: Dictionary) -> Variant:
	var content: Dictionary = entry.inv.slots[entry.index]
	if content.is_empty():
		return null
	var slot: Control = entry.control
	var preview := Control.new()
	preview.custom_minimum_size = slot.size
	preview.size = slot.size
	preview.draw.connect(func() -> void:
		var rect := Rect2(-preview.size * 0.5, preview.size)
		ItemIcons.draw_icon(preview, content.id, rect.grow(-ItemIcons.MARGIN))
		ItemIcons.draw_count(preview, rect, content.count))
	preview.modulate.a = 0.85
	slot.set_drag_preview(preview)
	_drag_from = entry
	_redraw()
	return {"chest_slot": entry}


## Também marca o espaço embaixo do item arrastado, para o contorno de destino aparecer.
func _can_drop(_at: Vector2, data: Variant, entry: Dictionary) -> bool:
	if _hovered != entry:
		_hovered = entry
		_update_info()
		_redraw()
	return data is Dictionary and data.has("chest_slot")


func _drop(_at: Vector2, data: Variant, entry: Dictionary) -> void:
	var from: Dictionary = data.chest_slot
	Inventory.transfer(from.inv, from.index, entry.inv, entry.index)


func _draw_slot(entry: Dictionary) -> void:
	var slot: Control = entry.control
	var rect := Rect2(Vector2.ZERO, slot.size)
	var hovered := _hovered == entry
	var dragging_over := hovered and not _drag_from.is_empty() and _drag_from != entry
	slot.draw_style_box(UiStyle.box(SLOT_HOVER if hovered else SLOT_COLOR, 8,
			UiStyle.ACCENT if dragging_over else Color.TRANSPARENT), rect)
	var inv: Inventory = entry.inv
	# Na hotbar do jogador: o número da tecla e o espaço escolhido marcado.
	if inv == player_inventory and entry.index >= inv.size:
		var k: int = entry.index - inv.size
		var chosen := k == inv.selected
		if chosen and not dragging_over:
			var mark := UiStyle.box(Color.TRANSPARENT, 8, UiStyle.ACCENT)
			mark.draw_center = false
			slot.draw_style_box(mark, rect)
		slot.draw_string(ThemeDB.fallback_font, Vector2(5, 14), str(k + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiStyle.ACCENT if chosen else UiStyle.TEXT_DIM)
	var content: Dictionary = inv.slots[entry.index]
	if content.is_empty():
		return
	var fade := 0.3 if _drag_from == entry else 1.0
	ItemIcons.draw_icon(slot, content.id, rect.grow(-ItemIcons.MARGIN * 0.8), fade)
	ItemIcons.draw_count(slot, rect, content.count, fade)


func _refresh() -> void:
	if chest != null:
		var used := 0
		for content in chest.slots:
			if not content.is_empty():
				used += 1
		_chest_count.text = "   %d/%d" % [used, chest.size]
		_chest_count.add_theme_color_override("font_color",
				FULL_COLOR if used == chest.size else UiStyle.TEXT_DIM)
	_update_info()
	_redraw()


func _redraw() -> void:
	for entry in _slots:
		(entry.control as Control).queue_redraw()


func _update_info() -> void:
	var content: Dictionary = {}
	if not _hovered.is_empty():
		content = _hovered.inv.slots[_hovered.index]
	if content.is_empty():
		_info.text = "Arraste entre o baú e o inventário para trocar ou juntar pilhas. " \
				+ "Shift + clique manda a pilha inteira para o outro lado."
		return
	var info := Items.info(content.id)
	_info.text = "%s  ×%d  ·  %s" % [info.name, content.count, info.description]
