class_name Hotbar
extends CanvasLayer
## Hotbar no pé da tela: os 9 espaços da hotbar do `Inventory`, com o escolhido em destaque.
## As teclas 1 a 9 escolhem direto e a roda do mouse passa de um em um (com a tecla do zoom
## segura, a roda é da câmera). Ao trocar de espaço, o nome do item aparece por um instante.
##
## Só desenha e chama `inventory.select`; usar o item é da Logística (ação "use_item").

const SLOT_SIZE := 60.0
const SLOT_GAP := 6
const BOTTOM_MARGIN := 16.0
## Quanto tempo o nome do item fica em cima da hotbar, em segundos.
const NAME_TIME := 1.4
const NAME_FADE := 0.4

var inventory: Inventory

var _root := VBoxContainer.new()
var _name := Label.new()
var _slots: Array[Control] = []
var _name_tween: Tween


## Largura ocupada à esquerda (o painel do desenvolvedor aberto): a hotbar centraliza no resto
## da tela, para não ficar por cima dele.
func set_left_inset(inset: float) -> void:
	_root.offset_left = inset * 0.5
	_root.offset_right = inset * 0.5


func setup(target_inventory: Inventory) -> void:
	inventory = target_inventory
	layer = 4
	_build()
	inventory.changed.connect(_redraw)
	inventory.selected_changed.connect(func(_k: int) -> void:
		_redraw()
		_show_name())


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo \
			and key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
		get_viewport().set_input_as_handled()
		inventory.select(key.physical_keycode - KEY_1)
		return
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or Input.is_action_pressed("zoom_modifier") \
			or get_viewport().gui_get_hovered_control() != null:
		return
	var step := 0
	if button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		step = 1
	elif button.button_index == MOUSE_BUTTON_WHEEL_UP:
		step = -1
	if step != 0:
		get_viewport().set_input_as_handled()
		inventory.select(posmod(inventory.selected + step, Inventory.HOTBAR_SIZE))


func _build() -> void:
	_root.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.offset_top = -BOTTOM_MARGIN
	_root.offset_bottom = -BOTTOM_MARGIN
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_theme_constant_override("separation", 6)
	add_child(_root)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 18)
	_name.add_theme_constant_override("outline_size", 6)
	_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_name.modulate.a = 0.0
	_root.add_child(_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SLOT_GAP)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(row)
	for k in Inventory.HOTBAR_SIZE:
		var slot := Control.new()
		slot.custom_minimum_size = Vector2.ONE * SLOT_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.draw.connect(_draw_slot.bind(slot, k))
		row.add_child(slot)
		_slots.append(slot)


func _draw_slot(slot: Control, k: int) -> void:
	var rect := Rect2(Vector2.ZERO, slot.size)
	var chosen := k == inventory.selected
	var background := UiStyle.box(Color(UiStyle.PANEL, 0.82 if chosen else 0.62), 8,
			UiStyle.ACCENT if chosen else Color(1, 1, 1, 0.1))
	if chosen:
		background.set_border_width_all(3)
	slot.draw_style_box(background, rect)
	var font := ThemeDB.fallback_font
	slot.draw_string(font, Vector2(6, 15), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			UiStyle.ACCENT if chosen else UiStyle.TEXT_DIM)
	var content := inventory.slots[inventory.hotbar_slot(k)]
	if content.is_empty():
		return
	ItemIcons.draw_icon(slot, content.id, rect.grow(-ItemIcons.MARGIN))
	ItemIcons.draw_count(slot, rect, content.count)


func _redraw() -> void:
	for slot in _slots:
		slot.queue_redraw()


func _show_name() -> void:
	var content := inventory.selected_item()
	if _name_tween != null:
		_name_tween.kill()
	if content.is_empty():
		_name.modulate.a = 0.0
		return
	_name.text = Items.info(content.id).name
	_name.modulate.a = 1.0
	_name_tween = create_tween()
	_name_tween.tween_interval(NAME_TIME)
	_name_tween.tween_property(_name, "modulate:a", 0.0, NAME_FADE)
