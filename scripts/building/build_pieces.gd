class_name BuildPieces
extends RefCounted
## As peças que o jogador constrói: nome, custo, encaixe, malha e colisão. Cada peça é feita de
## caixas (algumas inclinadas, como o telhado) que viram uma malha só, com cor por vértice no
## prop_toon; as estações vêm do Blender (MODELS). A origem de toda peça fica no "nível" dela: o
## topo da fundação e do piso, o pé da parede, a borda baixa do telhado. É esse ponto que encaixa nos níveis da grade.
##
## As peças são desenhadas em "unidades de desenho" (célula e parede de 2,5) e crescem por SCALE
## ao virar malha e colisão, com uma escala no chão (X e Z) e outra na altura (Y): mudar o
## tamanho de tudo é mudar só SCALE. A porta e a janela têm medidas próprias, para continuarem
## no tamanho do jogador (cápsula de 1,8 m).

## Quanto as peças crescem das unidades de desenho para metros, em cada eixo.
const SCALE := Vector3(2.0, 1.6, 2.0)
## Lado de uma célula da grade (5 m) e altura de uma parede (4 m), em metros.
const CELL := 2.5 * SCALE.x
const WALL_HEIGHT := 2.5 * SCALE.y
## Passo da altura na grade: meia parede, para meia parede e telhado empilharem.
const LEVEL := 1.25 * SCALE.y
## Espessura da parede, em metros (o pilar encosta na face dela).
const THICK := 0.2 * SCALE.z
## Camada de física só das peças (a 5), além da 1 do terreno, para o jogador pisar nelas.
const PIECE_LAYER := 16

## Quanto o baú cresce sobre o desenho dele (o usuário pediu maior).
const CHEST_SCALE := 1.35
## Medidas de desenho (multiplicadas por SCALE no fim).
const D_CELL := 2.5
const D_HEIGHT := 2.5
const D_LEVEL := 1.25
const D_THICK := 0.2
## Vão da porta: meia largura e altura (2 m x 3,2 m: folga para a cápsula de 0,9 m passar sem
## raspar e para a câmera em primeira pessoa, a uns 2,9 m do chão, não entrar no batente).
const DOOR_HALF := 0.5
const DOOR_TOP := 2.0
## Vão da janela: meia largura, peitoril e topo (2 m x 1,68 m, peitoril a 1,28 m).
const WINDOW_HALF := 0.5
const WINDOW_BOTTOM := 0.8
const WINDOW_TOP := 1.85
## Dobradiça da porta, no espaço da parede com vão de porta, em metros.
const DOOR_HINGE := Vector3(-DOOR_HALF * SCALE.x, 0.0, 0.0)

const GROUPS: Array[String] = ["Base", "Aberturas", "Telhado e escada", "Meias peças",
		"Estações e móveis"]
## Escada: a altura vai de RISE_MIN a RISE_MAX (45°, o máximo que o jogador sobe), e cada
## degrau tem mais ou menos STEP_HEIGHT.
const RISE_MIN := 0.5
const RISE_MAX := CELL
const STEP_HEIGHT := 0.3
const MATERIALS := {
	"wood": {"name": "Madeira", "adjective": "de madeira", "item": "plank"},
	"stone": {"name": "Pedra", "adjective": "de pedra", "item": "stone_block"},
}
## Cores (sRGB) de cada material: o corpo, a estrutura (vigas, colunas) e os acabamentos.
const TONES := {
	"wood": {"main": Color(0.74, 0.56, 0.37), "dark": Color(0.47, 0.32, 0.2),
			"light": Color(0.85, 0.7, 0.5)},
	"stone": {"main": Color(0.68, 0.69, 0.72), "dark": Color(0.48, 0.49, 0.54),
			"light": Color(0.8, 0.81, 0.83)},
}

## Cada peça: nome, descrição, grupo do menu e o custo em unidades do material escolhido ("cost") ou em
## itens fixos ("items", para porta, janela e estações, que têm material próprio: "material").
## As estações com modelo do Blender estão em MODELS.
## "station" é a estação de craft da peça (Crafting.STATIONS); "chest" ganha um Inventory próprio.
## "footprint" é o tamanho no chão (x ao longo da peça, z na espessura); uma medida pequena
## (parede, pilar) encaixa na linha da grade em vez do meio da célula.
## "opening" marca a parede com vão; "insert" é a peça que entra num vão desse tipo. "lift" deixa
## escolher a altura (Builder.lift) até esse máximo, em metros. "tilts" (o pilar) fica em pé ou
## deitado, começa como "upright" diz, encosta na face das paredes e tem a grossura "thick" (em
## unidades de desenho).
##
## O formato ("form") muda a forma de algumas peças: {"upright": bool} levanta ou deita o pilar, e {"rise": metros} é a altura da escada. Sem formato, cada peça tem a forma padrão.
const DATA := {
	"foundation": {"name": "Fundação",
			"description": "Base maciça que nivela a construção no terreno. A primeira pode subir "
					+ "acima do chão.",
			"group": "Base", "cost": 6, "footprint": Vector2(CELL, CELL), "lift": 2.0},
	"floor": {"name": "Piso",
			"description": "Piso de uma célula. Vai no meio da célula, no chão ou no alto das paredes.",
			"group": "Base", "cost": 3, "footprint": Vector2(CELL, CELL)},
	"wall": {"name": "Parede",
			"description": "Parede inteira. Encaixa nas linhas da grade, na borda do piso.",
			"group": "Base", "cost": 4, "footprint": Vector2(CELL, 0.0)},
	"pillar": {"name": "Pilar",
			"description": "Coluna em pé nas quinas da grade ou deitada nas linhas. Também vai na "
					+ "face das paredes.",
			"group": "Base", "cost": 2, "footprint": Vector2(CELL, 0.0), "tilts": true,
			"upright": true, "thick": 0.3, "lift": WALL_HEIGHT},
	"wall_door": {"name": "Parede com vão de porta",
			"description": "Parede com um vão. Pode ficar aberto ou receber uma porta.",
			"group": "Aberturas", "cost": 3, "footprint": Vector2(CELL, 0.0), "opening": "door"},
	"wall_window": {"name": "Parede com vão de janela",
			"description": "Parede com um vão no alto. Pode ficar aberto ou receber uma janela.",
			"group": "Aberturas", "cost": 3, "footprint": Vector2(CELL, 0.0), "opening": "window"},
	"door": {"name": "Porta",
			"description": "Entra no vão de porta. Sem o martelo, clique nela para abrir e fechar.",
			"group": "Aberturas", "insert": "door", "items": {"plank": 4, "stick": 2},
			"material": "wood"},
	"window": {"name": "Janela", "description": "Grade com folhas que entra no vão de janela.",
			"group": "Aberturas", "insert": "window", "items": {"plank": 2, "stick": 2},
			"material": "wood"},
	"roof": {"name": "Telhado",
			"description": "Uma água do telhado: sobe meia parede ao longo da célula.",
			"group": "Telhado e escada", "cost": 4, "footprint": Vector2(CELL, CELL)},
	"roof_ridge": {"name": "Cumeeira",
			"description": "Topo do telhado, com as duas águas. Fecha o encontro dos telhados.",
			"group": "Telhado e escada", "cost": 4, "footprint": Vector2(CELL, CELL)},
	"stairs": {"name": "Escada",
			"description": "Sobe ao longo da célula até o topo da peça à frente (ou uma parede).",
			"group": "Telhado e escada", "cost": 5, "footprint": Vector2(CELL, CELL)},
	"half_wall": {"name": "Meia parede",
			"description": "Parede da metade da altura: muretas, parapeitos e apoio do telhado.",
			"group": "Meias peças", "cost": 2, "footprint": Vector2(CELL, 0.0)},
	"half_floor": {"name": "Meio piso",
			"description": "Metade de uma célula de piso, para sacadas e detalhes.",
			"group": "Meias peças", "cost": 2, "footprint": Vector2(CELL, CELL * 0.5)},
	"workbench": {"name": "Bancada geral",
			"description": "Estação de trabalho: perto dela, o craft faz as ferramentas e peças "
					+ "básicas.",
			"group": "Estações e móveis", "items": {"wood": 6, "stone": 4, "rope": 2},
			"material": "wood", "footprint": Vector2(CELL * 0.5, CELL * 0.25),
			"station": "workbench"},
	"cutting_table": {"name": "Mesa de corte",
			"description": "Estação de serraria: perto dela, o craft corta troncos em tábuas e "
					+ "peças de madeira.",
			"group": "Estações e móveis", "items": {"wood": 8, "stone_saw": 1, "wood_gear": 2},
			"material": "wood", "footprint": Vector2(CELL, CELL * 0.25),
			"station": "cutting_table"},
	"furnace": {"name": "Fornalha",
			"description": "Estação de fundição: perto dela, o craft faz carvão e barras de ferro e "
					+ "aço.",
			"group": "Estações e móveis", "items": {"stone": 12, "clay": 6}, "material": "stone",
			"footprint": Vector2(CELL, CELL * 0.5), "station": "furnace"},
	"chest": {"name": "Baú",
			"description": "Guarda até %d pilhas de itens. Sem o martelo, clique nele para abrir."
					% Inventory.CHEST_SIZE,
			"group": "Estações e móveis", "items": {"plank": 8}, "material": "wood",
			"footprint": Vector2(CELL * 0.5, CELL * 0.5), "chest": true},
}

## As estações feitas no Blender (fontes/estacoes_anime): a cena, o padrão dos nós e a altura real
## do topo, para PropMeshes._merged montar uma malha só com a cor no vértice. Em metros, com a
## frente para -Z e a base em y = 0, como as outras peças.
const MODELS := {
	"workbench": [preload("res://models/bancada_geral.glb"), "Bancada_*", 1.612],
	"cutting_table": [preload("res://models/mesa_de_corte.glb"), "MesaCorte_*", 1.549],
	"furnace": [preload("res://models/fornalha.glb"), "Fornalha_*", 3.651],
}

static var _meshes := {}
static var _material: ShaderMaterial


static func info(id: String) -> Dictionary:
	assert(DATA.has(id), "Peça desconhecida: %s" % id)
	return DATA[id]


static func is_insert(id: String) -> bool:
	return info(id).has("insert")


## O material da peça: o próprio (porta, janela, estações) ou o escolhido no menu.
static func material_of(id: String, chosen: String) -> String:
	return info(id).get("material", chosen)


## Pilar em pé, pelo formato (ou o jeito padrão da peça).
static func is_upright(id: String, form: Dictionary) -> bool:
	return form.get("upright", info(id).get("upright", false))


## Grossura do pilar, em metros, de face a face.
static func section(id: String) -> float:
	return info(id).thick * SCALE.z


## Porta e janela não têm material: são sempre de madeira.
static func display_name(id: String, material: String) -> String:
	var piece := info(id)
	if piece.has("material"):
		return piece.name
	return "%s %s" % [piece.name, MATERIALS[material].adjective]


## Itens gastos ao colocar: id do item -> quantidade.
static func cost(id: String, material: String) -> Dictionary:
	var piece := info(id)
	if piece.has("items"):
		return piece.items
	return {MATERIALS[material].item: piece.cost}


## A malha da peça, montada uma vez por peça, material e formato.
static func mesh(id: String, material: String, form := {}) -> ArrayMesh:
	var tone := material_of(id, material)
	var key := "%s/%s/%s" % [id, tone, _form_key(form)]
	if not _meshes.has(key):
		if MODELS.has(id):
			var model: Array = MODELS[id]
			_meshes[key] = PropMeshes._merged(model[0], model[1], model[2], Color.WHITE)
			_meshes[key].surface_set_material(0, material())
		else:
			_meshes[key] = _build_mesh(parts(id, form), TONES[tone])
	return _meshes[key]


static func _form_key(form: Dictionary) -> String:
	return "%s/%.2f" % [form.get("upright", "-"), form.get("rise", 0.0)]


## As formas de colisão da peça: [BoxShape3D, Transform3D] no espaço dela. Com `margin` > 0
## cada caixa perde essa medida de cada lado (até a metade do tamanho, nas bem finas), para
## conferir se a peça invade outra sem contar o simples encosto. A folga é a mesma para todas
## as caixas: encolher em proporção deixava as colunas estreitas da parede com vão tocando a
## parede vizinha na quina.
static func shapes(id: String, margin := 0.0, form := {}) -> Array:
	var list := []
	for part: Dictionary in parts(id, form):
		# Na conferência valem as caixas marcadas com "check" (na escada, os degraus no lugar da
		# rampa, que entra meio degrau no chão e na peça embaixo dela).
		if part.check if margin > 0.0 else part.solid:
			var box := BoxShape3D.new()
			var size: Vector3 = part.size
			box.size = (size - Vector3.ONE * margin * 2.0).max(size * 0.5)
			list.append([box, _part_transform(part)])
	return list


## As caixas da peça em metros: tamanho, centro, inclinação em volta do eixo X (telhado,
## escada), tom de cor, se colide ("solid") e se aparece ("visual"). Porta: no espaço da
## dobradiça.
static func parts(id: String, form := {}) -> Array[Dictionary]:
	if MODELS.has(id):
		return _model_parts(id)
	var list := _design_parts(id, form)
	for part in list:
		part.at *= SCALE
		if part.tilt == 0.0:
			part.size *= SCALE
			continue
		# Caixa inclinada (telhado, escada): esticar a altura muda a inclinação. O comprimento
		# segue a direção esticada e a espessura guarda a área do corte, para as faces de cima
		# e de baixo continuarem no mesmo plano da peça esticada.
		var along: Vector3 = Basis(Vector3.RIGHT, part.tilt).z * SCALE
		var stretch := along.length()
		part.tilt = atan2(-along.y, along.z)
		part.size = Vector3(part.size.x * SCALE.x, part.size.y * SCALE.y * SCALE.z / stretch,
				part.size.z * stretch)
	return list


## Colisão das estações do Blender, já em metros e sem desenho (a malha é o modelo). Os enfeites
## miúdos ficam de fora: ferramentas em cima do tampo, os degraus e o carvão da fornalha.
static func _model_parts(id: String) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	match id:
		"workbench":
			# Tampo a 1 m, com as pernas e o caixote embaixo.
			list.append(_box(Vector3(2.33, 1.0, 1.0), Vector3(0, 0.5, 0), "main", true, false))
		"cutting_table":
			# Tampo a 0,95 m, o disco da serra acima dele e o volante da manivela na ponta -X.
			list.append(_box(Vector3(2.63, 0.95, 1.03), Vector3(0, 0.475, 0), "main", true, false))
			list.append(_box(Vector3(0.1, 0.6, 0.8), Vector3(-0.28, 1.25, 0), "main", true, false))
			list.append(_box(Vector3(0.24, 1.0, 1.0), Vector3(-1.43, 0.5, 0), "main", true, false))
		"furnace":
			# Corpo de pedra, a chaminé por cima e o barril de carvão no +X.
			list.append(_box(Vector3(1.92, 2.9, 1.66), Vector3(0, 1.45, 0.01), "main", true, false))
			list.append(_box(Vector3(1.1, 0.75, 1.1), Vector3(0, 3.27, 0.01), "main", true, false))
			list.append(_box(Vector3(0.66, 0.68, 0.66), Vector3(1.25, 0.34, -0.55), "main", true,
					false))
		_:
			assert(false, "Estação sem colisão: %s" % id)
	return list


static func _design_parts(id: String, form: Dictionary) -> Array[Dictionary]:
	var h := D_HEIGHT
	var edge := D_CELL * 0.5
	var list: Array[Dictionary] = []
	match id:
		"foundation":
			list.append(_box(Vector3(D_CELL, 1.5, D_CELL), Vector3(0, -0.75, 0), "dark", true, false))
			list.append(_box(Vector3(D_CELL, 1.3, D_CELL), Vector3(0, -0.85, 0), "dark", false))
			list.append(_box(Vector3(D_CELL + 0.06, 0.2, D_CELL + 0.06), Vector3(0, -0.1, 0), "main",
					false))
		"floor", "half_floor":
			var depth := D_CELL if id == "floor" else D_CELL * 0.5
			list.append(_box(Vector3(D_CELL, 0.2, depth), Vector3(0, -0.1, 0), "main"))
			for x: float in [-0.625, 0.0, 0.625]:
				list.append(_box(Vector3(0.03, 0.01, depth), Vector3(x, 0.005, 0), "dark", false))
			for x: float in [-0.9, 0.9]:
				list.append(_box(Vector3(0.16, 0.2, depth), Vector3(x, -0.3, 0), "dark", false))
		"wall", "half_wall":
			var height := h if id == "wall" else D_LEVEL
			list.append(_box(Vector3(D_CELL, height, D_THICK), Vector3(0, height * 0.5, 0), "main",
					true, false))
			_add_frame(list, height)
			list.append(_panel(-1.01, 1.01, 0.16, height - 0.2))
		"wall_door":
			var gap := DOOR_HALF
			list.append(_solid(-edge, -gap, 0.0, h))
			list.append(_solid(gap, edge, 0.0, h))
			list.append(_solid(-gap, gap, DOOR_TOP, h))
			_add_frame(list, h, gap)
			list.append(_panel(-1.01, -gap, 0.16, h - 0.2))
			list.append(_panel(gap, 1.01, 0.16, h - 0.2))
			list.append(_panel(-gap, gap, DOOR_TOP, h - 0.2))
			for x: float in [-gap - 0.04, gap + 0.04]:
				list.append(_box(Vector3(0.08, DOOR_TOP, 0.24), Vector3(x, DOOR_TOP * 0.5, 0), "light",
						false))
			list.append(_box(Vector3(gap * 2.0 + 0.16, 0.1, 0.24), Vector3(0, DOOR_TOP + 0.05, 0),
					"light", false))
		"wall_window":
			var half := WINDOW_HALF
			var bottom := WINDOW_BOTTOM
			var top := WINDOW_TOP
			list.append(_solid(-edge, -half, 0.0, h))
			list.append(_solid(half, edge, 0.0, h))
			list.append(_solid(-half, half, 0.0, bottom))
			list.append(_solid(-half, half, top, h))
			_add_frame(list, h)
			list.append(_panel(-1.01, -half, 0.16, h - 0.2))
			list.append(_panel(half, 1.01, 0.16, h - 0.2))
			list.append(_panel(-half, half, 0.16, bottom))
			list.append(_panel(-half, half, top, h - 0.2))
			list.append(_box(Vector3(half * 2.0 + 0.2, 0.08, 0.32), Vector3(0, bottom - 0.02, 0),
					"light", false))
			for x: float in [-half - 0.04, half + 0.04]:
				list.append(_box(Vector3(0.08, top - bottom, 0.24), Vector3(x, (bottom + top) * 0.5, 0),
						"light", false))
			list.append(_box(Vector3(half * 2.0 + 0.16, 0.08, 0.24), Vector3(0, top + 0.04, 0),
					"light", false))
		"pillar":
			# Em pé, da altura de uma parede, ou deitado ao longo do X; capitéis nas pontas.
			if is_upright(id, form):
				list.append(_box(Vector3(0.3, h, 0.3), Vector3(0, h * 0.5, 0), "dark"))
				for y: float in [0.06, h - 0.06]:
					list.append(_box(Vector3(0.38, 0.12, 0.38), Vector3(0, y, 0), "light", false))
			else:
				list.append(_box(Vector3(D_CELL, 0.3, 0.3), Vector3(0, 0.15, 0), "dark"))
				for x: float in [-edge + 0.06, edge - 0.06]:
					list.append(_box(Vector3(0.12, 0.38, 0.38), Vector3(x, 0.15, 0), "light", false))
		"roof":
			_add_slope(list, -edge, 0.0, edge, D_LEVEL)
		"roof_ridge":
			_add_slope(list, -edge, 0.0, 0.0, D_LEVEL * 0.5)
			_add_slope(list, edge, 0.0, 0.0, D_LEVEL * 0.5)
			list.append(_box(Vector3(D_CELL + 0.1, 0.12, 0.24), Vector3(0, D_LEVEL * 0.5 + 0.08, 0),
					"dark", false))
		"stairs":
			_add_stairs(list, form.get("rise", WALL_HEIGHT) / SCALE.y)
		"chest":
			# Caixa com tampa, duas cintas e o fecho virado para o -Z, de frente para quem coloca.
			# Desenhada pequena e ampliada por CHEST_SCALE (cerca de 2 x 1 x 1,3 m no jogo).
			var chest: Array[Dictionary] = [
				_box(Vector3(0.74, 0.47, 0.49), Vector3(0, 0.235, 0), "main", true, false),
				_box(Vector3(0.7, 0.35, 0.45), Vector3(0, 0.175, 0), "main", false),
				_box(Vector3(0.74, 0.12, 0.49), Vector3(0, 0.41, 0), "light", false),
				_box(Vector3(0.74, 0.04, 0.49), Vector3(0, 0.02, 0), "dark", false),
				_box(Vector3(0.05, 0.48, 0.5), Vector3(-0.22, 0.24, 0), "dark", false),
				_box(Vector3(0.05, 0.48, 0.5), Vector3(0.22, 0.24, 0), "dark", false),
				_box(Vector3(0.08, 0.1, 0.02), Vector3(0, 0.33, -0.25), "dark", false),
			]
			for part in chest:
				part.size *= CHEST_SCALE
				part.at *= CHEST_SCALE
			list.append_array(chest)
		"door":
			# Folha de tábuas com duas travessas de cada lado e a maçaneta.
			var width := DOOR_HALF * 2.0 - 0.04
			var tall := DOOR_TOP - 0.04
			list.append(_box(Vector3(width, tall, 0.08), Vector3(DOOR_HALF, tall * 0.5, 0), "main"))
			for y: float in [0.4, tall - 0.4]:
				for z: float in [-0.055, 0.055]:
					list.append(_box(Vector3(width - 0.1, 0.12, 0.03), Vector3(DOOR_HALF, y, z), "dark",
							false))
			for z: float in [-0.08, 0.08]:
				list.append(_box(Vector3(0.05, 0.12, 0.05), Vector3(width - 0.08, 0.66, z), "light",
						false))
		"window":
			# Grade em cruz e as duas folhas abertas para fora.
			var half := WINDOW_HALF
			var tall := WINDOW_TOP - WINDOW_BOTTOM
			var middle := (WINDOW_TOP + WINDOW_BOTTOM) * 0.5
			list.append(_box(Vector3(half * 2.0, tall, 0.06), Vector3(0, middle, 0), "dark", true,
					false))
			list.append(_box(Vector3(0.06, tall, 0.06), Vector3(0, middle, 0), "dark", false))
			list.append(_box(Vector3(half * 2.0, 0.06, 0.06), Vector3(0, middle, 0), "dark", false))
			for x: float in [-half - 0.03, half + 0.03]:
				list.append(_box(Vector3(0.04, tall - 0.02, half), Vector3(x, middle, 0.1 + half * 0.5),
						"main", false))
		_:
			assert(false, "Peça sem forma: %s" % id)
	return list


static func _box(size: Vector3, at: Vector3, tone: String, solid := true, visual := true,
		tilt := 0.0) -> Dictionary:
	return {"size": size, "at": at, "tone": tone, "solid": solid, "visual": visual, "tilt": tilt,
			"check": solid}


## Colisão de um retângulo da parede (de x0 a x1, de y0 a y1), sem desenho.
static func _solid(x0: float, x1: float, y0: float, y1: float) -> Dictionary:
	return _box(Vector3(x1 - x0, y1 - y0, D_THICK), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0),
			"main", true, false)


## Enchimento da parede entre as colunas e vigas, só desenho.
static func _panel(x0: float, x1: float, y0: float, y1: float) -> Dictionary:
	return _box(Vector3(x1 - x0, y1 - y0, D_THICK), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0),
			"main", false)


## Colunas nas pontas, viga de cima e viga de baixo (cortada no vão da porta, se houver).
static func _add_frame(list: Array[Dictionary], height: float, door_gap := 0.0) -> void:
	var edge := D_CELL * 0.5
	for x: float in [-edge + 0.12, edge - 0.12]:
		list.append(_box(Vector3(0.24, height, 0.26), Vector3(x, height * 0.5, 0), "dark", false))
	list.append(_box(Vector3(D_CELL, 0.2, 0.26), Vector3(0, height - 0.1, 0), "dark", false))
	if door_gap == 0.0:
		list.append(_box(Vector3(D_CELL, 0.16, 0.26), Vector3(0, 0.08, 0), "dark", false))
		return
	var side := edge - door_gap
	for x: float in [-(door_gap + side * 0.5), door_gap + side * 0.5]:
		list.append(_box(Vector3(side, 0.16, 0.26), Vector3(x, 0.08, 0), "dark", false))


## Uma água do telhado: placa inclinada que sobe de (z0, y0) a (z1, y1), com três fileiras de
## telhas por cima.
static func _add_slope(list: Array[Dictionary], z0: float, y0: float, z1: float, y1: float) -> void:
	var run := z1 - z0
	var rise := y1 - y0
	var length := Vector2(run, rise).length()
	# Inclinação em volta de X que leva o +Z da caixa a apontar de (z0, y0) para (z1, y1).
	var tilt := -atan2(rise, absf(run)) * signf(run)
	var basis := Basis(Vector3.RIGHT, tilt)
	var up := basis.y
	var along := basis.z * signf(run)
	var middle := Vector3(0, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var thick := 0.14
	list.append(_box(Vector3(D_CELL + 0.1, thick, length + 0.12), middle + up * thick * 0.5, "main",
			true, true, tilt))
	for step: float in [-0.3, 0.05, 0.4]:
		var at := middle + along * (step * length) + up * (thick + 0.02)
		list.append(_box(Vector3(D_CELL + 0.12, 0.04, 0.1), at, "dark", false, true, tilt))


## Degraus subindo da borda da célula até `rise` (em unidades de desenho), e uma rampa invisível
## pelo meio dos degraus para o jogador subir deslizando (o CharacterBody3D não sobe degrau).
static func _add_stairs(list: Array[Dictionary], rise: float) -> void:
	# Pelo menos oito: na escada baixa os degraus ficam rasos, e a rampa pouco passa da célula.
	var steps := maxi(8, roundi(rise * SCALE.y / STEP_HEIGHT))
	var step := rise / steps
	var run := D_CELL / steps
	for i in steps:
		var top := step * (i + 1)
		var z0 := -D_CELL * 0.5 + run * i
		list.append(_box(Vector3(2.2, top, run), Vector3(0, top * 0.5, z0 + run * 0.5),
				"main" if i % 2 == 0 else "light", false))
		# Na conferência, o degrau para a meia espessura de parede das pontas da célula: a
		# parede fica no meio da linha e entra nela, e a escada pode encostar nas duas.
		var inner := D_CELL * 0.5 - D_THICK * 0.5
		var a := maxf(z0, -inner)
		var b := minf(z0 + run, inner)
		if b > a:
			var check := _box(Vector3(2.2, top, b - a), Vector3(0, top * 0.5, (a + b) * 0.5),
					"main", false, false)
			check.check = true
			list.append(check)
	var slope := atan2(rise, D_CELL)
	var basis := Basis(Vector3.RIGHT, -slope)
	var length := Vector2(D_CELL, rise).length()
	# A linha do meio dos degraus passa pelo meio da altura meio degrau antes do centro.
	var middle := Vector3(0, rise * 0.5, -run * 0.5)
	var ramp := _box(Vector3(2.2, 0.3, length), middle - basis.y * 0.15, "main", true, false, -slope)
	ramp.check = false
	list.append(ramp)
	# Longarinas dos lados, por baixo da diagonal dos degraus e dentro da célula.
	for x: float in [-1.15, 1.15]:
		list.append(_box(Vector3(0.12, 0.25, length - 0.12), Vector3(x, rise * 0.5, 0)
				- basis.y * 0.13, "dark", false, true, -slope))


static func _part_transform(part: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, part.tilt), part.at)


static func _build_mesh(list: Array[Dictionary], tones: Dictionary) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Dictionary in list:
		if part.visual:
			_add_box(tool, _part_transform(part), part.size * 0.5, tones[part.tone])
	tool.set_material(material())
	return tool.commit()


## Seis faces da caixa, com a normal de cada uma. Na Godot a frente do triângulo é a que gira no
## sentido horário.
static func _add_box(tool: SurfaceTool, place: Transform3D, half: Vector3, color: Color) -> void:
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := normal.cross(u)
			var center := normal * half
			u *= half
			v *= half
			var corners := [center - u - v, center + u - v, center + u + v, center - u + v]
			var world_normal := (place.basis * normal).normalized()
			for k: int in [0, 2, 1, 0, 3, 2]:
				tool.set_color(color)
				tool.set_normal(world_normal)
				tool.add_vertex(place * corners[k])


## O mesmo prop_toon das rochas e da torre, com o contorno só na silhueta (sem uma linha em
## cada tábua e viga).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/prop_toon.gdshader")
		_material.set_shader_parameter("silhouette_only", true)
	return _material
