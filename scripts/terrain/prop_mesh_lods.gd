class_name PropMeshLods
extends RefCounted
## Níveis de detalhe das malhas mais pesadas da vegetação: a copa das árvores e o cacto. A
## própria Godot troca o nível pela distância (mesh LOD), também nas sombras. Num MultiMesh a
## troca vale para o chunk inteiro, pelo ponto dele mais perto da câmera.

## Copa: de tantos metros em diante ficam só essa parte dos cartões de folha, aumentados para
## a copa continuar cheia.
const LEAF_LODS := [
	{"distance": 60.0, "keep": 0.5, "size": 1.3},
	{"distance": 130.0, "keep": 0.25, "size": 1.7},
]
## A Godot guarda cada nível pelo tamanho do erro, e usa o nível quando o erro fica menor que um
## pixel. Isto converte a distância em erro para a tela de 1920 de largura e o campo de visão de 75°.
const ERROR_PER_METER := 0.00142
## Cada cartão tem dois triângulos e quatro vértices só dele.
const CARD_VERTICES := 4
const CARD_INDICES := 6


## As mesmas malhas, com níveis de detalhe nas pesadas.
static func build(meshes: Array[Mesh]) -> Array[Mesh]:
	var result: Array[Mesh] = []
	for kind in meshes.size():
		if ChunkBuilder.is_tree(kind) or kind == ChunkBuilder.Prop.PINE:
			result.append(_tree(meshes[kind]))
		elif kind == ChunkBuilder.Prop.CACTUS:
			result.append(_simplified(meshes[kind]))
		else:
			result.append(meshes[kind])
	return result


static func _tree(source: ArrayMesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(0))
	var leaves := source.surface_get_arrays(1)
	var lods := _leaf_lods(leaves)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves, [], lods)
	for surface in 2:
		mesh.surface_set_material(surface, source.surface_get_material(surface))
	mesh.custom_aabb = source.custom_aabb
	return mesh


## Junta no fim de `arrays` os cartões aumentados de cada nível e devolve os índices deles.
static func _leaf_lods(arrays: Array) -> Dictionary:
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var count := indices.size() / CARD_INDICES
	assert((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == count * CARD_VERTICES,
			"A copa não é feita só de cartões separados")
	var order: Array[int] = []
	order.assign(range(count))
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for k in range(count - 1, 0, -1):
		var other := random.randi_range(0, k)
		var swap := order[k]
		order[k] = order[other]
		order[other] = swap

	var lods := {}
	for level: Dictionary in LEAF_LODS:
		var lod := PackedInt32Array()
		for k in ceili(count * level.keep):
			var copies := {}
			for i in CARD_INDICES:
				var vertex := indices[order[k] * CARD_INDICES + i]
				if not copies.has(vertex):
					copies[vertex] = _copy_vertex(arrays, vertex, level.size)
				lod.append(copies[vertex])
			assert(copies.size() == CARD_VERTICES, "Cartão de folha fora do padrão")
		lods[level.distance * ERROR_PER_METER] = lod
	return lods


## Repete o vértice no fim, com o canto do cartão (UV2) mais longe do centro.
static func _copy_vertex(arrays: Array, vertex: int, size: float) -> int:
	var total := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for type in Mesh.ARRAY_MAX:
		if arrays[type] == null or type == Mesh.ARRAY_INDEX:
			continue
		var width: int = arrays[type].size() / total
		for k in width:
			var value: Variant = arrays[type][vertex * width + k]
			arrays[type].append(value * size if type == Mesh.ARRAY_TEX_UV2 else value)
	return total


## Malha fechada: a simplificação pronta da Godot, a mesma da importação de modelos.
static func _simplified(source: ArrayMesh) -> ArrayMesh:
	var importer := ImporterMesh.new()
	for surface in source.get_surface_count():
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(surface), [], {},
				source.surface_get_material(surface))
	importer.generate_lods(60.0, 25.0, [])
	assert(importer.get_surface_lod_count(0) > 0, "A malha não gerou níveis de detalhe")
	var mesh := importer.get_mesh()
	mesh.custom_aabb = source.custom_aabb
	return mesh
