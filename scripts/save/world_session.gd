class_name WorldSession
extends Node
## O mundo aberto na cena do jogo: salva sozinho de tempos em tempos e ao fechar o jogo, e
## salva quando pedirem (botão do menu, volta ao menu de mundos).
##
## Cada sistema que tem estado no mundo se registra com `add_section(nome, salvar, carregar)`:
## `salvar` devolve um Dictionary e `carregar` recebe o mesmo Dictionary. Assim o save não
## precisa conhecer os sistemas, e cada sessão cuida da própria seção. O carregar roda na hora
## do registro, então cada sistema escolhe o momento certo de se registrar.

## O mundo foi gravado no disco (para a interface mostrar "Mundo salvo").
signal saved

const AUTOSAVE_INTERVAL := 120.0

## Id do mundo aberto (WorldSaves).
var id := ""
var world_name := ""

var _params: TerrainParams
var _sections: Dictionary = {}
var _autosave := AUTOSAVE_INTERVAL


## Escolhe o mundo: o de WorldSaves.current, ou o último jogado, ou um novo "Mundo 1" (abrir a
## cena do jogo direto no editor cai nesses dois últimos casos). Põe a seed e o tipo de
## terreno do mundo nos parâmetros: chamar antes de gerar o terreno. Os outros parâmetros do
## terreno valem para todos os mundos.
func open(terrain_params: TerrainParams) -> void:
	_params = terrain_params
	id = WorldSaves.current
	if id == "":
		var worlds := WorldSaves.list()
		# O primeiro mundo fica com a seed que já estava nos parâmetros.
		id = worlds[0].id if not worlds.is_empty() \
				else WorldSaves.create("Mundo 1", int(terrain_params.values.seed))
	assert(WorldSaves.exists(id), "Mundo %s não existe" % id)
	WorldSaves.current = id
	var info := WorldSaves.info(id)
	world_name = info.name
	_params.values.seed = info.seed
	_params.values.terrain_type = info.terrain_type


## Registra o sistema e já entrega a ele o que foi salvo da seção dele. Seção que ainda não
## existe no arquivo (mundo novo, ou sistema novo) não chama `load_state`.
func add_section(section: String, save_state: Callable, load_state: Callable) -> void:
	assert(section != WorldSaves.HEADER and not _sections.has(section),
			"Seção repetida no save: %s" % section)
	_sections[section] = save_state
	var config := WorldSaves.read(id)
	if config.has_section_key(section, "data"):
		load_state.call(config.get_value(section, "data"))


func save() -> void:
	var config := WorldSaves.read(id)
	# A seed pode ter mudado pelo painel do desenvolvedor.
	config.set_value(WorldSaves.HEADER, "seed", int(_params.values.seed))
	config.set_value(WorldSaves.HEADER, "terrain_type", int(_params.values.terrain_type))
	config.set_value(WorldSaves.HEADER, "played", int(Time.get_unix_time_from_system()))
	for section: String in _sections:
		var data: Dictionary = _sections[section].call()
		config.set_value(section, "data", data)
	WorldSaves.write(id, config)
	_autosave = AUTOSAVE_INTERVAL
	saved.emit()


func _process(delta: float) -> void:
	_autosave -= delta
	if _autosave <= 0.0:
		save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and id != "":
		save()
