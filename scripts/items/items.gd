class_name Items
extends RefCounted
## Todos os itens do jogo. A chave é o id usado no inventário e no código.

## id -> nome na tela, descrição curta e quantos cabem numa pilha. Ferramentas têm também
## "tool" (o que elas cortam, veja Harvester) e "power" (dano de cada golpe; a mão é 1).
## O minério e as barras ainda não podem ser obtidos no mundo.
const DATA := {
	"wood": {"name": "Madeira", "description": "Tora cortada de árvore.", "stack": 50},
	"stone": {"name": "Pedra", "description": "Pedaço de rocha.", "stack": 50},
	"iron_ore": {"name": "Minério de ferro", "description": "Rocha com ferro, para fundir.",
			"stack": 50},
	"iron_bar": {"name": "Barra de ferro", "description": "Ferro fundido do minério.",
			"stack": 50},
	"steel_bar": {"name": "Barra de aço", "description": "Ferro refinado, mais duro.",
			"stack": 50},
	"wood_axe": {"name": "Machado de madeira", "description": "Corta árvores um pouco mais rápido.",
			"stack": 1, "tool": "axe", "power": 1.5},
	"stone_axe": {"name": "Machado de pedra", "description": "Corta árvores mais rápido.",
			"stack": 1, "tool": "axe", "power": 2.0},
	"iron_axe": {"name": "Machado de ferro", "description": "Corta árvores bem mais rápido.",
			"stack": 1, "tool": "axe", "power": 3.0},
	"steel_axe": {"name": "Machado de aço", "description": "Derruba árvores quase de uma vez.",
			"stack": 1, "tool": "axe", "power": 4.0},
	"wood_pickaxe": {"name": "Picareta de madeira",
			"description": "Quebra pedras um pouco mais rápido.", "stack": 1, "tool": "pickaxe",
			"power": 1.5},
	"stone_pickaxe": {"name": "Picareta de pedra", "description": "Quebra pedras mais rápido.",
			"stack": 1, "tool": "pickaxe", "power": 2.0},
	"iron_pickaxe": {"name": "Picareta de ferro",
			"description": "Quebra pedras bem mais rápido.", "stack": 1, "tool": "pickaxe",
			"power": 3.0},
	"steel_pickaxe": {"name": "Picareta de aço",
			"description": "Quebra pedras quase de uma vez.", "stack": 1, "tool": "pickaxe",
			"power": 4.0},
}


static func info(id: String) -> Dictionary:
	assert(DATA.has(id), "Item desconhecido: %s" % id)
	return DATA[id]
