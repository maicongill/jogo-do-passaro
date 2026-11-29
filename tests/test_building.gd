extends SceneTree
## Confere a construção sem abrir o jogo: encaixe na grade, custo, devolução, vãos e bloqueios.
## godot --headless --path . --script tests/test_building.gd

var _failures := 0
var _root := Node3D.new()
var _ground := StaticBody3D.new()
var _player := TestPlayer.new()
var _rig := OrbitCamera.new()
var _inventory := Inventory.new()
var _builder := Builder.new()


func _initialize() -> void:
	_run()


func _check(ok: bool, text: String) -> void:
	print(("ok    " if ok else "FALHA ") + text)
	if not ok:
		_failures += 1


func _run() -> void:
	_test_pieces()
	_build_world()
	await _settle()
	await _test_grid()
	await _test_openings()
	await _test_corner()
	await _test_blockers()
	await _test_lift()
	await _test_pillars_and_stairs()
	await _test_stations()
	await _test_stairs_inside()
	await _test_chest()
	await _test_break()
	_test_free()
	await _test_save()
	print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _test_pieces() -> void:
	for id: String in BuildPieces.DATA:
		for material: String in BuildPieces.MATERIALS:
			var mesh := BuildPieces.mesh(id, material)
			_check(mesh.get_surface_count() == 1 and mesh.get_aabb().size.length() > 0.5,
					"malha de %s" % BuildPieces.display_name(id, material))
		_check(not BuildPieces.shapes(id).is_empty(), "colisão de %s" % id)


func _build_world() -> void:
	for action: Array in GameSettings.ACTIONS:
		InputMap.add_action(action[0])
	root.add_child(_root)
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 2, 200)
	floor_shape.shape = box
	floor_shape.position.y = -1.0
	_ground.add_child(floor_shape)
	_root.add_child(_ground)
	var capsule := CollisionShape3D.new()
	capsule.name = "CollisionShape3D"
	var capsule_shape := CapsuleShape3D.new()
	capsule_shape.radius = 0.45
	capsule_shape.height = 1.8
	capsule.shape = capsule_shape
	_player.add_child(capsule)
	_player.position = Vector3(0, 0.9, -6)
	# Sem chunks o jogador não anda: "montado" ele fica parado (e continua colidindo).
	_player.mount = _root
	_player.rig = _rig
	_root.add_child(_player)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	_rig.add_child(camera)
	_root.add_child(_rig)
	_builder.blocked = true
	_root.add_child(_builder)
	_builder.setup(_player, _rig, _inventory, TerrainParams.new())
	_inventory.add("hammer", 1)
	_inventory.add("plank", 100)
	_inventory.add("stick", 20)
	_inventory.add("stone_block", 50)
	for item: Array in [["wood", 20], ["stone", 20], ["clay", 10], ["rope", 4], ["stone_saw", 1],
			["wood_gear", 4]]:
		_inventory.add(item[0], item[1])


func _settle() -> void:
	for k in 3:
		await physics_frame


## Mira sintética: o ponto, a normal, o corpo e a direção do raio.
func _hit(at: Vector3, collider: Object, normal := Vector3.UP,
		dir := Vector3(0, -1, 1).normalized()) -> Dictionary:
	return {"position": at, "normal": normal, "collider": collider, "dir": dir}


func _place(id: String, hit: Dictionary, material := "wood") -> Dictionary:
	_builder.select(id, material)
	var plan := _builder._plan(hit)
	if plan.valid:
		_builder.target = plan
		_builder._place()
	return plan


func _last_piece() -> Node3D:
	var pieces := _builder.get_node("Pecas")
	return pieces.get_child(pieces.get_child_count() - 1)


func _test_grid() -> void:
	var first := _place("foundation", _hit(Vector3(0.3, 0, 0.2), _ground))
	_check(first.valid, "primeira fundação no chão")
	_check(_inventory.count_of("plank") == 94, "a fundação gastou 6 tábuas")
	var foundation := _last_piece()
	_check(foundation.global_position.is_equal_approx(Vector3(0.3, 0, 0.2)),
			"a primeira peça fica no ponto mirado")
	await _settle()

	# Mirando no chão ao lado, encaixa na célula vizinha.
	var second := _place("foundation", _hit(Vector3(0.3 + BuildPieces.CELL * 0.8, 0, 0.5), _ground))
	_check(second.valid, "segunda fundação ao lado")
	var neighbor := _last_piece()
	var gap := neighbor.global_position - foundation.global_position
	_check(absf(gap.length() - BuildPieces.CELL) < 0.01 and absf(gap.y) < 0.01,
			"a segunda encaixa a uma célula (%s)" % gap)
	await _settle()

	var again := _place("foundation", _hit(Vector3(0.4, 0, 0.3), foundation))
	_check(not again.valid and again.reason == "Já tem uma peça aqui",
			"não deixa repetir a peça no mesmo lugar (%s)" % again.reason)

	var wall := _place("wall", _hit(foundation.global_position + Vector3(0.1, 0, 1.05), foundation))
	_check(wall.valid, "parede em cima da fundação (%s)" % wall.get("reason"))
	var local := foundation.global_transform.affine_inverse() * _last_piece().global_position
	_check(absf(absf(local.z) - BuildPieces.CELL * 0.5) < 0.01 and absf(local.x) < 0.01
			and absf(local.y) < 0.01, "a parede fica na borda da fundação (%s)" % local)
	await _settle()

	var top: Vector3 = _last_piece().global_position + Vector3.UP * BuildPieces.WALL_HEIGHT
	var upper := _place("floor", _hit(top + Vector3(0.2, 0, -0.05), _last_piece()))
	_check(upper.valid, "piso no alto da parede")
	_check(absf(_last_piece().global_position.y - BuildPieces.WALL_HEIGHT) < 0.01,
			"o piso de cima fica na altura da parede")
	await _settle()

	var plank_before := _inventory.count_of("plank")
	_builder._remove(neighbor)
	_check(_inventory.count_of("plank") == plank_before + 6, "desmontar devolve as 6 tábuas")
	await _settle()

	var stone := _place("pillar", _hit(Vector3(-5, 0, -3), _ground), "stone")
	_check(stone.valid and _inventory.count_of("stone_block") == 48,
			"pilar de pedra gasta 2 blocos de pedra")
	await _settle()


func _test_openings() -> void:
	var miss := _place("door", _hit(Vector3(4, 0, -9), _ground))
	_check(not miss.valid, "porta fora de um vão não vale (%s)" % miss.reason)
	_place("wall_door", _hit(Vector3(4, 0, -9), _ground))
	var host := _last_piece()
	await _settle()
	var sticks := _inventory.count_of("stick")
	var door := _place("door", _hit(host.global_position + Vector3.UP, host))
	_check(door.valid and host.has_node("Insert"), "porta entra no vão de porta")
	_check(_inventory.count_of("stick") == sticks - 2, "a porta gastou 2 gravetos")
	var twice := _place("door", _hit(host.global_position + Vector3.UP, host))
	_check(not twice.valid, "o vão ocupado não aceita outra porta (%s)" % twice.reason)
	var window := _place("window", _hit(host.global_position + Vector3.UP, host))
	_check(not window.valid, "janela não entra no vão de porta (%s)" % window.reason)
	await _settle()
	var pivot := host.get_node("Insert/Pivot") as Node3D
	_builder._toggle_door(pivot.get_child(0))
	_check(pivot.get_meta("open"), "a porta abre")
	var planks := _inventory.count_of("plank")
	_builder._remove(host)
	_check(_inventory.count_of("plank") == planks + 3 + 4 and _inventory.count_of("stick") == sticks,
			"desmontar a parede devolve ela e a porta")
	await _settle()


## Duas paredes com vão de janela na mesma quina e outra em linha com elas: encostar vale.
func _test_corner() -> void:
	Crafting.creative = true
	var base := _place("foundation", _hit(Vector3(-6, 0, -10), _ground))
	_check(base.valid, "fundação da quina")
	var foundation := _last_piece()
	await _settle()
	var half := BuildPieces.CELL * 0.45
	var first := _place("wall_window", _hit(foundation.global_position + Vector3(0, 0, half),
			foundation))
	_check(first.valid, "primeira parede com janela (%s)" % first.reason)
	await _settle()
	_builder.turn = PI * 0.5
	var corner := _place("wall_window", _hit(foundation.global_position + Vector3(half, 0, 0),
			foundation))
	_check(corner.valid, "parede com janela na mesma quina (%s)" % corner.reason)
	_builder.turn = 0.0
	await _settle()
	var beside := _place("wall_window", _hit(foundation.global_position
			+ Vector3(BuildPieces.CELL, 0, half), _ground))
	_check(beside.valid, "parede com janela em linha com a outra (%s)" % beside.reason)
	await _settle()
	Crafting.creative = false


func _test_blockers() -> void:
	# Sem grade, para a peça ficar exatamente nos pés do jogador.
	_builder.grid = false
	var blocked := _place("wall", _hit(_player.global_position - Vector3.UP * 0.9, _ground))
	_check(not blocked.valid and blocked.reason == "Você está no caminho",
			"não coloca peça em cima do jogador (%s)" % blocked.reason)
	_builder.grid = true
	var far := _place("foundation", _hit(Vector3(40, 0, 40), _ground))
	_check(not far.valid and far.reason == "Longe demais", "longe demais (%s)" % far.reason)
	_inventory.remove("plank", _inventory.count_of("plank"))
	var poor := _place("floor", _hit(Vector3(-4, 0, -2), _ground))
	_check(not poor.valid and poor.reason == "Falta material", "sem tábuas (%s)" % poor.reason)
	Crafting.creative = true
	var free := _place("floor", _hit(Vector3(-4, 0, -2), _ground))
	_check(free.valid, "no modo criativo não precisa de material")
	Crafting.creative = false
	await _settle()


## A fundação de uma construção nova sobe a altura escolhida, e a vizinha mirada no chão fica
## no mesmo nível dela.
func _test_lift() -> void:
	Crafting.creative = true
	_builder.select("foundation", "wood")
	for k in 20:
		_builder.lift = minf(_builder.lift + Builder.LIFT_STEP, _builder.lift_max())
	_check(_builder.lift == 2.0, "a altura da fundação para em 2 m")
	_builder.lift = 1.0
	# Longe das peças dos outros testes, para a fundação começar uma construção nova.
	var start := _player.global_position
	_player.global_position = Vector3(40, 0.9, 40)
	await _settle()
	var raised := _place("foundation", _hit(Vector3(40, 0, 45), _ground))
	var first := _last_piece()
	_check(raised.valid and absf(first.global_position.y - 1.0) < 0.001,
			"a fundação nova fica 1 m acima do chão (%.2f)" % first.global_position.y)
	await _settle()
	var beside := _place("foundation", _hit(Vector3(40 + BuildPieces.CELL * 0.8, 0, 45), _ground))
	_check(beside.valid and absf(_last_piece().global_position.y - 1.0) < 0.001,
			"a vizinha mirada no chão segue o nível (%s)" % beside.reason)
	_builder.select("wall", "wood")
	var wall := _builder._plan(_hit(Vector3(30, 0, 40), _ground))
	_check(absf(wall.transform.origin.y) < 0.001, "a altura só vale para a fundação")
	_builder.lift = 0.0
	Crafting.creative = false
	_player.global_position = start
	await _settle()


## Pilar deitado na face de uma parede (na altura escolhida), pilar em pé e escada que termina no
## topo de uma fundação erguida.
func _test_pillars_and_stairs() -> void:
	Crafting.creative = true
	var start := _player.global_position
	_player.global_position = Vector3(84, 0.9, 90)
	await _settle()
	_builder.lift = 1.0
	_place("foundation", _hit(Vector3(80, 0, 84), _ground))
	var foundation := _last_piece()
	await _settle()
	var wall_plan := _place("wall", _hit(Vector3(80, 1.0, 82), foundation))
	var wall := _last_piece()
	_check(wall_plan.valid, "parede na fundação erguida (%s)" % wall_plan.reason)
	await _settle()

	var face := wall.global_basis.z.normalized()
	_builder.select("pillar", "wood")
	_check(_builder.is_upright(), "o pilar começa em pé")
	_builder.set_upright(false)
	_builder.lift = 2.0
	var pillar_plan := _place("pillar", _hit(wall.global_position + face * BuildPieces.THICK * 0.5
			+ Vector3.UP * 2.0, wall, face))
	var lying := _last_piece()
	var pillar_local := wall.global_transform.affine_inverse() * lying.global_position
	_check(pillar_plan.valid and not lying.get_meta("form").upright,
			"pilar deitado na face da parede (%s)" % pillar_plan.reason)
	_check(absf(pillar_local.y - 2.0) < 0.01 and absf(absf(pillar_local.z)
			- (BuildPieces.THICK + BuildPieces.section("pillar")) * 0.5) < 0.01,
			"o pilar encosta na face, 2 m acima do pé da parede (%s)" % pillar_local)
	_check(BuildPieces.mesh("pillar", "wood", {"upright": false}).get_aabb().size.x
			> BuildPieces.CELL - 0.01, "o pilar deitado tem o comprimento da célula")
	await _settle()
	_builder.lift = 0.5
	var low_plan := _place("pillar", _hit(wall.global_position + face * BuildPieces.THICK * 0.5
			+ Vector3.UP * 0.5, wall, face))
	_check(low_plan.valid, "outro pilar deitado na mesma face, mais baixo (%s)" % low_plan.reason)
	await _settle()

	_builder.set_upright(true)
	_builder.lift = 0.0
	var standing := _place("pillar", _hit(foundation.global_position + Vector3(1.0, 0, 1.0),
			foundation))
	var post := _last_piece()
	_check(standing.valid and post.get_meta("form").get("upright", false),
			"pilar em pé na fundação (%s)" % standing.reason)
	_check(BuildPieces.mesh("pillar", "wood", {"upright": true}).get_aabb().size.y
			> BuildPieces.WALL_HEIGHT - 0.01, "o pilar em pé tem a altura da parede")
	await _settle()

	var stairs := _place("stairs", _hit(Vector3(80, 0, 89), _ground))
	var steps := _last_piece()
	var rise: float = stairs.form.get("rise", 0.0)
	_check(stairs.valid and absf(rise - 1.0) < 0.01,
			"a escada mede a altura da fundação erguida (%.2f)" % rise)
	_check(absf(steps.global_position.y + rise - foundation.global_position.y) < 0.01,
			"o fim da escada coincide com o topo da fundação")
	var box := BuildPieces.mesh("stairs", "wood", {"rise": rise}).get_aabb()
	_check(box.end.y < rise + 0.05 and box.size.z < BuildPieces.CELL + 0.05,
			"a malha da escada não passa do topo nem da célula (%s)" % box)
	_builder.lift = 0.0
	Crafting.creative = false
	_player.global_position = start
	await _settle()


## As estações (fornalha, bancada geral e mesa de corte) usam o modelo do Blender, custam os
## itens próprios (mesmo escolhendo outro material) e contam como estação só perto delas.
func _test_stations() -> void:
	var start := _player.global_position
	_player.global_position = Vector3(-60, 0.9, 60)
	await _settle()
	_builder.grid = false
	var spots := {"furnace": Vector3(-60, 0, 54), "workbench": Vector3(-50, 0, 54),
			"cutting_table": Vector3(-70, 0, 54)}
	var placed := {}
	for id: String in spots:
		var tall: float = BuildPieces.MODELS[id][2]
		var box := BuildPieces.mesh(id, "wood").get_aabb()
		_check(absf(box.end.y - tall) < 0.01 and box.position.y > -0.05,
				"%s tem a altura do modelo (%.2f m)" % [id, box.end.y])
		var price := BuildPieces.cost(id, "wood")
		var before := {}
		for item: String in price:
			before[item] = _inventory.count_of(item)
		var plan := _place(id, _hit(spots[id], _ground), "wood")
		var paid: bool = plan.valid
		for item: String in price:
			paid = paid and _inventory.count_of(item) == before[item] - price[item]
		_check(paid, "%s gasta %s (%s)" % [id, price, plan.reason])
		placed[id] = _last_piece()
		var visual: MeshInstance3D = placed[id].find_children("*", "MeshInstance3D", true, false)[0]
		_check(visual.mesh == BuildPieces.mesh(id, "wood"), "%s usa o modelo do Blender" % id)
	_check(BuildPieces.cost("furnace", "wood") == {"stone": 12, "clay": 6},
			"a fornalha custa pedra e argila")
	_check(placed.furnace.get_meta("material") == "stone"
			and BuildPieces.display_name("furnace", "wood") == "Fornalha",
			"a fornalha é sempre de pedra")
	await _settle()
	for id: String in spots:
		_check(_builder.station_of(placed[id]) == id, "%s é a estação %s" % [id, id])
		var middle: Vector3 = spots[id] + Vector3(0, BuildPieces.MODELS[id][2] * 0.5, 0)
		var near: Vector3 = spots[id] + Vector3(0, 0.9, 2.5)
		_check(await _aimed_station(near, middle) == placed[id],
				"mirando no %s de perto, ele é a estação mirada" % id)
		_check(await _aimed_station(near, near + Vector3(0, 0.3, 5)) == null,
				"perto do %s, olhando para o outro lado, nenhuma" % id)
		_check(await _aimed_station(spots[id] + Vector3(0, 0.9, 6), middle) == null,
				"mirando no %s de longe, nenhuma" % id)
	_builder.grid = true
	_player.global_position = start
	await _settle()


## A estação que o Builder acha sob a mira com o jogador em `from` e a câmera olhando para
## `target`. O Builder fica bloqueado e o jogador "montado" no resto do teste; aqui os dois
## soltam só durante a conta.
func _aimed_station(from: Vector3, target: Vector3) -> Node3D:
	_player.global_position = from
	await _settle()
	var camera: Camera3D = _rig.get_node("Camera3D")
	camera.global_position = from + Vector3(0, 0.7, 0)
	camera.look_at(target)
	_player.mount = null
	_builder.blocked = false
	_builder._process(0.0)
	_builder.blocked = true
	_player.mount = _root
	return _builder.aimed_station


## Escada em cima da fundação e do piso, entre duas paredes, como dentro de uma casa.
func _test_stairs_inside() -> void:
	Crafting.creative = true
	var start := _player.global_position
	_player.global_position = Vector3(-60, 0.9, -60)
	await _settle()
	_builder.lift = 0.0
	_place("foundation", _hit(Vector3(-60, 0, -66), _ground))
	var foundation := _last_piece()
	await _settle()
	var cell := BuildPieces.CELL
	var floor_plan := _place("floor", _hit(foundation.global_position + Vector3(cell, 0, 0),
			_ground))
	var floor_piece := _last_piece()
	_check(floor_plan.valid, "piso ao lado da fundação (%s)" % floor_plan.reason)
	await _settle()
	# Paredes dos lados (X) das duas células, a do meio dividida: girar 90° deixa a parede ao
	# longo de Z.
	_builder.turn = PI * 0.5
	for spot: Array in [[foundation, -1.0], [foundation, 1.0], [floor_piece, 1.0]]:
		var base: Node3D = spot[0]
		var wall := _place("wall", _hit(base.global_position
				+ Vector3(spot[1] * cell * 0.45, 0, 0), base))
		_check(wall.valid, "parede do lado (%s)" % wall.reason)
		await _settle()
	_builder.turn = 0.0
	# Paredes no fundo (para onde a escada sobe) e na frente (de onde ela sai), como na casa
	# fechada: a parede fica no meio da linha e entra meia espessura na célula.
	for base: Node3D in [foundation, floor_piece]:
		for side: float in [-1.0, 1.0]:
			var wall := _place("wall", _hit(base.global_position + Vector3(0, 0, side * cell * 0.45),
					base))
			_check(wall.valid, "parede no fundo ou na frente (%s)" % wall.reason)
			await _settle()
	for base: Node3D in [foundation, floor_piece]:
		var stairs := _place("stairs", _hit(base.global_position + Vector3(0.2, 0, 0.3), base))
		_check(stairs.valid, "escada em cima d%s, cercada de paredes (%s)"
				% ["a fundação" if base == foundation else "o piso", stairs.reason])
		_check(absf(_last_piece().global_position.y - base.global_position.y) < 0.01,
				"a escada começa no topo dela")
		await _settle()
		var again := _place("stairs", _hit(base.global_position + Vector3(0.2, 0, 0.3), base))
		_check(not again.valid, "duas escadas no mesmo lugar não (%s)" % again.reason)
	Crafting.creative = false
	_player.global_position = start
	await _settle()


## O baú custa tábuas, tem 24 espaços próprios, abre com aviso, avisa quando o jogador se
## afasta, não desmonta cheio e volta do save com os itens.
func _test_chest() -> void:
	var start := _player.global_position
	_player.global_position = Vector3(60, 0.9, -60)
	await _settle()
	_inventory.add("plank", 20)
	var planks := _inventory.count_of("plank")
	_builder.grid = false
	var plan := _place("chest", _hit(Vector3(60, 0, -63), _ground), "stone")
	var chest_body := _last_piece()
	_builder.grid = true
	_check(plan.valid and _inventory.count_of("plank") == planks - 8
			and chest_body.get_meta("material") == "wood",
			"o baú gasta 8 tábuas e é de madeira (%s)" % plan.reason)
	var chest: Inventory = chest_body.get_meta("chest")
	_check(chest.slots.size() == Inventory.CHEST_SIZE, "o baú tem %d espaços" % chest.slots.size())
	var opened := []
	var left := []
	_builder.chest_opened.connect(func(inv: Inventory) -> void: opened.append(inv))
	_builder.chest_left.connect(func(inv: Inventory) -> void: left.append(inv))
	_builder.open_chest(chest_body)
	_check(opened == [chest], "abrir o baú avisa com o inventário dele")
	chest.add("stone", 5)
	_check(_builder.remove_blocker(chest_body) == "Esvazie o baú primeiro",
			"baú com itens não desmonta")
	await process_frame
	_check(left.is_empty(), "perto, o baú continua aberto")
	_player.global_position = Vector3(60, 0.9, -50)
	await process_frame
	_check(left == [chest], "longe, o baú avisa que o jogador saiu")
	var saved := _builder.save_state()
	var loaded := Builder.new()
	_root.add_child(loaded)
	loaded.setup(_player, _rig, _inventory, TerrainParams.new())
	loaded.load_state(saved)
	var copy := loaded.get_node("Pecas").get_child(loaded.get_node("Pecas").get_child_count() - 1)
	_check(copy.get_meta("chest").count_of("stone") == 5, "o save guarda o que está no baú")
	loaded.free()
	chest.remove("stone", 5)
	_check(_builder.remove_blocker(chest_body) == "", "baú vazio desmonta")
	_builder._remove(chest_body)
	_player.global_position = start
	await _settle()


## Quebrar golpeando: a mão leva 5 golpes na madeira e 8 na pedra, o machado acelera a madeira, a
## peça só sai no último golpe e devolve metade do que custou.
func _test_break() -> void:
	var start := _player.global_position
	_player.global_position = Vector3(-90, 0.9, 0)
	await _settle()
	_inventory.add("plank", 20)
	_builder.grid = false
	_place("wall", _hit(Vector3(-90, 0, -3), _ground))
	var wall := _last_piece()
	_place("pillar", _hit(Vector3(-86, 0, -3), _ground), "stone")
	var pillar := _last_piece()
	_builder.grid = true
	await _settle()
	_select_hotbar("hammer")
	var planks := _inventory.count_of("plank")
	for k in 4:
		_builder.strike(wall)
	_check(not wall.is_queued_for_deletion() and absf(_builder.break_progress(wall) - 0.8) < 0.01,
			"quatro golpes com a mão não quebram a parede de madeira (80%)")
	_builder.strike(wall)
	_check(wall.is_queued_for_deletion() and _inventory.count_of("plank") == planks + 2,
			"o quinto quebra e devolve 2 das 4 tábuas")
	for k in 7:
		_builder.strike(pillar)
	_check(not pillar.is_queued_for_deletion(), "a pedra aguenta sete golpes com a mão")
	_builder.strike(pillar)
	_check(pillar.is_queued_for_deletion(), "e quebra no oitavo")
	await _settle()

	_builder.grid = false
	_place("wall", _hit(Vector3(-90, 0, -3), _ground))
	var second := _last_piece()
	_builder.grid = true
	await _settle()
	_inventory.add("stone_axe", 1)
	_select_hotbar("stone_axe")
	for k in 2:
		_builder.strike(second)
	_check(not second.is_queued_for_deletion(), "com o machado, dois golpes não bastam")
	_builder.strike(second)
	_check(second.is_queued_for_deletion(), "o machado de pedra quebra a parede em três golpes")
	_select_hotbar("hammer")
	_player.global_position = start
	await _settle()


func _select_hotbar(id: String) -> void:
	for k in Inventory.HOTBAR_SIZE:
		if _inventory.slots[_inventory.hotbar_slot(k)].get("id") == id:
			_inventory.select(k)
			return
	assert(false, "%s não está na hotbar" % id)


func _test_free() -> void:
	_builder.grid = false
	_builder.turn = Builder.FREE_TURN
	Crafting.creative = true
	var spot := Vector3(5.3, 0, -3.7)
	var plan := _place("wall", _hit(spot, _ground))
	_check(plan.valid and _last_piece().global_position.is_equal_approx(spot),
			"sem grade a peça fica exatamente na mira")
	Crafting.creative = false


## Salva pelo mesmo caminho do save do mundo (ConfigFile em texto) e carrega num Builder novo:
## mesmas peças no mesmo lugar, com a porta aberta.
func _test_save() -> void:
	Crafting.creative = true
	_builder.grid = true
	_player.global_position = Vector3(-40, 0.9, -40)
	await _settle()
	var wall := _place("wall_door", _hit(Vector3(-40, 0, -44), _ground))
	var host := _last_piece()
	await _settle()
	var door := _place("door", _hit(host.global_position + Vector3.UP, host))
	_check(wall.valid and door.valid, "parede com porta para salvar (%s %s)" % [wall.reason,
			door.reason])
	_builder._toggle_door(host.get_node("Insert/Pivot").get_child(0))
	Crafting.creative = false
	await create_timer(0.5).timeout
	var config := ConfigFile.new()
	config.set_value("construcao", "data", _builder.save_state())
	var reread := ConfigFile.new()
	_check(reread.parse(config.encode_to_text()) == OK, "o save das peças vira texto e volta")
	var loaded := Builder.new()
	_root.add_child(loaded)
	loaded.setup(_player, _rig, _inventory, TerrainParams.new())
	loaded.load_state(reread.get_value("construcao", "data"))
	var before := _builder.get_node("Pecas").get_children()
	var after := loaded.get_node("Pecas").get_children()
	_check(after.size() == before.size() and after.size() > 3,
			"carregou as %d peças (%d no save)" % [after.size(), before.size()])
	var same := true
	for k in mini(before.size(), after.size()):
		same = same and before[k].get_meta("piece") == after[k].get_meta("piece") \
				and before[k].global_transform.is_equal_approx(after[k].global_transform)
	_check(same, "cada peça volta com o mesmo tipo e lugar")
	var pivot := after[after.size() - 1].get_node_or_null("Insert/Pivot") as Node3D
	_check(pivot != null and pivot.get_meta("open") and absf(pivot.rotation.y) > 1.0,
			"a porta volta no vão e aberta")
	loaded.queue_free()
