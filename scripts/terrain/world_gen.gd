class_name WorldGen
extends RefCounted
## O mundo como função pura de (seed, parâmetros): não depende da ordem em que os
## chunks são gerados. O mapa é dividido em regiões (células com um ponto sorteado);
## cada região tem um bioma, escolhido pelo clima e pela sinergia com as vizinhas.

enum Biome { PLAINS, FOREST, MOUNTAIN, SEA, DESERT }
## Valores do parâmetro "terrain_type".
enum TerrainType { NORMAL, FLAT }

const BIOME_COUNT := 5
const BIOME_NAMES: PackedStringArray = ["Planície", "Floresta", "Montanha", "Mar", "Deserto"]
const BIOME_MAP_COLORS: Array[Color] = [
	Color(0.62, 0.8, 0.36), Color(0.16, 0.5, 0.24), Color(0.56, 0.54, 0.55),
	Color(0.15, 0.42, 0.72), Color(0.93, 0.8, 0.5),
]
const RELAX_PASSES := 3
const MAP_HILL_COLOR := Color(0.33, 0.45, 0.2)
const MAP_VALLEY_COLOR := Color(0.42, 0.62, 0.3)
const MAP_ISLAND_COLOR := Color(0.93, 0.85, 0.55)
## Desvio padrão medido do ruído das anomalias (Perlin, 2 oitavas).
const ANOMALY_SIGMA := 0.23
## Faixa do ruído em que a anomalia vai de zero ao máximo. Larga: a forma sobe aos poucos
## até o ponto mais forte do ruído, em cúpula, em vez de virar uma mesa de topo plano.
const ANOMALY_RISE := 0.35
## Afinidade abaixo disso é tratada como vizinhança ruim e recebe um bioma tampão.
const BAD_AFFINITY := 0.15
const NEIGHBORS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]

var version: int
var p: Dictionary
var seed_value: int
var chunk_size: float
var chunk_res: int
var cell_size: float
var sea_level: float
var rivers: RiverNetwork = null
## Torres e outras estruturas (scripts/structures/structure_sites.gd).
var structures: StructureSites = null
## Índices da malha de cada nível de detalhe, com a saia, iguais em todos os chunks.
var lod_indices: Array[PackedInt32Array] = []
## Quanto o relevo de cada bioma é suavizado, de 0 a 1.
var biome_smooth: PackedFloat32Array

var _blend: float
var _warp_amp: float
var _site_jitter: float
var _synergy: float
var _biome_weight: PackedFloat32Array
## Terreno plano: tudo na altura da planície, com os biomas só mudando cor e vegetação.
var flat := false
var _affinity: PackedFloat32Array

var _n_warp: FastNoiseLite
var _n_continent: FastNoiseLite
var _n_temperature: FastNoiseLite
var _n_humidity: FastNoiseLite
var _n_rugged: FastNoiseLite
var _n_plains: FastNoiseLite
var _n_hills: FastNoiseLite
var _n_detail: FastNoiseLite
var _n_mountain: FastNoiseLite
var _n_dune: FastNoiseLite
## Cada anomalia tem duas camadas, uma de manchas maiores e outra de menores.
var _n_hill_spots: Array[FastNoiseLite]
var _n_valley_spots: Array[FastNoiseLite]
var _n_island_spots: Array[FastNoiseLite]

var _plains_base: float
var _plains_amp: float
var _forest_base: float
var _forest_amp: float
var _mountain_base: float
var _mountain_amp: float
var _mountain_sharp: float
var _sea_depth: float
var _desert_base: float
var _dune_amp: float
## Anomalias: [incidência, altura] de cada tipo.
var _hill_rate: float
var _hill_height: float
var _valley_rate: float
var _valley_depth: float
var _island_rate: float
var _island_height: float

var _mutex := Mutex.new()
var _climate_cache: Dictionary = {}
## Um dicionário por passada do relaxamento: célula -> bioma.
var _stage_cache: Array[Dictionary] = []


func _init(params: Dictionary, world_version: int) -> void:
	p = params
	version = world_version
	seed_value = int(p.seed)
	chunk_size = float(p.chunk_size)
	chunk_res = [16, 32, 64][int(p.chunk_res)]
	cell_size = float(p.biome_size)
	sea_level = float(p.sea_level)
	_blend = float(p.biome_blend)
	_warp_amp = float(p.warp_amp)
	_site_jitter = float(p.site_jitter)
	_synergy = float(p.synergy)
	_plains_base = float(p.plains_base)
	_plains_amp = float(p.plains_amp)
	_forest_base = float(p.forest_base)
	_forest_amp = float(p.forest_amp)
	_mountain_base = float(p.mountain_base)
	_mountain_amp = float(p.mountain_amp)
	_mountain_sharp = float(p.mountain_sharp)
	_sea_depth = float(p.sea_depth)
	_desert_base = float(p.desert_base)
	_dune_amp = float(p.dune_amp)
	_hill_rate = float(p.hill_rate)
	_hill_height = float(p.hill_height)
	_valley_rate = float(p.valley_rate)
	_valley_depth = float(p.valley_depth)
	_island_rate = float(p.island_rate)
	_island_height = float(p.island_height)
	flat = int(p.terrain_type) == TerrainType.FLAT
	if flat:
		# Sem relevo: nem mar (seria chão seco pintado de água), nem anomalias, nem rios.
		_hill_rate = 0.0
		_valley_rate = 0.0
		_island_rate = 0.0
	_biome_weight = PackedFloat32Array([
		p.w_plains, p.w_forest, p.w_mountain, 0.0 if flat else p.w_sea, p.w_desert,
	])
	biome_smooth = PackedFloat32Array([
		p.smooth_plains, p.smooth_forest, p.smooth_mountain, p.smooth_sea, p.smooth_desert,
	])
	_build_affinity()
	_build_noises()
	_build_indices()
	for k in RELAX_PASSES + 2:
		_stage_cache.append({})
	if bool(p.rivers_on) and not flat:
		rivers = RiverNetwork.new(self)
	structures = StructureSites.new(self)


func _build_affinity() -> void:
	_affinity.resize(BIOME_COUNT * BIOME_COUNT)
	for b in BIOME_COUNT:
		_affinity[b * BIOME_COUNT + b] = 1.0
	_set_affinity(Biome.DESERT, Biome.SEA, p.aff_des_sea)
	_set_affinity(Biome.DESERT, Biome.PLAINS, p.aff_des_pla)
	_set_affinity(Biome.DESERT, Biome.FOREST, p.aff_des_for)
	_set_affinity(Biome.DESERT, Biome.MOUNTAIN, p.aff_des_mou)
	_set_affinity(Biome.MOUNTAIN, Biome.PLAINS, p.aff_mou_pla)
	_set_affinity(Biome.MOUNTAIN, Biome.FOREST, p.aff_mou_for)
	_set_affinity(Biome.MOUNTAIN, Biome.SEA, p.aff_mou_sea)
	_set_affinity(Biome.PLAINS, Biome.FOREST, p.aff_pla_for)
	_set_affinity(Biome.PLAINS, Biome.SEA, p.aff_pla_sea)
	_set_affinity(Biome.FOREST, Biome.SEA, p.aff_for_sea)


func _set_affinity(a: int, b: int, value: float) -> void:
	_affinity[a * BIOME_COUNT + b] = value
	_affinity[b * BIOME_COUNT + a] = value


func _make_noise(salt: int, frequency: float, octaves: int,
		fractal := FastNoiseLite.FRACTAL_FBM) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.seed = seed_value + salt * 1013
	noise.frequency = frequency
	noise.fractal_type = fractal
	noise.fractal_octaves = octaves
	noise.fractal_lacunarity = float(p.lacunarity)
	noise.fractal_gain = float(p.gain)
	return noise


func _build_noises() -> void:
	var scale := float(p.noise_scale)
	var octaves := int(p.octaves)
	var climate := float(p.climate_freq)
	_n_warp = _make_noise(1, float(p.warp_freq), 3)
	# Cada bioma nasce do seu próprio ruído. Esticar o ruído aumenta as manchas daquele bioma
	# sem mudar quanto do mapa ele ocupa, e isso é o que os tamanhos individuais controlam.
	_n_continent = _make_noise(2, climate * 0.7 / float(p.size_sea), 3)
	_n_temperature = _make_noise(3, climate / float(p.size_desert), 2)
	_n_humidity = _make_noise(4, climate * 1.3 / float(p.size_forest), 2)
	_n_rugged = _make_noise(5, climate * 1.6 / float(p.size_mountain), 2)
	_n_plains = _make_noise(10, climate * 1.2 / float(p.size_plains), 2)
	_n_hills = _make_noise(6, 0.006 * scale, octaves)
	_n_detail = _make_noise(7, 0.03 * scale, 2)
	_n_mountain = _make_noise(8, float(p.mountain_freq) * scale, octaves + 1,
			FastNoiseLite.FRACTAL_RIDGED)
	_n_dune = _make_noise(9, float(p.dune_freq) * scale, 2, FastNoiseLite.FRACTAL_RIDGED)
	# Cada anomalia é um ruído próprio: o tamanho estica o ruído e a incidência decide quanto
	# dele vira relevo. Assim os dois controles não se misturam.
	_n_hill_spots = _make_spots(11, float(p.hill_size), float(p.hill_spread))
	_n_valley_spots = _make_spots(12, float(p.valley_size), float(p.valley_spread))
	_n_island_spots = _make_spots(13, float(p.island_size), float(p.island_spread))


## As duas camadas de uma anomalia. A variação afasta os tamanhos: com 0 as duas são iguais,
## com 1 uma tem o dobro e a outra a metade do tamanho escolhido.
func _make_spots(salt: int, size: float, spread: float) -> Array[FastNoiseLite]:
	var factor := 1.0 + spread
	return [
		_make_noise(salt, 1.0 / (size * factor), 2),
		_make_noise(salt + 40, factor / size, 2),
	]


## Quadrados por lado no nível de detalhe `lod`.
func lod_res(lod: int) -> int:
	return maxi(chunk_res >> lod, 4)


func _build_indices() -> void:
	for lod in ChunkBuilder.LOD_COUNT:
		lod_indices.append(_grid_indices(lod_res(lod)))


static func _grid_indices(n: int) -> PackedInt32Array:
	var indices := PackedInt32Array()
	indices.resize(n * n * 6 + n * 4 * 6)
	var k := 0
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			var c := a + n + 1
			# Alternar a diagonal evita o serrilhado que uma diagonal só faz nas margens.
			if (i + j) & 1 == 0:
				indices[k] = a
				indices[k + 1] = a + 1
				indices[k + 2] = c
				indices[k + 3] = a + 1
				indices[k + 4] = c + 1
				indices[k + 5] = c
			else:
				indices[k] = a
				indices[k + 1] = a + 1
				indices[k + 2] = c + 1
				indices[k + 3] = a
				indices[k + 4] = c + 1
				indices[k + 5] = c
			k += 6
	# Parede da saia: a volta da borda roda de modo que a face da frente olha para fora.
	var ring := perimeter(n)
	var below := (n + 1) * (n + 1)
	for r in ring.size():
		var next := (r + 1) % ring.size()
		indices[k] = ring[r]
		indices[k + 1] = below + r
		indices[k + 2] = ring[next]
		indices[k + 3] = ring[next]
		indices[k + 4] = below + r
		indices[k + 5] = below + next
		k += 6
	return indices


## Os vértices da borda de uma grade n × n, numa volta: +x em cima, +z na direita, -x
## embaixo e -z na esquerda.
static func perimeter(n: int) -> PackedInt32Array:
	var row := n + 1
	var ring := PackedInt32Array()
	for i in n:
		ring.append(i)
	for j in n:
		ring.append(j * row + n)
	for i in range(n, 0, -1):
		ring.append(n * row + i)
	for j in range(n, 0, -1):
		ring.append(j * row)
	return ring


## WorldGen, RiverNetwork e StructureSites se referenciam: sem quebrar esse ciclo a memória
## nunca é liberada.
func dispose() -> void:
	rivers = null
	structures = null


## Hash inteiro estável. Toda a aleatoriedade do mundo passa por aqui.
static func hash_int(x: int, y: int, salt: int) -> int:
	var h := x * 374761393 + y * 668265263 + salt * 1274126177
	h = (h ^ (h >> 13)) * 1274126177
	h = (h ^ (h >> 16)) * 2246822519
	return (h ^ (h >> 15)) & 0x7fffffff


func rand01(x: int, y: int, salt: int) -> float:
	return float(hash_int(x, y, seed_value + salt)) / 2147483647.0


func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / cell_size), floori(z / cell_size))


func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / chunk_size), floori(z / chunk_size))


## Ponto sorteado da região: é por ele que os rios passam.
func site(cell: Vector2i) -> Vector2:
	var jx := (rand01(cell.x, cell.y, 11) - 0.5) * _site_jitter
	var jz := (rand01(cell.x, cell.y, 12) - 0.5) * _site_jitter
	return (Vector2(cell) + Vector2(0.5 + jx, 0.5 + jz)) * cell_size


func biome_of(cell: Vector2i) -> int:
	_mutex.lock()
	var biome := _stage(cell, RELAX_PASSES + 1)
	_mutex.unlock()
	return biome


## Quanto cada bioma combina com o clima da região. O Perlin decide a tendência,
## e a sinergia depois ajusta para evitar vizinhanças ruins.
func _climate(cell: Vector2i) -> PackedFloat32Array:
	if _climate_cache.has(cell):
		return _climate_cache[cell]
	var s := site(cell)
	var continent := _n_continent.get_noise_2d(s.x, s.y) * 2.4
	var temperature := _n_temperature.get_noise_2d(s.x, s.y) * 2.2
	var humidity := _n_humidity.get_noise_2d(s.x, s.y) * 2.2
	var rugged := _n_rugged.get_noise_2d(s.x, s.y) * 2.2
	var flat := _n_plains.get_noise_2d(s.x, s.y) * 2.2
	var scores := PackedFloat32Array([
		# A planície preenche o que sobra, então só aumenta se também ganhar força.
		flat * 0.8 * sqrt(float(p.size_plains)) + 0.16,
		humidity * 1.2 - 0.02,
		rugged * 1.3 + maxf(continent, 0.0) * 0.3 - 0.22,
		-continent * 1.5 - 0.3,
		temperature * 1.3 - humidity * 0.4 - 0.12,
	])
	for b in BIOME_COUNT:
		if _biome_weight[b] <= 0.0:
			scores[b] = -1000.0
		else:
			scores[b] += (_biome_weight[b] - 1.0) * 0.8
	_climate_cache[cell] = scores
	return scores


func _stage(cell: Vector2i, k: int) -> int:
	var cache := _stage_cache[k]
	if cache.has(cell):
		return cache[cell]
	var biome: int
	if k == 0:
		biome = _best_by_climate(cell)
	elif k <= RELAX_PASSES:
		biome = _relax(cell, k)
	else:
		biome = _buffer(cell, k)
	cache[cell] = biome
	return biome


func _best_by_climate(cell: Vector2i) -> int:
	var scores := _climate(cell)
	var best := 0
	for b in range(1, BIOME_COUNT):
		if scores[b] > scores[best]:
			best = b
	return best


## Cada região olha as 8 vizinhas e pode trocar para o bioma que combina melhor.
## Só metade atualiza por passada, o que evita duas regiões trocarem entre si sem parar.
func _relax(cell: Vector2i, k: int) -> int:
	var previous := _stage(cell, k - 1)
	if _synergy <= 0.0 or hash_int(cell.x, cell.y, seed_value + k) & 1 == 0:
		return previous
	var around: Array[int] = []
	for offset in NEIGHBORS:
		around.append(_stage(cell + offset, k - 1))
	var scores := _climate(cell)
	var best := previous
	var best_score := -INF
	for b in BIOME_COUNT:
		var total := 0.0
		for other in around:
			total += _affinity[b * BIOME_COUNT + other]
		var score := scores[b] + _synergy * total / 8.0
		if score > best_score:
			best_score = score
			best = b
	return best


## Última passada: quem ainda encosta num vizinho incompatível (deserto com montanha)
## vira o bioma que melhor faz a ponte entre os dois. Só um lado do par muda.
func _buffer(cell: Vector2i, k: int) -> int:
	var biome := _stage(cell, k - 1)
	if _synergy <= 0.0:
		return biome
	var around: Array[int] = []
	var loses := false
	var mine := hash_int(cell.x, cell.y, seed_value + 77)
	for offset in NEIGHBORS:
		var other_cell := cell + offset
		var other := _stage(other_cell, k - 1)
		around.append(other)
		if _affinity[biome * BIOME_COUNT + other] < BAD_AFFINITY \
				and mine < hash_int(other_cell.x, other_cell.y, seed_value + 77):
			loses = true
	if not loses:
		return biome
	var best := biome
	var best_score := -1.0
	for b in BIOME_COUNT:
		if _biome_weight[b] <= 0.0 or b == biome:
			continue
		var worst := 1.0
		for other in around:
			worst = minf(worst, _affinity[b * BIOME_COUNT + other])
		if worst > best_score:
			best_score = worst
			best = b
	return best


## Regiões que podem influenciar a área pedida, como trincas (x, z, bioma).
func gather_sites(min_x: float, min_z: float, max_x: float, max_z: float) -> PackedFloat32Array:
	var margin := _warp_amp * 1.3 + _blend + cell_size * 1.5
	var from := cell_of(min_x - margin, min_z - margin)
	var to := cell_of(max_x + margin, max_z + margin)
	var sites := PackedFloat32Array()
	sites.resize((to.x - from.x + 1) * (to.y - from.y + 1) * 3)
	var k := 0
	for cz in range(from.y, to.y + 1):
		for cx in range(from.x, to.x + 1):
			var cell := Vector2i(cx, cz)
			var s := site(cell)
			sites[k] = s.x
			sites[k + 1] = s.y
			sites[k + 2] = biome_of(cell)
			k += 3
	return sites


## Grava em out[offset..offset+4] quanto cada bioma pesa neste ponto. A soma é 1.
func weights_into(x: float, z: float, sites: PackedFloat32Array,
		out: PackedFloat32Array, offset: int) -> void:
	var wx := x + _n_warp.get_noise_2d(x, z) * 2.0 * _warp_amp
	var wz := z + _n_warp.get_noise_2d(x + 5200.0, z - 3100.0) * 2.0 * _warp_amp
	var count := sites.size()
	var nearest := INF
	var k := 0
	while k < count:
		var dx := sites[k] - wx
		var dz := sites[k + 1] - wz
		nearest = minf(nearest, dx * dx + dz * dz)
		k += 3
	nearest = sqrt(nearest)
	for b in BIOME_COUNT:
		out[offset + b] = 0.0
	var limit := nearest + _blend
	var limit_sq := limit * limit
	var total := 0.0
	k = 0
	while k < count:
		var dx := sites[k] - wx
		var dz := sites[k + 1] - wz
		var dist_sq := dx * dx + dz * dz
		if dist_sq < limit_sq:
			var t := 1.0 - (sqrt(dist_sq) - nearest) / _blend
			var weight := t * t * (3.0 - 2.0 * t)
			out[offset + int(sites[k + 2])] += weight
			total += weight
		k += 3
	for b in BIOME_COUNT:
		out[offset + b] /= total


## Altura do relevo antes dos rios, com os pesos em w[offset..offset+4].
func height_from(x: float, z: float, w: PackedFloat32Array, offset: int) -> float:
	if flat:
		return _plains_base
	var height := 0.0
	var weight := w[offset + Biome.PLAINS]
	if weight > 0.001:
		height += weight * (_plains_base + _n_hills.get_noise_2d(x, z) * 2.0 * _plains_amp
				+ _anomaly(_n_hill_spots, x, z, _hill_rate) * _hill_height)
	weight = w[offset + Biome.FOREST]
	if weight > 0.001:
		height += weight * (_forest_base + _n_hills.get_noise_2d(x + 7300.0, z) * 2.0 * _forest_amp
				+ _n_detail.get_noise_2d(x, z) * _forest_amp * 0.5
				+ _anomaly(_n_hill_spots, x + 5300.0, z, _hill_rate) * _hill_height)
	weight = w[offset + Biome.MOUNTAIN]
	if weight > 0.001:
		var ridge := clampf(_n_mountain.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)
		# O vale rebaixa os picos em volta: com profundidade 1 ele chega à base da montanha.
		var valley := _anomaly(_n_valley_spots, x, z, _valley_rate) * _valley_depth
		# Multiplicar pelo peso de novo faz os picos nascerem longe da borda do bioma.
		height += weight * (_mountain_base + pow(ridge, _mountain_sharp) * _mountain_amp * weight
				* (1.0 - valley) + _n_detail.get_noise_2d(x, z) * 4.0)
	weight = w[offset + Biome.SEA]
	if weight > 0.001:
		# A ilha sobe do fundo até passar do nível do mar.
		var island := _anomaly(_n_island_spots, x, z, _island_rate)
		height += weight * (sea_level - _sea_depth + _n_hills.get_noise_2d(x, z + 9100.0) * 8.0
				+ island * (_sea_depth + _island_height))
	weight = w[offset + Biome.DESERT]
	if weight > 0.001:
		var dune := _n_dune.get_noise_2d(x, z) * 0.5 + 0.5
		height += weight * (_desert_base + dune * _dune_amp
				+ _n_hills.get_noise_2d(x - 4100.0, z) * 3.0)
	return height


## Quanto o ponto está no fundo de um vale da montanha, de 0 a 1. Lá cresce grama.
func valley_at(x: float, z: float) -> float:
	return _anomaly(_n_valley_spots, x, z, _valley_rate)


## Forma de uma anomalia, de 0 a 1. Junta as duas camadas: cada uma recebe a incidência que,
## somada à da outra, dá a incidência pedida.
func _anomaly(layers: Array[FastNoiseLite], x: float, z: float, rate: float) -> float:
	if rate <= 0.0:
		return 0.0
	var each := 1.0 - sqrt(1.0 - clampf(rate, 0.0, 0.999))
	return maxf(_spot(layers[0], x, z, each), _spot(layers[1], x, z, each))


## Uma camada. Só o topo do ruído vira relevo. O ruído Perlin segue quase uma curva normal,
## então a incidência vira um corte por quantil: incidência 0,3 quer dizer que cerca de 30%
## do bioma fica dentro de alguma mancha. A curva suave faz encosta.
func _spot(noise: FastNoiseLite, x: float, z: float, rate: float) -> float:
	var keep := clampf(1.0 - rate, 0.001, 0.999)
	var cut := ANOMALY_SIGMA * log(keep / (1.0 - keep)) / 1.702
	var t := clampf((noise.get_noise_2d(x, z) - cut) / ANOMALY_RISE, 0.0, 1.0)
	# Começa macio na base e arredonda no topo.
	return t * t * (3.0 - 2.0 * t) * (2.0 - t)


## Altura em um ponto isolado. Para muitos pontos, use gather_sites uma vez só.
func base_height(x: float, z: float) -> float:
	var sites := gather_sites(x, z, x, z)
	var w := PackedFloat32Array()
	w.resize(BIOME_COUNT)
	weights_into(x, z, sites, w, 0)
	return height_from(x, z, w, 0)


## Ponto de terra firme mais perto da origem, para o jogador nascer.
func find_spawn() -> Vector2:
	for radius in 40:
		for cz in range(-radius, radius + 1):
			for cx in range(-radius, radius + 1):
				if maxi(absi(cx), absi(cz)) != radius:
					continue
				var cell := Vector2i(cx, cz)
				var biome := biome_of(cell)
				if biome == Biome.PLAINS or biome == Biome.FOREST:
					return site(cell)
	return Vector2.ZERO


## Centro da região mais próxima de um bioma, ou null. Prefere regiões cercadas pelo mesmo
## bioma, para o jogador não cair numa borda. `first_ring` pula as regiões em volta do ponto.
func find_biome(biome: int, x: float, z: float, first_ring: int) -> Variant:
	var origin := cell_of(x, z)
	var fallback: Variant = null
	var fallback_ring := 0
	for radius in range(first_ring, 48):
		if fallback != null and radius > fallback_ring + 3:
			return fallback
		for cz in range(origin.y - radius, origin.y + radius + 1):
			for cx in range(origin.x - radius, origin.x + radius + 1):
				if maxi(absi(cx - origin.x), absi(cz - origin.y)) != radius:
					continue
				var cell := Vector2i(cx, cz)
				if biome_of(cell) != biome:
					continue
				var surrounded := true
				for offset in NEIGHBORS:
					surrounded = surrounded and biome_of(cell + offset) == biome
				if surrounded:
					return site(cell)
				if fallback == null:
					fallback = site(cell)
					fallback_ring = radius
	return fallback


## Cor do mapa com as anomalias: morro escurece, vale vira o verde do fundo, ilha vira praia.
func _map_color(biome: int, x: float, z: float) -> Color:
	var color := BIOME_MAP_COLORS[biome]
	match biome:
		Biome.PLAINS:
			var hill := _anomaly(_n_hill_spots, x, z, _hill_rate)
			color = color.lerp(MAP_HILL_COLOR, _map_steps(hill))
		Biome.FOREST:
			var hill := _anomaly(_n_hill_spots, x + 5300.0, z, _hill_rate)
			color = color.lerp(MAP_HILL_COLOR, _map_steps(hill))
		Biome.MOUNTAIN:
			var valley := _anomaly(_n_valley_spots, x, z, _valley_rate) * _valley_depth
			color = color.lerp(MAP_VALLEY_COLOR, _map_steps(valley))
		Biome.SEA:
			# Só onde a ilha passa do nível do mar.
			var island := _anomaly(_n_island_spots, x, z, _island_rate)
			if island * (_sea_depth + _island_height) > _sea_depth:
				color = MAP_ISLAND_COLOR
	return color


## Degraus de tom, como curvas de nível: dá para ler a altura da anomalia no mapa.
func _map_steps(amount: float) -> float:
	return ceilf(amount * 3.0) / 3.0 * 0.8


## Mapa dos biomas e rios ao redor de um ponto, para o menu.
func render_map(center: Vector2, size: int, units_per_pixel: float) -> Image:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size * units_per_pixel * 0.5
	var sites := gather_sites(center.x - half, center.y - half, center.x + half, center.y + half)
	var from := cell_of(center.x - half - _warp_amp * 1.3 - cell_size,
			center.y - half - _warp_amp * 1.3 - cell_size)
	var to := cell_of(center.x + half + _warp_amp * 1.3 + cell_size,
			center.y + half + _warp_amp * 1.3 + cell_size)
	# gather_sites usa margem maior: indexa a grade dele para buscar só 3x3 regiões.
	var margin := _warp_amp * 1.3 + _blend + cell_size * 1.5
	var grid_from := cell_of(center.x - half - margin, center.y - half - margin)
	var grid_to := cell_of(center.x + half + margin, center.y + half + margin)
	var grid_width := grid_to.x - grid_from.x + 1
	for py in size:
		for px in size:
			var x := center.x - half + (px + 0.5) * units_per_pixel
			var z := center.y - half + (py + 0.5) * units_per_pixel
			var wx := x + _n_warp.get_noise_2d(x, z) * 2.0 * _warp_amp
			var wz := z + _n_warp.get_noise_2d(x + 5200.0, z - 3100.0) * 2.0 * _warp_amp
			var cell := cell_of(wx, wz)
			var best := INF
			var biome := 0
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var gx := clampi(cell.x + dx, from.x, to.x) - grid_from.x
					var gz := clampi(cell.y + dz, from.y, to.y) - grid_from.y
					var k := (gz * grid_width + gx) * 3
					var ddx := sites[k] - wx
					var ddz := sites[k + 1] - wz
					var dist_sq := ddx * ddx + ddz * ddz
					if dist_sq < best:
						best = dist_sq
						biome = int(sites[k + 2])
			image.set_pixel(px, py, _map_color(biome, x, z))
	if rivers != null:
		rivers.prepare_area(center, half)
		rivers.draw_on_map(image, center, half, units_per_pixel)
	return image
