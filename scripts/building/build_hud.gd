class_name BuildHud
extends CanvasLayer
## Painel da construção no canto de baixo à esquerda (o da direita é da ajuda de teclas), só com
## o martelo na mão: a peça escolhida
## (miniatura, nome, custo contra o que tem), se dá para colocar onde a mira está e as teclas.
## Sem o martelo, mirando numa porta, mostra embaixo da mira como abrir ou fechar.

const MARGIN := 16.0
## Com o painel do desenvolvedor aberto (a coluna da esquerda), o painel sobe acima da hotbar.
const ABOVE_HOTBAR := 104.0
const COST_ICON := 20.0
const OK := Color(0.55, 0.95, 0.6)
const BAD := Color(1.0, 0.5, 0.45)

var builder: Builder
var inventory: Inventory
var thumbnails: BuildThumbnails
## Largura ocupada à esquerda por outro painel; a cena atualiza.
var left_inset := 0.0

var _panel := PanelContainer.new()
var _thumb := TextureRect.new()
var _name := Label.new()
var _mode := Label.new()
var _cost := Control.new()
var _status := Label.new()
var _remove := Label.new()
var _keys := Label.new()
var _prompt := Label.new()


func setup(target_builder: Builder, target_inventory: Inventory,
		piece_thumbnails: BuildThumbnails) -> void:
	builder = target_builder
	inventory = target_inventory
	thumbnails = piece_thumbnails
	layer = 4
	_build()
	builder.selection_changed.connect(_refresh)
	thumbnails.baked.connect(_refresh)
	_refresh()


## As teclas mostradas são as atuais, que o jogador pode trocar no menu de pausa.
func refresh_keys() -> void:
	if BuildPieces.info(builder.piece).has("opening"):
		_keys.text = "%s  grade      %s  peças\n%s  fechar o vão mirado" % [
				GameSettings.key_name("build_grid"), GameSettings.key_name("build_menu"),
				GameSettings.key_name("build_remove")]
		_keys.text += "\nBotão direito  voltar um passo"
		return
	if BuildPieces.is_sized(builder.piece):
		# Esticada com o mouse: o giro só vira a grade de uma construção nova (no telhado, vira o
		# lado que sobe; no piso, o sentido das tábuas).
		var turning := "girar a grade"
		if BuildPieces.sized_kind(builder.piece) == "roof":
			turning = "virar o telhado"
		elif builder.piece == "floor":
			turning = "girar as tábuas"
		_keys.text = "%s  %s      %s  grade      %s  peças" % [GameSettings.key_name("build_rotate"),
				turning, GameSettings.key_name("build_grid"), GameSettings.key_name("build_menu")]
		_keys.text += "\nBotão direito  voltar um passo"
		if builder.expanding():
			_keys.text += "\n%s %s  %s" % [GameSettings.key_name("build_more"),
					GameSettings.key_name("build_less"), builder.expand_height_text()]
		elif BuildPieces.sized_kind(builder.piece) == "roof":
			_keys.text += "\nMire num telhado pronto para expandir"
		if builder.piece == "stairs":
			_keys.text += "\n%s %s  mais ou menos degraus" % [GameSettings.key_name("build_more"),
					GameSettings.key_name("build_less")]
		if builder.can_tilt():
			_keys.text += "\n%s  %s" % [GameSettings.key_name("build_tilt"),
					"deitar (viga)" if builder.is_upright() else "levantar (pilar)"]
		return
	_keys.text = "%s  girar      %s  grade      %s  peças" % [GameSettings.key_name("build_rotate"),
			GameSettings.key_name("build_grid"), GameSettings.key_name("build_menu")]


func _build() -> void:
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiStyle.box(Color(UiStyle.PANEL, 0.86), 10, Color(1, 1, 1, 0.08))
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	_thumb.custom_minimum_size = Vector2(64, 64)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var thumb_box := PanelContainer.new()
	var thumb_style := UiStyle.box(UiStyle.BUTTON, 8)
	thumb_style.set_content_margin_all(2)
	thumb_box.add_theme_stylebox_override("panel", thumb_style)
	thumb_box.add_child(_thumb)
	row.add_child(thumb_box)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 2)
	# Estreito para não encostar na hotbar numa tela de 1280; os textos longos quebram linha.
	text.custom_minimum_size.x = 176
	row.add_child(text)
	_name.add_theme_font_size_override("font_size", 16)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_name)
	_mode.add_theme_font_size_override("font_size", 13)
	_mode.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	text.add_child(_mode)
	_cost.custom_minimum_size.y = COST_ICON + 4
	_cost.draw.connect(_draw_cost)
	text.add_child(_cost)
	_status.add_theme_font_size_override("font_size", 14)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_status)
	_remove.add_theme_font_size_override("font_size", 13)
	_remove.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_remove.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	column.add_child(_remove)
	_keys.add_theme_font_size_override("font_size", 13)
	_keys.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	column.add_child(_keys)
	refresh_keys()

	# Logo abaixo da mira (scripts/ui/crosshair.gd).
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.offset_top = 26
	_prompt.offset_bottom = 26
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 15)
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt)


func _refresh() -> void:
	_thumb.texture = thumbnails.texture(builder.piece, builder.material)
	_name.text = BuildPieces.display_name(builder.piece, builder.material)
	_mode.text = "Grade ligada" if builder.grid else "Grade desligada (livre)"
	if BuildPieces.is_sized(builder.piece):
		var step := String.num(Builder.GRID_STEP).trim_suffix(".0")
		_mode.text = "Grade ligada (%s m) · estique com o mouse" % step if builder.grid \
				else "Grade desligada · tamanho livre"
	if BuildPieces.info(builder.piece).has("opening"):
		var step := String.num(Builder.LIFT_STEP).replace(".", ",")
		_mode.text = "Grade ligada (%s m) · estique na parede" % step if builder.grid \
				else "Grade desligada · tamanho livre"
	if builder.can_tilt():
		_mode.text += " · em pé" if builder.is_upright() else " · deitado"
	refresh_keys()
	_cost.queue_redraw()


func _process(_delta: float) -> void:
	var active := not builder.blocked and builder.player.mount == null
	var door := builder.aimed_door
	_prompt.visible = active and not builder.holding_hammer() \
			and (door != null or builder.aimed_chest != null)
	if _prompt.visible and door != null:
		var verb := "fechar" if door.get_parent().get_meta("open", false) else "abrir"
		_prompt.text = "%s  %s a porta" % [GameSettings.key_name("attack"), verb]
	elif _prompt.visible:
		_prompt.text = "%s  abrir o baú" % GameSettings.key_name("attack")
	# Golpeando uma peça: quanto falta para quebrar, ou por que não quebra.
	var target := builder.aimed_hit
	if active and not _prompt.visible and target != null and not builder.holding_hammer() \
			and target.has_meta("damage"):
		var blocker := builder.remove_blocker(target)
		_prompt.text = blocker if blocker != "" else "Quebrando %s  %d%%" % [
				BuildPieces.display_name(target.get_meta("piece"), target.get_meta("material")),
				roundi(builder.break_progress(target) * 100.0)]
		_prompt.visible = true
	_panel.visible = active and builder.holding_hammer()
	if not _panel.visible:
		return
	var lift := ABOVE_HOTBAR if left_inset > 0.0 else MARGIN
	_panel.offset_left = left_inset + MARGIN
	_panel.offset_right = left_inset + MARGIN
	_panel.offset_top = -lift
	_panel.offset_bottom = -lift
	# O inventário e o modo criativo mudam o custo mostrado.
	_cost.queue_redraw()
	var reason: String = builder.target.get("reason", "")
	if reason == "":
		_status.text = "%s  %s" % [GameSettings.key_name("attack"), builder.action_text()]
		_status.add_theme_color_override("font_color", OK)
	else:
		_status.text = reason
		_status.add_theme_color_override("font_color", BAD)
	var aimed := builder.aimed_piece
	_remove.visible = aimed != null or builder.target.has("closing")
	if builder.target.has("closing"):
		_remove.text = "%s  fechar o vão" % GameSettings.key_name("build_remove")
		_remove.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	elif aimed != null:
		var blocker := builder.remove_blocker(aimed)
		_remove.text = blocker if blocker != "" else "%s  desmontar %s" % [
				GameSettings.key_name("build_remove"),
				BuildPieces.display_name(aimed.get_meta("piece"), aimed.get_meta("material"))]
		_remove.add_theme_color_override("font_color", BAD if blocker != "" else UiStyle.TEXT_DIM)


## Ícone, quantidade que a peça gasta e, mais apagado, quanto tem (vermelho se não dá).
func _draw_cost() -> void:
	var font := ThemeDB.fallback_font
	if Crafting.creative:
		_cost.draw_string(font, Vector2(0, 16), "Grátis no modo criativo", HORIZONTAL_ALIGNMENT_LEFT,
				-1, 14, UiStyle.TEXT_DIM)
		return
	var price := BuildPieces.cost(builder.piece, builder.material, builder.target.get("form", {}))
	if price.is_empty():
		_cost.draw_string(font, Vector2(0, 16), "Não gasta material", HORIZONTAL_ALIGNMENT_LEFT,
				-1, 14, UiStyle.TEXT_DIM)
		return
	var x := 0.0
	for item: String in price:
		var have := inventory.count_of(item)
		ItemIcons.draw_icon(_cost, item, Rect2(x, 0, COST_ICON, COST_ICON))
		x += COST_ICON + 4
		var need := str(price[item])
		_cost.draw_string(font, Vector2(x, 16), need, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				Color.WHITE if have >= price[item] else BAD)
		x += font.get_string_size(need, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 4
		var owned := "(tem %d)" % have
		_cost.draw_string(font, Vector2(x, 16), owned, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
				UiStyle.TEXT_DIM)
		x += font.get_string_size(owned, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14
