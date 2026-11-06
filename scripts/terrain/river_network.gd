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
var _width_flow: float
var _meander: float
var _lake_density: float
var _lake_radius: float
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
## Quantas nascentes passam por cada região.
var _flow: Dictionary = {}
var _polylines: Array[PackedVector2Array] = []


func _init(world: WorldGen) -> void:
	_world = world
	var p := world.p
	_density = float(p.river_density)
	_reach = float(p.river_reach)
	_uphill = float(p.river_uphill)
	_width_min = float(p.river_width_min)
	_width_max = float(p.river_width_max)
	_width_flow = float(p.river_width_flow)
	_meander = float(p.river_meander)
	_lake_density = float(p.lake_density)
	_lake_radius = float(p.lake_radius)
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
	var cell := _world.cell_of((coord.x + 0.5) * size, (coord.y + 0.5) * size)
	if _ready_cells.has(cell):
		return
	_ready_cells[cell] = true
	# Todo rio que toca esta área nasce a no máximo `reach` regiões dela, então a contagem
	# de afluentes aqui é exata, seja qual for a ordem em que os chunks foram pedidos.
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


func _is_lake(cell: Vector2i) -> bool:
	if _world.rand01(cell.x, cell.y, 31) >= _lake_density:
		return false
	var biome := _world.biome_of(cell)
	if biome == WorldGen.Biome.SEA or biome == WorldGen.Biome.MOUNTAIN:
		return false
	for offset in WorldGen.NEIGHBORS:
		if _is_sea(cell + offset):
			return false
	return true


func _is_goal(cell: Vector2i) -> bool:
	return _is_sea(cell) or _is_lake(cell)


func _is_source(cell: Vector2i) -> bool:
	var roll := _world.rand01(cell.x, cell.y, 32)
	if roll >= _density:
		return false
	match _world.biome_of(cell):
		WorldGen.Biome.MOUNTAIN:
			return true
		WorldGen.Biome.FOREST:
			return roll < _density * 0.6
		WorldGen.Biome.PLAINS:
			return roll < _density * 0.3
		WorldGen.Biome.DESERT:
			return roll < _density * 0.1
	return false


func _height_at_site(cell: Vector2i) -> float:
	if _site_height.has(cell):
		return _site_height[cell]
	var s := _world.site(cell)
	var height := _world.base_height(s.x, s.y)
	_site_height[cell] = height
	return height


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
	var climb := maxf(_height_at_site(to) - _height_at_site(from), 0.0)
	var wander := _world.rand01(from.x * 3 + to.x, from.y * 3 + to.y, 34) * 0.25
	return length * (1.0 + climb * _uphill) + wander


## Dijkstra da região até o destino mais barato, limitado pelo alcance. Limitar por custo
## (e não por raio) mantém a rota consistente: o próximo passo sempre tem custo menor,
## então o escoamento não forma ciclos.
func _route(start: Vector2i) -> void:
	if _next.has(start):
		return
	_next[start] = NO_CELL
	if _is_goal(start):
		_cost[start] = 0.0
		_goal[start] = start
		return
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
		if current != start and _is_goal(current):
			goal = current
			break
		var cost: float = best[current]
		for other in _links(current):
			var total := cost + _link_cost(current, other)
			if total <= _reach and total < float(best.get(other, INF)):
				if not best.has(other):
					open.append(other)
				best[other] = total
				previous[other] = current
	if goal == NO_CELL:
		return
	var step := goal
	while previous[step] != start:
		step = previous[step]
	_next[start] = step
	_cost[start] = best[goal]
	_goal[start] = goal


## Desce da nascente até o destino, somando vazão em cada região do caminho.
func _walk(cell: Vector2i) -> void:
	if _walked.has(cell):
		return
	_walked[cell] = true
	if not _is_source(cell) or _is_goal(cell):
		return
	_route(cell)
	if _next[cell] == NO_CELL:
		return
	var current := cell
	while true:
		_flow[current] = int(_flow.get(current, 0)) + 1
		_route(current)
		var step: Vector2i = _next[current]
		if step == NO_CELL:
			return
		current = step


## Nível da água na região. Sempre maior que o da região seguinte: o rio só desce.
func _water_height(cell: Vector2i) -> float:
	if _node_height.has(cell):
		return _node_height[cell]
	var height: float
	if _is_sea(cell):
		height = _world.sea_level
	elif _is_lake(cell):
		height = _lake_data(cell).y
	else:
		var after: Vector2i = _next[cell]
		var distance := _world.site(cell).distance_to(_world.site(after))
		height = maxf(_height_at_site(cell) - BANK_DROP,
				_water_height(after) + MIN_SLOPE * distance)
	_node_height[cell] = height
	return height


func _width(cell: Vector2i) -> float:
	var flow := int(_flow.get(cell, 1))
	if flow <= 1 and _is_source(cell):
		return _width_min * 0.4
	return minf(_width_min + sqrt(float(flow - 1)) * _width_flow, _width_max)


func _direction(cell: Vector2i) -> Vector2:
	return (_world.site(_next[cell]) - _world.site(cell)).normalized()


## Traça o trecho entre a região e a seguinte: a tangente da chegada é a da saída da
## região seguinte, e por isso o afluente encosta no rio principal já na direção dele.
func _build_edge(cell: Vector2i) -> void:
	if _edges_built.has(cell):
		return
	_edges_built[cell] = true
	if not _flow.has(cell) or not _next.has(cell) or _next[cell] == NO_CELL:
		return
	var after: Vector2i = _next[cell]
	_route(after)
	var a := _world.site(cell)
	var b := _world.site(after)
	var length := a.distance_to(b)
	var tangent_a := _direction(cell) * length
	var tangent_b := tangent_a
	if _next[after] != NO_CELL:
		tangent_b = _direction(after) * length
	var count := maxi(int(ceil(length / POINT_SPACING)), 2)
	var sites := _world.gather_sites(minf(a.x, b.x) - length * 0.3, minf(a.y, b.y) - length * 0.3,
			maxf(a.x, b.x) + length * 0.3, maxf(a.y, b.y) + length * 0.3)
	var w := PackedFloat32Array()
	w.resize(WorldGen.BIOME_COUNT)
	var points := PackedVector2Array()
	var ground := PackedFloat32Array()
	for k in count + 1:
		var t := float(k) / count
		var point := _hermite(a, tangent_a, b, tangent_b, t)
		var side := Vector2(-tangent_a.y, tangent_a.x).normalized()
		point += side * _n_meander.get_noise_2d(point.x, point.y) * 2.0 * _meander * sin(PI * t)
		points.append(point)
		_world.weights_into(point.x, point.y, sites, w, 0)
		ground.append(_world.height_from(point.x, point.y, w, 0))
	var levels := _levels(ground, _water_height(cell), _water_height(after))
	var last := count
	if _is_sea(after):
		# Depois da costa o rio já é mar: corta o resto do trecho.
		for k in count + 1:
			if ground[k] < _world.sea_level - 1.5:
				last = maxi(k, 1)
				break
	var width_a := _width(cell)
	var width_b := maxf(_width(after), width_a)
	_polylines.append(points.slice(0, last + 1))
	for k in last:
		var t0 := float(k) / count
		var t1 := float(k + 1) / count
		_add_segment(points[k], levels[k], lerpf(width_a, width_b, t0),
				points[k + 1], levels[k + 1], lerpf(width_a, width_b, t1), cell)


func _hermite(a: Vector2, tangent_a: Vector2, b: Vector2, tangent_b: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return a * (2.0 * t3 - 3.0 * t2 + 1.0) + tangent_a * (t3 - 2.0 * t2 + t) \
			+ b * (3.0 * t2 - 2.0 * t3) + tangent_b * (t3 - t2)


## Perfil da água no trecho: acompanha o chão, mas nunca sobe.
func _levels(ground: PackedFloat32Array, start: float, end: float) -> PackedFloat32Array:
	var levels := PackedFloat32Array()
	levels.resize(ground.size())
	var current := start
	for k in ground.size():
		current = clampf(ground[k] - BANK_DROP, end, current)
		levels[k] = current
	levels[ground.size() - 1] = end
	for pass_index in 2:
		for k in range(1, ground.size() - 1):
			levels[k] = (levels[k - 1] + levels[k] + levels[k + 1]) / 3.0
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


func _goal_name(cell: Vector2i) -> String:
	return "mar" if _is_sea(_goal[cell]) else "lago"


func _distance_to_goal(cell: Vector2i) -> float:
	return _world.site(cell).distance_to(_world.site(_goal[cell]))


func _lake_data(cell: Vector2i) -> Dictionary:
	if _lakes.has(cell):
		return _lakes[cell]
	var center := _world.site(cell)
	var radius := _lake_radius * (0.75 + _world.rand01(cell.x, cell.y, 35) * 0.5)
	# O espelho d'água fica abaixo do ponto mais baixo da margem, senão o lago transborda.
	var rim := INF
	for k in 8:
		var point := center + Vector2.from_angle(TAU * k / 8.0) * radius * 1.4
		rim = minf(rim, _world.base_height(point.x, point.y))
	var lake := {
		"x": center.x, "z": center.y, "radius": radius,
		"y": maxf(rim - 0.8, _world.sea_level + 0.5),
	}
	_lakes[cell] = lake
	return lake


func _build_lake(cell: Vector2i) -> void:
	if _lakes_built.has(cell):
		return
	_lakes_built[cell] = true
	if not _is_lake(cell):
		return
	var lake := _lake_data(cell)
	var reach: float = lake.radius * 1.6
	var from := _world.chunk_of(lake.x - reach, lake.z - reach)
	var to := _world.chunk_of(lake.x + reach, lake.z + reach)
	for cz in range(from.y, to.y + 1):
		for cx in range(from.x, to.x + 1):
			_plan_at(Vector2i(cx, cz)).lakes.append(lake)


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
