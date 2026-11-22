class_name Crafting
extends RefCounted
## Receitas e a fabricação, direto do inventário. A maioria é feita na mão; as de "station"
## precisam de uma estação perto (a fornalha é uma peça da construção).

## Estações de trabalho: id -> nome na tela.
const STATIONS := {"furnace": "Fornalha"}

## Cada receita: o item que sai, quantos, o grupo na tela, os ingredientes (id -> quantidade) e,
## se não for feita na mão, a estação ("station").
const RECIPES: Array[Dictionary] = [
	{"result": "hammer", "count": 1, "group": "Ferramentas", "needs": {"wood": 1, "stone": 2}},
	{"result": "wood_axe", "count": 1, "group": "Ferramentas", "needs": {"wood": 3}},
	{"result": "wood_pickaxe", "count": 1, "group": "Ferramentas", "needs": {"wood": 3}},
	{"result": "stone_axe", "count": 1, "group": "Ferramentas", "needs": {"wood": 2, "stone": 3}},
	{"result": "stone_pickaxe", "count": 1, "group": "Ferramentas",
			"needs": {"wood": 2, "stone": 3}},
	{"result": "iron_axe", "count": 1, "group": "Ferramentas", "needs": {"wood": 2, "iron_bar": 3}},
	{"result": "iron_pickaxe", "count": 1, "group": "Ferramentas",
			"needs": {"wood": 2, "iron_bar": 3}},
	{"result": "steel_axe", "count": 1, "group": "Ferramentas",
			"needs": {"wood": 2, "steel_bar": 3}},
	{"result": "steel_pickaxe", "count": 1, "group": "Ferramentas",
			"needs": {"wood": 2, "steel_bar": 3}},
	{"result": "plank", "count": 4, "group": "Materiais", "needs": {"wood": 1}},
	{"result": "stick", "count": 4, "group": "Materiais", "needs": {"wood": 1}},
	{"result": "stone_block", "count": 1, "group": "Materiais", "needs": {"stone": 2}},
	{"result": "coal", "count": 1, "group": "Fornalha", "needs": {"wood": 1},
			"station": "furnace"},
	{"result": "iron_bar", "count": 1, "group": "Fornalha", "needs": {"iron_ore": 2, "coal": 1},
			"station": "furnace"},
	{"result": "steel_bar", "count": 1, "group": "Fornalha", "needs": {"iron_bar": 2, "coal": 1},
			"station": "furnace"},
]


## Modo criativo: fabricar não gasta nada e não pede ingredientes. Quem liga e desliga é o
## menu do jogo (sessão UI).
static var creative := false


## O que falta no inventário para a receita: id -> quantidade. Vazio se dá para fazer (no modo
## criativo, sempre vazio).
static func missing(inventory: Inventory, recipe: Dictionary) -> Dictionary:
	var lacking := {}
	if creative:
		return lacking
	for id: String in recipe.needs:
		var short: int = recipe.needs[id] - inventory.count_of(id)
		if short > 0:
			lacking[id] = short
	return lacking


## Motivo para não poder fabricar agora, para a tela mostrar, ou "" se pode. `stations` são as
## estações perto do jogador (ids de STATIONS). O modo criativo não dispensa a estação.
static func blocker(inventory: Inventory, recipe: Dictionary, stations: Array = []) -> String:
	var station: String = recipe.get("station", "")
	if station != "" and not stations.has(station):
		return "Precisa de %s perto" % String(STATIONS[station]).to_lower()
	if not missing(inventory, recipe).is_empty():
		return "Falta material"
	if inventory.room_for(recipe.result) < recipe.count:
		return "Inventário cheio"
	return ""


## Gasta os ingredientes (menos no modo criativo) e guarda o resultado. Falso (e nada muda) se
## não puder.
static func craft(inventory: Inventory, recipe: Dictionary, stations: Array = []) -> bool:
	if blocker(inventory, recipe, stations) != "":
		return false
	for id: String in ({} if creative else recipe.needs):
		var taken := inventory.remove(id, recipe.needs[id])
		assert(taken, "Ingrediente sumiu no meio da receita: %s" % id)
	var left := inventory.add(recipe.result, recipe.count)
	assert(left == 0, "Sem espaço para %s depois de conferir" % recipe.result)
	return true
