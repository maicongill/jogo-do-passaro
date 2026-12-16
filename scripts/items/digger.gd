class_name Digger
extends Node3D
## Cavar e aterrar o chão (TerrainSculpt). Com a pá na hotbar, o botão de ataque mirando o chão
## cava um pouco a cada golpe e dá um item: terra até a camada de terra e pedra mais fundo. Com
## terra na hotbar, o mesmo botão gasta uma e aterra onde a mira está. Uma esfera mostra onde o
## golpe vai cair: marrom para cavar, verde para aterrar e vermelha quando não dá (aterrar em
## cima do jogador).
##
## Cada golpe tira (ou põe) uma esfera de raio "sculpt_radius" que entra "sculpt_strength"
## metros no chão (ou sai dele) no ponto mirado, na direção da normal: o buraco tem sempre a
## mesma forma, seja no chão intacto ou no fundo de um poço.
##
## Mirando outra coisa (árvore, peça da construção) o clique não é daqui e segue para o Builder
## e o Harvester. Raio, profundidade por golpe, resolução e camada de terra ficam no painel, em
## "Edição do terreno".

## Um golpe foi dado (para a animação da ferramenta e do corpo).
signal swung

## O "tool" da pá em Items.
const TOOL := "shovel"
const DIRT := "dirt"
const STONE := "stone"
## Segurando o botão, um golpe a cada tanto, em segundos.
const SWING_TIME := 0.35
## Distância máxima do ponto mirado até o jogador, em metros.
const REACH := 4.5
## O corpo do jogador para não aterrar em cima dele: meia altura e raio, com folga.
const PLAYER_HALF_HEIGHT := 1.0
const PLAYER_RADIUS := 0.5
## Células por coluna de 8 m para cada opção de "sculpt_resolution".
const RESOLUTION_CELLS := [8, 16, 24, 32]
const DIG_COLOR := Color(0.55, 0.38, 0.22)
const FILL_COLOR := Color(0.35, 0.85, 0.4)
const BLOCKED_COLOR := Color(1.0, 0.3, 0.25)
const DIRT_CHIPS := Color(0.5, 0.36, 0.24)
const STONE_CHIPS := Color(0.62, 0.64, 0.7)

enum Mode { NONE, DIG, FILL }

var player: TestPlayer
var manager: ChunkManager
var inventory: Inventory
var params: TerrainParams

var _holding := false
var _cooldown := 0.0
var _sphere := MeshInstance3D.new()
var _sphere_material := StandardMaterial3D.new()


func setup(target_player: TestPlayer, chunk_manager: ChunkManager, target_inventory: Inventory,
		terrain_params: TerrainParams) -> void:
	player = target_player
	manager = chunk_manager
	inventory = target_inventory
	params = terrain_params
	assert(InputMap.has_action("attack"), "A ação attack vem do GameSettings.ACTIONS")
	params.changed.connect(func(key: String, _scope: int) -> void:
		if key.begins_with("sculpt_"):
			_apply_params())
	_apply_params()


func _ready() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	_sphere_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sphere_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sphere_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = _sphere_material
	_sphere.mesh = mesh
	_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sphere.top_level = true
	_sphere.visible = false
	add_child(_sphere)


func _apply_params() -> void:
	manager.set_wireframe(params.b("sculpt_wireframe"))
	manager.sculpt.set_cells(RESOLUTION_CELLS[params.i("sculpt_resolution")])
	manager.sculpt.set_dirt_depth(params.f("sculpt_dirt_depth"))


## O que o item escolhido na hotbar faz com o chão.
func mode() -> Mode:
	var id: String = inventory.selected_item().get("id", "")
	if id == DIRT:
		return Mode.FILL
	if id != "" and Items.info(id).get("tool") == TOOL:
		return Mode.DIG
	return Mode.NONE


## O clique só é daqui mirando o chão ao alcance; o golpe sai já e, segurando, repete.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("attack") or not _can_act():
		return
	if _aim().is_empty():
		return
	get_viewport().set_input_as_handled()
	_holding = true
	_cooldown = 0.0


func _physics_process(delta: float) -> void:
	_cooldown -= delta
	# O soltar pode cair na interface (inventário aberto), então confere o botão aqui.
	_holding = _holding and Input.is_action_pressed("attack")
	var hit := _aim() if _can_act() else {}
	_sphere.visible = not hit.is_empty()
	if hit.is_empty():
		_holding = false
		return
	var point: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var radius := params.f("sculpt_radius")
	var blocked := mode() == Mode.FILL and _touches_player(_sphere_center(point, normal, Mode.FILL),
			radius)
	var color := DIG_COLOR if mode() == Mode.DIG else FILL_COLOR
	if blocked:
		color = BLOCKED_COLOR
	# A esfera de mira tem a largura da boca do buraco (ou do monte), no ponto mirado.
	_sphere.global_position = point
	_sphere.scale = Vector3.ONE * _mouth_radius(radius)
	_sphere_material.albedo_color = Color(color, 0.3 if _holding else 0.18)
	if not _holding or _cooldown > 0.0:
		return
	_cooldown = SWING_TIME
	if blocked:
		return
	if mode() == Mode.DIG:
		dig(point, normal)
	else:
		fill(point, normal)


func _can_act() -> bool:
	return mode() != Mode.NONE and player.mount == null and not player.flying


## Cava em `point` (no chão, com a `normal` dele) e guarda o que saiu: pedra se o fundo do golpe
## passa da camada de terra. Com o inventário cheio não cava: o aviso de cheio aparece.
func dig(point: Vector3, normal: Vector3) -> void:
	var bottom := point - normal * params.f("sculpt_strength")
	var stone := manager.sculpt.is_stone(bottom)
	if inventory.add(STONE if stone else DIRT, 1) > 0:
		return
	swung.emit()
	_face(point)
	manager.sculpt.apply_brush(_sphere_center(point, normal, Mode.DIG), params.f("sculpt_radius"),
			0.0, TerrainSculpt.Brush.DIG)
	_spawn_chips(point, STONE_CHIPS if stone else DIRT_CHIPS)


## Gasta uma terra e aterra em `point`.
func fill(point: Vector3, normal: Vector3) -> void:
	var gone := inventory.remove(DIRT, 1)
	assert(gone, "Aterrar sem terra no inventário")
	swung.emit()
	_face(point)
	manager.sculpt.apply_brush(_sphere_center(point, normal, Mode.FILL), params.f("sculpt_radius"),
			0.0, TerrainSculpt.Brush.FILL)
	_spawn_chips(point, DIRT_CHIPS)


## Centro da esfera que entra (cavar) ou sai (aterrar) "sculpt_strength" metros do chão.
func _sphere_center(point: Vector3, normal: Vector3, what: Mode) -> Vector3:
	var offset := params.f("sculpt_radius") - params.f("sculpt_strength")
	return point + normal * (offset if what == Mode.DIG else -offset)


## Raio da boca do buraco: onde a esfera corta a superfície.
func _mouth_radius(radius: float) -> float:
	var offset := radius - minf(params.f("sculpt_strength"), radius)
	return sqrt(radius * radius - offset * offset)


## Vira o jogador para onde ele está cavando.
func _face(point: Vector3) -> void:
	var toward := point - player.global_position
	if Vector2(toward.x, toward.z).length_squared() > 0.01:
		player.rotation.y = atan2(-toward.x, -toward.z)


## A esfera de terra (centro e raio) chegaria no corpo do jogador?
func _touches_player(sphere: Vector3, radius: float) -> bool:
	var center := player.global_position
	var y := clampf(sphere.y, center.y - PLAYER_HALF_HEIGHT, center.y + PLAYER_HALF_HEIGHT)
	var closest := Vector3(center.x, y, center.z)
	return sphere.distance_to(closest) < radius + PLAYER_RADIUS


## O chão que a mira acerta ao alcance do jogador, ou vazio. Uma peça da construção ou um
## objeto na frente tapa o chão.
func _aim() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {}
	var screen := get_viewport().get_visible_rect().size * 0.5
	if params.i("camera_mode") == OrbitCamera.Mode.TOP_DOWN:
		screen = get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(screen)
	var length := from.distance_to(player.global_position) + REACH
	var query := PhysicsRayQueryParameters3D.create(from,
			from + camera.project_ray_normal(screen) * length, 1 | BuildPieces.PIECE_LAYER,
			[player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not manager.is_ground_hit(hit):
		return {}
	if (hit.position as Vector3).distance_to(player.global_position) > REACH:
		return {}
	return hit


## Torrões voando do ponto do golpe.
func _spawn_chips(at: Vector3, color: Color) -> void:
	var chips := CPUParticles3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.14
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	box.material = material
	chips.mesh = box
	chips.amount = 12
	chips.one_shot = true
	chips.explosiveness = 1.0
	chips.lifetime = 0.7
	chips.direction = Vector3.UP
	chips.spread = 60.0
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
