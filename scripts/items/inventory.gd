class_name Inventory
extends RefCounted
## Inventário do jogador (a mochila e a hotbar) ou de um baú (só espaços, sem hotbar). Cada espaço
## é vazio ({}) ou {id, count}. Só guarda os dados; a tela é da interface, que ouve `changed`.

## Qualquer mudança nos espaços.
signal changed
## Entrou um item: `count` é o que coube de fato.
signal item_added(id: String, count: int)
## Não coube tudo: `count` é o que ficou de fora.
signal no_room(id: String, count: int)
## Outro espaço da hotbar foi escolhido (0 a HOTBAR_SIZE - 1).
signal selected_changed(k: int)

## Espaços da mochila do jogador: índices 0 a SIZE - 1 de `slots`.
const SIZE := 24
## Espaços da hotbar do jogador: vêm depois da mochila em `slots` (veja `hotbar_slot`).
const HOTBAR_SIZE := 9
## Espaços de um baú: `Inventory.new(CHEST_SIZE, 0)`.
const CHEST_SIZE := 24

var slots: Array[Dictionary] = []
## Espaço escolhido da hotbar, de 0 a HOTBAR_SIZE - 1.
var selected := 0
## Espaços fora da hotbar e da hotbar, neste inventário.
var size := SIZE
var hotbar_size := HOTBAR_SIZE


## Sem argumentos, o inventário do jogador.
func _init(main_size := SIZE, hotbar := HOTBAR_SIZE) -> void:
	size = main_size
	hotbar_size = hotbar
	slots.resize(size + hotbar_size)
	for k in slots.size():
		slots[k] = {}


## Índice em `slots` do espaço `k` da hotbar.
func hotbar_slot(k: int) -> int:
	assert(k >= 0 and k < hotbar_size, "Espaço %d fora da hotbar" % k)
	return size + k


func select(k: int) -> void:
	assert(k >= 0 and k < hotbar_size, "Espaço %d fora da hotbar" % k)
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
	var order := range(size, size + hotbar_size) + range(size)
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
	for k in range(size - 1, -1, -1) + range(size + hotbar_size - 1, size - 1, -1):
		if left > 0 and slots[k].get("id") == id:
			var moved := mini(left, slots[k].count)
			slots[k].count -= moved
			left -= moved
			if slots[k].count == 0:
				slots[k] = {}
	changed.emit()
	return true


func save_state() -> Dictionary:
	return {"slots": slots.duplicate(true), "selected": selected}


## Item que não existe mais no jogo é descartado com erro, para o resto do save carregar.
func load_state(data: Dictionary) -> void:
	var saved: Array = data.slots
	assert(saved.size() == slots.size(), "Save com %d espaços; o inventário tem %d"
			% [saved.size(), slots.size()])
	for k in mini(saved.size(), slots.size()):
		var slot: Dictionary = saved[k]
		if not slot.is_empty() and not Items.DATA.has(slot.id):
			push_error("Item %s do save não existe mais; descartado" % slot.id)
			slot = {}
		slots[k] = slot.duplicate()
	selected = data.selected
	changed.emit()
	selected_changed.emit(selected)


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
	transfer(self, from, self, to)


## Leva o espaço `from` de `source` para o espaço `to` de `target` (podem ser o mesmo
## inventário): troca os dois, ou junta o que couber se forem do mesmo item. Com `to` = -1 é o
## clique rápido: guarda a pilha inteira em `target` (como `add`) e o que não couber fica.
static func transfer(source: Inventory, from: int, target: Inventory, to := -1) -> void:
	assert(from >= 0 and from < source.slots.size(), "Espaço %d fora do inventário" % from)
	assert(to >= -1 and to < target.slots.size(), "Espaço %d fora do inventário" % to)
	var a := source.slots[from]
	if to == -1:
		if a.is_empty():
			return
		a.count = target.add(a.id, a.count)
		if a.count == 0:
			source.slots[from] = {}
	elif source == target and from == to:
		return
	else:
		var b := target.slots[to]
		if not a.is_empty() and a.get("id") == b.get("id"):
			var moved := mini(a.count, Items.info(a.id).stack - b.count)
			b.count += moved
			a.count -= moved
			if a.count == 0:
				source.slots[from] = {}
		else:
			source.slots[from] = b
			target.slots[to] = a
		target.changed.emit()
	source.changed.emit()


func is_empty() -> bool:
	for slot in slots:
		if not slot.is_empty():
			return false
	return true
