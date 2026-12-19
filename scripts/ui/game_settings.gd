class_name GameSettings
extends RefCounted
## Configurações do jogador: atalhos, V-Sync, mouse travado, modo desenvolvedor e os poucos
## parâmetros que o menu de pausa mostra (distância de visão, grama, névoa, câmera). Tudo vai
## para um arquivo próprio, separado dos parâmetros do terreno, e é gravado a cada mudança.
##
## Os atalhos viram ações do InputMap. Quem lê usa Input.is_action_pressed(nome) ou
## event.is_action_pressed(nome) em _unhandled_input (não em _unhandled_key_input, porque o
## atalho pode ser um botão do mouse), e GameSettings.key_name(nome) para escrever na tela.
##
## Um atalho é {"key": tecla física} ou {"mouse": botão do mouse}.

signal bindings_changed
signal dev_mode_changed(on: bool)
signal creative_changed(on: bool)

const PATH := "user://configuracoes.cfg"
## Sobe quando as teclas padrão mudam de um jeito que bate com atalhos já gravados: aí os
## atalhos gravados com outra versão são descartados e voltam os padrões.
const BINDINGS_VERSION := 3
## Parâmetros de TerrainParams que o menu de pausa altera. O valor gravado aqui vale por cima
## do arquivo de parâmetros do terreno.
const PARAM_KEYS: Array[String] = ["load_radius", "grass_radius", "fog_on", "camera_mode",
		"camera_sensitivity"]
## Esc abre e fecha o menu, e 1 a 9 escolhem o espaço da hotbar.
const RESERVED_KEYS: Array[Key] = [KEY_ESCAPE, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7,
		KEY_8, KEY_9]
## Botão direito gira a câmera (scripts/orbit_camera.gd) e a roda troca o espaço da hotbar
## (com a tecla de "zoom_modifier" segura, faz o zoom).
const RESERVED_BUTTONS: Array[MouseButton] = [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP,
		MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
## [ação, nome no menu, atalho padrão]
const ACTIONS: Array = [
	["move_forward", "Andar para frente", {"key": KEY_W}],
	["move_back", "Andar para trás", {"key": KEY_S}],
	["move_left", "Andar para a esquerda", {"key": KEY_A}],
	["move_right", "Andar para a direita", {"key": KEY_D}],
	["sprint", "Correr / voar rápido", {"key": KEY_SHIFT}],
	["jump", "Pular / subir / decolar", {"key": KEY_SPACE}],
	["descend", "Descer no voo / mergulhar", {"key": KEY_CTRL}],
	["attack", "Golpear (coletar madeira e pedra)", {"mouse": MOUSE_BUTTON_LEFT}],
	["use_item", "Usar item da hotbar", {"key": KEY_G}],
	["build_menu", "Construção: escolher a peça", {"key": KEY_B}],
	["build_rotate", "Construção: girar a peça", {"key": KEY_T}],
	["build_grid", "Construção: ligar ou desligar a grade", {"key": KEY_V}],
	["build_remove", "Construção: desmontar peça", {"key": KEY_X}],
	["build_tilt", "Construção: deitar ou levantar o pilar", {"key": KEY_C}],
	["build_more", "Construção: mais degraus na escada, subir o telhado", {"key": KEY_UP}],
	["build_less", "Construção: menos degraus na escada, descer o telhado", {"key": KEY_DOWN}],
	["toggle_fly", "Ligar ou desligar o voo", {"key": KEY_F}],
	["respawn", "Voltar ao início", {"key": KEY_P}],
	["mount", "Montar no quero-quero / usar estação de trabalho", {"key": KEY_E}],
	["glide", "Planar / bater as asas", {"key": KEY_Q}],
	["zoom_modifier", "Zoom da câmera (segure + roda)", {"key": KEY_ALT}],
	["inventory", "Abrir o inventário", {"key": KEY_TAB}],
	["map", "Abrir o mapa", {"key": KEY_M}],
	["dev_panel", "Esconder o painel do desenvolvedor", {"key": KEY_F1}],
	["keys_help", "Mostrar ou esconder a ajuda das teclas", {"key": KEY_H}],
]
const KEY_NAMES: Dictionary = {
	KEY_SPACE: "Espaço", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_TAB: "Tab",
	KEY_ENTER: "Enter", KEY_BACKSPACE: "Backspace", KEY_CAPSLOCK: "Caps Lock",
	KEY_UP: "Seta ↑", KEY_DOWN: "Seta ↓", KEY_LEFT: "Seta ←", KEY_RIGHT: "Seta →",
}
const BUTTON_NAMES: Dictionary = {
	MOUSE_BUTTON_LEFT: "Botão esquerdo", MOUSE_BUTTON_MIDDLE: "Botão do meio",
	MOUSE_BUTTON_XBUTTON1: "Botão lateral 1", MOUSE_BUTTON_XBUTTON2: "Botão lateral 2",
}

var params: TerrainParams
var vsync := false
var dev_mode := false
## Cursor preso e escondido: o mouse gira a câmera sem segurar o botão direito.
var mouse_lock := false
## Modo criativo: fabricar não pede nem gasta materiais (aplicado em Crafting.creative).
var creative := false
## Ajuda das teclas no canto da tela (scripts/ui/control_panel.gd).
var keys_help := true


## Registra as ações com as teclas padrão, lê o arquivo (se houver) e aplica tudo. Chamar
## depois de carregar os parâmetros do terreno e antes de alguém ler teclas.
func load_and_apply(terrain_params: TerrainParams) -> void:
	params = terrain_params
	for action: Array in ACTIONS:
		if not InputMap.has_action(action[0]):
			InputMap.add_action(action[0])
		_set_binding(action[0], action[2])
	var config := ConfigFile.new()
	var error := config.load(PATH)
	if error == OK:
		if config.get_value("atalhos", "versao", 1) == BINDINGS_VERSION:
			for action: Array in ACTIONS:
				_set_binding(action[0], config.get_value("atalhos", action[0], action[2]))
		vsync = config.get_value("graficos", "vsync", vsync)
		dev_mode = config.get_value("jogo", "dev_mode", dev_mode)
		mouse_lock = config.get_value("controles", "mouse_lock", mouse_lock)
		creative = config.get_value("jogo", "creative", creative)
		keys_help = config.get_value("jogo", "keys_help", keys_help)
		for key: String in PARAM_KEYS:
			params.values[key] = config.get_value("parametros", key, params.values[key])
	elif error != ERR_FILE_NOT_FOUND:
		push_error("Não foi possível ler %s (erro %d)" % [PATH, error])
	_apply_vsync()
	Crafting.creative = creative


func save() -> void:
	var config := ConfigFile.new()
	for action: Array in ACTIONS:
		config.set_value("atalhos", action[0], binding_of(action[0]))
	config.set_value("atalhos", "versao", BINDINGS_VERSION)
	config.set_value("graficos", "vsync", vsync)
	config.set_value("jogo", "dev_mode", dev_mode)
	config.set_value("jogo", "creative", creative)
	config.set_value("jogo", "keys_help", keys_help)
	config.set_value("controles", "mouse_lock", mouse_lock)
	for key: String in PARAM_KEYS:
		config.set_value("parametros", key, params.values[key])
	var error := config.save(PATH)
	if error != OK:
		push_error("Não foi possível gravar %s (erro %d)" % [PATH, error])


func set_param(key: String, value: Variant) -> void:
	assert(key in PARAM_KEYS, "Parâmetro %s não é do menu de pausa" % key)
	params.set_value(key, value)
	save()


func set_vsync(on: bool) -> void:
	vsync = on
	_apply_vsync()
	save()


func set_mouse_lock(on: bool) -> void:
	mouse_lock = on
	save()


func set_keys_help(on: bool) -> void:
	keys_help = on
	save()


func set_creative(on: bool) -> void:
	creative = on
	Crafting.creative = on
	save()
	creative_changed.emit(on)


func set_dev_mode(on: bool) -> void:
	dev_mode = on
	save()
	dev_mode_changed.emit(on)


## Liga o atalho à ação. Se outra ação já usava esse atalho, as duas trocam, e a outra é
## devolvida para o menu avisar. Sem troca devolve "".
func bind(action: String, binding: Dictionary) -> String:
	assert(is_allowed(binding), "Atalho reservado: %s" % binding_name(binding))
	var old_binding := binding_of(action)
	var swapped := ""
	for other: Array in ACTIONS:
		if other[0] != action and binding_of(other[0]) == binding:
			_set_binding(other[0], old_binding)
			swapped = other[0]
	_set_binding(action, binding)
	save()
	bindings_changed.emit()
	return swapped


func reset_bindings() -> void:
	for action: Array in ACTIONS:
		_set_binding(action[0], action[2])
	save()
	bindings_changed.emit()


## Atalho que o menu aceita vindo deste evento ({} se o evento não serve: tecla solta, roda...).
static func binding_from_event(event: InputEvent) -> Dictionary:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		return {"key": key.physical_keycode}
	var button := event as InputEventMouseButton
	if button != null and button.pressed:
		return {"mouse": button.button_index}
	return {}


static func is_allowed(binding: Dictionary) -> bool:
	if binding.has("key"):
		return binding.key not in RESERVED_KEYS
	return binding.mouse not in RESERVED_BUTTONS


static func binding_of(action: String) -> Dictionary:
	var events := InputMap.action_get_events(action)
	assert(events.size() == 1, "A ação %s devia ter um atalho" % action)
	var key := events[0] as InputEventKey
	if key != null:
		return {"key": key.physical_keycode}
	return {"mouse": (events[0] as InputEventMouseButton).button_index}


## Nome do atalho da ação no teclado e mouse do jogador (ex.: "E", "Espaço", "Botão esquerdo").
static func key_name(action: String) -> String:
	return binding_name(binding_of(action))


static func binding_name(binding: Dictionary) -> String:
	if binding.has("mouse"):
		return BUTTON_NAMES.get(binding.mouse, "Botão %d do mouse" % binding.mouse)
	var physical_key: Key = binding.key
	if KEY_NAMES.has(physical_key):
		return KEY_NAMES[physical_key]
	# Sem tela (testes headless) não há layout de teclado para consultar: vale o nome da tecla
	# física, que é o do layout americano.
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(physical_key)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(physical_key))


## As quatro teclas de andar juntas, como "WASD" (frente, esquerda, trás, direita).
static func move_keys_name() -> String:
	var names: Array[String] = []
	for action: String in ["move_forward", "move_left", "move_back", "move_right"]:
		names.append(key_name(action))
	var joined := "".join(names)
	return joined if joined.length() == 4 else " ".join(names)


static func action_label(action: String) -> String:
	for entry: Array in ACTIONS:
		if entry[0] == action:
			return entry[1]
	assert(false, "Ação desconhecida: %s" % action)
	return action


func _set_binding(action: String, binding: Dictionary) -> void:
	var event: InputEvent
	if binding.has("key"):
		var key := InputEventKey.new()
		key.physical_keycode = binding.key
		event = key
	else:
		var button := InputEventMouseButton.new()
		button.button_index = binding.mouse
		event = button
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event)


func _apply_vsync() -> void:
	DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
