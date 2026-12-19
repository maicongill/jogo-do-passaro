class_name ChunkManager
extends Node3D
## Carrega e descarta chunks em volta do alvo. A geração roda no WorkerThreadPool e o
## resultado entra na cena aos poucos, sempre do mais perto para o mais longe. O chão longe
## usa menos detalhe (ChunkBuilder.LOD_COUNT), e os objetos nascem como impostor e sobem
## para a malha aos poucos.

const REGEN_DELAY := 0.25
const COLLISION_RADIUS := 1
const MAP_SIZE := 160
const MAP_UNITS_PER_PIXEL := 24.0
const BIG_MAP_SIZE := 320
const LOD_INTERVAL := 0.2
## Quantos chunks por frame trocam os objetos por uma versão mais detalhada.
const TIER_UPGRADES_PER_FRAME := 2
## Um chunk só perde detalhe do chão depois de passar do limite por esta folga, em chunks:
## assim andar em volta de um limite não fica regerando o mesmo chunk.
const LOD_SLACK := 1.0
## Terra que aparece nas clareiras do gramado (terrain_color.gdshaderinc).
const DIRT_TEXTURE := preload("res://textures/terra_pincelada.png")

signal map_ready(texture: ImageTexture, center: Vector2)
signal big_map_ready(texture: ImageTexture, center: Vector2, units_per_pixel: float)

var params: TerrainParams
var focus: Node3D
var world: WorldGen
var chunks: Dictionary = {}
var big_map_open := false
var big_map_units := 24.0

var _version := 0
## Mundos substituídos, à espera de nenhuma thread estar usando eles.
var _retired: Array[WorldGen] = []
var _queue: Array[Vector2i] = []
var _tasks: Dictionary = {}
var _done: Array[Dictionary] = []
var _done_mutex := Mutex.new()
var _center := Vector2i(2147483647, 0)
var _queue_dirty := true
var _regen_timer := -1.0
var _regen_clear := false

var _terrain_material := ShaderMaterial.new()
var _water_material := ShaderMaterial.new()
var _prop_material := ShaderMaterial.new()
## Quantos chunks estão em cada distância, na ordem de PropLods.Tier.
var tier_counts := PackedInt32Array([0, 0, 0])
var _lods := PropLods.new()
## Células (Vector2i) dos objetos quebrados pelo jogador. Um mundo gerado de novo começa sem
## nenhum. Vai para o save do mundo (`save_state`/`load_state`).
var broken_props: Dictionary = {}
var _lod_timer := 0.0
## Qual trabalho da passada roda neste frame: 0 distâncias, 1 folhas, 2 grama.
var _lod_step := 0
## Distâncias de _full_lod_distance e _low_lod_distance, lidas do menu uma vez por
## _refresh_queue: _wanted_lod roda para cada chunk do raio, e ler o menu ali custava ~15 ms.
var _lod_full_m := 0.0
## Coordenadas dos chunks com colisão ligada (até 3x3 em volta do alvo). Assim a passada
## mexe só neles, e não em todos os chunks carregados.
var _collision_coords: Dictionary = {}
var _lod_low_m := 0.0
## Chunks esperando para subir de distância, do mais perto para o mais longe: [chunk, tier].
var _upgrades: Array = []
## Edições do jogador (voxels). Ficam fora dos chunks e sobrevivem a eles; o save delas é a
## seção própria do TerrainSculpt (`sculpt.save_state`).
var sculpt := TerrainSculpt.new()
var _wire_material := ShaderMaterial.new()
var _wire_on := false
var _leaves := FallingLeaves.new()
var _grass := GrassField.new()
var _sea := MeshInstance3D.new()
## Colunas por lado do mapa das colunas cavadas que a água lê (dug_floor no water_toon).
const DUG_COLUMNS := 128
## Valor de coluna não cavada no mapa: a água nunca some.
const NOT_DUG := -1.0e9
var _dug_image := Image.create_empty(DUG_COLUMNS, DUG_COLUMNS, false, Image.FORMAT_RF)
var _dug_texture := ImageTexture.create_from_image(_dug_image)
## Coluna do canto do mapa.
var _dug_corner := Vector2i(1 << 30, 1 << 30)
var _debug := MeshInstance3D.new()
var _debug_mesh := ImmediateMesh.new()
var _debug_material := StandardMaterial3D.new()
var _debug_dirty := false

var _map_task := -1
var _map_image: Image = null
var _map_center := Vector2.INF
var _map_requested_center := Vector2.ZERO
var _map_version := -1
var _map_task_big := false
var _big_center := Vector2.INF
var _big_units := 0.0
var _big_version := -1


func setup(terrain_params: TerrainParams, target: Node3D) -> void:
	params = terrain_params
	focus = target
	_terrain_material.shader = preload("res://shaders/terrain_toon.gdshader")
	_water_material.shader = preload("res://shaders/water_toon.gdshader")
	_water_material.set_shader_parameter("dug_floor", _dug_texture)
	_water_material.set_shader_parameter("dug_size", TerrainSculpt.SIZE)
	_water_material.set_shader_parameter("dug_count", float(DUG_COLUMNS))
	_prop_material.shader = preload("res://shaders/prop_toon.gdshader")
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_lods.meshes = PropMeshes.build_all(_prop_material)
	_lods.colliders = PropColliders.new(_lods.meshes)
	var baker := ImpostorBaker.new()
	_lods.baking = DisplayServer.get_name() != "headless"
	add_child(baker)
	baker.finished.connect(_on_impostors_ready.bind(baker))
	baker.bake(_lods)
	_leaves.setup(_lods.meshes[ChunkBuilder.Prop.TREE])
	add_child(_leaves)
	_grass.setup(target)
	add_child(_grass)

	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = _water_material
	_sea.mesh = plane
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# O mar segue o jogador em `_process`, fora dos passos da física.
	_sea.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_sea)

	_debug_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_debug_material.vertex_color_use_as_albedo = true
	_debug_material.no_depth_test = true
	_debug.mesh = _debug_mesh
	_debug.material_override = _debug_material
	_debug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_debug)

	sculpt.name = "Sculpt"
	add_child(sculpt)
	sculpt.setup(self)
	_wire_material.shader = preload("res://shaders/sculpt_wire.gdshader")

	_rebuild_world()
	apply_visuals()


func _on_impostors_ready(baker: ImpostorBaker) -> void:
	baker.queue_free()
	_lods.baking = false
	# Só agora: os impostores são gerados das malhas sem os cartões extras dos níveis.
	_lods.meshes = PropMeshLods.build(_lods.meshes)
	var start := _first_tier()
	for chunk: TerrainChunk in chunks.values():
		chunk.set_tier(start)
		chunk.refresh_props()
	_lod_timer = 0.0
	_lod_step = 0


## Distância com que os objetos de um chunk novo nascem: a mais simples que existe agora.
func _first_tier() -> int:
	if params.b("impostors_on") and _lods.ready:
		return PropLods.Tier.VERY_FAR
	return PropLods.Tier.NEAR


## Decide a distância de cada chunk e atualiza folhas e grama. Roda poucas vezes por segundo:
## chunk é grande e a câmera leva um tempo para cruzar um limite. Os três trabalhos vão em
## frames seguidos, para nenhum frame pagar todos.
func _update_tiers(delta: float) -> void:
	_lod_timer -= delta
	var camera := get_viewport().get_camera_3d()
	if _lod_timer > 0.0 or camera == null:
		return
	var eye := camera.global_position
	match _lod_step:
		0:
			_refresh_tiers(eye)
		1:
			var reach := FallingLeaves.RADIUS + world.chunk_size
			_leaves.update(_chunks_near(eye, reach), eye, world.chunk_size)
		2:
			_grass.update(self, eye)
	_lod_step += 1
	if _lod_step == 3:
		_lod_step = 0
		_lod_timer = LOD_INTERVAL


func _refresh_tiers(eye: Vector3) -> void:
	var use_impostors := params.b("impostors_on")
	var near := params.f("lod_near")
	var far := params.f("lod_far")
	var gradual := use_impostors and _lods.ready
	var waiting: Array = []
	tier_counts.fill(0)
	for chunk: TerrainChunk in chunks.values():
		var distance := eye.distance_to(chunk.center)
		var tier := PropLods.Tier.NEAR
		if use_impostors and distance > far:
			tier = PropLods.Tier.VERY_FAR
		elif use_impostors and distance > near:
			tier = PropLods.Tier.FAR
		# Perder detalhe é imediato; ganhar entra na fila, que anda alguns chunks por frame.
		if gradual and tier < chunk.prop_tier():
			waiting.append([distance, chunk, tier])
		else:
			chunk.set_tier(tier)
		tier_counts[tier] += 1
	waiting.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_upgrades = waiting.map(func(entry: Array) -> Array: return [entry[1], entry[2]])


## Os chunks carregados no quadrado de lado 2 * `reach` em volta do ponto.
func _chunks_near(point: Vector3, reach: float) -> Array:
	var near: Array = []
	var steps := ceili(reach / world.chunk_size)
	var middle := world.chunk_of(point.x, point.z)
	for dz in range(-steps, steps + 1):
		for dx in range(-steps, steps + 1):
			var chunk: TerrainChunk = chunks.get(middle + Vector2i(dx, dz))
			if chunk != null:
				near.append(chunk)
	return near


func _apply_upgrades() -> void:
	var budget := TIER_UPGRADES_PER_FRAME
	while budget > 0 and not _upgrades.is_empty():
		var entry: Array = _upgrades.pop_front()
		if not is_instance_valid(entry[0]) or entry[0].is_queued_for_deletion():
			continue
		entry[0].set_tier(entry[1])
		budget -= 1


func _exit_tree() -> void:
	for coord: Vector2i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[coord])
	if _map_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_map_task)
	world.dispose()
	_dispose_retired()


func _dispose_retired() -> void:
	for old in _retired:
		old.dispose()
	_retired.clear()


## Pede uma regeneração. O atraso junta os valores de um slider sendo arrastado.
func request_regen(clear: bool) -> void:
	_regen_timer = REGEN_DELAY
	_regen_clear = _regen_clear or clear


func _rebuild_world() -> void:
	_version += 1
	if world != null:
		_retired.append(world)
	world = WorldGen.new(params.values.duplicate(), _version)
	_queue_dirty = true
	_map_center = Vector2.INF
	_debug_dirty = true


func apply_visuals() -> void:
	var sea_level := params.f("sea_level")
	_terrain_material.set_shader_parameter("sea_level", sea_level)
	_terrain_material.set_shader_parameter("snow_line", params.f("snow_line"))
	_terrain_material.set_shader_parameter("rock_slope", params.f("rock_slope"))
	_terrain_material.set_shader_parameter("sand_height", params.f("sand_height"))
	for biome in ["plains", "forest"]:
		_terrain_material.set_shader_parameter("detail_" + biome,
				params.f("grass_%s_detail" % biome))
		_terrain_material.set_shader_parameter("detail_size_" + biome,
				params.f("grass_%s_detail_size" % biome))
		# Terra onde o GrassField não põe grama: mesmos limites de clareira.
		var clearing := GrassField.clearing_threshold(params.f("grass_%s_clearings" % biome))
		_terrain_material.set_shader_parameter("clearing_" + biome, clearing)
		_terrain_material.set_shader_parameter("full_" + biome,
				clearing + params.f("grass_%s_transition" % biome))
		_terrain_material.set_shader_parameter("clearing_size_" + biome,
				params.f("grass_%s_clearing_size" % biome))
	_terrain_material.set_shader_parameter("dirt_tex", DIRT_TEXTURE)
	for name in ["dirt_plains", "dirt_forest", "dirt_edge", "dirt_softness", "dirt_size",
			"dirt_mix", "dirt_brightness", "dirt_tone", "dirt_tone_size"]:
		_terrain_material.set_shader_parameter(name, params.f(name))
	_terrain_material.set_shader_parameter("flat_distance", _low_lod_distance())
	_terrain_material.set_shader_parameter("contours_on", params.b("debug_contours"))
	_terrain_material.set_shader_parameter("contour_interval", params.f("contour_interval"))
	sculpt.sync_material(_terrain_material)
	_sea.position.y = sea_level
	var distance := params.f("prop_distance")
	for chunk: TerrainChunk in chunks.values():
		chunk.set_prop_distance(distance)
	_leaves.configure(params.b("leaves_on"), int(params.f("leaves_amount")),
			params.f("leaves_distance"))
	_grass.match_ground(_terrain_material)
	_grass.configure(params, world.seed_value)
	for mesh in _lods.meshes:
		var foliage := PropMeshes.foliage_material(mesh)
		if foliage == null:
			continue
		# Tronco e copa leem o mesmo vento, senão as folhas se soltam dos galhos.
		for material: ShaderMaterial in [foliage, mesh.surface_get_material(0)]:
			for key in ["wind_strength", "wind_speed", "trunk_bend", "branch_sway"]:
				material.set_shader_parameter(key, params.f(key))
	_debug_dirty = true


## O raio ou a margem mudou: recalcula o que carregar e o que descartar.
func refresh_streaming() -> void:
	_queue_dirty = true
	_terrain_material.set_shader_parameter("flat_distance", _low_lod_distance())
	sculpt.sync_material(_terrain_material)


func view_distance() -> float:
	return params.f("load_radius") * params.f("chunk_size")


func _process(_delta: float) -> void:
	if world == null or focus == null:
		return
	if _regen_timer >= 0.0:
		_regen_timer -= _delta
		if _regen_timer < 0.0:
			if _regen_clear:
				_clear_chunks()
			_regen_clear = false
			# Um mundo gerado de novo começa sem nada quebrado nem cavado.
			broken_props.clear()
			if not sculpt.columns.is_empty():
				sculpt.clear()
				for chunk: TerrainChunk in chunks.values():
					chunk.apply_sculpt(sculpt, true)
			_rebuild_world()
	var center := world.chunk_of(focus.global_position.x, focus.global_position.z)
	if center != _center:
		_center = center
		_queue_dirty = true
		_debug_dirty = true
	if _queue_dirty:
		_queue_dirty = false
		_refresh_queue()
	_dispatch()
	_collect()
	_update_sea()
	_update_map()
	_update_tiers(_delta)
	_apply_upgrades()
	if _tasks.is_empty() and _map_task < 0:
		_dispose_retired()
	if _debug_dirty:
		_debug_dirty = false
		_draw_debug()


func _clear_chunks() -> void:
	for chunk: TerrainChunk in chunks.values():
		chunk.queue_free()
	chunks.clear()
	_collision_coords.clear()
	_upgrades.clear()


## Nível de detalhe do chão que este chunk quer, pela distância ao chunk do alvo. `slack`
## aproxima o chunk, em chunks. O detalhe completo cobre sempre o raio da grama, que lê a
## malha do chão.
func _wanted_lod(coord: Vector2i, slack := 0.0) -> int:
	var size := world.chunk_size
	var distance := (Vector2(coord - _center).length() - slack) * size
	if distance <= _lod_full_m:
		return 0
	if distance <= _lod_low_m:
		return 1
	return ChunkBuilder.LOD_COUNT - 1


## Até onde o chão tem detalhe total: nunca menos que a grama, que só nasce nesses chunks.
func _full_lod_distance() -> float:
	return maxf(params.f("terrain_lod_mid"), params.f("grass_radius") + world.chunk_size * 1.5)


## De onde o chão usa a malha mais simples. A cor lisa do shader chega junto.
func _low_lod_distance() -> float:
	return maxf(params.f("terrain_lod_low"), _full_lod_distance())


## Lista o que falta dentro do raio, por distância, e descarta o que ficou longe demais.
func _refresh_queue() -> void:
	_lod_full_m = _full_lod_distance()
	_lod_low_m = _low_lod_distance()
	var radius := params.i("load_radius")
	var keep := radius + params.i("unload_margin")
	for coord: Vector2i in chunks.keys():
		var offset := coord - _center
		var distance_sq := offset.length_squared()
		# Na margem nada é regerado, então um chunk de um mundo antigo não pode ficar ali.
		var stale: bool = chunks[coord].version != _version and distance_sq > radius * radius
		if distance_sq > keep * keep or stale:
			chunks[coord].queue_free()
			chunks.erase(coord)
	var with_collision := {}
	for dz in range(-COLLISION_RADIUS, COLLISION_RADIUS + 1):
		for dx in range(-COLLISION_RADIUS, COLLISION_RADIUS + 1):
			var coord := _center + Vector2i(dx, dz)
			if chunks.has(coord):
				chunks[coord].set_collision(true)
				with_collision[coord] = true
	for coord: Vector2i in _collision_coords:
		if not with_collision.has(coord) and chunks.has(coord):
			chunks[coord].set_collision(false)
	_collision_coords = with_collision
	_queue.clear()
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dz * dz > radius * radius:
				continue
			var coord := _center + Vector2i(dx, dz)
			var chunk: TerrainChunk = chunks.get(coord)
			if _tasks.has(coord):
				continue
			# Um chunk no nível errado continua na tela até o novo ficar pronto.
			if chunk == null or chunk.version != _version or chunk.lod > _wanted_lod(coord) \
					or chunk.lod < _wanted_lod(coord, -LOD_SLACK):
				_queue.append(coord)
	var center := _center
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() > (b - center).length_squared())


func _dispatch() -> void:
	var limit := params.i("max_jobs")
	while _tasks.size() < limit and not _queue.is_empty():
		var coord: Vector2i = _queue.pop_back()
		_tasks[coord] = WorkerThreadPool.add_task(_build_job.bind(world, coord,
				_wanted_lod(coord)))


func _build_job(generator: WorldGen, coord: Vector2i, lod: int) -> void:
	var data := ChunkBuilder.build(generator, coord, lod)
	_done_mutex.lock()
	_done.append(data)
	_done_mutex.unlock()


func _collect() -> void:
	for coord: Vector2i in _tasks.keys():
		if WorkerThreadPool.is_task_completed(_tasks[coord]):
			WorkerThreadPool.wait_for_task_completion(_tasks[coord])
			_tasks.erase(coord)
	var budget := params.i("apply_per_frame")
	while budget > 0:
		_done_mutex.lock()
		var data: Dictionary = {} if _done.is_empty() else _done.pop_front()
		_done_mutex.unlock()
		if data.is_empty():
			return
		if data.version != _version:
			# Parâmetros mudaram durante a geração: refaz com os valores novos.
			_queue_dirty = true
			continue
		_apply(data)
		budget -= 1


func _apply(data: Dictionary) -> void:
	var coord: Vector2i = data.coord
	var offset := coord - _center
	var keep := params.i("load_radius") + params.i("unload_margin")
	if offset.length_squared() > keep * keep:
		return
	var chunk: TerrainChunk = chunks.get(coord)
	if chunk == null:
		var size := world.chunk_size
		chunk = TerrainChunk.new(coord, Vector3(coord.x * size, 0.0, coord.y * size),
				_first_tier())
		add_child(chunk)
		chunks[coord] = chunk
	# O alvo chegou perto enquanto o chunk era gerado: ele volta para a fila com mais detalhe.
	if data.lod > _wanted_lod(coord):
		_queue_dirty = true
	chunk.apply(data, _terrain_material, _water_material, _lods, params.f("prop_distance"),
			broken_props)
	chunk.wire_material = _wire_material if _wire_on else null
	# Um chunk recarregado reabre os buracos das colunas esculpidas.
	chunk.apply_sculpt(sculpt, true)
	var collides := maxi(absi(offset.x), absi(offset.y)) <= COLLISION_RADIUS
	chunk.set_collision(collides)
	if collides:
		_collision_coords[coord] = true
	_debug_dirty = true


func _update_sea() -> void:
	var extent := view_distance() * 2.6
	_sea.scale = Vector3(extent, 1.0, extent)
	_sea.position.x = focus.global_position.x
	_sea.position.z = focus.global_position.z
	_update_dug_map(false)


## O mar é um plano só embaixo do mundo todo, e rios e lagos também passam onde o jogador
## cavou: a água abaixo do chão original de uma coluna cavada apareceria no fundo do buraco.
## O mapa diz à água, em volta do jogador, o chão original de cada coluna cavada (NOT_DUG nas
## outras), e ela some abaixo dele. Refeito quando surgem colunas ou o jogador se afasta.
func _update_dug_map(force: bool) -> void:
	var center := Vector2i((Vector2(focus.global_position.x, focus.global_position.z)
			/ TerrainSculpt.SIZE).floor())
	var corner := center - Vector2i.ONE * (DUG_COLUMNS / 2)
	if not force and (corner - _dug_corner).abs().x < DUG_COLUMNS / 8 \
			and (corner - _dug_corner).abs().y < DUG_COLUMNS / 8:
		return
	_dug_corner = corner
	_dug_image.fill(Color(NOT_DUG, 0, 0))
	for col: Vector2i in sculpt.columns:
		var at := col - corner
		if at.x >= 0 and at.y >= 0 and at.x < DUG_COLUMNS and at.y < DUG_COLUMNS:
			_dug_image.set_pixel(at.x, at.y, Color(sculpt.floors[col], 0, 0))
	_dug_texture.update(_dug_image)
	_water_material.set_shader_parameter("dug_origin", Vector2(corner) * TerrainSculpt.SIZE)


func _update_map() -> void:
	if _map_task >= 0 and WorkerThreadPool.is_task_completed(_map_task):
		WorkerThreadPool.wait_for_task_completion(_map_task)
		_map_task = -1
		var texture := ImageTexture.create_from_image(_map_image)
		if _map_task_big:
			_big_center = _map_requested_center
			big_map_ready.emit(texture, _big_center, _big_units)
		else:
			_map_center = _map_requested_center
			map_ready.emit(texture, _map_center)
	if _map_task >= 0:
		return
	var position_2d := Vector2(focus.global_position.x, focus.global_position.z)
	if big_map_open and (_big_version != _version or _big_units != big_map_units
			or _big_center == Vector2.INF or _big_center.distance_to(position_2d) > 400.0):
		_big_version = _version
		_big_units = big_map_units
		_start_map(position_2d, BIG_MAP_SIZE, big_map_units, true)
	elif _map_version != _version or _map_center == Vector2.INF \
			or _map_center.distance_to(position_2d) > 200.0:
		_map_version = _version
		_start_map(position_2d, MAP_SIZE, MAP_UNITS_PER_PIXEL, false)


func _start_map(center: Vector2, size: int, units: float, big: bool) -> void:
	_map_requested_center = center
	_map_task_big = big
	_map_task = WorkerThreadPool.add_task(_map_job.bind(world, center, size, units))


func _map_job(generator: WorldGen, center: Vector2, size: int, units: float) -> void:
	_map_image = generator.render_map(center, size, units)


func chunk_at(x: float, z: float) -> TerrainChunk:
	return chunks.get(world.chunk_of(x, z))


## Altura do chão, contando as edições: onde há voxels, a superfície mais alta.
func height_at(x: float, z: float) -> float:
	var chunk := chunk_at(x, z)
	if chunk == null:
		return -INF
	if sculpt.is_sculpted(x, z):
		var top := sculpt.surface_height(x, z)
		if not is_nan(top):
			return top
	return chunk.height_at(x, z)


## Altura do chão gerado, sem as edições. Fora dos chunks carregados, calcula na hora.
func ground_height(x: float, z: float) -> float:
	var chunk := chunk_at(x, z)
	if chunk != null and chunk.version == _version:
		return chunk.height_at(x, z)
	return world.base_height(x, z)


## Cor, UV e UV2 do chão gerado neste ponto, para os voxels pintarem igual.
func ground_attributes(x: float, z: float) -> Array:
	var chunk := chunk_at(x, z)
	if chunk != null:
		return chunk.attributes_at(x, z)
	return [ChunkBuilder.BIOME_COLORS[0], Vector2.ZERO, Vector2.ZERO]


## O raio acertou o chão (de um chunk ou dos voxels), e não um objeto ou outra coisa?
func is_ground_hit(hit: Dictionary) -> bool:
	var body: Object = hit.collider
	if body.get_parent() == sculpt:
		return true
	# No corpo do chunk a primeira forma é o chão; as outras são os objetos.
	return body.get_parent() is TerrainChunk and hit.shape == 0


## Avisa os chunks das colunas que o jogador editou. `created`: há colunas novas, então o
## buraco no chão muda.
func refresh_sculpt(columns: Dictionary, created: bool) -> void:
	var touched := {}
	for col: Vector2i in columns:
		# Os cantos da coluna, um pouco para fora: a coluna na divisa também mexe na saia do
		# chunk vizinho.
		for corner: Vector2 in [Vector2(-0.1, -0.1), Vector2(1.1, -0.1), Vector2(-0.1, 1.1),
				Vector2(1.1, 1.1)]:
			var at := (Vector2(col) + corner) * TerrainSculpt.SIZE
			touched[world.chunk_of(at.x, at.y)] = true
	for coord: Vector2i in touched:
		var chunk: TerrainChunk = chunks.get(coord)
		if chunk != null:
			chunk.apply_sculpt(sculpt, created)
	if created:
		_update_dug_map(true)


## Linhas da malha no chão e nos voxels.
func set_wireframe(on: bool) -> void:
	if on == _wire_on:
		return
	_wire_on = on
	var material := _wire_material if on else null
	for chunk: TerrainChunk in chunks.values():
		chunk.wire_material = material
		chunk.update_wire()
	sculpt.set_wireframe(material)


## O objeto (dos tipos em `kinds`) mais perto de `point` cuja borda está a menos de `reach`,
## só entre os chunks com colisão. Devolve {chunk, kind, index, distance} ou vazio.
func nearest_prop(point: Vector3, reach: float, kinds: Array) -> Dictionary:
	var best := {}
	for chunk: TerrainChunk in _chunks_near(point, reach + world.chunk_size * 0.5):
		if not chunk.has_collision():
			continue
		var found := chunk.nearest_prop(point, reach, kinds)
		if not found.is_empty() and (best.is_empty() or found.distance < best.distance):
			found.chunk = chunk
			best = found
	return best


## Quebra o objeto de vez: ele some e não volta quando o chunk é gerado de novo. Os criados
## pelo painel do desenvolvedor não têm lugar no mundo para marcar.
func break_prop(chunk: TerrainChunk, kind: int, index: int) -> void:
	var cell := chunk.prop_cell(kind, index)
	if cell != TerrainChunk.SPAWNED_CELL:
		broken_props[cell] = true
	chunk.remove_prop(kind, index)


## Cria um objeto do tipo `kind` (ChunkBuilder.Prop) em `place`, no chunk embaixo dele. Falso se
## o chunk ainda não carregou. Para o painel do desenvolvedor; não fica salvo.
func spawn_prop(kind: int, place: Transform3D) -> bool:
	var chunk := chunk_at(place.origin.x, place.origin.z)
	if chunk == null or not chunk.has_collision():
		return false
	chunk.add_prop(kind, place, params.f("prop_distance"))
	return true


## O tamanho com que o tipo nasce no mundo, sem a variação: escala geral vezes a do tipo.
func prop_size(kind: int) -> float:
	return params.f("prop_scale") * params.f(ChunkBuilder.PROP_KEYS[kind] + "_scale")


## A malha completa do tipo, para desenhar um igual fora dos chunks (o fantasma do painel).
func prop_mesh(kind: int) -> Mesh:
	return _lods.meshes[kind]


func save_state() -> Dictionary:
	return {"broken": broken_props.keys()}


## Carregar antes do `setup`, para os chunks já nascerem sem o que foi quebrado.
func load_state(data: Dictionary) -> void:
	broken_props.clear()
	for cell: Vector2i in data.broken:
		broken_props[cell] = true


## O chão sob este ponto já tem colisão? O jogador espera por isso antes de cair.
func ground_ready(x: float, z: float) -> bool:
	var chunk := chunk_at(x, z)
	return chunk != null and chunk.has_collision()


## Os objetos ainda estão escondidos enquanto os impostores são gerados (abertura do jogo)? A
## tela de carregamento espera isso acabar.
func impostors_baking() -> bool:
	return _lods.baking


func pending_count() -> int:
	return _queue.size() + _tasks.size()


func _draw_debug() -> void:
	_debug_mesh.clear_surfaces()
	var show_chunks := params.b("debug_chunks")
	var show_rivers := params.b("debug_rivers") and world.rivers != null
	if not show_chunks and not show_rivers:
		return
	_debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	if show_chunks:
		_draw_chunk_lines()
	if show_rivers:
		_draw_river_lines()
	_debug_mesh.surface_end()


func _draw_chunk_lines() -> void:
	var size := world.chunk_size
	var divisions := 8
	for chunk: TerrainChunk in chunks.values():
		if (chunk.coord - _center).length_squared() > 16:
			continue
		var color := WorldGen.BIOME_MAP_COLORS[chunk.biome]
		_debug_mesh.surface_set_color(color)
		var origin := Vector2(chunk.coord) * size
		for side: Array in [[Vector2.ZERO, Vector2.RIGHT], [Vector2.ZERO, Vector2.DOWN]]:
			for k in divisions:
				var a: Vector2 = origin + side[0] + side[1] * size * k / divisions
				var b: Vector2 = origin + side[0] + side[1] * size * (k + 1) / divisions
				_debug_mesh.surface_add_vertex(Vector3(a.x, chunk.height_at(a.x, a.y) + 1.0, a.y))
				_debug_mesh.surface_add_vertex(Vector3(b.x, chunk.height_at(b.x, b.y) + 1.0, b.y))


func _draw_river_lines() -> void:
	_debug_mesh.surface_set_color(Color(1.0, 0.25, 0.8))
	for line in world.rivers.polylines_snapshot():
		for k in line.size() - 1:
			var a := line[k]
			var b := line[k + 1]
			_debug_mesh.surface_add_vertex(Vector3(a.x, _line_height(a), a.y))
			_debug_mesh.surface_add_vertex(Vector3(b.x, _line_height(b), b.y))


func _line_height(point: Vector2) -> float:
	var height := height_at(point.x, point.y)
	return (height if height > -INF else world.sea_level) + 3.0
