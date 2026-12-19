class_name Digger
extends Node3D
## Cavar e aterrar o chão (TerrainSculpt). Com a pá ou a picareta na hotbar, o botão de ataque
## mirando o chão cava um pouco a cada golpe. O que sai é contado por volume, por material
## (terra, pedra e os minérios dos veios, OreVeins): a cada PORTION m³ de um material entra um
## item dele no inventário, e um anel em volta da mira mostra quanto falta para o próximo.
## A pá só tira terra: na pedra ela não entra e pede a picareta, e num golpe que pega as duas
## a pedra fica. A picareta tira tudo, mas rende menos na terra. Material duro e ferramenta
## fraca cavam menos por golpe (DIG_SPEED vezes o "power" da ferramenta). Com terra na hotbar,
## o mesmo botão gasta uma e aterra onde a mira está. Uma esfera mostra onde o golpe vai cair:
## marrom para cavar, verde para aterrar e vermelha quando não dá (aterrar em cima do jogador,
## ou a pá na pedra).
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
## A ferramenta na mão não serve para o material mirado: pede `item_id` ou melhor.
signal needs_tool(item_id: String)
## Quanto já saiu do material do último golpe, em fração da porção (0 a 1), e a cor dele.
signal portion_changed(fraction: float, color: Color)

const Ground := TerrainSculpt.Ground
## Os "tool" de Items que cavam.
const SHOVEL := "shovel"
const PICKAXE := "pickaxe"
const DIRT := "dirt"
## O item que sai de cada material.
const GROUND_ITEMS := {Ground.DIRT: DIRT, Ground.STONE: "stone", Ground.COPPER: "copper_ore",
		Ground.TIN: "tin_ore", Ground.IRON: "iron_ore"}
## Volume de cada material que vale um item, em m³. Um golpe da pá na terra tira uns 1,1 m³ e
## um da picareta de pedra na pedra uns 0,5 m³: perto de um item por golpe.
const PORTION := {Ground.DIRT: 1.1, Ground.STONE: 0.55, Ground.COPPER: 0.4, Ground.TIN: 0.4,
		Ground.IRON: 0.4}
## Quanto cada ferramenta ("tool" em Items) cava por golpe em cada material, vezes o "power"
## dela, em fração de "sculpt_strength". Material fora da lista a ferramenta não tira.
const DIG_SPEED := {
	SHOVEL: {Ground.DIRT: 1.0},
	PICKAXE: {Ground.DIRT: 0.5, Ground.STONE: 0.35, Ground.COPPER: 0.28, Ground.TIN: 0.28,
			Ground.IRON: 0.2},
}
## Ferramenta pedida quando a da mão não tira o material.
const NEEDED_TOOL := {Ground.DIRT: "stone_shovel", Ground.STONE: "stone_pickaxe",
		Ground.COPPER: "stone_pickaxe", Ground.TIN: "stone_pickaxe", Ground.IRON: "stone_pickaxe"}
## Cor dos torrões e do anel da mira de cada material.
const GROUND_COLORS := {Ground.DIRT: Color(0.5, 0.36, 0.24), Ground.STONE: Color(0.62, 0.64, 0.7),
		Ground.COPPER: Color(0.86, 0.5, 0.24), Ground.TIN: Color(0.86, 0.88, 0.92),
		Ground.IRON: Color(0.72, 0.32, 0.2)}
## Com o inventário cheio, o que sobra fica guardado até este tanto de porções.
## Limites do quanto um golpe cava, em fração de "sculpt_strength".
const MIN_DIG := 0.25
const MAX_DIG := 1.5
## O material mirado é o que está logo abaixo da superfície, a esta profundidade.
const PROBE_DEPTH := 0.2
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
const MAX_PENDING := 3.0

enum Mode { NONE, DIG, FILL }

var player: TestPlayer
var manager: ChunkManager
var inventory: Inventory
var params: TerrainParams

var _holding := false
## Volume já tirado de cada material que ainda não virou item: {Ground: m³}.
var _collected := {}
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
	manager.sculpt.set_ore_params(params)


## O que o item escolhido na hotbar faz com o chão.
func mode() -> Mode:
	var id: String = inventory.selected_item().get("id", "")
	if id == DIRT:
		return Mode.FILL
	if DIG_SPEED.has(_tool()):
		return Mode.DIG
	return Mode.NONE


## O "tool" do item escolhido na hotbar, ou "".
func _tool() -> String:
	var id: String = inventory.selected_item().get("id", "")
	return "" if id == "" else Items.info(id).get("tool", "")


## Material logo abaixo do ponto mirado.
func _ground_under(point: Vector3, normal: Vector3) -> Ground:
	return manager.sculpt.ground_at(point - normal * PROBE_DEPTH)


## Quanto o golpe entra no chão, em metros: 0 se a ferramenta na mão não tira o material.
func dig_depth(ground: Ground) -> float:
	var speeds: Dictionary = DIG_SPEED[_tool()]
	if not speeds.has(ground):
		return 0.0
	var power: float = Items.info(inventory.selected_item().id).power
	return params.f("sculpt_strength") * clampf(speeds[ground] * power, MIN_DIG, MAX_DIG)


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
	var depth := params.f("sculpt_strength")
	var blocked := false
	if mode() == Mode.DIG:
		depth = dig_depth(_ground_under(point, normal))
		blocked = depth == 0.0
	else:
		blocked = _touches_player(_sphere_center(point, normal, depth, Mode.FILL), radius)
	var color := DIG_COLOR if mode() == Mode.DIG else FILL_COLOR
	if blocked:
		color = BLOCKED_COLOR
	# A esfera de mira tem a largura da boca do buraco (ou do monte), no ponto mirado.
	_sphere.global_position = point
	var shown := depth if depth > 0.0 else params.f("sculpt_strength")
	_sphere.scale = Vector3.ONE * _mouth_radius(radius, shown)
	_sphere_material.albedo_color = Color(color, 0.3 if _holding else 0.18)
	if not _holding or _cooldown > 0.0:
		return
	_cooldown = SWING_TIME
	if blocked:
		if mode() == Mode.DIG:
			needs_tool.emit(NEEDED_TOOL[_ground_under(point, normal)])
		return
	if mode() == Mode.DIG:
		dig(point, normal)
	else:
		fill(point, normal)


func _can_act() -> bool:
	return mode() != Mode.NONE and player.mount == null and not player.flying


## Cava em `point` (no chão, com a `normal` dele) com a ferramenta da mão e soma o volume que
## saiu de cada material; cada porção completa vira um item. Com uma ferramenta que não tira o
## material mirado não cava (o aviso é do `_physics_process`). Com o inventário cheio cava
## assim mesmo: o aviso de cheio aparece e o volume fica guardado (até MAX_PENDING porções).
func dig(point: Vector3, normal: Vector3) -> void:
	var ground := _ground_under(point, normal)
	var depth := dig_depth(ground)
	if depth == 0.0:
		return
	swung.emit()
	_face(point)
	# A pá só tira terra; a picareta tira tudo.
	var only := Ground.DIRT if not DIG_SPEED[_tool()].has(Ground.STONE) else -1
	var removed := manager.sculpt.apply_brush(_sphere_center(point, normal, depth, Mode.DIG),
			params.f("sculpt_radius"), 0.0, TerrainSculpt.Brush.DIG, 0.0, only)
	for what: Ground in removed:
		var portion: float = PORTION[what]
		var total: float = _collected.get(what, 0.0) + removed[what]
		var whole := floori(total / portion)
		if whole > 0:
			var left := inventory.add(GROUND_ITEMS[what], whole)
			total -= (whole - left) * portion
		_collected[what] = minf(total, portion * MAX_PENDING)
	# O anel mostra o material mais raro que saiu (o minério, num golpe que pegou pedra junto;
	# no Ground os minérios vêm depois da terra e da pedra).
	var shown := ground
	for what: Ground in removed:
		if what > shown:
			shown = what
	portion_changed.emit(clampf(_collected.get(shown, 0.0) / PORTION[shown], 0.0, 1.0),
			GROUND_COLORS[shown])
	_spawn_chips(point, GROUND_COLORS[shown])


## Gasta uma terra e aterra em `point`.
func fill(point: Vector3, normal: Vector3) -> void:
	var gone := inventory.remove(DIRT, 1)
	assert(gone, "Aterrar sem terra no inventário")
	swung.emit()
	_face(point)
	manager.sculpt.apply_brush(_sphere_center(point, normal, params.f("sculpt_strength"),
			Mode.FILL), params.f("sculpt_radius"), 0.0, TerrainSculpt.Brush.FILL)
	_spawn_chips(point, GROUND_COLORS[Ground.DIRT])


## Centro da esfera que entra (cavar) ou sai (aterrar) `depth` metros do chão.
func _sphere_center(point: Vector3, normal: Vector3, depth: float, what: Mode) -> Vector3:
	var offset := params.f("sculpt_radius") - depth
	return point + normal * (offset if what == Mode.DIG else -offset)


## Raio da boca do buraco: onde a esfera que entra `depth` metros corta a superfície.
func _mouth_radius(radius: float, depth: float) -> float:
	var offset := radius - minf(depth, radius)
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
