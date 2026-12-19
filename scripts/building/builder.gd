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
## Peça de tamanho livre: na parede e na escada, o 1º clique marca o começo (o pé da escada), o
## mouse estica o comprimento, o 2º clique fixa, o mouse sobe ou desce a altura e o 3º coloca. No
## piso e na fundação, o 1º clique marca um canto e o 2º o canto oposto (o retângulo segue a grade
## da construção); a fundação ainda sobe a altura com o mouse antes do 3º. A escada também desce:
## começando no alto de uma base e mirando no chão abaixo, o 2º clique coloca. O pilar em pé marca
## um ponto e sobe ou desce a altura (embaixo de uma peça, pendurado nela); deitado (a viga), marca
## uma ponta e estica até a outra. O telhado e a cumeeira marcam dois cantos (como o piso) e sobem a
## altura; a água sobe para longe da câmera, e a tecla de girar vira de 90° em 90°. Mirando num
## telhado pronto do mesmo tipo, o clique pega o lado mais perto da mira, o mouse estica ou encolhe
## e o 2º clique confirma (ao longo da subida, a inclinação fica a mesma); as teclas build_more e
## build_less sobem e descem a altura do lado pego: o topo, o beiral ou, pela lateral, o telhado
## inteiro. O clique direito (sem arrastar)
## volta um passo. As pontas encaixam nas pontas de outras paredes, embaixo ou em cima. Com a
## grade ligada, as pontas caem nos pontos da grade da construção (a cada GRID_STEP) e a altura
## sobe de HEIGHT_STEP em HEIGHT_STEP; a grade aparece em volta da mira.
##
## Vão de porta e de janela: mirando numa parede pronta, o vão segue a mira ao longo dela (a
## janela também na altura) e o clique abre o buraco; mirando num vão aberto, a tecla de
## desmontar fecha. Porta e janela entram no vão mirado do tipo delas. Sem o martelo, o clique
## numa porta abre e fecha.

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
## A parede sobe até o telhado em cima dela (roof_fill) se o topo dela fica no beiral ou até isto
## abaixo dele.
const ROOF_FIT_REACH := 1.0
## Passo fino da altura com a grade: o topo da fundação e o peitoril da janela.
const LIFT_STEP := 0.25
## A ponta da peça de tamanho livre encaixa na ponta de outra a até isto, e a altura, na de
## outra parede encostada a até HEIGHT_SNAP.
const END_SNAP := 0.6
const HEIGHT_SNAP := 0.25
## Grade da peça de tamanho livre: passo das pontas, passo da altura e até onde as linhas
## aparecem em volta da mira, em metros.
const GRID_STEP := 1.0
const HEIGHT_STEP := 0.5
const GRID_SHOW := 5
const GRID_COLOR := Color(1.0, 0.85, 0.4, 0.6)
## As bases em que a parede recolhe a ponta para dentro da borda, e até onde para fora da borda a
## ponta ainda conta como em cima dela.
const BASES: Array[String] = ["foundation", "floor"]
const BASE_EDGE := 0.3
## Peças de antes do tamanho livre que viraram outra peça com um formato (a parede com vão vira
## a parede com o vão no meio, e a porta ou janela dela vai para esse vão).
const OLD_PIECES := {
	"half_wall": ["wall", {"length": BuildPieces.CELL, "height": BuildPieces.LEVEL}],
	"half_floor": ["floor", {"length": BuildPieces.CELL, "width": BuildPieces.CELL * 0.5}],
	"wall_door": ["wall", {"length": BuildPieces.CELL, "height": BuildPieces.WALL_HEIGHT,
			"openings": [{"kind": "door", "x": 0.0, "y": 0.0}]}],
	"wall_window": ["wall", {"length": BuildPieces.CELL, "height": BuildPieces.WALL_HEIGHT,
			"openings": [{"kind": "window", "x": 0.0,
			"y": BuildPieces.WINDOW_BOTTOM * BuildPieces.SCALE.y}]}],
}
## A fundação nova acerta o topo com o de outra base a até isto do meio dela.
const TOP_SNAP := 15.0
## O clique direito volta um passo se o mouse andou menos que isto, em pixels (arrastar gira a
## câmera).
const BACK_CLICK_SLOP := 6.0
## Os passos da peça de tamanho livre.
enum Drag { START, LENGTH, HEIGHT, WIDTH }
const GHOST_OK := Color(0.45, 1.0, 0.55, 0.38)
const GHOST_BAD := Color(1.0, 0.32, 0.28, 0.38)
## A escada tem fantasma com luz, as cores dos degraus (claro e escuro alternados) tingidas e mais
## opaco: no fantasma liso os degraus somem num bloco só.
const STAIRS_GHOST_ALPHA := 0.72
## A escadinha que marca o começo da escada, sempre do mesmo tamanho: comprimento, altura e
## largura, em metros.
const STAIRS_MARK := Vector3(1.0, 0.6, 1.0)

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
## Pilar em pé ou deitado (tecla build_tilt), por peça: o que não está aqui segue o
## jeito padrão da peça (BuildPieces "upright").
var _upright := {}
## Passo da peça de tamanho livre e os pontos já marcados (começo e fim da parede, cantos da
## placa).
var drag := Drag.START
var _drag_start := Vector3.ZERO
var _drag_end := Vector3.ZERO
## A parede em cuja face a viga começou: a viga corre rente a ela.
var _drag_wall: Node3D = null
## Para onde o telhado sobe, na grade da construção: o eixo dela mais perto da frente da câmera
## (fixo depois do 2º clique), mais _roof_turn quartos de volta (a tecla de girar).
var _roof_axis := Vector3.BACK
## O vão sendo esticado: a parede e o canto marcado no primeiro clique (no espaço dela, x ao longo
## dela e y para cima), ou null antes dele.
var _opening_wall: Node3D = null
var _opening_corner := Vector2.ZERO
## O canto oposto do vão no clique (o tamanho padrão) e onde a mira estava nele: esticando, o
## canto oposto anda o quanto a mira andou.
var _opening_far := Vector2.ZERO
var _opening_grab := Vector2.ZERO
var _roof_turn := 0
## As tábuas do piso ao longo do comprimento em vez da largura (a tecla de girar troca).
var floor_across := false
## Largura da escada e quantos degraus ela tem (0 é um a cada BuildPieces.STEP_HEIGHT da altura;
## as teclas build_more e build_less escolhem). Voltam ao padrão depois de cada escada colocada.
var stairs_width := BuildPieces.STAIRS_WIDTH
var stairs_steps := 0
## Para que lado da quina marcada a escada se abre: 1 à direita de quem sobe, -1 à esquerda.
var stairs_side := 1.0
## A altura fixada da escada, para o passo da largura, e o ponto marcado no alto da que desce
## (para o clique direito voltar a ele).
var _drag_height := 0.0
var _down_from := Vector3.ZERO
var _going_down := false
## Para fora da face vertical em que a escada começou (o ponto marcado é o topo dela), ou zero se
## começou numa superfície de cima (o ponto marcado é o pé).
var _stairs_face := Vector3.ZERO
## O telhado pronto sendo expandido (ou null), o lado pego (eixo X ou Z dele e o sinal) e a altura
## do plano em que a mira estica.
var _expanding: Node3D = null
var _expand_axis := 0
var _expand_side := 1.0
var _expand_y := 0.0
## Quanto a altura do telhado sendo expandido sobe (ou desce) pelas teclas, em metros.
var _expand_rise := 0.0
## A altura da última peça de tamanho livre colocada de cada tipo, para a próxima começar igual.
var _heights := {}
var _back_press := Vector2.ZERO
## A grade da construção em que a peça de tamanho livre encaixa (a da peça perto da mira, ou uma
## nova no começo, virada para a câmera), e o ponto em volta do qual ela aparece.
var _grid_frame := Transform3D.IDENTITY
var _grid_focus := Vector3.ZERO

## A mira deste quadro, para o painel: {valid, reason, transform, frame, host}. Vazio sem
## martelo. No vão e na porta/janela, "opening" é o vão (o novo, ou o índice do mirado); "closing"
## é o índice do vão aberto mirado com a ferramenta de vão, e "mesh" troca a malha do fantasma.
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
var _stairs_ghost_ok := StandardMaterial3D.new()
var _stairs_ghost_bad := StandardMaterial3D.new()
## As medidas da peça de tamanho livre, em cima do fantasma.
var _measure := Label3D.new()
var _grid_lines := MeshInstance3D.new()
var _grid_mesh := ImmediateMesh.new()
var _check_shapes := {}
## O baú aberto, para avisar quando o jogador se afasta.
var _open_chest: Node3D = null


func setup(target_player: TestPlayer, camera_rig: OrbitCamera, target_inventory: Inventory,
		terrain_params: TerrainParams) -> void:
	player = target_player
	rig = camera_rig
	inventory = target_inventory
	params = terrain_params
	for action: String in ["attack", "build_rotate", "build_grid", "build_remove", "build_tilt",
			"build_more", "build_less"]:
		assert(InputMap.has_action(action), "A ação %s vem do GameSettings.ACTIONS" % action)
	_pieces.name = "Pecas"
	add_child(_pieces)
	for pair: Array in [[_ghost_ok, GHOST_OK], [_ghost_bad, GHOST_BAD]]:
		var ghost_material: StandardMaterial3D = pair[0]
		ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ghost_material.albedo_color = pair[1]
	for pair: Array in [[_stairs_ghost_ok, GHOST_OK], [_stairs_ghost_bad, GHOST_BAD]]:
		var stairs_material: StandardMaterial3D = pair[0]
		var tone: Color = pair[1]
		stairs_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		stairs_material.vertex_color_use_as_albedo = true
		stairs_material.albedo_color = Color(tone.lightened(0.35), STAIRS_GHOST_ALPHA)
		stairs_material.emission_enabled = true
		stairs_material.emission = tone * 0.2
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)
	_measure.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_measure.no_depth_test = true
	_measure.fixed_size = true
	_measure.pixel_size = 0.0012
	_measure.font_size = 26
	_measure.outline_size = 8
	_measure.visible = false
	add_child(_measure)
	var line_material := StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_material.vertex_color_use_as_albedo = true
	_grid_lines.mesh = _grid_mesh
	_grid_lines.material_override = line_material
	_grid_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid_lines.visible = false
	add_child(_grid_lines)


func holding_hammer() -> bool:
	return inventory.selected_item().get("id") == HAMMER


func select(id: String, new_material: String) -> void:
	assert(BuildPieces.MATERIALS.has(new_material), "Material desconhecido: %s" % new_material)
	BuildPieces.info(id)
	if id != piece:
		drag = Drag.START
		_stop_expanding()
		_opening_wall = null
	piece = id
	material = new_material
	selection_changed.emit()


## O pilar fica em pé ou deitado.
func can_tilt() -> bool:
	return BuildPieces.info(piece).has("tilts")


func is_upright() -> bool:
	return BuildPieces.is_upright(piece, {"upright": _upright[piece]} if _upright.has(piece) else {})


func set_upright(on: bool) -> void:
	_upright[piece] = on
	drag = Drag.START
	selection_changed.emit()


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
## construção, o que foi pago e as portas e janelas dos vãos (com a porta aberta ou fechada).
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
		var inserts: Array[Dictionary] = []
		for insert in _inserts_of(body):
			var pivot := insert.get_node("Pivot") as Node3D
			inserts.append({"opening": insert.get_meta("opening"), "piece": insert.get_meta("piece"),
					"paid": insert.get_meta("paid"), "open": pivot.get_meta("open", false),
					"angle": pivot.rotation.y})
		if not inserts.is_empty():
			entry.inserts = inserts
		pieces.append(entry)
	return {"pieces": pieces}


## Peça que não existe mais no jogo é descartada com erro, para o resto da construção carregar.
## As peças de antes do tamanho livre viram as de agora (OLD_PIECES).
func load_state(data: Dictionary) -> void:
	for entry: Dictionary in data.pieces:
		if OLD_PIECES.has(entry.piece):
			var old: Array = OLD_PIECES[entry.piece]
			entry.piece = old[0]
			entry.form = (old[1] as Dictionary).duplicate(true)
		if not BuildPieces.DATA.has(entry.piece):
			push_error("Peça %s do save não existe mais; descartada" % entry.piece)
			continue
		var old_form: Dictionary = entry.get("form", {})
		if entry.piece == "pillar" and not old_form.has("length"):
			# O pilar de antes: em pé da altura da parede, deitado do comprimento da célula.
			var upright: bool = old_form.get("upright", true)
			entry.form = {"upright": upright,
					"length": BuildPieces.WALL_HEIGHT if upright else BuildPieces.CELL}
		if entry.piece.begins_with("roof") and not old_form.has("length"):
			# O telhado de antes: uma célula, subindo meia parede (a cumeeira, a metade disso).
			entry.form = {"length": BuildPieces.CELL, "width": BuildPieces.CELL,
					"height": BuildPieces.LEVEL * (0.5 if entry.piece == "roof_ridge" else 1.0)}
		if entry.piece == "stairs" and not old_form.has("length"):
			# A escada de antes: no meio da célula, com 4,4 m de largura.
			entry.form = {"length": BuildPieces.CELL,
					"height": old_form.get("rise", BuildPieces.WALL_HEIGHT), "width": 4.4}
			entry.transform = (entry.transform as Transform3D) * Transform3D(Basis.IDENTITY,
					Vector3(0, 0, -BuildPieces.CELL * 0.5))
		var body := _add_piece(entry.piece, entry.material, entry.transform, entry.frame,
				entry.paid, entry.get("form", {})).get_parent()
		if entry.has("chest"):
			(body.get_meta("chest") as Inventory).load_state(entry.chest)
		var saved_inserts: Array = entry.get("inserts", [])
		if entry.has("insert"):
			# Save de antes: a porta ou janela da parede com vão, no vão do meio.
			var old_insert: Dictionary = entry.insert
			old_insert.opening = 0
			saved_inserts = [old_insert]
		for saved: Dictionary in saved_inserts:
			if not BuildPieces.DATA.has(saved.piece):
				push_error("Peça %s do save não existe mais; descartada" % saved.piece)
				continue
			_add_insert(body, saved.piece, saved.paid, saved.opening)
			var pivot := _insert_at(body, saved.opening).get_node("Pivot") as Node3D
			pivot.set_meta("open", saved.open)
			pivot.rotation.y = saved.angle
	# O save de antes do enchimento: as paredes embaixo dos telhados sobem até eles.
	_fit_walls()


## O clique de ataque é desta tela antes do Harvester (a cena põe o Builder depois dele na
## árvore): com o martelo ele coloca, e sem martelo, mirando numa porta, abre ou fecha.
func _unhandled_input(event: InputEvent) -> void:
	if blocked or player.mount != null:
		return
	if event.is_action_pressed("attack"):
		if holding_hammer():
			get_viewport().set_input_as_handled()
			if BuildPieces.is_sized(piece):
				_advance_drag()
			elif BuildPieces.info(piece).has("opening") and _opening_wall == null \
					and target.get("valid", false) and not target.has("closing"):
				# O primeiro clique do vão marca um canto; o segundo abre.
				_opening_wall = target.host
				_opening_corner = target.corner
				_opening_far = target.far
				_opening_grab = target.grab
			else:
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
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_RIGHT and _expanding != null:
		if button.pressed:
			_back_press = button.position
		elif button.position.distance_to(_back_press) < BACK_CLICK_SLOP:
			_stop_expanding()
		return
	if button != null and button.button_index == MOUSE_BUTTON_RIGHT and _opening_wall != null:
		if button.pressed:
			_back_press = button.position
		elif button.position.distance_to(_back_press) < BACK_CLICK_SLOP:
			_opening_wall = null
		return
	if button != null and button.button_index == MOUSE_BUTTON_RIGHT and drag != Drag.START:
		# Sem consumir: arrastando, o botão direito continua girando a câmera.
		if button.pressed:
			_back_press = button.position
		elif button.position.distance_to(_back_press) < BACK_CLICK_SLOP:
			var steps := _drag_steps()
			drag = steps[steps.find(drag) - 1]
			if _going_down and drag == Drag.HEIGHT:
				# A escada que desce não passou pela altura: volta ao esticar, do alto.
				drag = Drag.LENGTH
				_drag_start = _down_from
				_going_down = false
		return
	if event.is_action_pressed("build_rotate") and BuildPieces.sized_kind(piece) == "roof":
		_roof_turn = (_roof_turn + 1) % 4
	elif event.is_action_pressed("build_rotate") and piece == "floor":
		floor_across = not floor_across
		selection_changed.emit()
	elif event.is_action_pressed("build_rotate"):
		# A grade quadrada da peça de tamanho livre gira aos poucos; as outras, de 90° em 90°.
		var square := grid and not BuildPieces.is_sized(piece)
		turn = wrapf(turn + (PI * 0.5 if square else FREE_TURN), 0.0, TAU)
	elif event.is_action_pressed("build_grid"):
		grid = not grid
		selection_changed.emit()
	elif event.is_action_pressed("build_remove"):
		if target.has("closing"):
			_close_opening(target.host, target.closing)
		elif aimed_piece != null and remove_blocker(aimed_piece) == "":
			_remove(aimed_piece)
	elif event.is_action_pressed("build_tilt") and can_tilt():
		set_upright(not is_upright())
	elif (event.is_action_pressed("build_more") or event.is_action_pressed("build_less")) \
			and _expanding != null:
		_expand_rise += LIFT_STEP if event.is_action_pressed("build_more") else -LIFT_STEP
	elif (event.is_action_pressed("build_more") or event.is_action_pressed("build_less")) \
			and piece == "stairs":
		var count := BuildPieces.stairs_steps(target.form) if target.has("form") else stairs_steps
		count += 1 if event.is_action_pressed("build_more") else -1
		stairs_steps = clampi(count, BuildPieces.STEPS_MIN, BuildPieces.STEPS_MAX)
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
	_measure.visible = false
	_grid_lines.visible = false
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
		drag = Drag.START
		_stop_expanding()
		return
	if _expanding != null and _expanding.is_queued_for_deletion():
		# Desmontado no meio da expansão.
		_expanding = null
	if BuildPieces.is_sized(piece):
		target = _plan_sized(hit)
	elif BuildPieces.info(piece).has("opening"):
		target = _plan_opening(hit)
	else:
		target = _plan(hit)
	if target.has("transform"):
		_ghost.mesh = target.mesh if target.has("mesh") \
				else BuildPieces.mesh(piece, material, target.form)
		if piece == "stairs":
			_ghost.material_override = _stairs_ghost_ok if target.valid else _stairs_ghost_bad
		else:
			_ghost.material_override = _ghost_ok if target.valid else _ghost_bad
		_ghost.global_transform = target.transform
		_ghost.visible = true
	if target.has("expand_from") or target.has("expand"):
		_measure.text = "clique e estique este lado" if target.has("expand_from") \
				else BuildPieces.size_text(piece, target.form)
		_measure.modulate = GHOST_OK.lightened(0.5) if target.valid else GHOST_BAD.lightened(0.4)
		_measure.modulate.a = 1.0
		_measure.global_position = target.transform * Vector3(0, 0.8, 0) \
				if target.has("expand_from") else target.transform * Vector3(0,
				BuildPieces.sized_height(piece, target.form) + 0.8, 0)
		_measure.visible = true
	elif drag != Drag.START and target.has("transform"):
		var kind := BuildPieces.sized_kind(piece)
		_measure.text = "%s m" % _meters(BuildPieces.sized_length(target.form)) \
				if kind == "wall" and drag == Drag.LENGTH else BuildPieces.size_text(piece, target.form)
		if piece == "floor":
			var along := BuildPieces.sized_length(target.form) if target.form.get("across", false) \
					else BuildPieces.sized_width(target.form)
			_measure.text += "\ntábuas no sentido dos %s m" % _meters(along)
		_measure.modulate = GHOST_OK.lightened(0.5) if target.valid else GHOST_BAD.lightened(0.4)
		_measure.modulate.a = 1.0
		var above := 0.0
		if kind == "wall" or kind == "stairs" or kind == "roof":
			above = BuildPieces.sized_height(piece, target.form)
		elif kind == "post" and is_upright():
			above = BuildPieces.sized_length(target.form)
		_measure.global_position = target.transform * Vector3(0, above + 0.5, 0)
		_measure.visible = true
	if BuildPieces.info(piece).has("opening") and target.has("opening") \
			and not target.has("closing"):
		_show_opening_measure()
	if BuildPieces.is_sized(piece) and grid and target.has("transform"):
		_draw_grid()


## Em cima do vão novo: o tamanho dele (depois do primeiro clique), quanto sobra de parede de
## cada lado (na ordem em que aparecem na tela) e, na janela, a altura do peitoril.
func _show_opening_measure() -> void:
	var wall: Node3D = target.host
	var opening: Dictionary = target.opening
	var rect := BuildPieces.opening_rect(opening)
	var half := BuildPieces.sized_length(wall.get_meta("form")) * 0.5
	var sides := [rect.position.x + half, half - rect.end.x]
	var camera_right := get_viewport().get_camera_3d().global_transform.basis.x
	if camera_right.dot(wall.global_transform.basis.x) < 0.0:
		sides.reverse()
	_measure.text = "%s m  |  %s m" % [_meters(sides[0]), _meters(sides[1])]
	if _opening_wall != null:
		_measure.text = "%s × %s m\n%s" % [_meters(rect.size.x), _meters(rect.size.y),
				_measure.text]
	if opening.kind == "window":
		_measure.text += "\npeitoril a %s m" % _meters(opening.y)
	_measure.modulate = GHOST_OK.lightened(0.5) if target.valid else GHOST_BAD.lightened(0.4)
	_measure.modulate.a = 1.0
	_measure.global_position = wall.global_transform * Vector3(rect.get_center().x, rect.end.y
			+ 0.6, 0)
	_measure.visible = true


## As linhas da grade da construção em volta de _grid_focus, na altura dele, apagando para as
## bordas.
func _draw_grid() -> void:
	var local := _grid_frame.affine_inverse() * _grid_focus
	var center := Vector2(roundf(local.x / GRID_STEP), roundf(local.z / GRID_STEP)) * GRID_STEP
	var reach := GRID_SHOW * GRID_STEP
	_grid_mesh.clear_surfaces()
	_grid_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for k in range(-GRID_SHOW, GRID_SHOW + 1):
		var fade := GRID_COLOR
		fade.a *= 1.0 - absf(k) / (GRID_SHOW + 1.0)
		var offset := k * GRID_STEP
		for line: Array in [[Vector2(center.x + offset, center.y - reach),
				Vector2(center.x + offset, center.y + reach)],
				[Vector2(center.x - reach, center.y + offset),
				Vector2(center.x + reach, center.y + offset)]]:
			for end: Vector2 in line:
				_grid_mesh.surface_set_color(fade)
				_grid_mesh.surface_add_vertex(Vector3(end.x, local.y + 0.03, end.y))
	_grid_mesh.surface_end()
	_grid_lines.global_transform = _grid_frame
	_grid_lines.visible = true


static func _meters(value: float) -> String:
	return BuildPieces._meters(value)


## O que o clique faz agora, para o painel: "colocar" ou o passo da peça de tamanho livre.
func action_text() -> String:
	if BuildPieces.info(piece).has("opening"):
		return "marcar um canto" if _opening_wall == null else "abrir o vão"
	if target.has("expand_from"):
		return "pegar este lado do telhado"
	if _expanding != null:
		return "confirmar o tamanho"
	var kind := BuildPieces.sized_kind(piece)
	if kind == "" or drag == _drag_steps()[-1]:
		return "colocar"
	if drag == Drag.START:
		match kind:
			"slab", "roof":
				return "marcar um canto"
			"post":
				return "marcar o pé ou o topo" if is_upright() else "marcar uma ponta"
			"stairs":
				return "marcar o pé ou o topo"
		return "marcar o começo"
	if kind == "slab" or kind == "roof":
		return "marcar o outro canto"
	return "fixar a altura" if drag == Drag.HEIGHT else "fixar o comprimento"


## A altura com que a peça de tamanho livre começa: a da última desse tipo, ou a padrão.
## No pilar, a altura do último em pé.
func height_of(id: String) -> float:
	if BuildPieces.sized_kind(id) == "post":
		return _heights.get(id, BuildPieces.WALL_HEIGHT)
	return _heights.get(id, BuildPieces.sized_height(id, {}))


## Os passos do gesto da peça de tamanho livre escolhida, em ordem.
func _drag_steps() -> Array:
	match BuildPieces.sized_kind(piece):
		"post":
			return [Drag.START, Drag.HEIGHT] if is_upright() else [Drag.START, Drag.LENGTH]
		"slab":
			if not BuildPieces.raises(piece):
				return [Drag.START, Drag.LENGTH]
		"stairs":
			return [Drag.START, Drag.LENGTH, Drag.HEIGHT, Drag.WIDTH]
	return [Drag.START, Drag.LENGTH, Drag.HEIGHT]


## Raio da câmera pela mira (o centro da tela; na vista de cima, o cursor). Devolve o que o
## raio de física devolve, mais "dir", ou vazio.
func _aim_ray() -> Dictionary:
	var ray := _camera_ray()
	var from: Vector3 = ray[0]
	var dir: Vector3 = ray[1]
	var length := from.distance_to(player.global_position) + REACH
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * length,
			1 | BuildPieces.PIECE_LAYER, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		hit.dir = dir
	return hit


## Origem e direção do raio da mira.
func _camera_ray() -> Array:
	var camera := get_viewport().get_camera_3d()
	var screen := get_viewport().get_visible_rect().size * 0.5
	if params.i("camera_mode") == OrbitCamera.Mode.TOP_DOWN:
		screen = get_viewport().get_mouse_position()
	return [camera.project_ray_origin(screen), camera.project_ray_normal(screen)]


## Onde a mira cruza o plano, ou null (olhando para longe dele ou longe demais).
func _aim_on_plane(plane: Plane) -> Variant:
	var ray := _camera_ray()
	var point: Variant = plane.intersects_ray(ray[0], ray[1])
	if point == null or (point as Vector3).distance_to(player.global_position) > REACH * 2.0:
		return null
	return point


## A peça de tamanho livre no passo atual: no começo, uma marca pequena onde a ponta ou o canto
## vai ficar; esticando, a peça do começo até a mira no plano do chão dele; subindo, a altura da
## mira (no plano da parede ou da escada, ou de frente para a câmera na fundação e no pilar).
func _plan_sized(hit: Dictionary) -> Dictionary:
	var kind := BuildPieces.sized_kind(piece)
	if drag == Drag.WIDTH:
		return _plan_stairs_width()
	if _expanding != null:
		return _plan_expand()
	if kind == "roof" and drag == Drag.START and not hit.is_empty():
		var aimed := _piece_of(hit.collider)
		if aimed != null and aimed.get_meta("piece") == piece:
			return _expand_offer(aimed, hit.position)
	match drag:
		Drag.START:
			if hit.is_empty():
				return {"valid": false, "reason": "Mire no chão ou numa peça"}
			_grid_frame = _sized_frame(hit)
			var aimed := hit.position as Vector3
			var aimed_wall := _aimed_wall(hit)
			var on_face := aimed_wall != null and absf(hit.normal.y) < 0.5
			var start := _snap_point(aimed)
			var face_wall: Node3D = null
			if piece == "floor" and on_face:
				# Na face de uma parede, o piso começa rente a ela, do lado mirado e na altura
				# mirada.
				start = _onto_face(start, aimed_wall, aimed)
			elif piece == "floor" and _snap_end(aimed) == aimed:
				# Em cima de algo (chão, fundação, topo das paredes), o piso fica por cima em vez
				# de afundar a grossura; encaixado no canto de outro piso, fica no nível dele.
				start.y += BuildPieces.FLOOR_THICK
			elif kind == "post" and on_face and _snap_end(aimed) == aimed:
				# Na face de uma parede, o pilar encosta nela, do lado mirado e na altura mirada.
				start = _onto_face(start, aimed_wall, aimed, BuildPieces.section(piece) * 0.5)
				face_wall = aimed_wall
			_grid_focus = start
			var rise := height_of(piece) if BuildPieces.raises(piece) else 0.0
			if kind == "post" and hit.normal.y < -0.5:
				# Embaixo de uma peça, a marca do pilar fica pendurada nela.
				rise = -BuildPieces.SIZED_MIN * 0.5
			var plan := {"form": _mark_form(), "valid": true, "reason": "", "wall": face_wall,
					"start": start, "transform": Transform3D(_grid_frame.basis, start
					+ Vector3.UP * rise)}
			if kind == "stairs" and absf(hit.normal.y) < 0.5:
				# Numa face vertical, o ponto marcado é o topo da escada.
				var out := Vector3(hit.normal.x, 0, hit.normal.z).normalized()
				start = _face_top(hit)
				plan.start = start
				plan.face = out
				plan.transform = Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)),
						start + out * STAIRS_MARK.x - Vector3.UP * STAIRS_MARK.y)
			elif kind == "stairs":
				# Em cima de algo, o ponto marcado é o pé: a escadinha sobe para longe da câmera.
				plan.transform = Transform3D(Basis(Vector3.UP, rig.yaw + PI + turn), start)
			if kind == "stairs":
				# O ponto marcado é a quina da escada, como na escada esticada: a marca fica meia
				# largura para o mesmo lado.
				var climb: Vector3 = plan.transform.basis.z
				plan.transform.origin += climb.cross(Vector3.UP) * stairs_side * STAIRS_MARK.z * 0.5
			if player.global_position.distance_to(start) > REACH:
				plan.valid = false
				plan.reason = "Longe demais"
			return plan
		Drag.LENGTH:
			var stretch := _stretch_point(hit)
			if stretch.is_empty():
				return {"valid": false, "reason": "Mire mais para baixo"}
			var end := _snap_point(stretch[0])
			end.y = _drag_start.y
			var reached_wall: Node3D = stretch[1]
			if kind == "slab" and reached_wall != null:
				end = _past_wall(end, reached_wall)
			if kind == "post" and _drag_wall != null:
				end = _along_face(end, _drag_wall)
			_grid_focus = end
			if kind == "slab":
				return plan_slab(_drag_start, end, height_of(piece))
			if kind == "roof":
				_roof_axis = _camera_axis()
				return plan_roof(_drag_start, end, height_of(piece))
			var span := end - _drag_start
			if span.length() > BuildPieces.SIZED_MAX_LENGTH:
				end = _drag_start + span.normalized() * BuildPieces.SIZED_MAX_LENGTH
			match kind:
				"post":
					return plan_post(_drag_start, end)
				"stairs":
					# Mirando no chão abaixo do começo, a escada desce dele até ali. Começada numa
					# face vertical (o topo), ela só desce.
					var below: bool = not hit.is_empty() \
							and (hit.position as Vector3).y < _drag_start.y - BuildPieces.RISE_MIN
					if below:
						return plan_stairs_down(hit.position)
					if _stairs_face != Vector3.ZERO:
						return {"valid": false, "reason": "Mire no chão, onde a escada termina"}
					var off := _stairs_offset(_drag_start, end, stairs_width)
					var top := _top_ahead(_drag_start + off, end + off)
					return plan_stairs(_drag_start, end, top if top > 0.0
							else clampf(height_of(piece), BuildPieces.RISE_MIN, span.length()))
			return plan_wall(_drag_start, end, height_of(piece))
	_grid_focus = _drag_end
	var height := height_of(piece)
	if kind == "wall" or kind == "stairs":
		var along := _drag_end - _drag_start
		var point: Variant = _aim_on_plane(Plane(along.cross(Vector3.UP).normalized(), _drag_start))
		var low := BuildPieces.SIZED_MIN if kind == "wall" else BuildPieces.RISE_MIN
		if point != null:
			height = clampf((point as Vector3).y - _drag_start.y, low, BuildPieces.SIZED_MAX_HEIGHT)
			if grid:
				height = maxf(snappedf(height, HEIGHT_STEP), low)
			if piece == "wall":
				height = _snap_height(height)
		if kind == "wall":
			return plan_wall(_drag_start, _drag_end, height)
		# A escada acerta o topo da peça à frente, se a mira estiver perto dele.
		var off := _stairs_offset(_drag_start, _drag_end, stairs_width)
		var top := _top_ahead(_drag_start + off, _drag_end + off)
		if top > 0.0 and absf(top - height) < HEIGHT_STEP:
			height = top
		return plan_stairs(_drag_start, _drag_end, height)
	var middle := (_drag_start + _drag_end) * 0.5
	var facing := _camera_ray()[1] as Vector3
	facing.y = 0.0
	var point: Variant = _aim_on_plane(Plane(-facing.normalized(), middle))
	if kind == "roof":
		if point != null:
			height = clampf((point as Vector3).y - _drag_start.y, BuildPieces.SIZED_MIN,
					BuildPieces.SIZED_MAX_HEIGHT)
			if grid:
				height = maxf(snappedf(height, HEIGHT_STEP), BuildPieces.SIZED_MIN)
		return plan_roof(_drag_start, _drag_end, height)
	if kind == "post":
		if point == null:
			return plan_post(_drag_start, _drag_start, height)
		return plan_post_reach((point as Vector3).y - _drag_start.y)
	if point != null:
		height = clampf((point as Vector3).y - _drag_start.y, 0.0, BuildPieces.info(piece).raise)
		if grid:
			height = snappedf(height, LIFT_STEP)
		height = _snap_top(height, middle)
	return plan_slab(_drag_start, _drag_end, height)


## O topo da escada começada na face vertical mirada: o ponto mirado, na lateral de uma fundação
## ou piso subindo para a borda de cima dela; na parede, com a grade, de HEIGHT_STEP em HEIGHT_STEP
## a partir do pé dela.
func _face_top(hit: Dictionary) -> Vector3:
	var top := hit.position as Vector3
	var body := _piece_of(hit.collider)
	if body == null:
		return top
	if BuildPieces.sized_kind(body.get_meta("piece")) == "slab":
		top.y = body.global_position.y
	elif grid:
		var foot := body.global_position.y
		top.y = foot + snappedf(top.y - foot, HEIGHT_STEP)
	return top


## O último passo da escada: a largura, pelo quanto a mira se afasta para o lado do meio dela, no
## chão do pé (com a grade, de meio em meio metro).
func _plan_stairs_width() -> Dictionary:
	_grid_focus = _drag_start
	var width := stairs_width
	var axis := _drag_end - _drag_start
	axis.y = 0.0
	var point: Variant = _aim_on_plane(Plane(Vector3.UP, _drag_start.y))
	if point != null and axis.length() > 0.01:
		# Como o comprimento da parede: do ponto de apoio (a quina) até a mira, para o lado dela.
		var reach := ((point as Vector3) - _drag_start).dot(axis.normalized().cross(Vector3.UP))
		if absf(reach) > 0.05:
			stairs_side = signf(reach)
		width = absf(reach)
		if grid:
			width = snappedf(width, 0.5)
		width = clampf(width, BuildPieces.STAIRS_WIDTH_MIN, BuildPieces.STAIRS_WIDTH_MAX)
	return plan_stairs(_drag_start, _drag_end, _drag_height, width)


## Quanto o meio da escada fica ao lado da linha de `start` a `end`, que é a borda dela (o ponto
## de apoio é a quina): meia largura para o lado escolhido na largura (stairs_side).
func _stairs_offset(start: Vector3, end: Vector3, width: float) -> Vector3:
	var along := end - start
	along.y = 0.0
	if along.length() < 0.01:
		return Vector3.ZERO
	return along.normalized().cross(Vector3.UP) * stairs_side * width * 0.5


## O formato da escada com a largura e os degraus escolhidos.
func _stairs_form(form: Dictionary, width := -1.0) -> Dictionary:
	form.width = stairs_width if width < 0.0 else width
	if stairs_steps > 0:
		form.steps = stairs_steps
	return form


## A marca do começo: a peça escolhida bem pequena.
func _mark_form() -> Dictionary:
	var mark := BuildPieces.SIZED_MIN * 0.5
	match BuildPieces.sized_kind(piece):
		"post":
			return {"length": mark, "upright": is_upright()}
		"stairs":
			return {"length": STAIRS_MARK.x, "height": STAIRS_MARK.y, "width": STAIRS_MARK.z}
		"roof":
			return {"length": mark, "width": mark, "height": mark}
	return {"length": mark, "width": mark, "height": height_of(piece)}


## Até onde a mira estica a peça, no plano do chão do começo: onde ela cruza esse plano, ou onde
## ela bate antes disso (numa parede ou no terreno mais alto), trazido para o plano. Devolve
## [ponto, parede mirada ou null], ou vazio se a mira não chega ao plano.
func _stretch_point(hit: Dictionary) -> Array:
	var plane := Plane(Vector3.UP, _drag_start.y)
	var crossing: Variant = _aim_on_plane(plane)
	var eye: Vector3 = _camera_ray()[0]
	if not hit.is_empty() and (crossing == null
			or eye.distance_to(hit.position) < eye.distance_to(crossing)):
		return [plane.project(hit.position), _aimed_wall(hit)]
	if crossing == null:
		return []
	return [crossing, null]


## A parede (de tamanho livre) sob a mira, ou null.
func _aimed_wall(hit: Dictionary) -> Node3D:
	if hit.is_empty():
		return null
	var aimed := _piece_of(hit.collider)
	if aimed != null and aimed.get_meta("piece") == "wall":
		return aimed
	return null


## A placa esticada até uma parede passa para a face de lá dela (o lado oposto ao canto marcado),
## para o piso cobrir o topo da parede, e não para além das pontas. Se o canto marcado está na
## própria parede, fica onde está.
func _past_wall(point: Vector3, wall: Node3D) -> Vector3:
	var place := wall.global_transform
	var local := place.affine_inverse() * point
	var start := place.affine_inverse() * _drag_start
	var face := BuildPieces.THICK * 0.5
	if absf(start.z) <= face + 0.01:
		return point
	local.z = -signf(start.z) * face
	var reach := BuildPieces.sized_length(wall.get_meta("form")) * 0.5 + face
	local.x = clampf(local.x, -reach, reach)
	var moved := place * local
	moved.y = point.y
	return moved


## O canto do piso (ou o pilar) na face mirada da parede: rente à face do lado de `aimed`, mais
## `out` para fora dela, sem passar das pontas, na altura mirada (com a grade, de HEIGHT_STEP em
## HEIGHT_STEP a partir do pé da parede).
func _onto_face(point: Vector3, wall: Node3D, aimed: Vector3, out := 0.0) -> Vector3:
	var place := wall.global_transform
	var local := place.affine_inverse() * point
	var aimed_local := place.affine_inverse() * aimed
	var face := BuildPieces.THICK * 0.5
	var form: Dictionary = wall.get_meta("form")
	var reach := BuildPieces.sized_length(form) * 0.5 + face
	local.x = clampf(local.x, -reach, reach)
	local.z = signf(aimed_local.z) * (face + out)
	local.y = snappedf(aimed_local.y, HEIGHT_STEP) if grid else aimed_local.y
	local.y = clampf(local.y, 0.0, BuildPieces.sized_height("wall", form))
	return place * local


## A ponta da viga que começou na face de `wall`, trazida para a linha rente à face, sem passar das
## pontas da parede.
func _along_face(point: Vector3, wall: Node3D) -> Vector3:
	var place := wall.global_transform
	var local := place.affine_inverse() * point
	var start := place.affine_inverse() * _drag_start
	var reach := BuildPieces.sized_length(wall.get_meta("form")) * 0.5 + BuildPieces.THICK * 0.5
	local.x = clampf(local.x, -reach, reach)
	local.y = start.y
	local.z = start.z
	return place * local


## A grade em que a peça de tamanho livre encaixa: a da peça mirada ou perto da mira, ou uma nova
## com a origem no ponto mirado, virada para a câmera (mais o giro da tecla). A parede (e o oitão)
## pode ter sido esticada em qualquer ângulo: a grade segue ela, a partir de uma ponta, para o piso
## e as outras peças ficarem no ângulo dela.
func _sized_frame(hit: Dictionary) -> Transform3D:
	var host := _frame_owner(hit.collider)
	if host == null:
		host = _nearest_piece(hit.position)
	if host != null and BuildPieces.sized_kind(host.get_meta("piece")) == "wall":
		var half := BuildPieces.sized_length(host.get_meta("form")) * 0.5
		return Transform3D(host.global_transform.basis, host.global_transform * Vector3(-half, 0, 0))
	if host != null:
		return host.get_meta("frame")
	return Transform3D(Basis(Vector3.UP, rig.yaw + PI + turn), hit.position)


## Onde fica a ponta ou o canto mirado: na ponta de outra parede (ou no canto de outra placa), se
## estiver perto; senão, com a grade ligada, no ponto da grade mais perto (na altura mirada). Na
## borda de fora de uma fundação ou piso, a ponta da parede recua meia parede para dentro, para a
## face de fora ficar rente à borda.
func _snap_point(point: Vector3) -> Vector3:
	var snapped := _snap_end(point)
	if snapped != point:
		return snapped
	if grid:
		var local := _grid_frame.affine_inverse() * point
		local.x = snappedf(local.x, GRID_STEP)
		local.z = snappedf(local.z, GRID_STEP)
		var on_grid := _grid_frame * local
		on_grid.y = point.y
		point = on_grid
	if BuildPieces.sized_kind(piece) == "wall":
		return _inset_on_base(point)
	return point


## A ponta recolhida para dentro da base (fundação ou piso) em cujo topo ela está: em cada eixo
## em que fica na borda (até meia parede para dentro ou BASE_EDGE para fora) e do outro lado não
## há outra base no mesmo nível. Na divisa entre duas bases, a parede fica em cima da linha.
func _inset_on_base(point: Vector3) -> Vector3:
	var base := _base_under(point, BASE_EDGE)
	if base == null:
		return point
	var place := base.global_transform
	var local := place.affine_inverse() * point
	var half := BuildPieces.base_footprint(base.get_meta("piece"), base.get_meta("form")) * 0.5
	var inner := BuildPieces.THICK * 0.5
	for axis: int in [0, 2]:
		var edge := half.x if axis == 0 else half.y
		if absf(local[axis]) < edge - inner - 0.01:
			continue
		var side := signf(local[axis])
		var beyond := local
		beyond[axis] = side * (edge + BASE_EDGE)
		if _base_under(place * beyond, 0.0) == null:
			local[axis] = side * (edge - inner)
	return place * local


## A fundação ou o piso com o topo na altura de `point` e o ponto em cima dele (com a folga
## `margin` para fora da borda), ou null.
func _base_under(point: Vector3, margin: float) -> Node3D:
	for body: Node3D in _pieces.get_children():
		if body.is_queued_for_deletion() or not BASES.has(body.get_meta("piece")):
			continue
		var local := body.global_transform.affine_inverse() * point
		var half := BuildPieces.base_footprint(body.get_meta("piece"), body.get_meta("form")) * 0.5
		if absf(local.y) < 0.05 and absf(local.x) <= half.x + margin + 0.001 \
				and absf(local.z) <= half.y + margin + 0.001:
			return body
	return null


## A parede de `start` a `end` com a altura dada: onde fica, o formato e se pode ir.
func plan_wall(start: Vector3, end: Vector3, height: float) -> Dictionary:
	var span := end - start
	var plan := {"form": {"length": maxf(span.length(), BuildPieces.SIZED_MIN * 0.5),
			"height": height}}
	var basis := Basis(Vector3.UP, atan2(-span.z, span.x)) if span.length() > 0.01 \
			else Basis(Vector3.UP, rig.yaw)
	plan.transform = Transform3D(basis, (start + end) * 0.5)
	var reason := ""
	if span.length() < BuildPieces.SIZED_MIN:
		reason = "Estique mais (mínimo %s m)" % _meters(BuildPieces.SIZED_MIN)
	return _check_sized(plan, reason, span.length() * 0.5)


## O piso ou a fundação com os cantos opostos `corner` e `opposite`, alinhado à grade da
## construção, com o topo da fundação `height` acima deles.
func plan_slab(corner: Vector3, opposite: Vector3, height: float) -> Dictionary:
	var local := _grid_frame.basis.inverse() * (opposite - corner)
	var length := minf(absf(local.x), BuildPieces.SIZED_MAX_LENGTH)
	var width := minf(absf(local.z), BuildPieces.SIZED_MAX_LENGTH)
	local = Vector3(signf(local.x) * length, 0.0, signf(local.z) * width)
	if piece == "floor":
		local = _trim_on_walls(corner, local)
		length = absf(local.x)
		width = absf(local.z)
	var middle := corner + _grid_frame.basis * local * 0.5
	var form := {"length": maxf(length, BuildPieces.SIZED_MIN * 0.5),
			"width": maxf(width, BuildPieces.SIZED_MIN * 0.5)}
	if piece == "floor":
		form.across = floor_across
	if BuildPieces.raises(piece):
		form.height = height
		middle.y += height
	var plan := {"form": form, "transform": Transform3D(_grid_frame.basis, middle)}
	var reason := ""
	if minf(length, width) < BuildPieces.SIZED_MIN:
		reason = "Estique mais (mínimo %s m de cada lado)" % _meters(BuildPieces.SIZED_MIN)
	return _check_sized(plan, reason, Vector2(length, width).length() * 0.5)


## O piso esticado por dentro de uma parede para rente à face dela do lado do canto marcado, para
## não ficar vão entre os dois nem um dentro do outro. Vale para as paredes alinhadas à grade que
## atravessam a grossura do piso (o piso por cima do topo delas não é cortado). `size` é o canto
## oposto, no espaço da grade a partir de `corner`; devolve ele cortado.
func _trim_on_walls(corner: Vector3, size: Vector3) -> Vector3:
	var inverse := _grid_frame.basis.inverse()
	var top := corner.y
	for body: Node3D in _pieces.get_children():
		if body.is_queued_for_deletion() or body.get_meta("piece") != "wall":
			continue
		var form: Dictionary = body.get_meta("form")
		var foot := body.global_position.y
		if foot >= top - 0.01 \
				or foot + BuildPieces.sized_height("wall", form) <= top - BuildPieces.FLOOR_THICK + 0.01:
			continue
		var along := inverse * body.global_transform.basis.x
		var at := inverse * (body.global_position - corner)
		var half := BuildPieces.sized_length(form) * 0.5 + BuildPieces.THICK * 0.5
		var face := BuildPieces.THICK * 0.5
		# A parede ao longo do X corta o piso no Z, e a ao longo do Z, no X.
		var cut := 2 if absf(along.x) > 0.99 else (0 if absf(along.z) > 0.99 else -1)
		if cut == -1:
			continue
		var side := 2 - cut
		var wall_min := Vector2(at[side] - half, at[cut] - face)
		var wall_max := Vector2(at[side] + half, at[cut] + face)
		var rect_min := Vector2(minf(0.0, size[side]), minf(0.0, size[cut]))
		var rect_max := Vector2(maxf(0.0, size[side]), maxf(0.0, size[cut]))
		if wall_max.x <= rect_min.x + 0.01 or wall_min.x >= rect_max.x - 0.01 \
				or wall_max.y <= rect_min.y + 0.01 or wall_min.y >= rect_max.y - 0.01:
			continue
		if wall_min.y >= 0.0:
			size[cut] = minf(size[cut], wall_min.y)
		elif wall_max.y <= 0.0:
			size[cut] = maxf(size[cut], wall_max.y)
	return size


## O telhado com os cantos opostos `corner` e `opposite` (no beiral), alinhado à grade da
## construção, subindo `height` para o lado de _roof_rise().
func plan_roof(corner: Vector3, opposite: Vector3, height: float) -> Dictionary:
	var local := _grid_frame.basis.inverse() * (opposite - corner)
	var size_x := minf(absf(local.x), BuildPieces.SIZED_MAX_LENGTH)
	var size_z := minf(absf(local.z), BuildPieces.SIZED_MAX_LENGTH)
	local = Vector3(signf(local.x) * size_x, 0.0, signf(local.z) * size_z)
	var middle := corner + _grid_frame.basis * local * 0.5
	var rise := _roof_rise()
	# A subida segue um eixo da grade: o beiral (o comprimento) fica no outro.
	var rises_along_z := absf((_grid_frame.basis.inverse() * rise).z) > 0.5
	var mark := BuildPieces.SIZED_MIN * 0.5
	var form := {"length": maxf(size_x if rises_along_z else size_z, mark),
			"width": maxf(size_z if rises_along_z else size_x, mark), "height": height}
	var plan := {"form": form,
			"transform": Transform3D(Basis(Vector3.UP, atan2(rise.x, rise.z)), middle)}
	var reason := ""
	if minf(size_x, size_z) < BuildPieces.SIZED_MIN:
		reason = "Estique mais (mínimo %s m de cada lado)" % _meters(BuildPieces.SIZED_MIN)
	return _check_sized(plan, reason, Vector2(size_x, size_z).length() * 0.5)


## Mirando num telhado pronto: o lado mais perto do ponto mirado fica marcado, para o clique pegar.
## "edge" é [eixo do telhado (0 no X, 2 no Z), sinal, altura do plano em que a mira estica].
func _expand_offer(roof: Node3D, point: Vector3) -> Dictionary:
	var place := roof.global_transform
	var form: Dictionary = roof.get_meta("form")
	var local := place.affine_inverse() * point
	var half_x := BuildPieces.sized_length(form) * 0.5
	var half_z := BuildPieces.sized_width(form) * 0.5
	var axis := 0 if absf(local.x) / half_x > absf(local.z) / half_z else 2
	var side := signf(local[axis]) if local[axis] != 0.0 else 1.0
	var mark := _edge_mark(roof, axis, side, local)
	return {"valid": true, "reason": "", "expand_from": roof, "form": form,
			"edge": [axis, side, point.y], "mesh": mark[0], "transform": mark[1]}


## Uma barra em cima do lado do telhado que o clique pega: [malha, onde fica]. Nas laterais da
## cumeeira, a barra fica na água em que a mira está.
func _edge_mark(roof: Node3D, axis: int, side: float, local: Vector3) -> Array:
	var form: Dictionary = roof.get_meta("form")
	var half_x := BuildPieces.sized_length(form) * 0.5 + BuildPieces.OVERHANG
	var half_z := BuildPieces.sized_width(form) * 0.5
	var height := BuildPieces.sized_height(roof.get_meta("piece"), form)
	var ridge: bool = BuildPieces.info(roof.get_meta("piece")).has("ridge")
	var a: Vector3
	var b: Vector3
	if axis == 2:
		var y := 0.0
		if side > 0.0:
			y = BuildPieces.ridge_front(form) if ridge else height
		a = Vector3(-half_x, y, side * half_z)
		b = Vector3(half_x, y, side * half_z)
	elif not ridge:
		a = Vector3(side * half_x, 0, -half_z)
		b = Vector3(side * half_x, height, half_z)
	else:
		var water := signf(local.z) if local.z != 0.0 else 1.0
		a = Vector3(side * half_x, BuildPieces.ridge_front(form) if water > 0.0 else 0.0,
				water * half_z)
		b = Vector3(side * half_x, height, 0)
	var along := (b - a).normalized()
	var across := Vector3.UP.cross(along).normalized()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.45, 0.45, a.distance_to(b) + 0.45)
	var basis := Basis(across, along.cross(across), along)
	var middle := (a + b) * 0.5 + Vector3.UP * BuildPieces.ROOF_THICK
	return [mesh, roof.global_transform * Transform3D(basis, middle)]


## O lado pego do telhado sendo expandido, até onde a mira chega no plano dele (com a grade, de
## meio em meio metro).
func _plan_expand() -> Dictionary:
	var place := _expanding.global_transform
	var form: Dictionary = _expanding.get_meta("form")
	var size := BuildPieces.sized_length(form) if _expand_axis == 0 \
			else BuildPieces.sized_width(form)
	var change := 0.0
	var point: Variant = _aim_on_plane(Plane(Vector3.UP, _expand_y))
	if point != null:
		var local := place.affine_inverse() * (point as Vector3)
		change = local[_expand_axis] * _expand_side - size * 0.5
		if grid:
			change = snappedf(change, 0.5)
	return plan_expand(_expanding, _expand_axis, _expand_side, change, _expand_rise)


## O telhado `roof` com o lado `axis`/`side` movido `change` metros para fora (para dentro, se
## negativo). O lado oposto fica parado; ao longo da subida a inclinação fica a mesma, então a
## altura muda junto (e, puxando o beiral de uma água, ele desce). Depois o lado pego sobe `rise`
## metros: o lado de cima sobe o topo (com o beiral no lugar); o beiral sobe só ele (com o topo ou
## a cumeeira e o outro beiral no lugar); a lateral sobe o telhado inteiro.
func plan_expand(roof: Node3D, axis: int, side: float, change: float, rise := 0.0) -> Dictionary:
	var id: String = roof.get_meta("piece")
	var form: Dictionary = (roof.get_meta("form") as Dictionary).duplicate()
	var place := roof.global_transform
	var size := BuildPieces.sized_length(form) if axis == 0 else BuildPieces.sized_width(form)
	change = clampf(change, BuildPieces.SIZED_MIN - size, BuildPieces.SIZED_MAX_LENGTH - size)
	var shift := Vector3.ZERO
	shift[axis] = side * change * 0.5
	if axis == 0:
		form.length = size + change
	else:
		var ridge: bool = BuildPieces.info(id).has("ridge")
		var run := size * (0.5 if ridge else 1.0)
		var old_height := BuildPieces.sized_height(id, form)
		var slope := old_height / run
		form.width = size + change
		form.height = slope * (size + change) * (0.5 if ridge else 1.0)
		if ridge:
			# Cada água da cumeeira fica na inclinação dela.
			var front_slope := (old_height - BuildPieces.ridge_front(form)) / run
			form.front = form.height - front_slope * (size + change) * 0.5
		elif side < 0.0:
			shift.y = -slope * change
	var height := BuildPieces.sized_height(id, form)
	var front := BuildPieces.ridge_front(form)
	match _expand_part(id, axis, side):
		"top":
			height = clampf(height + rise, BuildPieces.SIZED_MIN, BuildPieces.SIZED_MAX_HEIGHT)
		"eave":
			# O beiral de trás é a origem: sobe ela, e a cumeeira e o beiral da frente ficam.
			rise = clampf(rise, height - BuildPieces.SIZED_MAX_HEIGHT, height - BuildPieces.SIZED_MIN)
			height -= rise
			front -= rise
			shift.y += rise
		"front_eave":
			front = clampf(front + rise, height - BuildPieces.SIZED_MAX_HEIGHT,
					height - BuildPieces.SIZED_MIN)
		_:
			shift.y += rise
	form.height = height
	if BuildPieces.info(id).has("ridge"):
		form.front = front
	var plan := {"form": form, "transform": Transform3D(place.basis, place * shift), "expand": roof}
	var reason := _blocker(plan.transform, form, roof)
	var span := Vector2(BuildPieces.sized_length(form), BuildPieces.sized_width(form)).length()
	if reason == "" and player.global_position.distance_to(plan.transform.origin) \
			> REACH + span * 0.5:
		reason = "Longe demais"
	if reason == "" and not _expand_lacking(roof, form).is_empty():
		reason = "Falta material"
	plan.valid = reason == ""
	plan.reason = reason
	return plan


## Qual parte do telhado o lado pego mexe na altura: "top" (o lado de cima de uma água), "eave" (o
## beiral de trás, a origem), "front_eave" (o beiral da frente da cumeeira) ou "side" (a lateral, ao
## longo da subida: o telhado inteiro).
static func _expand_part(id: String, axis: int, side: float) -> String:
	if axis == 0:
		return "side"
	if side < 0.0:
		return "eave"
	return "front_eave" if BuildPieces.info(id).has("ridge") else "top"


## O que as teclas de altura mexem no telhado pego, para o painel.
func expand_height_text() -> String:
	match _expand_part(_expanding.get_meta("piece"), _expand_axis, _expand_side):
		"top":
			return "altura do topo"
		"eave", "front_eave":
			return "altura deste beiral"
	return "altura do telhado inteiro"


## O que falta no inventário para pagar a diferença do telhado maior.
func _expand_lacking(roof: Node3D, form: Dictionary) -> Dictionary:
	var lacking := {}
	if Crafting.creative:
		return lacking
	var price := BuildPieces.cost(roof.get_meta("piece"), roof.get_meta("material"), form)
	var paid: Dictionary = roof.get_meta("paid")
	for id: String in price:
		var short: int = price[id] - paid.get(id, 0) - inventory.count_of(id)
		if short > 0:
			lacking[id] = short
	return lacking


## Confirma o telhado expandido: paga a diferença (ou devolve, se encolheu) e refaz a peça.
func _finish_expand() -> void:
	if not target.get("valid", false) or not target.has("expand"):
		_shake_ghost()
		return
	var roof := _expanding
	if not Crafting.creative:
		var price := BuildPieces.cost(roof.get_meta("piece"), roof.get_meta("material"),
				target.form)
		var paid: Dictionary = roof.get_meta("paid")
		for id: String in price:
			var more: int = price[id] - paid.get(id, 0)
			if more > 0:
				var taken := inventory.remove(id, more)
				assert(taken, "Material sumiu ao expandir o telhado: %s" % id)
			elif more < 0:
				inventory.add(id, -more)
		roof.set_meta("paid", price)
	roof.set_meta("form", target.form)
	roof.global_transform = target.transform
	_refill(roof)
	_fit_walls()
	_expanding = null
	selection_changed.emit()
	_puff(roof.global_position, BuildPieces.TONES[roof.get_meta("material")].main, 14)


## Para de expandir o telhado sem mudar nada.
func _stop_expanding() -> void:
	if _expanding == null:
		return
	if is_instance_valid(_expanding):
		(_expanding.get_node("Visual") as Node3D).visible = true
	_expanding = null
	selection_changed.emit()


## Algum telhado pronto está sendo expandido (o painel mostra as teclas da altura).
func expanding() -> bool:
	return _expanding != null


## O eixo da grade da construção (no espaço dela) mais perto da frente da câmera, no chão.
func _camera_axis() -> Vector3:
	var forward := _grid_frame.basis.inverse() * (_camera_ray()[1] as Vector3)
	if absf(forward.x) > absf(forward.z):
		return Vector3(1.0 if forward.x > 0.0 else -1.0, 0, 0)
	return Vector3(0, 0, 1.0 if forward.z > 0.0 else -1.0)


## Para onde o telhado sobe, no mundo.
func _roof_rise() -> Vector3:
	return _grid_frame.basis * (Basis(Vector3.UP, _roof_turn * PI * 0.5) * _roof_axis)


## O pilar em pé que vai do ponto marcado até `reach` acima dele (para cima) ou abaixo (para
## baixo, pendurado embaixo de uma peça, com o pé no chão se chegar perto dele). Com a grade, a
## altura anda de HEIGHT_STEP em HEIGHT_STEP.
func plan_post_reach(reach: float) -> Dictionary:
	var height := clampf(absf(reach), BuildPieces.SIZED_MIN, BuildPieces.SIZED_MAX_HEIGHT)
	if grid:
		height = maxf(snappedf(height, HEIGHT_STEP), BuildPieces.SIZED_MIN)
	if reach >= 0.0:
		return plan_post(_drag_start, _drag_start, _snap_post_top(height))
	height = _snap_post_ground(height)
	var foot := _drag_start - Vector3.UP * height
	return plan_post(foot, foot, height)


## A altura do pilar que desce do ponto marcado com o pé no chão (ou no topo da peça embaixo),
## se ficar a até HEIGHT_STEP dele.
func _snap_post_ground(height: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(_drag_start - Vector3.UP * 0.05,
			_drag_start - Vector3.UP * (BuildPieces.SIZED_MAX_HEIGHT + 0.5),
			1 | BuildPieces.PIECE_LAYER, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return height
	var depth: float = _drag_start.y - hit.position.y
	if absf(depth - height) < HEIGHT_STEP and depth >= BuildPieces.SIZED_MIN:
		return depth
	return height


## O pilar: em pé, no pé `start` com a altura `height`; deitado (a viga), de `start` a `end`.
func plan_post(start: Vector3, end: Vector3, height := 0.0) -> Dictionary:
	if is_upright():
		var standing := {"form": {"length": height, "upright": true},
				"transform": Transform3D(_grid_frame.basis, start)}
		return _check_sized(standing, "", 0.0)
	var span := end - start
	var plan := {"form": {"length": maxf(span.length(), BuildPieces.SIZED_MIN * 0.5),
			"upright": false}}
	var basis := Basis(Vector3.UP, atan2(-span.z, span.x)) if span.length() > 0.01 \
			else _grid_frame.basis
	plan.transform = Transform3D(basis, (start + end) * 0.5)
	var reason := ""
	if span.length() < BuildPieces.SIZED_MIN:
		reason = "Estique mais (mínimo %s m)" % _meters(BuildPieces.SIZED_MIN)
	return _check_sized(plan, reason, span.length() * 0.5)


## A escada com a quina do pé em `start`, subindo até `end` (no chão) e `rise` acima do pé, com a
## largura `width` (ou a escolhida) para o lado stairs_side da linha de `start` a `end`.
func plan_stairs(start: Vector3, end: Vector3, rise: float, width := -1.0) -> Dictionary:
	var span := end - start
	span.y = 0.0
	var run := span.length()
	var basis := Basis(Vector3.UP, atan2(span.x, span.z)) if run > 0.01 else _grid_frame.basis
	var form := _stairs_form({"length": maxf(run, BuildPieces.SIZED_MIN * 0.5), "height": rise},
			width)
	var off := _stairs_offset(start, end, BuildPieces.stairs_width(form))
	var plan := {"form": form, "transform": Transform3D(basis, start + off), "edge": [start, end]}
	var reason := ""
	if run < 1.0:
		reason = "Estique mais (mínimo 1 m)"
	elif run > BuildPieces.SIZED_MAX_LENGTH + 0.01:
		reason = "Longa demais (até %s m)" % _meters(BuildPieces.SIZED_MAX_LENGTH)
	elif rise < BuildPieces.RISE_MIN:
		reason = "Baixa demais (mínimo %s m)" % _meters(BuildPieces.RISE_MIN)
	elif rise > run + 0.01:
		reason = "Íngreme demais: até 45° (estique mais ou baixe a altura)"
	return _check_sized(plan, reason, run)


## A escada que desce do ponto marcado (no alto) até o chão mirado em `ground`. Começando no topo
## de uma fundação ou piso, ela sai reta da borda dele do lado da mira, com o topo rente à borda,
## na altura do topo; o pé fica no chão, na distância mirada da borda (com a grade, de GRID_STEP em
## GRID_STEP). Sem base embaixo do começo, vai do começo direto ao ponto mirado.
func plan_stairs_down(ground: Vector3) -> Dictionary:
	var top := _drag_start
	var foot := _snap_point(ground)
	foot.y = ground.y
	var base := _base_under(_drag_start, BASE_EDGE)
	if _stairs_face != Vector3.ZERO:
		# Começada numa face vertical: sai reta dela, até a distância mirada.
		var run := (ground - top).dot(_stairs_face)
		if grid:
			run = snappedf(run, GRID_STEP)
		foot = top + _stairs_face * run
		foot.y = ground.y
	elif base != null:
		var place := base.global_transform
		var start := place.affine_inverse() * _drag_start
		var aimed := place.affine_inverse() * ground
		var half := BuildPieces.base_footprint(base.get_meta("piece"), base.get_meta("form")) * 0.5
		var beyond_x := absf(aimed.x) - half.x
		var beyond_z := absf(aimed.z) - half.y
		var axis := 0 if beyond_x > beyond_z else 2
		var edge := half.x if axis == 0 else half.y
		var run := maxf(beyond_x, beyond_z)
		if grid:
			run = snappedf(run, GRID_STEP)
		var side := signf(aimed[axis])
		start.y = 0.0
		start[axis] = side * edge
		top = place * start
		var out := start
		out[axis] = side * (edge + run)
		foot = place * out
		foot.y = ground.y
	var plan := plan_stairs(foot, Vector3(top.x, foot.y, top.z), top.y - foot.y)
	plan.down = true
	if plan.reason.begins_with("Íngreme"):
		plan.reason = "Íngreme demais: mire mais longe da borda (até 45°)"
	return plan


## Quanto o topo da peça logo depois de `end` (na direção de `start` para `end`) fica acima de
## `start`, ou -1 sem peça ali.
func _top_ahead(start: Vector3, end: Vector3) -> float:
	var ahead := end - start
	ahead.y = 0.0
	if ahead.length() < 0.01:
		return -1.0
	var probe := end + ahead.normalized() * 0.3
	var query := PhysicsRayQueryParameters3D.create(
			probe + Vector3.UP * (BuildPieces.SIZED_MAX_HEIGHT + 0.5),
			probe + Vector3.UP * BuildPieces.RISE_MIN, BuildPieces.PIECE_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return -1.0
	return hit.position.y - start.y


## O resto da conferência da peça de tamanho livre: bloqueio, alcance (até o meio dela, mais
## `half_span`) e material. A grade dela é a da construção, com a grade ligada.
func _check_sized(plan: Dictionary, reason: String, half_span: float) -> Dictionary:
	plan.frame = _grid_frame if grid or BuildPieces.sized_kind(piece) == "slab" else plan.transform
	if BuildPieces.sized_kind(piece) == "slab":
		# O nível da grade da placa é o topo dela, onde as outras peças pisam.
		plan.frame.origin.y = plan.transform.origin.y
	if reason == "":
		reason = _blocker(plan.transform, plan.form)
	if reason == "" and player.global_position.distance_to(plan.transform.origin) \
			> REACH + half_span:
		reason = "Longe demais"
	if reason == "" and not _missing(plan.form).is_empty():
		reason = "Falta material"
	plan.valid = reason == ""
	plan.reason = reason
	return plan


## O clique na peça de tamanho livre: marca o começo, fixa o tamanho ou coloca. Fixando o tamanho
## com algo no caminho ou sem material, ainda pode seguir: a altura muda as duas coisas.
func _advance_drag() -> void:
	if _expanding != null:
		_finish_expand()
		return
	if target.has("expand_from"):
		_expanding = target.expand_from
		_expand_axis = target.edge[0]
		_expand_side = target.edge[1]
		_expand_y = target.edge[2]
		_expand_rise = 0.0
		# Enquanto estica, só o fantasma do telhado novo aparece.
		(_expanding.get_node("Visual") as Node3D).visible = false
		selection_changed.emit()
		return
	var steps := _drag_steps()
	if drag == steps[-1]:
		_finish_sized()
		return
	match drag:
		Drag.START:
			if not target.get("valid", false):
				_shake_ghost()
				return
			_drag_start = _drag_start_of(target)
			_drag_end = _drag_start
			_drag_wall = target.get("wall")
			_going_down = false
			_stairs_face = target.get("face", Vector3.ZERO)
		Drag.LENGTH:
			var stretched: bool = target.has("transform") and not target.reason.begins_with("Estique")
			if not stretched or (piece == "stairs" and _misshapen(target)):
				_shake_ghost()
				return
			if target.get("down", false):
				# A escada que desce já tem a altura (do alto até o chão): passa direto à largura,
				# com o pé no chão.
				_down_from = _drag_start
				_going_down = true
				_drag_start = target.edge[0]
				_drag_end = target.edge[1]
				_drag_height = BuildPieces.sized_height(piece, target.form)
				drag = Drag.WIDTH
				return
			var length := BuildPieces.sized_length(target.form)
			match BuildPieces.sized_kind(piece):
				"wall":
					_drag_end = _drag_start + target.transform.basis.x * length
				"stairs":
					_drag_end = _drag_start + target.transform.basis.z * length
				_:
					_drag_end = _drag_start + (target.transform.origin - _drag_start) * 2.0
					_drag_end.y = _drag_start.y
		Drag.HEIGHT:
			# A altura da escada fica; a largura não muda o formato dela.
			if not target.has("transform") or _misshapen(target):
				_shake_ghost()
				return
			_drag_height = BuildPieces.sized_height(piece, target.form)
	drag = steps[steps.find(drag) + 1]


## A escada com a forma errada (curta, longa, baixa ou íngreme demais), que a largura não conserta.
static func _misshapen(plan: Dictionary) -> bool:
	for start: String in ["Estique", "Longa", "Baixa", "Íngreme"]:
		if plan.reason.begins_with(start):
			return true
	return false


## O ponto marcado no começo: a ponta da parede, ou o canto da placa (no pé da fundação).
func _drag_start_of(plan: Dictionary) -> Vector3:
	if plan.has("start"):
		return plan.start
	var start: Vector3 = plan.transform.origin
	if BuildPieces.raises(piece):
		start.y -= BuildPieces.sized_height(piece, plan.form)
	return start


func _finish_sized() -> void:
	if not target.get("valid", false):
		_shake_ghost()
		return
	if BuildPieces.sized_kind(piece) != "post":
		_heights[piece] = BuildPieces.sized_height(piece, target.form)
	elif is_upright():
		_heights[piece] = BuildPieces.sized_length(target.form)
	_place()
	if piece == "stairs":
		# A próxima escada começa de novo com a largura, os degraus e o lado padrão.
		stairs_width = BuildPieces.STAIRS_WIDTH
		stairs_steps = 0
		stairs_side = 1.0
	drag = Drag.START
	_going_down = false


## As pontas das paredes já colocadas (embaixo e em cima) ou os cantos do topo das placas, para
## a peça de tamanho livre do mesmo jeito encaixar nelas. O pilar encaixa nas pontas dos outros
## pilares e nas pontas de cima das paredes.
func _sized_ends() -> PackedVector3Array:
	var kind := BuildPieces.sized_kind(piece)
	var ends := PackedVector3Array()
	for body: Node3D in _pieces.get_children():
		var id: String = body.get_meta("piece")
		var body_kind := BuildPieces.sized_kind(id)
		if body.is_queued_for_deletion() or body_kind == "":
			continue
		var place := body.global_transform
		var piece_form: Dictionary = body.get_meta("form")
		var half := BuildPieces.sized_length(piece_form) * 0.5
		if body_kind == "wall" and (kind == "wall" or kind == "post"):
			var top := BuildPieces.sized_height(id, piece_form)
			for x: float in [-half, half]:
				# O oitão termina em ponta: só as pontas de baixo.
				var heights: Array = [0.0, top] if kind == "wall" else [top]
				if id == "gable":
					heights = [0.0] if kind == "wall" else []
				for y: float in heights:
					ends.append(place * Vector3(x, y, 0))
		elif body_kind == "roof" and kind == "roof":
			var span := BuildPieces.sized_width(piece_form) * 0.5
			for x: float in [-half, half]:
				for z: float in [-span, span]:
					ends.append(place * Vector3(x, 0, z))
		elif body_kind == "slab" and kind == "slab":
			var side := BuildPieces.sized_width(piece_form) * 0.5
			for x: float in [-half, half]:
				for z: float in [-side, side]:
					ends.append(place * Vector3(x, 0, z))
		elif body_kind == "post" and kind == "post":
			if BuildPieces.is_upright(id, piece_form):
				ends.append_array([place.origin, place * Vector3(0, half * 2.0, 0)])
				continue
			var side := BuildPieces.section(id)
			for x: float in [-half, half]:
				for y: float in [0.0, side]:
					ends.append(place * Vector3(x, y, 0))
	if piece == "floor" or kind == "roof":
		# O piso e o telhado também encaixam nas quinas de fora do topo das paredes (o piso apoiado
		# por cima), para cobri-las rente.
		var face := BuildPieces.THICK * 0.5
		for body: Node3D in _pieces.get_children():
			if body.is_queued_for_deletion() or body.get_meta("piece") != "wall":
				continue
			var piece_form: Dictionary = body.get_meta("form")
			var reach := BuildPieces.sized_length(piece_form) * 0.5 + face
			var top := BuildPieces.sized_height("wall", piece_form)
			if piece == "floor":
				top += BuildPieces.FLOOR_THICK
			for x: float in [-reach, reach]:
				for z: float in [-face, face]:
					ends.append(body.global_transform * Vector3(x, top, z))
	return ends


## A ponta mais perto de `point` (até END_SNAP), ou o próprio ponto.
func _snap_end(point: Vector3) -> Vector3:
	var best := point
	var best_distance := END_SNAP
	for end in _sized_ends():
		var distance := end.distance_to(point)
		if distance < best_distance:
			best = end
			best_distance = distance
	return best


## A altura de uma parede que encosta no começo ou no fim, se estiver perto.
func _snap_height(height: float) -> float:
	for body: Node3D in _pieces.get_children():
		if body.is_queued_for_deletion() or body.get_meta("piece") != "wall":
			continue
		var piece_form: Dictionary = body.get_meta("form")
		var half := BuildPieces.sized_length(piece_form) * 0.5
		var other := BuildPieces.sized_height("wall", piece_form)
		for x: float in [-half, half]:
			var end := body.global_transform * Vector3(x, 0, 0)
			var touches := end.distance_to(_drag_start) < 0.05 or end.distance_to(_drag_end) < 0.05
			if touches and absf(other - height) < HEIGHT_SNAP:
				return other
	return height


## A altura do pilar em pé com o topo no topo de uma parede perto (até TOP_SNAP), se ficar a até
## HEIGHT_SNAP.
func _snap_post_top(height: float) -> float:
	for body: Node3D in _pieces.get_children():
		if body.is_queued_for_deletion() or body.get_meta("piece") != "wall" \
				or body.global_position.distance_to(_drag_start) > TOP_SNAP:
			continue
		var top := body.global_position.y + BuildPieces.sized_height("wall", body.get_meta("form"))
		if absf(top - _drag_start.y - height) < HEIGHT_SNAP:
			return top - _drag_start.y
	return height


## A altura da fundação com o topo no nível de outra base perto (até TOP_SNAP do meio dela), se
## ficar a até HEIGHT_SNAP.
func _snap_top(height: float, middle: Vector3) -> float:
	for body: Node3D in _pieces.get_children():
		if body.is_queued_for_deletion() or not BASES.has(body.get_meta("piece")) \
				or body.global_position.distance_to(middle) > TOP_SNAP:
			continue
		var other := body.global_position.y - _drag_start.y
		if other >= 0.0 and absf(other - height) < HEIGHT_SNAP:
			return other
	return height


## Antes do primeiro clique, o vão no tamanho padrão na parede mirada (ou o vão aberto sob a
## mira, para fechar); depois, o vão do canto marcado, esticado com a mira no plano da parede.
func _plan_opening(hit: Dictionary) -> Dictionary:
	if _opening_wall != null and _opening_wall.is_queued_for_deletion():
		_opening_wall = null
	var kind: String = BuildPieces.info(piece).opening
	if _opening_wall != null:
		var place := _opening_wall.global_transform
		var on_wall: Variant = _aim_on_plane(Plane(place.basis.z, place.origin))
		if on_wall == null:
			return {"valid": false, "reason": "Mire na parede"}
		var local := place.affine_inverse() * (on_wall as Vector3)
		# O canto oposto anda com a mira desde o clique, a partir do tamanho padrão.
		# Com a grade, de LIFT_STEP em LIFT_STEP a partir do padrão.
		var moved := Vector2(local.x, local.y) - _opening_grab
		if grid:
			moved = moved.snapped(Vector2.ONE * LIFT_STEP)
		var stretched := fit_opening(kind, _opening_wall.get_meta("form"), _opening_corner,
				_opening_far + moved)
		return _opening_plan(_opening_wall, stretched.opening, stretched.reason)
	var found := _aimed_opening(hit if not hit.is_empty() else _far_aim())
	if not found.is_empty():
		var host: Node3D = found[0]
		var existing: Dictionary = BuildPieces.openings(host.get_meta("form"))[found[1]]
		return {"valid": false, "reason": "Já tem um vão aqui", "host": host, "closing": found[1],
				"opening": existing, "form": {},
				"mesh": BuildPieces.opening_ghost(BuildPieces.opening_dims(existing)),
				"transform": host.global_transform * Transform3D(Basis.IDENTITY,
				Vector3(existing.x, existing.y, 0))}
	var wall := _aimed_wall(hit)
	if wall == null:
		return {"valid": false, "reason": "Mire numa parede"}
	var form: Dictionary = wall.get_meta("form")
	var aimed := wall.global_transform.affine_inverse() * (hit.position as Vector3)
	var start := default_opening(kind, form, Vector2(aimed.x, aimed.y))
	var plan := _opening_plan(wall, start.opening, start.reason)
	plan.corner = start.corner
	plan.far = start.far
	var on_wall: Variant = _aim_on_plane(Plane(wall.global_transform.basis.z,
			wall.global_transform.origin))
	var grab: Vector3 = aimed
	if on_wall != null:
		grab = wall.global_transform.affine_inverse() * (on_wall as Vector3)
	plan.grab = Vector2(grab.x, grab.y)
	return plan


## O vão no tamanho padrão (o de opening_size, menor se a parede não comporta) com o meio na mira,
## como antes do primeiro clique: {"opening", "reason", "corner" (o de baixo, à esquerda), "far"
## (o oposto)}. A porta fica no pé. Com a grade, o meio anda de HEIGHT_STEP em HEIGHT_STEP e o pé
## da janela de LIFT_STEP em LIFT_STEP.
func default_opening(kind: String, form: Dictionary, aimed: Vector2) -> Dictionary:
	var area := _opening_area(kind, form)
	var size := BuildPieces.opening_size(kind)
	size = Vector2(minf(size.x, maxf(area[1] - area[0], 0.0)),
			minf(size.y, maxf(area[3] - area[2], 0.0)))
	var x := (snappedf(aimed.x, HEIGHT_STEP) if grid else aimed.x) - size.x * 0.5
	var y := 0.0
	if kind == "window":
		y = aimed.y - size.y * 0.5
		y = snappedf(y, LIFT_STEP) if grid else y
	var corner := Vector2(clampf(x, area[0], maxf(area[1] - size.x, area[0])),
			clampf(y, area[2], maxf(area[3] - size.y, area[2])))
	var fit := fit_opening(kind, form, corner, corner + size)
	fit.corner = corner
	fit.far = corner + size
	return fit


## O plano do vão `opening` na parede, com o fantasma do tamanho dele.
func _opening_plan(wall: Node3D, opening: Dictionary, reason: String) -> Dictionary:
	var plan := {"host": wall, "opening": opening, "form": {}, "reason": reason,
			"mesh": BuildPieces.opening_ghost(BuildPieces.opening_dims(opening)),
			"transform": wall.global_transform * Transform3D(Basis.IDENTITY,
			Vector3(opening.x, opening.y, 0))}
	if plan.reason == "" and player.global_position.distance_to(plan.transform.origin) > REACH:
		plan.reason = "Longe demais"
	plan.valid = plan.reason == ""
	return plan


## Onde o vão pode ir na parede de formato `form` (no espaço dela): [x mínimo, x máximo, y mínimo,
## y máximo] das bordas. Longe das pontas, embaixo da viga de cima; a janela acima da de baixo.
static func _opening_area(kind: String, form: Dictionary) -> Array[float]:
	var height := BuildPieces.sized_height("wall", form)
	var beam := BuildPieces.wall_beam(height)
	var reach := BuildPieces.sized_length(form) * 0.5 - BuildPieces.THICK * 0.5 \
			- BuildPieces.OPENING_GAP
	var low := 0.0 if kind == "door" else beam + BuildPieces.OPENING_TRIM
	return [-reach, reach, low, height - beam - BuildPieces.OPENING_TRIM]


## Por que a parede não cabe um vão do tipo `kind`, ou "".
static func corner_reason(kind: String, form: Dictionary) -> String:
	var area := _opening_area(kind, form)
	var height := BuildPieces.sized_height("wall", form)
	if area[1] - area[0] < BuildPieces.OPENING_MIN:
		return "Parede curta demais para o vão (mínimo %s m)" % _meters(BuildPieces.sized_length(
				form) - (area[1] - area[0]) + BuildPieces.OPENING_MIN)
	if area[3] - area[2] < BuildPieces.OPENING_MIN:
		return "Parede baixa demais para o vão (mínimo %s m)" % _meters(height
				- (area[3] - area[2]) + BuildPieces.OPENING_MIN)
	return ""


## O vão do tipo `kind` entre o canto marcado `corner` e o canto oposto `aimed` (no espaço da
## parede de formato `form`), dentro da área de _opening_area: {"opening", "reason"}. A porta vai
## do pé até a altura de `aimed`.
static func fit_opening(kind: String, form: Dictionary, corner: Vector2,
		aimed: Vector2) -> Dictionary:
	var area := _opening_area(kind, form)
	var far := Vector2(clampf(aimed.x, area[0], maxf(area[1], area[0])),
			clampf(aimed.y, area[2], maxf(area[3], area[2])))
	var rect := Rect2(corner, Vector2.ZERO).expand(far)
	var opening := {"kind": kind, "x": rect.get_center().x, "y": rect.position.y,
			"w": rect.size.x, "h": rect.size.y}
	var reason := corner_reason(kind, form)
	if reason == "" and (rect.size.x < BuildPieces.OPENING_MIN - 0.001
			or rect.size.y < BuildPieces.OPENING_MIN - 0.001):
		reason = "Estique mais (mínimo %s m de cada lado)" % _meters(BuildPieces.OPENING_MIN)
	if reason == "":
		for other: Dictionary in BuildPieces.openings(form):
			if BuildPieces.opening_rect(other).grow(BuildPieces.OPENING_GAP).intersects(rect):
				reason = "Muito perto de outro vão"
	return {"opening": opening, "reason": reason}


## O vão (do tipo `kind`, ou qualquer um) que a mira atravessa: [parede, índice do vão] ou vazio.
## Vale mirar pelo buraco (o raio bate no que está atrás) e na parede em volta dele, até meio
## OPENING_GAP da borda; entre vários, o mais perto da câmera.
func _aimed_opening(hit: Dictionary, kind := "") -> Array:
	if hit.is_empty():
		return []
	var found := []
	var nearest := INF
	for body: Node3D in _pieces.get_children():
		var openings := BuildPieces.openings(body.get_meta("form"))
		if body.is_queued_for_deletion() or openings.is_empty():
			continue
		var inverse := body.global_transform.affine_inverse()
		var at := inverse * (hit.position as Vector3)
		var dir := inverse.basis * (hit.dir as Vector3)
		if absf(dir.z) < 0.001:
			continue
		# Quanto andar pelo raio, a partir do ponto mirado, até o meio da parede: para trás dele, ou
		# um pouco à frente se a mira bateu na face de perto.
		var t := -at.z / dir.z
		if t > BuildPieces.THICK or t < -REACH * 3.0 or t >= nearest:
			continue
		var crossing := at + dir * t
		if player.global_position.distance_to(body.global_transform * crossing) > REACH:
			continue
		for k in openings.size():
			var opening: Dictionary = openings[k]
			var rect := BuildPieces.opening_rect(opening).grow(BuildPieces.OPENING_GAP * 0.5)
			if (kind == "" or opening.kind == kind) \
					and rect.has_point(Vector2(crossing.x, crossing.y)):
				found = [body, k]
				nearest = t
	return found


## A mira sem nada no caminho (o céu), como um ponto no fim do raio, para achar o vão de janela
## por onde ela passa.
func _far_aim() -> Dictionary:
	var ray := _camera_ray()
	var from: Vector3 = ray[0]
	return {"position": from + (ray[1] as Vector3) * (from.distance_to(player.global_position)
			+ REACH), "dir": ray[1]}


## Abre o vão na parede e refaz o desenho e a colisão dela.
func _cut_opening(wall: Node3D, opening: Dictionary) -> void:
	var form: Dictionary = (wall.get_meta("form") as Dictionary).duplicate(true)
	var openings: Array = form.get("openings", [])
	openings.append(opening)
	form.openings = openings
	wall.set_meta("form", form)
	_refill(wall)
	var middle := BuildPieces.opening_rect(opening).get_center()
	_puff(wall.global_transform * Vector3(middle.x, middle.y - 0.6, 0),
			BuildPieces.TONES[wall.get_meta("material")].main, 14)


## Fecha o vão `index` da parede, devolvendo a porta ou janela dele.
func _close_opening(wall: Node3D, index: int) -> void:
	var insert := _insert_at(wall, index)
	if insert != null:
		_remove(insert)
	for other in _inserts_of(wall):
		var at: int = other.get_meta("opening")
		if at > index:
			other.set_meta("opening", at - 1)
	var form: Dictionary = (wall.get_meta("form") as Dictionary).duplicate(true)
	var middle := BuildPieces.opening_rect(form.openings[index]).get_center()
	(form.openings as Array).remove_at(index)
	wall.set_meta("form", form)
	_refill(wall)
	_puff(wall.global_transform * Vector3(middle.x, middle.y - 0.6, 0),
			BuildPieces.TONES[wall.get_meta("material")].main, 14)


## Faz cada parede embaixo de um telhado subir até ele (o "fill" do formato dela, de
## roof_fill): a do lado fica com o topo inclinado e a do lado alto, mais alta. A parede com um
## oitão em cima fica como está. Refaz só as que mudaram.
func _fit_walls() -> void:
	var walls: Array[Node3D] = []
	var roofs: Array[Node3D] = []
	var gables: Array[Node3D] = []
	for body: Node3D in _pieces.get_children():
		if body.is_queued_for_deletion():
			continue
		var id: String = body.get_meta("piece")
		if id == "gable":
			gables.append(body)
		elif BuildPieces.sized_kind(id) == "wall":
			walls.append(body)
		elif BuildPieces.sized_kind(id) == "roof":
			roofs.append(body)
	for wall in walls:
		var form: Dictionary = wall.get_meta("form")
		var fill := []
		if not _gable_on(wall, gables):
			for roof in roofs:
				fill.append_array(roof_fill(wall.global_transform, form, roof.get_meta("piece"),
						roof.get_meta("form"), roof.global_transform))
		if fill == form.get("fill", []):
			continue
		form = form.duplicate()
		if fill.is_empty():
			form.erase("fill")
		else:
			form.fill = fill
		wall.set_meta("form", form)
		_refill(wall)


## Se algum dos oitões está em cima da parede, ao longo dela.
static func _gable_on(wall: Node3D, gables: Array[Node3D]) -> bool:
	var form: Dictionary = wall.get_meta("form")
	var height := BuildPieces.sized_height("wall", form)
	for gable in gables:
		var local := wall.global_transform.affine_inverse() * gable.global_position
		if absf(local.y - height) < 0.05 and absf(local.z) < 0.05 \
				and absf(local.x) <= BuildPieces.sized_length(form) * 0.5:
			return true
	return false


## O enchimento da parede em `wall_place` até a face de baixo do telhado em `roof_place`, no
## espaço da parede: pedaços [x0, y atrás, y na frente, x1, y atrás, y na frente], com as
## alturas nas duas faces (na parede ao longo do beiral, a de trás e a da frente ficam em alturas
## diferentes da água) e cortes na cumeeira e onde a água cruza o topo da parede (o beiral abaixo
## do topo: enche só o trecho em que o telhado passa por cima). Vazio se a parede não passa
## embaixo do telhado ou se o topo dela fica mais de ROOF_FIT_REACH abaixo do beiral mais baixo.
static func roof_fill(wall_place: Transform3D, wall_form: Dictionary, roof_id: String,
		roof_form: Dictionary, roof_place: Transform3D) -> Array:
	var length := BuildPieces.sized_length(wall_form)
	var height := BuildPieces.sized_height("wall", wall_form)
	var to_roof := roof_place.affine_inverse() * wall_place
	var top := to_roof * Vector3(0, height, 0)
	var lowest := minf(0.0, BuildPieces.ridge_front(roof_form)) \
			if BuildPieces.info(roof_id).has("ridge") else 0.0
	if top.y < lowest - ROOF_FIT_REACH or top.y > BuildPieces.sized_height(roof_id, roof_form):
		return []
	var along := to_roof.basis.x
	# O trecho da parede dentro do telhado (contando a parede rente à borda dele).
	var x_min := -length * 0.5
	var x_max := length * 0.5
	var edge := BuildPieces.THICK * 0.5 + 0.02
	for axis: int in [0, 2]:
		var limit := edge + (BuildPieces.sized_length(roof_form) if axis == 0
				else BuildPieces.sized_width(roof_form)) * 0.5
		if absf(along[axis]) < 0.0001:
			if absf(top[axis]) > limit:
				return []
			continue
		var a := (-limit - top[axis]) / along[axis]
		var b := (limit - top[axis]) / along[axis]
		x_min = maxf(x_min, minf(a, b))
		x_max = minf(x_max, maxf(a, b))
	if x_max - x_min < 0.05:
		return []
	var cuts: Array[float] = [x_min, x_max]
	if BuildPieces.info(roof_id).has("ridge") and absf(along.z) > 0.0001:
		var ridge := -top.z / along.z
		if x_min < ridge and ridge < x_max:
			cuts.insert(1, ridge)
	# Onde a face de baixo cruza o topo da parede (no meio da grossura), entre os cortes ela é reta.
	for k in range(cuts.size() - 2, -1, -1):
		var a := _roof_under(roof_id, roof_form, top + along * cuts[k]) - top.y
		var b := _roof_under(roof_id, roof_form, top + along * cuts[k + 1]) - top.y
		if a * b < 0.0:
			cuts.insert(k + 1, lerpf(cuts[k], cuts[k + 1], a / (a - b)))
	var across := to_roof.basis.z * BuildPieces.THICK * 0.5
	var fill := []
	for k in cuts.size() - 1:
		var piece := []
		for x: float in [cuts[k], cuts[k + 1]]:
			piece.append(x)
			for side: float in [-1.0, 1.0]:
				var under := _roof_under(roof_id, roof_form, top + along * x + across * side)
				piece.append(height + maxf(under - top.y, 0.0))
		if maxf(maxf(piece[1], piece[2]), maxf(piece[4], piece[5])) > height + 0.02:
			fill.append(piece)
	return fill


## A altura da face de baixo do telhado no ponto (no espaço do telhado), de 0 no beiral até a
## altura dele no topo ou na cumeeira.
static func _roof_under(roof_id: String, roof_form: Dictionary, point: Vector3) -> float:
	var half := BuildPieces.sized_width(roof_form) * 0.5
	var z := clampf(point.z, -half, half)
	var height := BuildPieces.sized_height(roof_id, roof_form)
	if BuildPieces.info(roof_id).has("ridge"):
		var eave := BuildPieces.ridge_front(roof_form) if z > 0.0 else 0.0
		return lerpf(height, eave, absf(z) / half)
	return height * (z + half) / (half * 2.0)


## Refaz o desenho e a colisão da peça pelo formato dela (as portas e janelas ficam).
func _refill(body: StaticBody3D) -> void:
	for child in body.get_children():
		if child is CollisionShape3D or child.name == "Visual":
			body.remove_child(child)
			child.queue_free()
	_fill_body(body, body.get_meta("piece"), body.get_meta("material"), body.get_meta("form"))


## Onde a peça escolhida iria com esta mira, e se pode ir. "reason" diz por que não.
func _plan(hit: Dictionary) -> Dictionary:
	if hit.is_empty() and BuildPieces.is_insert(piece):
		# Mirando o céu pelo vão de uma janela.
		hit = _far_aim()
	if hit.is_empty():
		return {"valid": false, "reason": "Mire no chão ou numa peça"}
	var plan := {}
	var reason := ""
	if BuildPieces.is_insert(piece):
		var kind: String = BuildPieces.info(piece).insert
		var found := _aimed_opening(hit, kind)
		if found.is_empty():
			return {"valid": false, "reason": "Mire num vão de %s" % _opening_name(kind)}
		var host: Node3D = found[0]
		plan.host = host
		plan.opening = found[1]
		var opening: Dictionary = BuildPieces.openings(host.get_meta("form"))[found[1]]
		plan.form = BuildPieces.insert_form(opening)
		plan.transform = host.global_transform * Transform3D(Basis.IDENTITY,
				_insert_place(host, found[1]) + _insert_offset(piece, opening))
		if _insert_at(host, found[1]) != null:
			reason = "Esse vão já tem %s" % _opening_name(kind)
	else:
		plan = _snap_place(hit)
		plan.form = {}
		reason = _blocker(plan.transform, plan.form)
	if reason == "" and player.global_position.distance_to(plan.transform.origin) > REACH:
		reason = "Longe demais"
	if reason == "" and not _missing(plan.form).is_empty():
		reason = "Falta material"
	plan.valid = reason == ""
	plan.reason = reason
	return plan


## Posição e giro da peça de tamanho fixo (e a grade da construção dela) para o ponto mirado.
func _snap_place(hit: Dictionary) -> Dictionary:
	var point: Vector3 = hit.position
	# A frente da peça (o +Z: para onde a escada sobe e o telhado se ergue) aponta para longe da
	# câmera.
	var facing := rig.yaw + PI + turn
	var footprint: Vector2 = BuildPieces.info(piece).footprint
	var aimed := _frame_owner(hit.collider)
	var host := aimed if grid else null
	if grid and host == null:
		host = _nearest_piece(point)
	if host == null:
		# Construção nova: a peça fica onde a mira está, e a grade nasce alinhada a ela.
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
	if aimed == null or (aimed == host and absf(hit.normal.y) < 0.5):
		# Mirando no chão perto da construção, ou na lateral de uma peça: no nível dela (a
		# fundação erguida não fica a um passo exato da grade acima do chão).
		level = roundf((inverse * host.global_position).y / BuildPieces.LEVEL) * BuildPieces.LEVEL
	var center := Vector3(_snap_axis(local.x, footprint.x), level, _snap_axis(local.z, footprint.y))
	return {"transform": frame * Transform3D(Basis(Vector3.UP, quarter * PI * 0.5), center),
			"frame": frame}


## Centro da peça num eixo da grade. Medida pequena (parede na espessura, pilar) vai para a
## linha mais perto; as outras alinham as bordas com as linhas (a meia peça, com meias linhas).
static func _snap_axis(value: float, size: float) -> float:
	var cell := BuildPieces.CELL
	if size < cell * 0.25:
		return roundf(value / cell) * cell
	var step := minf(size, cell)
	return roundf((value - size * 0.5) / step) * step + size * 0.5


## Motivo para a peça não caber em `place`, ou "".
func _blocker(place: Transform3D, piece_form: Dictionary, ignore: Node3D = null) -> String:
	var key := "%s %s" % [piece, piece_form]
	var checks: Array
	if BuildPieces.is_sized(piece):
		# Muda a cada quadro enquanto estica: sem cache.
		checks = BuildPieces.shapes(piece, OVERLAP_MARGIN, piece_form)
	else:
		if not _check_shapes.has(key):
			_check_shapes[key] = BuildPieces.shapes(piece, OVERLAP_MARGIN, piece_form)
		checks = _check_shapes[key]
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1 | BuildPieces.PIECE_LAYER
	for pair: Array in checks:
		query.shape = pair[0]
		query.transform = place * (pair[1] as Transform3D)
		for result: Dictionary in space.intersect_shape(query, 16):
			if result.collider == player:
				return "Você está no caminho"
			var other := _piece_of(result.collider)
			if other == null or other == ignore:
				continue
			# O telhado pode cortar a parede: ela se ajusta embaixo dele (_fit_walls).
			if BuildPieces.sized_kind(piece) == "roof" \
					and BuildPieces.sized_kind(other.get_meta("piece")) == "wall":
				continue
			return "Já tem uma peça aqui"
	return ""


func _missing(piece_form := {}) -> Dictionary:
	var lacking := {}
	if Crafting.creative:
		return lacking
	var price := BuildPieces.cost(piece, material, piece_form)
	for id: String in price:
		var short: int = price[id] - inventory.count_of(id)
		if short > 0:
			lacking[id] = short
	return lacking


func _place() -> void:
	if not target.get("valid", false):
		_shake_ghost()
		return
	if BuildPieces.info(piece).has("opening"):
		_cut_opening(target.host, target.opening)
		_opening_wall = null
		return
	var paid := {} if Crafting.creative else BuildPieces.cost(piece, material, target.form)
	for id: String in paid:
		var taken := inventory.remove(id, paid[id])
		assert(taken, "Material sumiu ao colocar a peça: %s" % id)
	var visual: MeshInstance3D
	var dust_material := BuildPieces.material_of(piece, material)
	if BuildPieces.is_insert(piece):
		visual = _add_insert(target.host, piece, paid, target.opening)
	else:
		visual = _add_piece(piece, dust_material, target.transform, target.frame, paid,
				target.form)
		var kind := BuildPieces.sized_kind(piece)
		if kind == "wall" or kind == "roof":
			_fit_walls()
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


## Porta ou janela no vão `index` de `host`: o nó "Insert" no vão, com um pivô (a dobradiça da
## porta) e o corpo.
func _add_insert(host: Node3D, id: String, paid: Dictionary, index: int) -> MeshInstance3D:
	var insert := Node3D.new()
	insert.name = "Insert%d" % index
	insert.set_meta("piece", id)
	insert.set_meta("material", "wood")
	insert.set_meta("paid", paid)
	insert.set_meta("opening", index)
	insert.position = _insert_place(host, index)
	var opening: Dictionary = BuildPieces.openings(host.get_meta("form"))[index]
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	pivot.position = _insert_offset(id, opening)
	insert.add_child(pivot)
	var body := StaticBody3D.new()
	body.collision_layer = 1 | BuildPieces.PIECE_LAYER
	body.collision_mask = 0
	if id == "door":
		body.set_meta("door", true)
	pivot.add_child(body)
	var visual := _fill_body(body, id, "wood", BuildPieces.insert_form(opening))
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
	removed.append_array(_inserts_of(node))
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
	if BuildPieces.sized_kind(node.get_meta("piece")) == "roof":
		_fit_walls()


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


## A dobradiça da porta, na borda esquerda do vão `opening`.
static func _insert_offset(id: String, opening: Dictionary) -> Vector3:
	if id != "door":
		return Vector3.ZERO
	return Vector3(-BuildPieces.opening_dims(opening).x * 0.5, 0, 0)


## Onde a porta ou janela do vão `index` fica na parede: no meio do vão, descontada a altura em
## que ela foi desenhada.
static func _insert_place(wall: Node3D, index: int) -> Vector3:
	var opening: Dictionary = BuildPieces.openings(wall.get_meta("form"))[index]
	var stretch := BuildPieces.opening_dims(opening).y / BuildPieces.opening_size(opening.kind).y
	return Vector3(opening.x, opening.y - BuildPieces.opening_bottom(opening.kind) * stretch, 0)


## As portas e janelas nos vãos da peça.
static func _inserts_of(body: Node3D) -> Array[Node3D]:
	var list: Array[Node3D] = []
	for child in body.get_children():
		if child.has_meta("opening") and not child.is_queued_for_deletion():
			list.append(child)
	return list


## A porta ou janela no vão `index` da parede, ou null.
static func _insert_at(wall: Node3D, index: int) -> Node3D:
	for insert in _inserts_of(wall):
		if insert.get_meta("opening") == index:
			return insert
	return null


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
