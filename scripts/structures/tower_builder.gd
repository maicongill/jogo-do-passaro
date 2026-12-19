class_name TowerBuilder
extends RefCounted
## Monta uma torre de pedra abandonada bloco a bloco, a partir dos parâmetros (SCHEMA) e de uma
## semente. É o algoritmo do fontes/torre_anime/torre_anime.py trazido para o jogo, com as
## partes que variam viradas parâmetro: corpo redondo ou quadrado, altura, afunilamento, porta,
## janelas, faixa, mísulas, parapeito, ameias, desabamento, muralhas, escombros e musgo.
##
## Cada bloco é uma caixa com chanfro fino e faces planas. A cor de cada face é a do material
## (pedra ou musgo) vezes uma sombra aproximada: escurece perto do chão, embaixo das saliências
## e por dentro da torre, com um tom leve por bloco. A malha sai pronta para o prop_toon (cor
## por vértice em sRGB), em duas partes: a pedra e a vegetação (hera, capim e flores), que o
## jogo desenha só de perto e sem colisão.
##
## `build_arrays` não cria nós nem recursos: roda numa thread (StructureManager). A mesma semente e os mesmos parâmetros dão sempre a
## mesma torre; cada parte usa o próprio sorteio, então mexer num parâmetro não embaralha o resto.
## Na escala 1 os tamanhos são os do Blender (bloco de 0,5 m de altura); `escala` multiplica tudo.

## Parâmetros, no formato do TerrainParams.schema() mais `rand` (faixa do sorteio de uma torre
## nova) ou `chance` (nos ligados/desligados). Os inteiros têm step 1.
const SCHEMA: Array[Dictionary] = [
	{"group": "Corpo", "key": "forma", "label": "Forma", "default": 0,
			"options": ["Redonda", "Quadrada"], "chance": 0.3},
	{"group": "Corpo", "key": "raio", "label": "Raio (m)", "default": 2.3,
			"min": 1.6, "max": 3.4, "step": 0.05, "rand": [1.8, 3.0]},
	{"group": "Corpo", "key": "fiadas", "label": "Fiadas (altura)", "default": 16,
			"min": 8, "max": 28, "step": 1, "rand": [11, 22]},
	{"group": "Corpo", "key": "altura_fiada", "label": "Altura da fiada (m)", "default": 0.5,
			"min": 0.35, "max": 0.7, "step": 0.01, "rand": [0.45, 0.55]},
	{"group": "Corpo", "key": "afunilar", "label": "Afunilamento até o topo (m)", "default": 0.0,
			"min": 0.0, "max": 0.8, "step": 0.05, "rand": [0.0, 0.45]},
	{"group": "Corpo", "key": "parede", "label": "Espessura da parede (m)", "default": 0.6,
			"min": 0.4, "max": 0.9, "step": 0.05, "rand": [0.5, 0.7]},
	{"group": "Corpo", "key": "bloco", "label": "Largura média do bloco (m)", "default": 0.85,
			"min": 0.5, "max": 1.4, "step": 0.05, "rand": [0.7, 1.05]},
	{"group": "Corpo", "key": "base_larga", "label": "Base mais larga", "default": true,
			"chance": 0.7},
	{"group": "Porta e janelas", "key": "soleira", "label": "Altura da porta (fiadas)",
			"default": 2, "min": 0, "max": 4, "step": 1, "rand": [0, 3]},
	{"group": "Porta e janelas", "key": "janelas", "label": "Janelas", "default": 3,
			"min": 0, "max": 6, "step": 1, "rand": [1, 5]},
	{"group": "Porta e janelas", "key": "faixa", "label": "Faixa de pedra", "default": true,
			"chance": 0.6},
	{"group": "Porta e janelas", "key": "faixa_altura", "label": "Altura da faixa (fração)",
			"default": 0.55, "min": 0.25, "max": 0.8, "step": 0.01, "rand": [0.4, 0.7]},
	{"group": "Topo", "key": "misulas", "label": "Mísulas", "default": true, "chance": 0.7},
	{"group": "Topo", "key": "balanco", "label": "Balanço do parapeito (m)", "default": 0.3,
			"min": 0.0, "max": 0.5, "step": 0.05, "rand": [0.1, 0.4]},
	{"group": "Topo", "key": "parapeito", "label": "Fiadas do parapeito", "default": 2,
			"min": 0, "max": 3, "step": 1, "rand": [1, 3]},
	{"group": "Topo", "key": "ameias", "label": "Ameias (0 = sem)", "default": 9,
			"min": 0, "max": 16, "step": 1, "rand": [6, 12]},
	{"group": "Topo", "key": "ameias_faltando", "label": "Ameias caídas (chance)",
			"default": 0.12, "min": 0.0, "max": 0.6, "step": 0.01, "rand": [0.0, 0.3]},
	{"group": "Desabamento", "key": "desabamento", "label": "Quanto caiu (fração da altura)",
			"default": 0.5, "min": 0.0, "max": 0.85, "step": 0.01, "rand": [0.1, 0.7]},
	{"group": "Desabamento", "key": "desab_largura", "label": "Largura da queda (graus)",
			"default": 140, "min": 20, "max": 300, "step": 5, "rand": [60, 200]},
	{"group": "Desabamento", "key": "serrilhado", "label": "Serrilhado da quebra",
			"default": 0.45, "min": 0.0, "max": 1.5, "step": 0.05, "rand": [0.2, 0.8]},
	{"group": "Muralha", "key": "muralhas", "label": "Trechos de muralha", "default": 2,
			"min": 0, "max": 4, "step": 1, "rand": [0, 3]},
	{"group": "Muralha", "key": "muralha_comprimento", "label": "Comprimento (m)",
			"default": 6.0, "min": 1.5, "max": 14.0, "step": 0.5, "rand": [3.0, 9.0]},
	{"group": "Muralha", "key": "muralha_altura", "label": "Altura junto à torre (m)",
			"default": 3.3, "min": 0.8, "max": 6.0, "step": 0.1, "rand": [1.5, 4.0]},
	{"group": "Muralha", "key": "muralha_vao", "label": "Chance de vão no meio",
			"default": 0.6, "min": 0.0, "max": 1.0, "step": 0.05, "rand": [0.2, 0.8]},
	{"group": "Escombros e musgo", "key": "escombros", "label": "Escombros",
			"default": 1.0, "min": 0.0, "max": 3.0, "step": 0.1, "rand": [0.5, 1.5]},
	{"group": "Escombros e musgo", "key": "musgo", "label": "Musgo", "default": 1.0,
			"min": 0.0, "max": 3.0, "step": 0.1, "rand": [0.5, 1.8]},
	{"group": "Vegetação", "key": "hera", "label": "Hera", "default": 1.0,
			"min": 0.0, "max": 3.0, "step": 0.1, "rand": [0.3, 1.8]},
	{"group": "Vegetação", "key": "tufos", "label": "Tufos de grama no topo das pedras",
			"default": 1.0, "min": 0.0, "max": 3.0, "step": 0.1, "rand": [0.4, 1.6]},
	{"group": "Vegetação", "key": "musgo_escorrendo", "label": "Musgo escorrendo na base",
			"default": 0.35, "min": 0.0, "max": 1.0, "step": 0.05, "rand": [0.1, 0.6]},
	{"group": "Vegetação", "key": "flores", "label": "Flores na base", "default": 1.0,
			"min": 0.0, "max": 3.0, "step": 0.1, "rand": [0.3, 1.5]},
	{"group": "Escala", "key": "escala", "label": "Escala", "default": 2.0,
			"min": 0.5, "max": 4.0, "step": 0.1},
]

## Cores do material em sRGB, as mesmas do torre_anime.glb.
const STONE := Color(0.67, 0.63, 0.6)
const MOSS := Color(0.38, 0.58, 0.26)
## Junta entre blocos vizinhos e chanfro das quinas, em metros na escala 1. Os blocos quase se
## encostam: o sulco entre eles vem só do chanfro. Uma junta aberta atravessava a parede (de um
## bloco só de espessura), mostrava a luz do outro lado e fazia os blocos parecerem soltos.
const GAP := 0.004
const BEVEL := 0.035
const Z0 := -0.3                   # a primeira fiada começa enterrada
const DOOR_ANGLE := PI / 2.0       # a porta olha para +Z
const DOOR_W := 1.3
const WINDOW_HALF := 0.2
const WALL_COURSE := 0.45
const WALL_DEPTH := 0.8
const PORTAL_OUT := 0.25
## Cores da vegetação, em sRGB como as da pedra.
const IVY_DARK := Color(0.22, 0.42, 0.21)
const IVY_LIGHT := Color(0.38, 0.62, 0.27)
const GRASS := Color(0.44, 0.68, 0.28)
const FLOWER_COLORS: Array[Color] = [Color(0.98, 0.85, 0.35), Color(0.95, 0.62, 0.76),
		Color(0.97, 0.97, 0.94), Color(0.72, 0.6, 0.92)]

var p: Dictionary
## Combinações de parâmetros que não fecham (a torre sai, mas com defeito). O painel mostra.
var warnings: PackedStringArray = []
var _seed: int
var _square: bool
var _course: float
var _wall: float
var _body_top: float
var _top: float
var _ruin_angle: float
var _ruin_half: float
var _ruin_low: float
var _ruin_phase := Vector2.ZERO
var _rng: RandomNumberGenerator

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _veg_vertices := PackedVector3Array()
var _veg_normals := PackedVector3Array()
var _veg_colors := PackedColorArray()
## As faces emitidas agora vão para a vegetação.
var _veg := false
var _blocks := 0
## Sombra e musgo do bloco que está sendo desenhado.
var _tint := 1.0
var _moss := false
## Musgo escorrendo nas faces de lado do bloco atual (só perto do chão).
var _drip := false
## Só o corpo da torre e a muralha recebem musgo escorrendo; degraus e escombros não.
var _drip_part := false
var _courses := 0
## Topos de pedra expostos onde nasce um tufo de grama.
var _tuft_spots: Array[Vector3] = []

## Polígonos da caixa chanfrada, como listas de (canto, eixo): 6 faces, 12 chanfros, 8 cantos.
static var _box_polygons: Array = []


## Valores padrão de todos os parâmetros.
static func defaults() -> Dictionary:
	var values := {}
	for entry in SCHEMA:
		values[entry.key] = entry.default
	return values


## Parâmetros de uma torre sorteada: cada um dentro da faixa `rand` (ou pela `chance`). A escala
## fica como em `base`.
static func random_params(seed_value: int, base: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "parametros"])
	var values := base.duplicate()
	for entry in SCHEMA:
		if entry.has("chance"):
			var on: bool = rng.randf() < float(entry.chance)
			values[entry.key] = (1 if on else 0) if entry.has("options") else on
		elif entry.has("rand"):
			var low: float = entry.rand[0]
			var high: float = entry.rand[1]
			if entry.step == 1:
				values[entry.key] = rng.randi_range(int(low), int(high))
			else:
				values[entry.key] = snappedf(rng.randf_range(low, high), entry.step)
	return values


## Monta a torre como dados: {stone, vegetation (arrays de malha, triângulos soltos), blocks,
## triangles, height (m, com a escala), warnings}. Pode rodar numa thread.
static func build_arrays(params: Dictionary, seed_value: int) -> Dictionary:
	var builder := TowerBuilder.new()
	return builder._build(params, seed_value)


## Monta a torre e já cria as malhas: {mesh (pedra), vegetation (ou null), ...}. Só na thread
## principal.
static func build(params: Dictionary, seed_value: int) -> Dictionary:
	var result := build_arrays(params, seed_value)
	result.mesh = mesh_from(result.stone)
	result.vegetation = mesh_from(result.vegetation)
	return result


## Malha a partir dos arrays de `build_arrays`, ou null se estiverem vazios.
static func mesh_from(arrays: Array) -> ArrayMesh:
	if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Raio no chão que a torre ocupa (com muralhas, escadinha, escombros e flores), em metros
## com a escala. Sai só dos parâmetros, sem montar nada: o terreno usa para aplainar o chão.
static func footprint(params: Dictionary) -> float:
	var r := float(params.raio) * (1.42 if int(params.forma) == 1 else 1.0)
	var reach := r + 4.8
	if int(params.muralhas) > 0:
		reach = maxf(reach, r + float(params.muralha_comprimento) * 1.3 + 1.5)
	return reach * float(params.escala)


func _build(params: Dictionary, seed_value: int) -> Dictionary:
	p = params
	_seed = seed_value
	_square = int(p.forma) == 1
	_course = float(p.altura_fiada)
	_wall = float(p.parede)
	var courses := int(p.fiadas)
	_courses = courses
	_body_top = Z0 + courses * _course
	var corbel_h := 0.42 if p.misulas else 0.0
	_top = _body_top + corbel_h + int(p.parapeito) * _course + (0.8 if int(p.ameias) > 0 else 0.0)
	_setup_ruin()
	_drip_part = true
	_body(courses)
	_drip_part = false
	var sill := _door(courses)
	_windows(courses, sill)
	_string_course()
	_crown(corbel_h)
	_floor(sill)
	_drip_part = true
	_walls()
	_drip_part = false
	_rubble()
	_veg = true
	_ivy()
	_tufts()
	_flowers()
	_veg = false

	var scale := float(p.escala)
	var height := 0.0
	for i in _vertices.size():
		_vertices[i] *= scale
		height = maxf(height, _vertices[i].y)
	for i in _veg_vertices.size():
		_veg_vertices[i] *= scale
		height = maxf(height, _veg_vertices[i].y)
	return {
		"stone": _arrays(_vertices, _normals, _colors),
		"vegetation": _arrays(_veg_vertices, _veg_normals, _veg_colors),
		"blocks": _blocks, "triangles": (_vertices.size() + _veg_vertices.size()) / 3,
		"height": height, "warnings": warnings,
	}


static func _arrays(vertices: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


## Sorteio próprio de cada parte: mexer num parâmetro não muda o sorteio das outras.
func _random(part: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, part])
	return rng


# ---------- forma do corpo ----------

## Raio (ou meia largura, na quadrada) na altura y: afunila até o topo do corpo.
func _radius(y: float) -> float:
	var t := clampf((y - Z0) / (_body_top - Z0), 0.0, 1.0)
	return float(p.raio) - float(p.afunilar) * t


## Ponto da face de fora no ângulo `a`, a `r` do centro (meia largura na quadrada): [ponto,
## normal para fora, tangente].
func _frame(a: float, r: float) -> Array:
	if not _square:
		var n := Vector3(cos(a), 0.0, sin(a))
		return [n * r, n, Vector3(-sin(a), 0.0, cos(a))]
	var side := roundf(a / (PI / 2.0)) * PI / 2.0
	var n := Vector3(cos(side), 0.0, sin(side))
	var t := Vector3(-sin(side), 0.0, cos(side))
	return [n * r + t * r * tan(a - side), n, t]


## Distância do centro até a face de fora no plano, e a direção para fora.
func _outline_distance(point: Vector3) -> float:
	if _square:
		return maxf(absf(point.x), absf(point.z))
	return Vector2(point.x, point.z).length()


func _outward(point: Vector3) -> Vector3:
	if _square:
		if absf(point.x) > absf(point.z):
			return Vector3(signf(point.x), 0.0, 0.0)
		return Vector3(0.0, 0.0, signf(point.z))
	return Vector3(point.x, 0.0, point.z).normalized()


static func _angle_of(point: Vector3) -> float:
	return atan2(point.z, point.x)


static func _ang_dist(a: float, b: float) -> float:
	return absf(wrapf(a - b, -PI, PI))


# ---------- desabamento ----------

func _setup_ruin() -> void:
	var rng := _random("desabamento")
	_ruin_angle = rng.randf() * TAU
	_ruin_half = deg_to_rad(float(p.desab_largura)) * 0.5
	_ruin_phase = Vector2(rng.randf() * TAU, rng.randf() * TAU)
	_ruin_low = maxf(Z0 + 3.0 * _course, _body_top - (_body_top - Z0) * float(p.desabamento))


## Até que altura a torre continua de pé no ângulo `a`. Depende só do ângulo (com uma ondulação
## fixa para serrilhar), então nenhum bloco flutua sobre um vão.
func _standing_height(a: float) -> float:
	if float(p.desabamento) <= 0.0:
		return 999.0
	var d := _ang_dist(a, _ruin_angle)
	if d >= _ruin_half:
		return 999.0
	var jag := float(p.serrilhado)
	var wave := jag * (sin(a * 9.0 + _ruin_phase.x) + 0.55 * sin(a * 23.0 + _ruin_phase.y))
	return _ruin_low + (_top + 1.0 - _ruin_low) * pow(d / _ruin_half, 1.4) + wave


func _standing(point: Vector3, top: float) -> bool:
	return top <= _standing_height(_angle_of(point))


# ---------- fiadas ----------

## Uma fiada em volta da torre, de `y` a `y + h`, com a face de fora a `r` e `depth` de
## espessura. `gaps` são aberturas [ângulo, meia largura em metros].
func _ring(rng: RandomNumberGenerator, y: float, h: float, r: float, depth: float,
		gaps: Array, phase: float, width: float, moss: float, loose := 0.0, jitter := 0.03,
		top_course := false) -> void:
	if _square:
		_square_ring(rng, y, h, r, depth, gaps, phase, width, moss, loose, jitter, top_course)
		return
	var cuts := []
	for gap: Array in gaps:
		var half := asin(clampf(float(gap[1]) / r, 0.0, 1.0))
		cuts.append([fposmod(float(gap[0]) - half, TAU), fposmod(float(gap[0]) - half, TAU) + 2.0 * half])
	cuts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var arcs := []
	if cuts.is_empty():
		arcs.append([phase, phase + TAU])
	for i in cuts.size():
		var next: float = cuts[(i + 1) % cuts.size()][0] + (TAU if i + 1 == cuts.size() else 0.0)
		if next - float(cuts[i][1]) > 0.02:
			arcs.append([cuts[i][1], next])
	for arc: Array in arcs:
		var a0: float = arc[0]
		var a1: float = arc[1]
		for piece in _split(rng, a0, a1, (a1 - a0) * r, width):
			var mid: float = piece[0]
			var span: float = piece[1]
			var frame := _frame(mid, r)
			var n: Vector3 = frame[1]
			var out := rng.randf_range(-jitter, jitter) - (0.07 if rng.randf() < 0.06 else 0.0)
			var center: Vector3 = n * (r - depth * 0.5 + out) + Vector3.UP * (y + h * 0.5)
			if not _standing(center, y + h) or rng.randf() < loose:
				continue
			var w := 2.0 * r * tan(span * 0.5) - GAP
			_block(center, Vector3(w, h - GAP * rng.randf_range(0.6, 1.4), depth), frame[2],
					Vector3.UP, n, rng.randf() < moss, top_course or _bare_top(center, y + h))


## Fiada da torre quadrada: um lado de cada vez. Os cantos se trançam: numa fiada os lados 0 e 2
## vão até a quina e os outros param antes; na seguinte, o contrário.
func _square_ring(rng: RandomNumberGenerator, y: float, h: float, r: float, depth: float,
		gaps: Array, phase: float, width: float, moss: float, loose: float, jitter: float,
		top_course: bool) -> void:
	var parity := 0 if phase == 0.0 else 1
	for side in 4:
		var side_angle := side * PI / 2.0
		var n := Vector3(cos(side_angle), 0.0, sin(side_angle))
		var t := Vector3(-sin(side_angle), 0.0, cos(side_angle))
		var reach := r if (side + parity) % 2 == 0 else r - depth
		var cuts := []
		for gap: Array in gaps:
			var a: float = gap[0]
			if posmod(roundi(a / (PI / 2.0)), 4) != side:
				continue
			var u := r * tan(wrapf(a - side_angle, -PI, PI))
			cuts.append([u - float(gap[1]), u + float(gap[1])])
		cuts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var start := -reach
		var spans := []
		for cut: Array in cuts:
			if float(cut[0]) - start > 0.05:
				spans.append([start, cut[0]])
			start = maxf(start, cut[1])
		if reach - start > 0.05:
			spans.append([start, reach])
		for span: Array in spans:
			var u0: float = span[0]
			var u1: float = span[1]
			for piece in _split(rng, u0, u1, u1 - u0, width):
				var mid: float = piece[0]
				var w: float = piece[1]
				var out := rng.randf_range(-jitter, jitter) - (0.07 if rng.randf() < 0.06 else 0.0)
				var center := n * (r - depth * 0.5 + out) + t * mid + Vector3.UP * (y + h * 0.5)
				if not _standing(center, y + h) or rng.randf() < loose:
					continue
				_block(center, Vector3(w - GAP, h - GAP * rng.randf_range(0.6, 1.4), depth), t,
						Vector3.UP, n, rng.randf() < moss, top_course or _bare_top(center, y + h))


## O bloco que termina em `top` fica com o topo descoberto: a fiada de cima caiu ali.
func _bare_top(center: Vector3, top: float) -> bool:
	return top + _course > _standing_height(_angle_of(center)) and top < _body_top + 0.01


## Divide [a0, a1] (que mede `length` metros) em blocos de largura perto de `width`, sorteada.
## Devolve [meio, tamanho] de cada um, nas unidades de a0 e a1.
static func _split(rng: RandomNumberGenerator, a0: float, a1: float, length: float,
		width: float) -> Array:
	var count := maxi(1, roundi(length / width))
	var weights := []
	var total := 0.0
	for k in count:
		weights.append(rng.randf_range(0.75, 1.25))
		total += weights[k]
	var pieces := []
	var a := a0
	for weight: float in weights:
		var span := (a1 - a0) * weight / total
		pieces.append([a + span * 0.5, span])
		a += span
	return pieces


# ---------- partes ----------

func _body(courses: int) -> void:
	var rng := _random("corpo")
	var sill := Z0 + int(p.soleira) * _course
	var portal_top := sill + 1.5 + 1.07 + 0.43
	for k in courses:
		var y := Z0 + k * _course
		var gaps := []
		if y >= sill - 0.01 and y < portal_top:
			gaps.append([DOOR_ANGLE, 1.05])
		for window: Array in _window_list(courses):
			if window[1] <= k and k < int(window[1]) + 2:
				gaps.append([window[0], WINDOW_HALF])
		var widen := 0.0
		if p.base_larga:
			widen = 0.16 if k == 0 else 0.08 if k == 1 else 0.0
		var r := _radius(y) + widen
		_ring(rng, y, _course, r, _wall + widen, gaps, (k % 2) * 0.19, float(p.bloco),
				0.12 * float(p.musgo))


## Janelas: [ângulo, primeira fiada]. Longe da porta e umas das outras; o sorteio é só delas.
func _window_list(courses: int) -> Array:
	var rng := _random("janelas")
	var list := []
	var low := int(p.soleira) + 5
	var high := courses - 3
	if high <= low:
		return list
	for attempt in 40:
		if list.size() >= int(p.janelas):
			break
		var a := rng.randf() * TAU
		var k := rng.randi_range(low, high - 1)
		if _ang_dist(a, DOOR_ANGLE) < 0.9:
			continue
		var crowded := false
		for other: Array in list:
			if _ang_dist(a, other[0]) < 0.6 and absi(k - int(other[1])) < 4:
				crowded = true
		if not crowded:
			list.append([a, k])
	return list


## Portal (pilares, arco de aduelas, enchimento e verga) e escadinha até a soleira. Devolve a
## altura da soleira.
func _door(courses: int) -> float:
	var rng := _random("porta")
	var sill := Z0 + int(p.soleira) * _course
	var spring := sill + 1.5
	var arch_in := DOOR_W * 0.5
	var arch_out := arch_in + 0.42
	var half := arch_in + 0.55
	var portal_top := spring + arch_out + 0.43
	if portal_top > _body_top - _course:
		warnings.append("Torre baixa demais para a porta: aumente as fiadas ou baixe a porta.")
	var r := _radius(sill)
	var frame := _frame(DOOR_ANGLE, r)
	var n: Vector3 = frame[1]
	var t: Vector3 = frame[2]
	var depth := _wall + PORTAL_OUT + 0.08
	var mid := r + PORTAL_OUT - depth * 0.5
	var place := func(x: float, y: float, w: float, h: float, moss: float, out: float) -> void:
		_block(n * (mid + out) + t * x + Vector3.UP * y,
				Vector3(w - GAP, h - GAP, depth + 2.0 * out), t, Vector3.UP, n, rng.randf() < moss)
	var pillar := half - arch_in
	for side in [-1.0, 1.0]:
		for k in 3:
			place.call(side * (arch_in + pillar * 0.5) + side * rng.randf_range(-0.02, 0.02),
					sill + 0.25 + k * 0.5, pillar, 0.5, 0.0, 0.0)
	var mid_r := (arch_in + arch_out) * 0.5
	for i in 9:
		var angle := PI * (i + 0.5) / 9.0
		var radial := t * cos(angle) + Vector3.UP * sin(angle)
		var tangent := t * -sin(angle) + Vector3.UP * cos(angle)
		var center := n * (mid + 0.03) + t * cos(angle) * mid_r + Vector3.UP * (spring + sin(angle) * mid_r)
		_block(center, Vector3(PI * mid_r / 9.0 - GAP, arch_out - arch_in, depth + 0.06), tangent,
				radial, n, false)
	for y0 in [spring, spring + 0.5]:
		var reach := sqrt(maxf(0.0, arch_out * arch_out - pow(y0 + 0.25 - spring, 2.0)))
		var w := half - reach
		if w > 0.12:
			for side in [-1.0, 1.0]:
				place.call(side * (reach + w * 0.5), y0 + 0.25, w, 0.5, 0.0, 0.0)
	var lintel := spring + 1.0
	var key_w := 0.7
	var side_w := half - key_w * 0.5
	place.call(-(half + key_w * 0.5) * 0.5, (lintel + portal_top) * 0.5, side_w, portal_top - lintel, 0.3, 0.03)
	place.call(0.0, (lintel + portal_top + 0.08) * 0.5, key_w, portal_top - lintel + 0.08, 0.3, 0.09)
	place.call((half + key_w * 0.5) * 0.5, (lintel + portal_top) * 0.5, side_w, portal_top - lintel, 0.3, 0.03)
	# Escadinha: degraus de uns 23 cm até a soleira, cada um com dois blocos.
	var steps := roundi(maxf(sill, 0.0) / 0.23)
	for i in steps:
		var top := sill - i * sill / steps
		var near := r + PORTAL_OUT + 0.38 * i
		for side in [-1.0, 1.0]:
			var w := 0.8 + rng.randf_range(-0.06, 0.06)
			_block(n * (near + 0.2) + t * (side * w * 0.5) + Vector3.UP * ((top - 0.25) * 0.5),
					Vector3(w - GAP, top + 0.25, 0.4 - GAP), t, Vector3.UP, n,
					rng.randf() < 0.1 * float(p.musgo))
	return sill


## Verga e peitoril de cada janela, saindo um pouco da parede.
func _windows(courses: int, _sill: float) -> void:
	for window: Array in _window_list(courses):
		var a: float = window[0]
		var first: int = window[1]
		var top := Z0 + (first + 2) * _course
		if _standing_height(a) < top + 0.4:
			continue
		for part: Array in [[top, 0.32], [Z0 + first * _course - 0.14, 0.18]]:
			var y: float = part[0]
			var h: float = part[1]
			var frame := _frame(a, _radius(y))
			var n: Vector3 = frame[1]
			var center: Vector3 = frame[0] - n * (_wall * 0.5 - 0.06) + Vector3.UP * (y + h * 0.5)
			_block(center, Vector3(2.0 * WINDOW_HALF + 0.5, h, _wall + 0.12), frame[2], Vector3.UP,
					n, _random("janela %f" % a).randf() < 0.2 * float(p.musgo))


func _string_course() -> void:
	if not p.faixa:
		return
	var rng := _random("faixa")
	var y := Z0 + roundi((_body_top - Z0) * float(p.faixa_altura) / _course) * _course
	_ring(rng, y - 0.1, 0.22, _radius(y) + 0.14, 0.5, [], 0.3, 1.1, 0.3 * float(p.musgo), 0.0, 0.0)


## Mísulas, parapeito em balanço e ameias.
func _crown(corbel_h: float) -> void:
	var rng := _random("topo")
	var r := _radius(_body_top)
	if p.misulas:
		for point: Array in _perimeter(r, 0.65):
			var center: Vector3 = point[0] - point[1] * 0.05 + Vector3.UP * (_body_top + 0.2)
			if _standing(center, _body_top + corbel_h):
				_block(center, Vector3(0.3, 0.42, 0.75), point[2], Vector3.UP, point[1], false)
	var outer := r + float(p.balanco)
	var base := _body_top + corbel_h
	for k in int(p.parapeito):
		var last := k == int(p.parapeito) - 1 and int(p.ameias) == 0
		_ring(rng, base + k * _course, _course, outer, 0.5, [], k * 0.21, float(p.bloco),
				0.1 * float(p.musgo), 0.0, 0.03, last)
	var merlons := int(p.ameias)
	if merlons == 0:
		return
	var crenels := []
	if _square:
		var per_side := maxi(1, roundi(merlons / 4.0))
		for side in 4:
			for j in per_side:
				var u := outer * ((j + 0.5) / per_side * 2.0 - 1.0)
				crenels.append([side * PI / 2.0 + atan(u / outer), 0.3])
	else:
		for i in merlons:
			crenels.append([TAU * (i + 0.5) / merlons, 0.3])
	var top := base + int(p.parapeito) * _course
	for k in 2:
		_ring(rng, top + k * 0.4, 0.4, outer, 0.5, crenels, 0.0, 0.55,
				(0.35 if k == 1 else 0.05) * float(p.musgo),
				float(p.ameias_faltando) if k == 1 else 0.0, 0.03, k == 1)


## Pontos espaçados em volta da torre: [ponto na face de fora, normal, tangente].
func _perimeter(r: float, spacing: float) -> Array:
	var points := []
	if _square:
		for side in 4:
			var a := side * PI / 2.0
			var count := maxi(1, floori((2.0 * r - 0.6) / spacing))
			for j in count:
				var u := -r + 0.3 + (j + 0.5) * (2.0 * r - 0.6) / count
				var n := Vector3(cos(a), 0.0, sin(a))
				var t := Vector3(-sin(a), 0.0, cos(a))
				points.append([n * r + t * u, n, t])
	else:
		var count := maxi(6, roundi(TAU * r / spacing))
		for i in count:
			points.append(_frame(TAU * i / count + 0.07, r))
	return points


## Chão de dentro, na altura da soleira.
func _floor(sill: float) -> void:
	if sill - Z0 < 0.05:
		return
	var inner := _radius(sill) - _wall + 0.05
	var h := sill - Z0
	_tint = 1.0
	_moss = false
	_drip = false
	if _square:
		_block(Vector3(0.0, Z0 + h * 0.5, 0.0), Vector3(2.0 * inner, h, 2.0 * inner), Vector3.RIGHT,
				Vector3.UP, Vector3.BACK, false)
		return
	var sides := 14
	var top_ring := []
	for i in sides:
		var a := TAU * i / sides
		top_ring.append(Vector3(cos(a) * inner, sill, sin(a) * inner))
	_polygon(top_ring, Vector3(0.0, sill - 1.0, 0.0))
	for i in sides:
		var a: Vector3 = top_ring[i]
		var b: Vector3 = top_ring[(i + 1) % sides]
		_polygon([a, b, b - Vector3.UP * h, a - Vector3.UP * h], Vector3(0.0, Z0 + h * 0.5, 0.0))


## Trechos de muralha saindo da torre, em ângulos longe da porta e uns dos outros. Alguns têm
## um vão de entulho no meio.
func _walls() -> void:
	var rng := _random("muralhas")
	var angles := []
	for attempt in 60:
		if angles.size() >= int(p.muralhas):
			break
		var a := rng.randf() * TAU
		if _ang_dist(a, DOOR_ANGLE) < 0.8:
			continue
		var crowded := false
		for other: float in angles:
			crowded = crowded or _ang_dist(a, other) < 0.9
		if not crowded:
			angles.append(a)
	for a: float in angles:
		var u := Vector3(cos(a), 0.0, sin(a))
		# Começa dentro da parede da torre, para o encontro não deixar fresta.
		var start := float(p.raio) - 0.45
		if _square:
			start = float(p.raio) / maxf(absf(cos(a)), absf(sin(a))) - 0.45
		var length := float(p.muralha_comprimento) * rng.randf_range(0.7, 1.3)
		var h0 := float(p.muralha_altura) * rng.randf_range(0.8, 1.2)
		var h1 := h0 * rng.randf_range(0.25, 0.5)
		if rng.randf() < float(p.muralha_vao) and length > 4.0:
			var cut := start + length * rng.randf_range(0.45, 0.6)
			var gap := rng.randf_range(1.2, 2.0)
			_wall_run(rng, a, start, cut, h0, lerpf(h0, h1, 0.55))
			_wall_run(rng, a, cut + gap, start + length, lerpf(h0, h1, 0.6) * 0.8, h1 * 0.6)
			for k in roundi(5.0 * float(p.escombros)):
				var along := u * rng.randf_range(cut - 0.3, cut + gap + 0.3)
				var across := Vector3(-u.z, 0.0, u.x) * rng.randf_range(-1.3, 1.3)
				_fallen(rng, along + across, 1.0)
		else:
			_wall_run(rng, a, start, start + length, h0, h1)


## Trecho reto de muralha no ângulo `a`, de s0 a s1 metros do centro. A altura de pé cai de h0
## para h1, com o topo serrilhado e as juntas desencontradas fiada a fiada.
func _wall_run(rng: RandomNumberGenerator, a: float, s0: float, s1: float, h0: float,
		h1: float) -> void:
	var u := Vector3(cos(a), 0.0, sin(a))
	var v := Vector3(-sin(a), 0.0, cos(a))
	var k := 0
	while Z0 + k * WALL_COURSE < maxf(h0, h1):
		var y := Z0 + k * WALL_COURSE
		var s := s0 - (0.4 if k % 2 == 1 else 0.0)
		while s < s1:
			var w := rng.randf_range(0.6, 1.1)
			var a0 := maxf(s, s0)
			var a1 := minf(s + w, s1)
			s += w
			if a1 - a0 < 0.25:
				continue
			var mid := (a0 + a1) * 0.5
			var h := lerpf(h0, h1, (mid - s0) / (s1 - s0)) + rng.randf_range(-0.3, 0.3)
			if y + WALL_COURSE > h:
				continue
			if y + WALL_COURSE > h - 0.5 and rng.randf() < 0.25:
				continue
			var center := u * mid + v * rng.randf_range(-0.03, 0.03) + Vector3.UP * (y + WALL_COURSE * 0.5)
			_block(center, Vector3(a1 - a0 - GAP, WALL_COURSE - GAP,
					WALL_DEPTH + rng.randf_range(-0.04, 0.04)), u, Vector3.UP, v,
					rng.randf() < 0.4 * float(p.musgo), y + 2.0 * WALL_COURSE > h)
		k += 1


## Blocos caídos: no pé do lado desabado (mais quanto mais caiu) e uns soltos pela frente.
func _rubble() -> void:
	var rng := _random("escombros")
	var r := float(p.raio)
	var amount := float(p.escombros)
	if float(p.desabamento) > 0.0:
		for k in roundi(amount * (4.0 + 22.0 * float(p.desabamento))):
			var a := _ruin_angle + rng.randf_range(-1.0, 1.0) * _ruin_half * 0.8
			var dist := r + rng.randf_range(0.4, 3.2)
			_fallen(rng, Vector3(cos(a), 0.0, sin(a)) * dist, rng.randf_range(0.8, 1.15))
	for k in roundi(amount * 5.0):
		var a := DOOR_ANGLE + rng.randf_range(-1.6, 1.6)
		var dist := r + rng.randf_range(1.5, 4.0)
		_fallen(rng, Vector3(cos(a), 0.0, sin(a)) * dist, 0.8)


func _fallen(rng: RandomNumberGenerator, at: Vector3, size: float) -> void:
	var extent := Vector3(rng.randf_range(0.5, 0.9), rng.randf_range(0.35, 0.5),
			rng.randf_range(0.4, 0.6)) * size
	var basis := Basis(Vector3.UP, rng.randf() * PI) \
			* Basis(Vector3.RIGHT, rng.randf_range(-0.45, 0.45)) \
			* Basis(Vector3.BACK, rng.randf_range(-0.45, 0.45))
	_block(Vector3(at.x, extent.y * 0.25, at.z), extent, basis.x, basis.y, basis.z,
			rng.randf() < 0.45 * float(p.musgo), true)


# ---------- vegetação ----------

## Hera: fios de folhas descendo pela parede a partir da borda do desabamento, do topo da
## torre e de baixo das janelas, cada fio afinando até a ponta.
func _ivy() -> void:
	var amount := float(p.hera)
	if amount <= 0.0:
		return
	var rng := _random("hera")
	var strands := []
	if float(p.desabamento) > 0.0:
		for k in roundi(amount * 12.0):
			var a := _ruin_angle + rng.randf_range(-1.2, 1.2) * _ruin_half
			strands.append([a, minf(_standing_height(a), _body_top) - 0.1,
					rng.randf_range(1.5, 4.5) * minf(amount, 1.5)])
	for k in roundi(amount * 4.0):
		var a := rng.randf() * TAU
		strands.append([a, minf(_standing_height(a), _body_top) - 0.1,
				rng.randf_range(1.0, 3.5) * minf(amount, 1.5)])
	for window: Array in _window_list(_courses):
		if rng.randf() > 0.4 * amount:
			continue
		var sill := Z0 + int(window[1]) * _course - 0.2
		var r := _radius(sill)
		for side in [-1.0, 1.0]:
			strands.append([float(window[0]) + side * 0.15 / r, sill,
					rng.randf_range(0.8, 2.2) * minf(amount, 1.5)])
	var door_top := Z0 + int(p.soleira) * _course + 3.1
	for strand: Array in strands:
		var a: float = strand[0]
		var top: float = strand[1]
		var length: float = strand[2]
		var drift := 0.0
		var y := top
		while y > maxf(top - length, Z0 + 0.4):
			var along := (top - y) / length
			drift += rng.randf_range(-0.06, 0.06)
			for leaf in 2:
				var r := _radius(y)
				var a_leaf := a + (drift + rng.randf_range(-0.12, 0.12)) / r
				if _ang_dist(a_leaf, DOOR_ANGLE) < 1.3 / r and y < door_top:
					continue
				if y > _standing_height(a_leaf) - 0.15:
					continue
				var frame := _frame(a_leaf, r)
				var size := lerpf(0.2, 0.11, along) * rng.randf_range(0.8, 1.2)
				_leaf(frame[0] + frame[1] * rng.randf_range(0.03, 0.07) + Vector3.UP * y, frame[1],
						frame[2], size, rng.randf() * TAU,
						IVY_DARK.lerp(IVY_LIGHT, rng.randf()) * lerpf(1.0, 0.85, along))
			y -= 0.13


## Folha em losango encostada na parede, com a ponta de baixo um pouco para fora.
func _leaf(center: Vector3, normal: Vector3, tangent: Vector3, size: float, spin: float,
		color: Color) -> void:
	var up := Vector3.UP
	var u := tangent * cos(spin) + up * sin(spin)
	var v := -tangent * sin(spin) + up * cos(spin)
	var points := [center + v * size, center - u * size * 0.6,
			center - v * size * 0.8 + normal * 0.03, center + u * size * 0.6]
	var face_normal := _normal_of(points)
	if face_normal.dot(normal) < 0.0:
		points.reverse()
		face_normal = -face_normal
	_face(points, face_normal, color, false)


## Tufos de capim nos topos de pedra descobertos (marcados pelos blocos ao serem montados).
func _tufts() -> void:
	var rng := _random("tufos")
	for spot in _tuft_spots:
		_tuft(rng, spot, 1.0)


## Um tufo: folhas finas de capim saindo de um ponto, cada uma inclinada para um lado.
func _tuft(rng: RandomNumberGenerator, at: Vector3, size: float) -> void:
	for k in rng.randi_range(5, 9):
		var spin := rng.randf() * TAU
		var out := Vector3(cos(spin), 0.0, sin(spin))
		var base := at + out * rng.randf_range(0.0, 0.08) - Vector3.UP * 0.02
		var height := rng.randf_range(0.18, 0.34) * size
		var tip := base + (Vector3.UP + out * rng.randf_range(0.2, 0.6)).normalized() * height
		var side := Vector3(-out.z, 0.0, out.x) * 0.035 * size
		_thin([base - side, tip, base + side], GRASS * rng.randf_range(0.85, 1.1))


## Flores do campo em moitas no pé da torre e da muralha: capim com cabecinhas coloridas.
func _flowers() -> void:
	var amount := float(p.flores)
	if amount <= 0.0:
		return
	var rng := _random("flores")
	var r := float(p.raio)
	for clump in roundi(amount * 7.0):
		var a := rng.randf() * TAU
		if _ang_dist(a, DOOR_ANGLE) < 0.35:
			continue
		var center := Vector3(cos(a), 0.0, sin(a)) * (r + rng.randf_range(0.4, 2.6))
		var color: Color = FLOWER_COLORS[rng.randi() % FLOWER_COLORS.size()]
		_tuft(rng, center, 0.9)
		for k in rng.randi_range(2, 5):
			var at := center + Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.35, 0.35))
			var height := rng.randf_range(0.22, 0.4)
			var head := at + Vector3.UP * height
			var lean := Vector3(rng.randf_range(-0.06, 0.06), 0.0, rng.randf_range(-0.06, 0.06))
			_thin([at - Vector3(0.015, 0.0, 0.0), head + lean, at + Vector3(0.015, 0.0, 0.0)],
					GRASS * 0.9)
			var petal := rng.randf_range(0.09, 0.13)
			var spin := rng.randf() * TAU
			var u := Vector3(cos(spin), 0.0, sin(spin)) * petal
			var w := Vector3(-sin(spin), 0.0, cos(spin)) * petal
			_thin([head + lean + u, head + lean + w, head + lean - u, head + lean - w],
					color * rng.randf_range(0.9, 1.05))


## Polígono fino visto dos dois lados (capim, caule, pétala): a normal sai da própria volta.
func _thin(points: Array, color: Color) -> void:
	var normal := _normal_of(points)
	_face(points, normal, color, true)


## Normal do polígono pela volta dos três primeiros pontos.
static func _normal_of(points: Array) -> Vector3:
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	return (b - a).cross(c - a).normalized()


# ---------- geometria ----------

## Caixa com chanfro: centro, tamanho nos eixos ex, ey, ez (unitários). Com `moss`, a face mais
## virada para cima fica verde. `bare_top` diz que nada fica em cima do bloco: ali pode nascer
## um tufo de grama.
func _block(center: Vector3, size: Vector3, ex: Vector3, ey: Vector3, ez: Vector3,
		moss: bool, bare_top := false) -> void:
	if _box_polygons.is_empty():
		_box_polygons = _make_box_polygons()
	_blocks += 1
	# Sorteios pelo número do bloco, sem gastar o sorteio da parte: ligar a vegetação não muda
	# a pedra.
	_tint = 0.86 + _hash01("tom") * 0.18
	_moss = moss
	_drip = _drip_part and _hash01("escorre") < float(p.musgo_escorrendo)
	if bare_top and _hash01("tufo") < (0.55 if moss else 0.25) * float(p.tufos):
		var up := ey if ey.y > 0.0 else -ey
		_tuft_spots.append(center + up * size.y * 0.5)
	var h := size * 0.5
	var b := minf(BEVEL, minf(h.x, minf(h.y, h.z)) * 0.4)
	var corners := PackedVector3Array()
	corners.resize(24)
	for c in 8:
		var s := Vector3(1.0 if c & 1 else -1.0, 1.0 if c & 2 else -1.0, 1.0 if c & 4 else -1.0)
		for axis in 3:
			var q := Vector3(s.x * (h.x - b), s.y * (h.y - b), s.z * (h.z - b))
			q[axis] = s[axis] * h[axis]
			corners[c * 3 + axis] = center + ex * q.x + ey * q.y + ez * q.z
	for polygon: PackedInt32Array in _box_polygons:
		var points := []
		for index in polygon:
			points.append(corners[index])
		_polygon(points, center)


func _hash01(part: String) -> float:
	return float(absi(hash([_seed, _blocks, part])) % 10000) / 10000.0


## Polígono plano com a face para longe de `inside`. Ganha uma cor só (pedra ou musgo vezes a
## sombra da face).
func _polygon(points: Array, inside: Vector3) -> void:
	var a: Vector3 = points[0]
	var normal := ((points[1] as Vector3) - a).cross((points[2] as Vector3) - a).normalized()
	var centroid := Vector3.ZERO
	for point: Vector3 in points:
		centroid += point
	centroid /= points.size()
	if normal.dot(centroid - inside) < 0.0:
		normal = -normal
		points.reverse()
	_face(points, normal, _shade(centroid, normal), false)


## Emite o polígono (anti-horário visto do lado de `normal`) com uma cor. `both_sides` emite
## também o verso, para folhas e capim, que são vistos dos dois lados.
func _face(points: Array, normal: Vector3, color: Color, both_sides: bool) -> void:
	# A Godot desenha a frente no sentido horário: a volta acima é anti-horária vista de fora.
	for i in range(1, points.size() - 1):
		for point: Vector3 in [points[0], points[i + 1], points[i]]:
			_emit(point, normal, color)
		if both_sides:
			for point: Vector3 in [points[0], points[i], points[i + 1]]:
				_emit(point, -normal, color)


## Os Packed*Array são copiados ao serem guardados numa variável, então cada parte (pedra ou
## vegetação) recebe o vértice direto.
func _emit(point: Vector3, normal: Vector3, color: Color) -> void:
	if _veg:
		_veg_vertices.append(point)
		_veg_normals.append(normal)
		_veg_colors.append(color)
	else:
		_vertices.append(point)
		_normals.append(normal)
		_colors.append(color)


## Cor da face: a sombra que o Blender assava, aproximada pela posição e pela normal.
func _shade(at: Vector3, normal: Vector3) -> Color:
	var base := MOSS if _moss and normal.y > 0.6 else STONE
	# Musgo escorrendo: as faces de lado dos blocos de baixo puxam para o verde, mais perto do chão.
	if _drip and absf(normal.y) < 0.5 and base == STONE:
		base = STONE.lerp(MOSS, 0.45 * clampf(1.0 - (at.y - Z0) / 1.8, 0.0, 1.0))
	var shade := _tint * 0.9
	shade *= lerpf(0.72, 1.0, clampf((at.y - Z0) / 1.5, 0.0, 1.0))
	if normal.y < -0.5:
		shade *= 0.62
	if _inside(at, normal):
		shade *= 0.42
	shade = pow(clampf(shade, 0.0, 1.0), 1.0 / 2.2)
	return Color(base.r * shade, base.g * shade, base.b * shade)


## A face é do lado de dentro da torre oca (parede vista por dentro ou o chão de dentro)?
func _inside(at: Vector3, normal: Vector3) -> bool:
	if at.y > _top + 0.5:
		return false
	var distance := _outline_distance(at)
	var r := _radius(at.y)
	if distance < r - _wall + 0.1:
		return true
	return distance < r and Vector3(normal.x, 0.0, normal.z).dot(_outward(at)) < -0.3


## Índices (canto * 3 + eixo) de cada polígono da caixa chanfrada. O ponto (canto, eixo) é o
## canto recuado pelo chanfro nos dois outros eixos.
static func _make_box_polygons() -> Array:
	var polygons := []
	var corner_with := func(values: Array) -> int:
		var c := 0
		for axis in 3:
			if values[axis] > 0:
				c |= 1 << axis
		return c
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for s in [-1, 1]:
			var loop := PackedInt32Array()
			for uv: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var values := [0, 0, 0]
				values[axis] = s
				values[u] = uv.x
				values[v] = uv.y
				loop.append(corner_with.call(values) * 3 + axis)
			polygons.append(loop)
	for a in 3:
		for c in range(a + 1, 3):
			var w := 3 - a - c
			for sa in [-1, 1]:
				for sc in [-1, 1]:
					var values := [0, 0, 0]
					values[a] = sa
					values[c] = sc
					values[w] = -1
					var low: int = corner_with.call(values)
					values[w] = 1
					var high: int = corner_with.call(values)
					polygons.append(PackedInt32Array([low * 3 + a, high * 3 + a, high * 3 + c,
							low * 3 + c]))
	for c in 8:
		polygons.append(PackedInt32Array([c * 3, c * 3 + 1, c * 3 + 2]))
	return polygons
