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
	await _test_blockers()
	await _test_sized_slab()
	await _test_pillars_and_stairs()
	await _test_stations()
	await _test_sized_wall()
	await _test_roof()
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


## Pilar em pé de tamanho livre, com o pé em `foot`.
func _place_post(foot: Vector3, height: float, material := "wood") -> Dictionary:
	_builder.select("pillar", material)
	_builder.set_upright(true)
	_builder._grid_frame = Transform3D(Basis.IDENTITY, foot)
	var plan := _builder.plan_post(foot, foot, height)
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

	var stone := _place_post(Vector3(3, 0, -10), 4.0, "stone")
	_check(stone.valid and _inventory.count_of("stone_block") == 48,
			"pilar de pedra de 4 m gasta 2 blocos de pedra")
	await _settle()


func _test_openings() -> void:
	var start := _player.global_position
	_player.global_position = Vector3(20, 0.9, -30)
	_builder.grid = true
	_builder._grid_frame = Transform3D.IDENTITY
	await _settle()
	var miss := _place("door", _hit(Vector3(24, 0, -30), _ground))
	_check(not miss.valid, "porta fora de um vão não vale (%s)" % miss.reason)
	_builder.select("wall", "wood")
	_builder.target = _builder.plan_wall(Vector3(16, 0, -33), Vector3(24, 0, -33), 4.0)
	_builder._place()
	var wall := _last_piece()
	var place := wall.global_transform
	await _settle()

	# O vão: antes do primeiro clique, o fantasma no tamanho padrão com o meio na mira (a porta no
	# pé); o clique prende o canto de baixo, e o oposto anda com a mira a partir do padrão.
	_builder.select("wall_door", "wood")
	var planks := _inventory.count_of("plank")
	var form: Dictionary = wall.get_meta("form")
	var mark := _builder._plan_opening(_hit(place * Vector3(2.1, 1.5, -0.2), wall, place.basis.z))
	var standard := BuildPieces.opening_size("door")
	_check(mark.valid and is_equal_approx(mark.opening.x, 2.0) and is_equal_approx(mark.opening.y, 0.0)
			and is_equal_approx(mark.opening.w, standard.x)
			and is_equal_approx(mark.opening.h, standard.y)
			and (mark.corner as Vector2).is_equal_approx(Vector2(1.0, 0.0)),
			"o fantasma da porta começa no tamanho padrão, no pé, com o meio na mira (%s %s)" % [
			mark.reason, mark.get("opening")])
	var wider := _builder.fit_opening("door", form, mark.corner, mark.far + Vector2(0.25, -0.7))
	_check(wider.reason == "" and is_equal_approx(wider.opening.w, standard.x + 0.25)
			and is_equal_approx(wider.opening.h, standard.y - 0.7)
			and is_equal_approx(wider.opening.x, 2.125),
			"esticando, o canto oposto anda com a mira (%s %s)" % [wider.reason, wider.opening])
	var thin := _builder.fit_opening("door", form, mark.corner, Vector2(1.2, 2.0))
	_check(thin.reason.begins_with("Estique mais"), "vão fino demais não vai (%s)" % thin.reason)
	var door_cut := _builder._opening_plan(wall, mark.opening, "")
	door_cut.valid = true
	_builder.target = door_cut
	_builder._place()
	_check(_inventory.count_of("plank") == planks, "abrir o vão não gasta material")
	_check(BuildPieces.openings(wall.get_meta("form")).size() == 1, "a parede guarda o vão")
	await _settle()
	var space := _builder.get_world_3d().direct_space_state
	var through := PhysicsRayQueryParameters3D.create(place * Vector3(2, 1.5, -2),
			place * Vector3(2, 1.5, 2), BuildPieces.PIECE_LAYER)
	_check(space.intersect_ray(through).is_empty(), "dá para passar pelo vão")
	var beside := PhysicsRayQueryParameters3D.create(place * Vector3(-2, 1.5, -2),
			place * Vector3(-2, 1.5, 2), BuildPieces.PIECE_LAYER)
	_check(not space.intersect_ray(beside).is_empty(), "do lado do vão a parede continua")
	var edge := _builder._plan_opening(_hit(place * Vector3(3.1, 1, -0.2), wall, place.basis.z))
	_check(edge.has("closing"), "mirando perto do vão aberto, é para fechar ele")

	_builder.select("wall_window", "wood")
	form = wall.get_meta("form")
	var window_mark := _builder._plan_opening(_hit(place * Vector3(-1.4, 2.3, 0.2), wall,
			-place.basis.z))
	_check(window_mark.valid and is_equal_approx(window_mark.opening.x, -1.5)
			and is_equal_approx(window_mark.opening.y, 1.5)
			and is_equal_approx(window_mark.opening.h, BuildPieces.opening_size("window").y),
			"o fantasma da janela começa no padrão e segue a mira na altura também (%s)"
			% window_mark.get("opening"))
	var window_fit := {"opening": window_mark.opening, "reason": ""}
	var close := _builder.fit_opening("window", form, Vector2(0, 1.5), Vector2(1.5, 3.0))
	_check(close.reason == "Muito perto de outro vão", "vão encostado em outro não vai (%s)"
			% close.reason)
	var high := _builder.fit_opening("window", form, Vector2(-2.5, 1.5), Vector2(-0.5, 9))
	_check(high.reason == "" and high.opening.y + high.opening.h <= 4.0 - 0.32 - 0.16 + 0.001,
			"esticando acima da parede, a janela para embaixo da viga")
	_builder.grid = false
	_check(is_equal_approx(_builder.default_opening("window", form, Vector2(-1.37, 2.33)).opening.x,
			-1.37), "sem a grade, o vão fica onde mirou")
	_builder.grid = true
	var window_cut := _builder._opening_plan(wall, window_fit.opening, "")
	window_cut.valid = true
	_builder.target = window_cut
	_builder._place()
	await _settle()
	_check(Builder.corner_reason("door", {"length": 1.4, "height": 4.0}).begins_with("Parede curta"),
			"parede curta não cabe vão")
	_check(Builder.corner_reason("door", {"length": 5.0, "height": 1.0}).begins_with("Parede baixa"),
			"parede baixa não cabe vão")

	# A porta e a janela entram no vão do tipo delas, mirando na parede ou pelo buraco.
	var sticks := _inventory.count_of("stick")
	var door := _place("door", _hit(place * Vector3(2.8, 1, -0.2), wall, place.basis.z))
	var inserted := _builder._insert_at(wall, 0)
	_check(door.valid and inserted != null, "porta entra no vão de porta (%s)" % door.reason)
	_check(_inventory.count_of("stick") == sticks - 2, "a porta gastou 2 gravetos")
	_check(inserted.position.is_equal_approx(Vector3(2, 0, 0)), "a porta fica no vão escolhido")
	var leaf := (inserted.find_child("Visual", true, false) as MeshInstance3D).mesh.get_aabb()
	_check(absf(leaf.size.x - 2.0) < 0.15 and absf(leaf.size.y - 3.2) < 0.15
			and is_equal_approx((inserted.get_node("Pivot") as Node3D).position.x, -1.0),
			"a porta tem o tamanho do vão, com a dobradiça na borda dele (%s)" % leaf)
	var twice := _place("door", _hit(place * Vector3(2, 1, -0.2), wall, place.basis.z))
	_check(not twice.valid, "o vão ocupado não aceita outra porta (%s)" % twice.reason)
	var wrong := _place("window", _hit(place * Vector3(2, 1, -0.2), wall, place.basis.z))
	_check(not wrong.valid, "janela não entra no vão de porta (%s)" % wrong.reason)
	var eye := place * Vector3(-1.5, 2.3, -3)
	var ground := place * Vector3(-1.5, 0, 6)
	var window := _place("window", _hit(ground, _ground, Vector3.UP, (ground - eye).normalized()))
	_check(window.valid and _builder._insert_at(wall, 1) != null,
			"a janela entra mirando pelo buraco do vão (%s)" % window.reason)
	await _settle()
	var pivot := inserted.get_node("Pivot") as Node3D
	_builder._toggle_door(pivot.get_child(0))
	_check(pivot.get_meta("open"), "a porta abre")

	# Fechar o vão devolve a porta; a janela passa a ser o vão 0.
	_builder.select("wall_door", "wood")
	planks = _inventory.count_of("plank")
	var shut := _builder._plan_opening(_hit(place * Vector3(2, 1, -0.2), wall, place.basis.z))
	_check(shut.has("closing"), "mirando no vão aberto, a ferramenta fecha")
	_builder.target = shut
	_builder._close_opening(shut.host, shut.closing)
	_check(BuildPieces.openings(wall.get_meta("form")).size() == 1
			and _inventory.count_of("plank") == planks + 4
			and _inventory.count_of("stick") == sticks - 2,
			"fechar o vão devolve a porta (a janela fica com os gravetos dela)")
	_check(_builder._insert_at(wall, 0) != null and _builder._insert_at(wall, 0).get_meta("piece")
			== "window", "a janela continua no vão dela")
	await _settle()
	_check(not space.intersect_ray(through).is_empty(), "o vão fechado volta a bloquear")
	planks = _inventory.count_of("plank")
	_builder._remove(wall)
	_check(_inventory.count_of("plank") == planks + 7 + 2, "desmontar a parede devolve ela e a janela")
	_player.global_position = start
	await _settle()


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


## Fundação e piso de tamanho livre: retângulo alinhado à grade entre dois cantos, custo pela
## área, a fundação com o topo na altura escolhida, cantos que encaixam nos de outra placa, os
## três cliques e a meia parede e o meio piso dos saves antigos.
func _test_sized_slab() -> void:
	Crafting.creative = true
	var start := _player.global_position
	_player.global_position = Vector3(40, 0.9, 40)
	await _settle()
	_builder.select("foundation", "wood")
	_builder.grid = true
	_builder._grid_frame = Transform3D(Basis.IDENTITY, Vector3(40, 0, 40))
	var plan := _builder.plan_slab(Vector3(38, 0, 44), Vector3(42, 0, 47), 1.0)
	_check(plan.valid and plan.transform.origin.is_equal_approx(Vector3(40, 1, 45.5)),
			"fundação de 4 x 3 m com o topo 1 m acima (%s %s)" % [plan.reason, plan.transform.origin])
	_check(BuildPieces.cost("foundation", "wood", plan.form) == {"plank": 3},
			"12 m² de fundação custam 3 tábuas")
	_check(BuildPieces.size_text("foundation", plan.form) == "4 × 3 m, 1 m de altura",
			"medidas da fundação (%s)" % BuildPieces.size_text("foundation", plan.form))
	_builder.target = plan
	_builder._place()
	var base := _last_piece()
	var box := (base.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D)
	_check((box.shape as BoxShape3D).size.is_equal_approx(Vector3(4, 1 + BuildPieces.BURY, 3)),
			"a colisão vai do topo até 1 m abaixo do chão (%s)" % (box.shape as BoxShape3D).size)
	await _settle()
	_check(_builder._snap_end(Vector3(42.3, 1, 44.2)).is_equal_approx(Vector3(42, 1, 44)),
			"o canto encaixa no canto do topo de outra fundação")
	_builder._drag_start = Vector3(42, 0, 44)
	_check(is_equal_approx(_builder._snap_top(0.85, Vector3(44, 0, 45)), 1.0),
			"a altura acerta com o topo da fundação vizinha")
	var thin := _builder.plan_slab(Vector3(30, 0, 40), Vector3(30.3, 0, 44), 0.0)
	_check(not thin.valid, "estreita demais não vai (%s)" % thin.reason)
	var over := _builder.plan_slab(Vector3(39, 0, 45), Vector3(41, 0, 47), 1.0)
	_check(not over.valid and over.reason == "Já tem uma peça aqui",
			"fundação em cima de outra é bloqueada")

	# Os três cliques da fundação: canto, canto oposto e altura.
	var count := _builder.placed_count()
	_builder.target = {"valid": true, "reason": "", "form": {"height": 0.5},
			"transform": Transform3D(Basis.IDENTITY, Vector3(48, 0.5, 40))}
	_builder.drag = Builder.Drag.START
	_builder._advance_drag()
	_check(_builder.drag == Builder.Drag.LENGTH
			and _builder._drag_start.is_equal_approx(Vector3(48, 0, 40)),
			"o 1º clique marca o canto no pé da fundação")
	_builder.target = _builder.plan_slab(Vector3(48, 0, 40), Vector3(51, 0, 42), 0.5)
	_builder._advance_drag()
	_check(_builder.drag == Builder.Drag.HEIGHT
			and _builder._drag_end.is_equal_approx(Vector3(51, 0, 42)),
			"o 2º clique marca o canto oposto")
	_builder.target = _builder.plan_slab(Vector3(48, 0, 40), Vector3(51, 0, 42), 0.75)
	_builder._advance_drag()
	_check(_builder.drag == Builder.Drag.START and _builder.placed_count() == count + 1
			and is_equal_approx(_builder.height_of("foundation"), 0.75),
			"o 3º clique coloca, e a próxima começa com a mesma altura")

	# O piso tem dois cliques e a grossura fixa.
	_builder.select("floor", "wood")
	var floor_plan := _builder.plan_slab(Vector3(30, 0, 36), Vector3(32, 0, 39), 3.0)
	_check(floor_plan.valid and is_equal_approx(floor_plan.transform.origin.y, 0.0)
			and not floor_plan.form.has("height"), "o piso não sobe (%s)" % floor_plan.reason)
	_check(BuildPieces.cost("floor", "wood", floor_plan.form) == {"plank": 1},
			"6 m² de piso custam 1 tábua")
	_builder.target = {"valid": true, "reason": "", "form": {},
			"transform": Transform3D(Basis.IDENTITY, Vector3(30, 0, 36))}
	_builder.drag = Builder.Drag.START
	_builder._advance_drag()
	_builder.target = floor_plan
	_builder._advance_drag()
	_check(_builder.drag == Builder.Drag.START and _builder.placed_count() == count + 2,
			"o 2º clique já coloca o piso")
	_check(BuildPieces.mesh("floor", "wood", floor_plan.form).get_aabb().size.x < 2.01,
			"a malha do piso não passa da borda")

	# Piso no alto de uma parede: encaixa nas quinas de fora do topo e, esticado até ela, passa
	# para a face de lá, dos dois lados.
	_builder.select("wall", "wood")
	_builder._grid_frame = Transform3D.IDENTITY
	_builder.target = _builder.plan_wall(Vector3(30, 0, 33), Vector3(34, 0, 33), 3.0)
	_builder._place()
	var tall := _last_piece()
	await _settle()
	_builder.select("floor", "wood")
	var face := BuildPieces.THICK * 0.5
	var level := 3.0 + BuildPieces.FLOOR_THICK
	_check(_builder._snap_end(Vector3(34.4, level, 32.6)).is_equal_approx(Vector3(34 + face,
			level, 33 - face)), "o piso encaixa na quina de fora do topo da parede, por cima dela")
	_builder._drag_start = Vector3(32, level, 30)
	_check(_builder._past_wall(Vector3(32.5, level, 32.8), tall).is_equal_approx(Vector3(32.5,
			level, 33 + face)), "vindo de um lado, a borda passa para a face de lá")
	_builder._drag_start = Vector3(32, level, 36)
	_check(_builder._past_wall(Vector3(32.5, level, 33.2), tall).is_equal_approx(Vector3(32.5,
			level, 33 - face)), "vindo do outro lado, também")
	_check(_builder._past_wall(Vector3(40, level, 33.2), tall).x < 34 + face + 0.001,
			"e não passa da ponta da parede")
	# Mirando na face da parede, o canto fica rente à face mirada, na altura mirada, e o piso
	# cabe dos dois lados.
	_builder.grid = false
	var side_a := _builder._onto_face(Vector3(32, 1.7, 33), tall, Vector3(32, 1.7, 33 - face))
	_check(side_a.is_equal_approx(Vector3(32, 1.7, 33 - face)),
			"canto na face de um lado, na altura mirada (%s)" % side_a)
	var side_b := _builder._onto_face(Vector3(32, 1.7, 33), tall, Vector3(32, 1.7, 33 + face))
	_check(side_b.is_equal_approx(Vector3(32, 1.7, 33 + face)), "e do outro lado (%s)" % side_b)
	_check(_builder.plan_slab(side_a, side_a + Vector3(2, 0, -2), 0.0).valid,
			"piso na face de um lado")
	_check(_builder.plan_slab(side_b, side_b + Vector3(2, 0, 2), 0.0).valid,
			"piso na face do outro lado")
	_builder.grid = true
	var stepped := _builder._onto_face(Vector3(32, 0, 33), tall, Vector3(32, 1.7, 33 + face))
	_check(is_equal_approx(stepped.y, 1.5), "com a grade, a altura vai de 0,5 em 0,5 m")
	var cover := _builder.plan_slab(Vector3(30 - face, level, 33 - face),
			Vector3(34 + face, level, 36), 0.0)
	_check(cover.valid, "piso apoiado no topo da parede, cobrindo ela (%s)" % cover.reason)

	# Saves antigos: a meia parede e o meio piso viram parede e piso.
	_builder.load_state({"pieces": [{"piece": "half_wall", "material": "wood",
			"transform": Transform3D(Basis.IDENTITY, Vector3(30, 0, 30)),
			"frame": Transform3D.IDENTITY, "paid": {}, "form": {}}]})
	var half := _last_piece()
	_check(half.get_meta("piece") == "wall"
			and is_equal_approx(BuildPieces.sized_height("wall", half.get_meta("form")),
			BuildPieces.LEVEL), "a meia parede do save vira parede da metade da altura")
	_builder.select("wall", "wood")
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
	# Fundação de uma célula com o topo 1 m acima do chão, com a grade num canto dela, como as
	# peças de grade fixa esperam.
	_builder.select("foundation", "wood")
	var facing := Basis(Vector3.UP, _rig.yaw + PI + _builder.turn)
	var middle := Vector3(80, 0, 84)
	var corner := facing * Vector3(BuildPieces.CELL * 0.5, 0, BuildPieces.CELL * 0.5)
	_builder._grid_frame = Transform3D(facing, middle + corner)
	_builder.target = _builder.plan_slab(middle - corner, middle + corner, 1.0)
	_builder._place()
	var foundation := _last_piece()
	await _settle()
	var wall_plan := _place("wall", _hit(Vector3(80, 1.0, 82), foundation))
	var wall := _last_piece()
	_check(wall_plan.valid, "parede na fundação erguida (%s)" % wall_plan.reason)
	await _settle()

	var face := wall.global_basis.z.normalized()
	var top := wall.global_position.y + BuildPieces.sized_height("wall", wall.get_meta("form"))

	# Pilar em pé: marca o pé e já sobe a altura (sem o passo do comprimento).
	_builder.select("pillar", "wood")
	_builder.set_upright(true)
	_check(_builder.is_upright(), "o pilar começa em pé")
	var foot_plan := _builder._plan_sized(_hit(foundation.global_position + Vector3(1.3, 0, 1.2),
			foundation))
	_check(foot_plan.valid, "marca o pé do pilar na fundação (%s)" % foot_plan.reason)
	_builder.target = foot_plan
	_builder._advance_drag()
	_check(_builder.drag == Builder.Drag.HEIGHT, "o pilar em pé vai direto para a altura")
	var standing := _builder.plan_post(_builder._drag_start, _builder._drag_start, 3.0)
	_check(standing.valid and is_equal_approx(standing.form.length, 3.0),
			"pilar em pé de 3 m (%s)" % standing.reason)
	_builder.target = standing
	_builder._advance_drag()
	var post := _last_piece()
	_check(_builder.drag == Builder.Drag.START and post.get_meta("piece") == "pillar"
			and post.get_meta("form").upright, "o 2º clique coloca o pilar em pé")
	var post_box := (post.get_node("Visual") as MeshInstance3D).mesh.get_aabb()
	_check(absf(post_box.size.y - 3.0) < 0.1, "o pilar tem a altura esticada (%s)" % post_box.size)
	await _settle()
	_builder._drag_start = post.global_position
	_check(is_equal_approx(_builder._snap_post_top(top - post.global_position.y - 0.15),
			top - post.global_position.y), "a altura do pilar encaixa no topo da parede perto")

	# Na face da parede, o pilar encosta nela na altura mirada.
	var on_wall := _builder._plan_sized(_hit(wall.global_position + face * BuildPieces.THICK * 0.5
			+ wall.global_basis.x * 1.0 + Vector3.UP * 2.0, wall, face))
	var wall_local: Vector3 = wall.global_transform.affine_inverse() * on_wall.transform.origin
	_check(on_wall.valid and absf(wall_local.y - 2.0) < 0.01 and absf(absf(wall_local.z)
			- (BuildPieces.THICK + BuildPieces.section("pillar")) * 0.5) < 0.01,
			"o pilar encosta na face, na altura mirada (%s %s)" % [on_wall.reason, wall_local])
	# A viga começa na face e corre rente a ela.
	_builder.set_upright(false)
	var beam_start := _builder._plan_sized(_hit(wall.global_position
			+ face * BuildPieces.THICK * 0.5 - wall.global_basis.x * 2.0 + Vector3.UP * 2.0, wall,
			face))
	_builder.target = beam_start
	_builder._advance_drag()
	_check(_builder.drag == Builder.Drag.LENGTH and _builder._drag_wall == wall,
			"a viga marca a ponta na face da parede")
	var loose := wall.global_position + wall.global_basis.x * 1.7 + face * 1.5 + Vector3.UP * 2.0
	var along := _builder._along_face(loose, wall)
	var along_local := wall.global_transform.affine_inverse() * along
	var start_local := wall.global_transform.affine_inverse() * _builder._drag_start
	_check(absf(along_local.z - start_local.z) < 0.01 and absf(along_local.y - 2.0) < 0.01,
			"a outra ponta fica rente à face, na mesma altura (%s)" % along_local)
	var beam := _builder.plan_post(_builder._drag_start, along)
	_check(beam.valid and absf(beam.form.length - absf(along_local.x - start_local.x)) < 0.01,
			"viga esticada ao longo da face (%s)" % beam.reason)
	_builder.target = beam
	_builder._advance_drag()
	var lying := _last_piece()
	_check(not lying.get_meta("form").upright and _builder.drag == Builder.Drag.START,
			"o 2º clique coloca a viga deitada")
	await _settle()
	var wall_end := wall.global_transform * Vector3(BuildPieces.sized_length(wall.get_meta("form"))
			* 0.5, BuildPieces.sized_height("wall", wall.get_meta("form")), 0)
	_check(_builder._snap_end(wall_end + Vector3(0.2, 0.1, 0.2)).is_equal_approx(wall_end),
			"a ponta da viga encaixa na ponta de cima da parede")
	_check(BuildPieces.cost("pillar", "wood", {"length": 3.0}) == {"plank": 2},
			"o pilar custa 1 tábua a cada 2 m")
	_builder.set_upright(true)

	# Escada do chão até o topo da fundação erguida (1 m), acertando a altura sozinha.
	_builder.select("stairs", "wood")
	var stairs_foot := Vector3(80, 0, 90.5)
	var stairs_end := Vector3(80, 0, 86.5)
	var rise := _builder._top_ahead(stairs_foot, stairs_end)
	_check(absf(rise - 1.0) < 0.01, "a escada mede o topo da fundação à frente (%.2f)" % rise)
	var steep := _builder.plan_stairs(stairs_foot, stairs_foot + Vector3(0, 0, -1.5), 2.0)
	_check(not steep.valid and steep.reason.begins_with("Íngreme"),
			"mais de 45° não vai (%s)" % steep.reason)
	var stairs := _builder.plan_stairs(stairs_foot, stairs_end, rise)
	_check(stairs.valid, "escada de 4 m até a fundação (%s)" % stairs.reason)
	_builder.target = stairs
	_builder._place()
	var steps := _last_piece()
	_check(absf(steps.global_position.y + rise - foundation.global_position.y) < 0.01,
			"o fim da escada coincide com o topo da fundação")
	var box := (steps.get_node("Visual") as MeshInstance3D).mesh.get_aabb()
	_check(box.end.y < rise + 0.05 and absf(box.size.z - 4.0) < 0.1,
			"a malha da escada vai do pé até o fim, sem passar do topo (%s)" % box)
	await _settle()
	var climb := steps.global_transform * Vector3(0, 0, 2.0)
	var down := PhysicsRayQueryParameters3D.create(climb + Vector3.UP * 3.0, climb,
			BuildPieces.PIECE_LAYER)
	var ramp := _builder.get_world_3d().direct_space_state.intersect_ray(down)
	_check(not ramp.is_empty() and absf(ramp.position.y - 0.5) < 0.2,
			"a rampa invisível acompanha os degraus (%s)" % ramp.get("position"))

	# De cima para baixo: começando no topo da fundação e mirando no chão, a escada sai reta da
	# borda (do lado da mira) e desce até o chão.
	_builder.grid = true
	_builder._grid_frame = foundation.get_meta("frame")
	var place := foundation.global_transform
	_builder._drag_start = place * Vector3(1.2, 0, 0.6)
	var ground_aim := place * Vector3(5.8, 0, 1.4)
	ground_aim.y = 0.0
	var descent := _builder.plan_stairs_down(ground_aim)
	var foot_local: Vector3 = place.affine_inverse() * descent.transform.origin
	var top_local: Vector3 = place.affine_inverse() * (descent.transform * Vector3(0, descent.form.height,
			descent.form.length))
	_check(descent.valid and descent.get("down", false) and absf(descent.form.height - 1.0) < 0.01,
			"escada descendo do topo da fundação até o chão (%s)" % descent.reason)
	# O ponto marcado é a quina: o meio da escada fica meia largura ao lado dele.
	var half_width := BuildPieces.stairs_width(descent.form) * 0.5
	_check(absf(top_local.x - 2.5) < 0.01 and absf(absf(top_local.z - 0.6) - half_width) < 0.01
			and absf(top_local.y) < 0.01, "o topo dela fica rente à borda (%s)" % top_local)
	_check(absf(foot_local.x - 5.5) < 0.01 and absf(absf(foot_local.z - 0.6) - half_width) < 0.01,
			"o pé fica no chão, reto da borda, a 3 m dela (%s)" % foot_local)
	_builder.target = descent
	_builder._place()
	await _settle()
	var close_aim := place * Vector3(2.9, 0, -1.0)
	close_aim.y = 0.0
	_builder._drag_start = place * Vector3(1.2, 0, -1.0)
	var steep_down := _builder.plan_stairs_down(close_aim)
	_check(not steep_down.valid, "perto demais da borda, íngreme demais (%s)" % steep_down.reason)
	# A escada que desce passa do 2º clique para a largura, com o pé no chão.
	_builder.select("stairs", "wood")
	_builder.drag = Builder.Drag.LENGTH
	_builder._drag_start = place * Vector3(1.2, 0, 1.8)
	var wide_aim := place * Vector3(5.8, 0, 1.8)
	wide_aim.y = 0.0
	_builder.target = _builder.plan_stairs_down(wide_aim)
	_builder._advance_drag()
	_check(_builder.drag == Builder.Drag.WIDTH and absf(_builder._drag_start.y) < 0.01
			and absf(_builder._drag_height - 1.0) < 0.01,
			"a escada que desce vai para o passo da largura, do chão (%s)" % _builder._drag_start)
	_builder.drag = Builder.Drag.START
	# Largura e degraus escolhidos.
	_builder.stairs_steps = 0
	var plain := _builder.plan_stairs(Vector3(90, 0, 96), Vector3(90, 0, 92), 2.0)
	_check(BuildPieces.stairs_steps(plain.form) == 7 and not plain.form.has("steps"),
			"sem escolher, um degrau a cada 0,3 m (%d)" % BuildPieces.stairs_steps(plain.form))
	var more := InputEventAction.new()
	more.action = "build_more"
	more.pressed = true
	_builder.target = plain
	var was_mount := _player.mount
	var was_blocked := _builder.blocked
	_player.mount = null
	_builder.blocked = false
	_select_hotbar("hammer")
	_builder._unhandled_input(more)
	_player.mount = was_mount
	_builder.blocked = was_blocked
	_check(_builder.stairs_steps == 8, "a tecla de mais degraus soma um (%d)" % _builder.stairs_steps)
	var wide := _builder.plan_stairs(Vector3(90, 0, 96), Vector3(90, 0, 92), 2.0, 3.5)
	var treads := BuildPieces.parts("stairs", wide.form).filter(
			func(part: Dictionary) -> bool: return part.check)
	_check(wide.valid and treads.size() == 8 and is_equal_approx(treads[0].size.x, 3.5),
			"escada de 3,5 m de largura com 8 degraus (%s %d)" % [wide.reason, treads.size()])
	# A largura abre da quina marcada para um lado só, como o comprimento da parede.
	for side: float in [1.0, -1.0]:
		_builder.stairs_side = side
		var sided := _builder.plan_stairs(Vector3(90, 0, 96), Vector3(90, 0, 92), 2.0, 3.0)
		var shift: Vector3 = sided.transform.origin - Vector3(90, 0, 96)
		_check(shift.is_equal_approx(Vector3(1.5 * side, 0, 0)),
				"a escada abre para o lado %+d da quina (%s)" % [side, shift])
	_builder.stairs_side = 1.0
	_builder.stairs_steps = 0
	# Na lateral da fundação (face vertical), o ponto marcado é o topo da escada, na borda de cima;
	# a marca tem sempre o mesmo tamanho e desce da face.
	_builder.drag = Builder.Drag.START
	_builder.stairs_width = 3.5
	var out := place.basis.x
	var on_side := _builder._plan_sized(_hit(place * Vector3(2.5, -0.6, -1.0), foundation, out))
	_check(absf(on_side.start.y - foundation.global_position.y) < 0.01
			and on_side.face.is_equal_approx(out),
			"na lateral da fundação, o topo da escada vai para a borda de cima (%s)" % on_side.start)
	_check(is_equal_approx(on_side.form.width, Builder.STAIRS_MARK.z)
			and on_side.transform.basis.z.is_equal_approx(-out),
			"a marca tem sempre o mesmo tamanho e sobe para a face (%s)" % on_side.form)
	# A marca fica com o ponto marcado na quina, do mesmo lado em que a escada abre.
	var mark_foot: Vector3 = on_side.start + out * Builder.STAIRS_MARK.x \
			- Vector3.UP * Builder.STAIRS_MARK.y
	var mark_shift: Vector3 = on_side.transform.origin - mark_foot
	_check(mark_shift.is_equal_approx((-out).cross(Vector3.UP) * Builder.STAIRS_MARK.z * 0.5),
			"a marca da escada tem o ponto marcado na quina (%s)" % mark_shift)
	var on_top := _builder._plan_sized(_hit(place * Vector3(1.0, 0, 0), foundation))
	_check(not on_top.has("face") and absf(on_top.start.y - foundation.global_position.y) < 0.01
			and is_equal_approx(on_top.transform.origin.distance_to(on_top.start),
			Builder.STAIRS_MARK.z * 0.5),
			"em cima da fundação, o ponto marcado é o pé")
	_builder.stairs_width = BuildPieces.STAIRS_WIDTH
	# Da face, a escada sai reta dela até o chão mirado.
	_builder.target = on_side
	_builder._advance_drag()
	var side_aim := place * Vector3(6.3, 0, 0.4)
	side_aim.y = 0.0
	var from_face := _builder.plan_stairs_down(side_aim)
	var face_foot: Vector3 = place.affine_inverse() * (from_face.edge[0] as Vector3)
	_check(absf(face_foot.x - 6.5) < 0.01 and absf(face_foot.z + 1.0) < 0.01
			and absf(from_face.form.height - 1.0) < 0.01,
			"da face, o pé fica reto dela no chão, a 4 m (%s %s)" % [face_foot, from_face.reason])
	_builder.drag = Builder.Drag.START
	_builder._stairs_face = Vector3.ZERO

	# Pilar para baixo: marcado no alto, desce até o chão e encaixa nele.
	_builder.select("pillar", "wood")
	_builder.set_upright(true)
	_builder._grid_frame = Transform3D.IDENTITY
	_builder._drag_start = Vector3(86, 3.0, 87)
	var hanging := _builder.plan_post_reach(-2.8)
	_check(hanging.valid and is_equal_approx(hanging.form.length, 3.0)
			and hanging.transform.origin.is_equal_approx(Vector3(86, 0, 87)),
			"o pilar desce do ponto marcado e o pé encaixa no chão (%s %s)" % [hanging.reason,
			hanging.transform.origin])
	var short_down := _builder.plan_post_reach(-1.2)
	_check(is_equal_approx(short_down.form.length, 1.0)
			and short_down.transform.origin.is_equal_approx(Vector3(86, 2.0, 87)),
			"longe do chão, desce só o mirado (%s)" % short_down.transform.origin)
	# Embaixo da viga deitada na face da parede: a marca fica pendurada e o pilar desce dela.
	var beam_bottom := lying.global_position
	var under := _builder._plan_sized(_hit(beam_bottom, lying, Vector3.DOWN))
	_check(under.valid and under.transform.origin.y < beam_bottom.y - 0.1,
			"mirando embaixo da viga, a marca fica pendurada (%s)" % under.reason)
	_builder.target = under
	_builder._advance_drag()
	var support := _builder.plan_post_reach(-(beam_bottom.y - foundation.global_position.y))
	_check(support.valid and absf(support.transform.origin.y - foundation.global_position.y) < 0.01
			and absf(support.transform.origin.y + support.form.length - beam_bottom.y) < 0.01,
			"pilar embaixo da viga até a fundação (%s)" % support.reason)
	_builder.drag = Builder.Drag.START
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
	# A bigorna ainda não tem modelo do Blender: é desenhada com caixas, como o baú.
	_inventory.add("iron_bar", 5)
	_inventory.add("stone", 10)
	_inventory.add("wood_gear", 2)
	var gears := _inventory.count_of("wood_gear")
	var anvil_spot := Vector3(-56, 0, 64)
	var anvil_plan := _place("anvil", _hit(anvil_spot, _ground), "wood")
	_check(anvil_plan.valid and _inventory.count_of("wood_gear") == gears - 2,
			"a bigorna gasta barras de ferro, pedra e engrenagens (%s)" % anvil_plan.reason)
	var anvil := _last_piece()
	await _settle()
	_check(anvil.get_meta("material") == "stone" and _builder.station_of(anvil) == "anvil",
			"a bigorna é a estação anvil, sempre de pedra")
	_check(await _aimed_station(anvil_spot + Vector3(0, 0.9, 2.5), anvil_spot + Vector3(0, 0.6, 0))
			== anvil, "mirando na bigorna de perto, ela é a estação mirada")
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


## Parede de tamanho livre: o tamanho vem do começo, do fim e da altura, o custo da área, as
## pontas encaixam nas de outra parede e a quina fecha sem bloquear.
func _test_sized_wall() -> void:
	var start := _player.global_position
	var was_creative := Crafting.creative
	Crafting.creative = false
	_player.global_position = Vector3(60, 0.9, -60)
	await _settle()
	_builder.select("wall", "wood")
	_builder._grid_frame = Transform3D.IDENTITY
	_inventory.add("plank", 10)
	var a := Vector3(56, 0, -64)
	var b := Vector3(59, 0, -64)
	var planks := _inventory.count_of("plank")
	var plan := _builder.plan_wall(a, b, 2.0)
	_check(plan.valid and is_equal_approx(plan.form.length, 3.0), "parede de 3 m (%s)" % plan.reason)
	_check(BuildPieces.cost("wall", "wood", plan.form) == {"plank": 2},
			"3 x 2 m custam 2 tábuas (1 a cada 5 m²)")
	_builder.target = plan
	_builder._place()
	var first := _last_piece()
	_check(_inventory.count_of("plank") == planks - 2, "a parede gastou 2 tábuas")
	var box := (first.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D).shape as BoxShape3D
	_check(box.size.is_equal_approx(Vector3(3, 2, BuildPieces.THICK)),
			"a colisão tem o tamanho esticado (%s)" % box.size)
	_check(first.global_position.is_equal_approx(Vector3(57.5, 0, -64)), "a origem fica no meio")
	await _settle()
	_check(_builder._snap_end(b + Vector3(0.3, 0, 0.2)).is_equal_approx(b),
			"perto da ponta, encaixa nela")
	_check(_builder._snap_end(b + Vector3(0, 2, 0.2)).is_equal_approx(b + Vector3(0, 2, 0)),
			"encaixa também na ponta de cima")
	_check(_builder._snap_end(b + Vector3(2, 0, 0)).is_equal_approx(b + Vector3(2, 0, 0)),
			"longe, fica onde mirou")
	var corner := _builder.plan_wall(b, b + Vector3(0, 0, 4), 2.0)
	_check(corner.valid, "parede em quina na ponta da outra (%s)" % corner.reason)
	var ahead := _builder.plan_wall(b, b + Vector3(2.5, 0, 0), 2.0)
	_check(ahead.valid, "parede continuando a outra (%s)" % ahead.reason)
	var across := _builder.plan_wall(Vector3(57.5, 0, -66), Vector3(57.5, 0, -62), 2.0)
	_check(not across.valid and across.reason == "Já tem uma peça aqui",
			"parede atravessando a outra é bloqueada")
	var short := _builder.plan_wall(a, a + Vector3(0.3, 0, 0), 2.0)
	_check(not short.valid, "curta demais não vai (%s)" % short.reason)
	_builder._drag_start = b
	_builder._drag_end = b + Vector3(0, 0, 4)
	_check(is_equal_approx(_builder._snap_height(2.15), 2.0),
			"a altura encaixa na da parede encostada")
	_check(is_equal_approx(_builder._snap_height(3.0), 3.0), "longe dela, fica a mirada")
	_check(BuildPieces.cost("wall", "wood") == {"plank": 4}, "a parede padrão (5 x 4 m) custa 4")
	# Grade ligada: a ponta solta cai no ponto da grade da construção, a da parede mirada.
	_builder.grid = true
	_builder._grid_frame = _builder._sized_frame({"collider": first, "position": b})
	_check(_builder._snap_point(Vector3(57.3, 0.4, -65.8)).is_equal_approx(Vector3(57, 0.4, -66)),
			"com a grade, a ponta cai no ponto da grade (a cada 1 m)")
	_check(_builder._snap_point(b + Vector3(0.3, 0, 0)).is_equal_approx(b),
			"a ponta de outra parede ganha da grade")
	_builder.grid = false
	_check(_builder._snap_point(Vector3(57.3, 0.4, -65.8)).is_equal_approx(Vector3(57.3, 0.4, -65.8)),
			"sem a grade, fica onde mirou")
	_builder.grid = true
	_builder._remove(first)
	await _settle()
	_check(_inventory.count_of("plank") == planks, "desmontar devolve as 2 tábuas")

	# Na borda de fora da fundação a ponta recua meia parede; na divisa de duas, não.
	Crafting.creative = true
	_place("foundation", _hit(Vector3(64, 0, -70), _ground))
	var base := _last_piece()
	await _settle()
	var beside := _place("foundation", _hit(base.global_position
			+ base.global_transform.basis.x * BuildPieces.CELL * 0.8, _ground))
	_check(beside.valid, "segunda fundação do lado (+X dela) da primeira (%s)" % beside.reason)
	await _settle()
	_builder.select("wall", "wood")
	var place := base.global_transform
	var half := BuildPieces.CELL * 0.5
	var inner := half - BuildPieces.THICK * 0.5
	var inset := place.affine_inverse() * _builder._inset_on_base(place * Vector3(-half, 0, -half))
	_check(inset.is_equal_approx(Vector3(-inner, 0, -inner)),
			"no canto de fora, a ponta recua nos dois eixos (%s)" % inset)
	inset = place.affine_inverse() * _builder._inset_on_base(place * Vector3(half, 0, -half))
	_check(inset.is_equal_approx(Vector3(half, 0, -inner)),
			"na divisa das fundações, só recua para a borda de fora (%s)" % inset)
	inset = place.affine_inverse() * _builder._inset_on_base(place * Vector3(0, 0, 0))
	_check(inset.is_equal_approx(Vector3.ZERO), "no meio da fundação, fica onde está")
	var outside := place * Vector3(-half - 1.0, 0, 0)
	_check(_builder._inset_on_base(outside).is_equal_approx(outside),
			"fora da fundação, fica onde está")
	var flush := _builder.plan_wall(place * Vector3(-inner, 0, -inner), place * Vector3(inner, 0,
			-inner), 3.0)
	_check(flush.valid, "parede na borda da fundação (%s)" % flush.reason)
	Crafting.creative = was_creative
	_player.global_position = start
	await _settle()


## Telhado e cumeeira em cima de quatro paredes: os cantos encaixam nas quinas de fora do topo, a
## água sobe para o lado escolhido e a tecla de girar troca o beiral pela subida.
func _test_roof() -> void:
	var start := _player.global_position
	Crafting.creative = true
	_player.global_position = Vector3(99, 0.9, 92)
	await _settle()
	_builder.select("wall", "wood")
	_builder._grid_frame = Transform3D.IDENTITY
	var corners := [Vector3(96, 0, 96), Vector3(102, 0, 96), Vector3(102, 0, 100),
			Vector3(96, 0, 100)]
	for k in 4:
		_builder.target = _builder.plan_wall(corners[k], corners[(k + 1) % 4], 3.0)
		_check(_builder.target.valid, "parede %d da casa (%s)" % [k, _builder.target.reason])
		_builder._place()
		await _settle()
	_builder.select("roof", "wood")
	_builder._grid_frame = Transform3D.IDENTITY
	var low := Vector3(95.8, 3, 95.8)
	var high := Vector3(102.2, 3, 100.2)
	_check(_builder._snap_end(low + Vector3(-0.2, 0.1, -0.15)).is_equal_approx(low),
			"o canto do telhado encaixa na quina de fora do topo da parede")
	_builder._roof_axis = Vector3.BACK
	_builder._roof_turn = 0
	var roof := _builder.plan_roof(low, high, 2.0)
	_check(roof.valid and is_equal_approx(roof.form.length, 6.4)
			and is_equal_approx(roof.form.width, 4.4),
			"telhado em cima das paredes, beiral de 6,4 m (%s %s)" % [roof.reason, roof.form])
	_check(roof.transform.basis.z.is_equal_approx(Vector3(0, 0, 1)), "a água sobe para o +Z")
	_check(BuildPieces.cost("roof", "wood", roof.form) == {"plank": 5},
			"o telhado custa pela área inclinada")
	_builder._roof_turn = 1
	var turned := _builder.plan_roof(low, high, 2.0)
	_check(turned.valid and is_equal_approx(turned.form.length, 4.4)
			and turned.transform.basis.z.is_equal_approx(Vector3(1, 0, 0)),
			"girar vira o lado que sobe (%s)" % turned.form)
	_builder._roof_turn = 0
	_builder.select("roof_ridge", "wood")
	var ridge := _builder.plan_roof(low, high, 1.5)
	_check(ridge.valid, "cumeeira em cima das paredes (%s)" % ridge.reason)
	var ridge_box := BuildPieces.mesh("roof_ridge", "wood", ridge.form).get_aabb()
	_check(ridge_box.end.y > 1.5 and ridge_box.end.y < 1.5 + 0.6
			and ridge_box.size.z > 4.4 + BuildPieces.OVERHANG * 1.5,
			"a cumeeira sobe até o meio e passa da parede dos dois lados (%s)" % ridge_box)
	# Oitão em cima da parede da ponta (x = 102), com as pontas nas do topo das paredes.
	_builder.select("gable", "wood")
	var gable_end := Vector3(102, 3, 96)
	_check(_builder._snap_end(gable_end + Vector3(0.2, 0.1, -0.2)).is_equal_approx(gable_end),
			"a ponta do oitão encaixa na ponta de cima da parede")
	var gable := _builder.plan_wall(gable_end, Vector3(102, 3, 100), 1.5)
	_check(gable.valid and BuildPieces.cost("gable", "wood", gable.form) == {"plank": 1},
			"oitão de 4 x 1,5 m em cima da parede, custa pelo triângulo (%s)" % gable.reason)
	_builder.target = gable
	_builder._place()
	var gable_piece := _last_piece()
	await _settle()
	var space := _builder.get_world_3d().direct_space_state
	var drop := PhysicsRayQueryParameters3D.create(Vector3(102, 10, 98), Vector3(102, 3.1, 98),
			BuildPieces.PIECE_LAYER)
	var apex := space.intersect_ray(drop)
	var side_drop := PhysicsRayQueryParameters3D.create(Vector3(102, 10, 97), Vector3(102, 3.1, 97),
			BuildPieces.PIECE_LAYER)
	var slope_hit := space.intersect_ray(side_drop)
	_check(not apex.is_empty() and absf(apex.position.y - 4.5) < 0.05 and not slope_hit.is_empty()
			and absf(slope_hit.position.y - 3.75) < 0.05,
			"o oitão colide em triângulo: bico a 1,5 m, metade no meio da rampa (%s %s)"
			% [apex.get("position"), slope_hit.get("position")])
	_builder._remove(gable_piece)
	await _settle()
	_builder.select("roof", "wood")
	_builder.target = roof
	_builder._place()
	await _settle()
	var up := PhysicsRayQueryParameters3D.create(Vector3(99, 1, 98), Vector3(99, 10, 98),
			BuildPieces.PIECE_LAYER)
	var under := _builder.get_world_3d().direct_space_state.intersect_ray(up)
	_check(not under.is_empty() and absf(under.position.y - 4.0) < 0.15,
			"o telhado colide inclinado, no meio a 1 m acima da parede (%s)" % under.get("position"))
	# As paredes embaixo sobem até o telhado: a do lado alto inteira, as dos lados inclinadas.
	var space_now := _builder.get_world_3d().direct_space_state
	var to_high := space_now.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(99, 3.6, 98), Vector3(99, 3.6, 101), BuildPieces.PIECE_LAYER))
	_check(not to_high.is_empty() and absf(to_high.position.z - (100.0 - BuildPieces.THICK * 0.5)) < 0.05,
			"a parede do lado alto sobe até o telhado (%s)" % to_high.get("position"))
	var to_side := space_now.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(99, 4.2, 99), Vector3(103, 4.2, 99), BuildPieces.PIECE_LAYER))
	_check(not to_side.is_empty() and absf(to_side.position.x - (102.0 - BuildPieces.THICK * 0.5)) < 0.05,
			"a parede do lado sobe inclinada até o telhado (%s)" % to_side.get("position"))
	var side_wall: Node3D = to_side.get("collider")
	var side_fill: Array = side_wall.get_meta("form").get("fill", []) if side_wall else []
	_check(side_fill.size() == 1 and absf(side_fill[0][1] - side_fill[0][2]) < 0.001
			and absf(maxf(side_fill[0][1], side_fill[0][4]) - (3.0 + 2.0 * 4.2 / 4.4)) < 0.01,
			"o enchimento da parede do lado segue a água (%s)" % [side_fill])
	var ridge_fill := Builder.roof_fill(side_wall.global_transform, side_wall.get_meta("form"),
			"roof_ridge", ridge.form, ridge.transform)
	_check(ridge_fill.size() == 2 and absf(ridge_fill[0][4] - 4.5) < 0.01
			and absf(ridge_fill[1][1] - 4.5) < 0.01,
			"embaixo da cumeeira, o enchimento sobe até o meio e desce (%s)" % [ridge_fill])
	var two_floors: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0, -3.0, 0)) * ridge.transform
	_check(Builder.roof_fill(side_wall.global_transform, side_wall.get_meta("form"), "roof_ridge",
			ridge.form, Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 0)) * ridge.transform).is_empty()
			and Builder.roof_fill(side_wall.global_transform, side_wall.get_meta("form"),
			"roof_ridge", ridge.form, two_floors).is_empty(),
			"a parede longe do beiral (um andar abaixo, ou acima) não sobe")
	# Expandir o telhado pronto: o lado mais perto da mira, a inclinação mantida ao longo da subida.
	var built := _last_piece()
	var built_place := built.global_transform
	_builder.select("roof", "wood")
	_builder.drag = Builder.Drag.START
	var offer := _builder._plan_sized(_hit(built_place * Vector3(3.0, 1.2, 0.3), built))
	_check(offer.get("expand_from") == built and offer.edge[0] == 0 and offer.edge[1] == 1.0,
			"mirando no telhado pronto, o lado do beiral mais perto fica marcado (%s)" % [offer.get("edge")])
	var higher := _builder.plan_expand(built, 2, 1.0, 1.0)
	_check(higher.valid and is_equal_approx(higher.form.width, 5.4)
			and is_equal_approx(higher.form.height, 2.0 * 5.4 / 4.4)
			and is_equal_approx(higher.transform.origin.y, built_place.origin.y),
			"puxando o lado de cima, a água cresce na mesma inclinação (%s %s)" % [higher.reason,
			higher.form])
	var lower := _builder.plan_expand(built, 2, -1.0, 1.0)
	_check(lower.valid and is_equal_approx(lower.transform.origin.y,
			built_place.origin.y - 2.0 / 4.4),
			"puxando o beiral, ele desce na mesma inclinação (%s)" % lower.reason)
	var shorter := _builder.plan_expand(built, 0, 1.0, -1.0)
	_check(shorter.valid and is_equal_approx(shorter.form.length, 5.4)
			and is_equal_approx(shorter.form.height, 2.0),
			"encolher ao longo do beiral muda só o comprimento (%s)" % shorter.reason)
	var raised := _builder.plan_expand(built, 2, 1.0, 0.0, 0.5)
	_check(raised.valid and is_equal_approx(raised.form.height, 2.5)
			and raised.transform.origin.is_equal_approx(built_place.origin),
			"pegando o lado de cima, o topo sobe com o beiral no lugar (%s %s)" % [raised.reason,
			raised.form])
	var eave_up := _builder.plan_expand(built, 2, -1.0, 0.0, 0.5)
	_check(is_equal_approx(eave_up.form.height, 1.5)
			and is_equal_approx(eave_up.transform.origin.y, built_place.origin.y + 0.5),
			"pegando o beiral, ele sobe e o topo fica no lugar (%s)" % eave_up.form)
	var whole := _builder.plan_expand(built, 0, 1.0, 0.0, 0.5)
	_check(is_equal_approx(whole.form.height, 2.0)
			and is_equal_approx(whole.transform.origin.y, built_place.origin.y + 0.5),
			"pegando a lateral, o telhado inteiro sobe (%s)" % whole.form)
	var flat := _builder.plan_expand(built, 2, 1.0, 0.0, -9.0)
	_check(is_equal_approx(flat.form.height, BuildPieces.SIZED_MIN),
			"a altura não passa do mínimo")
	Crafting.creative = false
	var expanded_cost: int = BuildPieces.cost("roof", "wood", higher.form).plank
	_inventory.add("plank", expanded_cost)
	var planks_before := _inventory.count_of("plank")
	_builder._expanding = built
	_builder.target = higher
	_builder._finish_expand()
	_check(_builder._expanding == null and is_equal_approx(built.get_meta("form").width, 5.4)
			and _inventory.count_of("plank") == planks_before - expanded_cost,
			"confirmar expande o telhado e paga a diferença (%d)" % (planks_before
			- _inventory.count_of("plank")))
	Crafting.creative = true
	_builder._expanding = built
	_builder.target = _builder.plan_expand(built, 2, 1.0, 0.0, 0.5)
	_builder._finish_expand()
	await _settle()
	var refit: Array = side_wall.get_meta("form").get("fill", [])
	_check(refit.size() == 1 and refit != side_fill,
			"subindo o topo do telhado, a parede embaixo acompanha (%s)" % [refit])
	_builder._remove(built)
	await _settle()
	_check(not side_wall.get_meta("form").has("fill"),
			"tirando o telhado, a parede volta para a altura dela")
	# Cumeeira: cada beiral sobe sozinho, com a cumeeira e o outro beiral no lugar.
	_builder.select("roof_ridge", "wood")
	_builder._roof_turn = 0
	_builder.target = _builder.plan_roof(low, high, 1.5)
	_builder._place()
	var ridged := _last_piece()
	await _settle()
	var ridge_place := ridged.global_transform
	var front_up := _builder.plan_expand(ridged, 2, 1.0, 0.0, 0.5)
	_check(front_up.valid and is_equal_approx(front_up.form.front, 0.5)
			and is_equal_approx(front_up.form.height, 1.5)
			and front_up.transform.origin.is_equal_approx(ridge_place.origin),
			"na cumeeira, o beiral da frente sobe sozinho (%s %s)" % [front_up.reason, front_up.form])
	var back_up := _builder.plan_expand(ridged, 2, -1.0, 0.0, 0.5)
	_check(back_up.valid and is_equal_approx(back_up.form.front, -0.5)
			and is_equal_approx(back_up.form.height, 1.0)
			and is_equal_approx(back_up.transform.origin.y, ridge_place.origin.y + 0.5),
			"o beiral de trás sobe sozinho, com a cumeeira no lugar (%s)" % back_up.form)
	var too_high := _builder.plan_expand(ridged, 2, 1.0, 0.0, 9.0)
	_check(is_equal_approx(too_high.form.front, 1.5 - BuildPieces.SIZED_MIN),
			"o beiral não passa da cumeeira")
	_check(BuildPieces.cost("roof_ridge", "wood", front_up.form).plank
			< BuildPieces.cost("roof_ridge", "wood", back_up.form).plank + 1,
			"a cumeeira custa pelas duas águas, cada uma na inclinação dela")
	var front_box := BuildPieces.mesh("roof_ridge", "wood", front_up.form).get_aabb()
	_check(front_box.position.y > -0.5 and front_box.end.y < 1.5 + 0.6,
			"o desenho da cumeeira segue os beirais (%s)" % front_box)
	_builder._expanding = ridged
	_builder.target = front_up
	_builder._finish_expand()
	await _settle()
	var uneven: Array = side_wall.get_meta("form").get("fill", [])
	_check(uneven.size() == 2 and absf(maxf(uneven[0][1], uneven[1][4])
			- (3.0 + lerpf(1.5, 0.5, 2.0 / 2.2))) < 0.01,
			"a parede embaixo acompanha o beiral mais alto (%s)" % [uneven])
	# O beiral de trás abaixo do topo da parede: a parede do lado enche só onde o telhado passa
	# por cima dela.
	var sunk := _builder.plan_expand(ridged, 2, -1.0, 0.0, -1.0)
	_check(sunk.valid, "o beiral desce cortando a parede, sem ser barrado por ela (%s)" % sunk.reason)
	var caps := BuildPieces.parts("roof_ridge", front_up.form).filter(
			func(part: Dictionary) -> bool: return part.has("corners"))
	var cap_ok := caps.size() == 1
	if cap_ok:
		var cap_corners: Array = caps[0].corners
		cap_ok = (cap_corners[0] as Vector3).is_equal_approx(Vector3(cap_corners[0].x, 1.5, 0)) \
				and cap_corners[3].y > 1.5 + BuildPieces.ROOF_THICK * 0.9 \
				and cap_corners[1].z > 0.0 and cap_corners[2].z < 0.0
	_check(cap_ok, "a peça da cumeeira fecha o V entre as duas águas")
	var crossing := Builder.roof_fill(side_wall.global_transform, side_wall.get_meta("form"),
			"roof_ridge", sunk.form, sunk.transform)
	var crossing_low := 99.0
	for piece: Array in crossing:
		crossing_low = minf(crossing_low, minf(piece[1], piece[4]))
	_check(crossing.size() == 2 and absf(crossing_low - 3.0) < 0.01,
			"com o beiral abaixo do topo, a parede enche até onde a água cruza o topo (%s)"
			% [crossing])
	_builder._remove(ridged)
	await _settle()
	# Parede na diagonal: o piso começado nela (ou no chão perto dela) fica no ângulo dela.
	_builder.select("wall", "wood")
	_builder._grid_frame = Transform3D.IDENTITY
	_builder.target = _builder.plan_wall(Vector3(91, 0, 89), Vector3(94, 0, 92), 3.0)
	_check(_builder.target.valid, "parede na diagonal (%s)" % _builder.target.reason)
	_builder._place()
	var slanted := _last_piece()
	await _settle()
	_builder.select("floor", "wood")
	var along := slanted.global_transform.basis.x
	for aimed: Array in [[slanted.global_position + Vector3.UP, slanted], [slanted.global_position
			+ slanted.global_transform.basis.z * 1.0, _ground]]:
		var frame := _builder._sized_frame(_hit(aimed[0], aimed[1]))
		_check(absf(frame.basis.x.dot(along)) > 0.999,
				"a grade do piso segue o ângulo da parede (%s)" % ("mirando nela" if aimed[1]
				== slanted else "mirando no chão perto"))
	_builder._grid_frame = _builder._sized_frame(_hit(slanted.global_position + Vector3.UP, slanted))
	var corner := slanted.global_transform * Vector3(-1.5, 1.0, -0.2)
	var angled := _builder.plan_slab(corner, corner + slanted.global_transform.basis * Vector3(2.0,
			0, -2.5), 0.0)
	_check(angled.valid and absf(angled.transform.basis.x.dot(along)) > 0.999,
			"o piso fica no ângulo da parede (%s)" % angled.reason)
	_builder._remove(slanted)
	await _settle()

	# O sentido das tábuas do piso: a tecla de girar troca, e o formato guarda.
	_builder.select("floor", "wood")
	_builder._grid_frame = Transform3D.IDENTITY
	_builder.floor_across = false
	var lengthwise := _builder.plan_slab(Vector3(90, 1, 80), Vector3(94, 1, 83), 0.0)
	var rotate := InputEventAction.new()
	rotate.action = "build_rotate"
	rotate.pressed = true
	_select_hotbar("hammer")
	# Montado (ou com uma tela aberta) o jogador não constrói: só para a tecla chegar ao Builder.
	var mount := _player.mount
	var was_blocked := _builder.blocked
	_player.mount = null
	_builder.blocked = false
	_builder._unhandled_input(rotate)
	_player.mount = mount
	_builder.blocked = was_blocked
	var crosswise := _builder.plan_slab(Vector3(90, 1, 80), Vector3(94, 1, 83), 0.0)
	_check(not lengthwise.form.across and crosswise.form.across,
			"a tecla de girar troca o sentido das tábuas do piso")
	for plan: Dictionary in [lengthwise, crosswise]:
		var joint: Dictionary = BuildPieces.parts("floor", plan.form).filter(
				func(part: Dictionary) -> bool: return part.size.y < 0.05)[0]
		var expected := Vector3(0.05, 0.02, 3.0) if not plan.form.across else Vector3(4.0, 0.02, 0.05)
		_check(joint.size.is_equal_approx(expected),
				"as juntas das tábuas seguem o sentido escolhido (%s)" % joint.size)
	_builder.floor_across = false

	# Piso esticado por dentro das paredes da casa, a 1 m do chão: para rente às faces de dentro.
	_builder.select("floor", "wood")
	_builder._grid_frame = Transform3D.IDENTITY
	var inside := _builder.plan_slab(Vector3(97, 1, 97), Vector3(104.5, 1, 102.3), 0.0)
	_check(inside.valid and is_equal_approx(inside.form.length, 4.8)
			and is_equal_approx(inside.form.width, 2.8),
			"o piso que entra nas paredes para rente às faces (%s %s)" % [inside.reason, inside.form])
	var back := _builder.plan_slab(Vector3(101, 1, 99), Vector3(93, 1, 92), 0.0)
	_check(back.valid and is_equal_approx(back.form.length, 4.8)
			and is_equal_approx(back.form.width, 2.8),
			"esticando para o outro lado também (%s %s)" % [back.reason, back.form])
	Crafting.creative = false
	_player.global_position = start
	await _settle()


## Escada em cima da fundação e do piso, entre duas paredes, como dentro de uma casa.
func _test_stairs_inside() -> void:
	Crafting.creative = true
	var start := _player.global_position
	_player.global_position = Vector3(-60, 0.9, -60)
	await _settle()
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
	_builder.select("stairs", "wood")
	for base: Node3D in [foundation, floor_piece]:
		var foot := base.global_transform * Vector3(0, 0, -2.0)
		var end := base.global_transform * Vector3(0, 0, 2.0)
		_builder._grid_frame = base.get_meta("frame")
		var stairs := _builder.plan_stairs(foot, end, 2.0)
		_check(stairs.valid, "escada em cima d%s, cercada de paredes (%s)"
				% ["a fundação" if base == foundation else "o piso", stairs.reason])
		_builder.target = stairs
		_builder._place()
		_check(absf(_last_piece().global_position.y - base.global_position.y) < 0.01,
				"a escada começa no topo dela")
		await _settle()
		var again := _builder.plan_stairs(foot, end, 2.0)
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
	_place_post(Vector3(-86, 0, -3), 4.0, "stone")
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
	_builder.select("wall", "wood")
	_builder.target = _builder.plan_wall(Vector3(-43, 0, -44), Vector3(-37, 0, -44), 4.0)
	_builder._place()
	var host := _last_piece()
	_builder._cut_opening(host, {"kind": "door", "x": 1.0, "y": 0.0})
	await _settle()
	var door := _place("door", _hit(host.global_transform * Vector3(1, 1, 0), host))
	_check(door.valid, "parede com porta para salvar (%s)" % door.reason)
	_builder._toggle_door(_builder._insert_at(host, 0).get_node("Pivot").get_child(0))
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
	var last := after[after.size() - 1] as Node3D
	var insert := Builder._insert_at(last, 0)
	var pivot := insert.get_node("Pivot") as Node3D if insert != null else null
	_check(pivot != null and pivot.get_meta("open") and absf(pivot.rotation.y) > 1.0
			and insert.position.is_equal_approx(Vector3(1, 0, 0)),
			"a porta volta no vão dela e aberta")
	_check(BuildPieces.openings(last.get_meta("form")) == BuildPieces.openings(host.get_meta("form")),
			"o vão volta no mesmo lugar")
	loaded.queue_free()

	# Save de antes: a parede com vão de janela vira a parede com o vão no meio, com a janela nele.
	var old := Builder.new()
	_root.add_child(old)
	old.setup(_player, _rig, _inventory, TerrainParams.new())
	old.load_state({"pieces": [{"piece": "wall_window", "material": "wood",
			"transform": Transform3D(Basis.IDENTITY, Vector3(-60, 0, -60)),
			"frame": Transform3D.IDENTITY, "paid": {"plank": 3}, "form": {},
			"insert": {"piece": "window", "paid": {"plank": 2, "stick": 2}, "open": false,
			"angle": 0.0}}]})
	var migrated := old.get_node("Pecas").get_child(0) as Node3D
	var holes := BuildPieces.openings(migrated.get_meta("form"))
	_check(migrated.get_meta("piece") == "wall" and holes.size() == 1 and holes[0].kind == "window"
			and Builder._insert_at(migrated, 0) != null,
			"a parede com vão do save antigo vira parede com vão e janela")
	old.queue_free()
	# Pilar e escada de antes: ganham o comprimento, e a escada passa do meio da célula para o pé.
	var older := Builder.new()
	_root.add_child(older)
	older.setup(_player, _rig, _inventory, TerrainParams.new())
	older.load_state({"pieces": [
		{"piece": "pillar", "material": "wood", "form": {"upright": false},
				"transform": Transform3D(Basis.IDENTITY, Vector3(-70, 0, -60)),
				"frame": Transform3D.IDENTITY, "paid": {"plank": 2}},
		{"piece": "stairs", "material": "wood", "form": {"rise": 2.0},
				"transform": Transform3D(Basis.IDENTITY, Vector3(-76, 0, -60)),
				"frame": Transform3D.IDENTITY, "paid": {"plank": 5}},
		{"piece": "roof_ridge", "material": "wood", "form": {},
				"transform": Transform3D(Basis.IDENTITY, Vector3(-82, 3, -60)),
				"frame": Transform3D.IDENTITY, "paid": {"plank": 4}}]})
	var old_pillar := older.get_node("Pecas").get_child(0) as Node3D
	var old_stairs := older.get_node("Pecas").get_child(1) as Node3D
	_check(is_equal_approx(old_pillar.get_meta("form").length, BuildPieces.CELL),
			"o pilar deitado antigo vira viga de uma célula")
	_check(is_equal_approx(old_stairs.get_meta("form").height, 2.0)
			and old_stairs.global_position.is_equal_approx(Vector3(-76, 0, -60 - BuildPieces.CELL
			* 0.5)), "a escada antiga mantém a altura e começa no pé")
	var old_ridge := older.get_node("Pecas").get_child(2) as Node3D
	_check(is_equal_approx(old_ridge.get_meta("form").height, BuildPieces.LEVEL * 0.5)
			and is_equal_approx(old_ridge.get_meta("form").length, BuildPieces.CELL),
			"a cumeeira antiga vira cumeeira de uma célula")
	older.queue_free()
