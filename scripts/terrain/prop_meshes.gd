class_name PropMeshes
extends RefCounted
## Malhas da vegetação e das rochas, vindas do Blender, e dos recursos soltos (a lasca), facetados e feitos por código. A ordem segue ChunkBuilder.Prop.

const TRUNK := Color(0.3, 0.2, 0.14)
## Cacto anime do Blender: corpo, espinhos, flor e miolo, cada um com a cor do próprio
## material e o AO na cor por vértice.
const CACTUS_SCENE := preload("res://models/cacto_anime.glb")
const CACTUS_HEIGHT := 4.5
const CACTUS_BASE := Color(0.38, 0.63, 0.36)
## Peça do cacto -> [rampa no shaders/prop_cactus.gdshader, força do AO]. O AO segue o
## material do Blender: elevado à força e esticado de 0,45 a 1, para o vale não ficar preto.
const CACTUS_PARTS := {
	"Cacto_Corpo": [0, 1.2], "Cacto_Espinhos": [1, 0.6], "Cacto_Flor": [2, 0.8],
	"Cacto_Miolo": [3, 0.8],
}
const CACTUS_AO_FLOOR := 0.45
## Pedras anime do Blender: um grupo de pedras (Pedra_Grande, Pedra_Media...) que vira uma
## malha só. A cor vem do material do arquivo e o AO, da cor por vértice.
const ROCKS_SCENE := preload("res://models/pedras_anime.glb")
const ROCK_HEIGHT := 3.0
## Usada se o material do arquivo não tiver cor.
const ROCK_BASE := Color(0.62, 0.66, 0.74)
## Minérios (fontes/minerios/LEIAME.md): pedras lascadas com veios em relevo, nas quatro formas
## de lá. A forma é a mesma para os três minérios; cada um pinta os nós Minerio_Rocha e
## Minerio_Veio com as próprias cores. As alturas são as dos montes de pedra que os minérios
## usavam antes, para o tamanho no mundo não mudar.
const ORE_MOUND := {"scene": preload("res://models/minerio_monte.glb"), "height": 3.0}
const ORE_BIG := {"scene": preload("res://models/minerio_pedregulho.glb"), "height": 3.5}
const ORE_CLUSTER := {"scene": preload("res://models/minerio_grupo.glb"), "height": 2.85}
const ORE_HANDFUL := {"scene": preload("res://models/minerio_punhado.glb"), "height": 1.65}
## Cada peça tem três tons, [escuro, base, claro], e o modelo diz qual vai em cada face (no verde
## da cor de vértice). Na rocha os tons parecem pinceladas; no veio o claro brilha, como cristal.
## Ferro: pedra escura com veios vermelhos, como o ícone do minério, para não confundir com o cobre.
const IRON_COLORS := {
	"Minerio_Rocha": [Color(0.24, 0.22, 0.25), Color(0.33, 0.31, 0.33), Color(0.46, 0.43, 0.45)],
	"Minerio_Veio": [Color(0.55, 0.12, 0.14), Color(0.78, 0.2, 0.2), Color(0.96, 0.42, 0.36)],
}
## Cobre: a pedra toda cor de ferrugem, com veios de um laranja mais vivo.
const COPPER_COLORS := {
	"Minerio_Rocha": [Color(0.55, 0.25, 0.15), Color(0.72, 0.38, 0.24), Color(0.86, 0.52, 0.34)],
	"Minerio_Veio": [Color(0.84, 0.44, 0.22), Color(0.95, 0.6, 0.34), Color(1.0, 0.78, 0.52)],
}
## Estanho: cinza lilás claro, com veios prateados puxando para o azul.
const TIN_COLORS := {
	"Minerio_Rocha": [Color(0.38, 0.39, 0.5), Color(0.5, 0.51, 0.6), Color(0.66, 0.67, 0.76)],
	"Minerio_Veio": [Color(0.62, 0.7, 0.84), Color(0.84, 0.9, 0.98), Color(0.98, 1.0, 1.0)],
}
## Os outros montes (fontes/pedras_anime/LEIAME.md): pedregulho, grupo de quatro e punhado de
## seis. O pedregulho mantém a diferença de tamanho que tem no Blender; o grupo e o punhado
## ficam uma vez e meia maiores que no Blender, para não sumirem no chão.
const ROCK_SHAPES := {
	ChunkBuilder.Prop.ROCK_BOULDER: {
		"scene": preload("res://models/pedras_anime_2.glb"), "height": 3.5,
	},
	ChunkBuilder.Prop.ROCK_GROUP: {
		"scene": preload("res://models/pedras_anime_3.glb"), "height": 2.85,
	},
	ChunkBuilder.Prop.ROCK_PEBBLES: {
		"scene": preload("res://models/pedras_anime_4.glb"), "height": 1.65,
	},
}


## Árvores anime feitas no Blender (guias/arvore-anime-folhagem.md). Cada modelo tem
## "<Nome>_Galhos" e "<Nome>_Folhas" e é escalado para a altura daqui, seja qual for o tamanho
## exportado.
const TREE := {
	"scene": preload("res://models/arvore_anime.glb"), "name": "Arvore", "height": 10.0,
	# Cacho de folhas pequenas de vários verdes (fontes/arvore_anime/folhas_cacho.py): a cor já
	# vem da imagem, então a base é branca.
	"leaves": preload("res://textures/folhas_cacho.png"),
	"base": Color(1.0, 1.0, 1.0), "ao_power": 0.6,
	# Marrom pastel e claro, mais leve que o tronco escuro do pinheiro.
	"trunk": Color(0.66, 0.53, 0.43),
	"ramp": [Color(0.36, 0.5, 0.62), Color(0.58, 0.72, 0.76), Color(0.82, 0.9, 0.86),
			Color(1.0, 1.0, 0.94)],
}
## Formas da árvore (fontes/arvore_anime/LEIAME.md), com o resto igual ao TREE. A altura mantém
## a diferença de tamanho que elas têm no Blender, na mesma escala da original.
const TREE_SHAPES := {
	ChunkBuilder.Prop.TREE_TALL: {
		"scene": preload("res://models/arvore_anime_2.glb"), "height": 11.8,
	},
	ChunkBuilder.Prop.TREE_WIDE: {
		"scene": preload("res://models/arvore_anime_3.glb"), "height": 8.5,
	},
	ChunkBuilder.Prop.TREE_BENT: {
		"scene": preload("res://models/arvore_anime_4.glb"), "height": 8.9,
	},
}
## Moita de fibra (fontes/arbusto_anime/LEIAME.md), com o resto igual ao TREE.
const BUSH := {
	"scene": preload("res://models/arbusto_anime.glb"), "name": "Arbusto", "height": 1.4,
}
## Depósito de argila (fontes/deposito_argila/LEIAME.md): blocos de argila sobre calçamento,
## direto no chão, uns 3,1 m, no tamanho real do modelo (o topo dos blocos). Cada nó leva a
## cor do próprio material.
const CLAY_SCENE := preload("res://models/deposito_argila.glb")
const CLAY_HEIGHT := 0.761
const CLAY_BASE := Color(0.8, 0.52, 0.38)
## Depósito de areia (fontes/deposito_areia/LEIAME.md): dunas e pedras direto no chão, montado
## como o de argila, no tamanho real do modelo (o topo da duna maior).
const SAND_SCENE := preload("res://models/deposito_areia.glb")
const SAND_HEIGHT := 0.48
const SAND_BASE := Color(0.8, 0.62, 0.38)
## Depósito de pedra (fontes/deposito_pedra/LEIAME.md), montado como o de argila. Os nós são
## "Pedra_*", que também casa com o padrão das pedras soltas: vale pelo arquivo, que é outro.
const STONE_DEPOSIT_SCENE := preload("res://models/deposito_pedra.glb")
const STONE_DEPOSIT_HEIGHT := 0.569
const STONE_DEPOSIT_BASE := Color(0.62, 0.62, 0.64)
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
		_merged(CACTUS_SCENE, "Cacto*", CACTUS_HEIGHT, CACTUS_BASE, CACTUS_PARTS),
		_merged(ROCKS_SCENE, "Pedra*", ROCK_HEIGHT, ROCK_BASE),
	]
	for kind: int in TREE_SHAPES:
		assert(meshes.size() == kind, "TREE_SHAPES fora da ordem de ChunkBuilder.Prop")
		meshes.append(_foliage_tree(TREE.merged(TREE_SHAPES[kind], true), trunk_material))
	for kind: int in ROCK_SHAPES:
		assert(meshes.size() == kind, "ROCK_SHAPES fora da ordem de ChunkBuilder.Prop")
		var shape: Dictionary = ROCK_SHAPES[kind]
		meshes.append(_merged(shape.scene, "Pedra*", shape.height, ROCK_BASE))
	# O ferro na ordem de ORE_KINDS: monte, pedregulho, grupo e punhado.
	var ore_shapes: Array[Dictionary] = [ORE_MOUND, ORE_BIG, ORE_CLUSTER, ORE_HANDFUL]
	for i in ChunkBuilder.ORE_KINDS.size():
		assert(meshes.size() == ChunkBuilder.ORE_KINDS[i], "ORE_KINDS fora da ordem de Prop")
		meshes.append(_ore(ore_shapes[i], IRON_COLORS))
	meshes.append(_foliage_tree(TREE.merged(BUSH, true), trunk_material))
	meshes.append_array(_resources())
	assert(meshes.size() == ChunkBuilder.PROP_COUNT, "Falta malha de algum tipo de Prop")
	# Shader próprio com as rampas do Blender, e sem contorno.
	var cactus_material := ShaderMaterial.new()
	cactus_material.shader = preload("res://shaders/prop_cactus.gdshader")
	cactus_material.set_shader_parameter("outline", false)
	meshes[ChunkBuilder.Prop.CACTUS].surface_set_material(0, cactus_material)
	for kind in ChunkBuilder.ROCK_KINDS + ChunkBuilder.ORE_KINDS:
		meshes[kind].surface_set_material(0, vertex_color_material)
	for kind in range(ChunkBuilder.Prop.CLAY, ChunkBuilder.PROP_COUNT):
		meshes[kind].surface_set_material(0, vertex_color_material)
	# Os depósitos dobram a base para seguir o relevo (TerrainChunk._with_ground_fit).
	var flat_material := vertex_color_material.duplicate() as ShaderMaterial
	flat_material.set_shader_parameter("follow_ground", true)
	flat_material.set_shader_parameter("ground_fit_radius", TerrainChunk.GROUND_FIT_RADIUS)
	flat_material.set_shader_parameter("ground_fit_steps", TerrainChunk.GROUND_FIT_STEPS)
	flat_material.set_shader_parameter("ground_fit_levels", TerrainChunk.GROUND_FIT_LEVELS)
	for kind in ChunkBuilder.FLAT_KINDS:
		meshes[kind].surface_set_material(0, flat_material)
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
	# Cada árvore tem a própria altura no vento (shaders/tree_wind.gdshaderinc), então o tronco
	# ganha uma cópia do material.
	var trunk_material := vertex_color_material.duplicate() as ShaderMaterial
	trunk_material.set_shader_parameter("tree_height", height)
	mesh.surface_set_material(0, trunk_material)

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


## Junta as peças cujo nome casa com `pattern` numa malha só, com a posição de cada uma, e
## escala o grupo para `height`. Cada peça leva a cor do próprio material (ou `fallback`).
## O prop_toon lê a cor por vértice como sRGB, então o AO entra convertido para sair linear.
## `parts_spec` (só no cacto) dá a cada peça o número da rampa, gravado no UV.x, e a força do AO.
## `tones_by_part` (nome da peça -> [escuro, base, claro]) vale por cima da cor do material: o
## verde da cor de vértice diz o tom da face (0 escuro, meio base, 1 claro).
static func _merged(source_scene: PackedScene, pattern: String, height: float,
		fallback: Color, parts_spec: Dictionary = {},
		tones_by_part: Dictionary = {}) -> ArrayMesh:
	var scene := source_scene.instantiate()
	var parts: Array[MeshInstance3D] = []
	for node in scene.find_children(pattern, "MeshInstance3D", true, false):
		parts.append(node)
	var top := 0.0
	for part in parts:
		top = maxf(top, (part.transform * part.mesh.get_aabb()).end.y)
	var scale := height / top

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for part in parts:
		var base := fallback
		var source := part.mesh.surface_get_material(0) as BaseMaterial3D
		if source != null:
			base = source.albedo_color
		var tones: Array = tones_by_part.get(part.name, [])
		var spec: Array = parts_spec.get(part.name, [0, 1.0])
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
			var occlusion := ao[i].r if i < ao.size() else 1.0
			if not parts_spec.is_empty():
				occlusion = lerpf(CACTUS_AO_FLOOR, 1.0, pow(occlusion, spec[1]))
				uvs.append(Vector2(spec[0], 0.0))
			var color := base
			if not tones.is_empty():
				var tone := ao[i].g
				color = tones[0] if tone < 0.1 else tones[2] if tone > 0.9 else tones[1]
			var shade := pow(occlusion, 1.0 / 2.2)
			colors.append(Color(color.r * shade, color.g * shade, color.b * shade))
		for index in arrays[Mesh.ARRAY_INDEX]:
			indices.append(first + index)
	scene.free()

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Um minério numa das formas de ORE_*, com os tons da rocha e do veio.
static func _ore(shape: Dictionary, colors: Dictionary) -> ArrayMesh:
	assert(colors.has("Minerio_Rocha") and colors.has("Minerio_Veio"), "Faltam cores do minério")
	return _merged(shape.scene, "Minerio_*", shape.height, colors.Minerio_Rocha[1], {}, colors)


## Os recursos do mundo, na ordem de ChunkBuilder.Prop a partir de CLAY.
static func _resources() -> Array[Mesh]:
	return [
		_merged(CLAY_SCENE, "Argila*", CLAY_HEIGHT, CLAY_BASE),
		_merged(SAND_SCENE, "Areia_*", SAND_HEIGHT, SAND_BASE),
		_ore(ORE_MOUND, COPPER_COLORS), _ore(ORE_BIG, COPPER_COLORS),
		_ore(ORE_MOUND, TIN_COLORS), _ore(ORE_BIG, TIN_COLORS),
		_flint(),
		_merged(STONE_DEPOSIT_SCENE, "Pedra_*", STONE_DEPOSIT_HEIGHT, STONE_DEPOSIT_BASE),
	]


## Punhado de pedrinhas lascadas no cinza da rocha, de 0,3 a 0,6 m: largas o bastante para
## aparecer na grama sem virar um monte.
static func _flint() -> ArrayMesh:
	var surface := _Facets.new()
	var dark := ROCK_BASE.darkened(0.18)
	surface.add_mound(Vector3.ZERO, 0.3, 0.42, 6, ROCK_BASE, 11)
	surface.add_mound(Vector3(0.42, 0.0, 0.2), 0.22, 0.3, 5, dark, 12)
	surface.add_mound(Vector3(-0.3, 0.0, 0.32), 0.18, 0.24, 6, ROCK_BASE, 13)
	surface.add_mound(Vector3(0.05, 0.0, -0.4), 0.16, 0.2, 5, dark, 14)
	return surface.commit()


## Peças convexas de faces planas, com uma cor por peça. Cada face tem os próprios vértices.
class _Facets:
	## Quanto os montes entram no chão, além do que o sorteio já afunda.
	const FOOT := -0.4

	var _vertices := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _colors := PackedColorArray()

	## Prisma que afina de `from` até `to`, fechado nas duas pontas.
	func add_spike(from: Vector3, to: Vector3, radius_from: float, radius_to: float, sides: int,
			color: Color) -> void:
		var axis := (to - from).normalized()
		var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.8 else Vector3.UP).normalized()
		_add_rings([_ring(from, side, axis, radius_from, sides),
				_ring(to, side, axis, radius_to, sides)], color)

	## Monte arredondado e irregular, com o pé enterrado.
	func add_mound(base: Vector3, radius: float, height: float, sides: int, color: Color,
			random_seed: int) -> void:
		var random := RandomNumberGenerator.new()
		random.seed = random_seed
		var rings: Array[PackedVector3Array] = []
		for level: Vector2 in [Vector2(1.1, FOOT / height), Vector2(1.0, 0.1), Vector2(0.75, 0.6),
				Vector2(0.35, 0.95)]:
			var ring := PackedVector3Array()
			for k in sides:
				var angle := TAU * k / sides
				ring.append(base + Vector3(cos(angle), 0.0, sin(angle)) * radius * level.x
						* random.randf_range(0.9, 1.1) + Vector3.UP * height * level.y)
			rings.append(ring)
		_add_rings(rings, color)

	func _ring(at: Vector3, side: Vector3, axis: Vector3, radius: float,
			sides: int) -> PackedVector3Array:
		var ring := PackedVector3Array()
		for k in sides:
			ring.append(at + side.rotated(axis, TAU * k / sides) * radius)
		return ring

	func _add_rings(rings: Array[PackedVector3Array], color: Color) -> void:
		var center := (_middle(rings[0]) + _middle(rings[-1])) * 0.5
		var sides := rings[0].size()
		for r in rings.size() - 1:
			for k in sides:
				var next := (k + 1) % sides
				_triangle(rings[r][k], rings[r][next], rings[r + 1][k], center, color)
				_triangle(rings[r][next], rings[r + 1][next], rings[r + 1][k], center, color)
		for cap: PackedVector3Array in [rings[0], rings[-1]]:
			for k in sides:
				_triangle(_middle(cap), cap[k], cap[(k + 1) % sides], center, color)

	func _middle(points: PackedVector3Array) -> Vector3:
		var sum := Vector3.ZERO
		for point in points:
			sum += point
		return sum / points.size()

	## A frente fica para o lado oposto a `center`: na Godot, os vértices em sentido horário.
	func _triangle(a: Vector3, b: Vector3, c: Vector3, center: Vector3, color: Color) -> void:
		var normal := (c - a).cross(b - a).normalized()
		var flip := normal.dot((a + b + c) / 3.0 - center) < 0.0
		if flip:
			normal = -normal
		_vertices.append_array([a, c, b] if flip else [a, b, c])
		for k in 3:
			_normals.append(normal)
			_colors.append(color)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
