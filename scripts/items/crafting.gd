class_name Crafting
extends RefCounted
## Receitas e a fabricação, direto do inventário, seguindo o mapa de itens do usuário. O nível 0
## é feito na mão; o resto pede uma estação perto ("station"), que é uma peça da construção.

## Estações de trabalho: id -> nome na tela. Cada uma é uma peça da construção com o mesmo id de
## "station" (BuildPieces.DATA).
const STATIONS := {
	"workbench": "Bancada geral", "cutting_table": "Mesa de corte", "furnace": "Fornalha",
	"anvil": "Bigorna",
}

## Cada receita: o item que sai, quantos, o grupo na tela, os ingredientes (id -> quantidade),
## se não for feita na mão a estação ("station") e, em "tools", itens que precisam estar no
## inventário mas não se gastam (o pilão).
const RECIPES: Array[Dictionary] = [
	# Nível 0, na mão. O martelo fica aqui porque sem ele não se constrói nem a primeira bancada.
	{"result": "rope", "count": 1, "group": "Materiais", "needs": {"fiber": 3}},
	{"result": "wood_gear", "count": 1, "group": "Materiais", "needs": {"wood": 2}},
	{"result": "stone_axe", "count": 1, "group": "Ferramentas",
			"needs": {"stick": 2, "flint": 2, "rope": 1}},
	{"result": "stone_pickaxe", "count": 1, "group": "Ferramentas",
			"needs": {"stick": 2, "flint": 2, "rope": 1}},
	{"result": "stone_shovel", "count": 1, "group": "Ferramentas",
			"needs": {"stick": 2, "flint": 2, "rope": 1}},
	{"result": "hammer", "count": 1, "group": "Ferramentas", "needs": {"wood": 1, "stone": 2}},
	{"result": "campfire", "count": 1, "group": "Fogo", "needs": {"stick": 4, "stone": 4}},
	# Nível 1.
	{"result": "stone_saw", "count": 1, "group": "Bancada geral",
			"needs": {"stick": 2, "flint": 3, "rope": 1}, "station": "workbench"},
	{"result": "pestle", "count": 1, "group": "Bancada geral",
			"needs": {"stone": 2, "stick": 1}, "station": "workbench"},
	{"result": "bronze_mix", "count": 1, "group": "Bancada geral",
			"needs": {"copper_ore": 3, "tin_ore": 1}, "tools": ["pestle"], "station": "workbench"},
	{"result": "copper_axe", "count": 1, "group": "Bancada geral",
			"needs": {"copper_bar": 3, "stick": 2}, "station": "workbench"},
	{"result": "copper_pickaxe", "count": 1, "group": "Bancada geral",
			"needs": {"copper_bar": 3, "stick": 2}, "station": "workbench"},
	{"result": "iron_axe", "count": 1, "group": "Bancada geral",
			"needs": {"iron_bar": 3, "stick": 2}, "station": "workbench"},
	{"result": "iron_pickaxe", "count": 1, "group": "Bancada geral",
			"needs": {"iron_bar": 3, "stick": 2}, "station": "workbench"},
	{"result": "steel_axe", "count": 1, "group": "Bancada geral",
			"needs": {"steel_bar": 3, "stick": 2}, "station": "workbench"},
	{"result": "steel_pickaxe", "count": 1, "group": "Bancada geral",
			"needs": {"steel_bar": 3, "stick": 2}, "station": "workbench"},
	{"result": "plank", "count": 4, "group": "Mesa de corte", "needs": {"wood": 1},
			"station": "cutting_table"},
	{"result": "coal", "count": 1, "group": "Fornalha", "needs": {"wood": 1},
			"station": "furnace"},
	{"result": "copper_bar", "count": 1, "group": "Fornalha",
			"needs": {"copper_ore": 2, "coal": 1}, "station": "furnace"},
	{"result": "bronze_bar", "count": 1, "group": "Fornalha", "needs": {"bronze_mix": 1, "coal": 1},
			"station": "furnace"},
	{"result": "brick", "count": 1, "group": "Fornalha", "needs": {"clay": 1},
			"station": "furnace"},
	{"result": "glass", "count": 1, "group": "Fornalha", "needs": {"sand": 1},
			"station": "furnace"},
	{"result": "iron_bar", "count": 1, "group": "Fornalha", "needs": {"iron_ore": 2, "coal": 1},
			"station": "furnace"},
	{"result": "steel_bar", "count": 1, "group": "Fornalha", "needs": {"iron_bar": 2, "coal": 1},
			"station": "furnace"},
	# Bigorna: o mapa marca tudo dela como custo alto (as forjas do nível 2 fazem mais barato).
	{"result": "copper_plate", "count": 1, "group": "Bigorna", "needs": {"copper_bar": 2},
			"station": "anvil"},
	{"result": "iron_plate", "count": 1, "group": "Bigorna", "needs": {"iron_bar": 2},
			"station": "anvil"},
	{"result": "steel_plate", "count": 1, "group": "Bigorna", "needs": {"steel_bar": 2},
			"station": "anvil"},
	{"result": "nails", "count": 4, "group": "Bigorna", "needs": {"iron_bar": 1},
			"station": "anvil"},
	{"result": "iron_gear", "count": 1, "group": "Bigorna", "needs": {"iron_bar": 4},
			"station": "anvil"},
]


## A receita sai na estação `station` ("" é a mão)? Tudo o que se faz na mão também sai na
## bancada geral.
static func made_at(recipe: Dictionary, station: String) -> bool:
	var own: String = recipe.get("station", "")
	return own == station or (own == "" and station == "workbench")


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
	for id: String in recipe.get("tools", []):
		if inventory.count_of(id) == 0:
			lacking[id] = 1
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
