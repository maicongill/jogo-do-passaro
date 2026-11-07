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
## Força das tangentes nas regiões: abaixo de 1 a curva não passa do ponto antes de voltar.
const TANGENT_SCALE := 0.8
const BASE_CURVE_PASSES := 12
const CURVE_PASSES_PER_WIDTH := 3.0
const FALL_HEIGHT_PER_WIDTH := 0.25
const MANNING_ROUGHNESS := 0.035
const MIN_CHANNEL_SLOPE := 0.001
const MIN_CHANNEL_DEPTH := 0.6
## Quanto cada passo do rio reduz, no mínimo, o custo até o destino.
const MIN_COURSE_STEP := 0.8
const COST_STEP := 0.001
## Desnível entre regiões que vale a nota máxima no peso do declive.
const DESCENT_SCALE := 30.0
## Declive a partir do qual o rio quase não faz mais meandros.
const MEANDER_SLOPE := 0.05
const MIN_BRANCH_SHARE := 0.15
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
const FLOOR_STEP := 0.01
## Avanço da água na queda por unidade de altura: quanto mais alta, mais longe do pé
## fica a borda, e a parede de água acompanha o penhasco em vez de ficar no ar.
const FALL_RUN := 0.25
const BANK_DROP := 1.2
const NO_CELL := Vector2i(2147483647, 2147483647)
## Quantas regiões em volta do chunk têm os trechos de rio prontos.
const EDGE_WINDOW := 3

## Do melhor para o pior destino que uma região consegue alcançar.
enum Target { MOUTHS, ANY_SEA, BASINS }

## O que um chunk sabe sobre si, e o que os vizinhos podem perguntar a ele.
class ChunkPlan:
	var coord: Vector2i
	## Trechos: (x0, z0, y0, largura0, x1, z1, y1, largura1) em sequência.
	var segments := PackedFloat32Array()
	## Profundidade do canal nas duas pontas de cada trecho.
	var depths := PackedFloat32Array()
	## A qual trecho entre regiões cada pedaço pertence, para reconhecer rios diferentes.
	var edges := PackedInt32Array()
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
var _max_slope: float
var _fall_height: float
var _fall_lakes_on: bool
var _fall_lake_scale: float
var _fall_lake_flat: float
var _follow: float
var _erosion: float
var _fork_density: float
var _fork_gap: float
var _fork_height: float
var _min_length: float
var _mouth_density: float
var _weight_descent: float
var _weight_length: float
var _weight_valley: float
var _weight_chance: float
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
var _tangents: Dictionary = {}
var _edge_id := 0
var _depths: Dictionary = {}
var _fork_shares: Dictionary = {}
var _measured: Dictionary = {}
var _link_costs: Dictionary = {}
var _potential: Dictionary = {}
var _dead_ends: Dictionary = {}
var _rugged: Dictionary = {}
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
	_max_slope = float(p.river_slope)
	_fall_height = float(p.fall_height)
	_fall_lakes_on = bool(p.fall_lakes_on)
	_fall_lake_scale = float(p.fall_lake_scale)
	_fall_lake_flat = float(p.fall_lake_flat)
	_follow = float(p.river_follow)
	_erosion = lerpf(MIN_EROSION, MAX_EROSION, float(p.river_impact) / 1.5)
	_fork_density = float(p.river_fork)
	_fork_gap = float(p.river_fork_gap)
	_fork_height = float(p.river_fork_height)
	_min_length = float(p.river_min_length)
	_mouth_density = float(p.river_mouths)
	_weight_descent = float(p.weight_descent)
	_weight_length = float(p.weight_length)
	_weight_valley = float(p.weight_valley)
	_weight_chance = float(p.weight_chance)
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
	# Cada passo reduz o custo em pelo menos MIN_COURSE_STEP, o que limita o comprimento do
	# rio. Toda nascente que chega aqui está nesta janela, então a largura é exata, seja
	# qual for a ordem em que os chunks foram pedidos.
	var window := int(ceil(_reach / MIN_COURSE_STEP)) + EDGE_WINDOW + 2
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
	if _is_rugged(from) or _is_rugged(to):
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
	return _goal.get(cell, NO_CELL) == cell or _dead_ends.has(cell)


## Rio só nasce em montanha, e a prioridade é de quem tem um caminho longo pela frente:
## nascentes perto do destino são descartadas ou ficam mais raras.
func _is_source(cell: Vector2i) -> bool:
	var roll := _world.rand01(cell.x, cell.y, 32)
	if roll >= _density or _world.biome_of(cell) != WorldGen.Biome.MOUNTAIN:
		return false
	_measure(cell)
	if not _cost.has(cell) or _cost[cell] < _min_length:
		return false
	var distance := clampf(float(_cost[cell]) * 2.0 / _reach, 0.0, 1.0)
	return roll < _density * lerpf(1.0, distance, clampf(_weight_length * 0.5, 0.0, 1.0))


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


## Só perto de montanha o relevo muda o bastante para valer procurar o ponto mais baixo.
func _is_rugged(cell: Vector2i) -> bool:
	if _rugged.has(cell):
		return _rugged[cell]
	var rugged := _world.biome_of(cell) == WorldGen.Biome.MOUNTAIN
	for offset in WorldGen.NEIGHBORS:
		rugged = rugged or _world.biome_of(cell + offset) == WorldGen.Biome.MOUNTAIN
	_rugged[cell] = rugged
	return rugged


## Por onde o rio passa nesta região: o ponto mais baixo em volta do ponto sorteado.
## A água escorre para o fundo do vale, então é lá que o caminho tem que estar.
func _node_point(cell: Vector2i) -> Vector2:
	if _points.has(cell):
		return _points[cell]
	var best := _world.site(cell)
	var lowest := _raw_height(cell)
	if _follow > 0.0 and _is_rugged(cell) and not _is_sea(cell) and not _is_scattered_lake(cell):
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


## Custo de ir de uma região a outra, ou -1 se a água não passa por ali.
func _link_cost(from: Vector2i, to: Vector2i) -> float:
	var key := Vector4i(from.x, from.y, to.x, to.y)
	if _link_costs.has(key):
		return _link_costs[key]
	var cost := -1.0
	if _can_flow(from, to):
		var length := Vector2(to - from).length()
		var climb := maxf(_crest(from, to) - _height_at_site(from), 0.0)
		var wander := _world.rand01(from.x * 3 + to.x, from.y * 3 + to.y, 34) * 0.25
		cost = length * (1.0 + climb * _uphill) + wander
	_link_costs[key] = cost
	return cost


## Custo até o destino mais próximo. Quem está no litoral não vira foz automaticamente: só
## alguns pontos da costa recebem rio, e por isso a água corre longe antes de chegar ao mar.
## Sem foz ao alcance vale qualquer mar ou lago solto; sem isso, a bacia fechada mais próxima.
## Esse custo não é a rota do rio: é a garantia de que ele chega. Como todo passo do rio
## reduz o potencial, ele nunca anda em círculos.
func _measure(start: Vector2i) -> void:
	if _measured.has(start):
		return
	_measured[start] = true
	if _is_sea(start) or _is_scattered_lake(start):
		_set_cost(start, 0.0, start, Target.MOUTHS)
	else:
		_search(start)


func _set_cost(cell: Vector2i, cost: float, goal: Vector2i, target: int) -> void:
	_cost[cell] = snappedf(cost, COST_STEP)
	_goal[cell] = goal
	# Quem só alcança um destino pior fica sempre "acima" de quem alcança um melhor. Assim
	# o potencial cai a cada passo mesmo quando o rio muda de um tipo de destino para outro.
	_potential[cell] = _cost[cell] + target * (_reach + 1.0)


## Ponto do litoral onde um rio pode desaguar.
func _is_mouth(cell: Vector2i) -> bool:
	if not _is_sea(cell) or _world.rand01(cell.x, cell.y, 38) >= _mouth_density:
		return false
	for offset in WorldGen.NEIGHBORS:
		if not _is_sea(cell + offset):
			return true
	return false


## Dijkstra limitado pelo alcance, o que mantém o resultado igual seja qual for a região que
## perguntou primeiro. Procura uma foz e guarda no caminho o mar e a bacia mais próximos,
## para o caso de não haver foz ao alcance.
func _search(start: Vector2i) -> void:
	var best: Dictionary = {start: 0.0}
	var previous: Dictionary = {}
	var open := _Heap.new()
	open.push(0.0, start)
	var near_sea := NO_CELL
	var near_basin := NO_CELL
	while not open.is_empty():
		var cost: float = open.top_cost()
		var current: Vector2i = open.pop()
		if cost > float(best[current]):
			continue
		if _is_mouth(current):
			_set_cost(start, cost, current, Target.MOUTHS)
			# Quem está no melhor caminho já tem a resposta, e a busca não se repete.
			var step: Vector2i = previous[current]
			while step != start:
				if not _measured.has(step):
					_measured[step] = true
					_set_cost(step, cost - float(best[step]), current, Target.MOUTHS)
				step = previous[step]
			return
		if _is_sea(current) or _is_scattered_lake(current):
			if near_sea == NO_CELL:
				near_sea = current
			continue
		if near_basin == NO_CELL and _is_basin(current):
			near_basin = current
		for other in _links(current):
			var link := _link_cost(current, other)
			if link < 0.0:
				continue
			var total := cost + link
			if total <= _reach and total < float(best.get(other, INF)):
				best[other] = total
				previous[other] = current
				open.push(total, other)
	if near_sea != NO_CELL:
		_set_cost(start, best[near_sea], near_sea, Target.ANY_SEA)
	elif near_basin != NO_CELL:
		_set_cost(start, best[near_basin], near_basin, Target.BASINS)


## Fila de prioridade da busca: o menor custo sai primeiro.
class _Heap:
	var _costs := PackedFloat32Array()
	var _cells: Array[Vector2i] = []

	func is_empty() -> bool:
		return _cells.is_empty()

	func top_cost() -> float:
		return _costs[0]

	func push(cost: float, cell: Vector2i) -> void:
		_costs.append(cost)
		_cells.append(cell)
		var k := _cells.size() - 1
		while k > 0:
			var parent := (k - 1) / 2
			if _costs[parent] <= _costs[k]:
				break
			_swap(k, parent)
			k = parent

	func pop() -> Vector2i:
		var top := _cells[0]
		var last := _cells.size() - 1
		_swap(0, last)
		_cells.resize(last)
		_costs.resize(last)
		var k := 0
		while true:
			var smallest := k
			for child in [k * 2 + 1, k * 2 + 2]:
				if child < last and _costs[child] < _costs[smallest]:
					smallest = child
			if smallest == k:
				return top
			_swap(k, smallest)
			k = smallest
		return top

	func _swap(a: int, b: int) -> void:
		var cost := _costs[a]
		_costs[a] = _costs[b]
		_costs[b] = cost
		var cell := _cells[a]
		_cells[a] = _cells[b]
		_cells[b] = cell


## Escolhe o curso: dá uma nota a cada saída possível e segue a melhor. A segunda melhor,
## se chegar perto da primeira, vira um ramo que leva parte da água.
func _route(start: Vector2i) -> void:
	if _next.has(start):
		return
	_next[start] = NO_CELL
	_measure(start)
	if not _cost.has(start) or _goal[start] == start:
		return
	var options: Array[Dictionary] = []
	for other in _links(start):
		var score := _course_score(start, other)
		if score > -INF:
			options.append({"cell": other, "score": score})
	if options.is_empty():
		_dead_ends[start] = true
		return
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	_next[start] = options[0].cell
	_choose_branch(start, options)


## Nota de uma saída, somando os pesos do menu. -INF quer dizer que a água não vai por ali.
func _course_score(from: Vector2i, to: Vector2i) -> float:
	if not _can_flow(from, to):
		return -INF
	_measure(to)
	var left: float = _potential[from]
	if not _cost.has(to) or _potential[to] > left - MIN_COURSE_STEP:
		return -INF
	# Só entra no mar por uma foz, a não ser que ela seja o destino final desta região.
	if _is_sea(to) and to != _goal[from] and not _is_mouth(to):
		return -INF
	if _is_scattered_lake(to) and to != _goal[from]:
		return -INF
	if _goal_height(_goal[to]) > _goal_height(_goal[from]):
		return -INF
	var height := _height_at_site(from)
	var descent := clampf((height - _height_at_site(to)) / DESCENT_SCALE, -1.0, 1.0)
	var ridge := clampf((_crest(from, to) - height) / _erosion, 0.0, 1.0)
	# Quanto menos a saída aproxima o rio do destino, mais longo ele fica.
	var length: float = _potential[to] / left
	var chance := _world.rand01(from.x * 5 + to.x, from.y * 5 + to.y, 37)
	return _weight_descent * descent + _weight_length * length - _weight_valley * ridge \
			+ _weight_chance * chance


## Rio só se ramifica em terreno baixo, onde a água perde força. O braço pode reencontrar o
## principal (formando uma ilha) ou chegar ao destino por outra foz (formando um delta).
func _choose_branch(cell: Vector2i, options: Array[Dictionary]) -> void:
	if _world.rand01(cell.x, cell.y, 36) >= _fork_density \
			or _height_at_site(cell) >= _world.sea_level + _fork_height:
		return
	var main_way := _direction(cell)
	for k in range(1, options.size()):
		var gap: float = options[0].score - options[k].score
		if gap > _fork_gap:
			return
		var way := (_node_point(options[k].cell) - _node_point(cell)).normalized()
		if way.dot(main_way) < FORK_MAX_ALIGNMENT:
			# A água se divide na proporção das notas.
			var weight := exp(-gap * 2.0)
			_forks[cell] = options[k].cell
			_fork_shares[cell] = clampf(weight / (1.0 + weight), MIN_BRANCH_SHARE, 0.5)
			return


## Para onde a água sai desta região: o caminho principal e, se houver, o ramo.
func _outflows(cell: Vector2i) -> Array[Vector2i]:
	_route(cell)
	var list: Array[Vector2i] = []
	if _next[cell] != NO_CELL:
		list.append(_next[cell])
		if _forks.has(cell):
			list.append(_forks[cell])
	return list


func _fork_target(cell: Vector2i) -> Vector2i:
	_route(cell)
	return _forks.get(cell, NO_CELL)


## Parcela da vazão que segue por este caminho. A água que entra é a água que sai.
func _share(from: Vector2i, to: Vector2i) -> float:
	var fork := _fork_target(from)
	if fork == NO_CELL:
		return 1.0
	var share: float = _fork_shares[from]
	return share if to == fork else 1.0 - share


## Desce da nascente até os destinos, ligando cada região às seguintes.
func _walk(cell: Vector2i) -> void:
	if _walked.has(cell):
		return
	_walked[cell] = true
	if not _is_source(cell) or _is_end(cell):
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
		# Quem chega mais baixo que o lago não sobe: o rio termina na margem.
		for source: Vector2i in _upstream.get(cell, []):
			height = minf(height, _water_height(source))
	else:
		height = _height_at_site(cell) - BANK_DROP
		for source: Vector2i in _upstream.get(cell, []):
			var distance := _node_point(source).distance_to(_node_point(cell))
			height = minf(height, _water_height(source) - MIN_SLOPE * distance)
			# Um vale no meio do trecho também limita: a água não pode passar por cima dele.
			height = minf(height, _lowest_ground(source, cell) - BANK_DROP)
		var floor_height: float = _goal_height(_goal[cell]) + FLOOR_STEP * _potential[cell]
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


## Direção do rio ao passar pela região: a média entre chegar e sair, pelo curso principal.
## Quem chega e quem sai usa a mesma direção, então não sobra quina na junção dos trechos.
func _node_tangent(cell: Vector2i) -> Vector2:
	if _tangents.has(cell):
		return _tangents[cell]
	var tangent := Vector2.ZERO
	if _next[cell] != NO_CELL:
		tangent = _direction(cell)
	var strongest := -1.0
	var main_source := NO_CELL
	for source: Vector2i in _upstream.get(cell, []):
		if _discharge(source) > strongest:
			strongest = _discharge(source)
			main_source = source
	if main_source != NO_CELL:
		var arriving := (_node_point(cell) - _node_point(main_source)).normalized()
		var mean := tangent + arriving
		tangent = arriving if tangent == Vector2.ZERO else mean
		# Em retorno quase total a média some: vale a direção de saída.
		if tangent.length_squared() < 0.01:
			tangent = _direction(cell)
	tangent = tangent.normalized()
	_tangents[cell] = tangent
	return tangent


## Forma do trecho entre duas regiões. O meandro e a busca pelo vale são desvios laterais de
## uma curva suave entre as regiões, e somem nas pontas sem deixar quina.
func _edge_shape(cell: Vector2i, after: Vector2i) -> Dictionary:
	var key := Vector4i(cell.x, cell.y, after.x, after.y)
	if _shapes.has(key):
		return _shapes[key]
	_route(after)
	var a := _node_point(cell)
	var b := _node_point(after)
	var length := a.distance_to(b)
	var straight := (b - a).normalized()
	var tangent_a := _node_tangent(cell) if after == _next[cell] else straight
	var tangent_b := _node_tangent(after) if _next[after] != NO_CELL else straight
	# Tangente contra a direção do trecho faria um gancho: quanto mais contra, mais fraca.
	tangent_a *= length * TANGENT_SCALE * clampf(tangent_a.dot(straight), 0.1, 1.0)
	tangent_b *= length * TANGENT_SCALE * clampf(tangent_b.dot(straight), 0.1, 1.0)
	var count := maxi(int(ceil(length / POINT_SPACING)), 2)
	var margin := length * 0.3 + _follow
	var sites := _world.gather_sites(minf(a.x, b.x) - margin, minf(a.y, b.y) - margin,
			maxf(a.x, b.x) + margin, maxf(a.y, b.y) + margin)
	var curve := PackedVector2Array()
	for k in count + 1:
		curve.append(_hermite(a, tangent_a, b, tangent_b, float(k) / count))
	var sides := PackedVector2Array()
	var window := PackedFloat32Array()
	for k in count + 1:
		var along := curve[mini(k + 1, count)] - curve[maxi(k - 1, 0)]
		sides.append(Vector2(-along.y, along.x).normalized())
		var edge := sin(PI * k / count)
		window.append(edge * edge)
	# Água rápida corre reta; em terreno plano ela perde força e faz meandros.
	var slope := absf(_height_at_site(cell) - _height_at_site(after)) / maxf(length, 1.0)
	var meander := _meander * (1.0 - clampf(slope / MEANDER_SLOPE, 0.0, 0.9))
	var lateral := PackedFloat32Array()
	var base := PackedVector2Array()
	for k in count + 1:
		var point := curve[k]
		lateral.append(_n_meander.get_noise_2d(point.x, point.y) * 2.0 * meander)
		base.append(point + sides[k] * lateral[k] * window[k])
	var offsets := _valley_offsets(base, sides, window, sites)
	for k in count + 1:
		lateral[k] = lateral[k] * window[k] + offsets[k]
	lateral = _relax_curves(lateral, _width_for(_discharge(after)))
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var points := PackedVector2Array()
	var ground := PackedFloat32Array()
	for k in count + 1:
		var point := curve[k] + sides[k] * lateral[k]
		points.append(point)
		_world.weights_into(point.x, point.y, sites, w, 0)
		ground.append(_world.height_from(point.x, point.y, w, 0))
	var shape := {"points": points, "ground": ground}
	_shapes[key] = shape
	return shape


## Abre as curvas conforme a largura: se o raio for menor que a metade do rio, a margem de
## dentro forma um bico. Rio largo faz curvas amplas, riacho pode fazer curvas fechadas.
func _relax_curves(lateral: PackedFloat32Array, width: float) -> PackedFloat32Array:
	var count := lateral.size()
	var smooth := lateral
	for pass_index in BASE_CURVE_PASSES + int(width * CURVE_PASSES_PER_WIDTH):
		var next := smooth.duplicate()
		for k in range(1, count - 1):
			next[k] = (smooth[k - 1] + smooth[k] * 2.0 + smooth[k + 1]) * 0.25
		smooth = next
	return smooth


## Desvio lateral de cada ponto para o caminho correr pelo chão mais baixo do corredor.
## Programação dinâmica sobre faixas paralelas: a soma das alturas é o custo, e mudar de
## faixa custa um pouco, para o rio não ziguezaguear.
func _valley_offsets(base: PackedVector2Array, sides: PackedVector2Array,
		window: PackedFloat32Array, sites: PackedFloat32Array) -> PackedFloat32Array:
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
		var row := PackedFloat32Array()
		row.resize(lanes)
		for j in lanes:
			var point := base[k] + sides[k] * (j - VALLEY_LANES) * spacing * window[k]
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
		offsets[k] = (lane - VALLEY_LANES) * spacing * window[k]
		lane = came_from[k * lanes + lane]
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
	_edge_id += 1
	var shape := _edge_shape(cell, after)
	var points: PackedVector2Array = shape.points
	var ground: PackedFloat32Array = shape.ground
	var count := points.size() - 1
	var width_a := _width_for(_discharge(cell) * _share(cell, after))
	var width_b := maxf(_width_for(_discharge(after)), width_a)
	# Um degrau pequeno some num rio largo: lá ele vira corredeira, não queda.
	var fall_height := _fall_height + width_a * FALL_HEIGHT_PER_WIDTH
	var levels := _levels(points, ground, _water_height(cell), _water_height(after), fall_height)
	var last := count
	if _is_sea(after):
		# Depois da costa o rio já é mar: corta o resto do trecho.
		for k in count + 1:
			if ground[k] < _world.sea_level - 1.5:
				last = maxi(k, 1)
				break
	var depth_a := _node_depth(cell)
	var depth_b := _node_depth(after)
	_polylines.append(points.slice(0, last + 1))
	for k in last:
		var w0 := lerpf(width_a, width_b, float(k) / count)
		var w1 := lerpf(width_a, width_b, float(k + 1) / count)
		var d0 := lerpf(depth_a, depth_b, float(k) / count)
		var d1 := lerpf(depth_a, depth_b, float(k + 1) / count)
		if _falls_on and levels[k] - levels[k + 1] >= fall_height:
			# O rio corre plano até a borda e despenca no finzinho do trecho.
			var run := (levels[k] - levels[k + 1]) * FALL_RUN
			var at := 1.0 - clampf(run / points[k].distance_to(points[k + 1]), 0.1, 0.9)
			var lip := points[k].lerp(points[k + 1], at)
			var w_lip := lerpf(w0, w1, at)
			var d_lip := lerpf(d0, d1, at)
			_add_segment(points[k], levels[k], w0, d0, lip, levels[k], w_lip, d_lip, cell)
			_add_segment(lip, levels[k], w_lip, d_lip, points[k + 1], levels[k + 1], w1, d1, cell)
			_add_fall(points[k + 1], (points[k + 1] - points[k]).normalized(), levels[k],
					levels[k + 1], w1, _calm_run(points, levels, k + 1, last))
		else:
			_add_segment(points[k], levels[k], w0, d0, points[k + 1], levels[k + 1], w1, d1, cell)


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
func _levels(points: PackedVector2Array, ground: PackedFloat32Array, start: float, end: float,
		fall_height: float) -> PackedFloat32Array:
	# Depois de passar por um vale a água não volta a subir: a crista seguinte vira cânion.
	var lowest := ground.duplicate()
	for k in range(1, lowest.size()):
		lowest[k] = minf(lowest[k], lowest[k - 1])
	var last := ground.size() - 1
	var levels := PackedFloat32Array()
	levels.resize(ground.size())
	var current := end
	for k in range(last, -1, -1):
		var target := clampf(lowest[k] - BANK_DROP, current, start)
		if not _falls_on or target - current >= fall_height:
			current = target
		else:
			var run := points[k].distance_to(points[mini(k + 1, last)])
			current = minf(target, current + _max_slope * run)
		levels[k] = current
	levels[0] = start
	if _falls_on:
		# O nível da região pode estar acima do chão logo depois dela. Sem virar queda, esse
		# desnível desce em rampa, senão aparece como um corte reto na água.
		for k in range(1, last):
			var limit := _max_slope * points[k - 1].distance_to(points[k])
			var drop := levels[k - 1] - levels[k]
			if drop > limit and drop < fall_height:
				levels[k] = levels[k - 1] - limit
	return levels


func _plan_at(coord: Vector2i) -> ChunkPlan:
	var found: ChunkPlan = _plans.get(coord)
	if found == null:
		found = ChunkPlan.new(coord)
		_plans[coord] = found
	return found


## Profundidade do canal pela equação de Manning, que relaciona vazão, declive e atrito. A
## vazão vem da largura (Q cresce com o quadrado dela). Declive forte acelera a água, que passa
## rasa; em terreno plano a mesma água corre devagar e precisa de um leito mais fundo. O declive
## é o do trecho inteiro, e o valor é por região: a cor da água depende da profundidade, e
## calcular a cada ponto faria a cor saltar de um pedaço do rio para o outro.
func _node_depth(cell: Vector2i) -> float:
	if _depths.has(cell):
		return _depths[cell]
	var slope := MIN_CHANNEL_SLOPE
	if _next[cell] != NO_CELL:
		var length := _node_point(cell).distance_to(_node_point(_next[cell]))
		slope = (_water_height(cell) - _water_height(_next[cell])) / maxf(length, 1.0)
	var width := _width_for(_discharge(cell))
	var discharge := width * width * 0.25
	var clamped := clampf(slope, MIN_CHANNEL_SLOPE, 0.3)
	var depth := pow(discharge * MANNING_ROUGHNESS / (width * sqrt(clamped)), 0.6)
	depth = maxf(depth, MIN_CHANNEL_DEPTH)
	_depths[cell] = depth
	return depth


func _add_segment(a: Vector2, ya: float, wa: float, da: float, b: Vector2, yb: float, wb: float,
		db: float, cell: Vector2i) -> void:
	var middle := (a + b) * 0.5
	var owner := _plan_at(_world.chunk_of(middle.x, middle.y))
	owner.segments.append_array(PackedFloat32Array([a.x, a.y, ya, wa, b.x, b.y, yb, wb]))
	owner.depths.append_array(PackedFloat32Array([da, db]))
	owner.edges.append(_edge_id)
	var from := _world.chunk_of(a.x, a.y)
	var to := _world.chunk_of(b.x, b.y)
	if from == to:
		return
	# Os dois lados da borda guardam a mesma porta: quem sai de um entra no outro.
	var port := {
		"from": from, "to": to, "point": (a + b) * 0.5, "y": (ya + yb) * 0.5,
		"width": (wa + wb) * 0.5, "goal": _goal_name(cell),
		"distance": _length_left(cell),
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
	var current := cell
	while _next[current] != NO_CELL:
		current = _next[current]
		_route(current)
	return "mar" if _is_sea(current) else "lago"


## Quanto rio falta pelo curso principal.
func _length_left(cell: Vector2i) -> float:
	var total := 0.0
	var current := cell
	while _next[current] != NO_CELL:
		var after: Vector2i = _next[current]
		_route(after)
		total += _node_point(current).distance_to(_node_point(after))
		current = after
	return total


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
