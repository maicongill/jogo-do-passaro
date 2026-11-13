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


## `tier` é a distância com que os objetos nascem: o ChunkManager passa a mais simples e
## depois sobe aos poucos até a certa.
func _init(chunk_coord: Vector2i, origin: Vector3, tier := PropLods.Tier.NEAR) -> void:
	coord = chunk_coord
	position = origin
	_tier = tier
	add_child(_terrain)
	add_child(_water)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func apply(data: Dictionary, terrain_material: Material, water_material: Material,
		lods: PropLods, prop_distance: float) -> void:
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
	for kind in buffers.size():
		_apply_props(kind, buffers[kind], prop_distance)

	if _body != null:
		_refresh_collision()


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
