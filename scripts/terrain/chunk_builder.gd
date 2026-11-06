class_name ChunkBuilder
extends RefCounted
## Gera os dados de um chunk. Roda em thread: só mexe em arrays, nada da árvore de cenas.

## Os pesos dos biomas variam devagar, então são calculados a cada 4 vértices e
## interpolados. A grade é alinhada ao mundo, por isso as bordas dos chunks batem.
const WEIGHT_STRIDE := 4
const NO_WATER := -1.0e9
const FAR := 1.0e9

enum Prop { TREE, PINE, CACTUS, ROCK }
const PROP_COUNT := 4

const BIOME_COLORS: Array[Color] = [
	Color(0.5, 0.74, 0.22), Color(0.2, 0.52, 0.2), Color(0.42, 0.56, 0.3),
	Color(0.78, 0.71, 0.5), Color(0.95, 0.8, 0.48),
]
const BANK_COLOR := Color(0.8, 0.72, 0.5)


static func build(world: WorldGen, coord: Vector2i) -> Dictionary:
	var n := world.chunk_res
	var size := world.chunk_size
	var step := size / n
	var ox := coord.x * size
	var oz := coord.y * size
	# Grade com 1 vértice a mais em cada lado: as normais da borda usam o relevo do vizinho.
	var g := n + 3

	var stride := WEIGHT_STRIDE
	var nodes := n / stride + 3
	var node_step := step * stride
	var sites := world.gather_sites(ox - node_step, oz - node_step,
			ox + size + node_step, oz + size + node_step)
	var node_w := PackedFloat32Array()
	node_w.resize(nodes * nodes * WorldGen.BIOME_COUNT)
	for j in nodes:
		for i in nodes:
			world.weights_into(ox + (i - 1) * node_step, oz + (j - 1) * node_step, sites,
					node_w, (j * nodes + i) * WorldGen.BIOME_COUNT)

	var heights := PackedFloat32Array()
	heights.resize(g * g)
	var colors := PackedColorArray()
	colors.resize((n + 1) * (n + 1))
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var biome_totals := PackedFloat32Array()
	biome_totals.resize(WorldGen.BIOME_COUNT)
	for j in range(-1, n + 2):
		var fz := float(j + stride) / stride
		var nz := int(fz)
		fz -= nz
		for i in range(-1, n + 2):
			var fx := float(i + stride) / stride
			var nx := int(fx)
			fx -= nx
			var k00 := (nz * nodes + nx) * WorldGen.BIOME_COUNT
			var k01 := k00 + WorldGen.BIOME_COUNT
			var k10 := k00 + nodes * WorldGen.BIOME_COUNT
			var k11 := k10 + WorldGen.BIOME_COUNT
			for b in WorldGen.BIOME_COUNT:
				var top := node_w[k00 + b] + (node_w[k01 + b] - node_w[k00 + b]) * fx
				var bottom := node_w[k10 + b] + (node_w[k11 + b] - node_w[k10 + b]) * fx
				w[b] = top + (bottom - top) * fz
			heights[(j + 1) * g + i + 1] = world.height_from(ox + i * step, oz + j * step, w, 0)
			if i >= 0 and j >= 0 and i <= n and j <= n:
				var color := Color(0, 0, 0)
				for b in WorldGen.BIOME_COUNT:
					color += BIOME_COLORS[b] * w[b]
					biome_totals[b] += w[b]
				color.a = 1.0
				colors[j * (n + 1) + i] = color

	var water := PackedFloat32Array()
	water.resize(g * g)
	water.fill(NO_WATER)
	var river_dist := PackedFloat32Array()
	river_dist.resize(g * g)
	river_dist.fill(FAR)
	var ports: Array[Dictionary] = []
	if world.rivers != null:
		ports = _carve_rivers(world, coord, g, step, heights, water, river_dist, colors)

	var water_arrays := _water_mesh(world, n, g, step, heights, water)
	var normals := _normals(n, g, step, heights)
	var vertices := PackedVector3Array()
	vertices.resize((n + 1) * (n + 1))
	var ground := PackedFloat32Array()
	ground.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			var height := heights[(j + 1) * g + i + 1]
			vertices[j * (n + 1) + i] = Vector3(i * step, height, j * step)
			ground[j * (n + 1) + i] = height

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = world.grid_indices

	var dominant := 0
	for b in WorldGen.BIOME_COUNT:
		if biome_totals[b] > biome_totals[dominant]:
			dominant = b
	return {
		"coord": coord,
		"version": world.version,
		"arrays": arrays,
		"water": water_arrays,
		"ground": ground,
		"res": n,
		"step": step,
		"biome": dominant,
		"ports": ports,
		"props": _place_props(world, coord, g, step, heights, normals, water, river_dist,
				node_w, nodes),
	}


## Lê o plano do chunk e dos vizinhos e cava o leito. O vale de um rio que corre no chunk
## ao lado também chega aqui, e é por isso que a margem continua sem emenda na borda.
static func _carve_rivers(world: WorldGen, coord: Vector2i, g: int, step: float,
		heights: PackedFloat32Array, water: PackedFloat32Array,
		river_dist: PackedFloat32Array, colors: PackedColorArray) -> Array[Dictionary]:
	var valley := float(world.p.river_valley)
	var depth := float(world.p.river_depth)
	var width_max := float(world.p.river_width_max)
	var size := world.chunk_size
	var reach := int(ceil((width_max * 0.5 + valley + RiverNetwork.POINT_SPACING) / size))
	# Lagos também precisam ser vistos de longe, mas já são registrados em todo chunk que tocam.
	var plans := world.rivers.plans_near(coord, reach)
	var ports: Array[Dictionary] = []
	var has_water := false
	var ox := coord.x * size
	var oz := coord.y * size
	var level := PackedFloat32Array()
	var width := PackedFloat32Array()
	level.resize(g * g)
	width.resize(g * g)
	for plan in plans:
		if plan.coord == coord:
			ports = plan.ports
		var data := plan.segments
		var k := 0
		while k < data.size():
			has_water = true
			var ax := data[k]
			var az := data[k + 1]
			var bx := data[k + 4]
			var bz := data[k + 5]
			var radius := maxf(data[k + 3], data[k + 7]) * 0.5 + valley + step
			var i0 := maxi(int(floor((minf(ax, bx) - radius - ox) / step)) + 1, 0)
			var i1 := mini(int(ceil((maxf(ax, bx) + radius - ox) / step)) + 1, g - 1)
			var j0 := maxi(int(floor((minf(az, bz) - radius - oz) / step)) + 1, 0)
			var j1 := mini(int(ceil((maxf(az, bz) + radius - oz) / step)) + 1, g - 1)
			var dx := bx - ax
			var dz := bz - az
			var length_sq := maxf(dx * dx + dz * dz, 0.0001)
			for j in range(j0, j1 + 1):
				var pz := oz + (j - 1) * step
				for i in range(i0, i1 + 1):
					var px := ox + (i - 1) * step
					var t := clampf(((px - ax) * dx + (pz - az) * dz) / length_sq, 0.0, 1.0)
					var ex := ax + dx * t - px
					var ez := az + dz * t - pz
					var dist := sqrt(ex * ex + ez * ez)
					var index := j * g + i
					if dist < river_dist[index]:
						river_dist[index] = dist
						level[index] = lerpf(data[k + 2], data[k + 6], t)
						width[index] = lerpf(data[k + 3], data[k + 7], t)
			k += 8

	if has_water:
		for index in g * g:
			var dist := river_dist[index]
			if dist >= FAR:
				continue
			var half := width[index] * 0.5
			var surface := level[index]
			var height := heights[index]
			var target: float
			var strength := 1.0
			if dist < half:
				var edge := dist / half
				target = surface - depth * (1.0 - edge * edge)
			else:
				target = surface + 0.4
				strength = 1.0 - smoothstep(half, half + valley, dist)
			var carved := lerpf(height, target, strength)
			# Perto do mar o rio só cava: aterrar criaria um dique dentro da água.
			var fill := clampf((surface - world.sea_level) / 1.5, 0.0, 1.0)
			heights[index] = minf(height, carved) + maxf(carved - height, 0.0) * fill
			if dist < half + step * 2.0:
				water[index] = surface

	var seen: Dictionary = {}
	for plan in plans:
		for lake: Dictionary in plan.lakes:
			if not seen.has(lake):
				seen[lake] = true
				_carve_lake(lake, ox, oz, g, step, depth, heights, water, river_dist)

	_tint_banks(g, valley, colors, river_dist, water, width)
	return ports


static func _carve_lake(lake: Dictionary, ox: float, oz: float, g: int, step: float, depth: float,
		heights: PackedFloat32Array, water: PackedFloat32Array,
		river_dist: PackedFloat32Array) -> void:
	var radius: float = lake.radius
	var surface: float = lake.y
	for j in g:
		var pz := oz + (j - 1) * step
		for i in g:
			var px := ox + (i - 1) * step
			var dist := Vector2(px - lake.x, pz - lake.z).length()
			if dist > radius * 1.5:
				continue
			var index := j * g + i
			var bottom := surface - depth * 1.6
			var shore := surface + 0.3
			if dist < radius:
				heights[index] = lerpf(bottom, shore, smoothstep(radius * 0.55, radius, dist))
			else:
				heights[index] = lerpf(shore, heights[index], smoothstep(radius, radius * 1.5, dist))
			if dist < radius + step * 2.0:
				water[index] = surface
			river_dist[index] = minf(river_dist[index], maxf(dist - radius, 0.0))


static func _tint_banks(g: int, valley: float, colors: PackedColorArray,
		river_dist: PackedFloat32Array, water: PackedFloat32Array,
		width: PackedFloat32Array) -> void:
	var n := g - 3
	for j in n + 1:
		for i in n + 1:
			var index := (j + 1) * g + i + 1
			var dist := river_dist[index]
			if dist >= FAR:
				continue
			var half := width[index] * 0.5
			var sand := 1.0 - smoothstep(half + 1.0, half + 5.0, dist)
			if water[index] != NO_WATER:
				sand = maxf(sand, 0.8)
			var at := j * (n + 1) + i
			var color := colors[at].lerp(BANK_COLOR, sand)
			color.a = smoothstep(half, half + valley, dist)
			colors[at] = color


## A água de rios e lagos é uma grade como o terreno: onde ela afunda no barranco nasce a
## margem, e dois rios que se juntam viram uma superfície só, sem recortes.
static func _water_mesh(world: WorldGen, n: int, g: int, step: float,
		heights: PackedFloat32Array, water: PackedFloat32Array) -> Array:
	var filled := water.duplicate()
	var any := false
	for j in range(1, g - 1):
		for i in range(1, g - 1):
			var index := j * g + i
			if water[index] != NO_WATER:
				any = true
				continue
			# Estende 1 vértice para a malha terminar dentro do barranco.
			for other: int in [index - 1, index + 1, index - g, index + g]:
				if water[other] != NO_WATER:
					filled[index] = water[other]
					break
	if not any:
		return []
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var lookup: Dictionary = {}
	for j in n:
		for i in n:
			var a := (j + 1) * g + i + 1
			var corners: Array[int] = [a, a + 1, a + g, a + g + 1]
			var submerged := false
			var complete := true
			for corner in corners:
				if filled[corner] == NO_WATER:
					complete = false
					break
				if heights[corner] < filled[corner]:
					submerged = true
			if not complete or not submerged:
				continue
			var ids: Array[int] = []
			for corner in corners:
				if not lookup.has(corner):
					lookup[corner] = vertices.size()
					vertices.append(Vector3(((corner % g) - 1) * step, filled[corner],
							((corner / g) - 1) * step))
				ids.append(lookup[corner])
			indices.append_array(PackedInt32Array([ids[0], ids[1], ids[2], ids[1], ids[3], ids[2]]))
	if indices.is_empty():
		return []
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _normals(n: int, g: int, step: float, heights: PackedFloat32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize((n + 1) * (n + 1))
	var span := step * 2.0
	for j in n + 1:
		for i in n + 1:
			var index := (j + 1) * g + i + 1
			normals[j * (n + 1) + i] = Vector3(heights[index - 1] - heights[index + 1], span,
					heights[index - g] - heights[index + g]).normalized()
	return normals


## Uma grade fixa no mundo com um sorteio por célula: o mesmo lugar sempre tem a mesma
## árvore, e a densidade vem dos pesos dos biomas, então ela cai junto na transição.
static func _place_props(world: WorldGen, coord: Vector2i, g: int, step: float,
		heights: PackedFloat32Array, normals: PackedVector3Array, water: PackedFloat32Array,
		river_dist: PackedFloat32Array, node_w: PackedFloat32Array, nodes: int) -> Array:
	var p := world.p
	var size := world.chunk_size
	var n := world.chunk_res
	var spacing := float(p.prop_spacing)
	var trees_forest := float(p.trees_forest)
	var trees_plains := float(p.trees_plains)
	var pines := float(p.pines_mountain)
	var cactus := float(p.cactus_desert)
	var rocks := float(p.rocks)
	var scale := float(p.prop_scale)
	var snow_line := float(p.snow_line)
	var min_normal_y := 1.0 - float(p.prop_max_slope) * 0.5
	var ox := coord.x * size
	var oz := coord.y * size
	var buffers: Array[PackedFloat32Array] = []
	for k in PROP_COUNT:
		buffers.append(PackedFloat32Array())
	var from_x := int(ceil(ox / spacing))
	var to_x := int(ceil((ox + size) / spacing))
	var from_z := int(ceil(oz / spacing))
	var to_z := int(ceil((oz + size) / spacing))
	var node_step := step * WEIGHT_STRIDE
	for cz in range(from_z, to_z):
		for cx in range(from_x, to_x):
			var px := (cx + world.rand01(cx, cz, 41)) * spacing
			var pz := (cz + world.rand01(cx, cz, 42)) * spacing
			var lx := clampf(px - ox, 0.0, size - 0.01)
			var lz := clampf(pz - oz, 0.0, size - 0.01)
			var node := (int(lz / node_step + 1.5) * nodes + int(lx / node_step + 1.5)) \
					* WorldGen.BIOME_COUNT
			var plains := node_w[node + WorldGen.Biome.PLAINS]
			var forest := node_w[node + WorldGen.Biome.FOREST]
			var mountain := node_w[node + WorldGen.Biome.MOUNTAIN]
			var desert := node_w[node + WorldGen.Biome.DESERT]
			var chance_tree := forest * trees_forest + plains * trees_plains
			var chance_pine := mountain * pines + forest * trees_forest * 0.1
			var chance_cactus := desert * cactus
			var chance_rock := (mountain + plains * 0.3 + desert * 0.4) * rocks
			var roll := world.rand01(cx, cz, 43)
			var kind := -1
			if roll < chance_tree:
				kind = Prop.TREE
			elif roll < chance_tree + chance_pine:
				kind = Prop.PINE
			elif roll < chance_tree + chance_pine + chance_cactus:
				kind = Prop.CACTUS
			elif roll < chance_tree + chance_pine + chance_cactus + chance_rock:
				kind = Prop.ROCK
			if kind < 0:
				continue
			var i := int(lx / step)
			var j := int(lz / step)
			var index := (j + 1) * g + i + 1
			var height := heights[index]
			var normal_y := normals[j * (n + 1) + i].y
			if height < world.sea_level + 1.0 or water[index] != NO_WATER:
				continue
			if kind != Prop.ROCK and (normal_y < min_normal_y or river_dist[index] < 7.0):
				continue
			if kind == Prop.PINE and height > snow_line:
				continue
			# Interpolação no quadrado para o tronco não flutuar em encosta.
			var fx := lx / step - i
			var fz := lz / step - j
			var top := lerpf(height, heights[index + 1], fx)
			var bottom := lerpf(heights[index + g], heights[index + g + 1], fx)
			var y := lerpf(top, bottom, fz)
			var s := scale * (0.7 + world.rand01(cx, cz, 44) * 0.7)
			var angle := world.rand01(cx, cz, 45) * TAU
			var c := cos(angle) * s
			var sn := sin(angle) * s
			var tint := 0.82 + world.rand01(cx, cz, 46) * 0.3
			buffers[kind].append_array(PackedFloat32Array([
				c, 0.0, sn, px - ox,
				0.0, s, 0.0, y - 0.15,
				-sn, 0.0, c, pz - oz,
				tint, tint, tint, 1.0,
			]))
	return buffers
