class_name PropMeshes
extends RefCounted
## Malhas da vegetação e das rochas. Árvore, pinheiro e rocha vêm do Blender; o cacto é
## low-poly feito por código com cor por vértice. A ordem segue ChunkBuilder.Prop.

const TRUNK := Color(0.3, 0.2, 0.14)
const CACTUS_DARK := Color(0.16, 0.42, 0.24)
const CACTUS_LIGHT := Color(0.3, 0.58, 0.3)
## Pedras anime do Blender: um grupo de pedras (Pedra_Grande, Pedra_Media...) que vira uma
## malha só. A cor vem do material do arquivo e o AO, da cor por vértice.
const ROCKS_SCENE := preload("res://models/pedras_anime.glb")
const ROCK_HEIGHT := 3.0
## Usada se o material do arquivo não tiver cor.
const ROCK_BASE := Color(0.62, 0.66, 0.74)


## Árvores anime feitas no Blender (guias/arvore-anime-folhagem.md). Cada modelo tem
## "<Nome>_Galhos" e "<Nome>_Folhas" e é escalado para a altura daqui, seja qual for o tamanho
## exportado.
const TREE := {
	"scene": preload("res://models/arvore_anime.glb"), "name": "Arvore", "height": 10.0,
	"leaves": preload("res://textures/folha_pincelada.png"),
	"base": Color(0.5, 0.78, 0.26), "ao_power": 0.6,
	# Marrom pastel e claro, mais leve que o tronco escuro do pinheiro.
	"trunk": Color(0.66, 0.53, 0.43),
	"ramp": [Color(0.36, 0.5, 0.62), Color(0.58, 0.72, 0.76), Color(0.82, 0.9, 0.86),
			Color(1.0, 1.0, 0.94)],
}
## Agulhas num verde mais frio e escuro que a árvore. O AO do pinheiro é mais uniforme, então
## pesa menos.
const PINE := {
	"scene": preload("res://models/pinheiro_anime.glb"), "name": "Pinheiro", "height": 12.0,
	"leaves": preload("res://textures/agulhas_pincelada.png"),
	"base": Color(0.3, 0.62, 0.4), "ao_power": 0.35,
	"ramp": [Color(0.34, 0.46, 0.62), Color(0.55, 0.68, 0.78), Color(0.8, 0.88, 0.88),
			Color(1.0, 1.0, 0.95)],
}
## Quanto o vento pode tirar um tufo do lugar, para a folga do AABB.
const WIND_MARGIN := 0.4
## Onde cada degrau da rampa de luz começa: 0 é o lado contrário ao sol, 1 é de frente.
const FOLIAGE_RAMP_OFFSETS := [0.0, 0.38, 0.56, 0.74]


## Cada malha já leva os próprios materiais, então quem desenha não precisa de material
## próprio. `vertex_color_material` pinta o que tem cor por vértice.
static func build_all(vertex_color_material: Material) -> Array[Mesh]:
	# Tronco com a marca de vegetação, para o contorno poder pular a árvore inteira.
	var trunk_material := vertex_color_material.duplicate() as ShaderMaterial
	trunk_material.set_shader_parameter("vegetation", true)
	var meshes: Array[Mesh] = [
		_foliage_tree(TREE, trunk_material), _foliage_tree(PINE, trunk_material),
		_cactus(), _rock(),
	]
	for kind in range(2, meshes.size()):
		meshes[kind].surface_set_material(0, vertex_color_material)
	return meshes


## Material da copa de uma árvore feita por `_foliage_tree`, ou nulo para os outros objetos.
static func foliage_material(mesh: Mesh) -> ShaderMaterial:
	if mesh.get_surface_count() < 2:
		return null
	return mesh.surface_get_material(1) as ShaderMaterial


## Os galhos não têm UV, então ganham a cor do tronco por vértice. Na copa, cada cartão fica
## fechado no próprio centro com o canto guardado no UV2, e o shader abre o cartão de frente
## para a câmera.
static func _foliage_tree(spec: Dictionary, vertex_color_material: Material) -> ArrayMesh:
	var scene: Node = spec.scene.instantiate()
	var branches_part: String = spec.name + "_Galhos"
	var leaves_part: String = spec.name + "_Folhas"
	var top := 0.0
	for part in [branches_part, leaves_part]:
		top = maxf(top, _part_mesh(scene, part).get_aabb().end.y)
	var height: float = spec.height
	var scale := height / top
	var mesh := ArrayMesh.new()

	var branches := _scaled_arrays(scene, branches_part, scale)
	var colors := PackedColorArray()
	colors.resize((branches[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	colors.fill(spec.get("trunk", TRUNK))
	branches[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, branches)
	mesh.surface_set_material(0, vertex_color_material)

	var leaves := _scaled_arrays(scene, leaves_part, scale)
	if leaves[Mesh.ARRAY_TEX_UV2] == null:
		_collapse_cards(leaves)
	else:
		var given: PackedVector2Array = leaves[Mesh.ARRAY_TEX_UV2]
		for i in given.size():
			given[i] *= scale
		leaves[Mesh.ARRAY_TEX_UV2] = given
	var reach := 0.0
	for corner: Vector2 in leaves[Mesh.ARRAY_TEX_UV2]:
		reach = maxf(reach, corner.length())
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves)
	var crown := mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var crown_box := AABB(crown[0], Vector3.ZERO)
	for point in crown:
		crown_box = crown_box.expand(point)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/prop_textured.gdshader")
	material.set_shader_parameter("albedo_tex", spec.leaves)
	material.set_shader_parameter("billboard", true)
	material.set_shader_parameter("tint", spec.base)
	material.set_shader_parameter("light_ramp", _foliage_ramp(spec.ramp))
	material.set_shader_parameter("ao_power", spec.ao_power)
	material.set_shader_parameter("crown_center", crown_box.get_center())
	material.set_shader_parameter("crown_radius", crown_box.size.length() * 0.5)
	material.set_shader_parameter("tree_height", height)
	mesh.surface_set_material(1, material)

	# Os cartões fechados deixam o AABB menor que a copa aberta, e o vento ainda move os
	# tufos; sem a folga a árvore some na borda da tela.
	mesh.custom_aabb = mesh.get_aabb().grow(reach + WIND_MARGIN)
	scene.free()
	return mesh


## Rampa de luz da copa em degraus, multiplicando a cor base: lado de baixo verde-azulado,
## meio-tom e topo cheio, como na referência grama_3.
static func _foliage_ramp(colors: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	gradient.offsets = PackedFloat32Array(FOLIAGE_RAMP_OFFSETS)
	gradient.colors = PackedColorArray(colors)
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	texture.width = 64
	return texture


static func _part_mesh(scene: Node, part: String) -> Mesh:
	return (scene.find_child(part, true, false) as MeshInstance3D).mesh


static func _scaled_arrays(scene: Node, part: String, scale: float) -> Array:
	var arrays := _part_mesh(scene, part).surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		vertices[i] *= scale
	arrays[Mesh.ARRAY_VERTEX] = vertices
	return arrays


## Para quando o modelo é exportado com os cartões abertos e sem o UV2 (o passo 4.A do guia
## desligado). Acha cada cartão pelos triângulos ligados, fecha os cantos no centro e guarda
## no UV2 o canto nos eixos da textura: x para a direita e y para cima da folha.
static func _collapse_cards(arrays: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parent := PackedInt32Array()
	parent.resize(vertices.size())
	for i in parent.size():
		parent[i] = i
	for t in range(0, indices.size(), 3):
		for k in [1, 2]:
			var a := _root(parent, indices[t])
			var b := _root(parent, indices[t + k])
			parent[a] = b

	var cards := {}
	for i in vertices.size():
		var card := _root(parent, i)
		if not cards.has(card):
			cards[card] = []
		cards[card].append(i)

	var corners := PackedVector2Array()
	corners.resize(vertices.size())
	for members: Array in cards.values():
		var center := Vector3.ZERO
		var uv_center := Vector2.ZERO
		for i in members:
			center += vertices[i]
			uv_center += uvs[i]
		center /= members.size()
		uv_center /= members.size()
		# O V da textura cresce para baixo, por isso o eixo de cima usa o V invertido.
		var right := Vector3.ZERO
		var up := Vector3.ZERO
		for i in members:
			right += (vertices[i] - center) * (uvs[i].x - uv_center.x)
			up -= (vertices[i] - center) * (uvs[i].y - uv_center.y)
		right = right.normalized()
		up = (up - right * up.dot(right)).normalized()
		for i in members:
			var offset := vertices[i] - center
			corners[i] = Vector2(offset.dot(right), offset.dot(up))
			vertices[i] = center
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV2] = corners


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i


static func _cactus() -> ArrayMesh:
	var surface := _Surface.new()
	surface.add_cylinder(Vector3.ZERO, 0.5, 0.42, 4.2, CACTUS_DARK, CACTUS_LIGHT)
	surface.add_cylinder(Vector3(0.45, 1.7, 0), 0.26, 0.26, 0.9, CACTUS_DARK, CACTUS_DARK, Vector3.RIGHT)
	surface.add_cylinder(Vector3(1.3, 1.6, 0), 0.28, 0.22, 1.5, CACTUS_DARK, CACTUS_LIGHT)
	surface.add_cylinder(Vector3(-0.45, 2.4, 0), 0.24, 0.24, 0.8, CACTUS_DARK, CACTUS_DARK, Vector3.LEFT)
	surface.add_cylinder(Vector3(-1.2, 2.3, 0), 0.26, 0.2, 1.2, CACTUS_DARK, CACTUS_LIGHT)
	return surface.commit()


## Junta as pedras do arquivo com a posição de cada uma e escala o grupo para ROCK_HEIGHT.
## O prop_toon lê a cor por vértice como sRGB, então o AO entra convertido para sair linear.
static func _rock() -> ArrayMesh:
	var scene := ROCKS_SCENE.instantiate()
	var parts: Array[MeshInstance3D] = []
	for node in scene.find_children("Pedra*", "MeshInstance3D", true, false):
		parts.append(node)
	var top := 0.0
	for part in parts:
		top = maxf(top, (part.transform * part.mesh.get_aabb()).end.y)
	var scale := ROCK_HEIGHT / top

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for part in parts:
		var base := ROCK_BASE
		var source := part.mesh.surface_get_material(0) as BaseMaterial3D
		if source != null:
			base = source.albedo_color
		var arrays := part.mesh.surface_get_arrays(0)
		var first := vertices.size()
		var place := Transform3D.IDENTITY.scaled(Vector3.ONE * scale) * part.transform
		for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			vertices.append(place * vertex)
		for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
			normals.append((part.transform.basis * normal).normalized())
		var ao: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null \
				else PackedColorArray()
		for i in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			var shade := pow(ao[i].r, 1.0 / 2.2) if i < ao.size() else 1.0
			colors.append(Color(base.r * shade, base.g * shade, base.b * shade))
		for index in arrays[Mesh.ARRAY_INDEX]:
			indices.append(first + index)
	scene.free()

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


class _Surface:
	var _vertices := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _colors := PackedColorArray()
	var _indices := PackedInt32Array()

	func add_cylinder(base: Vector3, radius_bottom: float, radius_top: float, height: float,
			color_bottom: Color, color_top: Color, axis := Vector3.UP) -> void:
		var sides := 7
		var side_a := Vector3.FORWARD if axis != Vector3.FORWARD else Vector3.UP
		var side_b := axis.cross(side_a)
		var first := _vertices.size()
		for ring in 2:
			var radius := radius_top if ring == 1 else radius_bottom
			for k in sides:
				var angle := TAU * k / sides
				var out := side_a * cos(angle) + side_b * sin(angle)
				_vertices.append(base + axis * height * ring + out * radius)
				_normals.append((out + axis * 0.35).normalized())
				_colors.append(color_top if ring == 1 else color_bottom)
		for k in sides:
			var a := first + k
			var b := first + (k + 1) % sides
			var c := a + sides
			var d := b + sides
			_triangle(a, c, b)
			_triangle(b, c, d)

	func _triangle(a: int, b: int, c: int) -> void:
		_indices.append(a)
		_indices.append(b)
		_indices.append(c)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_INDEX] = _indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
