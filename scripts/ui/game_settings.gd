class_name GameSettings
extends RefCounted
## Configurações do jogador: atalhos, V-Sync, mouse travado, modo desenvolvedor e os poucos parâmetros que o
## menu de pausa mostra (distância de visão, grama, câmera). Tudo vai para um arquivo próprio,
## separado dos parâmetros do terreno, e é gravado a cada mudança.
##
## Os atalhos viram ações do InputMap. Quem lê teclas usa Input.is_action_pressed(nome) e
## GameSettings.key_name(nome) para escrever a tecla na tela.

signal bindings_changed
signal dev_mode_changed(on: bool)

const PATH := "user://configuracoes.cfg"
## Parâmetros de TerrainParams que o menu de pausa altera. O valor gravado aqui vale por cima
## do arquivo de parâmetros do terreno.
const PARAM_KEYS: Array[String] = ["load_radius", "grass_radius", "fog_on", "camera_mode",
		"camera_sensitivity"]
## Esc abre e fecha o menu, então não pode ser atalho de nada.
const RESERVED_KEY := KEY_ESCAPE
## [ação, nome no menu, tecla física padrão]
const ACTIONS: Array = [
	["move_forward", "Andar para frente", KEY_W],
	["move_back", "Andar para trás", KEY_S],
	["move_left", "Andar para a esquerda", KEY_A],
	["move_right", "Andar para a direita", KEY_D],
	["sprint", "Correr / voar rápido", KEY_SHIFT],
	["jump", "Pular / subir / decolar", KEY_SPACE],
	["descend", "Descer no voo / mergulhar", KEY_CTRL],
	["toggle_fly", "Ligar ou desligar o voo", KEY_F],
	["respawn", "Voltar ao início", KEY_R],
	["mount", "Montar ou descer do quero-quero", KEY_E],
	["glide", "Planar / bater as asas", KEY_Q],
	["dev_panel", "Esconder o painel do desenvolvedor", KEY_TAB],
]
const KEY_NAMES: Dictionary = {
	KEY_SPACE: "Espaço", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_TAB: "Tab",
	KEY_ENTER: "Enter", KEY_BACKSPACE: "Backspace", KEY_CAPSLOCK: "Caps Lock",
	KEY_UP: "Seta ↑", KEY_DOWN: "Seta ↓", KEY_LEFT: "Seta ←", KEY_RIGHT: "Seta →",
}

var params: TerrainParams
var vsync := false
var dev_mode := false
## Cursor preso e escondido: o mouse gira a câmera sem segurar o botão direito.
var mouse_lock := false


## Registra as ações com as teclas padrão, lê o arquivo (se houver) e aplica tudo. Chamar
## depois de carregar os parâmetros do terreno e antes de alguém ler teclas.
func load_and_apply(terrain_params: TerrainParams) -> void:
	params = terrain_params
	for action: Array in ACTIONS:
		if not InputMap.has_action(action[0]):
			InputMap.add_action(action[0])
		_set_key(action[0], action[2])
	var config := ConfigFile.new()
	var error := config.load(PATH)
	if error == OK:
		for action: Array in ACTIONS:
			_set_key(action[0], config.get_value("atalhos", action[0], action[2]))
		vsync = config.get_value("graficos", "vsync", vsync)
		dev_mode = config.get_value("jogo", "dev_mode", dev_mode)
		mouse_lock = config.get_value("controles", "mouse_lock", mouse_lock)
		for key: String in PARAM_KEYS:
			params.values[key] = config.get_value("parametros", key, params.values[key])
	elif error != ERR_FILE_NOT_FOUND:
		push_error("Não foi possível ler %s (erro %d)" % [PATH, error])
	_apply_vsync()


func save() -> void:
	var config := ConfigFile.new()
	for action: Array in ACTIONS:
		config.set_value("atalhos", action[0], key_of(action[0]))
	config.set_value("graficos", "vsync", vsync)
	config.set_value("jogo", "dev_mode", dev_mode)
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


func set_dev_mode(on: bool) -> void:
	dev_mode = on
	save()
	dev_mode_changed.emit(on)


## Liga a tecla à ação. Se outra ação já usava essa tecla, as duas trocam de tecla, e a
## outra é devolvida para o menu avisar. Sem troca devolve "".
func bind(action: String, physical_key: Key) -> String:
	assert(physical_key != RESERVED_KEY, "Esc é reservado ao menu")
	var old_key := key_of(action)
	var swapped := ""
	for other: Array in ACTIONS:
		if other[0] != action and key_of(other[0]) == physical_key:
			_set_key(other[0], old_key)
			swapped = other[0]
	_set_key(action, physical_key)
	save()
	bindings_changed.emit()
	return swapped


func reset_bindings() -> void:
	for action: Array in ACTIONS:
		_set_key(action[0], action[2])
	save()
	bindings_changed.emit()


static func key_of(action: String) -> Key:
	var events := InputMap.action_get_events(action)
	assert(events.size() == 1, "A ação %s devia ter uma tecla" % action)
	return (events[0] as InputEventKey).physical_keycode


## Nome da tecla da ação no teclado do jogador (ex.: "E", "Espaço").
static func key_name(action: String) -> String:
	return physical_key_name(key_of(action))


static func physical_key_name(physical_key: Key) -> String:
	if KEY_NAMES.has(physical_key):
		return KEY_NAMES[physical_key]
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


func _set_key(action: String, physical_key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = physical_key
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event)


func _apply_vsync() -> void:
	DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
