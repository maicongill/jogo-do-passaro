extends SceneTree
## Confere a edição do terreno sem abrir o jogo: a pá cava e dá terra, para na pedra, a picareta
## quebra a pedra, a terra aterra (e fica terra mesmo no fundo), o chunk abre o buraco, a mira
## reconhece o chão e o save devolve o mesmo relevo e os materiais.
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

	# A pá cava até a pedra e para.
	var depth := _params.f("sculpt_dirt_depth")
	var sculpt := _manager.sculpt
	for k in 60:
		_digger.dig(_top(point), Vector3.UP)
		await _settle()
		if sculpt.ground_at(_top(point) - Vector3.UP * Digger.PROBE_DEPTH) \
				== TerrainSculpt.Ground.STONE:
			break
	var stone_top := _top(point)
	_check(sculpt.ground_at(stone_top - Vector3.UP * Digger.PROBE_DEPTH)
			== TerrainSculpt.Ground.STONE, "a %.1f m de fundo a pá chega na pedra" % depth)
	_check(_digger.dig_depth(TerrainSculpt.Ground.STONE) == 0.0, "a pá não entra na pedra")
	var stone_before := _inventory.count_of("stone")
	_digger.dig(stone_top, Vector3.UP)
	await _settle()
	_check(_inventory.count_of("stone") == stone_before and absf(_top(point).y - stone_top.y)
			< 0.05, "golpe de pá na pedra não tira nada")

	# A picareta quebra a pedra, mais devagar que a pá na terra.
	_inventory.add("stone_pickaxe", 1)
	_inventory.select(_hotbar_index("stone_pickaxe"))
	var pick_depth := _digger.dig_depth(TerrainSculpt.Ground.STONE)
	_check(pick_depth > 0.0 and pick_depth < _params.f("sculpt_strength"),
			"a picareta de pedra entra %.2f m na pedra por golpe" % pick_depth)
	_digger.dig(stone_top, Vector3.UP)
	await _settle()
	for k in 3:
		_digger.dig(_top(point), Vector3.UP)
		await _settle()
	_check(_inventory.count_of("stone") > stone_before, "a picareta dá pedra (%d em 4 golpes)"
			% (_inventory.count_of("stone") - stone_before))
	_check(_top(point).y < stone_top.y - pick_depth * 2.0, "a picareta abaixa o fundo de pedra")
	_inventory.select(_hotbar_index("stone_shovel"))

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
	var filled := _top(point) - Vector3.UP * Digger.PROBE_DEPTH
	_check(sculpt.ground_at(filled) == TerrainSculpt.Ground.DIRT,
			"a terra posta no fundo de pedra continua terra")

	_check(_digger._touches_player(_player.global_position - Vector3.UP * 1.2, 1.0),
			"não aterra em cima do jogador")
	_check(not _digger._touches_player(point + Vector3(4.0, 0.0, 0.0), 1.0),
			"aterra longe do jogador")

	# Um buraco na divisa de dois chunks tira a saia dos dois (ela virava parede no buraco).
	var size := _manager.world.chunk_size
	var border := Vector3(ceilf(x / size) * size, 0.0, z)
	border.y = _manager.height_at(border.x, border.z)
	for k in 12:
		_manager.sculpt.apply_brush(border - Vector3.UP * k * 0.5, 1.5, 0.0,
				TerrainSculpt.Brush.DIG)
	await _settle()
	var skirts := 0
	for side in [-0.5, 0.5]:
		var chunk := _manager.chunk_at(border.x + side, border.z)
		skirts += _skirt_triangles_near(chunk, border)
	_check(skirts == 0, "a saia dos chunks sai do buraco na divisa (%d triângulos)" % skirts)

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
	_check(sculpt.ground_at(filled) == TerrainSculpt.Ground.DIRT, "o save guarda a terra posta")
	var cells := sculpt.cells
	sculpt.set_cells(24)
	_check(sculpt.ground_at(filled) == TerrainSculpt.Ground.DIRT,
			"mudar a resolução mantém a terra posta")
	sculpt.set_cells(cells)
	_check(_manager.height_at(point.x, point.z) < ground + 3.0, "o chunk continua com o buraco")
	await _test_ores(x, z)
	_finish()


## Os veios: existem nas faixas de profundidade, aparecem no material e a picareta tira minério.
func _test_ores(x: float, z: float) -> void:
	var sculpt := _manager.sculpt
	var found := {}
	var stone := 0
	var ore := 0
	for depth in range(4, 60, 2):
		for i in range(-20, 21, 2):
			for j in range(-20, 21, 2):
				var p := Vector3(x + i, 0.0, z + j)
				p.y = _manager.ground_height(p.x, p.z) - depth
				var what := sculpt.natural_ground(p)
				if what == TerrainSculpt.Ground.STONE:
					stone += 1
				elif what != TerrainSculpt.Ground.DIRT:
					ore += 1
					if not found.has(what):
						found[what] = p
	print("      minério: %.1f%% da pedra" % (100.0 * ore / maxi(stone + ore, 1)))
	_check(found.size() == 3, "os três minérios aparecem embaixo do início (%s)" % [found.keys()])
	var copper: Vector3 = found.get(TerrainSculpt.Ground.COPPER, Vector3.INF)
	if copper == Vector3.INF:
		return
	_check(sculpt.ground_at(copper) == TerrainSculpt.Ground.COPPER, "ground_at lê o veio de cobre")
	var removed := sculpt.apply_brush(copper + Vector3.RIGHT * 3.0, 0.6, 0.0,
			TerrainSculpt.Brush.DIG)
	_check(not removed.is_empty(), "cavar devolve o volume tirado (%s)" % [removed])
	_inventory.select(_hotbar_index("stone_pickaxe"))
	var before := _inventory.count_of("copper_ore")
	# Golpes descendo pelo veio, como se o fundo do buraco estivesse nele.
	for k in 8:
		_digger.dig(copper, Vector3.UP)
		copper.y -= _digger.dig_depth(TerrainSculpt.Ground.COPPER)
	await _settle()
	_check(_inventory.count_of("copper_ore") > before, "a picareta no veio dá minério de cobre")


func _test_dig(point: Vector3, ground: float) -> void:
	_inventory.add("stone_shovel", 1)
	_check(_digger.mode() == Digger.Mode.DIG, "com a pá na hotbar o clique cava")
	var dirt_before := _inventory.count_of("dirt")
	for k in 4:
		_digger.dig(_top(point), Vector3.UP)
	var got := _inventory.count_of("dirt") - dirt_before
	_check(got >= 2 and got <= 6, "4 golpes perto da superfície dão uns 4 de terra (%d)" % got)


## Triângulos da saia (depois da grade nos índices em uso) a menos de 1 m de `point` no plano.
func _skirt_triangles_near(chunk: TerrainChunk, point: Vector3) -> int:
	var vertices: PackedVector3Array = chunk._arrays[Mesh.ARRAY_VERTEX]
	var count := 0
	for t in range(chunk._grid_index_count, chunk._indices.size(), 3):
		var middle := chunk.position + (vertices[chunk._indices[t]]
				+ vertices[chunk._indices[t + 1]] + vertices[chunk._indices[t + 2]]) / 3.0
		if Vector2(middle.x - point.x, middle.z - point.z).length() < 1.0:
			count += 1
	return count


func _hotbar_index(id: String) -> int:
	for k in _inventory.hotbar_size:
		if _inventory.slots[_inventory.hotbar_slot(k)].get("id") == id:
			return k
	assert(false, "%s não está na hotbar" % id)
	return -1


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
		if sculpt._dirty.is_empty() and sculpt._jobs.is_empty() \
				and sculpt._touched_columns.is_empty() \
				and sculpt._new_columns.is_empty():
			break
	await physics_frame
	await physics_frame


func _finish() -> void:
	print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)
