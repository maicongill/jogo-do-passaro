class_name TerrainChunk
extends Node3D
## Um pedaço carregado do terreno: malha, água, vegetação e colisão.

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


## `tier` é a distância com que os objetos nascem: o ChunkManager passa a mais simples e
## depois sobe aos poucos até a certa.
func _init(chunk_coord: Vector2i, origin: Vector3, tier := PropLods.Tier.NEAR) -> void:
	coord = chunk_coord
	position = origin
	_tier = tier
	add_child(_terrain)
	add_child(_water)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
	_colors = data.arrays[Mesh.ARRAY_COLOR]
	_forest = data.arrays[Mesh.ARRAY_TEX_UV]
	_normals = data.arrays[Mesh.ARRAY_NORMAL]
	_res = data.res
	_step = data.step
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

	if _body != null:
		_refresh_collision()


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
	multimesh.mesh = _lods.mesh_for(kind, _tier)
	multimesh.instance_count = buffer.size() / 16
	multimesh.buffer = buffer
	instance.multimesh = multimesh
	instance.visibility_range_end = distance
	_show_tier(kind)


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
## chunk mudar depois, então isso é barato.
func grass_source() -> Dictionary:
	return {
		"origin": position, "res": _res, "step": _step, "ground": _ground,
		"colors": _colors, "normals": _normals, "weights": _grass,
		"forest": _forest,
	}


## Onde ficam as árvores do chunk, no espaço do mundo. Usado pelas folhas caindo.
func tree_transforms() -> Array[Transform3D]:
	var trees: Array[Transform3D] = []
	if _props.size() <= ChunkBuilder.Prop.TREE or _props[ChunkBuilder.Prop.TREE].multimesh == null:
		return trees
	var multimesh := _props[ChunkBuilder.Prop.TREE].multimesh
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
	var amount := 0.06 if kind == ChunkBuilder.Prop.ROCK else 0.12
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		# A instância pode ter sumido se o chunk foi refeito no meio da balançada.
		if index < multimesh.instance_count:
			var angle := sin(t * TAU * 2.0) * amount * (1.0 - t)
			multimesh.set_instance_transform(index,
					Transform3D(Basis(axis.normalized(), angle) * rest.basis, rest.origin)),
		0.0, 1.0, 0.35)


## Tira o objeto do chunk: some da tela e da colisão.
func remove_prop(kind: int, index: int) -> void:
	_buffers[kind] = _buffers[kind].slice(0, index * 16) + _buffers[kind].slice(index * 16 + 16)
	_cells[kind] = _cells[kind].slice(0, index * 2) + _cells[kind].slice(index * 2 + 2)
	_apply_props(kind, _buffers[kind], _props[kind].visibility_range_end)
	if _body != null:
		_refresh_prop_collision()


func set_prop_distance(distance: float) -> void:
	for instance in _props:
		instance.visibility_range_end = distance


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


## Uma forma por objeto, dentro do mesmo corpo do chão. A primeira forma do corpo é o chão.
func _refresh_prop_collision() -> void:
	for k in range(_body.get_child_count() - 1, 0, -1):
		var old := _body.get_child(k)
		_body.remove_child(old)
		old.free()
	var colliders := _lods.colliders
	for kind in _buffers.size():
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
