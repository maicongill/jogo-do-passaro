class_name Inventory
extends RefCounted
## Inventário do jogador: a mochila e a hotbar, cada espaço vazio ({}) ou com {id, count}. Só
## guarda os dados; a tela é da interface, que ouve `changed`.

## Qualquer mudança nos espaços.
signal changed
## Entrou um item: `count` é o que coube de fato.
signal item_added(id: String, count: int)
## Não coube tudo: `count` é o que ficou de fora.
signal no_room(id: String, count: int)
## Outro espaço da hotbar foi escolhido (0 a HOTBAR_SIZE - 1).
signal selected_changed(k: int)

## Espaços da mochila: índices 0 a SIZE - 1 de `slots`.
const SIZE := 24
## Espaços da hotbar: vêm depois da mochila em `slots` (veja `hotbar_slot`).
const HOTBAR_SIZE := 9

var slots: Array[Dictionary] = []
## Espaço escolhido da hotbar, de 0 a HOTBAR_SIZE - 1.
var selected := 0


func _init() -> void:
	slots.resize(SIZE + HOTBAR_SIZE)
	for k in slots.size():
		slots[k] = {}


## Índice em `slots` do espaço `k` da hotbar.
func hotbar_slot(k: int) -> int:
	assert(k >= 0 and k < HOTBAR_SIZE, "Espaço %d fora da hotbar" % k)
	return SIZE + k


func select(k: int) -> void:
	assert(k >= 0 and k < HOTBAR_SIZE, "Espaço %d fora da hotbar" % k)
	if k == selected:
		return
	selected = k
	selected_changed.emit(k)


## O conteúdo do espaço escolhido da hotbar, ou {} se estiver vazio.
func selected_item() -> Dictionary:
	return slots[hotbar_slot(selected)]


## Guarda o item, primeiro completando pilhas iguais e depois nos espaços vazios, sempre a
## hotbar antes da mochila. Devolve o que não coube.
func add(id: String, count: int) -> int:
	var stack: int = Items.info(id).stack
	var order := range(SIZE, SIZE + HOTBAR_SIZE) + range(SIZE)
	var left := count
	for k: int in order:
		var slot := slots[k]
		if left > 0 and slot.get("id") == id and slot.count < stack:
			var moved := mini(left, stack - slot.count)
			slot.count += moved
			left -= moved
	for k: int in order:
		if left > 0 and slots[k].is_empty():
			var moved := mini(left, stack)
			slots[k] = {"id": id, "count": moved}
			left -= moved
	if left < count:
		item_added.emit(id, count - left)
		changed.emit()
	if left > 0:
		no_room.emit(id, left)
	return left


## Tira `count` do item, da mochila antes da hotbar e dos últimos espaços para os primeiros.
## Falso (e nada muda) se não houver o bastante.
func remove(id: String, count: int) -> bool:
	if count_of(id) < count:
		return false
	var left := count
	for k in range(SIZE - 1, -1, -1) + range(SIZE + HOTBAR_SIZE - 1, SIZE - 1, -1):
		if left > 0 and slots[k].get("id") == id:
			var moved := mini(left, slots[k].count)
			slots[k].count -= moved
			left -= moved
			if slots[k].count == 0:
				slots[k] = {}
	changed.emit()
	return true


## Quantos deste item ainda cabem, somando pilhas incompletas e espaços vazios.
func room_for(id: String) -> int:
	var stack: int = Items.info(id).stack
	var room := 0
	for slot in slots:
		if slot.is_empty():
			room += stack
		elif slot.id == id:
			room += stack - slot.count
	return room


func count_of(id: String) -> int:
	var total := 0
	for slot in slots:
		if slot.get("id") == id:
			total += slot.count
	return total


## Troca o conteúdo de dois espaços (mochila ou hotbar); se forem do mesmo item, junta o que
## couber em `to`.
func move(from: int, to: int) -> void:
	assert(from >= 0 and from < slots.size() and to >= 0 and to < slots.size(),
			"Espaço fora do inventário")
	if from == to:
		return
	var a := slots[from]
	var b := slots[to]
	if not a.is_empty() and a.get("id") == b.get("id"):
		var moved := mini(a.count, Items.info(a.id).stack - b.count)
		b.count += moved
		a.count -= moved
		if a.count == 0:
			slots[from] = {}
	else:
		slots[from] = b
		slots[to] = a
	changed.emit()
