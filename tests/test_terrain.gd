extends SceneTree
## Confere as garantias do terreno sem abrir o jogo:
## godot --headless --path . --script tests/test_terrain.gd

var _failures := 0


func _init() -> void:
	var params := TerrainParams.new()
	_test_biomes(params)
	_test_seams(params)
	_test_order_independence(params)
	_test_rivers(params)
	_test_speed(params)
	print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, text: String) -> void:
	print(("ok    " if ok else "FALHA ") + text)
	if not ok:
		_failures += 1


func _test_biomes(params: TerrainParams) -> void:
	var world := WorldGen.new(params.values.duplicate(), 1)
	var counts := PackedInt32Array([0, 0, 0, 0, 0])
	var pairs: Dictionary = {}
	var total := 0
	for z in range(-40, 40):
		for x in range(-40, 40):
			var cell := Vector2i(x, z)
			var biome := world.biome_of(cell)
			counts[biome] += 1
			for offset: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var other := world.biome_of(cell + offset)
				if other != biome:
					var key := Vector2i(mini(biome, other), maxi(biome, other))
					pairs[key] = int(pairs.get(key, 0)) + 1
					total += 1
	for b in WorldGen.BIOME_COUNT:
		print("  %s: %.1f%%" % [WorldGen.BIOME_NAMES[b], counts[b] / 64.0])
		_check(counts[b] > 64 * 4, "%s aparece em mais de 4%% do mapa" % WorldGen.BIOME_NAMES[b])
	for key: Vector2i in pairs:
		print("  %s + %s: %.1f%%" % [WorldGen.BIOME_NAMES[key.x], WorldGen.BIOME_NAMES[key.y],
				100.0 * pairs[key] / total])
	var bad := int(pairs.get(Vector2i(WorldGen.Biome.MOUNTAIN, WorldGen.Biome.DESERT), 0))
	_check(bad == 0, "deserto nunca encosta em montanha (%d casos)" % bad)
	world.dispose()


## Os vértices da borda de um chunk têm que ser iguais aos do vizinho.
func _test_seams(params: TerrainParams) -> void:
	var world := WorldGen.new(params.values.duplicate(), 1)
	var n := world.chunk_res
	var row := n + 1
	var worst := 0.0
	var worst_normal := 0.0
	for z in range(-6, 6):
		for x in range(-6, 6):
			var a := ChunkBuilder.build(world, Vector2i(x, z))
			var right := ChunkBuilder.build(world, Vector2i(x + 1, z))
			var down := ChunkBuilder.build(world, Vector2i(x, z + 1))
			var ga: PackedFloat32Array = a.ground
			var gr: PackedFloat32Array = right.ground
			var gd: PackedFloat32Array = down.ground
			var na: PackedVector3Array = a.arrays[Mesh.ARRAY_NORMAL]
			var nr: PackedVector3Array = right.arrays[Mesh.ARRAY_NORMAL]
			for k in row:
				worst = maxf(worst, absf(ga[k * row + n] - gr[k * row]))
				worst = maxf(worst, absf(ga[n * row + k] - gd[k]))
				worst_normal = maxf(worst_normal, (na[k * row + n] - nr[k * row]).length())
	_check(worst < 0.001, "bordas dos chunks batem em altura (erro %.5f)" % worst)
	_check(worst_normal < 0.001, "bordas dos chunks batem em normal (erro %.5f)" % worst_normal)
	world.dispose()


## Gerar em ordens diferentes tem que dar o mesmo chunk.
func _test_order_independence(params: TerrainParams) -> void:
	var a := WorldGen.new(params.values.duplicate(), 1)
	var b := WorldGen.new(params.values.duplicate(), 1)
	var coords: Array[Vector2i] = []
	for z in range(-30, 30, 7):
		for x in range(-30, 30, 7):
			coords.append(Vector2i(x, z))
	var first: Dictionary = {}
	for coord in coords:
		first[coord] = ChunkBuilder.build(a, coord).ground
	coords.reverse()
	var same := true
	for coord in coords:
		if ChunkBuilder.build(b, coord).ground != first[coord]:
			same = false
			print("  diferente em ", coord)
	_check(same, "a ordem de geração não muda o resultado")
	a.dispose()
	b.dispose()


func _test_rivers(params: TerrainParams) -> void:
	var world := WorldGen.new(params.values.duplicate(), 1)
	var rivers := world.rivers
	var ports_checked := 0
	var ports_bad := 0
	var goals: Dictionary = {}
	var climbing := 0
	var segments := 0
	for z in range(-48, 48):
		for x in range(-48, 48):
			var plan := rivers.plan(Vector2i(x, z))
			if plan == null:
				continue
			var data := plan.segments
			var k := 0
			while k < data.size():
				segments += 1
				if data[k + 6] > data[k + 2] + 0.01:
					climbing += 1
				k += 8
			for port: Dictionary in plan.ports:
				ports_checked += 1
				goals[port.goal] = int(goals.get(port.goal, 0)) + 1
				var other_coord: Vector2i = port.to if port.from == plan.coord else port.from
				var other := rivers.plan(other_coord)
				if other == null or not other.ports.has(port):
					ports_bad += 1
	print("  trechos: %d, portas: %d, destinos: %s" % [segments, ports_checked, goals])
	_check(segments > 100, "existem rios")
	_check(ports_bad == 0, "toda saída de rio é a entrada do chunk vizinho (%d erradas)" % ports_bad)
	_check(climbing == 0, "a água nunca sobe (%d trechos subindo)" % climbing)
	world.dispose()


func _test_speed(params: TerrainParams) -> void:
	var world := WorldGen.new(params.values.duplicate(), 1)
	var start := Time.get_ticks_usec()
	ChunkBuilder.build(world, Vector2i.ZERO)
	print("  primeiro chunk: %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	start = Time.get_ticks_usec()
	var count := 0
	for z in range(-4, 4):
		for x in range(-4, 4):
			ChunkBuilder.build(world, Vector2i(x, z))
			count += 1
	print("  média por chunk: %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0 / count))
	world.dispose()
