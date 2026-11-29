class_name WorldSaves
extends RefCounted
## Os mundos salvos no disco: um arquivo por mundo em user://mundos/<id>.cfg. A seção [mundo]
## tem nome, seed e datas; cada sistema do jogo grava a própria seção (veja WorldSession).
##
## O menu de mundos (sessão UI) lista, cria, renomeia e apaga por aqui, põe o id escolhido em
## `current` e troca para a cena do jogo.

const DIR := "user://mundos/"
const HEADER := "mundo"

## Id do mundo que a cena do jogo abre. Vazio: abre o último jogado (ou cria um).
static var current := ""


## Todos os mundos, do jogado por último para o mais antigo. Cada um:
## {id, name, seed, created, played} (datas em segundos Unix).
static func list() -> Array[Dictionary]:
	var worlds: Array[Dictionary] = []
	var dir := DirAccess.open(DIR)
	if dir == null:
		return worlds
	for file in dir.get_files():
		if file.get_extension() == "cfg":
			worlds.append(info(file.get_basename()))
	worlds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.played > b.played)
	return worlds


static func info(id: String) -> Dictionary:
	var config := read(id)
	return {
		"id": id,
		"name": config.get_value(HEADER, "name", id),
		"seed": config.get_value(HEADER, "seed", 0),
		# WorldGen.TerrainType. Mundos de antes dessa opção são normais.
		"terrain_type": config.get_value(HEADER, "terrain_type", WorldGen.TerrainType.NORMAL),
		"created": config.get_value(HEADER, "created", 0),
		"played": config.get_value(HEADER, "played", 0),
	}


## Cria o arquivo do mundo e devolve o id. Sem seed (-1), sorteia uma. `terrain_type` é um
## WorldGen.TerrainType (normal ou plano).
static func create(world_name: String, world_seed := -1,
		terrain_type := WorldGen.TerrainType.NORMAL) -> String:
	assert(world_name.strip_edges() != "", "Mundo sem nome")
	var error := DirAccess.make_dir_recursive_absolute(DIR)
	assert(error == OK, "Não foi possível criar %s (erro %d)" % [DIR, error])
	var base := world_name.to_lower().validate_filename().replace(" ", "_").left(32)
	var id := base
	var n := 2
	while FileAccess.file_exists(path_of(id)):
		id = "%s_%d" % [base, n]
		n += 1
	var config := ConfigFile.new()
	var now := int(Time.get_unix_time_from_system())
	config.set_value(HEADER, "name", world_name.strip_edges())
	config.set_value(HEADER, "seed", world_seed if world_seed >= 0 else randi() % 1000000)
	config.set_value(HEADER, "terrain_type", terrain_type)
	config.set_value(HEADER, "created", now)
	config.set_value(HEADER, "played", now)
	write(id, config)
	return id


static func rename(id: String, world_name: String) -> void:
	assert(world_name.strip_edges() != "", "Mundo sem nome")
	var config := read(id)
	config.set_value(HEADER, "name", world_name.strip_edges())
	write(id, config)


static func delete(id: String) -> void:
	var error := DirAccess.remove_absolute(path_of(id))
	if error != OK:
		push_error("Não foi possível apagar o mundo %s (erro %d)" % [id, error])
	if current == id:
		current = ""


static func exists(id: String) -> bool:
	return FileAccess.file_exists(path_of(id))


static func path_of(id: String) -> String:
	return DIR + id + ".cfg"


static func read(id: String) -> ConfigFile:
	var config := ConfigFile.new()
	var error := config.load(path_of(id))
	assert(error == OK, "Não foi possível ler o mundo %s (erro %d)" % [id, error])
	return config


static func write(id: String, config: ConfigFile) -> void:
	var error := config.save(path_of(id))
	if error != OK:
		push_error("Não foi possível gravar o mundo %s (erro %d)" % [id, error])
