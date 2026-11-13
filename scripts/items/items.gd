class_name Items
extends RefCounted
## Todos os itens do jogo. A chave é o id usado no inventário e no código.

## id -> nome na tela, descrição curta e quantos cabem numa pilha.
const DATA := {
	"wood": {"name": "Madeira", "description": "Tora cortada de árvore.", "stack": 50},
	"stone": {"name": "Pedra", "description": "Pedaço de rocha.", "stack": 50},
}


static func info(id: String) -> Dictionary:
	assert(DATA.has(id), "Item desconhecido: %s" % id)
	return DATA[id]
