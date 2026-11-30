class_name Harvester
extends Node3D
## O jogador quebra árvores e pedras e cata os recursos do chão com o botão de ataque. Cada golpe
## balança o objeto e solta lascas; no último ele cai (árvore) ou se desfaz (o resto) e o recurso
## vai para o inventário.

## Segurando o botão, um golpe a cada tanto, em segundos.
const SWING_TIME := 0.4
## Distância máxima da borda do objeto até o jogador, em metros.
const REACH := 1.4
## Lascas do golpe que não faz efeito.
const BLOCKED_CHIPS := Color(0.82, 0.82, 0.86)
## Tipo de objeto -> golpes para quebrar com força 1 (a mão), a ferramenta que ajuda (Items
## "tool") e o que solta: "item" x "count" e os itens a mais de "extra". Com "needs", só quebra
## com uma ferramenta pelo menos tão forte quanto esse item: árvore, pedra e minério pedem o
## machado ou a picareta de pedra, a primeira ferramenta (feita do que se cata com a mão). "tool" vazio sai igual com qualquer coisa na mão.
## Com "endless", o objeto não some: cada vez que fecha os golpes ele solta de novo (os depósitos
## de argila, areia e pedra). O cacto só tem colisão.
const BREAKABLE := {
	ChunkBuilder.Prop.TREE: {"hits": 4, "tool": "axe", "item": "wood", "count": 3,
			"extra": {"stick": 2}, "needs": "stone_axe", "chips": Color(0.66, 0.5, 0.36)},
	ChunkBuilder.Prop.TREE_TALL: {"hits": 4, "tool": "axe", "item": "wood", "count": 3,
			"extra": {"stick": 2}, "needs": "stone_axe", "chips": Color(0.66, 0.5, 0.36)},
	ChunkBuilder.Prop.TREE_WIDE: {"hits": 4, "tool": "axe", "item": "wood", "count": 3,
			"extra": {"stick": 2}, "needs": "stone_axe", "chips": Color(0.66, 0.5, 0.36)},
	ChunkBuilder.Prop.TREE_BENT: {"hits": 4, "tool": "axe", "item": "wood", "count": 3,
			"extra": {"stick": 2}, "needs": "stone_axe", "chips": Color(0.66, 0.5, 0.36)},
	ChunkBuilder.Prop.PINE: {"hits": 5, "tool": "axe", "item": "wood", "count": 4,
			"extra": {"stick": 2}, "needs": "stone_axe", "chips": Color(0.48, 0.34, 0.24)},
	ChunkBuilder.Prop.ROCK: {"hits": 6, "tool": "pickaxe", "item": "stone", "count": 3,
			"extra": {"flint": 1}, "needs": "stone_pickaxe", "chips": Color(0.62, 0.64, 0.7)},
	ChunkBuilder.Prop.ROCK_BOULDER: {"hits": 6, "tool": "pickaxe", "item": "stone", "count": 3,
			"extra": {"flint": 1}, "needs": "stone_pickaxe", "chips": Color(0.62, 0.64, 0.7)},
	ChunkBuilder.Prop.ROCK_GROUP: {"hits": 6, "tool": "pickaxe", "item": "stone", "count": 3,
			"extra": {"flint": 1}, "needs": "stone_pickaxe", "chips": Color(0.62, 0.64, 0.7)},
	ChunkBuilder.Prop.ROCK_PEBBLES: {"hits": 6, "tool": "pickaxe", "item": "stone", "count": 3,
			"extra": {"flint": 1}, "needs": "stone_pickaxe", "chips": Color(0.62, 0.64, 0.7)},
	ChunkBuilder.Prop.ROCK_SPIRE: {"hits": 6, "tool": "pickaxe", "item": "stone", "count": 3,
			"extra": {"flint": 1}, "needs": "stone_pickaxe", "chips": Color(0.62, 0.64, 0.7)},
	ChunkBuilder.Prop.ROCK_SLAB: {"hits": 6, "tool": "pickaxe", "item": "stone", "count": 3,
			"extra": {"flint": 1}, "needs": "stone_pickaxe", "chips": Color(0.62, 0.64, 0.7)},
	ChunkBuilder.Prop.ROCK_LEANING: {"hits": 6, "tool": "pickaxe", "item": "stone", "count": 3,
			"extra": {"flint": 1}, "needs": "stone_pickaxe", "chips": Color(0.62, 0.64, 0.7)},
	ChunkBuilder.Prop.ORE: {"hits": 8, "tool": "pickaxe", "item": "iron_ore", "count": 2,
			"needs": "stone_pickaxe", "chips": Color(0.72, 0.42, 0.26)},
	ChunkBuilder.Prop.ORE_BOULDER: {"hits": 8, "tool": "pickaxe", "item": "iron_ore", "count": 2,
			"needs": "stone_pickaxe", "chips": Color(0.72, 0.42, 0.26)},
	ChunkBuilder.Prop.ORE_GROUP: {"hits": 8, "tool": "pickaxe", "item": "iron_ore", "count": 2,
			"needs": "stone_pickaxe", "chips": Color(0.72, 0.42, 0.26)},
	ChunkBuilder.Prop.ORE_PEBBLES: {"hits": 8, "tool": "pickaxe", "item": "iron_ore", "count": 2,
			"needs": "stone_pickaxe", "chips": Color(0.72, 0.42, 0.26)},
	ChunkBuilder.Prop.FIBER: {"hits": 1, "tool": "", "item": "fiber", "count": 2,
			"extra": {"stick": 1}, "chips": Color(0.55, 0.68, 0.3)},
	ChunkBuilder.Prop.FLINT: {"hits": 1, "tool": "", "item": "flint", "count": 1,
			"chips": Color(0.62, 0.64, 0.7)},
	ChunkBuilder.Prop.CLAY: {"hits": 1, "tool": "", "item": "clay", "count": 1, "endless": true,
			"chips": Color(0.72, 0.44, 0.33)},
	ChunkBuilder.Prop.SAND: {"hits": 1, "tool": "", "item": "sand", "count": 1, "endless": true,
			"chips": Color(0.93, 0.8, 0.52)},
	ChunkBuilder.Prop.COPPER: {"hits": 8, "tool": "pickaxe", "item": "copper_ore", "count": 2,
			"needs": "stone_pickaxe", "chips": Color(0.85, 0.5, 0.28)},
	ChunkBuilder.Prop.COPPER_BOULDER: {"hits": 8, "tool": "pickaxe", "item": "copper_ore", "count": 2,
			"needs": "stone_pickaxe", "chips": Color(0.85, 0.5, 0.28)},
	ChunkBuilder.Prop.TIN: {"hits": 8, "tool": "pickaxe", "item": "tin_ore", "count": 2,
			"needs": "stone_pickaxe", "chips": Color(0.82, 0.86, 0.9)},
	ChunkBuilder.Prop.TIN_BOULDER: {"hits": 8, "tool": "pickaxe", "item": "tin_ore", "count": 2,
			"needs": "stone_pickaxe", "chips": Color(0.82, 0.86, 0.9)},
	ChunkBuilder.Prop.STONE_DEPOSIT: {"hits": 2, "tool": "pickaxe", "item": "stone", "count": 1,
			"endless": true, "needs": "stone_pickaxe", "chips": Color(0.62, 0.64, 0.7)},
}

## Golpe num objeto que pede ferramenta melhor (o "needs" de BREAKABLE).
signal needs_tool(item_id: String)
## Um golpe foi dado, acertando ou não (para a animação da ferramenta).
signal swung

var player: TestPlayer
var manager: ChunkManager
var inventory: Inventory

## Dano já dado em cada objeto, pela célula dele. Um golpe com a mão dá 1.
var _hits: Dictionary = {}
var _holding := false
var _cooldown := 0.0


func setup(target_player: TestPlayer, chunk_manager: ChunkManager, target_inventory: Inventory) -> void:
	player = target_player
	manager = chunk_manager
	inventory = target_inventory
	assert(InputMap.has_action("attack"), "A ação attack vem do GameSettings.ACTIONS")


## O golpe começa só com um clique que a interface não pegou.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack"):
		_holding = true


func _physics_process(delta: float) -> void:
	_cooldown -= delta
	# O soltar pode cair na interface (inventário aberto), então confere o botão aqui.
	_holding = _holding and Input.is_action_pressed("attack")
	if _holding and _cooldown <= 0.0:
		_cooldown = SWING_TIME
		_swing()


func _swing() -> void:
	if player.mount != null or player.flying:
		return
	swung.emit()
	var target := manager.nearest_prop(player.global_position, REACH, BREAKABLE.keys())
	if target.is_empty():
		return
	var chunk: TerrainChunk = target.chunk
	var kind: int = target.kind
	var index: int = target.index
	var spec: Dictionary = BREAKABLE[kind]
	var place := chunk.prop_transform(kind, index)
	# Vira o jogador para o que ele está batendo.
	var toward := place.origin - player.global_position
	player.rotation.y = atan2(-toward.x, -toward.z)

	var flat := (toward * Vector3(1.0, 0.0, 1.0)).normalized()
	var contact := place.origin - flat * PropColliders.RADIUS[kind] * place.basis.x.length()
	contact.y = player.global_position.y + 0.3
	var power := _power(spec.tool)
	if spec.has("needs") and power < float(Items.info(spec.needs).power):
		# Ferramenta fraca: o objeto só treme, solta faísca cinza e o dano não conta.
		chunk.shake_prop(kind, index, player.global_position)
		_spawn_chips(contact, BLOCKED_CHIPS, 4)
		needs_tool.emit(spec.needs)
		return
	var cell := chunk.prop_cell(kind, index)
	_hits[cell] = float(_hits.get(cell, 0.0)) + power
	_spawn_chips(contact, spec.chips, 8)
	if _hits[cell] < spec.hits - 0.01:
		chunk.shake_prop(kind, index, player.global_position)
		return
	_hits.erase(cell)
	if spec.get("endless", false):
		inventory.add(spec.item, spec.count)
		return
	_spawn_falling(chunk.prop_mesh(kind), place, kind, flat)
	manager.break_prop(chunk, kind, index)
	_spawn_chips(contact, spec.chips, 20)
	inventory.add(spec.item, spec.count)
	var extra: Dictionary = spec.get("extra", {})
	for id: String in extra:
		inventory.add(id, extra[id])


## Dano do golpe: o "power" da ferramenta escolhida na hotbar, se ela servir para este
## objeto, ou 1 (a mão).
func _power(tool: String) -> float:
	var held := inventory.selected_item()
	if held.is_empty():
		return 1.0
	var info := Items.info(held.id)
	return info.power if info.get("tool") == tool else 1.0


## Uma cópia do objeto que cai (árvore) ou se desfaz (o resto) e depois some. `away` é a
## direção do golpe, no plano.
func _spawn_falling(mesh: Mesh, place: Transform3D, kind: int, away: Vector3) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	add_child(piece)
	piece.global_transform = place
	var tween := piece.create_tween()
	var shrink := func(t: float, start: Basis) -> void:
		piece.global_basis = start.scaled(Vector3.ONE * maxf(1.0 - t, 0.02))
	if ChunkBuilder.is_rock(kind) or ChunkBuilder.is_ground_item(kind):
		tween.tween_method(shrink.bind(place.basis), 0.0, 1.0, 0.35) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	else:
		# Tomba para longe do jogador, girando em volta da base.
		var axis := Vector3.UP.cross(away)
		if axis.length_squared() < 0.01:
			axis = Vector3.RIGHT
		axis = axis.normalized()
		var fallen := Basis(axis, PI * 0.48) * place.basis
		tween.tween_method(func(angle: float) -> void:
			piece.global_basis = Basis(axis, angle) * place.basis, 0.0, PI * 0.48, 1.1) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_interval(0.3)
		tween.tween_method(shrink.bind(fallen), 0.0, 1.0, 0.4) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(piece.queue_free)


## Lascas voando do ponto do golpe.
func _spawn_chips(at: Vector3, color: Color, amount: int) -> void:
	var chips := CPUParticles3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.12
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	box.material = material
	chips.mesh = box
	chips.amount = amount
	chips.one_shot = true
	chips.explosiveness = 1.0
	chips.lifetime = 0.7
	chips.direction = Vector3.UP
	chips.spread = 70.0
	chips.initial_velocity_min = 2.0
	chips.initial_velocity_max = 4.5
	chips.angular_velocity_min = -360.0
	chips.angular_velocity_max = 360.0
	chips.scale_amount_min = 0.6
	chips.scale_amount_max = 1.3
	chips.color = color
	chips.finished.connect(chips.queue_free)
	add_child(chips)
	chips.global_position = at
	chips.emitting = true
