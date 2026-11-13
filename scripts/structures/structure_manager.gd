class_name StructureManager
extends Node3D
## Põe na tela as estruturas (StructureSites) que estão no alcance de visão, com colisão, e
## tira as que ficaram longe. Só usa lugares que os chunks já calcularam, e só depois que o
## chunk do lugar está na tela com o chão aplainado, então nunca calcula nada pesado aqui.

## Torre abandonada do Blender (fontes/torre_anime/LEIAME.md): Torre, Muralha e Escombros,
## cada um com os materiais Pedra e Musgo e o AO na cor por vértice.
const TOWER_SCENE := preload("res://models/torre_anime.glb")
## O AO da torre é bem mais forte que o das pedras (blocos encostados, interior oco): é esticado
## de AO_FLOOR a 1 para ela não ficar mais escura que o resto do mundo. O interior continua
## mais escuro que a fachada, porque o Blender já o escureceu à parte.
const AO_FLOOR := 0.5
## Os lugares mudam devagar (só quando um chunk novo chega), então não precisa olhar todo frame.
const CHECK_INTERVAL := 0.5

var _chunks: ChunkManager
var _world: WorldGen = null
var _material := ShaderMaterial.new()
var _tower_mesh: ArrayMesh
var _tower_shape: ConcavePolygonShape3D
## Centro do lugar (Vector2) -> nó da estrutura.
var _placed: Dictionary = {}
var _timer := 0.0


func setup(chunks: ChunkManager) -> void:
	_chunks = chunks
	# O mesmo shader das pedras, para a torre pegar a mesma luz, sombra de nuvem e contorno.
	_material.shader = preload("res://shaders/prop_toon.gdshader")
	_material.set_shader_parameter("silhouette_only", true)
	_tower_mesh = merged_mesh(TOWER_SCENE, AO_FLOOR)
	_tower_mesh.surface_set_material(0, _material)
	# Malha exata na colisão: dá para subir a escada, entrar pela porta e andar nos escombros.
	_tower_shape = _tower_mesh.create_trimesh_shape()
	assert(_tower_shape != null, "Sem colisão para a torre")


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or _chunks == null or _chunks.world == null:
		return
	_timer = CHECK_INTERVAL
	if _chunks.world != _world:
		# Mundo novo (seed ou parâmetro mudou): os lugares antigos não valem mais.
		_world = _chunks.world
		for node: Node3D in _placed.values():
			node.queue_free()
		_placed.clear()
	var focus := _chunks.focus.global_position
	var here := Vector2(focus.x, focus.z)
	var reach := _chunks.view_distance()
	var wanted := {}
	for site in _world.structures.known_sites():
		var key := Vector2(site.x, site.z)
		if key.distance_to(here) > reach:
			continue
		var chunk := _chunks.chunk_at(site.x, site.z)
		if chunk == null or chunk.version != _world.version:
			continue
		wanted[key] = true
		if not _placed.has(key):
			_placed[key] = _spawn(site)
	for key: Vector2 in _placed.keys():
		if not wanted.has(key):
			_placed[key].queue_free()
			_placed.erase(key)


func _spawn(site: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Torre"
	root.position = Vector3(site.x, site.y, site.z)
	root.rotation.y = site.angle
	var view := MeshInstance3D.new()
	view.mesh = _tower_mesh
	root.add_child(view)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = _tower_shape
	body.add_child(shape)
	root.add_child(body)
	add_child(root)
	return root


## Quantas estruturas estão na tela agora (para testes e depuração).
func placed_count() -> int:
	return _placed.size()


## Junta todas as superfícies de todas as peças numa malha só, na posição de cada peça. A cor
## de cada vértice é a cor do material da superfície vezes o AO do Blender, esticado a partir
## de `ao_floor`. O prop_toon lê a
## cor por vértice como sRGB, então o AO entra convertido para sair linear (como em
## PropMeshes._merged).
static func merged_mesh(source_scene: PackedScene, ao_floor: float) -> ArrayMesh:
	var scene := source_scene.instantiate()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var place := Transform3D.IDENTITY
		var node: Node = part
		while node != scene:
			place = (node as Node3D).transform * place
			node = node.get_parent()
		for surface in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(surface) as BaseMaterial3D
			assert(source != null, "%s sem material na superfície %d" % [part.name, surface])
			var base := source.albedo_color
			var arrays := part.mesh.surface_get_arrays(surface)
			var ao: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			assert(ao != null and not ao.is_empty(), "%s sem AO na cor por vértice" % part.name)
			var first := vertices.size()
			for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				vertices.append(place * vertex)
			for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
				normals.append((place.basis * normal).normalized())
			for occlusion in ao:
				var shade := pow(lerpf(ao_floor, 1.0, occlusion.r), 1.0 / 2.2)
				colors.append(Color(base.r * shade, base.g * shade, base.b * shade))
			for index in arrays[Mesh.ARRAY_INDEX]:
				indices.append(first + index)
	scene.free()
	assert(not vertices.is_empty(), "Modelo da estrutura sem malha")

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
