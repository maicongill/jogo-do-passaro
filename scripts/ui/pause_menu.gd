class_name PauseMenu
extends CanvasLayer
## Menu do Esc. Pausa o jogo e mostra duas páginas: a principal (continuar, configurações,
## salvar o mundo, voltar aos mundos, modo desenvolvedor, modo criativo, sair) e a de
## configurações, com as abas Gráficos, Câmera e Atalhos. Esc volta uma página; na principal,
## fecha o menu. Também mostra o aviso discreto "Mundo salvo", inclusive no salvamento automático.

const PANEL_WIDTH := 560.0
const PAGE_HEIGHT := 400.0
const BUTTON_HEIGHT := 46.0
const ROW_LABEL_WIDTH := 220.0
const WORLD_MENU := "res://world_menu.tscn"
## Aviso "Mundo salvo": quanto fica e quanto leva para sumir, em segundos.
const SAVED_TIME := 1.6
const SAVED_FADE := 0.6

var settings: GameSettings
var params: TerrainParams
var world: WorldSession

var _overlay := ColorRect.new()
var _main_page := VBoxContainer.new()
var _main_buttons := VBoxContainer.new()
var _quit_confirm := VBoxContainer.new()
var _settings_page := VBoxContainer.new()
var _feedback := Label.new()
var _saved_notice := Label.new()
var _saved_tween: Tween
var _settings_feedback := Label.new()
var _dev_check := CheckButton.new()
var _creative_check := CheckButton.new()
var _view_slider := HSlider.new()
var _view_value := Label.new()
var _grass_slider := HSlider.new()
var _grass_value := Label.new()
var _vsync_check := CheckButton.new()
var _fog_check := CheckButton.new()
var _mouse_lock_check := CheckButton.new()
var _camera_buttons: Array[Button] = []
var _sensitivity_slider := HSlider.new()
var _sensitivity_value := Label.new()
var _key_buttons: Dictionary = {}
## Ação esperando a tecla nova, ou "".
var _waiting_action := ""
## Slider -> [rótulo do valor, função que formata o valor].
var _slider_formats: Dictionary = {}
## Rótulo de aviso -> tween que apaga ele.
var _flash_tweens: Dictionary = {}


func setup(game_settings: GameSettings, terrain_params: TerrainParams,
		world_session: WorldSession) -> void:
	settings = game_settings
	params = terrain_params
	world = world_session
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_overlay.visible = false
	_saved_notice.text = "✓  Mundo salvo"
	_saved_notice.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_saved_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_saved_notice.offset_left = 16
	_saved_notice.offset_top = -16
	_saved_notice.offset_bottom = -16
	_saved_notice.add_theme_color_override("font_color", UiStyle.ACCENT)
	_saved_notice.add_theme_constant_override("outline_size", 6)
	_saved_notice.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_saved_notice.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE)
	_saved_notice.modulate.a = 0.0
	add_child(_saved_notice)
	world.saved.connect(_on_world_saved)


func is_open() -> bool:
	return _overlay.visible


func open() -> void:
	_refresh()
	_show_main()
	_overlay.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	_cancel_rebind()
	_overlay.visible = false
	get_tree().paused = false


## Em _input, antes de tudo: com o menu aberto, nenhuma tecla vaza para o jogo.
func _input(event: InputEvent) -> void:
	if not _waiting_action.is_empty():
		_rebind_input(event)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if not is_open():
		open()
	elif _quit_confirm.visible:
		_show_main()
	elif _settings_page.visible:
		_show_main()
	else:
		close()


func _build() -> void:
	_overlay.color = Color(0.02, 0.03, 0.05, 0.6)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.theme = UiStyle.make_theme()
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = PANEL_WIDTH
	center.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	_build_main_page(stack)
	_build_settings_page(stack)


func _build_main_page(parent: Control) -> void:
	_main_page.add_theme_constant_override("separation", 10)
	parent.add_child(_main_page)
	var title := Label.new()
	title.text = "Pausado"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	_main_page.add_child(title)
	_main_page.add_child(_dim_label("%s  ·  Esc volta ao jogo" % world.world_name,
			HORIZONTAL_ALIGNMENT_CENTER))
	_main_page.add_child(_spacer(6))

	_main_buttons.add_theme_constant_override("separation", 8)
	_main_page.add_child(_main_buttons)
	_main_buttons.add_child(_menu_button("Continuar", close))
	_main_buttons.add_child(_menu_button("Configurações", _show_settings))
	_main_buttons.add_child(_menu_button("Salvar o mundo", _save_world))
	_main_buttons.add_child(_menu_button("Voltar aos mundos", _back_to_worlds))
	_main_buttons.add_child(_menu_switch(_dev_check, "Modo desenvolvedor",
			"Mostra o painel lateral com os parâmetros do mundo", settings.set_dev_mode))
	_main_buttons.add_child(_menu_switch(_creative_check, "Modo criativo",
			"Fabricar não pede nem gasta materiais", settings.set_creative))
	var quit := _menu_button("Sair do jogo", _ask_quit)
	quit.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.DANGER, 8))
	_main_buttons.add_child(quit)

	_quit_confirm.add_theme_constant_override("separation", 8)
	_main_page.add_child(_quit_confirm)
	var question := Label.new()
	question.text = "Sair do jogo?"
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.add_theme_font_size_override("font_size", 20)
	_quit_confirm.add_child(question)
	_quit_confirm.add_child(_dim_label(
			"O mundo salva sozinho a cada 2 minutos. Sem salvar, perde o que foi feito desde o "
			+ "último salvamento.", HORIZONTAL_ALIGNMENT_CENTER))
	_quit_confirm.add_child(_menu_button("Salvar e sair", func() -> void:
		world.save()
		get_tree().quit()))
	var leave := _menu_button("Sair sem salvar", get_tree().quit)
	leave.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.DANGER, 8))
	_quit_confirm.add_child(leave)
	_quit_confirm.add_child(_menu_button("Cancelar", _show_main))

	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.add_theme_color_override("font_color", UiStyle.ACCENT)
	# Reserva a altura da linha para o painel não pular quando o aviso aparece.
	_feedback.custom_minimum_size.y = 24
	_main_page.add_child(_feedback)


func _build_settings_page(parent: Control) -> void:
	_settings_page.add_theme_constant_override("separation", 10)
	parent.add_child(_settings_page)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_settings_page.add_child(header)
	var back := Button.new()
	back.text = "‹  Voltar"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(110, 38)
	back.tooltip_text = "Esc"
	back.pressed.connect(_show_main)
	header.add_child(back)
	var title := Label.new()
	title.text = "Configurações"
	title.add_theme_font_size_override("font_size", 24)
	header.add_child(title)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	_settings_page.add_child(tabs)
	var group := ButtonGroup.new()
	_build_graphics_tab(_add_tab(tabs, group, "Gráficos"))
	_build_camera_tab(_add_tab(tabs, group, "Câmera e mouse"))
	_build_keys_tab(_add_tab(tabs, group, "Atalhos"))
	(tabs.get_child(0) as Button).button_pressed = true

	_settings_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings_feedback.add_theme_color_override("font_color", UiStyle.ACCENT)
	_settings_feedback.custom_minimum_size.y = 24
	_settings_page.add_child(_settings_feedback)


## Botão da aba e a página dela. As páginas têm a mesma altura, então trocar de aba não muda
## o tamanho do painel.
func _add_tab(tabs: Control, group: ButtonGroup, title: String) -> VBoxContainer:
	var button := Button.new()
	button.text = title
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 38
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = PAGE_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.visible = false
	_settings_page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	button.toggled.connect(func(open: bool) -> void:
		scroll.visible = open
		_cancel_rebind())
	return list


func _build_graphics_tab(list: Control) -> void:
	var chunk_size := params.f("chunk_size")
	var view_entry := _schema_entry("load_radius")
	_add_slider_row(list, "Distância de visão",
			"Até onde o mundo é carregado. Mais longe pesa mais.",
			_view_slider, _view_value, view_entry, func(value: float) -> String:
				return "%d m" % roundi(value * chunk_size))
	var grass_entry := _schema_entry("grass_radius")
	_add_slider_row(list, "Distância da grama",
			"Raio em volta do jogador onde a grama aparece.",
			_grass_slider, _grass_value, grass_entry, func(value: float) -> String:
				return "%d m" % roundi(value))
	_view_slider.value_changed.connect(func(value: float) -> void:
		settings.set_param("load_radius", value))
	_grass_slider.value_changed.connect(func(value: float) -> void:
		settings.set_param("grass_radius", value))

	_add_switch_row(list, "Névoa", "Esconde a borda do mundo carregado no horizonte.",
			_fog_check, func(on: bool) -> void: settings.set_param("fog_on", on))
	_add_switch_row(list, "V-Sync", "Prende o FPS à taxa da tela e evita o rasgo da imagem.",
			_vsync_check, settings.set_vsync)


func _build_camera_tab(list: Control) -> void:
	var row := _row(list, "Estilo de câmera", "")
	var group := ButtonGroup.new()
	# Índices de OrbitCamera.Mode.
	for mode: Array in [[OrbitCamera.Mode.THIRD_PERSON, "Terceira pessoa"],
			[OrbitCamera.Mode.FIRST_PERSON, "Primeira pessoa"]]:
		var button := Button.new()
		button.text = mode[1]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size.y = 38
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var index: int = mode[0]
		button.toggled.connect(func(on: bool) -> void:
			if on:
				settings.set_param("camera_mode", index))
		row.add_child(button)
		_camera_buttons.append(button)

	var entry := _schema_entry("camera_sensitivity")
	_add_slider_row(list, "Sensibilidade do mouse",
			"Velocidade com que o mouse gira a câmera.",
			_sensitivity_slider, _sensitivity_value, entry, func(value: float) -> String:
				return "%d" % roundi(value * 100.0))
	_sensitivity_slider.value_changed.connect(func(value: float) -> void:
		settings.set_param("camera_sensitivity", value))
	_add_switch_row(list, "Travar o mouse",
			"O mouse gira a câmera sem segurar o botão direito. Fica livre com o painel do desenvolvedor aberto.",
			_mouse_lock_check, settings.set_mouse_lock)


func _build_keys_tab(list: Control) -> void:
	list.add_child(_dim_label("Clique num atalho e aperte a tecla ou o botão do mouse novo. Esc cancela.",
			HORIZONTAL_ALIGNMENT_LEFT))
	for action: Array in GameSettings.ACTIONS:
		var row := _row(list, action[1], "")
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(150, 36)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action_name: String = action[0]
		button.pressed.connect(func() -> void: _start_rebind(action_name))
		row.add_child(button)
		_key_buttons[action_name] = button
	# Atalhos que não se trocam, para o jogador saber que existem.
	for fixed: Array in [["Abrir este menu", "Esc"], ["Escolher espaço da hotbar", "1 a 9 ou roda"],
			["Girar a câmera", "Botão direito"]]:
		var row := _row(list, fixed[0], "")
		var label := Label.new()
		label.text = "%s (fixo)" % fixed[1]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
		row.add_child(label)
	list.add_child(_spacer(4))
	var reset := Button.new()
	reset.text = "Restaurar atalhos padrão"
	reset.focus_mode = Control.FOCUS_NONE
	reset.custom_minimum_size.y = 38
	reset.pressed.connect(func() -> void:
		_cancel_rebind()
		settings.reset_bindings()
		_refresh_keys()
		_flash(_settings_feedback, "Atalhos padrão restaurados"))
	list.add_child(reset)


func _start_rebind(action: String) -> void:
	_cancel_rebind()
	_waiting_action = action
	var button: Button = _key_buttons[action]
	button.text = "Aperte uma tecla ou botão…"
	button.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.ACCENT.darkened(0.55), 6, UiStyle.ACCENT))
	button.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.ACCENT.darkened(0.55), 6, UiStyle.ACCENT))


## Esperando o atalho novo: a primeira tecla ou botão do mouse vira o atalho. Esc cancela; a
## roda passa (para rolar a lista) e os outros atalhos reservados só avisam.
func _rebind_input(event: InputEvent) -> void:
	var binding := GameSettings.binding_from_event(event)
	if binding.is_empty():
		return
	if binding.get("mouse") in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	get_viewport().set_input_as_handled()
	if binding.get("key") == KEY_ESCAPE:
		_cancel_rebind()
	elif not GameSettings.is_allowed(binding):
		_flash(_settings_feedback, "%s é fixo (menu, hotbar ou câmera). Escolha outro." %
				GameSettings.binding_name(binding))
	else:
		_finish_rebind(binding)


func _finish_rebind(binding: Dictionary) -> void:
	var action := _waiting_action
	_cancel_rebind()
	var swapped := settings.bind(action, binding)
	_refresh_keys()
	var text := "%s: %s" % [GameSettings.action_label(action), GameSettings.key_name(action)]
	if not swapped.is_empty():
		text += "   (trocou com “%s”, que agora usa %s)" % [
				GameSettings.action_label(swapped), GameSettings.key_name(swapped)]
	_flash(_settings_feedback, text)


func _cancel_rebind() -> void:
	if _waiting_action.is_empty():
		return
	var button: Button = _key_buttons[_waiting_action]
	button.remove_theme_stylebox_override("normal")
	button.remove_theme_stylebox_override("hover")
	_waiting_action = ""
	_refresh_keys()


func _save_world() -> void:
	world.save()
	_flash(_feedback, "✓  Mundo salvo")


## Salva e volta para a tela de mundos. A pausa sai antes, porque ela vale para a árvore toda e
## a tela de mundos não a desliga.
func _back_to_worlds() -> void:
	world.save()
	get_tree().paused = false
	var error := get_tree().change_scene_to_file(WORLD_MENU)
	assert(error == OK, "Não abriu %s (erro %d)" % [WORLD_MENU, error])


## Aviso discreto no canto de baixo à esquerda, por cima do jogo, a cada salvamento. Com o menu
## aberto o aviso já aparece dentro dele.
func _on_world_saved() -> void:
	if is_open():
		return
	_saved_notice.modulate.a = 1.0
	if _saved_tween != null:
		_saved_tween.kill()
	_saved_tween = create_tween()
	_saved_tween.tween_interval(SAVED_TIME)
	_saved_tween.tween_property(_saved_notice, "modulate:a", 0.0, SAVED_FADE)


func _ask_quit() -> void:
	_main_buttons.visible = false
	_quit_confirm.visible = true
	_feedback.text = ""


func _show_main() -> void:
	_cancel_rebind()
	_settings_page.visible = false
	_quit_confirm.visible = false
	_main_buttons.visible = true
	_main_page.visible = true


func _show_settings() -> void:
	_main_page.visible = false
	_settings_feedback.text = ""
	_settings_page.visible = true


## Os valores podem ter mudado pelo painel do desenvolvedor enquanto o menu estava fechado.
func _refresh() -> void:
	_dev_check.set_pressed_no_signal(settings.dev_mode)
	_creative_check.set_pressed_no_signal(settings.creative)
	_view_slider.set_value_no_signal(params.f("load_radius"))
	_grass_slider.set_value_no_signal(params.f("grass_radius"))
	_sensitivity_slider.set_value_no_signal(params.f("camera_sensitivity"))
	_update_slider_labels()
	_set_switch(_vsync_check, settings.vsync)
	_set_switch(_fog_check, params.b("fog_on"))
	_set_switch(_mouse_lock_check, settings.mouse_lock)
	# "Vista de cima" só existe no painel do desenvolvedor: aí nenhum dos dois fica marcado.
	var mode := params.i("camera_mode")
	_camera_buttons[0].set_pressed_no_signal(mode == OrbitCamera.Mode.THIRD_PERSON)
	_camera_buttons[1].set_pressed_no_signal(mode == OrbitCamera.Mode.FIRST_PERSON)
	_refresh_keys()


func _refresh_keys() -> void:
	for action: String in _key_buttons:
		if action != _waiting_action:
			(_key_buttons[action] as Button).text = GameSettings.key_name(action)


func _flash(label: Label, text: String) -> void:
	label.text = text
	label.modulate.a = 1.0
	if _flash_tweens.has(label):
		(_flash_tweens[label] as Tween).kill()
	var tween := create_tween()
	tween.tween_interval(2.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	_flash_tweens[label] = tween


func _schema_entry(key: String) -> Dictionary:
	for entry: Dictionary in TerrainParams.schema():
		if entry.key == key:
			return entry
	assert(false, "Parâmetro %s não está no schema" % key)
	return {}


## Linha com um interruptor à direita, que escreve "Ligado" ou "Desligado" ao lado.
func _add_switch_row(list: Control, title: String, hint: String, check: CheckButton,
		on_toggled: Callable) -> void:
	var row := _row(list, title, hint)
	check.focus_mode = Control.FOCUS_NONE
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	check.toggled.connect(func(on: bool) -> void:
		on_toggled.call(on)
		_set_switch(check, on))
	row.add_child(check)


func _set_switch(check: CheckButton, on: bool) -> void:
	check.set_pressed_no_signal(on)
	check.text = "Ligado" if on else "Desligado"


## Linha com o nome à esquerda (e uma explicação curta embaixo) e o controle à direita.
func _row(list: Control, title: String, hint: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size.y = 44
	var names := VBoxContainer.new()
	names.custom_minimum_size.x = ROW_LABEL_WIDTH
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 0)
	var label := Label.new()
	label.text = title
	names.add_child(label)
	if not hint.is_empty():
		var small := _dim_label(hint, HORIZONTAL_ALIGNMENT_LEFT)
		small.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 4)
		names.add_child(small)
	row.add_child(names)
	list.add_child(row)
	return row



func _add_slider_row(list: Control, title: String, hint: String, slider: HSlider,
		value_label: Label, entry: Dictionary, format: Callable) -> void:
	var row := _row(list, title, hint)
	slider.min_value = entry.min
	slider.max_value = entry.max
	slider.step = entry.step
	slider.focus_mode = Control.FOCUS_NONE
	# Sem isso a roda do mouse, ao rolar a lista, mudaria o valor.
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	value_label.custom_minimum_size.x = 72
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_slider_formats[slider] = [value_label, format]
	slider.value_changed.connect(func(_value: float) -> void: _update_slider_labels())


func _update_slider_labels() -> void:
	for slider: HSlider in _slider_formats:
		var pair: Array = _slider_formats[slider]
		(pair[0] as Label).text = (pair[1] as Callable).call(slider.value)


## Interruptor da tela principal: ocupa a linha inteira, com a altura e a caixa dos botões.
func _menu_switch(check: CheckButton, text: String, tooltip: String, on_toggled: Callable) \
		-> CheckButton:
	check.text = text
	check.custom_minimum_size.y = BUTTON_HEIGHT
	check.focus_mode = Control.FOCUS_NONE
	check.tooltip_text = tooltip
	for state: String in ["normal", "pressed"]:
		check.add_theme_stylebox_override(state, UiStyle.box(UiStyle.BUTTON, 8))
	for state: String in ["hover", "hover_pressed"]:
		check.add_theme_stylebox_override(state, UiStyle.box(UiStyle.HOVER, 8))
	check.toggled.connect(on_toggled)
	return check


func _menu_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = BUTTON_HEIGHT
	button.pressed.connect(action)
	return button


func _dim_label(text: String, alignment: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = alignment
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	return label


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer
