class_name CraftingPanel
extends PanelContainer
## Painel de receitas ao lado do inventário: as de `Crafting` (scripts/items/crafting.gd) por
## grupo, cada uma com o resultado, os ingredientes em "tem/precisa" (vermelho no que falta), as
## ferramentas que não se gastam ("tools", como o pilão) numa linha embaixo e o botão Fabricar. Receita que ainda não dá para fazer fica apagada, com o motivo no botão.
##
## Sem estação é o painel "Fabricar", só com as receitas feitas na mão. Com estação (ex.:
## "furnace") mostra só as receitas dela, com o nome dela no título; a tela só abre esse painel
## quando o jogador usa a estação mirando nela.
##
## Só desenha e chama `Crafting.craft`; o aviso "+1 ..." vem do inventário.

## Mouse em cima de uma receita ("" ao sair), para a tela do inventário mostrar o item.
signal item_hovered(id: String)

const WIDTH := 450.0
const ICON_SIZE := 44.0
const NEED_ICON_SIZE := 22.0
const ROW_COLOR := Color(0.15, 0.18, 0.22)
const ROW_HOVER := Color(0.2, 0.24, 0.29)
const MISSING_COLOR := Color(1.0, 0.55, 0.45)
## Receita que ainda não dá para fazer.
const UNAVAILABLE_ALPHA := 0.45

var inventory: Inventory
## Id da estação (Crafting.STATIONS) ou "" para as receitas feitas na mão.
var station := ""

var _hint := Label.new()

## Uma entrada por receita: {"recipe", "art" (ícone e nome, apagados juntos), "needs"
## ([id, rótulo]), "button"}.
var _rows: Array[Dictionary] = []


func setup(target_inventory: Inventory, target_station := "") -> void:
	inventory = target_inventory
	station = target_station
	assert(station == "" or Crafting.STATIONS.has(station), "Estação desconhecida: %s" % station)
	_build()
	inventory.changed.connect(_refresh)
	_refresh()


func _build() -> void:
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var title := Label.new()
	title.text = "Fabricar" if station == "" else Crafting.STATIONS[station]
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	_hint.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var group := ""
	for recipe: Dictionary in Crafting.RECIPES:
		if not Crafting.made_at(recipe, station):
			continue
		# Grupo com o mesmo nome do painel (ex.: "Fornalha" na fornalha) não ganha título.
		if recipe.group != group and recipe.group != title.text:
			group = recipe.group
			var header := Label.new()
			header.text = group
			header.add_theme_color_override("font_color", UiStyle.ACCENT)
			header.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 1)
			if list.get_child_count() > 0:
				list.add_child(_spacer(6))
			list.add_child(header)
		list.add_child(_make_row(recipe))


func _make_row(recipe: Dictionary) -> Control:
	var row := PanelContainer.new()
	var normal := UiStyle.box(ROW_COLOR, 8)
	var hover := UiStyle.box(ROW_HOVER, 8)
	row.add_theme_stylebox_override("panel", normal)
	row.mouse_entered.connect(func() -> void:
		row.add_theme_stylebox_override("panel", hover)
		item_hovered.emit(recipe.result))
	# Passar do fundo da linha para o botão também conta como sair: só vale se o mouse saiu
	# mesmo da linha.
	row.mouse_exited.connect(func() -> void:
		if row.get_global_rect().has_point(row.get_global_mouse_position()):
			return
		row.add_theme_stylebox_override("panel", normal)
		item_hovered.emit(""))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	row.add_child(line)

	var art := HBoxContainer.new()
	art.add_theme_constant_override("separation", 10)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(art)
	art.add_child(_icon(recipe.result, ICON_SIZE))
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 2)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.add_child(texts)
	var name := Label.new()
	name.text = Items.info(recipe.result).name
	if recipe.count > 1:
		name.text += "  ×%d" % recipe.count
	name.clip_text = true
	texts.add_child(name)
	var needs_line := HBoxContainer.new()
	needs_line.add_theme_constant_override("separation", 10)
	texts.add_child(needs_line)
	var needs: Array = []
	for id: String in recipe.needs:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 3)
		chip.tooltip_text = Items.info(id).name
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.add_child(_icon(id, NEED_ICON_SIZE))
		var amount := Label.new()
		amount.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
		chip.add_child(amount)
		needs_line.add_child(chip)
		needs.append([id, amount])
	# Ferramentas da receita: precisam estar no inventário, mas não se gastam.
	var tools: Array = []
	for id: String in recipe.get("tools", []):
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 3)
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.add_child(_icon(id, NEED_ICON_SIZE))
		var label := Label.new()
		label.text = "%s (não gasta)" % Items.info(id).name
		label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
		chip.add_child(label)
		texts.add_child(chip)
		tools.append([id, label])

	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(126, 38)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.ACCENT.darkened(0.35), 8))
	button.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.ACCENT.darkened(0.2), 8))
	button.add_theme_stylebox_override("pressed", UiStyle.box(UiStyle.ACCENT.darkened(0.45), 8))
	button.pressed.connect(func() -> void:
		var made := Crafting.craft(inventory, recipe, _stations())
		assert(made, "O botão Fabricar estava ativo sem poder fabricar %s" % recipe.result))
	line.add_child(button)
	_rows.append({"recipe": recipe, "art": art, "needs": needs, "tools": tools,
			"button": button})
	return row


## Também chamado quando o modo criativo liga ou desliga (Crafting.creative não tem sinal).
func refresh() -> void:
	_refresh()


func _refresh() -> void:
	# No criativo o selo explica por que nada é gasto, e os ingredientes ficam apagados.
	if Crafting.creative:
		_hint.text = "Modo criativo: fabricar não gasta materiais."
		_hint.add_theme_color_override("font_color", UiStyle.ACCENT)
	else:
		_hint.text = "Feito na mão, com o que está no inventário e na hotbar." if station == "" \
				else "Feito aqui, com o que está no inventário e na hotbar."
		_hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	for row: Dictionary in _rows:
		var recipe: Dictionary = row.recipe
		var blocker := Crafting.blocker(inventory, recipe, _stations())
		var button: Button = row.button
		button.disabled = not blocker.is_empty()
		button.text = "Fabricar" if blocker.is_empty() else blocker
		(row.art as Control).modulate.a = 1.0 if blocker.is_empty() else UNAVAILABLE_ALPHA
		for need: Array in row.needs:
			var id: String = need[0]
			var amount: Label = need[1]
			var have := inventory.count_of(id)
			var wanted: int = recipe.needs[id]
			amount.text = "%d/%d" % [have, wanted]
			amount.add_theme_color_override("font_color",
					Color.WHITE if have >= wanted or Crafting.creative else MISSING_COLOR)
			(amount.get_parent() as Control).modulate.a = 0.4 if Crafting.creative else 1.0
		for tool: Array in row.tools:
			var label: Label = tool[1]
			label.add_theme_color_override("font_color", Color.WHITE
					if inventory.count_of(tool[0]) > 0 or Crafting.creative else MISSING_COLOR)
			(label.get_parent() as Control).modulate.a = 0.4 if Crafting.creative else 1.0


## A estação deste painel conta como perto: a tela fecha o painel quando o jogador se afasta.
func _stations() -> Array:
	return [] if station == "" else [station]


func _icon(id: String, size: float) -> Control:
	var icon := Control.new()
	icon.custom_minimum_size = Vector2.ONE * size
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func() -> void:
		ItemIcons.draw_icon(icon, id, Rect2(Vector2.ZERO, icon.size)))
	return icon


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer
