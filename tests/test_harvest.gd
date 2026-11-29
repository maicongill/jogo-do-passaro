extends SceneTree
## Confere a coleta sem abrir o jogo: todo recurso nasce no mundo, sai com a ferramenta certa e
## vai para o inventário.
## godot --headless --path . --script tests/test_harvest.gd

## Fonte de recurso -> os objetos dela. O item e a ferramenta exigida vêm do Harvester.BREAKABLE.
const SOURCES := {
	"wood": ChunkBuilder.TREE_KINDS,
	"stone": ChunkBuilder.ROCK_KINDS, "fiber": [ChunkBuilder.Prop.FIBER],
	"flint": [ChunkBuilder.Prop.FLINT], "clay": [ChunkBuilder.Prop.CLAY],
	"sand": [ChunkBuilder.Prop.SAND], "iron_ore": ChunkBuilder.ORE_KINDS,
	"copper_ore": [ChunkBuilder.Prop.COPPER, ChunkBuilder.Prop.COPPER_BOULDER],
	"tin_ore": [ChunkBuilder.Prop.TIN, ChunkBuilder.Prop.TIN_BOULDER],
	"stone_deposit": [ChunkBuilder.Prop.STONE_DEPOSIT],
}
## Fonte -> o que cai junto com o item.
const EXTRAS := {"wood": {"stick": 2}, "stone": {"flint": 1}, "fiber": {"stick": 1}}
const SEARCH_CHUNKS := 2500

var _failures := 0
var _params := TerrainParams.new()
var _manager := ChunkManager.new()
var _player := TestPlayer.new()
var _harvester := Harvester.new()


func _initialize() -> void:
	_run()


func _check(ok: bool, text: String) -> void:
	print(("ok    " if ok else "FALHA ") + text)
	if not ok:
		_failures += 1


func _run() -> void:
	for action: Array in GameSettings.ACTIONS:
		if not InputMap.has_action(action[0]):
			InputMap.add_action(action[0])
	var capsule := CollisionShape3D.new()
	capsule.name = "CollisionShape3D"
	capsule.shape = CapsuleShape3D.new()
	_player.add_child(capsule)
	await process_frame
	root.add_child(_player)
	root.add_child(_manager)
	_manager.setup(_params, _player)
	_manager.set_process(false)
	root.add_child(_harvester)
	_harvester.set_physics_process(false)
	_harvester.setup(_player, _manager, Inventory.new())
	_player.set_physics_process(false)
	var found := _find_all()
	for source: String in SOURCES:
		_check(found.has(source), "%s nasce no mundo" % source)
		if found.has(source):
			_test_source(source, found[source])
	print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)


## Um exemplo de cada recurso: {data, kind}, procurando em espiral frouxa pelo mundo.
func _find_all() -> Dictionary:
	var world := WorldGen.new(_manager.world.p, 1)
	var found := {}
	for k in SEARCH_CHUNKS:
		var coord := Vector2i(posmod(k * 37, 61) - 30, posmod(k * 53, 67) - 33) * 3
		var data := ChunkBuilder.build(world, coord)
		for source: String in SOURCES:
			if found.has(source):
				continue
			for kind: int in SOURCES[source]:
				if not data.prop_cells[kind].is_empty():
					found[source] = {"data": data, "kind": kind, "coord": coord}
					break
		if found.size() == SOURCES.size():
			break
	world.dispose()
	return found


func _test_source(source: String, where: Dictionary) -> void:
	var coord: Vector2i = where.coord
	var kind: int = where.kind
	var size := _manager.world.chunk_size
	var chunk := TerrainChunk.new(coord, Vector3(coord.x * size, 0.0, coord.y * size))
	_manager.add_child(chunk)
	chunk.apply(where.data, null, null, _manager._lods, 100.0, {})
	chunk.set_collision(true)
	_manager.chunks[coord] = chunk
	var inventory := Inventory.new()
	_harvester.inventory = inventory
	_player.global_position = chunk.prop_transform(kind, 0).origin
	var target := chunk.nearest_prop(_player.global_position, Harvester.REACH,
			Harvester.BREAKABLE.keys())
	_check(target.kind == kind, "%s é o objeto mais perto" % source)
	var spec: Dictionary = Harvester.BREAKABLE[kind]
	var item: String = spec.item
	var power := 1.0
	if spec.has("needs"):
		for swing in 10:
			_harvester._swing()
		_check(inventory.count_of(item) == 0, "%s não sai com a mão" % source)
		inventory.add(spec.needs, 1)
		inventory.select(0)
		power = Items.info(spec.needs).power
	var before := chunk._cells[kind].size()
	var swings := ceili((spec.hits - 0.01) / power)
	for swing in swings - 1:
		_harvester._swing()
	_check(inventory.count_of(item) == 0, "%s não sai antes do último golpe" % source)
	_harvester._swing()
	_check(inventory.count_of(item) == spec.count, "%s: %d %s em %d golpe(s)"
			% [source, spec.count, item, swings])
	var extras: Dictionary = EXTRAS.get(source, {})
	for id: String in extras:
		_check(inventory.count_of(id) == extras[id], "%s também solta %d %s"
				% [source, extras[id], id])
	if spec.get("endless", false):
		for swing in swings:
			_harvester._swing()
		_check(inventory.count_of(item) == spec.count * 2 and chunk._cells[kind].size() == before,
				"%s não se esgota" % source)
	else:
		_check(chunk._cells[kind].size() == before - 2, "%s some do chunk" % source)
	_manager.chunks.erase(coord)
	chunk.free()
