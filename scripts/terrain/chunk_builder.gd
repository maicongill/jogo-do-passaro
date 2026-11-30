class_name ChunkBuilder
extends RefCounted
## Gera os dados de um chunk. Roda em thread: só mexe em arrays, nada da árvore de cenas.

## Os pesos dos biomas variam devagar, então são calculados a cada 4 vértices e
## interpolados. A grade é alinhada ao mundo, por isso as bordas dos chunks batem.
const WEIGHT_STRIDE := 4
const NO_WATER := -1.0e9
const FAR := 1.0e9
const MIN_BANK := 4.0
## Quantos pontos da grade do borrão cabem no raio. Acima disso a grade engrossa.
const MAX_BLUR_CELLS := 1.0
const CONFLUENCE_STEP := 0.3
const LAKE_DEPTH := 4.0
## Quanto o barranco desce por unidade ao se afastar do rio, em volta de uma queda.
const SHOULDER_SLOPE := 0.7
## Faixa da margem, em vértices, sempre acima da água. A malha da água termina dentro dela.
const BANK_VERTICES := 3.0
## Níveis de detalhe do terreno: o nível k tem chunk_res / 2^k quadrados por lado. Os pontos
## de cada nível são um subconjunto dos do nível de cima, então o relevo é o mesmo, só com
## menos pontos.
const LOD_COUNT := 3
## Quanto a saia da borda desce, em passos da grade. Ela tapa a fresta entre dois chunks de
## níveis diferentes, cujas bordas não têm os mesmos pontos.
const SKIRT_STEPS := 3.0

## As variações da árvore (alta, larga e torta), dos montes de pedra (pedregulho, grupo e
## punhado) e o minério de ferro vêm depois dos tipos antigos para não mudar os números deles. O
## sorteio escolhe "árvore", "rocha" ou "minério" e depois a forma (TREE_KINDS, ROCK_KINDS e
## ORE_KINDS). O minério usa os mesmos quatro montes da rocha. Os recursos soltos do mundo ficam
## no fim; o cobre e o estanho têm duas formas. A lasca e o depósito de pedra vieram
## depois, e por último mais três formas de pedra (menir, laje e lajes encostadas).
enum Prop {
	TREE, PINE, CACTUS, ROCK, TREE_TALL, TREE_WIDE, TREE_BENT,
	ROCK_BOULDER, ROCK_GROUP, ROCK_PEBBLES,
	ORE, ORE_BOULDER, ORE_GROUP, ORE_PEBBLES,
	FIBER, CLAY, SAND, COPPER, COPPER_BOULDER, TIN, TIN_BOULDER,
	FLINT, STONE_DEPOSIT, ROCK_SPIRE, ROCK_SLAB, ROCK_LEANING,
}
const PROP_COUNT := 26
const TREE_KINDS: PackedInt32Array = [Prop.TREE, Prop.TREE_TALL, Prop.TREE_WIDE, Prop.TREE_BENT]
const ROCK_KINDS: PackedInt32Array = [Prop.ROCK, Prop.ROCK_BOULDER, Prop.ROCK_GROUP,
		Prop.ROCK_PEBBLES, Prop.ROCK_SPIRE, Prop.ROCK_SLAB, Prop.ROCK_LEANING]
const ORE_KINDS: PackedInt32Array = [Prop.ORE, Prop.ORE_BOULDER, Prop.ORE_GROUP, Prop.ORE_PEBBLES]
const COPPER_KINDS: PackedInt32Array = [Prop.COPPER, Prop.COPPER_BOULDER]
const TIN_KINDS: PackedInt32Array = [Prop.TIN, Prop.TIN_BOULDER]
## Miúdos catados num golpe: sem colisão e só desenhados de perto.
const GROUND_ITEM_KINDS: PackedInt32Array = [Prop.FIBER, Prop.FLINT]
## Rente ao chão, sem colisão e só desenhados de perto, como os miúdos: os depósitos de argila e
## de areia e de pedra são baixos e largos, e o jogador anda por cima deles.
const FLAT_KINDS: PackedInt32Array = [Prop.CLAY, Prop.SAND, Prop.STONE_DEPOSIT]
## Prefixo dos parâmetros de cada tipo, na ordem de Prop: "tree_scale", "tree_variety"... As
## formas usam os parâmetros do tipo base.
const PROP_KEYS: PackedStringArray = ["tree", "pine", "cactus", "rock", "tree", "tree", "tree",
		"rock", "rock", "rock", "ore", "ore", "ore", "ore", "fiber", "clay", "sand",
		"copper", "copper", "tin", "tin", "flint", "stone_deposit", "rock", "rock", "rock"]
## Raio que cada tipo ocupa no chão, em metros na escala 1: dois objetos não ficam mais perto
## que a soma dos raios. Na árvore é o tronco com folga, não a copa: copas podem se tocar. Nos
## montes de pedra e de minério acompanha o tamanho de cada um.
const PROP_CLEARANCE: PackedFloat32Array = [2.2, 2.2, 1.0, 2.4, 2.2, 2.2, 2.2, 2.6, 2.7, 1.5,
		2.4, 2.6, 2.7, 1.5, 1.3, 2.4, 2.4, 2.4, 2.6, 2.4, 2.6,
		0.5, 2.4, 1.6, 2.2, 2.7]
## Quem fica quando dois objetos disputam o lugar: o maior número. Empate vai pelo sorteio. Os
## recursos novos perdem dos antigos, para não apagar o que já existe nos mundos salvos.
const PROP_RANK: PackedInt32Array = [2, 2, 1, 0, 2, 2, 2, 0, 0, 0, 0, 0, 0, 0,
		-2, -1, -1, -1, -1, -1, -1, -3, -4, 0, 0, 0]
## Quanto o objeto pode sair do centro da célula, em fração do espaçamento.
const PROP_JITTER := 0.8
## A pedra acompanha só parte da inclinação do terreno e afunda o que sobra de vão.
const ROCK_TILT := 0.7
const ROCK_SINK := 0.25
## Até onde da água do rio ou do lago a argila aparece, em metros.
const CLAY_REACH := 10.0
## Sem rio por perto, a argila fica em manchas na terra baixa, até tantos metros acima da praia,
## e no fundo dos vales da montanha. Cada mancha é um bloco de células sorteado.
const CLAY_LOWLAND := 5.0
const CLAY_PATCH_CELLS := 4
const CLAY_PATCH_SHARE := 0.25
const CLAY_DRY_CHANCE := 0.22
## Da água do mar até a areia da praia, e quanto a praia passa da altura da areia pintada.
const SAND_MIN_HEIGHT := 0.3
## Lascas em volta de cada pedra ou minério: até tantas, a partir da borda dela e até essa
## distância a mais, em metros. Cada uma guarda a célula da pedra com o número dela somado a
## FLINT_CELL_KEY * (k + 1) no z, longe de qualquer célula de verdade, para quebrar sozinha.
const FLINT_AROUND := 3
const FLINT_GAP := Vector2(0.5, 3.0)
const FLINT_CELL_KEY := 1 << 24
const SAND_MARGIN := 1.0

const BIOME_COLORS: Array[Color] = [
	Color(0.5, 0.74, 0.22), Color(0.2, 0.52, 0.2), Color(0.42, 0.56, 0.3),
	Color(0.78, 0.71, 0.5), Color(0.95, 0.8, 0.48),
]
const BANK_COLOR := Color(0.8, 0.72, 0.5)
## Fundo dos vales da montanha: gramado como a floresta, e a grama de lá usa os parâmetros da
## floresta. VALLEY_GRASS é o trecho da forma do vale que vai de rocha a gramado.
const VALLEY_COLOR := Color(0.3, 0.55, 0.22)
const VALLEY_GRASS := Vector2(0.35, 0.7)


static func build(world: WorldGen, coord: Vector2i, lod := 0) -> Dictionary:
	var n := world.lod_res(lod)
	var size := world.chunk_size
	var step := size / n
	var ox := coord.x * size
	var oz := coord.y * size
	# Grade com 1 vértice a mais em cada lado: as normais da borda usam o relevo do vizinho.
	var g := n + 3
	var pad := 1

	# Os nós dos pesos ficam no mesmo lugar do mundo em qualquer nível.
	var stride := maxi(WEIGHT_STRIDE >> lod, 1)
	var margin := 1
	var nodes := n / stride + margin * 2 + 2
	var node_step := step * stride
	var reach := margin * node_step
	var sites := world.gather_sites(ox - reach, oz - reach, ox + size + reach, oz + size + reach)
	var node_w := PackedFloat32Array()
	node_w.resize(nodes * nodes * WorldGen.BIOME_COUNT)
	for j in nodes:
		for i in nodes:
			world.weights_into(ox + (i - margin) * node_step, oz + (j - margin) * node_step, sites,
					node_w, (j * nodes + i) * WorldGen.BIOME_COUNT)

	var heights := PackedFloat32Array()
	heights.resize(g * g)
	var smooth_amount := PackedFloat32Array()
	smooth_amount.resize(g * g)
	var colors := PackedColorArray()
	colors.resize((n + 1) * (n + 1))
	# Quanto de grama cada vértice aceita, pelo bioma. Zera depois onde há água.
	var grass := PackedFloat32Array()
	grass.resize((n + 1) * (n + 1))
	# No x, quanto da grama é de floresta ou vale (o resto é planície); no y, quanto é fundo de
	# vale, onde o shader não põe neve. Vai para o shader.
	var forest_uv := PackedVector2Array()
	forest_uv.resize((n + 1) * (n + 1))
	# Quanto cada vértice é deserto: lá o chão revolvido dos depósitos não aparece.
	var desert := PackedFloat32Array()
	desert.resize((n + 1) * (n + 1))
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var biome_totals := PackedFloat32Array()
	biome_totals.resize(WorldGen.BIOME_COUNT)
	for j in range(-pad, n + pad + 1):
		var fz := float(j + margin * stride) / stride
		var nz := int(fz)
		fz -= nz
		for i in range(-pad, n + pad + 1):
			var fx := float(i + margin * stride) / stride
			var nx := int(fx)
			fx -= nx
			var k00 := (nz * nodes + nx) * WorldGen.BIOME_COUNT
			var k01 := k00 + WorldGen.BIOME_COUNT
			var k10 := k00 + nodes * WorldGen.BIOME_COUNT
			var k11 := k10 + WorldGen.BIOME_COUNT
			var amount := 0.0
			for b in WorldGen.BIOME_COUNT:
				var top := node_w[k00 + b] + (node_w[k01 + b] - node_w[k00 + b]) * fx
				var bottom := node_w[k10 + b] + (node_w[k11 + b] - node_w[k10 + b]) * fx
				w[b] = top + (bottom - top) * fz
				amount += w[b] * world.biome_smooth[b]
			var at := (j + 1) * g + i + 1
			heights[at] = world.height_from(ox + i * step, oz + j * step, w, 0)
			smooth_amount[at] = amount
			if i >= 0 and j >= 0 and i <= n and j <= n:
				var color := Color(0, 0, 0)
				for b in WorldGen.BIOME_COUNT:
					color += BIOME_COLORS[b] * w[b]
					biome_totals[b] += w[b]
				var valley := 0.0
				if w[WorldGen.Biome.MOUNTAIN] > 0.001:
					valley = w[WorldGen.Biome.MOUNTAIN] * smoothstep(VALLEY_GRASS.x, VALLEY_GRASS.y,
							world.valley_at(ox + i * step, oz + j * step))
					color = color.lerp(VALLEY_COLOR, valley)
				color.a = 1.0
				colors[j * (n + 1) + i] = color
				var forest := w[WorldGen.Biome.FOREST] + valley
				var total := w[WorldGen.Biome.PLAINS] + forest
				grass[j * (n + 1) + i] = total
				desert[j * (n + 1) + i] = w[WorldGen.Biome.DESERT]
				forest_uv[j * (n + 1) + i] = Vector2(forest / total if total > 0.001 else 0.0, valley)
	var smooth_radius := float(world.p.smooth_radius)
	if smooth_radius > 0.0:
		_apply_smoothing(world, ox, oz, g, step, smooth_radius, heights, smooth_amount)
	# Chão plano embaixo das estruturas, antes dos rios (que ficam longe delas).
	var structure_sites := world.structures.sites_in(ox, oz, ox + size, oz + size)
	StructureSites.flatten(structure_sites, ox, oz, g, step, heights)

	var water := PackedFloat32Array()
	water.resize(g * g)
	water.fill(NO_WATER)
	var river_dist := PackedFloat32Array()
	river_dist.resize(g * g)
	river_dist.fill(FAR)
	var splash := PackedFloat32Array()
	splash.resize(g * g)
	var ports: Array[Dictionary] = []
	if world.rivers != null:
		ports = _carve_rivers(world, coord, g, step, heights, water, river_dist, colors, splash)

	var water_arrays := _water_mesh(n, g, step, heights, water, splash)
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
			if water[(j + 1) * g + i + 1] != NO_WATER:
				grass[j * (n + 1) + i] = 0.0
	StructureSites.clear_grass(structure_sites, ox, oz, n, step, grass)
	var prop_cells: Array[PackedInt32Array] = []
	var props := _place_props(world, coord, n, g, step, heights, normals, water, river_dist,
			node_w, nodes, margin, stride, prop_cells, structure_sites)
	var deposit_ground := PackedFloat32Array()
	deposit_ground.resize(grass.size())
	var grass_holes := PackedFloat32Array()
	_clear_flat_grass(props, n, step, grass, deposit_ground, grass_holes, desert, world)
	# Peso de grama para o shader, que põe terra nas clareiras só onde haveria grama, e o chão
	# revolvido dos depósitos.
	var meadow := PackedVector2Array()
	meadow.resize(grass.size())
	for k in grass.size():
		meadow[k] = Vector2(grass[k], deposit_ground[k])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = forest_uv
	arrays[Mesh.ARRAY_TEX_UV2] = meadow
	_add_skirt(n, step, arrays)
	arrays[Mesh.ARRAY_INDEX] = world.lod_indices[lod]

	# Célula da grade de cada objeto (cx, cz), na mesma ordem das instâncias: é o nome fixo
	# do objeto no mundo, usado para lembrar o que foi quebrado.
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
		"grass": grass,
		"grass_holes": grass_holes,
		"res": n,
		"step": step,
		"lod": lod,
		"biome": dominant,
		"ports": ports,
		"props": props,
		"prop_cells": prop_cells,
	}


## Saia em volta do chunk: uma cópia da borda, mais baixa, ligada a ela por uma parede
## vertical voltada para fora. Ela só aparece pela fresta entre dois níveis de detalhe; no
## resto fica escondida embaixo do chão do vizinho. Os vértices entram depois da grade, na
## ordem de WorldGen.perimeter, e os índices da parede já estão em WorldGen.lod_indices.
static func _add_skirt(n: int, step: float, arrays: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var drop := Vector3(0.0, step * SKIRT_STEPS, 0.0)
	for index in WorldGen.perimeter(n):
		vertices.append(vertices[index] - drop)
		normals.append(normals[index])
		colors.append(colors[index])
		uv.append(uv[index])
		uv2.append(uv2[index])
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2


## Mistura o relevo com uma versão borrada dele, na medida de cada bioma. O borrão é feito
## numa grade que engrossa junto com o raio: com raio grande o detalhe some de qualquer
## jeito, e assim o custo fica quase o mesmo para qualquer raio. A grade é presa ao mundo,
## então os chunks vizinhos leem os mesmos pontos e a borda continua batendo.
static func _apply_smoothing(world: WorldGen, ox: float, oz: float, g: int, step: float,
		radius: float, heights: PackedFloat32Array, amount: PackedFloat32Array) -> void:
	var spacing := step
	while radius / spacing > MAX_BLUR_CELLS:
		spacing *= 2.0
	var cells := maxi(int(round(radius / spacing)), 1)
	# Duas passadas de raio `cells` precisam de 2 * cells pontos de folga.
	var pad := cells * 2 + 1
	var size := (g - 3) * step
	var first_x := floori((ox - step) / spacing) - pad
	var first_z := floori((oz - step) / spacing) - pad
	var last_x := ceili((ox + size + step) / spacing) + pad
	var wide := last_x - first_x + 1
	var x0 := first_x * spacing
	var z0 := first_z * spacing
	var x1 := x0 + (wide - 1) * spacing
	var z1 := z0 + (wide - 1) * spacing
	var sites := world.gather_sites(x0, z0, x1, z1)
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var coarse := PackedFloat32Array()
	coarse.resize(wide * wide)
	for j in wide:
		for i in wide:
			var x := x0 + i * spacing
			var z := z0 + j * spacing
			world.weights_into(x, z, sites, w, 0)
			coarse[j * wide + i] = world.height_from(x, z, w, 0)
	for pass_index in 2:
		coarse = _box_blur(_box_blur(coarse, wide, cells, 1, wide), wide, cells, wide, 1)
	for j in g:
		var fz := (oz + (j - 1) * step - z0) / spacing
		var cz := mini(int(fz), wide - 2)
		fz -= cz
		for i in g:
			var index := j * g + i
			if amount[index] <= 0.0:
				continue
			var fx := (ox + (i - 1) * step - x0) / spacing
			var cx := mini(int(fx), wide - 2)
			fx -= cx
			var k := cz * wide + cx
			var top := lerpf(coarse[k], coarse[k + 1], fx)
			var bottom := lerpf(coarse[k + wide], coarse[k + wide + 1], fx)
			heights[index] = lerpf(heights[index], lerpf(top, bottom, fz), amount[index])


## Média móvel em uma direção. `along` é o passo dentro da linha e `across` entre linhas.
static func _box_blur(source: PackedFloat32Array, wide: int, radius: int, along: int,
		across: int) -> PackedFloat32Array:
	var out := source.duplicate()
	var window := radius * 2 + 1
	for line in wide:
		var base := line * across
		var total := 0.0
		for k in window:
			total += source[base + k * along]
		for k in range(radius, wide - radius):
			out[base + k * along] = total / window
			if k + radius + 1 < wide:
				total += source[base + (k + radius + 1) * along] - source[base + (k - radius) * along]
	return out


## Lê o plano do chunk e dos vizinhos e cava o leito. O vale de um rio que corre no chunk
## ao lado também chega aqui, e é por isso que a margem continua sem emenda na borda.
static func _carve_rivers(world: WorldGen, coord: Vector2i, g: int, step: float,
		heights: PackedFloat32Array, water: PackedFloat32Array, river_dist: PackedFloat32Array,
		colors: PackedColorArray, splash: PackedFloat32Array) -> Array[Dictionary]:
	var impact := float(world.p.river_impact)
	# Com interferência zero sobra só um filete de barranco em volta do canal.
	var valley := MIN_BANK + float(world.p.river_valley) * impact
	var strength_scale := 0.5 + impact
	var depth_scale := float(world.p.river_depth_scale) * strength_scale
	var lake_depth := LAKE_DEPTH * strength_scale
	var width_max := float(world.p.river_width_max)
	var size := world.chunk_size
	var bank := step * BANK_VERTICES
	var reach := int(ceil((width_max * 0.5 + bank + valley + RiverNetwork.POINT_SPACING) / size))
	# Lagos também precisam ser vistos de longe, mas já são registrados em todo chunk que tocam.
	var plans := world.rivers.plans_near(coord, reach)
	var ports: Array[Dictionary] = []
	var has_water := false
	var ox := coord.x * size
	var oz := coord.y * size
	var level := PackedFloat32Array()
	var width := PackedFloat32Array()
	var bed := PackedFloat32Array()
	var shoulder := PackedFloat32Array()
	var channel_edge := PackedInt32Array()
	channel_edge.resize(g * g)
	channel_edge.fill(-1)
	level.resize(g * g)
	width.resize(g * g)
	bed.resize(g * g)
	shoulder.resize(g * g)
	shoulder.fill(-FAR)
	for plan in plans:
		if plan.coord == coord:
			ports = plan.ports
		var data := plan.segments
		var depths := plan.depths
		var k := 0
		while k < data.size():
			has_water = true
			var ax := data[k]
			var az := data[k + 1]
			var bx := data[k + 4]
			var bz := data[k + 5]
			var radius := maxf(data[k + 3], data[k + 7]) * 0.5 + bank + valley + step
			var i0 := maxi(int(floor((minf(ax, bx) - radius - ox) / step)) + 1, 0)
			var i1 := mini(int(ceil((maxf(ax, bx) + radius - ox) / step)) + 1, g - 1)
			var j0 := maxi(int(floor((minf(az, bz) - radius - oz) / step)) + 1, 0)
			var j1 := mini(int(ceil((maxf(az, bz) + radius - oz) / step)) + 1, g - 1)
			var dx := bx - ax
			var dz := bz - az
			var length_sq := maxf(dx * dx + dz * dz, 0.0001)
			var edge := plan.edges[k / 8]
			var depth_a := depths[k / 4] * depth_scale
			var depth_b := depths[k / 4 + 1] * depth_scale
			for j in range(j0, j1 + 1):
				var pz := oz + (j - 1) * step
				for i in range(i0, i1 + 1):
					var px := ox + (i - 1) * step
					var t := clampf(((px - ax) * dx + (pz - az) * dz) / length_sq, 0.0, 1.0)
					var ex := ax + dx * t - px
					var ez := az + dz * t - pz
					var dist := sqrt(ex * ex + ez * ez)
					var index := j * g + i
					var surface_here := lerpf(data[k + 2], data[k + 6], t)
					# O nível salta na queda, mas a margem desce em rampa: sem isso o salto
					# atravessaria a margem inteira numa linha reta.
					shoulder[index] = maxf(shoulder[index], surface_here - SHOULDER_SLOPE * dist)
					# Quando dois rios se encontram, dentro do canal vale a água mais baixa: o
					# afluente desce até o principal em vez de cortar a superfície dele.
					var half_here := lerpf(data[k + 3], data[k + 7], t) * 0.5
					var replaces := dist < river_dist[index]
					if dist < half_here:
						if channel_edge[index] < 0:
							replaces = true
						elif channel_edge[index] != edge \
								and absf(surface_here - level[index]) > CONFLUENCE_STEP:
							replaces = surface_here < level[index]
					elif channel_edge[index] >= 0:
						replaces = false
					if replaces:
						if dist < half_here:
							channel_edge[index] = edge
						river_dist[index] = dist
						level[index] = surface_here
						width[index] = lerpf(data[k + 3], data[k + 7], t)
						bed[index] = lerpf(depth_a, depth_b, t)
			k += 8

	# Lagos vêm antes do leito: assim o rio abre passagem pela margem na entrada e na saída.
	var lake_dist := PackedFloat32Array()
	lake_dist.resize(g * g)
	lake_dist.fill(FAR)
	var seen: Dictionary = {}
	for plan in plans:
		for lake: Dictionary in plan.lakes:
			seen[lake] = true
	# Lagos podem se sobrepor: a ordem fixa evita depender de quem foi gerado primeiro.
	var lakes: Array = seen.keys()
	lakes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.x < b.x if a.x != b.x else a.z < b.z)
	for lake: Dictionary in lakes:
		_carve_lake(lake, ox, oz, g, step, lake_depth, heights, water, lake_dist)

	if has_water:
		for index in g * g:
			var dist := river_dist[index]
			if dist >= FAR:
				continue
			var half := width[index] * 0.5
			var surface := level[index]
			var height := heights[index]
			# Dentro do lago o fundo já está pronto. Na margem o rio só abre o canal: com
			# barranco ele dividiria o lago em dois.
			if lake_dist[index] <= 0.0 or (lake_dist[index] < FAR and dist >= half):
				continue
			var target: float
			var strength := 1.0
			if dist < half:
				var edge := dist / half
				target = surface - bed[index] * (1.0 - edge * edge)
			else:
				target = maxf(surface, shoulder[index]) + 0.4
				strength = 1.0 - smoothstep(half + bank, half + bank + valley, dist)
			var carved := lerpf(height, target, strength)
			# Perto do mar o rio só cava: aterrar criaria um dique dentro da água.
			var fill := clampf((surface - world.sea_level) / 1.5, 0.0, 1.0)
			if height < world.sea_level:
				fill = 0.0
			heights[index] = minf(height, carved) + maxf(carved - height, 0.0) * fill
			if dist < half + step * 2.0:
				water[index] = maxf(water[index], surface)

	for index in g * g:
		river_dist[index] = minf(river_dist[index], lake_dist[index])

	var pool := float(world.p.fall_pool) * strength_scale
	for plan in plans:
		for fall: Dictionary in plan.falls:
			_carve_pool(fall, ox, oz, g, step, pool, heights, water, splash)

	_tint_banks(g, valley, colors, river_dist, width, level, shoulder)
	return ports


## Poço no pé da cachoeira, onde a água bate e faz espuma.
static func _carve_pool(fall: Dictionary, ox: float, oz: float, g: int, step: float, pool: float,
		heights: PackedFloat32Array, water: PackedFloat32Array,
		splash: PackedFloat32Array) -> void:
	var radius: float = fall.width * 0.8 + 3.0
	var i0 := maxi(int(floor((fall.x - radius - ox) / step)) + 1, 0)
	var i1 := mini(int(ceil((fall.x + radius - ox) / step)) + 1, g - 1)
	var j0 := maxi(int(floor((fall.z - radius - oz) / step)) + 1, 0)
	var j1 := mini(int(ceil((fall.z + radius - oz) / step)) + 1, g - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var dist := Vector2(ox + (i - 1) * step - fall.x, oz + (j - 1) * step - fall.z).length()
			if dist >= radius:
				continue
			var strength := 1.0 - dist / radius
			var index := j * g + i
			# Só cava embaixo da água de baixo: a de cima e o barranco continuam inteiros.
			if water[index] == NO_WATER or water[index] > fall.bottom + 0.5:
				continue
			heights[index] = minf(heights[index], fall.bottom - pool * strength)
			splash[index] = maxf(splash[index], strength)


static func _carve_lake(lake: Dictionary, ox: float, oz: float, g: int, step: float, depth: float,
		heights: PackedFloat32Array, water: PackedFloat32Array,
		lake_dist: PackedFloat32Array) -> void:
	var radius: float = lake.radius
	var surface: float = lake.y
	for j in g:
		var pz := oz + (j - 1) * step
		for i in g:
			var px := ox + (i - 1) * step
			var offset := Vector2(px - lake.x, pz - lake.z)
			# As ondulações no raio tiram o formato de círculo perfeito.
			var angle := offset.angle()
			var phase: float = lake.x * 0.13 + lake.z * 0.07
			var dist := offset.length() / (1.0 + sin(angle * 3.0 + phase) * 0.16
					+ sin(angle * 5.0 - phase) * 0.09)
			if dist > radius * 1.5:
				continue
			var index := j * g + i
			var bottom := surface - depth
			var shore := surface + 0.3
			if dist < radius:
				heights[index] = lerpf(bottom, shore, smoothstep(radius * 0.55, radius, dist))
			else:
				var solid := radius + step * BANK_VERTICES
				heights[index] = lerpf(shore, heights[index],
						smoothstep(solid, maxf(radius * 1.5, solid + step), dist))
			if dist < radius + step * 2.0:
				water[index] = surface
			lake_dist[index] = minf(lake_dist[index], maxf(dist - radius, 0.0))


static func _tint_banks(g: int, valley: float, colors: PackedColorArray,
		river_dist: PackedFloat32Array, width: PackedFloat32Array,
		level: PackedFloat32Array, shoulder: PackedFloat32Array) -> void:
	var n := g - 3
	for j in n + 1:
		for i in n + 1:
			var index := (j + 1) * g + i + 1
			var dist := river_dist[index]
			if dist >= FAR:
				continue
			var half := width[index] * 0.5
			var sand := 1.0 - smoothstep(half + 1.0, half + 5.0, dist)
			# Rio de montanha corre entre pedras, não em praia de areia.
			var highland := smoothstep(20.0, 45.0, level[index])
			# Em volta de queda também: a margem ali é a encosta do penhasco.
			highland = maxf(highland, smoothstep(0.5, 3.0, shoulder[index] - level[index]))
			var at := j * (n + 1) + i
			var color := colors[at].lerp(BANK_COLOR, sand * (1.0 - highland))
			color.a = maxf(smoothstep(half, half + valley, dist), highland)
			colors[at] = color


## A água de rios e lagos é uma grade como o terreno: onde ela afunda no barranco nasce a
## margem, e dois rios que se juntam viram uma superfície só, sem recortes.
static func _water_mesh(n: int, g: int, step: float, heights: PackedFloat32Array,
		water: PackedFloat32Array, splash: PackedFloat32Array) -> Array:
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
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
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
					normals.append(_water_normal(filled, corner, g, step))
					# Sem cor de vértice o shader lê branco, então espuma é o vermelho a menos.
					colors.append(Color(1.0 - splash[corner], 1.0, 1.0))
				ids.append(lookup[corner])
			if (i + j) & 1 == 0:
				indices.append_array(PackedInt32Array([ids[0], ids[1], ids[2], ids[1], ids[3], ids[2]]))
			else:
				indices.append_array(PackedInt32Array([ids[0], ids[1], ids[3], ids[0], ids[3], ids[2]]))
	if indices.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## A inclinação da água é o que o shader usa para pintar corredeira e cachoeira.
static func _water_normal(filled: PackedFloat32Array, index: int, g: int, step: float) -> Vector3:
	var center := filled[index]
	var left := filled[index - 1] if filled[index - 1] != NO_WATER else center
	var right := filled[index + 1] if filled[index + 1] != NO_WATER else center
	var up := filled[index - g] if filled[index - g] != NO_WATER else center
	var down := filled[index + g] if filled[index + g] != NO_WATER else center
	return Vector3(left - right, step * 2.0, up - down).normalized()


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
## árvore, e a densidade vem dos pesos dos biomas, então ela cai junto na transição. Cada
## célula olha as vizinhas e desiste se um objeto mais importante ocupa o lugar dela.
static func _place_props(world: WorldGen, coord: Vector2i, n: int, g: int, step: float,
		heights: PackedFloat32Array, normals: PackedVector3Array, water: PackedFloat32Array,
		river_dist: PackedFloat32Array, node_w: PackedFloat32Array, nodes: int,
		margin: int, stride: int, cells: Array[PackedInt32Array],
		structure_sites: Array[Dictionary]) -> Array:
	var p := world.p
	var size := world.chunk_size
	var spacing := float(p.prop_spacing)
	var trees_forest := float(p.trees_forest)
	var trees_plains := float(p.trees_plains)
	var pines := float(p.pines_mountain)
	var cactus := float(p.cactus_desert)
	var rocks := float(p.rocks)
	var ores := float(p.ores)
	var fibers := float(p.fibers)
	var clays := float(p.clays)
	var sands := float(p.sands)
	var coppers := float(p.coppers)
	var tins := float(p.tins)
	var flints := float(p.flints)
	var flints_near := float(p.flints_near)
	var stone_deposits := float(p.stone_deposits)
	var beach_top := world.sea_level + float(p.sand_height) + SAND_MARGIN
	var scale := float(p.prop_scale)
	var sizes := PackedFloat32Array()
	var varieties := PackedFloat32Array()
	var widest := 0.0
	for k in PROP_COUNT:
		sizes.append(scale * float(p[PROP_KEYS[k] + "_scale"]))
		varieties.append(float(p[PROP_KEYS[k] + "_variety"]))
		widest = maxf(widest, PROP_CLEARANCE[k] * sizes[k] * (1.0 + varieties[k]))
	# Quantos anéis de células vizinhas podem disputar o lugar.
	var ring := clampi(ceili(widest * 2.0 / spacing), 1, 3)
	var snow_line := float(p.snow_line)
	var min_normal_y := 1.0 - float(p.prop_max_slope) * 0.5
	var ox := coord.x * size
	var oz := coord.y * size
	var buffers: Array[PackedFloat32Array] = []
	for k in PROP_COUNT:
		buffers.append(PackedFloat32Array())
		cells.append(PackedInt32Array())
	var node_step := step * stride
	var chances := PackedFloat32Array()
	chances.resize(PROP_COUNT)
	for cz in range(floori(oz / spacing), ceili((oz + size) / spacing)):
		for cx in range(floori(ox / spacing), ceili((ox + size) / spacing)):
			var cell := _cell_center(world, cx, cz, spacing)
			# Cada célula pertence ao chunk onde o objeto dela cai.
			if cell.x < ox or cell.x >= ox + size or cell.y < oz or cell.y >= oz + size:
				continue
			if StructureSites.blocks(structure_sites, cell):
				continue
			var lx := cell.x - ox
			var lz := cell.y - oz
			var node := (int(lz / node_step + margin + 0.5) * nodes
					+ int(lx / node_step + margin + 0.5)) \
					* WorldGen.BIOME_COUNT
			var i := int(lx / step)
			var j := int(lz / step)
			var index := (j + 1) * g + i + 1
			var height := heights[index]
			var plains := node_w[node + WorldGen.Biome.PLAINS]
			var forest := node_w[node + WorldGen.Biome.FOREST]
			var mountain := node_w[node + WorldGen.Biome.MOUNTAIN]
			var desert := node_w[node + WorldGen.Biome.DESERT]
			chances[Prop.TREE] = forest * trees_forest + plains * trees_plains
			chances[Prop.PINE] = mountain * pines + forest * trees_forest * 0.1
			chances[Prop.CACTUS] = desert * cactus
			chances[Prop.ROCK] = (mountain + plains * 0.3 + desert * 0.4) * rocks
			# Ferro sobretudo na montanha, um pouco no deserto e raro na planície.
			chances[Prop.ORE] = (mountain + plains * 0.1 + desert * 0.3) * ores
			var beach := height < beach_top and desert < 0.5
			chances[Prop.FIBER] = (plains + forest) * fibers
			chances[Prop.CLAY] = 0.0
			if _near_water(water, g, index, step):
				chances[Prop.CLAY] = clays
			elif _clay_patch(world, cx, cz):
				var lowland := not beach and desert < 0.5 and height < beach_top + CLAY_LOWLAND
				if lowland or (mountain > 0.5
						and world.valley_at(cell.x, cell.y) > VALLEY_GRASS.y):
					chances[Prop.CLAY] = clays * CLAY_DRY_CHANCE
			# A faixa de praia é estreita, então a chance nela é maior.
			chances[Prop.SAND] = sands * 3.0 if beach else desert * sands * 0.5
			chances[Prop.COPPER] = (mountain + plains * 0.3) * coppers
			chances[Prop.TIN] = mountain * tins
			chances[Prop.FLINT] = (mountain + plains + desert + forest * 0.25) * flints
			chances[Prop.STONE_DEPOSIT] = (mountain + plains * 0.4 + desert * 0.3) * stone_deposits
			var kind := _cell_kind(world, cx, cz, chances)
			if kind < 0:
				continue
			var s := _cell_size(world, cx, cz, kind, sizes, varieties)
			if _crowded(world, cx, cz, kind, cell, s, ring, spacing, chances, sizes, varieties):
				continue
			if FLAT_KINDS.has(kind):
				var reach := _deposit_reach(world, s)
				if lx < reach or lz < reach or lx > size - reach or lz > size - reach:
					continue
			var normal := normals[j * (n + 1) + i]
			var min_height := SAND_MIN_HEIGHT if kind == Prop.SAND else 1.0
			if height < world.sea_level + min_height or water[index] != NO_WATER:
				continue
			if not is_rock(kind) and normal.y < min_normal_y:
				continue
			# A argila é justamente da beira do rio.
			if not is_rock(kind) and kind != Prop.CLAY and river_dist[index] < 7.0:
				continue
			if kind == Prop.PINE and height > snow_line:
				continue
			# Interpolação no quadrado para o tronco não flutuar em encosta.
			var fx := lx / step - i
			var fz := lz / step - j
			var top := lerpf(height, heights[index + 1], fx)
			var bottom := lerpf(heights[index + g], heights[index + g + 1], fx)
			var y := lerpf(top, bottom, fz) - 0.15
			var basis := Basis(Vector3.UP, world.rand01(cx, cz, 45) * TAU).scaled(Vector3.ONE * s)
			if FLAT_KINDS.has(kind):
				# Em pé e no nível do chão no centro: o TerrainChunk mede o relevo em volta e o
				# shader dobra a base do depósito para segui-lo.
				y += 0.15
			elif is_near_only(kind):
				# Deitado no chão, sem o afundamento que esconde o pé dos objetos grandes.
				y += 0.15
				basis = Basis(Quaternion(Vector3.UP, normal.normalized())) * basis
			elif is_rock(kind):
				# Inclina parte do caminho até a normal do chão; o lado de baixo, que ainda
				# ficaria no ar, é coberto afundando a pedra.
				normal = normal.normalized()
				var up := Vector3.UP.lerp(normal, ROCK_TILT).normalized()
				basis = Basis(Quaternion(Vector3.UP, up)) * basis
				var gap := tan(acos(clampf(up.dot(normal), -1.0, 1.0)))
				y -= (ROCK_SINK + PROP_CLEARANCE[kind] * gap) * s
			var tint := 0.82 + world.rand01(cx, cz, 46) * 0.3
			buffers[kind].append_array(PackedFloat32Array([
				basis.x.x, basis.y.x, basis.z.x, lx,
				basis.x.y, basis.y.y, basis.z.y, y,
				basis.x.z, basis.y.z, basis.z.z, lz,
				tint, tint, tint, 1.0,
			]))
			cells[kind].append_array(PackedInt32Array([cx, cz]))
			if _sheds_flint(kind) and world.rand01(cx, cz, 50) < flints_near:
				_place_flints(world, cx, cz, Vector2(lx, lz), PROP_CLEARANCE[kind] * s, n, g, step,
						size, heights, normals, water, min_normal_y, sizes, varieties, buffers, cells)
	return buffers


static func _sheds_flint(kind: int) -> bool:
	return ROCK_KINDS.has(kind) or ORE_KINDS.has(kind) or COPPER_KINDS.has(kind) \
			or TIN_KINDS.has(kind)


## De 1 a FLINT_AROUND lascas em volta da pedra em `at` (no chunk), a partir de `edge` do centro.
static func _place_flints(world: WorldGen, cx: int, cz: int, at: Vector2, edge: float, n: int,
		g: int, step: float, size: float, heights: PackedFloat32Array,
		normals: PackedVector3Array, water: PackedFloat32Array, min_normal_y: float,
		sizes: PackedFloat32Array, varieties: PackedFloat32Array,
		buffers: Array[PackedFloat32Array], cells: Array[PackedInt32Array]) -> void:
	var count := 1 + mini(int(world.rand01(cx, cz, 51) * FLINT_AROUND), FLINT_AROUND - 1)
	for k in count:
		var angle := world.rand01(cx, cz, 52 + k * 4) * TAU
		var reach := edge + lerpf(FLINT_GAP.x, FLINT_GAP.y, world.rand01(cx, cz, 53 + k * 4))
		var spot := at + Vector2.RIGHT.rotated(angle) * reach
		if spot.x < 0.0 or spot.x >= size or spot.y < 0.0 or spot.y >= size:
			continue
		var i := int(spot.x / step)
		var j := int(spot.y / step)
		var index := (j + 1) * g + i + 1
		var normal := normals[j * (n + 1) + i]
		if heights[index] < world.sea_level + 1.0 or water[index] != NO_WATER \
				or normal.y < min_normal_y:
			continue
		var fx := spot.x / step - i
		var fz := spot.y / step - j
		var y := lerpf(lerpf(heights[index], heights[index + 1], fx),
				lerpf(heights[index + g], heights[index + g + 1], fx), fz)
		var s := sizes[Prop.FLINT] \
				* (1.0 + (world.rand01(cx, cz, 54 + k * 4) * 2.0 - 1.0) * varieties[Prop.FLINT])
		var basis := Basis(Quaternion(Vector3.UP, normal.normalized())) \
				* Basis(Vector3.UP, world.rand01(cx, cz, 55 + k * 4) * TAU).scaled(Vector3.ONE * s)
		buffers[Prop.FLINT].append_array(PackedFloat32Array([
			basis.x.x, basis.y.x, basis.z.x, spot.x,
			basis.x.y, basis.y.y, basis.z.y, y,
			basis.x.z, basis.y.z, basis.z.z, spot.y,
			1.0, 1.0, 1.0, 1.0,
		]))
		cells[Prop.FLINT].append_array(PackedInt32Array([cx, cz + FLINT_CELL_KEY * (k + 1)]))


static func _clay_patch(world: WorldGen, cx: int, cz: int) -> bool:
	return world.rand01(floori(float(cx) / CLAY_PATCH_CELLS),
			floori(float(cz) / CLAY_PATCH_CELLS), 49) < CLAY_PATCH_SHARE


## Verdadeiro se há rio ou lago a até CLAY_REACH do ponto, para qualquer largura de rio. Não vê
## além da grade do chunk.
static func _near_water(water: PackedFloat32Array, g: int, index: int, step: float) -> bool:
	var reach := ceili(CLAY_REACH / step)
	var x := index % g
	var z := index / g
	for dz in [-reach, 0, reach]:
		for dx in [-reach, 0, reach]:
			var at: int = clampi(z + dz, 0, g - 1) * g + clampi(x + dx, 0, g - 1)
			if water[at] != NO_WATER:
				return true
	return false


## Onde o objeto da célula fica no mundo. Depende só da célula, então qualquer chunk chega
## no mesmo lugar.
static func _cell_center(world: WorldGen, cx: int, cz: int, spacing: float) -> Vector2:
	return Vector2(cx + 0.5 + (world.rand01(cx, cz, 41) - 0.5) * PROP_JITTER,
			cz + 0.5 + (world.rand01(cx, cz, 42) - 0.5) * PROP_JITTER) * spacing


## As chances só usam os tipos base; quando sai árvore, rocha ou minério, outro sorteio escolhe
## a forma.
static func _cell_kind(world: WorldGen, cx: int, cz: int, chances: PackedFloat32Array) -> int:
	var roll := world.rand01(cx, cz, 43)
	var total := 0.0
	for kind in PROP_COUNT:
		total += chances[kind]
		if roll < total:
			if kind == Prop.TREE:
				return _shape(world, cx, cz, TREE_KINDS)
			if kind == Prop.ROCK:
				return _shape(world, cx, cz, ROCK_KINDS)
			if kind == Prop.ORE:
				return _shape(world, cx, cz, ORE_KINDS)
			if kind == Prop.COPPER:
				return _shape(world, cx, cz, COPPER_KINDS)
			if kind == Prop.TIN:
				return _shape(world, cx, cz, TIN_KINDS)
			return kind
	return -1


static func _shape(world: WorldGen, cx: int, cz: int, kinds: PackedInt32Array) -> int:
	return kinds[mini(int(world.rand01(cx, cz, 48) * kinds.size()), kinds.size() - 1)]


static func is_tree(kind: int) -> bool:
	return TREE_KINDS.has(kind)


## Pedra e minério: tudo que se comporta como pedra (inclina com o chão, aceita encosta e se
## desfaz quando quebra).
static func is_rock(kind: int) -> bool:
	return ROCK_KINDS.has(kind) or ORE_KINDS.has(kind) or COPPER_KINDS.has(kind) \
			or TIN_KINDS.has(kind)


static func is_ground_item(kind: int) -> bool:
	return GROUND_ITEM_KINDS.has(kind)


## Sem colisão, sem impostor e só desenhado de perto: os miúdos e o que fica rente ao chão.
static func is_near_only(kind: int) -> bool:
	return GROUND_ITEM_KINDS.has(kind) or FLAT_KINDS.has(kind)


## Raio da base dos depósitos de argila, areia e pedra na escala 1, medido na malha
## (PropMeshes._resources): as três têm uns 3 m de lado, com a origem no centro.
const DEPOSIT_RADIUS := 1.5

## Até onde o depósito mexe no chão em volta, do centro: a grama tirada e o chão revolvido, que
## some a uma célula da grade mais fina além do raio pedido. `s` é a escala do depósito.
static func _deposit_reach(world: WorldGen, s: float) -> float:
	var fine_step := world.chunk_size / world.lod_res(0)
	return DEPOSIT_RADIUS * s + maxf(float(world.p.deposit_grass_margin),
			float(world.p.deposit_ground_ring) + fine_step)


## Tira a grama de cima dos depósitos de argila, areia e pedra: ela atravessaria os montes. Limpa
## até deposit_grass_margin metros além da borda; negativa, a grama chega mais perto e pode
## encostar no monte. O corte exato vai em `holes` (x, z e raio de cada círculo, no chunk), que a
## GrassField confere em cada tufo; o peso da grade, que a grama mistura entre vértices, só é
## zerado onde a célula inteira fica dentro do círculo.
## Também marca em `ground` o chão revolvido da argila e da pedra (terrain_toon.gdshader): 0.5
## fica a deposit_ground_ring metros da borda do depósito, e o peso cai de 1 a 0 ao longo de
## duas células da grade mais fina (em todo nível de detalhe, para a borda não mudar de lugar),
## e o shader recorta a borda com ruído. A areia fica de fora, e o peso some com o `desert` de
## cada vértice: lá o chão já é de areia.
## Só olha os depósitos deste chunk: _place_props não deixa nenhum chegar perto da borda
## (_deposit_reach), senão o vizinho cortaria a grama e o chão revolvido no limite.
static func _clear_flat_grass(props: Array, n: int, step: float, grass: PackedFloat32Array,
		ground: PackedFloat32Array, holes: PackedFloat32Array, desert: PackedFloat32Array,
		world: WorldGen) -> void:
	var margin := float(world.p.deposit_grass_margin)
	var ring := float(world.p.deposit_ground_ring)
	var fine_step := world.chunk_size / world.lod_res(0)
	for kind in FLAT_KINDS:
		var buffer: PackedFloat32Array = props[kind]
		for k in buffer.size() / 16:
			var center := Vector2(buffer[k * 16 + 3], buffer[k * 16 + 11])
			var edge := DEPOSIT_RADIUS * Vector3(buffer[k * 16], buffer[k * 16 + 4],
					buffer[k * 16 + 8]).length()
			var radius := maxf(edge + margin, 0.0)
			holes.append_array(PackedFloat32Array([center.x, center.y, radius]))
			for j in n + 1:
				for i in n + 1:
					var distance := center.distance_to(Vector2(i * step, j * step))
					if distance < radius - step * 1.42:
						grass[j * (n + 1) + i] = 0.0
					if kind != Prop.SAND:
						var weight := clampf(0.5 + (edge + ring - distance) / (fine_step * 2.0),
								0.0, 1.0) * (1.0 - desert[j * (n + 1) + i])
						ground[j * (n + 1) + i] = maxf(ground[j * (n + 1) + i], weight)


static func _cell_size(world: WorldGen, cx: int, cz: int, kind: int, sizes: PackedFloat32Array,
		varieties: PackedFloat32Array) -> float:
	return sizes[kind] * (1.0 + (world.rand01(cx, cz, 44) * 2.0 - 1.0) * varieties[kind])


## Verdadeiro se uma célula vizinha sorteia um objeto que ocupa este lugar e ganha a disputa.
## As vizinhas usam as chances desta célula, que mudam pouco de uma célula para a outra.
static func _crowded(world: WorldGen, cx: int, cz: int, kind: int, at: Vector2, s: float,
		ring: int, spacing: float, chances: PackedFloat32Array, sizes: PackedFloat32Array,
		varieties: PackedFloat32Array) -> bool:
	var priority := world.rand01(cx, cz, 47)
	for dz in range(-ring, ring + 1):
		for dx in range(-ring, ring + 1):
			if dx == 0 and dz == 0:
				continue
			var ox := cx + dx
			var oz := cz + dz
			var other := _cell_kind(world, ox, oz, chances)
			if other < 0:
				continue
			if PROP_RANK[other] < PROP_RANK[kind]:
				continue
			if PROP_RANK[other] == PROP_RANK[kind] and world.rand01(ox, oz, 47) < priority:
				continue
			var reach := PROP_CLEARANCE[kind] * s \
					+ PROP_CLEARANCE[other] * _cell_size(world, ox, oz, other, sizes, varieties)
			if at.distance_to(_cell_center(world, ox, oz, spacing)) < reach:
				return true
	return false
