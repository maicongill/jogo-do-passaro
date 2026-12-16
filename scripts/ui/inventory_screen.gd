class_name InventoryScreen
extends CanvasLayer
## Tela do inventário e os avisos de item. A tecla da ação "inventory" (Tab) abre e fecha; Esc
## e clicar fora do painel também fecham. O jogo continua com ela aberta, mas o mouse fica
## livre e a câmera não gira.
##
## Só desenha `Inventory` (scripts/items/inventory.gd): a mochila em cima e a linha da hotbar
## embaixo. Arrastar um espaço para outro (também entre mochila e hotbar) chama
## `inventory.move`, e os avisos vêm dos sinais `item_added` e `no_room`.

signal toggled(open: bool)

const COLUMNS := 8
const SLOT_SIZE := 66.0
const SLOT_GAP := 6
## A linha da hotbar (9 espaços) tem a mesma largura da mochila (8 colunas).
const HOTBAR_SLOT_SIZE := (COLUMNS * SLOT_SIZE + (COLUMNS - Inventory.HOTBAR_SIZE) * SLOT_GAP) \
		/ Inventory.HOTBAR_SIZE
## Linhas de texto embaixo do nome do item. A ferramenta usa as 3 (descrição e golpes, que
## quebram em duas); a altura do quadro é a do nome mais essas linhas.
const INFO_LINES := 3
const INFO_HEIGHT := 127.0
## Nome de cada objeto do mundo na dica das ferramentas.
const PROP_NAMES := {
	ChunkBuilder.Prop.TREE: "árvore",
	ChunkBuilder.Prop.TREE_TALL: "árvore",
	ChunkBuilder.Prop.TREE_WIDE: "árvore",
	ChunkBuilder.Prop.TREE_BENT: "árvore",
	ChunkBuilder.Prop.PINE: "pinheiro",
	ChunkBuilder.Prop.ROCK: "pedra",
	ChunkBuilder.Prop.ROCK_BOULDER: "pedra",
	ChunkBuilder.Prop.ROCK_GROUP: "pedra",
	ChunkBuilder.Prop.ROCK_PEBBLES: "pedra",
	ChunkBuilder.Prop.ROCK_SPIRE: "pedra",
	ChunkBuilder.Prop.ROCK_SLAB: "pedra",
	ChunkBuilder.Prop.ROCK_LEANING: "pedra",
	ChunkBuilder.Prop.ORE: "minério",
	ChunkBuilder.Prop.ORE_BOULDER: "minério",
	ChunkBuilder.Prop.ORE_GROUP: "minério",
	ChunkBuilder.Prop.ORE_PEBBLES: "minério",
	ChunkBuilder.Prop.COPPER: "minério",
	ChunkBuilder.Prop.COPPER_BOULDER: "minério",
	ChunkBuilder.Prop.TIN: "minério",
	ChunkBuilder.Prop.TIN_BOULDER: "minério",
	ChunkBuilder.Prop.STONE_DEPOSIT: "depósito de pedra",
}
## Aviso de item: quanto fica na tela e quanto leva para sumir, em segundos.
const TOAST_TIME := 2.6
const TOAST_FADE := 0.5
const MAX_TOASTS := 5

const SLOT_COLOR := Color(0.15, 0.18, 0.22)
const SLOT_HOVER := Color(0.22, 0.26, 0.32)
const FULL_COLOR := Color(1.0, 0.55, 0.45)

var inventory: Inventory

var _catcher := Control.new()
var _panel := PanelContainer.new()
var _crafting := CraftingPanel.new()
## Painel de cada estação (Crafting.STATIONS), no lugar de Fabricar quando a tela abre por ela.
var _station_panels: Dictionary = {}
## Estação aberta agora ("" com a tela aberta pelo inventário ou fechada).
var station := ""
## Item da receita com o mouse em cima, no painel Fabricar ("" se nenhum).
var _hovered_recipe := ""
var _used_label := Label.new()
var _close_hint := Label.new()
var _slots: Array[Control] = []
var _hotbar_title: Label
var _info_name := Label.new()
var _info_text := Label.new()
var _toasts := VBoxContainer.new()
## Avisos ainda na tela, por id do item, para somar quando entra (ou sobra) mais do mesmo.
var _added_toasts: Dictionary = {}
var _full_toasts: Dictionary = {}
var _tool_toasts: Dictionary = {}
var _hovered := -1
var _drag_from := -1


func setup(target_inventory: Inventory) -> void:
	inventory = target_inventory
	layer = 5
	_build()
	inventory.changed.connect(_refresh)
	inventory.item_added.connect(_on_item_added)
	inventory.no_room.connect(_on_no_room)
	inventory.selected_changed.connect(func(_k: int) -> void: _redraw_slots())
	_refresh()
	refresh_hint()
	_catcher.visible = false


## Redesenha o painel Fabricar quando o modo criativo muda.
func refresh_crafting() -> void:
	_crafting.refresh()
	for panel: CraftingPanel in _station_panels.values():
		panel.refresh()


func is_open() -> bool:
	return _catcher.visible


## Abre a tela com o painel da estação (ex.: a fornalha) no lugar de Fabricar. Quem chama
## (scripts/ui/station_prompt.gd) só faz isso mirando na estação, e fecha ao se afastar.
func open_station(id: String) -> void:
	assert(_station_panels.has(id), "Estação sem painel: %s" % id)
	set_open(true)
	station = id
	_crafting.visible = false
	_station_panels[id].visible = true


func set_open(open: bool) -> void:
	station = ""
	_crafting.visible = true
	for panel: CraftingPanel in _station_panels.values():
		panel.visible = false
	_catcher.visible = open
	toggled.emit(open)
	_hovered = -1
	_hovered_recipe = ""
	_update_info()
	refresh_hint()
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A dica de fechar mostra a tecla atual, que o jogador pode trocar no menu de pausa.
func refresh_hint() -> void:
	_close_hint.text = "%s ou Esc fecha" % GameSettings.key_name("inventory")
	_hotbar_title.text = "Hotbar  ·  1 a 9 ou a roda escolhem, %s usa" % \
			GameSettings.key_name("use_item")


## Esc fecha o inventário antes de chegar ao menu de pausa: esta tela entra na árvore depois
## do menu, e _input passa primeiro pelos últimos nós.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if is_open() and key != null and key.pressed and not key.echo \
			and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		set_open(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		set_open(not is_open())


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _drag_from >= 0:
		_drag_from = -1
		_redraw_slots()


func _build() -> void:
	var theme := UiStyle.make_theme()
	# Fundo que cobre a tela: segura os cliques (nada de golpear atrás do inventário) e fecha
	# ao clicar fora do painel.
	_catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_catcher.theme = theme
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
	# Inventário à esquerda e Fabricar à direita, da mesma altura.
	var panels := HBoxContainer.new()
	panels.add_theme_constant_override("separation", 12)
	panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panels)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panels.add_child(_panel)
	panels.add_child(_crafting)
	_crafting.setup(inventory)
	for id: String in Crafting.STATIONS:
		var panel := CraftingPanel.new()
		panels.add_child(panel)
		panel.setup(inventory, id)
		panel.visible = false
		_station_panels[id] = panel
	for panel: CraftingPanel in [_crafting] + _station_panels.values():
		panel.item_hovered.connect(func(id: String) -> void:
			_hovered_recipe = id
			_update_info())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "Inventário"
	title.add_theme_font_size_override("font_size", 24)
	header.add_child(title)
	_used_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_used_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_used_label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	header.add_child(_used_label)
	_close_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	_close_hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_close_hint.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	header.add_child(_close_hint)

	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", SLOT_GAP)
	grid.add_theme_constant_override("v_separation", SLOT_GAP)
	column.add_child(grid)
	for index in Inventory.SIZE:
		grid.add_child(_make_slot(index, SLOT_SIZE))

	var hotbar_title := Label.new()
	hotbar_title.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	hotbar_title.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	_hotbar_title = hotbar_title
	column.add_child(hotbar_title)
	var hotbar := HBoxContainer.new()
	hotbar.add_theme_constant_override("separation", SLOT_GAP)
	column.add_child(hotbar)
	for k in Inventory.HOTBAR_SIZE:
		hotbar.add_child(_make_slot(inventory.hotbar_slot(k), HOTBAR_SLOT_SIZE))

	# Altura fixa: trocar de item (vazio, material, ferramenta) não muda o tamanho do painel.
	var info := PanelContainer.new()
	info.custom_minimum_size.y = INFO_HEIGHT
	var info_style := UiStyle.box(SLOT_COLOR, 8)
	info_style.set_content_margin_all(12)
	info.add_theme_stylebox_override("panel", info_style)
	column.add_child(info)
	var info_column := VBoxContainer.new()
	info_column.add_theme_constant_override("separation", 2)
	info.add_child(info_column)
	_info_name.add_theme_font_size_override("font_size", 18)
	info_column.add_child(_info_name)
	_info_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Texto maior que o quadro acaba em "…" em vez de esticar a janela.
	_info_text.max_lines_visible = INFO_LINES
	_info_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_info_text.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	info_column.add_child(_info_text)
	# O painel tem a largura da grade; sem isso a descrição longa esticaria o painel.
	_info_text.custom_minimum_size.x = COLUMNS * SLOT_SIZE + (COLUMNS - 1) * SLOT_GAP - 24

	# Avisos no canto de cima à direita, numa camada abaixo da tela: com o inventário fechado
	# aparecem; aberto, os painéis ficam por cima (os itens já estão à vista).
	var toast_layer := CanvasLayer.new()
	toast_layer.layer = layer - 1
	add_child(toast_layer)
	_toasts.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.offset_left = -16
	_toasts.offset_right = -16
	# Abaixo do minimapa (scripts/ui/map_screen.gd), que fica no mesmo canto.
	_toasts.offset_top = MapScreen.MINI_BOTTOM
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.theme = theme
	toast_layer.add_child(_toasts)


func _make_slot(index: int, size: float) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = Vector2.ONE * size
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.draw.connect(_draw_slot.bind(slot, index))
	slot.mouse_entered.connect(func() -> void:
		_hovered = index
		_update_info()
		slot.queue_redraw())
	slot.mouse_exited.connect(func() -> void:
		if _hovered == index:
			_hovered = -1
		_update_info()
		slot.queue_redraw())
	slot.set_drag_forwarding(_get_drag.bind(slot, index), _can_drop.bind(index),
			_drop.bind(index))
	_slots.append(slot)
	return slot


func _get_drag(_at: Vector2, slot: Control, index: int) -> Variant:
	var content := inventory.slots[index]
	if content.is_empty():
		return null
	var preview := Control.new()
	preview.custom_minimum_size = slot.size
	preview.size = preview.custom_minimum_size
	preview.draw.connect(func() -> void:
		var rect := Rect2(-preview.size * 0.5, preview.size)
		ItemIcons.draw_icon(preview, content.id, rect.grow(-ItemIcons.MARGIN))
		ItemIcons.draw_count(preview, rect, content.count))
	preview.modulate.a = 0.85
	slot.set_drag_preview(preview)
	_drag_from = index
	_redraw_slots()
	return {"inventory_slot": index}


## Também marca o espaço embaixo do item arrastado, para o contorno de destino aparecer.
func _can_drop(_at: Vector2, data: Variant, index: int) -> bool:
	if _hovered != index:
		_hovered = index
		_update_info()
		_redraw_slots()
	return data is Dictionary and data.has("inventory_slot")


func _drop(_at: Vector2, data: Variant, index: int) -> void:
	inventory.move(data.inventory_slot, index)


func _draw_slot(slot: Control, index: int) -> void:
	var rect := Rect2(Vector2.ZERO, slot.size)
	var dragging_over := _hovered == index and _drag_from >= 0 and _drag_from != index
	var background := UiStyle.box(SLOT_HOVER if _hovered == index else SLOT_COLOR, 8,
			UiStyle.ACCENT if dragging_over else Color.TRANSPARENT)
	slot.draw_style_box(background, rect)
	# Na hotbar: o número da tecla e o espaço escolhido com o contorno de destaque.
	if index >= Inventory.SIZE:
		var k := index - Inventory.SIZE
		var chosen := k == inventory.selected
		if chosen and not dragging_over:
			var mark := UiStyle.box(Color.TRANSPARENT, 8, UiStyle.ACCENT)
			mark.draw_center = false
			slot.draw_style_box(mark, rect)
		slot.draw_string(ThemeDB.fallback_font, Vector2(6, 15), str(k + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiStyle.ACCENT if chosen else UiStyle.TEXT_DIM)
	var content := inventory.slots[index]
	if content.is_empty():
		return
	# O item que está sendo arrastado fica apagado no lugar de onde saiu.
	var fade := 0.3 if index == _drag_from else 1.0
	ItemIcons.draw_icon(slot, content.id, rect.grow(-ItemIcons.MARGIN), fade)
	ItemIcons.draw_count(slot, rect, content.count, fade)


func _refresh() -> void:
	var used := 0
	for index in Inventory.SIZE:
		if not inventory.slots[index].is_empty():
			used += 1
	_used_label.text = "   mochila %d/%d" % [used, Inventory.SIZE]
	_used_label.add_theme_color_override("font_color",
			FULL_COLOR if used == Inventory.SIZE else UiStyle.TEXT_DIM)
	_update_info()
	_redraw_slots()


func _redraw_slots() -> void:
	for slot in _slots:
		slot.queue_redraw()


func _update_info() -> void:
	var content: Dictionary = inventory.slots[_hovered] if _hovered >= 0 else {}
	if content.is_empty() and not _hovered_recipe.is_empty():
		content = {"id": _hovered_recipe, "count": 0}
	if content.is_empty():
		_info_name.text = "Passe o mouse num item"
		_info_text.text = "Arraste um item para outro espaço para trocar de lugar ou juntar pilhas."
		return
	var info := Items.info(content.id)
	_info_name.text = info.name if content.count <= 1 else "%s  ×%d" % [info.name, content.count]
	var details := "Pilha de até %d. Total no inventário: %d." % [
			info.stack, inventory.count_of(content.id)]
	if info.get("tool") == Digger.TOOL:
		details = "Na hotbar, segure %s mirando o chão: cada golpe cava um pouco." \
				% GameSettings.key_name("attack")
	elif info.has("tool"):
		details = _tool_hits(info)
	_info_text.text = "%s\n%s" % [info.description, details]


## Golpes com a ferramenta escolhida na hotbar, contra os golpes na mão, em cada objeto que ela
## quebra. Mesma conta do Harvester: cada golpe tira "power" de "hits", e o que pede ferramenta
## melhor ("needs") não quebra com uma mais fraca nem com a mão.
func _tool_hits(info: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: int in Harvester.BREAKABLE:
		var spec: Dictionary = Harvester.BREAKABLE[kind]
		if spec.tool == info.tool:
			var text: String
			var needs := float(Items.info(spec.needs).power) if spec.has("needs") else 0.0
			if info.power < needs:
				text = "%s não quebra (precisa de %s)" % [PROP_NAMES[kind],
						Items.info(spec.needs).name.to_lower()]
			else:
				var swings := ceili((spec.hits - 0.01) / info.power)
				var hand := "não quebra" if needs > 1.0 else str(spec.hits)
				text = "%s em %d (mão: %s)" % [PROP_NAMES[kind], swings, hand]
			# As formas da árvore têm a mesma conta e entram uma vez só.
			if not parts.has(text):
				parts.append(text)
	assert(not parts.is_empty(), "Ferramenta %s não quebra nada" % info.name)
	return "Na hotbar, golpes: " + ", ".join(parts) + "."


func _on_item_added(id: String, count: int) -> void:
	_show_toast(_added_toasts, id, count, "+%d  " + Items.info(id).name, Color.WHITE)


func _on_no_room(id: String, count: int) -> void:
	_show_toast(_full_toasts, id, count, "Inventário cheio · sobrou %d " + Items.info(id).name,
			FULL_COLOR)


## Um aviso por item em cada lista: se ainda está na tela, soma a quantidade e recomeça a
## contagem para sumir. `format` recebe o total.
## Aviso de que o objeto golpeado pede a ferramenta `id` ou uma melhor.
func show_needs_tool(id: String) -> void:
	var text := "Precisa de %s ou melhor" % Items.info(id).name.to_lower()
	if _tool_toasts.has(id) and is_instance_valid(_tool_toasts[id]):
		_restart_toast(_tool_toasts[id], text)
		return
	_tool_toasts[id] = _add_toast(id, text, FULL_COLOR)


func _show_toast(open: Dictionary, id: String, count: int, format: String, color: Color) -> void:
	if open.has(id) and is_instance_valid(open[id]):
		var toast: PanelContainer = open[id]
		toast.set_meta("count", int(toast.get_meta("count")) + count)
		_restart_toast(toast, format % toast.get_meta("count"))
		return
	var toast := _add_toast(id, format % count, color)
	toast.set_meta("count", count)
	open[id] = toast


func _add_toast(id: String, text: String, color: Color) -> PanelContainer:
	while _toasts.get_child_count() >= MAX_TOASTS:
		var oldest := _toasts.get_child(0)
		_toasts.remove_child(oldest)
		oldest.queue_free()
	var toast := PanelContainer.new()
	var style := UiStyle.box(Color(UiStyle.PANEL, 0.88), 8,
			Color(color, 0.5) if color != Color.WHITE else Color.TRANSPARENT)
	style.content_margin_left = 10
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	toast.add_theme_stylebox_override("panel", style)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	toast.add_child(row)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2.ONE * 32
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func() -> void: ItemIcons.draw_icon(icon, id, Rect2(Vector2.ZERO, icon.size)))
	row.add_child(icon)
	var label := Label.new()
	label.add_theme_color_override("font_color", color)
	row.add_child(label)
	_toasts.add_child(toast)
	_restart_toast(toast, text)
	return toast


## Mostra o texto e começa de novo a contagem para sumir.
func _restart_toast(toast: PanelContainer, text: String) -> void:
	var label: Label = toast.get_child(0).get_child(1)
	label.text = text
	toast.modulate.a = 1.0
	if toast.has_meta("tween"):
		(toast.get_meta("tween") as Tween).kill()
	var tween := toast.create_tween()
	tween.tween_interval(TOAST_TIME)
	tween.tween_property(toast, "modulate:a", 0.0, TOAST_FADE)
	tween.tween_callback(toast.queue_free)
	toast.set_meta("tween", tween)
