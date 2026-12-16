class_name Butterflies
## Borboletas voando em volta de pontos fixos perto das flores. A GrassField sorteia os pontos
## junto com as flores de cada bloco e põe um MultiMesh por bloco (make_node); o voo e a batida
## das asas são todos do shaders/butterfly.gdshader. Daqui saem a malha, o material e o
## desenho das asas, feitos uma vez e usados por todos os blocos.

const VARIANTS := ["laranja", "amarela", "azul", "branca"]
## Uma asa na escala 1, em metros: da dobradiça até a ponta e da frente até atrás.
const WING_SPAN := 0.08
const WING_LENGTH := 0.1
const CELL := 256
## Coordenadas do desenho numa grade de 128 por asa, como as flores (GrassField._blot).
const GRID := 128
## Uniformes do material que vêm do painel (TerrainParams), com o parâmetro de cada um.
const PARAMS := {"flight_radius": "butterfly_radius", "flight_height": "butterfly_height",
		"flight_speed": "butterfly_speed", "flap_speed": "butterfly_flap"}


static func make_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/butterfly.gdshader")
	material.set_shader_parameter("wings", _wing_atlas())
	material.set_shader_parameter("variants", VARIANTS.size())
	return material


## Passa os parâmetros do voo do painel para o material. Mudam sem refazer os blocos.
static func configure(material: ShaderMaterial, params: TerrainParams) -> void:
	for uniform: String in PARAMS:
		material.set_shader_parameter(uniform, params.f(PARAMS[uniform]))


## Uma borboleta no buffer do MultiMesh: tamanho, ponto do voo no mundo, fase e desenho.
static func append(buffer: PackedFloat32Array, anchor: Vector3, size: float, phase: float,
		variant: int) -> void:
	buffer.append_array(PackedFloat32Array([
		size, 0, 0, anchor.x,
		0, size, 0, anchor.y,
		0, 0, size, anchor.z,
		phase, variant, 0, 0,
	]))


## `reach` é até onde o voo vai do ponto: a caixa de visibilidade cobre os pontos e essa
## folga, senão a borboleta some quando sai da caixa da malha.
static func make_node(buffer: PackedFloat32Array, mesh: Mesh, material: ShaderMaterial,
		reach: float) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# O buffer vai inteiro e sem interpolação de física: senão o MultiMesh começa na origem.
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.material_override = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = buffer.size() / 16
	multimesh.buffer = buffer
	node.multimesh = multimesh
	var box := AABB(Vector3(buffer[3], buffer[7], buffer[11]), Vector3.ZERO)
	for k in multimesh.instance_count:
		box = box.expand(Vector3(buffer[k * 16 + 3], buffer[k * 16 + 7], buffer[k * 16 + 11]))
	node.custom_aabb = box.grow(reach)
	return node


## Duas asas deitadas, presas no eixo Z (o corpo), com a frente em -Z. As duas usam o mesmo
## desenho, espelhado: UV.x vai de 0 na dobradiça até 1 na ponta.
static func make_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var front := -WING_LENGTH * 0.5
	var back := WING_LENGTH * 0.5
	for side in [1.0, -1.0]:
		var first := vertices.size()
		vertices.append_array(PackedVector3Array([
			Vector3(0, 0, front), Vector3(side * WING_SPAN, 0, front),
			Vector3(side * WING_SPAN, 0, back), Vector3(0, 0, back),
		]))
		uvs.append_array(PackedVector2Array([
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1),
		]))
		for k in 4:
			normals.append(Vector3.UP)
		indices.append_array(PackedInt32Array([
			first, first + 1, first + 2, first, first + 2, first + 3,
		]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Uma asa direita por desenho: a dobradiça à esquerda (x = 0) e a frente em cima (y = 0).
## Asa da frente grande e pontuda, asa de trás redonda, borda escura com pintas, nervuras e
## o corpo com a antena encostado na dobradiça.
static func _wing_atlas() -> ImageTexture:
	var image := Image.create(CELL * VARIANTS.size(), CELL, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for k in VARIANTS.size():
		var cell := Rect2i(k * CELL, 0, CELL, CELL)
		var o := Vector2(k * GRID, 0)
		var colors := _colors(VARIANTS[k])
		var fore := [o + Vector2(6, 52), o + Vector2(120, 16), 30.0]
		var hind := [o + Vector2(6, 66), o + Vector2(90, 114), 27.0]
		for wing in [hind, fore]:
			GrassField._petal_shaded(image, wing[0], wing[1], wing[2], colors.edge,
					colors.base, colors.tip, cell)
			for turn in [-0.35, 0.0, 0.35]:
				var dir: Vector2 = (wing[1] - wing[0]).rotated(turn) * 0.8
				GrassField._stroke(image, wing[0], wing[0] + dir, 0.7, 0.4, colors.vein, cell)
			# Pintas claras ao longo da borda.
			for i in 5:
				var t := 0.45 + i * 0.11
				var along: Vector2 = wing[0].lerp(wing[1], t)
				var across: Vector2 = (wing[1] - wing[0]).normalized().orthogonal()
				var reach: float = wing[2] * sqrt(sin(PI * lerpf(0.05, 0.95, t))) * 0.86
				for s in [-1.0, 1.0]:
					GrassField._blot(image, along + across * s * reach, 1.6, colors.dots, cell)
		# Mancha própria do desenho, no meio da asa da frente.
		GrassField._shaded_disc(image, o + Vector2(70, 34), 9, colors.spot_edge, colors.spot,
				cell, Vector2.ZERO)
		# Corpo e antena; a outra metade vem da asa espelhada.
		GrassField._stroke(image, o + Vector2(2, 26), o + Vector2(2, 104), 3.2, 1.8,
				Color(0.14, 0.1, 0.1), cell)
		GrassField._stroke(image, o + Vector2(2, 26), o + Vector2(12, 2), 0.7, 0.6,
				Color(0.14, 0.1, 0.1), cell)
		GrassField._blot(image, o + Vector2(12, 3), 1.6, Color(0.14, 0.1, 0.1), cell)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _colors(variant: String) -> Dictionary:
	match variant:
		"laranja":
			return {"edge": Color(0.16, 0.09, 0.07), "base": Color(0.88, 0.36, 0.06),
					"tip": Color(1.0, 0.68, 0.2), "vein": Color(0.2, 0.1, 0.07),
					"dots": Color(1.0, 0.98, 0.9), "spot": Color(1.0, 0.8, 0.35),
					"spot_edge": Color(0.95, 0.55, 0.12)}
		"amarela":
			return {"edge": Color(0.55, 0.42, 0.05), "base": Color(0.95, 0.82, 0.2),
					"tip": Color(1.0, 0.97, 0.6), "vein": Color(0.75, 0.6, 0.12),
					"dots": Color(1.0, 1.0, 0.85), "spot": Color(1.0, 0.6, 0.15),
					"spot_edge": Color(0.9, 0.45, 0.1)}
		"azul":
			return {"edge": Color(0.08, 0.1, 0.28), "base": Color(0.14, 0.28, 0.82),
					"tip": Color(0.45, 0.72, 1.0), "vein": Color(0.1, 0.16, 0.45),
					"dots": Color(0.9, 0.95, 1.0), "spot": Color(0.75, 0.9, 1.0),
					"spot_edge": Color(0.35, 0.6, 1.0)}
		"branca":
			return {"edge": Color(0.62, 0.63, 0.6), "base": Color(0.88, 0.89, 0.84),
					"tip": Color(1.0, 1.0, 0.97), "vein": Color(0.72, 0.73, 0.7),
					"dots": Color(1.0, 1.0, 1.0), "spot": Color(0.2, 0.18, 0.18),
					"spot_edge": Color(0.3, 0.28, 0.28)}
	push_error("Borboleta sem cores: %s" % variant)
	return {}
