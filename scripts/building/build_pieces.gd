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

## Medidas da parede de tamanho livre, em metros: mínimo e máximo do comprimento e da altura, e
## quanto o enchimento fica para dentro da moldura em cada face (a moldura fica rente às faces).
const SIZED_MIN := 0.5
const SIZED_MAX_LENGTH := 12.0
const SIZED_MAX_HEIGHT := 8.0
const PANEL_INSET := 0.05
## Placas de tamanho livre: a grossura do piso, quanto a fundação entra no chão abaixo da altura
## dela (para cobrir o desnível do terreno) e a altura padrão da fundação, em metros.
const FLOOR_THICK := 0.32
const BURY := 1.0
const FOUNDATION_HEIGHT := 1.0
## Telhado de tamanho livre: quanto ele passa da borda do retângulo esticado (o beiral, para
## cobrir as paredes), a grossura da placa e a altura padrão, em metros.
const OVERHANG := 0.3
const ROOF_THICK := 0.2
const ROOF_HEIGHT := LEVEL

## Quanto o baú cresce sobre o desenho dele (o usuário pediu maior).
const CHEST_SCALE := 1.35
## Vão da porta: meia largura e altura (2 m x 3,2 m: folga para a cápsula de 0,9 m passar sem
## raspar e para a câmera em primeira pessoa, a uns 2,9 m do chão, não entrar no batente).
const DOOR_HALF := 0.5
const DOOR_TOP := 2.0
## Vão da janela: meia largura, peitoril e topo (2 m x 1,68 m, peitoril a 1,28 m).
const WINDOW_HALF := 0.5
const WINDOW_BOTTOM := 0.8
const WINDOW_TOP := 1.85
## Vãos abertos na parede: a folga mínima entre dois vãos e entre o vão e a coluna da ponta, e a
## largura do batente em volta dele, em metros.
const OPENING_GAP := 0.4
## Menor largura e altura do vão.
const OPENING_MIN := 0.6
const OPENING_TRIM := 0.16

const GROUPS: Array[String] = ["Base", "Aberturas", "Telhado e escada", "Estações e móveis"]
## Escada: a altura mínima, a largura e mais ou menos a altura de cada degrau, em metros. A
## altura vai até o comprimento (45°, o máximo que o jogador sobe).
const RISE_MIN := 0.5
const STAIRS_WIDTH := 2.0
const STEP_HEIGHT := 0.3
## Largura mínima e máxima da escada e quantos degraus ela pode ter.
const STAIRS_WIDTH_MIN := 1.0
const STAIRS_WIDTH_MAX := 8.0
const STEPS_MIN := 2
const STEPS_MAX := 40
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
## "opening" é a ferramenta que abre um vão desse tipo numa parede pronta, onde o jogador mirar; o
## formato da parede guarda os vãos ("openings", cada um {"kind", "x" do meio, "y" do pé}).
## "insert" é a peça que entra num vão desse tipo.
## "tilts" (o pilar) fica em pé ou deitado, começa como "upright" diz e tem a grossura "thick"
## (em unidades de desenho).
##
## "sized" é a peça de tamanho livre, esticada com o mouse (Builder): "wall" é uma linha com
## altura, o formato {"length", "height"}; "slab" é um retângulo no chão (piso e fundação), o
## formato {"length" no X, "width" no Z} e, na fundação ("raise", a altura máxima), "height", o
## quanto o topo fica acima do ponto mirado. "roof" é o telhado (piso no chão do retângulo, como a placa), o formato
## {"length" ao longo do beiral (X), "width" na subida (Z), "height" da subida}; "ridge" sobe dos
## dois lados até a cumeeira no meio, e o beiral da frente (+Z) pode ficar em outra altura,
## "front" acima do de trás (ridge_front). "post" é o pilar, o formato {"length", "upright"}
## (em pé, o comprimento é a altura). "stairs" é a escada, o formato {"length" no chão, "height"
## da subida, "width" opcional}, subindo ao longo do +Z. O custo é "per_m2" itens do material por
## metro quadrado (da face da parede, do chão da placa, da rampa da escada) ou "per_m" por metro
## (do pilar). Sem formato, cada peça tem a forma padrão.
const DATA := {
	"foundation": {"name": "Fundação",
			"description": "Base maciça do tamanho que você esticar: clique num canto, estique até "
					+ "o canto oposto, clique, suba a altura acima do chão e clique de novo.",
			"group": "Base", "per_m2": 0.24, "sized": "slab", "raise": 2.0,
			"footprint": Vector2(CELL, CELL)},
	"floor": {"name": "Piso",
			"description": "Piso do tamanho que você esticar: clique num canto e no canto oposto. "
					+ "Vai no chão ou no alto das paredes.",
			"group": "Base", "per_m2": 0.12, "sized": "slab", "footprint": Vector2(CELL, CELL)},
	"wall": {"name": "Parede",
			"description": "Parede do tamanho que você esticar: clique no começo, estique o "
					+ "comprimento, clique, suba a altura e clique de novo. As pontas encaixam "
					+ "nas de outras paredes.",
			"group": "Base", "per_m2": 0.2, "sized": "wall", "footprint": Vector2(CELL, 0.0)},
	"pillar": {"name": "Pilar",
			"description": "Coluna ou viga do tamanho que você esticar. Em pé: clique e suba ou "
					+ "desça a altura (embaixo de um piso, desce até o chão). Deitada: clique numa "
					+ "ponta e estique até a outra. Vai no chão, em cima e embaixo das peças e na "
					+ "face das paredes.",
			"group": "Base", "per_m": 0.5, "sized": "post", "tilts": true, "upright": true,
			"thick": 0.3},
	"wall_door": {"name": "Vão de porta",
			"description": "Abre um vão de porta numa parede pronta: clique num canto no pé da "
					+ "parede e estique a largura e a altura. Depois pode receber uma porta.",
			"group": "Aberturas", "items": {}, "material": "wood", "opening": "door"},
	"wall_window": {"name": "Vão de janela",
			"description": "Abre um vão de janela numa parede pronta: clique num canto e estique "
					+ "até o canto oposto. Depois pode receber uma janela.",
			"group": "Aberturas", "items": {}, "material": "wood", "opening": "window"},
	"door": {"name": "Porta",
			"description": "Entra num vão de porta. Sem o martelo, clique nela para abrir e fechar.",
			"group": "Aberturas", "insert": "door", "items": {"plank": 4, "stick": 2},
			"material": "wood"},
	"window": {"name": "Janela", "description": "Grade com folhas que entra num vão de janela.",
			"group": "Aberturas", "insert": "window", "items": {"plank": 2, "stick": 2},
			"material": "wood"},
	"roof": {"name": "Telhado",
			"description": "Uma água do tamanho que você esticar: clique num canto, estique até o "
					+ "canto oposto, clique, suba a altura e clique de novo. Sobe para longe de "
					+ "você; T vira o lado que sobe. Os cantos encaixam nas quinas do topo das "
					+ "paredes.",
			"group": "Telhado e escada", "per_m2": 0.15, "sized": "roof"},
	"roof_ridge": {"name": "Cumeeira",
			"description": "Telhado de duas águas do tamanho que você esticar, com a cumeeira no "
					+ "meio: clique num canto, no canto oposto e suba a altura. T vira a direção "
					+ "da cumeeira.",
			"group": "Telhado e escada", "per_m2": 0.15, "sized": "roof", "ridge": true},
	"gable": {"name": "Oitão",
			"description": "Parede em triângulo para fechar embaixo da cumeeira: clique numa "
					+ "ponta, estique o comprimento, clique, suba a altura do meio e clique de novo. "
					+ "As pontas encaixam nas do topo das paredes.",
			"group": "Telhado e escada", "per_m2": 0.2, "sized": "wall"},
	"stairs": {"name": "Escada",
			"description": "Escada do tamanho que você esticar: clique no pé, estique até onde ela "
					+ "chega, clique, suba a altura e clique de novo; acerta sozinha o topo da peça "
					+ "à frente. Ou clique na borda de uma fundação ou piso e mire no chão: ela "
					+ "desce até lá.",
			"group": "Telhado e escada", "per_m2": 0.25, "sized": "stairs"},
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
	"anvil": {"name": "Bigorna",
			"description": "Estação de ferraria: perto dela, o craft bate chapas, pregos e "
					+ "engrenagens de ferro.",
			"group": "Estações e móveis", "items": {"iron_bar": 5, "stone": 10, "wood_gear": 2},
			"material": "stone", "footprint": Vector2(CELL * 0.5, CELL * 0.25),
			"station": "anvil"},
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


## Peça de tamanho livre, esticada com o mouse.
static func is_sized(id: String) -> bool:
	return info(id).has("sized")


## "wall" ou "slab", ou "" na peça de tamanho fixo.
static func sized_kind(id: String) -> String:
	return info(id).get("sized", "")


## Comprimento, largura e altura da peça de tamanho livre. Sem formato, os de uma parede inteira,
## de uma célula de piso e da fundação padrão; a altura do piso é a grossura dele.
static func sized_length(form: Dictionary) -> float:
	return form.get("length", CELL)


static func sized_width(form: Dictionary) -> float:
	return form.get("width", CELL)


static func sized_height(id: String, form: Dictionary) -> float:
	match id:
		"wall", "stairs":
			return form.get("height", WALL_HEIGHT)
		"roof", "roof_ridge", "gable":
			return form.get("height", ROOF_HEIGHT)
		"foundation":
			return form.get("height", FOUNDATION_HEIGHT)
	return FLOOR_THICK


## Na cumeeira, a altura do beiral da frente (+Z) acima do de trás (a origem).
static func ridge_front(form: Dictionary) -> float:
	return form.get("front", 0.0)


## Largura da escada.
static func stairs_width(form: Dictionary) -> float:
	return form.get("width", STAIRS_WIDTH)


## Quantos degraus a escada tem: os escolhidos ("steps" no formato) ou um a cada STEP_HEIGHT da
## altura.
static func stairs_steps(form: Dictionary) -> int:
	if form.has("steps"):
		return form.steps
	return clampi(roundi(sized_height("stairs", form) / STEP_HEIGHT), STEPS_MIN, STEPS_MAX)


## A fundação escolhe a altura; o piso tem a grossura fixa.
static func raises(id: String) -> bool:
	return info(id).has("raise")


## Tamanho no chão de uma base (fundação ou piso): x no comprimento, y na largura.
static func base_footprint(id: String, form: Dictionary) -> Vector2:
	if sized_kind(id) == "slab":
		return Vector2(sized_length(form), sized_width(form))
	return info(id).footprint


## As medidas da peça de tamanho livre, para o jogador: "3,5 × 4 m".
static func size_text(id: String, form: Dictionary) -> String:
	var length := _meters(sized_length(form))
	match sized_kind(id):
		"wall":
			return "%s × %s m" % [length, _meters(sized_height(id, form))]
		"post":
			return "%s m" % length
		"stairs":
			return "%s m, %s m de altura, %s m de largura\n%d degraus" % [length,
					_meters(sized_height(id, form)), _meters(stairs_width(form)), stairs_steps(form)]
		"roof":
			var text := "%s × %s m, %s m de altura" % [length, _meters(sized_width(form)),
					_meters(sized_height(id, form))]
			if absf(ridge_front(form)) > 0.001:
				text += "\nbeirais com %s m de diferença" % _meters(absf(ridge_front(form)))
			return text
	var text := "%s × %s m" % [length, _meters(sized_width(form))]
	if raises(id):
		text += ", %s m de altura" % _meters(sized_height(id, form))
	return text


static func _meters(value: float) -> String:
	return String.num(snappedf(value, 0.01)).trim_suffix(".0").replace(".", ",")


static func is_insert(id: String) -> bool:
	return info(id).has("insert")


## Os vãos abertos na parede, pelo formato dela.
static func openings(form: Dictionary) -> Array:
	return form.get("openings", [])


## Largura e altura com que a porta e a janela foram desenhadas, em metros (o vão sem "w" e "h",
## dos saves de antes do tamanho livre).
static func opening_size(kind: String) -> Vector2:
	if kind == "door":
		return Vector2(DOOR_HALF * 2.0 * SCALE.x, DOOR_TOP * SCALE.y)
	return Vector2(WINDOW_HALF * 2.0 * SCALE.x, (WINDOW_TOP - WINDOW_BOTTOM) * SCALE.y)


## A altura do pé do vão em que a porta e a janela foram desenhadas (a porta no chão).
static func opening_bottom(kind: String) -> float:
	return 0.0 if kind == "door" else WINDOW_BOTTOM * SCALE.y


## Largura e altura do vão, escolhidas pelo jogador ("w" e "h").
static func opening_dims(opening: Dictionary) -> Vector2:
	var size := opening_size(opening.kind)
	return Vector2(opening.get("w", size.x), opening.get("h", size.y))


## O formato da porta ou janela que entra no vão: o tamanho dele.
static func insert_form(opening: Dictionary) -> Dictionary:
	var dims := opening_dims(opening)
	return {"w": dims.x, "h": dims.y}


## O retângulo do vão na face da parede: x ao longo dela, y para cima.
static func opening_rect(opening: Dictionary) -> Rect2:
	var size := opening_dims(opening)
	return Rect2(opening.x - size.x * 0.5, opening.y, size.x, size.y)


## Altura das vigas de cima e de baixo da parede.
static func wall_beam(height: float) -> float:
	return minf(0.32, height * 0.25)


## O fantasma do vão: uma caixa do tamanho `size`, um pouco mais grossa que a parede para
## aparecer nas duas faces, com a origem no meio do pé. Muda enquanto estica: sem cache.
static func opening_ghost(size: Vector2) -> ArrayMesh:
	return _build_mesh([_box(Vector3(size.x, size.y, THICK + 0.1), Vector3(0, size.y * 0.5, 0),
			"main")], TONES.wood)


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


## Itens gastos ao colocar: id do item -> quantidade. Na peça de tamanho livre, pela área do
## formato (pelo menos 1).
static func cost(id: String, material: String, form := {}) -> Dictionary:
	var piece := info(id)
	if piece.has("items"):
		return piece.items
	if piece.has("per_m"):
		return {MATERIALS[material].item: maxi(1, ceili(sized_length(form) * piece.per_m - 0.001))}
	if piece.has("per_m2"):
		var area := sized_length(form) * sized_width(form)
		match sized_kind(id):
			"wall":
				# O oitão é um triângulo: metade do retângulo.
				area = sized_length(form) * sized_height(id, form) * (0.5 if id == "gable" else 1.0)
			"stairs":
				area = Vector2(sized_length(form), sized_height(id, form)).length() \
						* stairs_width(form)
			"roof":
				# A área inclinada: na cumeeira, duas águas de meia largura, cada uma subindo do
				# beiral dela.
				var height := sized_height(id, form)
				if info(id).has("ridge"):
					var run := sized_width(form) * 0.5
					area = sized_length(form) * (Vector2(run, height).length()
							+ Vector2(run, height - ridge_front(form)).length())
				else:
					area = sized_length(form) * Vector2(sized_width(form), height).length()
		return {MATERIALS[material].item: maxi(1, ceili(area * piece.per_m2 - 0.001))}
	return {MATERIALS[material].item: piece.cost}


## A malha da peça, montada uma vez por peça e material (a de tamanho livre, a cada formato).
static func mesh(id: String, material: String, form := {}) -> ArrayMesh:
	var tone := material_of(id, material)
	# A de tamanho livre muda a cada quadro enquanto estica: não vai para o cache.
	if is_sized(id):
		return _build_mesh(parts(id, form), TONES[tone])
	var key := "%s/%s" % [id, tone]
	if is_insert(id):
		# A porta e a janela no tamanho do vão.
		key += "/%s" % [form]
	if not _meshes.has(key):
		if MODELS.has(id):
			var model: Array = MODELS[id]
			_meshes[key] = PropMeshes._merged(model[0], model[1], model[2], Color.WHITE)
			_meshes[key].surface_set_material(0, material())
		else:
			_meshes[key] = _build_mesh(parts(id, form), TONES[tone])
	return _meshes[key]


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
			var size: Vector3 = part.size
			size = (size - Vector3.ONE * margin * 2.0).max(size * 0.5)
			if part.has("corners"):
				var block := ConvexPolygonShape3D.new()
				block.points = PackedVector3Array(part.corners)
				list.append([block, Transform3D.IDENTITY])
				continue
			if part.get("wedge", false):
				var wedge := ConvexPolygonShape3D.new()
				wedge.points = PackedVector3Array(_wedge_corners(size * 0.5))
				list.append([wedge, _part_transform(part)])
				continue
			var box := BoxShape3D.new()
			box.size = size
			list.append([box, _part_transform(part)])
	return list


## As caixas da peça em metros: tamanho, centro, inclinação em volta do eixo X (telhado,
## escada), tom de cor, se colide ("solid") e se aparece ("visual"). Porta: no espaço da
## dobradiça.
static func parts(id: String, form := {}) -> Array[Dictionary]:
	if MODELS.has(id):
		return _model_parts(id)
	if info(id).has("opening"):
		# A ferramenta do vão aparece como uma parede inteira com um vão no meio.
		var kind: String = info(id).opening
		return _wall_parts({"openings": [{"kind": kind, "x": 0.0, "y": opening_bottom(kind)}]})
	if id == "gable":
		return _gable_parts(form)
	if sized_kind(id) == "wall":
		return _wall_parts(form)
	if sized_kind(id) == "slab":
		return _slab_parts(id, form)
	if sized_kind(id) == "post":
		return _post_parts(id, form)
	if sized_kind(id) == "stairs":
		return _stairs_parts(form)
	if sized_kind(id) == "roof":
		return _roof_parts(id, form)
	var list := _design_parts(id)
	var scale := SCALE
	if is_insert(id) and form.has("w"):
		# Esticadas do tamanho em que foram desenhadas até o do vão.
		var drawn := opening_size(info(id).insert)
		scale *= Vector3(form.w / drawn.x, form.h / drawn.y, 1.0)
	for part in list:
		part.at *= scale
		part.size *= scale
	return list


## A parede de tamanho livre, já em metros: a origem no meio da base, o comprimento ao longo do
## X. Colide o corpo inteiro menos os vãos; no desenho, a moldura (colunas das pontas e vigas de
## cima e de baixo) tem a grossura da parede e fica rente às faces, e o enchimento fica um pouco
## para dentro. A coluna é quadrada e centrada na ponta: onde duas paredes se encontram em quina,
## ela fecha o canto de fora e as faces de fora ficam alinhadas. Cada vão tem um batente claro em
## volta, e o de janela um peitoril.
static func _wall_parts(form: Dictionary) -> Array[Dictionary]:
	var length := sized_length(form)
	var height := sized_height("wall", form)
	var beam := wall_beam(height)
	var holes: Array[Rect2] = []
	for opening: Dictionary in openings(form):
		holes.append(opening_rect(opening))
	var list: Array[Dictionary] = []
	# O corpo vai em faixas entre as bordas dos vãos: em cada faixa, de baixo a cima menos os vãos
	# que passam por ela.
	var cuts: Array[float] = [-length * 0.5, length * 0.5]
	for hole in holes:
		cuts.append_array([hole.position.x, hole.end.x])
	cuts.sort()
	for k in cuts.size() - 1:
		var x0 := cuts[k]
		var x1 := cuts[k + 1]
		if x1 - x0 < 0.001:
			continue
		var middle := (x0 + x1) * 0.5
		var crossing := holes.filter(func(hole: Rect2) -> bool:
				return hole.position.x < middle and middle < hole.end.x)
		crossing.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y < b.position.y)
		var spans: Array[Vector2] = []
		var y := 0.0
		for hole: Rect2 in crossing:
			spans.append(Vector2(y, hole.position.y))
			y = hole.end.y
		spans.append(Vector2(y, height))
		for span in spans:
			if span.y - span.x < 0.001:
				continue
			var at := Vector3(middle, (span.x + span.y) * 0.5, 0)
			list.append(_box(Vector3(x1 - x0, span.y - span.x, THICK), at, "main", true, false))
			list.append(_box(Vector3(x1 - x0, span.y - span.x, THICK - PANEL_INSET * 2.0), at,
					"main", false))
		# A viga de baixo para no vão de porta.
		if spans[0].y - spans[0].x > 0.001:
			list.append(_box(Vector3(x1 - x0, beam, THICK), Vector3(middle, beam * 0.5, 0), "dark",
					false))
	var fill: Array = form.get("fill", [])
	for x: float in [-length * 0.5, length * 0.5]:
		# A coluna da ponta sobe junto com o enchimento que chega nela.
		var top := height
		for piece: Array in fill:
			for end in 2:
				if absf(piece[end * 3] - x) < 0.01:
					top = maxf(top, minf(piece[end * 3 + 1], piece[end * 3 + 2]))
		list.append(_box(Vector3(THICK, top, THICK), Vector3(x, top * 0.5, 0), "dark", false))
	list.append(_box(Vector3(length, beam, THICK), Vector3(0, height - beam * 0.5, 0), "dark",
			false))
	# Embaixo de um telhado, o enchimento sobe do topo até a face de baixo dele
	# (Builder.roof_fill). Colide, mas fica fora da conferência de invasão: o telhado expandido
	# ou mais baixo não pode ser barrado pelo enchimento feito para o formato antigo.
	for piece: Array in fill:
		list.append(_block(_fill_corners(piece, height, THICK * 0.5), "main", true, false))
		list.append(_block(_fill_corners(piece, height, THICK * 0.5 - PANEL_INSET), "main",
				false, true))
	var trim := OPENING_TRIM
	var depth := THICK + 0.08
	for hole in holes:
		for x: float in [hole.position.x - trim * 0.5, hole.end.x + trim * 0.5]:
			list.append(_box(Vector3(trim, hole.size.y, depth), Vector3(x, hole.get_center().y, 0),
					"light", false))
		list.append(_box(Vector3(hole.size.x + trim * 2.0, trim, depth),
				Vector3(hole.get_center().x, hole.end.y + trim * 0.5, 0), "light", false))
		if hole.position.y > 0.001:
			list.append(_box(Vector3(hole.size.x + trim * 2.0 + 0.08, 0.13, THICK + 0.24),
					Vector3(hole.get_center().x, hole.position.y - 0.065, 0), "light", false))
	return list


## Piso ou fundação de tamanho livre, já em metros: a origem no meio do topo, o comprimento no X
## e a largura no Z, com as faces rentes à borda (a parede da borda fica rente a elas). A
## fundação desce a altura dela mais BURY, com o tampo de tábuas ou lajes por cima; o piso é uma
## placa com as juntas das tábuas no topo e vigotas por baixo.
static func _slab_parts(id: String, form: Dictionary) -> Array[Dictionary]:
	var length := sized_length(form)
	var width := sized_width(form)
	var list: Array[Dictionary] = []
	if id == "foundation":
		var total := sized_height(id, form) + BURY
		list.append(_box(Vector3(length, total, width), Vector3(0, -total * 0.5, 0), "dark", true,
				false))
		list.append(_box(Vector3(length, 0.2, width), Vector3(0, -0.1, 0), "main", false))
		list.append(_box(Vector3(length, total - 0.2, width), Vector3(0, -0.2 - (total - 0.2) * 0.5,
				0), "dark", false))
		return list
	list.append(_box(Vector3(length, FLOOR_THICK, width), Vector3(0, -FLOOR_THICK * 0.5, 0),
			"main"))
	# As tábuas correm ao longo da largura (Z), ou do comprimento (X) com "across" no formato: o
	# desenho é feito com as tábuas no Z e, no outro sentido, os eixos X e Z trocam.
	var across: bool = form.get("across", false)
	var span := width if across else length
	var run := length if across else width
	var lines: Array[Dictionary] = []
	# Juntas das tábuas a cada metro.
	var x := -span * 0.5 + 1.0
	while x < span * 0.5 - 0.1:
		lines.append(_box(Vector3(0.05, 0.02, run), Vector3(x, 0.01, 0), "dark", false))
		x += 1.0
	# Vigotas nas pontas e a cada 2,5 m, por baixo, no mesmo sentido das tábuas.
	var beams := maxi(1, ceili((span - 0.6) / 2.5))
	for i in beams + 1:
		var at := lerpf(-span * 0.5 + 0.2, span * 0.5 - 0.2, float(i) / beams)
		lines.append(_box(Vector3(0.26, 0.3, run), Vector3(at, -FLOOR_THICK - 0.15, 0), "dark",
				false))
	for part in lines:
		if across:
			part.size = Vector3(part.size.z, part.size.y, part.size.x)
			part.at = Vector3(part.at.z, part.at.y, part.at.x)
		list.append(part)
	return list


## O oitão, já em metros: um triângulo com a base ao longo do X (a origem no meio dela) e o bico
## no meio, na altura do formato. Colide a cunha inteira; no desenho, a cunha fica um pouco para
## dentro, com a viga de baixo e o montante do meio na grossura da parede.
static func _gable_parts(form: Dictionary) -> Array[Dictionary]:
	var length := sized_length(form)
	var height := sized_height("gable", form)
	var list: Array[Dictionary] = []
	var body := _box(Vector3(length, height, THICK), Vector3(0, height * 0.5, 0), "main", true,
			false)
	body.wedge = true
	list.append(body)
	var panel := _box(Vector3(length, height, THICK - PANEL_INSET * 2.0),
			Vector3(0, height * 0.5, 0), "main", false)
	panel.wedge = true
	list.append(panel)
	var beam := wall_beam(height)
	list.append(_box(Vector3(length, beam, THICK), Vector3(0, beam * 0.5, 0), "dark", false))
	# O montante vai até onde o triângulo ainda tem a largura dele.
	var post := height * (1.0 - THICK / length) - beam
	if post > 0.05:
		list.append(_box(Vector3(THICK, post, THICK), Vector3(0, beam + post * 0.5, 0), "dark",
				false))
	return list


## Telhado de tamanho livre, já em metros: a origem no meio do retângulo, na altura do beiral; a
## água sobe ao longo do +Z de -width/2 até width/2 (na cumeeira, dos dois lados até o meio, com o
## beiral da frente a ridge_front acima da origem), passando OVERHANG da borda, com fileiras de
## telhas por cima.
static func _roof_parts(id: String, form: Dictionary) -> Array[Dictionary]:
	var length := sized_length(form)
	var width := sized_width(form)
	var height := sized_height(id, form)
	var list: Array[Dictionary] = []
	if info(id).has("ridge"):
		_add_roof_slope(list, length, -width * 0.5, 0.0, height, false)
		_add_roof_slope(list, length, width * 0.5, 0.0, height, false, ridge_front(form))
		# As placas se encontram por baixo na cumeeira, e por cima fica um V entre as pontas
		# delas: a peça da cumeeira enche o V até onde os topos das duas águas se cruzam.
		var half := width * 0.5
		var back := Vector2(half, height).normalized()
		var front := Vector2(half, height - ridge_front(form)).normalized()
		var back_corner := Vector2(-back.y, back.x) * ROOF_THICK
		var front_corner := Vector2(front.y, front.x) * ROOF_THICK
		# Os topos: o de trás sobe na direção `back`, o da frente na `front` espelhada.
		var climb := front_corner - back_corner
		var cross := Vector2(-front.x, front.y)
		var t := (climb.x * cross.y - climb.y * cross.x) / (back.x * cross.y - back.y * cross.x)
		var apex := back_corner + back * t
		var ends := (length + OVERHANG * 2.0) * 0.5
		var cap: Array[Vector3] = []
		for x: float in [-ends, ends]:
			for point: Vector2 in [Vector2.ZERO, front_corner, back_corner, apex]:
				cap.append(Vector3(x, height + point.y, point.x))
		list.append(_block(cap, "dark", false, true))
	else:
		_add_roof_slope(list, length, -width * 0.5, width * 0.5, height, true)
	return list


## Uma água: a placa que sobe da borda em z = `low` (no beiral, na altura `base`) até z = `high`
## com a altura `height`, com a face de baixo nessa linha, mais o beiral na ponta baixa (e na alta, se
## `both_ends`). Telhas em fileiras ao longo do X.
static func _add_roof_slope(list: Array[Dictionary], length: float, low: float, high: float,
		height: float, both_ends: bool, base := 0.0) -> void:
	var run := high - low
	var climb := height - base
	var slope := Vector2(absf(run), climb).length()
	# Inclinação em volta de X que leva o +Z da caixa a apontar da ponta baixa para a alta.
	var tilt := -atan2(climb, absf(run)) * signf(run)
	var basis := Basis(Vector3.RIGHT, tilt)
	var up := basis.y
	var along := basis.z * signf(run)
	var extra := OVERHANG * (2.0 if both_ends else 1.0)
	var middle := Vector3(0, (base + height) * 0.5, (low + high) * 0.5)
	if not both_ends:
		middle -= along * OVERHANG * 0.5
	var plate := Vector3(length + OVERHANG * 2.0, ROOF_THICK, slope + extra)
	list.append(_box(plate, middle + up * ROOF_THICK * 0.5, "main", true, true, tilt))
	var rows := maxi(2, floori((slope + extra) / 0.7))
	for k in rows:
		var offset := lerpf(-0.5, 0.5, (k + 0.5) / rows) * (slope + extra - 0.2)
		list.append(_box(Vector3(plate.x + 0.04, 0.05, 0.12), middle + along * offset
				+ up * (ROOF_THICK + 0.025), "dark", false, true, tilt))


## Pilar de tamanho livre, já em metros: em pé, a origem no meio do pé; deitado (a viga), no meio
## da face de baixo, com o comprimento no X. Capitéis claros nas pontas.
static func _post_parts(id: String, form: Dictionary) -> Array[Dictionary]:
	var length := sized_length(form)
	var side := section(id)
	var cap := Vector3(side + 0.16, 0.19, side + 0.16)
	var list: Array[Dictionary] = []
	if is_upright(id, form):
		list.append(_box(Vector3(side, length, side), Vector3(0, length * 0.5, 0), "dark"))
		for y: float in [0.1, length - 0.1]:
			list.append(_box(cap, Vector3(0, y, 0), "light", false))
		return list
	list.append(_box(Vector3(length, side, side), Vector3(0, side * 0.5, 0), "dark"))
	for x: float in [-length * 0.5 + 0.1, length * 0.5 - 0.1]:
		list.append(_box(Vector3(cap.y, cap.x, cap.z), Vector3(x, side * 0.5, 0), "light", false))
	return list


## Escada de tamanho livre, já em metros: a origem no meio da borda do pé, subindo ao longo do +Z
## até o comprimento, com a largura no X. Os degraus aparecem e contam na conferência; quem colide
## é uma rampa invisível pelo meio dos degraus, para o jogador subir deslizando (o
## CharacterBody3D não sobe degrau).
static func _stairs_parts(form: Dictionary) -> Array[Dictionary]:
	var run := sized_length(form)
	var rise := sized_height("stairs", form)
	var width := stairs_width(form)
	var steps := stairs_steps(form)
	var step := rise / steps
	var depth := run / steps
	var list: Array[Dictionary] = []
	for i in steps:
		var top := step * (i + 1)
		var middle := Vector3(0, top * 0.5, depth * (i + 0.5))
		var block := _box(Vector3(width, top, depth), middle, "main" if i % 2 == 0 else "light",
				false)
		block.check = true
		list.append(block)
	var slope := atan2(rise, run)
	var basis := Basis(Vector3.RIGHT, -slope)
	var length := Vector2(run, rise).length()
	# O topo da rampa passa no meio da altura dos degraus.
	var center := Vector3(0, rise * 0.5 + step * 0.5, run * 0.5)
	list.append(_box(Vector3(width, 0.3, length), center - basis.y * 0.15, "main", true, false,
			-slope))
	list[-1].check = false
	# Longarinas dos lados, por baixo da diagonal dos degraus.
	for x: float in [-width * 0.5 + 0.06, width * 0.5 - 0.06]:
		list.append(_box(Vector3(0.12, 0.25, length - 0.12), Vector3(x, rise * 0.5, run * 0.5)
				- basis.y * 0.13, "dark", false, true, -slope))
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


static func _design_parts(id: String) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	match id:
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
		"anvil":
			# Provisória, até o modelo do Blender: cepo, cintura, mesa com o chifre no -X e o
			# tampo claro. Cerca de 1,3 x 1 x 0,6 m no jogo, com a frente para -Z.
			list.append(_box(Vector3(0.66, 0.62, 0.3), Vector3(-0.04, 0.31, 0), "dark", true, false))
			list.append(_box(Vector3(0.36, 0.3, 0.26), Vector3(0, 0.15, 0), "dark", false))
			list.append(_box(Vector3(0.18, 0.14, 0.14), Vector3(0, 0.37, 0), "main", false))
			list.append(_box(Vector3(0.5, 0.12, 0.2), Vector3(0, 0.5, 0), "main", false))
			list.append(_box(Vector3(0.5, 0.02, 0.2), Vector3(0, 0.57, 0), "light", false))
			list.append(_box(Vector3(0.16, 0.08, 0.1), Vector3(-0.33, 0.52, 0), "main", false))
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


## Um pedaço do enchimento da parede, [x0, y atrás, y na frente, x1, y atrás, y na frente] (as
## alturas nas faces, a THICK / 2 do meio), como os oito cantos de _block entre `bottom` e o
## topo, com as faces a `half` do meio.
static func _fill_corners(piece: Array, bottom: float, half: float) -> Array[Vector3]:
	var corners: Array[Vector3] = []
	for end in 2:
		var x: float = piece[end * 3]
		for up in 2:
			for side in 2:
				var z := half * (side * 2.0 - 1.0)
				var y := bottom
				if up == 1:
					y = lerpf(piece[end * 3 + 1], piece[end * 3 + 2], (z + THICK * 0.5) / THICK)
				corners.append(Vector3(x, y, z))
	return corners


## Um bloco pelos oito cantos, na ordem x * 4 + y * 2 + z (0 do lado negativo, 1 do positivo).
## Fica fora da conferência de invasão ("check").
static func _block(corners: Array[Vector3], tone: String, solid: bool, visual: bool) -> Dictionary:
	var low := corners[0]
	var high := corners[0]
	for corner in corners:
		low = low.min(corner)
		high = high.max(corner)
	var part := _box(high - low, (low + high) * 0.5, tone, solid, visual)
	part.corners = corners
	part.check = false
	return part


static func _box(size: Vector3, at: Vector3, tone: String, solid := true, visual := true,
		tilt := 0.0) -> Dictionary:
	return {"size": size, "at": at, "tone": tone, "solid": solid, "visual": visual, "tilt": tilt,
			"check": solid}


static func _part_transform(part: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, part.tilt), part.at)


static func _build_mesh(list: Array[Dictionary], tones: Dictionary) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Dictionary in list:
		if part.visual and part.has("corners"):
			_add_block(tool, part.corners, tones[part.tone])
		elif part.visual and part.get("wedge", false):
			_add_wedge(tool, _part_transform(part), part.size * 0.5, tones[part.tone])
		elif part.visual:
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


## Os seis cantos da cunha ("wedge") com a meia medida `half`: o triângulo no plano XY (a base
## embaixo, o bico em cima no meio), na frente e atrás.
static func _wedge_corners(half: Vector3) -> Array[Vector3]:
	var corners: Array[Vector3] = []
	for z: float in [-half.z, half.z]:
		corners.append_array([Vector3(-half.x, -half.y, z), Vector3(half.x, -half.y, z),
				Vector3(0, half.y, z)])
	return corners


## As faces da cunha: os dois triângulos, a base e as duas rampas.
static func _add_wedge(tool: SurfaceTool, place: Transform3D, half: Vector3, color: Color) -> void:
	var c := _wedge_corners(half)
	var slope := Vector2(half.y * 2.0, half.x).normalized()
	var faces := [
		[[c[3], c[4], c[5]], Vector3(0, 0, 1)],
		[[c[0], c[1], c[2]], Vector3(0, 0, -1)],
		[[c[0], c[1], c[4], c[3]], Vector3(0, -1, 0)],
		[[c[0], c[2], c[5], c[3]], Vector3(-slope.x, slope.y, 0)],
		[[c[1], c[2], c[5], c[4]], Vector3(slope.x, slope.y, 0)],
	]
	for face: Array in faces:
		var points: Array = face[0]
		var normal: Vector3 = face[1]
		var world_normal := (place.basis * normal).normalized()
		for k in range(1, points.size() - 1):
			var a: Vector3 = points[0]
			var b: Vector3 = points[k]
			var d: Vector3 = points[k + 1]
			# Na Godot a frente do triângulo gira no sentido horário: o produto vetorial aponta para
			# dentro.
			if (b - a).cross(d - a).dot(normal) > 0.0:
				var swap := b
				b = d
				d = swap
			for point: Vector3 in [a, b, d]:
				tool.set_color(color)
				tool.set_normal(world_normal)
				tool.add_vertex(place * point)


## As faces do bloco de _block: cada uma pelos cantos em volta dela. Face sem área (o bloco que
## afina até uma ponta) fica de fora.
static func _add_block(tool: SurfaceTool, corners: Array, color: Color) -> void:
	var center := Vector3.ZERO
	for corner: Vector3 in corners:
		center += corner / corners.size()
	for face: Array in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4],
			[1, 3, 7, 5]]:
		var points: Array[Vector3] = []
		var middle := Vector3.ZERO
		for k: int in face:
			points.append(corners[k])
			middle += corners[k] * 0.25
		var normal := (points[2] - points[0]).cross(points[3] - points[1])
		if normal.length() < 0.000001:
			continue
		normal = normal.normalized()
		if normal.dot(middle - center) < 0.0:
			normal = -normal
		for triangle: Array in [[0, 1, 2], [0, 2, 3]]:
			var a := points[triangle[0]]
			var b := points[triangle[1]]
			var d := points[triangle[2]]
			var turn := (b - a).cross(d - a)
			if turn.length() < 0.000001:
				continue
			# Na Godot a frente do triângulo gira no sentido horário.
			if turn.dot(normal) > 0.0:
				var swap := b
				b = d
				d = swap
			for point: Vector3 in [a, b, d]:
				tool.set_color(color)
				tool.set_normal(normal)
				tool.add_vertex(point)


## O mesmo prop_toon das rochas e da torre, com o contorno só na silhueta (sem uma linha em
## cada tábua e viga).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/prop_toon.gdshader")
		_material.set_shader_parameter("silhouette_only", true)
	return _material
