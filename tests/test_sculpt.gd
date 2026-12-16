extends SceneTree
## Confere a edição do terreno sem abrir o jogo: a pá cava e dá terra (pedra no fundo), a terra
## aterra, o chunk abre o buraco, a mira reconhece o chão e o save devolve o mesmo relevo.
## godot --headless --path . --script tests/test_sculpt.gd

const MAX_FRAMES := 3000

var _failures := 0
var _params := TerrainParams.new()
var _manager := ChunkManager.new()
var _player := TestPlayer.new()
var _digger := Digger.new()
var _inventory := Inventory.new()


func _initialize() -> void:
	_run()


func _check(ok: bool, text: String) -> void:
	print(("ok    " if ok else "FALHA ") + text)
	if not ok:
		_failures += 1


func _run() -> void:
	for action: Array in GameSettings.ACTIONS:
		if not InputMap.has_action(action[0]):
			InputMap.add_action(action[0])
	var capsule := CollisionShape3D.new()
	capsule.name = "CollisionShape3D"
	capsule.shape = CapsuleShape3D.new()
	_player.add_child(capsule)
	await process_frame
	root.add_child(_player)
	_player.set_physics_process(false)
	root.add_child(_manager)
	_manager.setup(_params, _player)
	_player.manager = _manager
	_player.place_at_spawn()
	root.add_child(_digger)
	_digger.set_physics_process(false)
	_digger.setup(_player, _manager, _inventory, _params)

	var x := _player.global_position.x
	var z := _player.global_position.z
	var frames := 0
	while not _manager.ground_ready(x, z) and frames < MAX_FRAMES:
		await process_frame
		frames += 1
	_check(_manager.ground_ready(x, z), "o chão do início carrega")
	if not _manager.ground_ready(x, z):
		_finish()
		return
	# Um ponto a 3 m do jogador, no plano, como a mira faria.
	var ground := _manager.height_at(x + 3.0, z)
	var point := Vector3(x + 3.0, ground, z)
	_player.global_position = Vector3(x, _manager.height_at(x, z) + 1.0, z)
	await physics_frame
	await physics_frame

	var from_above := _ray_down(point)
	_check(not from_above.is_empty() and _manager.is_ground_hit(from_above),
			"a mira reconhece o chão do chunk")

	_test_dig(point, ground)
	await _settle()
	var dug := _manager.height_at(point.x, point.z)
	_check(dug < ground - 0.3, "cavar abaixa o chão (%.2f -> %.2f)" % [ground, dug])
	_check(_manager.sculpt.is_sculpted(point.x, point.z), "a coluna virou voxels")
	_check(_manager.sculpt.grass_cut.has(Vector2i(floori(point.x / TerrainSculpt.SIZE),
			floori(point.z / TerrainSculpt.SIZE))), "a grama sai de onde foi cavado")
	var inside := _ray_down(Vector3(point.x, dug, point.z))
	_check(not inside.is_empty() and _manager.is_ground_hit(inside)
			and absf(inside.position.y - dug) < 0.3, "a colisão segue o buraco")

	# Fundo o bastante, sai pedra.
	var depth := _params.f("sculpt_dirt_depth")
	var stone_before := _inventory.count_of("stone")
	for k in 40:
		_digger.dig(_top(point), Vector3.UP)
		await _settle()
		if _manager.sculpt.is_stone(_top(point)):
			break
	_digger.dig(_top(point), Vector3.UP)
	_check(_inventory.count_of("stone") > stone_before,
			"abaixo de %.1f m a pá dá pedra" % depth)

	# Aterrar gasta terra e sobe o chão.
	var low := _manager.height_at(point.x, point.z)
	var dirt_before := _inventory.count_of("dirt")
	for k in 4:
		_digger.fill(_top(point), Vector3.UP)
	await _settle()
	var step := _params.f("sculpt_strength")
	var high := _manager.height_at(point.x, point.z)
	_check(_inventory.count_of("dirt") == dirt_before - 4, "aterrar gasta uma terra por golpe")
	_check(absf(high - low - step * 4.0) < 0.25,
			"cada golpe aterra %.2f m, mesmo no fundo do poço (%.2f -> %.2f)" % [step, low, high])

	_check(_digger._touches_player(_player.global_position - Vector3.UP * 1.2, 1.0),
			"não aterra em cima do jogador")
	_check(not _digger._touches_player(point + Vector3(4.0, 0.0, 0.0), 1.0),
			"aterra longe do jogador")

	# O save devolve o mesmo relevo.
	var before := _manager.sculpt.surface_height(point.x, point.z)
	var saved := _manager.sculpt.save_state()
	var text := var_to_str(saved)
	print("      save: %d blocos, %d KB de texto" % [saved.blocks.size(), text.length() / 1024])
	_manager.sculpt.load_state(str_to_var(text))
	await _settle()
	var after := _manager.sculpt.surface_height(point.x, point.z)
	_check(absf(after - before) < 0.001, "o save devolve o mesmo relevo (%.3f, %.3f)" % [
			before, after])
	_check(_manager.height_at(point.x, point.z) < ground + 3.0, "o chunk continua com o buraco")
	_finish()


func _test_dig(point: Vector3, ground: float) -> void:
	_inventory.add("stone_shovel", 1)
	_check(_digger.mode() == Digger.Mode.DIG, "com a pá na hotbar o clique cava")
	var dirt_before := _inventory.count_of("dirt")
	for k in 3:
		_digger.dig(_top(point), Vector3.UP)
	_check(_inventory.count_of("dirt") == dirt_before + 3, "cada golpe perto da superfície dá terra")


## O ponto mais alto da coluna embaixo de `point`, onde a mira bateria olhando de cima.
func _top(point: Vector3) -> Vector3:
	var top := _manager.sculpt.surface_height(point.x, point.z)
	return Vector3(point.x, _manager.height_at(point.x, point.z) if is_nan(top) else top, point.z)


func _ray_down(point: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.6,
			point - Vector3.UP * 20.0, 1, [_player.get_rid()])
	return _digger.get_world_3d().direct_space_state.intersect_ray(query)


## Espera a malha dos voxels, o buraco no chunk e a colisão nova.
func _settle() -> void:
	var sculpt := _manager.sculpt
	for k in 2000:
		await process_frame
		if sculpt._dirty.is_empty() and sculpt._touched_columns.is_empty() \
				and sculpt._new_columns.is_empty():
			break
	await physics_frame
	await physics_frame


func _finish() -> void:
	print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)
