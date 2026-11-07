extends SceneTree
## Confere as garantias do terreno sem abrir o jogo:
## godot --headless --path . --script tests/test_terrain.gd

var _failures := 0


func _init() -> void:
	var params := TerrainParams.new()
	params.values.rivers_on = true
	_test_biomes(params)
	_test_biome_sizes(params)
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


## Área média das manchas de cada bioma, em regiões conectadas.
func _patch_sizes(params: Dictionary) -> PackedFloat32Array:
	var world := WorldGen.new(params, 1)
	var seen: Dictionary = {}
	var cells := PackedInt32Array([0, 0, 0, 0, 0])
	var patches := PackedInt32Array([0, 0, 0, 0, 0])
	for z in range(-70, 70):
		for x in range(-70, 70):
			var start := Vector2i(x, z)
			if seen.has(start):
				continue
			var biome := world.biome_of(start)
			patches[biome] += 1
			var pending: Array[Vector2i] = [start]
			seen[start] = true
			while not pending.is_empty():
				var cell: Vector2i = pending.pop_back()
				cells[biome] += 1
				for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var other := cell + offset
					if absi(other.x) <= 70 and absi(other.y) <= 70 and not seen.has(other) \
							and other.x < 70 and other.y < 70 and world.biome_of(other) == biome:
						seen[other] = true
						pending.append(other)
	world.dispose()
	var sizes := PackedFloat32Array()
	for b in WorldGen.BIOME_COUNT:
		sizes.append(float(cells[b]) / maxi(patches[b], 1))
	return sizes


## Aumentar um bioma tem que aumentar as manchas dele, não as dos outros.
func _test_biome_sizes(params: TerrainParams) -> void:
	var base := _patch_sizes(params.values.duplicate())
	print("  mancha média padrão: %s" % base)
	for key: Array in [["size_mountain", WorldGen.Biome.MOUNTAIN], ["size_desert", WorldGen.Biome.DESERT],
			["size_plains", WorldGen.Biome.PLAINS], ["size_forest", WorldGen.Biome.FOREST],
			["size_sea", WorldGen.Biome.SEA]]:
		var changed: Dictionary = params.values.duplicate()
		changed[key[0]] = 4.0
		var sizes := _patch_sizes(changed)
		print("  %s x4: %s" % [key[0], sizes])
		_check(sizes[key[1]] > base[key[1]] * 1.5, "%s aumenta as manchas de %s" % [
			key[0], WorldGen.BIOME_NAMES[key[1]],
		])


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
	var falls := 0
	var tallest := 0.0
	var worst_fill := 0.0
	var steepest := 0.0
	var narrowing := 0
	var narrowest := INF
	var widest := 0.0
	var lake_falls: Array[Dictionary] = []
	# Prepara tudo antes de contar: um trecho pode entrar no plano depois de ele ser lido.
	for z in range(-48, 48):
		for x in range(-48, 48):
			rivers.plan(Vector2i(x, z))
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
				if data[k + 7] < data[k + 3] - 0.01:
					narrowing += 1
				narrowest = minf(narrowest, data[k + 3])
				widest = maxf(widest, data[k + 7])
				var length := Vector2(data[k + 4] - data[k], data[k + 5] - data[k + 1]).length()
				if data[k + 2] - data[k + 6] < float(params.values.fall_height):
					steepest = maxf(steepest, (data[k + 2] - data[k + 6]) / maxf(length, 1.0))
					# No nível do mar a água já é mar, por mais fundo que seja o chão.
					if world.base_height(data[k], data[k + 1]) > world.sea_level \
							and not _inside_lake(plan, data[k], data[k + 1]):
						worst_fill = maxf(worst_fill, data[k + 2] - world.base_height(data[k], data[k + 1]))
				k += 8
			for fall: Dictionary in plan.falls:
				falls += 1
				tallest = maxf(tallest, fall.top - fall.bottom)
				if fall.lake_radius > 0.0:
					lake_falls.append(fall)
			for port: Dictionary in plan.ports:
				ports_checked += 1
				goals[port.goal] = int(goals.get(port.goal, 0)) + 1
				var other_coord: Vector2i = port.to if port.from == plan.coord else port.from
				var other := rivers.plan(other_coord)
				if other == null or not other.ports.has(port):
					ports_bad += 1
	print("  trechos: %d, portas: %d, destinos: %s" % [segments, ports_checked, goals])
	print("  cachoeiras: %d, mais alta: %.1f, declive maior: %.2f, água acima do chão: %.1f" % [
		falls, tallest, steepest, worst_fill,
	])
	print("  largura de %.1f a %.1f; lagos de queda: %d de %d" % [
		narrowest, widest, lake_falls.size(), falls,
	])
	var outside_mountains := 0
	var sources := 0
	for cell: Vector2i in rivers._river_cells:
		if not rivers._upstream.has(cell):
			sources += 1
			if world.biome_of(cell) != WorldGen.Biome.MOUNTAIN:
				outside_mountains += 1
	_check(sources > 0 and outside_mountains == 0,
			"todas as %d nascentes ficam em montanha (%d fora)" % [sources, outside_mountains])
	_check(narrowing == 0, "o rio nunca afina no caminho (%d trechos)" % narrowing)
	_check(widest > narrowest * 4.0, "o rio engrossa bastante da nascente até a foz")
	_check(not lake_falls.is_empty() and lake_falls.size() < falls,
			"só parte das quedas forma lago, conforme o terreno")
	var oversized := 0
	for fall: Dictionary in lake_falls:
		var limit: float = fall.width * float(params.values.fall_lake_scale) \
				+ RiverNetwork.FALL_LAKE_MIN_RADIUS
		if fall.lake_radius > limit + 0.01:
			oversized += 1
	_check(oversized == 0, "o lago nunca passa do tamanho que a largura do rio permite")
	var forks := 0
	for cell: Vector2i in rivers._river_cells:
		if rivers._fork_target(cell) != RiverNetwork.NO_CELL:
			forks += 1
	print("  ramificações: %d" % forks)
	_check(forks > 0, "existem ramificações")
	var longest := 0.0
	var total_length := 0.0
	var rivers_count := 0
	for cell: Vector2i in rivers._river_cells:
		if not rivers._upstream.has(cell):
			var length := rivers._length_left(cell)
			longest = maxf(longest, length)
			total_length += length
			rivers_count += 1
	print("  comprimento: médio %.1f km, maior %.1f km" % [
		total_length / rivers_count / 1000.0, longest / 1000.0,
	])
	_check(total_length / rivers_count > 2000.0 and longest > 5000.0,
			"os rios são compridos (média acima de 2 km, maior acima de 5 km)")
	var cuts := PackedFloat32Array()
	for coord: Vector2i in rivers._plans:
		var data: PackedFloat32Array = rivers._plans[coord].segments
		var k := 0
		while k < data.size():
			cuts.append(world.base_height(data[k], data[k + 1]) - data[k + 2])
			k += 8
	cuts.sort()
	var p95 := cuts[int(cuts.size() * 0.95)]
	print("  corte no terreno: 95%% dos trechos até %.1f" % p95)
	_check(p95 < 25.0, "o rio não deforma muito o terreno")
	var sharp := 0
	for line: PackedVector2Array in rivers._polylines:
		for k in range(1, line.size() - 1):
			if absf(rad_to_deg((line[k] - line[k - 1]).angle_to(line[k + 1] - line[k]))) > 50.0:
				sharp += 1
	_check(sharp == 0, "o curso não tem quinas acima de 50 graus (%d)" % sharp)
	_check(segments > 100, "existem rios")
	_check(falls > 0, "existem cachoeiras")
	_check(worst_fill < float(params.values.fall_height) + 6.0,
			"o rio não vira aqueduto acima do chão (%.1f)" % worst_fill)
	_check(ports_bad == 0, "toda saída de rio é a entrada do chunk vizinho (%d erradas)" % ports_bad)
	_check(climbing == 0, "a água nunca sobe (%d trechos subindo)" % climbing)
	world.dispose()


## Dentro de um lago a água fica acima do chão natural mesmo: é a bacia cheia.
func _inside_lake(plan: RiverNetwork.ChunkPlan, x: float, z: float) -> bool:
	for lake: Dictionary in plan.lakes:
		if Vector2(x - lake.x, z - lake.z).length() < lake.radius * 1.9:
			return true
	return false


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
