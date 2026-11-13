class_name Crafting
extends RefCounted
## Receitas e a fabricação. Por enquanto tudo é feito na mão, direto do inventário: bancada e
## fornalha vêm quando o minério puder ser obtido.

## Cada receita: o item que sai, quantos, o grupo na tela e os ingredientes (id -> quantidade).
## A barra de aço vai pedir carvão quando ele existir.
const RECIPES: Array[Dictionary] = [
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
	{"result": "iron_bar", "count": 1, "group": "Materiais", "needs": {"iron_ore": 2}},
	{"result": "steel_bar", "count": 1, "group": "Materiais", "needs": {"iron_bar": 2}},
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


## Motivo para não poder fabricar agora, para a tela mostrar, ou "" se pode.
static func blocker(inventory: Inventory, recipe: Dictionary) -> String:
	if not missing(inventory, recipe).is_empty():
		return "Falta material"
	if inventory.room_for(recipe.result) < recipe.count:
		return "Inventário cheio"
	return ""


## Gasta os ingredientes (menos no modo criativo) e guarda o resultado. Falso (e nada muda) se
## não puder.
static func craft(inventory: Inventory, recipe: Dictionary) -> bool:
	if blocker(inventory, recipe) != "":
		return false
	for id: String in ({} if creative else recipe.needs):
		var taken := inventory.remove(id, recipe.needs[id])
		assert(taken, "Ingrediente sumiu no meio da receita: %s" % id)
	var left := inventory.add(recipe.result, recipe.count)
	assert(left == 0, "Sem espaço para %s depois de conferir" % recipe.result)
	return true
