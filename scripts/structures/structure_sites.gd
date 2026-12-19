class_name StructureSites
extends RefCounted
## Onde ficam as estruturas do mundo. Cada região de `tower_spacing` metros sorteia se tem uma
## torre e tenta alguns pontos dela até achar chão firme, quase plano e longe de rio. Depende
## só do mundo, então qualquer chunk (em qualquer thread) chega nos mesmos lugares.
##
## Cada torre tem a própria semente e os próprios parâmetros (TowerBuilder.random_params), então
## cada uma sai com um formato. O chunk usa o lugar para aplainar o chão do tamanho daquela
## torre, tirar a grama de dentro dela e não pôr árvore ou pedra em cima (ChunkBuilder); o
## StructureManager monta e desenha a torre.
##
## Lugar: {kind, x, z, y, angle, seed, params, radius (chão plano e sem árvores), reach (até
## onde mexe no chão), no_grass (sem grama dentro)}, em metros com a escala.

## Faixa depois do chão plano em que ele volta suave para o relevo original (escala 1).
const BLEND := 10.0
## Maior alcance que uma torre pode ter (raio máximo, muralha mais comprida e a faixa), na
## escala 1: quem monta um chunk procura lugares a esta distância.
const MAX_REACH := 35.0
## Distância mínima entre o centro e um rio ou lago.
const RIVER_GAP := 30.0
## Quantos pontos cada região tenta antes de desistir.
const TRIES := 6
## Pontos medidos em volta do centro para ver se o chão é plano.
const PROBES := 12

var _world: WorldGen
var _on: bool
var _spacing: float
var _chance: float
var _max_drop: float
## Escala das torres (`tower_scale`): na escala 1 o bloco tem 0,5 m de altura.
var scale: float
var _mutex := Mutex.new()
## Região (Vector2i) -> lugar ({x, z, y, angle}) ou {} quando a região não tem torre.
var _regions: Dictionary = {}


func _init(world: WorldGen) -> void:
	_world = world
	var p := world.p
	_on = bool(p.structures_on)
	_spacing = float(p.tower_spacing)
	_chance = float(p.tower_chance)
	_max_drop = float(p.tower_max_drop)
	scale = float(p.tower_scale)


## Lugares cuja área de chão aplainado toca o retângulo.
func sites_in(min_x: float, min_z: float, max_x: float, max_z: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not _on:
		return found
	var margin := MAX_REACH * scale
	var from := _region_of(min_x - margin, min_z - margin)
	var to := _region_of(max_x + margin, max_z + margin)
	for rz in range(from.y, to.y + 1):
		for rx in range(from.x, to.x + 1):
			var site := region_site(Vector2i(rx, rz))
			if site.is_empty():
				continue
			var reach: float = site.reach
			if site.x + reach >= min_x and site.x - reach <= max_x \
					and site.z + reach >= min_z and site.z - reach <= max_z:
				found.append(site)
	return found


## Lugares já calculados (pelos chunks), sem calcular nada novo. Barato para a thread
## principal.
func known_sites() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	_mutex.lock()
	for site: Dictionary in _regions.values():
		if not site.is_empty():
			found.append(site)
	_mutex.unlock()
	return found


## Torre mais perto do ponto, procurando até `rings` regiões em volta; null se não houver.
## Calcula as regiões que faltam, então é para chamar de vez em quando (botão de teleporte).
func nearest(point: Vector2, rings: int) -> Variant:
	if not _on:
		return null
	var origin := _region_of(point.x, point.y)
	var best: Variant = null
	var best_distance := INF
	for radius in rings + 1:
		# Uma região do anel seguinte ainda pode ter um lugar mais perto que o achado.
		if best != null and (radius - 1) * _spacing > best_distance:
			break
		for rz in range(origin.y - radius, origin.y + radius + 1):
			for rx in range(origin.x - radius, origin.x + radius + 1):
				if maxi(absi(rx - origin.x), absi(rz - origin.y)) != radius:
					continue
				var site := region_site(Vector2i(rx, rz))
				if site.is_empty():
					continue
				var distance := point.distance_to(Vector2(site.x, site.z))
				if distance < best_distance:
					best_distance = distance
					best = site
	return best


func region_site(region: Vector2i) -> Dictionary:
	_mutex.lock()
	var cached: Variant = _regions.get(region)
	_mutex.unlock()
	if cached != null:
		return cached
	# Calcula fora do cadeado: o rio tem o próprio cadeado e pode demorar. Se duas threads
	# calcularem a mesma região, as duas chegam no mesmo resultado.
	var site := _pick(region)
	_mutex.lock()
	_regions[region] = site
	_mutex.unlock()
	return site


func _region_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / _spacing), floori(z / _spacing))


func _pick(region: Vector2i) -> Dictionary:
	if _world.rand01(region.x, region.y, 900) >= _chance:
		return {}
	# A torre é sorteada antes do lugar: o tamanho dela decide quanto chão plano precisa.
	var tower_seed := WorldGen.hash_int(region.x, region.y, _world.seed_value + 930)
	var base := TowerBuilder.defaults()
	base.escala = scale
	var params := TowerBuilder.random_params(tower_seed, base)
	var radius := TowerBuilder.footprint(params)
	var reach := radius + BLEND * scale
	assert(reach <= MAX_REACH * scale, "Torre maior que MAX_REACH: aumente a constante")
	# Longe da borda da região, para duas torres vizinhas não ficarem coladas.
	var margin := minf(0.2, reach / _spacing)
	for attempt in TRIES:
		var fx := lerpf(margin, 1.0 - margin, _world.rand01(region.x, region.y, 901 + attempt * 2))
		var fz := lerpf(margin, 1.0 - margin, _world.rand01(region.x, region.y, 902 + attempt * 2))
		var x := (region.x + fx) * _spacing
		var z := (region.y + fz) * _spacing
		var y := _flat_height(x, z, radius)
		if is_nan(y) or _near_water(x, z, reach):
			continue
		var body := float(params.raio) * (1.42 if int(params.forma) == 1 else 1.0)
		return {
			"kind": "torre", "x": x, "z": z, "y": y,
			"angle": _world.rand01(region.x, region.y, 920) * TAU,
			"seed": tower_seed, "params": params, "radius": radius, "reach": reach,
			"no_grass": (body + 0.3) * scale,
		}
	return {}


## Altura média do chão em volta do ponto, ou NAN se ali não dá: mar, praia ou chão inclinado
## demais (diferença maior que `tower_max_drop` entre o ponto mais alto e o mais baixo, num
## círculo de `radius`).
func _flat_height(x: float, z: float, radius: float) -> float:
	var biome := _world.biome_of(_world.cell_of(x, z))
	if biome == WorldGen.Biome.SEA:
		return NAN
	var low := INF
	var high := -INF
	var total := 0.0
	for k in PROBES + 1:
		var at := Vector2(x, z)
		if k > 0:
			at += Vector2.from_angle(k * TAU / PROBES) * radius
		var h := _world.base_height(at.x, at.y)
		low = minf(low, h)
		high = maxf(high, h)
		total += h
	if low < _world.sea_level + 2.0 or high - low > _max_drop:
		return NAN
	return total / (PROBES + 1)


func _near_water(x: float, z: float, site_reach: float) -> bool:
	if _world.rivers == null:
		return false
	var point := Vector2(x, z)
	var gap := RIVER_GAP * scale
	var reach := ceili((gap + site_reach) / _world.chunk_size)
	for plan in _world.rivers.plans_near(_world.chunk_of(x, z), reach):
		var segments := plan.segments
		for k in range(0, segments.size(), 8):
			var a := Vector2(segments[k], segments[k + 1])
			var b := Vector2(segments[k + 4], segments[k + 5])
			var width := maxf(segments[k + 3], segments[k + 7])
			var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
			if point.distance_to(closest) < gap + width:
				return true
		for lake: Dictionary in plan.lakes:
			if point.distance_to(Vector2(lake.x, lake.z)) < gap + float(lake.radius):
				return true
	return false


## Aplaina o chão em volta de cada lugar até a altura dele, no raio da torre, voltando suave ao
## relevo até `reach`. `heights` é a grade com borda do ChunkBuilder (g por g, começando em -1).
static func flatten(sites: Array[Dictionary], ox: float, oz: float, g: int, step: float,
		heights: PackedFloat32Array) -> void:
	for site in sites:
		var center := Vector2(site.x, site.z)
		var y: float = site.y
		var flat: float = site.radius
		var reach: float = site.reach
		for j in g:
			for i in g:
				var d := center.distance_to(Vector2(ox + (i - 1) * step, oz + (j - 1) * step))
				if d >= reach:
					continue
				var t := 1.0 - smoothstep(flat, reach, d)
				heights[j * g + i] = lerpf(heights[j * g + i], y, t)


## Zera a grama dentro da torre. `grass` é a grade do chunk, (n + 1) por (n + 1).
static func clear_grass(sites: Array[Dictionary], ox: float, oz: float, n: int, step: float,
		grass: PackedFloat32Array) -> void:
	for site in sites:
		var center := Vector2(site.x, site.z)
		var radius: float = site.no_grass
		for j in n + 1:
			for i in n + 1:
				if center.distance_to(Vector2(ox + i * step, oz + j * step)) < radius:
					grass[j * (n + 1) + i] = 0.0


## Verdadeiro se o ponto fica onde não pode nascer árvore nem pedra.
static func blocks(sites: Array[Dictionary], point: Vector2) -> bool:
	for site in sites:
		if point.distance_to(Vector2(site.x, site.z)) < float(site.radius):
			return true
	return false
