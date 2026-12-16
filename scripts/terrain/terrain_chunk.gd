class_name TerrainChunk
extends Node3D
## Um pedaço carregado do terreno: malha, água, vegetação e colisão.

## Célula dos objetos criados pelo painel do desenvolvedor (add_prop): não é de nenhum lugar
## do mundo, então quebrar um deles não marca nada como quebrado.
const SPAWNED_CELL := Vector2i(-2147483647, -2147483647)
## Até onde os miúdos e os depósitos de argila são desenhados com certeza, em metros.
const GROUND_ITEM_DISTANCE := 60.0
## Os depósitos (ChunkBuilder.FLAT_KINDS) seguem o relevo: o chão é medido numa grade 3 x 3 com
## este meio lado, no espaço do objeto, e os 8 desníveis em volta do centro vão para o shader
## (prop_toon, `follow_ground`) no INSTANCE_CUSTOM, dois por número.
const GROUND_FIT_RADIUS := 2.2
## Cada desnível vira um inteiro de 0 a 1023, em passos de 1/128 m: cabe de -4 a +4 m, e dois
## deles num float sem perder nada.
const GROUND_FIT_STEPS := 128.0
const GROUND_FIT_LEVELS := 1024.0

var coord: Vector2i
var version := -1
## Nível de detalhe da malha (ChunkBuilder.LOD_COUNT): 0 é o completo.
var lod := -1
## Meio do chunk na altura do chão, no espaço do mundo: é dele que o ChunkManager mede a
## distância dos objetos.
var center := Vector3.ZERO
## Bioma dominante e portas de rio, consultados pelos chunks ao lado e pelo menu.
var biome := 0
var ports: Array[Dictionary] = []

var _ground: PackedFloat32Array
## Dados do chão que a grama lê: cor, normal e quanto de grama cada vértice aceita.
var _colors: PackedColorArray
## No x, quanto da grama é de floresta ou vale.
var _forest: PackedVector2Array
var _normals: PackedVector3Array
var _grass: PackedFloat32Array
## Círculos sem grama em volta dos depósitos: x, z e raio, no chunk (ChunkBuilder._clear_flat_grass).
var _grass_holes: PackedFloat32Array
var _res := 0
var _step := 1.0
var _terrain := MeshInstance3D.new()
var _water := MeshInstance3D.new()
var _props: Array[MultiMeshInstance3D] = []
var _lods: PropLods
var _tier := PropLods.Tier.NEAR
var _body: StaticBody3D = null
## Por tipo de objeto: as instâncias (16 floats cada) e a célula de cada uma (cx, cz), sem os
## objetos já quebrados.
var _buffers: Array[PackedFloat32Array] = []
var _cells: Array[PackedInt32Array] = []
## Os mesmos buffers antes de as edições do jogador mudarem a altura dos objetos.
var _raw_buffers: Array[PackedFloat32Array] = []

## Material das linhas da malha, ou null com elas desligadas.
var wire_material: Material = null
var _wire := MeshInstance3D.new()
var _arrays: Array = []
## Índices da malha gerada e os em uso agora, sem os quadrados das colunas esculpidas.
var _full_indices := PackedInt32Array()
var _indices := PackedInt32Array()
## Quantos dos índices em uso são do chão (o resto é a saia).
var _grid_index_count := 0
var _holes := false
var _sculpt: TerrainSculpt = null
var _sculpt_revision := 0
var _terrain_material: Material


## `tier` é a distância com que os objetos nascem: o ChunkManager passa a mais simples e
## depois sobe aos poucos até a certa.
func _init(chunk_coord: Vector2i, origin: Vector3, tier := PropLods.Tier.NEAR) -> void:
	coord = chunk_coord
	position = origin
	_tier = tier
	add_child(_terrain)
	add_child(_water)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wire)
	_wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## `broken` tem as células (Vector2i) dos objetos quebrados, que não voltam a aparecer.
func apply(data: Dictionary, terrain_material: Material, water_material: Material,
		lods: PropLods, prop_distance: float, broken: Dictionary) -> void:
	_lods = lods
	version = data.version
	lod = data.lod
	biome = data.biome
	ports = data.ports
	_ground = data.ground
	_grass = data.grass
	_grass_holes = data.grass_holes
	_colors = data.arrays[Mesh.ARRAY_COLOR]
	_forest = data.arrays[Mesh.ARRAY_TEX_UV]
	_normals = data.arrays[Mesh.ARRAY_NORMAL]
	_res = data.res
	_step = data.step
	_arrays = data.arrays
	_full_indices = data.arrays[Mesh.ARRAY_INDEX]
	_indices = _full_indices
	_grid_index_count = _res * _res * 6
	_holes = false
	_terrain_material = terrain_material
	var half := _res * _step * 0.5
	center = position + Vector3(half, 0.0, half)
	center.y = height_at(center.x, center.z)

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data.arrays)
	mesh.surface_set_material(0, terrain_material)
	_terrain.mesh = mesh

	var water_arrays: Array = data.water
	if water_arrays.is_empty():
		_water.mesh = null
	else:
		var water_mesh := ArrayMesh.new()
		water_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water_arrays)
		water_mesh.surface_set_material(0, water_material)
		_water.mesh = water_mesh

	var buffers: Array = data.props
	var cells: Array = data.prop_cells
	_buffers.resize(buffers.size())
	_cells.resize(buffers.size())
	for kind in buffers.size():
		_keep_unbroken(kind, buffers[kind], cells[kind], broken)
		_apply_props(kind, _buffers[kind], prop_distance)
	_raw_buffers = _buffers.duplicate()

	if _body != null:
		_refresh_collision()
	update_wire()


func _keep_unbroken(kind: int, buffer: PackedFloat32Array, cells: PackedInt32Array,
		broken: Dictionary) -> void:
	var kept := PackedFloat32Array()
	var kept_cells := PackedInt32Array()
	for k in cells.size() / 2:
		if broken.has(Vector2i(cells[k * 2], cells[k * 2 + 1])):
			continue
		kept.append_array(buffer.slice(k * 16, k * 16 + 16))
		kept_cells.append_array(cells.slice(k * 2, k * 2 + 2))
	_buffers[kind] = kept
	_cells[kind] = kept_cells


func _apply_props(kind: int, buffer: PackedFloat32Array, distance: float) -> void:
	while _props.size() <= kind:
		var instance := MultiMeshInstance3D.new()
		add_child(instance)
		_props.append(instance)
	var instance := _props[kind]
	if buffer.is_empty():
		instance.multimesh = null
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	# Os dados extras só podem ser ligados antes de haver instâncias.
	multimesh.use_custom_data = ChunkBuilder.FLAT_KINDS.has(kind)
	multimesh.mesh = _lods.mesh_for(kind, _tier)
	multimesh.instance_count = buffer.size() / 16
	multimesh.buffer = _with_ground_fit(kind, buffer) if multimesh.use_custom_data else buffer
	instance.multimesh = multimesh
	instance.visibility_range_end = _prop_range(kind, distance)
	_show_tier(kind)


## O buffer da MultiMesh com o INSTANCE_CUSTOM de cada depósito: os 8 desníveis do chão em
## volta do centro, em pares. Fora do chunk a altura fica na da borda (`height_at`).
func _with_ground_fit(kind: int, buffer: PackedFloat32Array) -> PackedFloat32Array:
	var full := PackedFloat32Array()
	for k in buffer.size() / 16:
		var t := global_transform * _instance(kind, k)
		var scale := t.basis.x.length()
		var levels := PackedFloat32Array()
		for j in [-1, 0, 1]:
			for i in [-1, 0, 1]:
				if i == 0 and j == 0:
					continue
				var at := t * (Vector3(i, 0.0, j) * GROUND_FIT_RADIUS)
				var rise := (height_at(at.x, at.z) - t.origin.y) / scale
				levels.append(clampf(roundf(rise * GROUND_FIT_STEPS + GROUND_FIT_LEVELS * 0.5), 0.0,
						GROUND_FIT_LEVELS - 1.0))
		full.append_array(buffer.slice(k * 16, k * 16 + 16))
		for pair in 4:
			full.append(levels[pair * 2] * GROUND_FIT_LEVELS + levels[pair * 2 + 1])
	return full


func _show_tier(kind: int) -> void:
	var instance := _props[kind]
	instance.material_override = _lods.material_for(kind, _tier)
	# Enquanto os atlas são gerados os objetos ficam escondidos: assim eles já aparecem como
	# impostor, em vez de surgir com a malha completa e trocar logo depois.
	instance.visible = not _lods.baking
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
			if _lods.casts_shadow(_tier) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func prop_tier() -> int:
	return _tier


## Troca o que os objetos do chunk desenham. As instâncias continuam as mesmas: só a malha e
## o material mudam, então a troca é barata.
func set_tier(tier: int) -> void:
	if tier == _tier or _lods == null:
		return
	_tier = tier
	refresh_props()


func refresh_props() -> void:
	for kind in _props.size():
		var multimesh := _props[kind].multimesh
		if multimesh != null:
			multimesh.mesh = _lods.mesh_for(kind, _tier)
			_show_tier(kind)


## Cópia do chão para a GrassField gerar grama numa thread. Os arrays são copiados só se o
## chunk mudar depois, então isso é barato. Onde o jogador mexeu na superfície não nasce
## grama: "cut" é a máscara do chunk inteiro, em células de TerrainSculpt.CUT_STEP.
func grass_source() -> Dictionary:
	return {
		"origin": position, "res": _res, "step": _step, "ground": _ground,
		"colors": _colors, "normals": _normals, "weights": _grass,
		"forest": _forest, "holes": _grass_holes, "cut": _grass_cut(),
	}


func _grass_cut() -> PackedByteArray:
	var cut := PackedByteArray()
	if not _holes or _sculpt.grass_cut.is_empty():
		return cut
	var side := roundi(_res * _step / TerrainSculpt.CUT_STEP)
	var per := TerrainSculpt.CUT_SIDE
	cut.resize(side * side)
	var first := Vector2i(floori(position.x / TerrainSculpt.SIZE), floori(position.z / TerrainSculpt.SIZE))
	var count := side / per
	for cz in count:
		for cx in count:
			var col := first + Vector2i(cx, cz)
			if not _sculpt.grass_cut.has(col):
				continue
			var source: PackedByteArray = _sculpt.grass_cut[col]
			for k in per:
				var row := (cz * per + k) * side + cx * per
				for m in per:
					cut[row + m] = source[k * per + m]
	return cut


## Muda quando o chunk é refeito ou o jogador edita o chão dele: a grama compara isso.
func grass_version() -> int:
	return version * 65536 + _sculpt_revision


## Cor, UV e UV2 do vértice mais perto, para os voxels pintarem igual ao chão (UV2.y é o chão
## revolvido dos depósitos).
func attributes_at(x: float, z: float) -> Array:
	if _res == 0:
		return [ChunkBuilder.BIOME_COLORS[0], Vector2.ZERO, Vector2.ZERO]
	var i := clampi(roundi((x - position.x) / _step), 0, _res)
	var j := clampi(roundi((z - position.z) / _step), 0, _res)
	var k := j * (_res + 1) + i
	var uv2: PackedVector2Array = _arrays[Mesh.ARRAY_TEX_UV2]
	return [_colors[k], _forest[k], uv2[k]]


## Acompanha as edições do jogador: abre buraco no chão onde há coluna esculpida (se
## `columns_changed`), põe os objetos na superfície nova e tira a grama dessas colunas.
func apply_sculpt(sculpt: TerrainSculpt, columns_changed: bool) -> void:
	if _res == 0:
		return
	_sculpt = sculpt
	var holes := sculpt.has_columns_in(position.x, position.z, _res * _step)
	if not holes and not _holes:
		return
	_sculpt_revision += 1
	if columns_changed or holes != _holes:
		_holes = holes
		_rebuild_ground()
	_place_props_on_sculpt()


func _rebuild_ground() -> void:
	_indices = _full_indices
	_grid_index_count = _res * _res * 6
	if _holes:
		var kept := PackedInt32Array()
		for q in _res * _res:
			var x := position.x + (q % _res + 0.5) * _step
			var z := position.z + (q / _res + 0.5) * _step
			if not _sculpt.is_sculpted(x, z):
				kept.append_array(_full_indices.slice(q * 6, q * 6 + 6))
		_grid_index_count = kept.size()
		kept.append_array(_full_indices.slice(_res * _res * 6))
		_indices = kept
	var arrays := _arrays.duplicate()
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _terrain_material)
	_terrain.mesh = mesh
	if _body != null:
		_refresh_collision()
	update_wire()


## Objeto em coluna esculpida sobe ou desce junto com a superfície mais alta.
func _place_props_on_sculpt() -> void:
	var moved := false
	for kind in _raw_buffers.size():
		var raw := _raw_buffers[kind]
		var buffer := raw.duplicate()
		for k in raw.size() / 16:
			var o := k * 16
			var x := position.x + raw[o + 3]
			var z := position.z + raw[o + 11]
			if _holes and _sculpt.is_sculpted(x, z):
				var top := _sculpt.surface_height(x, z)
				if not is_nan(top):
					buffer[o + 7] += top - height_at(x, z)
		if buffer != _buffers[kind]:
			_buffers[kind] = buffer
			_apply_props(kind, buffer, _props[kind].visibility_range_end)
			moved = true
	if moved and _body != null:
		_refresh_prop_collision()


## Linhas da malha do chão. Só no detalhe completo: longe elas viram uma mancha.
func update_wire() -> void:
	if wire_material == null or lod != 0 or _arrays.is_empty():
		_wire.mesh = null
		return
	_wire.mesh = TerrainSculpt.wire_mesh(_arrays[Mesh.ARRAY_VERTEX], _arrays[Mesh.ARRAY_NORMAL],
			_indices, wire_material)


## Onde ficam as árvores do chunk, no espaço do mundo. Usado pelas folhas caindo.
func tree_transforms() -> Array[Transform3D]:
	var trees: Array[Transform3D] = []
	for kind in ChunkBuilder.TREE_KINDS:
		if _props.size() <= kind or _props[kind].multimesh == null:
			continue
		var multimesh := _props[kind].multimesh
		for k in multimesh.instance_count:
			trees.append(global_transform * multimesh.get_instance_transform(k))
	return trees


## O objeto mais perto de `point` no plano, se a borda dele estiver a menos de `reach`.
## Devolve {kind, index, distance} ou vazio. Só os tipos em `kinds` contam.
func nearest_prop(point: Vector3, reach: float, kinds: Array) -> Dictionary:
	var best := {}
	var local := point - global_position
	for kind: int in kinds:
		if kind >= _buffers.size():
			continue
		for k in _buffers[kind].size() / 16:
			var t := _instance(kind, k)
			var edge := Vector2(t.origin.x - local.x, t.origin.z - local.z).length() \
					- PropColliders.RADIUS[kind] * t.basis.x.length()
			if edge < reach and (best.is_empty() or edge < best.distance):
				best = {"kind": kind, "index": k, "distance": edge}
	return best


func prop_cell(kind: int, index: int) -> Vector2i:
	return Vector2i(_cells[kind][index * 2], _cells[kind][index * 2 + 1])


func prop_transform(kind: int, index: int) -> Transform3D:
	return global_transform * _instance(kind, index)


## Transformação local da instância, lida dos dados do chunk: o RenderingServer sem tela
## (headless) não guarda o buffer do MultiMesh.
func _instance(kind: int, index: int) -> Transform3D:
	var b := _buffers[kind]
	var o := index * 16
	return Transform3D(Vector3(b[o], b[o + 4], b[o + 8]), Vector3(b[o + 1], b[o + 5], b[o + 9]),
			Vector3(b[o + 2], b[o + 6], b[o + 10]), Vector3(b[o + 3], b[o + 7], b[o + 11]))


## A malha completa do objeto, para quem quiser desenhar um igual fora do chunk.
func prop_mesh(kind: int) -> Mesh:
	return _lods.meshes[kind]


## Balança o objeto como se tivesse levado uma pancada vinda de `from` (no mundo).
func shake_prop(kind: int, index: int, from: Vector3) -> void:
	var multimesh := _props[kind].multimesh
	var rest := _instance(kind, index)
	var push := (rest.origin + global_position - from) * Vector3(1.0, 0.0, 1.0)
	var axis := Vector3.UP.cross(push.normalized())
	if axis.length_squared() < 0.01:
		axis = Vector3.RIGHT
	var amount := 0.06 if ChunkBuilder.is_rock(kind) or ChunkBuilder.is_near_only(kind) else 0.12
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		# A instância pode ter sumido se o chunk foi refeito no meio da balançada.
		if index < multimesh.instance_count:
			var angle := sin(t * TAU * 2.0) * amount * (1.0 - t)
			multimesh.set_instance_transform(index,
					Transform3D(Basis(axis.normalized(), angle) * rest.basis, rest.origin)),
		0.0, 1.0, 0.35)


## Acrescenta um objeto no chunk (`place` no espaço do mundo), com colisão e quebrável como os
## outros. Não fica salvo: some quando o chunk é gerado de novo. Uso do painel do desenvolvedor.
func add_prop(kind: int, place: Transform3D, prop_distance: float) -> void:
	assert(kind < _buffers.size(), "Chunk sem os dados dos objetos")
	var t := global_transform.affine_inverse() * place
	var b := t.basis
	var instance := PackedFloat32Array([
		b.x.x, b.y.x, b.z.x, t.origin.x,
		b.x.y, b.y.y, b.z.y, t.origin.y,
		b.x.z, b.y.z, b.z.z, t.origin.z,
		1.0, 1.0, 1.0, 1.0,
	])
	_buffers[kind].append_array(instance)
	_raw_buffers[kind].append_array(instance)
	_cells[kind].append_array(PackedInt32Array([SPAWNED_CELL.x, SPAWNED_CELL.y]))
	_apply_props(kind, _buffers[kind], prop_distance)
	if _body != null:
		_refresh_prop_collision()


## Tira o objeto do chunk: some da tela e da colisão.
func remove_prop(kind: int, index: int) -> void:
	_buffers[kind] = _buffers[kind].slice(0, index * 16) + _buffers[kind].slice(index * 16 + 16)
	_cells[kind] = _cells[kind].slice(0, index * 2) + _cells[kind].slice(index * 2 + 2)
	_raw_buffers[kind] = _raw_buffers[kind].slice(0, index * 16) \
			+ _raw_buffers[kind].slice(index * 16 + 16)
	_apply_props(kind, _buffers[kind], _props[kind].visibility_range_end)
	if _body != null:
		_refresh_prop_collision()


func set_prop_distance(distance: float) -> void:
	for kind in _props.size():
		_props[kind].visibility_range_end = _prop_range(kind, distance)


## A distância de desenho conta até o meio do chunk, então os miúdos somam a meia diagonal dele.
func _prop_range(kind: int, distance: float) -> float:
	if not ChunkBuilder.is_near_only(kind):
		return distance
	return minf(distance, GROUND_ITEM_DISTANCE + _res * _step * 0.75)


## Só os chunks em volta do jogador têm colisão: criar para todos custaria caro à toa.
func set_collision(enabled: bool) -> void:
	if enabled == (_body != null):
		return
	if enabled:
		_body = StaticBody3D.new()
		var shape := CollisionShape3D.new()
		_body.add_child(shape)
		add_child(_body)
		_refresh_collision()
	else:
		_body.queue_free()
		_body = null


func _refresh_collision() -> void:
	if _holes:
		_refresh_collision_with_holes()
		return
	# O HeightMapShape3D tem amostras a cada 1 unidade. Com escala uniforme ele cobre o
	# chunk inteiro, desde que as alturas sejam divididas pela mesma escala.
	var count := _res + 1
	var scaled := _ground.duplicate()
	for k in scaled.size():
		scaled[k] /= _step
	var height_map := HeightMapShape3D.new()
	height_map.map_width = count
	height_map.map_depth = count
	height_map.map_data = scaled
	var shape: CollisionShape3D = _body.get_child(0)
	shape.shape = height_map
	shape.scale = Vector3.ONE * _step
	var half := _res * _step * 0.5
	shape.position = Vector3(half, 0.0, half)
	_refresh_prop_collision()


## Com colunas esculpidas o chão vira uma lista de triângulos sem os quadrados delas: o
## HeightMapShape3D não aceita buracos.
func _refresh_collision_with_holes() -> void:
	var vertices: PackedVector3Array = _arrays[Mesh.ARRAY_VERTEX]
	var faces := PackedVector3Array()
	faces.resize(_grid_index_count)
	for k in _grid_index_count:
		faces[k] = vertices[_indices[k]]
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.set_faces(faces)
	var shape: CollisionShape3D = _body.get_child(0)
	shape.shape = trimesh
	shape.scale = Vector3.ONE
	shape.position = Vector3.ZERO
	_refresh_prop_collision()


## Uma forma por objeto, dentro do mesmo corpo do chão. A primeira forma do corpo é o chão.
func _refresh_prop_collision() -> void:
	for k in range(_body.get_child_count() - 1, 0, -1):
		var old := _body.get_child(k)
		_body.remove_child(old)
		old.free()
	var colliders := _lods.colliders
	for kind in _buffers.size():
		if ChunkBuilder.is_near_only(kind):
			continue
		for k in _buffers[kind].size() / 16:
			var shape := CollisionShape3D.new()
			shape.shape = colliders.shapes[kind]
			shape.transform = _instance(kind, k) * colliders.offsets[kind]
			_body.add_child(shape)


func has_collision() -> bool:
	return _body != null and version >= 0


func height_at(x: float, z: float) -> float:
	if _res == 0:
		return 0.0
	var fx := clampf((x - position.x) / _step, 0.0, _res - 0.001)
	var fz := clampf((z - position.z) / _step, 0.0, _res - 0.001)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var row := _res + 1
	var a := _ground[j * row + i]
	var b := _ground[j * row + i + 1]
	var c := _ground[(j + 1) * row + i]
	var d := _ground[(j + 1) * row + i + 1]
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)
