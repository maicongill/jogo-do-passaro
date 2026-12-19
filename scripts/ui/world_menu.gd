class_name WorldMenu
extends Control
## Tela inicial: os mundos salvos (WorldSaves, da Logística), do jogado por último para o mais
## antigo. Cada um com Jogar, Renomear e Apagar (com confirmação); Novo mundo pede nome e, se
## quiser, a seed e o tipo de terreno (normal ou plano). Jogar põe o id em WorldSaves.current e abre a cena do jogo.
##
## No pé da lista ficam os testes, cenas da sessão Terreno em chão plano em grade e sem save
## (Esc lá dentro volta para cá): o Modo desenvolvedor (DEV_SCENE), sem nada gerado, para olhar
## objetos de perto, e o Teste da construção (BUILD_TEST_SCENE), com a construção no criativo.
## Protótipos abre uma página com os protótipos de visual (PROTOTYPES), cenas soltas com painel de
## parâmetros; o Esc lá dentro também volta para cá.
##
## Uma página por vez dentro do mesmo painel (lista, novo, renomear, apagar, protótipos); Esc volta
## para a lista.

const GAME_SCENE := "res://terrain_demo.tscn"
const DEV_SCENE := "res://dev_teste.tscn"
const BUILD_TEST_SCENE := "res://dev_construcao.tscn"
## Texto embaixo da lista; passar o mouse num botão de teste troca pela explicação dele.
const TESTS_HINT := "Testes fora dos mundos. Nada é salvo."
## Nome, descrição e cena de cada protótipo, na ordem da página.
const PROTOTYPES := [
	["Nuvens: malha 3D",
		"Só nuvens de malha 3D, sem a camada plana.",
		"res://prototipos/nuvens/painel_malha.tscn"],
	["Nuvens: camada + cartões",
		"A camada de nuvens de hoje com cartões pintados por cima.",
		"res://prototipos/nuvens/painel_camada_cartoes.tscn"],
	["Nuvens: híbrido",
		"Camada no alto e nuvens pintadas no horizonte.",
		"res://prototipos/nuvens/painel_hibrido.tscn"],
	["Nuvens: volume",
		"Nuvens com espessura, desenhadas por raymarch.",
		"res://prototipos/nuvens/painel_volume.tscn"],
	["Torre procedural",
		"Torres de pedra montadas por algoritmo, com todos os parâmetros e o botão de sortear outra.",
		"res://prototipos/torre/prototipo_torre.tscn"],
]
const PANEL_WIDTH := 660.0
## Menor que o resto do painel deixa: sobra a linha da explicação dos testes.
const LIST_HEIGHT := 288.0
## Altura fixa do painel: trocar de página (lista, novo, apagar) não move o título.
const PANEL_HEIGHT := 470.0
const SKY_TOP := Color(0.28, 0.56, 0.86)
const SKY_HORIZON := Color(0.74, 0.88, 0.94)
const MAX_NAME := 40
## Nome e explicação de cada WorldGen.TerrainType, na ordem do enum.
const TERRAIN_TYPES := [
	["Normal", "Mar, morros, vales, ilhas e rios."],
	["Plano", "Chão todo na mesma altura, sem mar nem relevo. Os biomas continuam."],
]

var _list := VBoxContainer.new()
var _list_page := VBoxContainer.new()
var _form_page := VBoxContainer.new()
var _form_title := Label.new()
var _form_hint := Label.new()
var _name_edit := LineEdit.new()
## Campos que só existem no novo mundo: seed e tipo de terreno.
var _new_fields := VBoxContainer.new()
var _seed_edit := LineEdit.new()
var _terrain_buttons: Array[Button] = []
## WorldGen.TerrainType marcado no novo mundo.
var _terrain_type := WorldGen.TerrainType.NORMAL
var _terrain_hint := Label.new()
var _form_error := Label.new()
var _form_confirm := Button.new()
var _delete_page := VBoxContainer.new()
var _delete_text := Label.new()
var _prototypes_page := VBoxContainer.new()
## Mundo da página de renomear ou apagar ("" na de novo mundo).
var _target := ""


func _ready() -> void:
	# Vindo do jogo, o mouse pode estar preso e a pausa ligada.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiStyle.make_theme()
	_build()
	_show_list()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE \
			and not _list_page.visible:
		get_viewport().set_input_as_handled()
		_show_list()


func _build() -> void:
	# Céu do jogo em degradê, escurecido embaixo do painel.
	var sky := TextureRect.new()
	var gradient := GradientTexture2D.new()
	gradient.gradient = Gradient.new()
	gradient.gradient.set_color(0, SKY_TOP)
	gradient.gradient.set_color(1, SKY_HORIZON)
	gradient.fill_from = Vector2(0, 0)
	gradient.fill_to = Vector2(0, 1)
	sky.texture = gradient
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sky)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)
	var title := Label.new()
	title.text = "Fledge"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.14, 0.8))
	column.add_child(title)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	column.add_child(panel)
	var pages := VBoxContainer.new()
	panel.add_child(pages)
	_build_list_page(pages)
	_build_form_page(pages)
	_build_delete_page(pages)
	_build_prototypes_page(pages)


func _build_list_page(parent: Control) -> void:
	_list_page.add_theme_constant_override("separation", 12)
	parent.add_child(_list_page)
	var header := HBoxContainer.new()
	_list_page.add_child(header)
	var title := Label.new()
	title.text = "Mundos"
	title.add_theme_font_size_override("font_size", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(_button("+  Novo mundo", _show_new, true))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_page.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	var tests_hint := Label.new()
	tests_hint.text = TESTS_HINT
	tests_hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	tests_hint.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 3)
	_list_page.add_child(tests_hint)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	_list_page.add_child(footer)
	for test: Array in [
			["Modo desenvolvedor", _open_dev,
				"Modo desenvolvedor: sem vegetação nem nada gerado, para olhar objetos de perto."],
			["Teste da construção", _open_build_test,
				"Teste da construção: martelo, peças e modo criativo, com degraus e uma rampa."],
			["Protótipos", _show_page.bind(_prototypes_page),
				"Protótipos: testes de visual, como as nuvens, com parâmetros para mexer."]]:
		var button := _button(test[0], test[1], false)
		var explanation: String = test[2]
		button.mouse_entered.connect(func() -> void: tests_hint.text = explanation)
		button.mouse_exited.connect(func() -> void: tests_hint.text = TESTS_HINT)
		footer.add_child(button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	var quit := _button("Sair do jogo", get_tree().quit, false)
	quit.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.DANGER, 8))
	footer.add_child(quit)


## Novo mundo e renomear usam a mesma página; seed e terreno só aparecem no novo.
func _build_form_page(parent: Control) -> void:
	_form_page.add_theme_constant_override("separation", 10)
	parent.add_child(_form_page)
	_form_title.add_theme_font_size_override("font_size", 26)
	_form_page.add_child(_form_title)
	_form_hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_form_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_form_page.add_child(_form_hint)
	_form_page.add_child(_field_label("Nome"))
	_name_edit.max_length = MAX_NAME
	_name_edit.custom_minimum_size.y = 40
	_name_edit.text_changed.connect(func(_text: String) -> void: _validate())
	_name_edit.text_submitted.connect(func(_text: String) -> void: _confirm_form())
	_form_page.add_child(_name_edit)
	_new_fields.add_theme_constant_override("separation", 6)
	_form_page.add_child(_new_fields)
	var new_row := HBoxContainer.new()
	new_row.add_theme_constant_override("separation", 16)
	_new_fields.add_child(new_row)
	var seed_column := VBoxContainer.new()
	seed_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_row.add_child(seed_column)
	seed_column.add_child(_field_label("Seed (opcional)"))
	_seed_edit.placeholder_text = "Aleatória"
	_seed_edit.custom_minimum_size.y = 40
	_seed_edit.text_changed.connect(func(_text: String) -> void: _validate())
	_seed_edit.text_submitted.connect(func(_text: String) -> void: _confirm_form())
	seed_column.add_child(_seed_edit)
	var terrain_column := VBoxContainer.new()
	terrain_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_row.add_child(terrain_column)
	terrain_column.add_child(_field_label("Terreno"))
	var terrain_row := HBoxContainer.new()
	terrain_row.add_theme_constant_override("separation", 4)
	terrain_column.add_child(terrain_row)
	var group := ButtonGroup.new()
	for type: int in TERRAIN_TYPES.size():
		var button := Button.new()
		button.text = TERRAIN_TYPES[type][0]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size.y = 40
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggled.connect(func(on: bool) -> void:
			if on:
				_terrain_type = type as WorldGen.TerrainType
				_terrain_hint.text = TERRAIN_TYPES[type][1])
		terrain_row.add_child(button)
		_terrain_buttons.append(button)
	_terrain_hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_terrain_hint.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	_terrain_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_new_fields.add_child(_terrain_hint)
	_form_error.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	_form_error.custom_minimum_size.y = 24
	_form_page.add_child(_form_error)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	_form_page.add_child(buttons)
	buttons.add_child(_button("Cancelar", _show_list, false))
	_form_confirm = _button("", _confirm_form, true)
	buttons.add_child(_form_confirm)


func _build_delete_page(parent: Control) -> void:
	_delete_page.add_theme_constant_override("separation", 12)
	parent.add_child(_delete_page)
	var title := Label.new()
	title.text = "Apagar mundo"
	title.add_theme_font_size_override("font_size", 26)
	_delete_page.add_child(title)
	_delete_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_delete_page.add_child(_delete_text)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	_delete_page.add_child(buttons)
	buttons.add_child(_button("Cancelar", _show_list, false))
	var confirm := _button("Apagar para sempre", func() -> void:
		WorldSaves.delete(_target)
		_show_list(), false)
	confirm.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.DANGER.darkened(0.2), 8))
	confirm.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.DANGER, 8))
	buttons.add_child(confirm)


func _build_prototypes_page(parent: Control) -> void:
	_prototypes_page.add_theme_constant_override("separation", 12)
	_prototypes_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(_prototypes_page)
	var title := Label.new()
	title.text = "Protótipos"
	title.add_theme_font_size_override("font_size", 26)
	_prototypes_page.add_child(title)
	var hint := Label.new()
	hint.text = "Testes de visual soltos do jogo, com um painel de parâmetros. Nada é salvo; " \
			+ "Esc lá dentro volta para cá."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_prototypes_page.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_prototypes_page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for prototype: Array in PROTOTYPES:
		assert(ResourceLoader.exists(prototype[2]), "Protótipo sem cena: %s" % prototype[2])
		var open := _open_scene.bind(prototype[2], prototype[0], "Abrindo o protótipo…")
		var card := _card(open)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		row.add_child(_card_texts(prototype[0], prototype[1]))
		row.add_child(_button("Abrir", open, true))
		list.add_child(card)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	_prototypes_page.add_child(buttons)
	buttons.add_child(_button("Voltar", _show_list, false))


func _show_page(page: Control) -> void:
	for other: Control in [_list_page, _form_page, _delete_page, _prototypes_page]:
		other.visible = other == page


func _show_list() -> void:
	for child in _list.get_children():
		child.queue_free()
	var worlds := WorldSaves.list()
	if worlds.is_empty():
		_list.add_child(_empty_state())
	for info: Dictionary in worlds:
		_list.add_child(_world_card(info))
	_show_page(_list_page)


func _show_new() -> void:
	_target = ""
	_form_title.text = "Novo mundo"
	_form_hint.text = "O nome é só para você reconhecer o mundo. A seed decide o mapa: a " \
			+ "mesma seed e o mesmo terreno geram o mesmo mundo. Não dá para trocar depois."
	_name_edit.text = _free_name()
	_seed_edit.text = ""
	_terrain_buttons[WorldGen.TerrainType.NORMAL].button_pressed = true
	_new_fields.visible = true
	_form_confirm.text = "Criar e jogar"
	_open_form()


func _show_rename(info: Dictionary) -> void:
	_target = info.id
	_form_title.text = "Renomear mundo"
	_form_hint.text = "%s. Só o nome muda; o mundo continua igual." % _world_traits(info)
	_name_edit.text = info.name
	_new_fields.visible = false
	_form_confirm.text = "Salvar nome"
	_open_form()


func _open_form() -> void:
	_show_page(_form_page)
	_validate()
	_name_edit.grab_focus()
	_name_edit.select_all()


func _show_delete(info: Dictionary) -> void:
	_target = info.id
	_delete_text.text = "Apagar \"%s\"? O mundo, o jogador e o inventário somem, e não dá " % \
			info.name + "para desfazer."
	_show_page(_delete_page)


## Confere nome e seed e explica o erro embaixo dos campos, com o botão desativado.
func _validate() -> bool:
	var error := ""
	if _name_edit.text.strip_edges().is_empty():
		error = "Dê um nome ao mundo."
	elif _new_fields.visible and not _seed_edit.text.strip_edges().is_empty() \
			and not _seed_edit.text.strip_edges().is_valid_int():
		error = "A seed tem que ser um número inteiro, ou fique vazia para sortear."
	elif _new_fields.visible and _seed_edit.text.strip_edges().is_valid_int() \
			and _seed_edit.text.strip_edges().to_int() < 0:
		error = "A seed não pode ser negativa."
	_form_error.text = error
	_form_confirm.disabled = not error.is_empty()
	return error.is_empty()


func _confirm_form() -> void:
	if not _validate():
		return
	var world_name := _name_edit.text.strip_edges()
	if _target.is_empty():
		var seed_text := _seed_edit.text.strip_edges()
		_play(WorldSaves.create(world_name, seed_text.to_int() if seed_text != "" else -1,
				_terrain_type))
	else:
		WorldSaves.rename(_target, world_name)
		_show_list()


## Mostra a tela de carregamento e espera esse quadro ser desenhado antes de trocar de cena,
## porque a montagem do jogo trava a tela por um instante. A cena do jogo mostra a mesma tela
## até o mundo ficar pronto.
func _play(id: String) -> void:
	WorldSaves.current = id
	_open_scene(GAME_SCENE, WorldSaves.info(id).name, "Abrindo o mundo…")


func _open_dev() -> void:
	_open_scene(DEV_SCENE, "Modo desenvolvedor", "Abrindo o chão de teste…")


func _open_build_test() -> void:
	_open_scene(BUILD_TEST_SCENE, "Teste da construção", "Abrindo o chão de teste…")


func _open_scene(path: String, heading: String, stage: String) -> void:
	var loading := LoadingScreen.new()
	loading.show_world(heading, stage)
	add_child(loading)
	await RenderingServer.frame_post_draw
	var error := get_tree().change_scene_to_file(path)
	assert(error == OK, "Não abriu %s (erro %d)" % [path, error])


func _world_card(info: Dictionary) -> Control:
	var card := _card(_play.bind(info.id))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	row.add_child(_card_texts(info.name,
			"Jogado %s  ·  %s" % [_when(info.played), _world_traits(info)]))
	row.add_child(_button("Renomear", _show_rename.bind(info), false))
	var delete := _button("Apagar", _show_delete.bind(info), false)
	delete.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.DANGER, 8))
	row.add_child(delete)
	row.add_child(_button("Jogar", _play.bind(info.id), true))
	return card


## Cartão das listas, que clareia sob o mouse; clique duplo nele faz a ação principal.
func _card(double_click: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	var normal := UiStyle.box(Color(0.15, 0.18, 0.22), 8)
	normal.set_content_margin_all(12)
	var hover := UiStyle.box(Color(0.2, 0.24, 0.29), 8)
	hover.set_content_margin_all(12)
	card.add_theme_stylebox_override("panel", normal)
	card.mouse_entered.connect(func() -> void: card.add_theme_stylebox_override("panel", hover))
	card.mouse_exited.connect(func() -> void:
		if not card.get_global_rect().has_point(card.get_global_mouse_position()):
			card.add_theme_stylebox_override("panel", normal))
	card.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.double_click and button.button_index == MOUSE_BUTTON_LEFT:
			double_click.call())
	return card


## Nome em cima e uma linha apagada embaixo, ocupando o resto da linha do cartão.
func _card_texts(heading: String, details_text: String) -> Control:
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := Label.new()
	name_label.text = heading
	name_label.clip_text = true
	name_label.add_theme_font_size_override("font_size", 19)
	texts.add_child(name_label)
	var details := Label.new()
	details.text = details_text
	details.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	details.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	texts.add_child(details)
	return texts


func _empty_state() -> Control:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.custom_minimum_size.y = LIST_HEIGHT
	box.add_theme_constant_override("separation", 10)
	var heading := Label.new()
	heading.text = "Nenhum mundo ainda"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 20)
	box.add_child(heading)
	var text := Label.new()
	text.text = "Crie o primeiro mundo para começar a explorar."
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	box.add_child(text)
	var center := CenterContainer.new()
	center.add_child(_button("Criar mundo", _show_new, true))
	box.add_child(center)
	return box


## "agora há pouco", "há 5 min", "há 3 h", "ontem" ou a data.
func _when(unix: int) -> String:
	var ago := int(Time.get_unix_time_from_system()) - unix
	if ago < 60:
		return "agora há pouco"
	if ago < 3600:
		return "há %d min" % (ago / 60)
	if ago < 86400:
		return "há %d h" % (ago / 3600)
	if ago < 172800:
		return "ontem"
	var date := Time.get_datetime_dict_from_unix_time(unix)
	return "em %02d/%02d/%d" % [date.day, date.month, date.year]


## "Seed 1234 · Plano"; o terreno normal não aparece, porque é o comum.
func _world_traits(info: Dictionary) -> String:
	if int(info.terrain_type) == WorldGen.TerrainType.NORMAL:
		return "Seed %d" % info.seed
	return "Seed %d  ·  %s" % [info.seed, TERRAIN_TYPES[int(info.terrain_type)][0]]


## "Mundo N" com o primeiro N que ainda não tem nome igual.
func _free_name() -> String:
	var used := {}
	for info: Dictionary in WorldSaves.list():
		used[info.name] = true
	var n := 1
	while used.has("Mundo %d" % n):
		n += 1
	return "Mundo %d" % n


func _field_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	return label


## Botão do tema; o principal ganha a cor de destaque.
func _button(text: String, action: Callable, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 40)
	if primary:
		button.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.ACCENT.darkened(0.35), 8))
		button.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.ACCENT.darkened(0.2), 8))
		button.add_theme_stylebox_override("pressed", UiStyle.box(UiStyle.ACCENT.darkened(0.45), 8))
	button.pressed.connect(action)
	return button
