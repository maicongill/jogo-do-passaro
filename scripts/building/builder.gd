class_name Builder
extends Node3D
## Construção do jogador. Com o martelo escolhido na hotbar, a mira mostra a peça escolhida
## como um fantasma (verde se pode colocar, vermelho se não) e o clique de ataque coloca a peça,
## gastando o material do inventário (nada no modo criativo). Desmontar devolve o que foi pago.
##
## Grade ligada: cada construção tem a própria grade, alinhada à primeira peça (que segue a
## direção da câmera, em qualquer lugar do terreno). As peças seguintes encaixam nela: piso e
## telhado no meio das células, parede nas linhas, pilar nas quinas, e a altura em passos de
## meia parede. Grade desligada: posição e giro livres.
##
## Porta e janela entram no vão das paredes com vão. Sem o martelo, o clique numa porta abre e
## fecha.

## Mudou a peça, o material ou a grade (o painel e o menu redesenham).
signal selection_changed
## O jogador abriu um baú (clique sem o martelo): a tela dele é da interface.
signal chest_opened(chest: Inventory)
## O baú aberto ficou longe (ou foi desmontado): a tela dele fecha.
signal chest_left(chest: Inventory)
## Um golpe foi dado numa peça (para a animação da ferramenta).
signal struck

const HAMMER := "hammer"
## Distância máxima do jogador até a peça, em metros.
const REACH := 12.0
## Até onde a estação de craft (fornalha, bancada) abre mirando nela; a aberta fecha um pouco
## além disso, como o baú.
const STATION_REACH := 3.5
const STATION_KEEP := STATION_REACH + 1.0
## Até onde a porta abre com o clique.
const DOOR_REACH := 3.5
## Quebrar golpeando (sem o martelo): até onde o golpe alcança, um golpe a cada tanto segurando
## o botão (como no Harvester), golpes com a mão por material e a ferramenta que ajuda em cada
## um (Items "tool", com a força "power"). Quebrada, a peça devolve só esta parte do que custou.
const HIT_REACH := 3.0
const SWING_TIME := 0.4
const BREAK_HITS := {"wood": 5.0, "stone": 8.0}
const BREAK_TOOL := {"wood": "axe", "stone": "pickaxe"}
const BREAK_REFUND := 0.5
## Até onde o baú abre com o clique; o aberto fecha um pouco além disso.
const CHEST_REACH := 3.5
const CHEST_KEEP := CHEST_REACH + 1.0
## Mirando no chão, a peça encaixa na construção que estiver até esta distância.
const SNAP_SEARCH := BuildPieces.CELL
## Giro da tecla com a grade desligada; com ela ligada, 90°.
const FREE_TURN := PI / 12.0
const DOOR_OPEN_ANGLE := deg_to_rad(100.0)
## As caixas encolhem isto de cada lado, em metros, ao conferir se a peça invade outra:
## encostar pode (inclusive duas paredes na mesma quina), entrar não.
const OVERLAP_MARGIN := 0.25
## Passo da altura escolhida com as teclas build_raise e build_lower. O máximo é o "lift" da
## peça (BuildPieces.DATA): na fundação sobra sempre um pedaço enterrado.
const LIFT_STEP := 0.25
const GHOST_OK := Color(0.45, 1.0, 0.55, 0.38)
const GHOST_BAD := Color(1.0, 0.32, 0.28, 0.38)

var player: TestPlayer
var rig: OrbitCamera
var inventory: Inventory
var params: TerrainParams
## Ligado pela cena com o inventário ou o menu de peças aberto: nada de mirar nem colocar.
var blocked := false

var piece := "foundation"
var material := "wood"
var grid := true
## Giro escolhido com a tecla, somado à direção da câmera.
var turn := 0.0
## Altura escolhida, em metros: a fundação de uma construção nova fica isso acima do chão (as
## peças seguintes seguem o nível dela); o pilar, isso acima do nível da grade ou do pé da parede.
var lift := 0.0
## Pilar em pé ou deitado (tecla build_tilt), por peça: o que não está aqui segue o
## jeito padrão da peça (BuildPieces "upright").
var _upright := {}

## A mira deste quadro, para o painel: {valid, reason, transform, frame, host}. Vazio sem
## martelo.
var target := {}
## A peça (ou porta/janela) sob a mira, ao alcance: é a que a tecla de desmontar tira.
var aimed_piece: Node3D = null
## O corpo da porta sob a mira, ao alcance do clique.
var aimed_door: StaticBody3D = null
## O baú sob a mira, ao alcance do clique.
var aimed_chest: Node3D = null
## A estação de craft sob a mira, ao alcance da tecla de usar (scripts/ui/station_prompt.gd).
var aimed_station: Node3D = null
## A peça (ou porta/janela) ao alcance do golpe sem o martelo, e o ponto mirado nela.
var aimed_hit: Node3D = null
var _hit_point := Vector3.ZERO
var _swinging := false
var _swing_cooldown := 0.0

var _pieces := Node3D.new()
var _ghost := MeshInstance3D.new()
var _ghost_ok := StandardMaterial3D.new()
var _ghost_bad := StandardMaterial3D.new()
var _check_shapes := {}
## O baú aberto, para avisar quando o jogador se afasta.
var _open_chest: Node3D = null


func setup(target_player: TestPlayer, camera_rig: OrbitCamera, target_inventory: Inventory,
		terrain_params: TerrainParams) -> void:
	player = target_player
	rig = camera_rig
	inventory = target_inventory
	params = terrain_params
	for action: String in ["attack", "build_rotate", "build_grid", "build_remove", "build_raise",
			"build_lower", "build_tilt"]:
		assert(InputMap.has_action(action), "A ação %s vem do GameSettings.ACTIONS" % action)
	_pieces.name = "Pecas"
	add_child(_pieces)
	for pair: Array in [[_ghost_ok, GHOST_OK], [_ghost_bad, GHOST_BAD]]:
		var ghost_material: StandardMaterial3D = pair[0]
		ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ghost_material.albedo_color = pair[1]
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)


func holding_hammer() -> bool:
	return inventory.selected_item().get("id") == HAMMER


func select(id: String, new_material: String) -> void:
	assert(BuildPieces.MATERIALS.has(new_material), "Material desconhecido: %s" % new_material)
	BuildPieces.info(id)
	piece = id
	material = new_material
	lift = minf(lift, lift_max()) if can_lift() else lift
	selection_changed.emit()


## A fundação e o pilar escolhem a altura.
func can_lift() -> bool:
	return BuildPieces.info(piece).has("lift")


func lift_max() -> float:
	return BuildPieces.info(piece).lift


## O pilar fica em pé ou deitado e encosta na face das paredes.
func can_tilt() -> bool:
	return BuildPieces.info(piece).has("tilts")


func is_upright() -> bool:
	return BuildPieces.is_upright(piece, {"upright": _upright[piece]} if _upright.has(piece) else {})


func set_upright(on: bool) -> void:
	_upright[piece] = on
	selection_changed.emit()


## O formato da peça escolhida, antes de olhar a mira (a altura da escada vem da mira).
func form() -> Dictionary:
	return {"upright": is_upright()} if can_tilt() else {}


## A estação de craft da peça (id de Crafting.STATIONS, como "furnace"), ou "" se não for uma.
func station_of(piece_body: Node3D) -> String:
	var station: String = BuildPieces.info(piece_body.get_meta("piece")).get("station", "")
	assert(station == "" or Crafting.STATIONS.has(station), "Estação sem receita: %s" % station)
	return station


## Posição de cada peça colocada (o mapa do jogador marca as construções).
func placed_positions() -> PackedVector3Array:
	var positions := PackedVector3Array()
	for body: Node3D in _pieces.get_children():
		if not body.is_queued_for_deletion():
			positions.append(body.global_position)
	return positions


## Peças colocadas no mundo (para testes e depuração).
func placed_count() -> int:
	return _pieces.get_child_count()


## As peças para o save do mundo (seção "construcao"): tipo, material, onde está, a grade da
## construção, o que foi pago e a porta ou janela do vão (com a porta aberta ou fechada).
func save_state() -> Dictionary:
	var pieces: Array[Dictionary] = []
	for body: Node3D in _pieces.get_children():
		if body.is_queued_for_deletion():
			continue
		var entry := {"piece": body.get_meta("piece"), "material": body.get_meta("material"),
				"transform": body.global_transform, "frame": body.get_meta("frame"),
				"paid": body.get_meta("paid"), "form": body.get_meta("form")}
		if body.has_meta("chest"):
			entry.chest = (body.get_meta("chest") as Inventory).save_state()
		var insert := body.get_node_or_null("Insert") as Node3D
		if insert != null and not insert.is_queued_for_deletion():
			var pivot := insert.get_node("Pivot") as Node3D
			entry.insert = {"piece": insert.get_meta("piece"), "paid": insert.get_meta("paid"),
					"open": pivot.get_meta("open", false), "angle": pivot.rotation.y}
		pieces.append(entry)
	return {"pieces": pieces}


## Peça que não existe mais no jogo é descartada com erro, para o resto da construção carregar.
func load_state(data: Dictionary) -> void:
	for entry: Dictionary in data.pieces:
		if not BuildPieces.DATA.has(entry.piece):
			push_error("Peça %s do save não existe mais; descartada" % entry.piece)
			continue
		var body := _add_piece(entry.piece, entry.material, entry.transform, entry.frame,
				entry.paid, entry.get("form", {})).get_parent()
		if entry.has("chest"):
			(body.get_meta("chest") as Inventory).load_state(entry.chest)
		if not entry.has("insert"):
			continue
		var saved: Dictionary = entry.insert
		if not BuildPieces.DATA.has(saved.piece):
			push_error("Peça %s do save não existe mais; descartada" % saved.piece)
			continue
		var host := _pieces.get_child(_pieces.get_child_count() - 1) as Node3D
		_add_insert(host, saved.piece, saved.paid)
		var pivot := host.get_node("Insert/Pivot") as Node3D
		pivot.set_meta("open", saved.open)
		pivot.rotation.y = saved.angle


## O clique de ataque é desta tela antes do Harvester (a cena põe o Builder depois dele na
## árvore): com o martelo ele coloca, e sem martelo, mirando numa porta, abre ou fecha.
func _unhandled_input(event: InputEvent) -> void:
	if blocked or player.mount != null:
		return
	if event.is_action_pressed("attack"):
		if holding_hammer():
			get_viewport().set_input_as_handled()
			_place()
		elif aimed_door != null:
			get_viewport().set_input_as_handled()
			_toggle_door(aimed_door)
		elif aimed_chest != null:
			get_viewport().set_input_as_handled()
			open_chest(aimed_chest)
		elif aimed_hit != null:
			# O golpe começa já; segurando, repete no _process.
			get_viewport().set_input_as_handled()
			_swinging = true
			_swing_cooldown = SWING_TIME
			strike(aimed_hit)
		return
	if not holding_hammer():
		return
	if event.is_action_pressed("build_rotate"):
		turn = wrapf(turn + (PI * 0.5 if grid else FREE_TURN), 0.0, TAU)
	elif event.is_action_pressed("build_grid"):
		grid = not grid
		selection_changed.emit()
	elif event.is_action_pressed("build_remove"):
		if aimed_piece != null and remove_blocker(aimed_piece) == "":
			_remove(aimed_piece)
	elif event.is_action_pressed("build_raise") and can_lift():
		lift = minf(lift + LIFT_STEP, lift_max())
		selection_changed.emit()
	elif event.is_action_pressed("build_tilt") and can_tilt():
		set_upright(not is_upright())
	elif event.is_action_pressed("build_lower") and can_lift():
		lift = maxf(lift - LIFT_STEP, 0.0)
		selection_changed.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_watch_open_chest()
	target = {}
	aimed_piece = null
	aimed_door = null
	aimed_chest = null
	aimed_station = null
	aimed_hit = null
	_ghost.visible = false
	if blocked or player.mount != null:
		return
	var hit := _aim_ray()
	if not hit.is_empty():
		var distance := player.global_position.distance_to(hit.position)
		var aimed := _piece_of(hit.collider)
		if aimed != null and distance <= REACH:
			aimed_piece = aimed
		if hit.collider.has_meta("door") and distance <= DOOR_REACH:
			aimed_door = hit.collider
		if aimed != null and aimed.has_meta("chest") and distance <= CHEST_REACH:
			aimed_chest = aimed
		if aimed != null and station_of(aimed) != "" and distance <= STATION_REACH:
			aimed_station = aimed
		if aimed != null and distance <= HIT_REACH and not holding_hammer():
			aimed_hit = aimed
			_hit_point = hit.position
	# O soltar pode cair na interface, então confere o botão aqui, como o Harvester.
	_swinging = _swinging and Input.is_action_pressed("attack") and aimed_hit != null
	_swing_cooldown -= delta
	if _swinging and _swing_cooldown <= 0.0:
		_swing_cooldown = SWING_TIME
		strike(aimed_hit)
	if not holding_hammer():
		return
	target = _plan(hit)
	if target.has("transform"):
		_ghost.mesh = BuildPieces.mesh(piece, material, target.form)
		_ghost.material_override = _ghost_ok if target.valid else _ghost_bad
		_ghost.global_transform = target.transform
		_ghost.visible = true


## Raio da câmera pela mira (o centro da tela; na vista de cima, o cursor). Devolve o que o
## raio de física devolve, mais "dir", ou vazio.
func _aim_ray() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	var screen := get_viewport().get_visible_rect().size * 0.5
	if params.i("camera_mode") == OrbitCamera.Mode.TOP_DOWN:
		screen = get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var length := from.distance_to(player.global_position) + REACH
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * length,
			1 | BuildPieces.PIECE_LAYER, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		hit.dir = dir
	return hit


## Onde a peça escolhida iria com esta mira, e se pode ir. "reason" diz por que não.
func _plan(hit: Dictionary) -> Dictionary:
	if hit.is_empty():
		return {"valid": false, "reason": "Mire no chão ou numa peça"}
	var plan := {}
	var reason := ""
	if BuildPieces.is_insert(piece):
		var kind: String = BuildPieces.info(piece).insert
		var host := _frame_owner(hit.collider)
		if host == null or BuildPieces.info(host.get_meta("piece")).get("opening") != kind:
			return {"valid": false, "reason": "Mire numa parede com vão de %s" % _opening_name(kind)}
		plan.host = host
		plan.form = {}
		plan.transform = host.global_transform * Transform3D(Basis.IDENTITY, _insert_offset(piece))
		if host.has_node("Insert"):
			reason = "Esse vão já tem %s" % _opening_name(kind)
	else:
		plan = _snap(hit)
		reason = _blocker(plan.transform, plan.form)
		if reason == "" and plan.form.get("rise", 0.0) > BuildPieces.RISE_MAX + 0.01:
			reason = "Alto demais para a escada (até %d m)" % roundi(BuildPieces.RISE_MAX)
	if reason == "" and player.global_position.distance_to(plan.transform.origin) > REACH:
		reason = "Longe demais"
	if reason == "" and not _missing().is_empty():
		reason = "Falta material"
	plan.valid = reason == ""
	plan.reason = reason
	return plan


## Posição, giro e formato da peça (e a grade da construção dela) para o ponto mirado.
func _snap(hit: Dictionary) -> Dictionary:
	var plan := _snap_place(hit)
	plan.form = form()
	if piece == "stairs":
		plan.form = {"rise": _stairs_rise(plan.transform)}
	return plan


func _snap_place(hit: Dictionary) -> Dictionary:
	var point: Vector3 = hit.position
	# A frente da peça (o +Z: para onde a escada sobe e o telhado se ergue) aponta para longe da
	# câmera.
	var facing := rig.yaw + PI + turn
	var footprint: Vector2 = BuildPieces.info(piece).footprint
	if can_tilt() and is_upright():
		footprint = Vector2.ZERO
	var aimed := _frame_owner(hit.collider)
	if can_tilt() and aimed != null and _is_wall(aimed) and absf(hit.normal.y) < 0.5:
		return _on_wall_face(point, aimed)
	var host := aimed if grid else null
	if grid and host == null:
		host = _nearest_piece(point)
	if host == null:
		# Construção nova: a peça fica onde a mira está (a fundação e o pilar, erguidos pela
		# altura escolhida), e a grade nasce alinhada a ela.
		if can_lift():
			point.y += lift
		var basis := Basis(Vector3.UP, facing)
		var offset := Vector3(_snap_axis(0.0, footprint.x), 0.0, _snap_axis(0.0, footprint.y))
		return {"transform": Transform3D(basis, point),
				"frame": Transform3D(basis, point - basis * offset)}
	var frame: Transform3D = host.get_meta("frame")
	var inverse := frame.affine_inverse()
	# Um pouco para trás no raio: mirando na lateral ou na borda de uma peça, conta a célula do
	# lado de quem mira.
	var dir: Vector3 = hit.dir
	var local := inverse * (point - dir * 0.25)
	var quarter := posmod(roundi((facing - frame.basis.get_euler().y) / (PI * 0.5)), 4)
	if quarter % 2 == 1:
		footprint = Vector2(footprint.y, footprint.x)
	var level := roundf((inverse * point).y / BuildPieces.LEVEL) * BuildPieces.LEVEL
	if piece == "stairs" and aimed == null:
		# A escada começa no chão mirado, e a altura dela vai até o topo da peça à frente.
		level = (inverse * point).y
	elif aimed == null or (aimed == host and absf(hit.normal.y) < 0.5):
		# Mirando no chão perto da construção, ou na lateral de uma peça: no nível dela (a
		# fundação erguida não fica a um passo exato da grade acima do chão).
		level = roundf((inverse * host.global_position).y / BuildPieces.LEVEL) * BuildPieces.LEVEL
	if can_tilt():
		level += lift
	var center := Vector3(_snap_axis(local.x, footprint.x), level, _snap_axis(local.z, footprint.y))
	return {"transform": frame * Transform3D(Basis(Vector3.UP, quarter * PI * 0.5), center),
			"frame": frame}


## Paredes inteiras, meias e com vão: as peças em que o pilar encosta na face.
static func _is_wall(node: Node3D) -> bool:
	var info := BuildPieces.info(node.get_meta("piece"))
	return info.footprint.y == 0.0 and info.footprint.x > 0.0 and not info.has("tilts")


## Pilar encostado na face mirada da parede, a `lift` do pé dela. Deitado fica no meio da parede;
## em pé, no quarto de parede mais perto da mira.
func _on_wall_face(point: Vector3, wall: Node3D) -> Dictionary:
	var place := wall.global_transform
	var local := place.affine_inverse() * point
	var side := 1.0 if local.z >= 0.0 else -1.0
	var quarter_cell := BuildPieces.CELL * 0.25
	var x := 0.0
	if is_upright():
		x = clampf(roundf(local.x / quarter_cell) * quarter_cell, -2.0 * quarter_cell,
				2.0 * quarter_cell)
	var depth := (BuildPieces.THICK + BuildPieces.section(piece)) * 0.5
	return {"transform": place * Transform3D(Basis.IDENTITY, Vector3(x, lift, side * depth)),
			"frame": wall.get_meta("frame")}


## Altura da escada em `place`: do pé dela até o topo da peça logo depois da ponta de cima.
## Sem peça ali, a altura de uma parede.
func _stairs_rise(place: Transform3D) -> float:
	var probe := place * Vector3(0.0, 0.0, BuildPieces.CELL * 0.5 + 0.3)
	var top := probe + place.basis.y * (BuildPieces.RISE_MAX + 0.5)
	var bottom := probe + place.basis.y * BuildPieces.RISE_MIN
	var query := PhysicsRayQueryParameters3D.create(top, bottom, BuildPieces.PIECE_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return BuildPieces.WALL_HEIGHT
	return hit.position.y - place.origin.y


## Centro da peça num eixo da grade. Medida pequena (parede na espessura, pilar) vai para a
## linha mais perto; as outras alinham as bordas com as linhas (a meia peça, com meias linhas).
static func _snap_axis(value: float, size: float) -> float:
	var cell := BuildPieces.CELL
	if size < cell * 0.25:
		return roundf(value / cell) * cell
	var step := minf(size, cell)
	return roundf((value - size * 0.5) / step) * step + size * 0.5


## Motivo para a peça não caber em `place`, ou "".
func _blocker(place: Transform3D, piece_form: Dictionary) -> String:
	var key := "%s %s" % [piece, piece_form]
	if not _check_shapes.has(key):
		_check_shapes[key] = BuildPieces.shapes(piece, OVERLAP_MARGIN, piece_form)
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1 | BuildPieces.PIECE_LAYER
	for pair: Array in _check_shapes[key]:
		query.shape = pair[0]
		query.transform = place * (pair[1] as Transform3D)
		for result: Dictionary in space.intersect_shape(query, 16):
			if result.collider == player:
				return "Você está no caminho"
			if _piece_of(result.collider) != null:
				return "Já tem uma peça aqui"
	return ""


func _missing() -> Dictionary:
	var lacking := {}
	if Crafting.creative:
		return lacking
	var price := BuildPieces.cost(piece, material)
	for id: String in price:
		var short: int = price[id] - inventory.count_of(id)
		if short > 0:
			lacking[id] = short
	return lacking


func _place() -> void:
	if not target.get("valid", false):
		_shake_ghost()
		return
	var paid := {} if Crafting.creative else BuildPieces.cost(piece, material)
	for id: String in paid:
		var taken := inventory.remove(id, paid[id])
		assert(taken, "Material sumiu ao colocar a peça: %s" % id)
	var visual: MeshInstance3D
	var dust_material := BuildPieces.material_of(piece, material)
	if BuildPieces.is_insert(piece):
		visual = _add_insert(target.host, piece, paid)
	else:
		visual = _add_piece(piece, dust_material, target.transform, target.frame, paid,
				target.form)
	# A peça nasce com um pulinho e um pouco de poeira.
	visual.scale = Vector3(0.9, 0.82, 0.9)
	visual.create_tween().tween_property(visual, "scale", Vector3.ONE, 0.28) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_puff(visual.global_position, BuildPieces.TONES[dust_material].main, 14)


func _add_piece(id: String, piece_material: String, place: Transform3D, frame: Transform3D,
		paid: Dictionary, piece_form := {}) -> MeshInstance3D:
	var body := StaticBody3D.new()
	body.name = id
	body.collision_layer = 1 | BuildPieces.PIECE_LAYER
	body.collision_mask = 0
	body.set_meta("piece", id)
	body.set_meta("material", piece_material)
	body.set_meta("frame", frame)
	body.set_meta("paid", paid)
	body.set_meta("form", piece_form)
	if BuildPieces.info(id).has("chest"):
		body.set_meta("chest", Inventory.new(Inventory.CHEST_SIZE, 0))
	var visual := _fill_body(body, id, piece_material, piece_form)
	_pieces.add_child(body)
	body.global_transform = place
	return visual


## Porta ou janela no vão de `host`: o nó "Insert" com um pivô (a dobradiça da porta) e o corpo.
func _add_insert(host: Node3D, id: String, paid: Dictionary) -> MeshInstance3D:
	var insert := Node3D.new()
	insert.name = "Insert"
	insert.set_meta("piece", id)
	insert.set_meta("material", "wood")
	insert.set_meta("paid", paid)
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	pivot.position = _insert_offset(id)
	insert.add_child(pivot)
	var body := StaticBody3D.new()
	body.collision_layer = 1 | BuildPieces.PIECE_LAYER
	body.collision_mask = 0
	if id == "door":
		body.set_meta("door", true)
	pivot.add_child(body)
	var visual := _fill_body(body, id, "wood")
	host.add_child(insert)
	return visual


func _fill_body(body: StaticBody3D, id: String, piece_material: String,
		piece_form := {}) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	visual.mesh = BuildPieces.mesh(id, piece_material, piece_form)
	body.add_child(visual)
	for pair: Array in BuildPieces.shapes(id, 0.0, piece_form):
		var shape := CollisionShape3D.new()
		shape.shape = pair[0]
		shape.transform = pair[1]
		body.add_child(shape)
	return visual


## Por que a peça não pode ser desmontada agora, ou "".
func remove_blocker(node: Node3D) -> String:
	if node.has_meta("chest") and not (node.get_meta("chest") as Inventory).is_empty():
		return "Esvazie o baú primeiro"
	return ""


## Abre o baú: a interface mostra o conteúdo e fecha a tela com `chest_left`.
func open_chest(chest_body: Node3D) -> void:
	_open_chest = chest_body
	chest_opened.emit(chest_body.get_meta("chest"))


## A interface fechou a tela do baú por conta própria (Esc, tecla): para de vigiar a distância.
func close_chest() -> void:
	_open_chest = null


func _watch_open_chest() -> void:
	if _open_chest == null:
		return
	assert(is_instance_valid(_open_chest), "O baú aberto sumiu sem passar por _remove")
	if player.global_position.distance_to(_open_chest.global_position) > CHEST_KEEP:
		var chest: Inventory = _open_chest.get_meta("chest")
		_open_chest = null
		chest_left.emit(chest)


## Quanto a peça já apanhou, de 0 a 1 (1 é quebrada). O painel mostra isso.
func break_progress(node: Node3D) -> float:
	return float(node.get_meta("damage", 0.0)) / BREAK_HITS[node.get_meta("material")]


## Um golpe sem o martelo: a peça treme e solta lascas, e no último golpe desaba devolvendo
## BREAK_REFUND do que custou. Baú com itens não quebra (o painel mostra o motivo).
func strike(node: Node3D) -> void:
	struck.emit()
	if remove_blocker(node) != "":
		return
	var toward := node.global_position - player.global_position
	player.rotation.y = atan2(-toward.x, -toward.z)
	var piece_material: String = node.get_meta("material")
	var damage: float = node.get_meta("damage", 0.0) + _strike_power(piece_material)
	node.set_meta("damage", damage)
	var tone: Color = BuildPieces.TONES[piece_material].light
	if damage < BREAK_HITS[piece_material] - 0.01:
		_puff(_hit_point - Vector3.UP * 0.3, tone, 6)
		_shake(node.find_child("Visual", true, false) as Node3D)
		return
	_remove(node, BREAK_REFUND)


## A força da ferramenta na mão, se ela servir para o material, ou 1 (a mão).
func _strike_power(piece_material: String) -> float:
	var held := inventory.selected_item()
	if held.is_empty():
		return 1.0
	var info := Items.info(held.id)
	return info.power if info.get("tool") == BREAK_TOOL[piece_material] else 1.0


## Balanço rápido do desenho da peça (a colisão fica parada).
func _shake(visual: Node3D) -> void:
	var side := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * 0.08
	var tween := visual.create_tween()
	for step: Vector3 in [side, -side * 0.6, side * 0.3, Vector3.ZERO]:
		tween.tween_property(visual, "position", step, 0.05)


## Tira a peça (com a porta ou janela dela) e devolve `refund` do que foi pago (arredondado
## para baixo): tudo ao desmontar com o martelo, metade ao quebrar golpeando.
func _remove(node: Node3D, refund := 1.0) -> void:
	assert(remove_blocker(node) == "", "Desmontando peça bloqueada: %s" % remove_blocker(node))
	if node == _open_chest:
		_open_chest = null
		chest_left.emit(node.get_meta("chest"))
	var removed: Array[Node3D] = [node]
	var insert := node.get_node_or_null("Insert") as Node3D
	if insert != null:
		removed.append(insert)
	for part in removed:
		var paid: Dictionary = part.get_meta("paid")
		for id: String in paid:
			var back := floori(paid[id] * refund)
			if back > 0:
				inventory.add(id, back)
		var visual := part.find_child("Visual", true, false) as MeshInstance3D
		_spawn_crumble(visual.mesh, visual.global_transform)
		_puff(visual.global_position, BuildPieces.TONES[part.get_meta("material")].dark, 18)
	node.queue_free()


## Abre para o lado de longe do jogador e fecha de volta.
func _toggle_door(door: StaticBody3D) -> void:
	var pivot := door.get_parent() as Node3D
	var opening: bool = not pivot.get_meta("open", false)
	pivot.set_meta("open", opening)
	var angle := 0.0
	if opening:
		var side := (pivot.global_transform.affine_inverse() * player.global_position).z
		angle = -DOOR_OPEN_ANGLE if side < 0.0 else DOOR_OPEN_ANGLE
	pivot.create_tween().tween_property(pivot, "rotation:y", angle, 0.35) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## O nó da peça (ou da porta/janela) a que pertence este corpo, ou null se não é de peça.
func _piece_of(collider: Object) -> Node3D:
	var node := collider as Node
	while node != null and not node.has_meta("piece"):
		node = node.get_parent()
	return node as Node3D


## A peça cuja grade vale para este corpo: a própria peça, ou a parede de uma porta/janela.
func _frame_owner(collider: Object) -> Node3D:
	var node := collider as Node
	while node != null and not node.has_meta("frame"):
		node = node.get_parent()
	return node as Node3D


func _nearest_piece(point: Vector3) -> Node3D:
	var sphere := SphereShape3D.new()
	sphere.radius = SNAP_SEARCH
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, point)
	query.collision_mask = BuildPieces.PIECE_LAYER
	var best: Node3D = null
	var best_distance := INF
	for result: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 32):
		var owner_piece := _frame_owner(result.collider)
		if owner_piece == null:
			continue
		var distance := owner_piece.global_position.distance_to(point)
		if distance < best_distance:
			best = owner_piece
			best_distance = distance
	return best


static func _insert_offset(id: String) -> Vector3:
	return BuildPieces.DOOR_HINGE if id == "door" else Vector3.ZERO


static func _opening_name(kind: String) -> String:
	return "porta" if kind == "door" else "janela"


## Clique sem poder colocar: o fantasma vermelho treme.
func _shake_ghost() -> void:
	if not target.has("transform"):
		return
	var start: Vector3 = target.transform.origin
	var side: Vector3 = target.transform.basis.x.normalized() * 0.06
	var tween := create_tween()
	for step: Vector3 in [side, -side, side * 0.5, Vector3.ZERO]:
		tween.tween_property(_ghost, "global_position", start + step, 0.04)


## Cópia da peça que encolhe e some ao desmontar.
func _spawn_crumble(mesh: Mesh, place: Transform3D) -> void:
	var copy := MeshInstance3D.new()
	copy.mesh = mesh
	add_child(copy)
	copy.global_transform = place
	var tween := copy.create_tween()
	tween.tween_property(copy, "scale", Vector3(0.6, 0.02, 0.6), 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(copy.queue_free)


func _puff(at: Vector3, color: Color, amount: int) -> void:
	var dust := CPUParticles3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.14
	var dust_material := StandardMaterial3D.new()
	dust_material.vertex_color_use_as_albedo = true
	box.material = dust_material
	dust.mesh = box
	dust.amount = amount
	dust.one_shot = true
	dust.explosiveness = 1.0
	dust.lifetime = 0.6
	dust.direction = Vector3.UP
	dust.spread = 80.0
	dust.initial_velocity_min = 1.5
	dust.initial_velocity_max = 3.5
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.2
	dust.color = color
	dust.finished.connect(dust.queue_free)
	add_child(dust)
	dust.global_position = at + Vector3.UP * 0.3
	dust.emitting = true
