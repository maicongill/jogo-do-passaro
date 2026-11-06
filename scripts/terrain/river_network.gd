class_name RiverNetwork
extends RefCounted
## Rede de rios do mundo. Cada nascente procura um destino (mar ou lago) pelo grafo
## de regiões, e todos seguem o mesmo campo de escoamento: dois rios que se encontram
## viram um só, com a largura somada, em vez de se cruzarem.
##
## É daqui que os chunks enxergam uns aos outros. Cada chunk tem um ChunkPlan leve, que
## existe mesmo sem o chunk estar carregado, com os trechos de rio e as portas por onde o
## rio entra e sai. Antes de gerar a malha, o chunk lê o próprio plano e o dos vizinhos.

const POINT_SPACING := 16.0
const MIN_SLOPE := 0.004
const MAX_LAKE_HEIGHT := 16.0
## Altura de crista que o rio consegue romper, com interferência mínima e máxima.
const BASIN_LAKE_FILL := 1.5
## Parcela da erosão aceita como subida entre duas regiões seguidas.
const RISE_SHARE := 0.3
const MIN_EROSION := 6.0
const MAX_EROSION := 80.0
## Faixas para cada lado na busca pelo fundo do vale.
const VALLEY_LANES := 4
## Quanto de altura compensa mudar uma faixa.
const VALLEY_TURN_COST := 1.5
## Braços quase paralelos ao rio principal não valem como bifurcação.
const FORK_MAX_ALIGNMENT := 0.85
const FALL_LAKE_MIN_RADIUS := 12.0
## Quanto o rio pode descer dentro do trecho ocupado pelo lago.
const LAKE_MAX_DROP := 2.0
## Parcela do disco que precisa ser terreno aproveitável para o lago existir.
const FALL_LAKE_FLAT_SHARE := 0.8
## Quanto o piso da água sobe por unidade de custo até o destino.
const FLOOR_STEP := 0.05
## Avanço da água na queda por unidade de altura: quanto mais alta, mais longe do pé
## fica a borda, e a parede de água acompanha o penhasco em vez de ficar no ar.
const FALL_RUN := 0.25
const BANK_DROP := 1.2
const NO_CELL := Vector2i(2147483647, 2147483647)
## Quantas regiões em volta do chunk têm os trechos de rio prontos.
const EDGE_WINDOW := 3

## O que um chunk sabe sobre si, e o que os vizinhos podem perguntar a ele.
class ChunkPlan:
	var coord: Vector2i
	## Trechos: (x0, z0, y0, largura0, x1, z1, y1, largura1) em sequência.
	var segments := PackedFloat32Array()
	var lakes: Array[Dictionary] = []
	## Pé das cachoeiras: {x, z, top, bottom, width, lake_radius}.
	var falls: Array[Dictionary] = []
	## Onde o rio cruza a borda: {to, from, point, y, width, goal, distance}.
	var ports: Array[Dictionary] = []

	func _init(chunk_coord: Vector2i) -> void:
		coord = chunk_coord


var _world: WorldGen
var _mutex := Mutex.new()
var _density: float
var _reach: float
var _uphill: float
var _width_min: float
var _width_max: float
var _width_growth: float
var _meander: float
var _lake_density: float
var _lake_radius: float
var _falls_on: bool
var _max_drop: float
var _fall_height: float
var _fall_lakes_on: bool
var _fall_lake_scale: float
var _fall_lake_flat: float
var _follow: float
var _erosion: float
var _fork_density: float
var _fork_share: float
var _fork_height: float
var _n_meander: FastNoiseLite

var _plans: Dictionary = {}
var _ready_cells: Dictionary = {}
var _walked: Dictionary = {}
var _edges_built: Dictionary = {}
var _lakes_built: Dictionary = {}
var _site_height: Dictionary = {}
var _node_height: Dictionary = {}
var _lakes: Dictionary = {}
## Campo de escoamento: para onde cada região drena, a que custo e até qual destino.
var _next: Dictionary = {}
var _cost: Dictionary = {}
var _goal: Dictionary = {}
## Regiões por onde passa rio.
var _river_cells: Dictionary = {}
## Regiões com rio que drenam diretamente para cada região.
var _upstream: Dictionary = {}
var _discharges: Dictionary = {}
var _shapes: Dictionary = {}
var _forks: Dictionary = {}
var _points: Dictionary = {}
var _raw_heights: Dictionary = {}
var _basins: Dictionary = {}
var _crests: Dictionary = {}
var _near_sites: Dictionary = {}
var _polylines: Array[PackedVector2Array] = []
var _falls: Array[Dictionary] = []


func _init(world: WorldGen) -> void:
	_world = world
	var p := world.p
	_density = float(p.river_density)
	_reach = float(p.river_reach)
	_uphill = float(p.river_uphill)
	_width_min = float(p.river_width_min)
	_width_max = float(p.river_width_max)
	_width_growth = float(p.river_growth)
	_meander = float(p.river_meander)
	_lake_density = float(p.lake_density)
	_lake_radius = float(p.lake_radius)
	_falls_on = bool(p.falls_on)
	_max_drop = float(p.river_slope) * POINT_SPACING
	_fall_height = float(p.fall_height)
	_fall_lakes_on = bool(p.fall_lakes_on)
	_fall_lake_scale = float(p.fall_lake_scale)
	_fall_lake_flat = float(p.fall_lake_flat)
	_follow = float(p.river_follow)
	_erosion = lerpf(MIN_EROSION, MAX_EROSION, float(p.river_impact) / 1.5)
	_fork_density = float(p.river_fork)
	_fork_share = float(p.river_fork_share)
	_fork_height = float(p.river_fork_height)
	_n_meander = FastNoiseLite.new()
	_n_meander.noise_type = FastNoiseLite.TYPE_PERLIN
	_n_meander.seed = world.seed_value + 4242
	_n_meander.frequency = 0.008
	_n_meander.fractal_octaves = 2


## Plano do chunk e dos vizinhos a até `reach` chunks de distância.
func plans_near(coord: Vector2i, reach: int) -> Array[ChunkPlan]:
	_mutex.lock()
	_prepare(coord)
	var list: Array[ChunkPlan] = []
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var plan: ChunkPlan = _plans.get(coord + Vector2i(dx, dz))
			if plan != null:
				list.append(plan)
	_mutex.unlock()
	return list


func plan(coord: Vector2i) -> ChunkPlan:
	_mutex.lock()
	_prepare(coord)
	var found: ChunkPlan = _plans.get(coord)
	_mutex.unlock()
	return found


## Garante que tudo que pode tocar este chunk já foi calculado.
func _prepare(coord: Vector2i) -> void:
	var size := _world.chunk_size
	_prepare_cell(_world.cell_of((coord.x + 0.5) * size, (coord.y + 0.5) * size))


## Calcula os rios de uma área inteira, mesmo longe do jogador, para o mapa mostrar tudo.
func prepare_area(center: Vector2, half: float) -> void:
	_mutex.lock()
	var from := _world.cell_of(center.x - half, center.y - half)
	var to := _world.cell_of(center.x + half, center.y + half)
	var stride := EDGE_WINDOW * 2 + 1
	for cz in range(from.y, to.y + stride, stride):
		for cx in range(from.x, to.x + stride, stride):
			_prepare_cell(Vector2i(cx, cz))
	_mutex.unlock()


func _prepare_cell(cell: Vector2i) -> void:
	if _ready_cells.has(cell):
		return
	_ready_cells[cell] = true
	# Todo rio que toca esta área nasce a no máximo `reach` regiões dela, então a largura
	# aqui é exata, seja qual for a ordem em que os chunks foram pedidos.
	var window := int(_reach) + EDGE_WINDOW + 2
	for cz in range(cell.y - window, cell.y + window + 1):
		for cx in range(cell.x - window, cell.x + window + 1):
			_walk(Vector2i(cx, cz))
	for cz in range(cell.y - EDGE_WINDOW, cell.y + EDGE_WINDOW + 1):
		for cx in range(cell.x - EDGE_WINDOW, cell.x + EDGE_WINDOW + 1):
			var near := Vector2i(cx, cz)
			_build_edge(near)
			_build_lake(near)


func _is_sea(cell: Vector2i) -> bool:
	return _world.biome_of(cell) == WorldGen.Biome.SEA


func _is_scattered_lake(cell: Vector2i) -> bool:
	if _world.rand01(cell.x, cell.y, 31) >= _lake_density:
		return false
	var biome := _world.biome_of(cell)
	if biome == WorldGen.Biome.SEA or biome == WorldGen.Biome.MOUNTAIN:
		return false
	for offset in WorldGen.NEIGHBORS:
		if _is_sea(cell + offset):
			return false
	# Lago só em terreno baixo: um lago no alto puxaria rios morro acima até ele.
	return _raw_height(cell) < _world.sea_level + MAX_LAKE_HEIGHT


## Bacia fechada: toda saída mais baixa está atrás de uma crista que a água não consegue
## romper. Como na natureza, o rio termina ali, num lago.
func _is_basin(cell: Vector2i) -> bool:
	if _basins.has(cell):
		return _basins[cell]
	var closed := not _is_sea(cell)
	if closed:
		for other in _links(cell):
			if _height_at_site(other) < _height_at_site(cell) and _can_flow(cell, other):
				closed = false
				break
	_basins[cell] = closed
	return closed


## Altura mais alta no caminho reto entre duas regiões.
func _crest(from: Vector2i, to: Vector2i) -> float:
	var key := Vector4i(from.x, from.y, to.x, to.y)
	if _crests.has(key):
		return _crests[key]
	var a := _node_point(from)
	var b := _node_point(to)
	var sites := _sites_near(from)
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var crest := maxf(_height_at_site(from), _height_at_site(to))
	for t: float in [0.25, 0.5, 0.75]:
		var point := a.lerp(b, t)
		_world.weights_into(point.x, point.y, sites, w, 0)
		crest = maxf(crest, _world.height_from(point.x, point.y, w, 0))
	_crests[key] = crest
	_crests[Vector4i(to.x, to.y, from.x, from.y)] = crest
	return crest


func _sites_near(cell: Vector2i) -> PackedFloat32Array:
	if _near_sites.has(cell):
		return _near_sites[cell]
	var center := _world.site(cell)
	var reach := _world.cell_size * 1.6
	var sites := _world.gather_sites(center.x - reach, center.y - reach,
			center.x + reach, center.y + reach)
	_near_sites[cell] = sites
	return sites


## Água não sobe: a região seguinte precisa ser mais baixa, com uma folga que o rio cava.
## Pelo meio do caminho ela só passa por uma crista que consiga erodir. As duas medidas
## dependem da interferência: rio fraco acaba em lago, rio forte abre caminho até o mar.
func _can_flow(from: Vector2i, to: Vector2i) -> bool:
	var height := _height_at_site(from)
	return _height_at_site(to) <= height + _erosion * RISE_SHARE \
			and _crest(from, to) - height <= _erosion


## Região onde o rio termina.
func _is_end(cell: Vector2i) -> bool:
	_route(cell)
	return _goal.get(cell, NO_CELL) == cell


## Rio só nasce em montanha.
func _is_source(cell: Vector2i) -> bool:
	return _world.rand01(cell.x, cell.y, 32) < _density \
			and _world.biome_of(cell) == WorldGen.Biome.MOUNTAIN


func _height_at_site(cell: Vector2i) -> float:
	_node_point(cell)
	return _site_height[cell]


func _raw_height(cell: Vector2i) -> float:
	if _raw_heights.has(cell):
		return _raw_heights[cell]
	var s := _world.site(cell)
	var height := _world.base_height(s.x, s.y)
	_raw_heights[cell] = height
	return height


## Por onde o rio passa nesta região: o ponto mais baixo em volta do ponto sorteado.
## A água escorre para o fundo do vale, então é lá que o caminho tem que estar.
func _node_point(cell: Vector2i) -> Vector2:
	if _points.has(cell):
		return _points[cell]
	var best := _world.site(cell)
	var lowest := _raw_height(cell)
	if _follow > 0.0 and not _is_sea(cell) and not _is_scattered_lake(cell):
		var sites := _sites_near(cell)
		var w := PackedFloat32Array()
		w.resize(WorldGen.BIOME_COUNT)
		var center := best
		for j in range(-2, 3):
			for i in range(-2, 3):
				var point := center + Vector2(i, j) * _follow * 0.5
				_world.weights_into(point.x, point.y, sites, w, 0)
				var height := _world.height_from(point.x, point.y, w, 0)
				if height < lowest:
					lowest = height
					best = point
	_points[cell] = best
	_site_height[cell] = lowest
	return best


## Vizinhas no grafo. Cada bloco 2x2 usa uma só diagonal, então o grafo é plano e dois
## rios nunca se cruzam entre regiões.
func _links(cell: Vector2i) -> Array[Vector2i]:
	var list: Array[Vector2i] = [
		cell + Vector2i(1, 0), cell + Vector2i(-1, 0),
		cell + Vector2i(0, 1), cell + Vector2i(0, -1),
	]
	if _diagonal(cell.x, cell.y) == 0:
		list.append(cell + Vector2i(1, 1))
	if _diagonal(cell.x - 1, cell.y - 1) == 0:
		list.append(cell + Vector2i(-1, -1))
	if _diagonal(cell.x, cell.y - 1) == 1:
		list.append(cell + Vector2i(1, -1))
	if _diagonal(cell.x - 1, cell.y) == 1:
		list.append(cell + Vector2i(-1, 1))
	return list


func _diagonal(block_x: int, block_z: int) -> int:
	return WorldGen.hash_int(block_x, block_z, _world.seed_value + 33) & 1


func _link_cost(from: Vector2i, to: Vector2i) -> float:
	var length := Vector2(to - from).length()
	var climb := maxf(_crest(from, to) - _height_at_site(from), 0.0)
	var wander := _world.rand01(from.x * 3 + to.x, from.y * 3 + to.y, 34) * 0.25
	return length * (1.0 + climb * _uphill) + wander


## Rota da região até um destino. Primeiro tenta o mar ou um lago; se não houver caminho
## possível, a água fica na bacia fechada mais próxima.
func _route(start: Vector2i) -> void:
	if _next.has(start):
		return
	_next[start] = NO_CELL
	if _is_sea(start) or _is_scattered_lake(start):
		_cost[start] = 0.0
		_goal[start] = start
		return
	if _search(start, false) or _search(start, true):
		return
	if _is_basin(start):
		_cost[start] = 0.0
		_goal[start] = start


## Dijkstra limitado pelo alcance. Limitar por custo (e não por raio) mantém a rota
## consistente: o próximo passo sempre tem custo menor, então o escoamento não forma ciclos.
func _search(start: Vector2i, accept_basins: bool) -> bool:
	var best: Dictionary = {start: 0.0}
	var previous: Dictionary = {}
	var open: Array[Vector2i] = [start]
	var goal := NO_CELL
	while not open.is_empty():
		var index := 0
		for k in range(1, open.size()):
			if best[open[k]] < best[open[index]]:
				index = k
		var current: Vector2i = open[index]
		open.remove_at(index)
		if current != start and (_is_sea(current) or _is_scattered_lake(current)
				or (accept_basins and _is_basin(current))):
			goal = current
			break
		var cost: float = best[current]
		for other in _links(current):
			if not _can_flow(current, other):
				continue
			var total := cost + _link_cost(current, other)
			if total <= _reach and total < float(best.get(other, INF)):
				if not best.has(other):
					open.append(other)
				best[other] = total
				previous[other] = current
	if goal == NO_CELL:
		return false
	var step := goal
	while previous[step] != start:
		step = previous[step]
	_next[start] = step
	_cost[start] = best[goal]
	_goal[start] = goal
	return true


## Para onde a água sai desta região: o caminho principal e, se houver, a bifurcação.
func _outflows(cell: Vector2i) -> Array[Vector2i]:
	_route(cell)
	var list: Array[Vector2i] = []
	if _next[cell] != NO_CELL:
		list.append(_next[cell])
		var fork := _fork_target(cell)
		if fork != NO_CELL:
			list.append(fork)
	return list


## Segundo caminho do rio, ou NO_CELL. Rio só se divide em terreno baixo, onde a água perde
## força. O braço precisa ficar mais perto de um destino, senão a água estaria subindo: como
## o custo sempre cai, bifurcar nunca cria ciclos, e o braço pode reencontrar o principal
## (formando uma ilha) ou chegar ao mar por outra foz (formando um delta).
func _fork_target(cell: Vector2i) -> Vector2i:
	if _forks.has(cell):
		return _forks[cell]
	var target := NO_CELL
	if _next[cell] != NO_CELL and _world.rand01(cell.x, cell.y, 36) < _fork_density \
			and _world.biome_of(cell) != WorldGen.Biome.MOUNTAIN \
			and _height_at_site(cell) < _world.sea_level + _fork_height:
		var main_way := _direction(cell)
		var best: float = _cost[cell]
		for other in _links(cell):
			if other == _next[cell] or not _can_flow(cell, other):
				continue
			_route(other)
			if not _cost.has(other) or _cost[other] >= best:
				continue
			if _goal_height(_goal[other]) > _goal_height(_goal[cell]):
				continue
			var way := (_node_point(other) - _node_point(cell)).normalized()
			if way.dot(main_way) < FORK_MAX_ALIGNMENT:
				best = _cost[other]
				target = other
	_forks[cell] = target
	return target


## Parcela da vazão que segue por este caminho. A água que entra é a água que sai.
func _share(from: Vector2i, to: Vector2i) -> float:
	var fork := _fork_target(from)
	if fork == NO_CELL:
		return 1.0
	return _fork_share if to == fork else 1.0 - _fork_share


## Desce da nascente até os destinos, ligando cada região às seguintes.
func _walk(cell: Vector2i) -> void:
	if _walked.has(cell):
		return
	_walked[cell] = true
	if not _is_source(cell) or _is_end(cell):
		return
	if _next[cell] == NO_CELL:
		return
	var seen: Dictionary = {}
	var pending: Array[Vector2i] = [cell]
	while not pending.is_empty():
		var current: Vector2i = pending.pop_back()
		if seen.has(current):
			continue
		seen[current] = true
		_river_cells[current] = true
		for step in _outflows(current):
			var sources: Array = _upstream.get_or_add(step, [])
			if not sources.has(current):
				sources.append(current)
			pending.append(step)


## Nível da água na região. Vem da nascente para a foz: nunca passa do chão local nem do
## nível das regiões que drenam para cá. Se o caminho cruza uma crista, o rio cava um cânion
## nela em vez de subir. O piso, que cai junto com o custo até o destino, garante a chegada.
func _water_height(cell: Vector2i) -> float:
	if _node_height.has(cell):
		return _node_height[cell]
	var height: float
	if _is_sea(cell):
		height = _world.sea_level
	elif _is_end(cell):
		height = _lake_data(cell).y
	else:
		height = _height_at_site(cell) - BANK_DROP
		for source: Vector2i in _upstream.get(cell, []):
			var distance := _node_point(source).distance_to(_node_point(cell))
			height = minf(height, _water_height(source) - MIN_SLOPE * distance)
			# Um vale no meio do trecho também limita: a água não pode passar por cima dele.
			height = minf(height, _lowest_ground(source, cell) - BANK_DROP)
		var floor_height: float = _goal_height(_goal[cell]) + FLOOR_STEP * _cost[cell]
		height = maxf(height, floor_height)
	_node_height[cell] = height
	return height


func _goal_height(goal: Vector2i) -> float:
	return _world.sea_level if _is_sea(goal) else float(_lake_data(goal).y)


## Quanto rio já correu até aqui, somando afluentes e descontando o que saiu por bifurcações.
func _discharge(cell: Vector2i) -> float:
	if _discharges.has(cell):
		return _discharges[cell]
	var total := 0.0
	for source: Vector2i in _upstream.get(cell, []):
		var length := _node_point(source).distance_to(_node_point(cell))
		total += (_discharge(source) + length) * _share(source, cell)
	_discharges[cell] = total
	return total


func _width_for(discharge: float) -> float:
	return minf(_width_min + _width_growth * sqrt(discharge / 1000.0), _width_max)


func _direction(cell: Vector2i) -> Vector2:
	return (_node_point(_next[cell]) - _node_point(cell)).normalized()


## Forma do trecho entre duas regiões: a tangente da chegada é a da saída da região seguinte,
## e por isso o afluente encosta no rio principal já na direção dele.
func _edge_shape(cell: Vector2i, after: Vector2i) -> Dictionary:
	var key := Vector4i(cell.x, cell.y, after.x, after.y)
	if _shapes.has(key):
		return _shapes[key]
	_route(after)
	var a := _node_point(cell)
	var b := _node_point(after)
	var length := a.distance_to(b)
	var tangent_a := (b - a).normalized() * length
	var tangent_b := tangent_a
	if _next[after] != NO_CELL:
		tangent_b = _direction(after) * length
	var count := maxi(int(ceil(length / POINT_SPACING)), 2)
	var margin := length * 0.3 + _follow
	var sites := _world.gather_sites(minf(a.x, b.x) - margin, minf(a.y, b.y) - margin,
			maxf(a.x, b.x) + margin, maxf(a.y, b.y) + margin)
	var side := Vector2(-tangent_a.y, tangent_a.x).normalized()
	var base := PackedVector2Array()
	for k in count + 1:
		var t := float(k) / count
		var point := _hermite(a, tangent_a, b, tangent_b, t)
		point += side * _n_meander.get_noise_2d(point.x, point.y) * 2.0 * _meander * sin(PI * t)
		base.append(point)
	var offsets := _valley_offsets(base, side, sites)
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var points := PackedVector2Array()
	var ground := PackedFloat32Array()
	for k in count + 1:
		var point := base[k] + side * offsets[k]
		points.append(point)
		_world.weights_into(point.x, point.y, sites, w, 0)
		ground.append(_world.height_from(point.x, point.y, w, 0))
	var shape := {"points": points, "ground": ground}
	_shapes[key] = shape
	return shape


## Desvio lateral de cada ponto para o caminho correr pelo chão mais baixo do corredor.
## Programação dinâmica sobre faixas paralelas: a soma das alturas é o custo, e mudar de
## faixa custa um pouco, para o rio não ziguezaguear.
func _valley_offsets(base: PackedVector2Array, side: Vector2,
		sites: PackedFloat32Array) -> PackedFloat32Array:
	var count := base.size()
	var offsets := PackedFloat32Array()
	offsets.resize(count)
	if _follow <= 0.0:
		return offsets
	var lanes := VALLEY_LANES * 2 + 1
	var spacing := _follow / VALLEY_LANES
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var totals := PackedFloat32Array()
	totals.resize(lanes)
	var came_from := PackedInt32Array()
	came_from.resize(count * lanes)
	for k in count:
		var window := sin(PI * k / (count - 1))
		var row := PackedFloat32Array()
		row.resize(lanes)
		for j in lanes:
			var point := base[k] + side * (j - VALLEY_LANES) * spacing * window
			_world.weights_into(point.x, point.y, sites, w, 0)
			var best := INF
			var from := j
			for other in range(maxi(j - 1, 0), mini(j + 2, lanes)):
				var cost := totals[other] + absi(j - other) * VALLEY_TURN_COST
				if cost < best:
					best = cost
					from = other
			row[j] = best + _world.height_from(point.x, point.y, w, 0)
			came_from[k * lanes + j] = from
		totals = row
	var lane := VALLEY_LANES
	for k in range(count - 1, -1, -1):
		offsets[k] = (lane - VALLEY_LANES) * spacing * sin(PI * k / (count - 1))
		lane = came_from[k * lanes + lane]
	for pass_index in 3:
		var smooth := offsets.duplicate()
		for k in range(1, count - 1):
			smooth[k] = (offsets[k - 1] + offsets[k] + offsets[k + 1]) / 3.0
		offsets = smooth
	return offsets


func _lowest_ground(cell: Vector2i, after: Vector2i) -> float:
	var lowest := INF
	for height: float in _edge_shape(cell, after).ground:
		lowest = minf(lowest, height)
	return lowest


func _build_edge(cell: Vector2i) -> void:
	if _edges_built.has(cell):
		return
	_edges_built[cell] = true
	if _river_cells.has(cell):
		for after in _outflows(cell):
			_trace(cell, after)


func _trace(cell: Vector2i, after: Vector2i) -> void:
	var shape := _edge_shape(cell, after)
	var points: PackedVector2Array = shape.points
	var ground: PackedFloat32Array = shape.ground
	var count := points.size() - 1
	var levels := _levels(ground, _water_height(cell), _water_height(after))
	var last := count
	if _is_sea(after):
		# Depois da costa o rio já é mar: corta o resto do trecho.
		for k in count + 1:
			if ground[k] < _world.sea_level - 1.5:
				last = maxi(k, 1)
				break
	var width_a := _width_for(_discharge(cell) * _share(cell, after))
	var width_b := maxf(_width_for(_discharge(after)), width_a)
	_polylines.append(points.slice(0, last + 1))
	for k in last:
		var w0 := lerpf(width_a, width_b, float(k) / count)
		var w1 := lerpf(width_a, width_b, float(k + 1) / count)
		if _falls_on and levels[k] - levels[k + 1] >= _fall_height:
			# O rio corre plano até a borda e despenca no finzinho do trecho.
			var run := (levels[k] - levels[k + 1]) * FALL_RUN
			var at := 1.0 - clampf(run / points[k].distance_to(points[k + 1]), 0.1, 0.9)
			var lip := points[k].lerp(points[k + 1], at)
			var w_lip := lerpf(w0, w1, at)
			_add_segment(points[k], levels[k], w0, lip, levels[k], w_lip, cell)
			_add_segment(lip, levels[k], w_lip, points[k + 1], levels[k + 1], w1, cell)
			_add_fall(points[k + 1], (points[k + 1] - points[k]).normalized(), levels[k],
					levels[k + 1], w1, _calm_run(points, levels, k + 1, last))
		else:
			_add_segment(points[k], levels[k], w0, points[k + 1], levels[k + 1], w1, cell)


func _hermite(a: Vector2, tangent_a: Vector2, b: Vector2, tangent_b: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return a * (2.0 * t3 - 3.0 * t2 + 1.0) + tangent_a * (t3 - 2.0 * t2 + t) \
			+ b * (3.0 * t2 - 2.0 * t3) + tangent_b * (t3 - t2)


## Perfil da água no trecho, calculado da foz para a nascente para ficar sempre abaixo do
## chão: o rio cava, nunca corre em cima de um dique. Em terreno suave ele desce em rampa,
## limitado ao declive máximo. Se o chão sobe mais rápido que isso, ao juntar a altura
## mínima o nível salta de uma vez, e esse salto é a queda. Numa encosta longa isso se
## repete e forma uma escadaria de cachoeiras.
func _levels(ground: PackedFloat32Array, start: float, end: float) -> PackedFloat32Array:
	# Depois de passar por um vale a água não volta a subir: a crista seguinte vira cânion.
	var lowest := ground.duplicate()
	for k in range(1, lowest.size()):
		lowest[k] = minf(lowest[k], lowest[k - 1])
	var levels := PackedFloat32Array()
	levels.resize(ground.size())
	var current := end
	for k in range(ground.size() - 1, -1, -1):
		var target := clampf(lowest[k] - BANK_DROP, current, start)
		if not _falls_on or target - current >= _fall_height:
			current = target
		else:
			current = minf(target, current + _max_drop)
		levels[k] = current
	levels[0] = start
	return levels


func _plan_at(coord: Vector2i) -> ChunkPlan:
	var found: ChunkPlan = _plans.get(coord)
	if found == null:
		found = ChunkPlan.new(coord)
		_plans[coord] = found
	return found


func _add_segment(a: Vector2, ya: float, wa: float, b: Vector2, yb: float, wb: float,
		cell: Vector2i) -> void:
	var middle := (a + b) * 0.5
	var owner := _plan_at(_world.chunk_of(middle.x, middle.y))
	owner.segments.append_array(PackedFloat32Array([a.x, a.y, ya, wa, b.x, b.y, yb, wb]))
	var from := _world.chunk_of(a.x, a.y)
	var to := _world.chunk_of(b.x, b.y)
	if from == to:
		return
	# Os dois lados da borda guardam a mesma porta: quem sai de um entra no outro.
	var port := {
		"from": from, "to": to, "point": (a + b) * 0.5, "y": (ya + yb) * 0.5,
		"width": (wa + wb) * 0.5, "goal": _goal_name(cell),
		"distance": _distance_to_goal(cell),
	}
	_plan_at(from).ports.append(port)
	_plan_at(to).ports.append(port)


## Distância que o rio corre quase plano depois do ponto: é o espaço que um lago tem.
func _calm_run(points: PackedVector2Array, levels: PackedFloat32Array, from: int, last: int) -> float:
	var run := 0.0
	var k := from
	while k < last and levels[from] - levels[k + 1] <= LAKE_MAX_DROP:
		run += points[k].distance_to(points[k + 1])
		k += 1
	return run


func _add_fall(foot: Vector2, direction: Vector2, top: float, bottom: float, width: float,
		calm_run: float) -> void:
	var lake := _plunge_lake(foot, direction, bottom, width, calm_run)
	var fall := {
		"x": foot.x, "z": foot.y, "top": top, "bottom": bottom, "width": width,
		"lake_radius": lake.get("radius", 0.0),
	}
	if not lake.is_empty():
		_register_lake(lake)
	_falls.append(fall)
	_plan_at(_world.chunk_of(foot.x, foot.y)).falls.append(fall)


## Cachoeira conhecida mais perto do ponto, ou null.
func nearest_fall(point: Vector2) -> Variant:
	_mutex.lock()
	var best: Variant = null
	var best_distance := INF
	for fall in _falls:
		var distance := point.distance_squared_to(Vector2(fall.x, fall.z))
		if distance < best_distance:
			best_distance = distance
			best = fall
	_mutex.unlock()
	return best


func _goal_name(cell: Vector2i) -> String:
	return "mar" if _is_sea(_goal[cell]) else "lago"


func _distance_to_goal(cell: Vector2i) -> float:
	return _node_point(cell).distance_to(_node_point(_goal[cell]))


func _lake_data(cell: Vector2i) -> Dictionary:
	if _lakes.has(cell):
		return _lakes[cell]
	var center := _node_point(cell)
	var radius := _lake_radius * (0.75 + _world.rand01(cell.x, cell.y, 35) * 0.5)
	# O espelho d'água fica abaixo do ponto mais baixo da margem, senão o lago transborda.
	var rim := INF
	for k in 8:
		var point := center + Vector2.from_angle(TAU * k / 8.0) * radius * 1.4
		rim = minf(rim, _world.base_height(point.x, point.y))
	# Lago de bacia fica no fundo: acima disso a água estaria pendurada na encosta.
	var surface := rim - 0.8
	if not _is_scattered_lake(cell):
		surface = minf(surface, _height_at_site(cell) + BASIN_LAKE_FILL)
	var lake := {
		"x": center.x, "z": center.y, "radius": radius,
		"y": maxf(surface, _world.sea_level + 0.5),
	}
	_lakes[cell] = lake
	return lake


func _build_lake(cell: Vector2i) -> void:
	if _lakes_built.has(cell):
		return
	_lakes_built[cell] = true
	# Bacia sem rio chegando é só um vale seco.
	if _is_scattered_lake(cell) or (_river_cells.has(cell) and _is_end(cell)):
		_register_lake(_lake_data(cell))


## Avisa todo chunk que o lago toca, para ele aparecer inteiro mesmo cruzando bordas.
func _register_lake(lake: Dictionary) -> void:
	var reach: float = lake.radius * 2.0
	var from := _world.chunk_of(lake.x - reach, lake.z - reach)
	var to := _world.chunk_of(lake.x + reach, lake.z + reach)
	for cz in range(from.y, to.y + 1):
		for cx in range(from.x, to.x + 1):
			_plan_at(Vector2i(cx, cz)).lakes.append(lake)


## Lago no pé da queda. O tamanho desejado vem da largura do rio, e encolhe até caber no
## terreno disponível. Numa ponta de montanha ou encosta não cabe nem o menor: sem lago.
## O lago também termina antes da próxima queda, senão ela cairia dentro dele.
func _plunge_lake(foot: Vector2, direction: Vector2, level: float, width: float,
		calm_run: float) -> Dictionary:
	if not _fall_lakes_on or level <= _world.sea_level + 0.5:
		return {}
	var radius := minf(width * _fall_lake_scale + FALL_LAKE_MIN_RADIUS, calm_run / 1.8)
	var smallest := maxf(width * 0.8, FALL_LAKE_MIN_RADIUS)
	while radius >= smallest:
		# O centro fica à frente do pé, para o lago não comer o paredão da queda.
		var center := foot + direction * radius * 0.8
		if _flat_share(center, radius, level) >= FALL_LAKE_FLAT_SHARE:
			return {"x": center.x, "z": center.y, "radius": radius, "y": level}
		radius *= 0.75
	return {}


## Parcela do disco cujo chão está perto do nível da água, ou seja, serve de lago.
func _flat_share(center: Vector2, radius: float, level: float) -> float:
	var ground := level + BANK_DROP
	var sites := _world.gather_sites(center.x - radius, center.y - radius,
			center.x + radius, center.y + radius)
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var usable := 0
	var total := 0
	for ring: float in [0.5, 1.0]:
		for k in 8:
			var point := center + Vector2.from_angle(TAU * k / 8.0) * radius * ring
			_world.weights_into(point.x, point.y, sites, w, 0)
			total += 1
			if absf(_world.height_from(point.x, point.y, w, 0) - ground) <= _fall_lake_flat:
				usable += 1
	return float(usable) / total


func polylines_snapshot() -> Array[PackedVector2Array]:
	_mutex.lock()
	var copy := _polylines.duplicate()
	_mutex.unlock()
	return copy


func draw_on_map(image: Image, center: Vector2, half: float, units_per_pixel: float) -> void:
	var size := image.get_width()
	var color := Color(0.25, 0.75, 1.0)
	for line in polylines_snapshot():
		for point in line:
			var px := int((point.x - center.x + half) / units_per_pixel)
			var py := int((point.y - center.y + half) / units_per_pixel)
			if px >= 0 and py >= 0 and px < size and py < size:
				image.set_pixel(px, py, color)
