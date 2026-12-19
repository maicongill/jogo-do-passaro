class_name StructureManager
extends Node3D
## Põe na tela as estruturas (StructureSites) que estão no alcance de visão e tira as que
## ficaram longe. Cada torre é montada pelo TowerBuilder numa thread, com os parâmetros e a
## semente do lugar dela, e entra na tela quando fica pronta. Só usa lugares que os chunks já
## calcularam, e só depois que o chunk do lugar está na tela com o chão aplainado.
##
## A pedra aparece até o alcance de visão; a vegetação (hera, capim e flores) só até
## VEGETATION_DISTANCE e sem sombra. A colisão (a malha da pedra) é criada quando o jogador
## chega a COLLISION_DISTANCE: montar a forma custa uns 20 ms por torre, então só as torres de
## que ele se aproxima pagam isso.

## Os lugares mudam devagar (só quando um chunk novo chega), então não precisa olhar todo frame.
const CHECK_INTERVAL := 0.5
const VEGETATION_DISTANCE := 150.0
const COLLISION_DISTANCE := 120.0

var _chunks: ChunkManager
var _world: WorldGen = null
var _material := ShaderMaterial.new()
## Centro do lugar (Vector2) -> nó da torre na tela.
var _placed: Dictionary = {}
## Centro do lugar -> id da tarefa que está montando a torre.
var _building: Dictionary = {}
## Torres montadas esperando a thread principal: [centro, lugar, resultado do TowerBuilder,
## versão do mundo].
var _done: Array = []
var _done_mutex := Mutex.new()
var _timer := 0.0


func setup(chunks: ChunkManager) -> void:
	_chunks = chunks
	# O mesmo shader das pedras, para a torre pegar a mesma luz, sombra de nuvem e contorno.
	_material.shader = preload("res://shaders/prop_toon.gdshader")
	_material.set_shader_parameter("silhouette_only", true)


func _exit_tree() -> void:
	# As tarefas guardam uma referência a este nó: espera todas antes de ele sumir.
	for task: int in _building.values():
		WorkerThreadPool.wait_for_task_completion(task)
	_building.clear()


func _process(delta: float) -> void:
	if _chunks == null or _chunks.world == null:
		return
	_collect()
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_INTERVAL
	if _chunks.world != _world:
		# Mundo novo (seed ou parâmetro mudou): os lugares antigos não valem mais. As tarefas em
		# andamento terminam, mas o resultado delas é descartado pela versão.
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
		if not _placed.has(key) and not _building.has(key):
			_building[key] = WorkerThreadPool.add_task(
					_build_job.bind(key, site, _world.version), false, "Torre")
	for key: Vector2 in _placed.keys():
		if not wanted.has(key):
			_placed[key].queue_free()
			_placed.erase(key)
			continue
		if key.distance_to(here) < COLLISION_DISTANCE:
			_add_collision(_placed[key])


## Roda numa thread: só monta os dados da torre.
func _build_job(key: Vector2, site: Dictionary, world_version: int) -> void:
	var result := TowerBuilder.build_arrays(site.params, site.seed)
	_done_mutex.lock()
	_done.append([key, site, result, world_version])
	_done_mutex.unlock()


## Torres que as threads terminaram: cria as malhas e põe na tela.
func _collect() -> void:
	_done_mutex.lock()
	var finished := _done
	_done = []
	_done_mutex.unlock()
	for entry: Array in finished:
		var key: Vector2 = entry[0]
		var task: int = _building[key]
		_building.erase(key)
		WorkerThreadPool.wait_for_task_completion(task)
		if entry[3] != _world.version:
			continue
		_placed[key] = _spawn(entry[1], entry[2])


func _spawn(site: Dictionary, built: Dictionary) -> Node3D:
	var result: Dictionary = built
	for warning: String in result.warnings:
		push_error("Torre em (%.0f, %.0f): %s" % [site.x, site.z, warning])
	var root := Node3D.new()
	root.name = "Torre"
	root.position = Vector3(site.x, site.y, site.z)
	root.rotation.y = site.angle
	var stone := MeshInstance3D.new()
	stone.name = "Pedra"
	stone.mesh = TowerBuilder.mesh_from(result.stone)
	stone.mesh.surface_set_material(0, _material)
	root.add_child(stone)
	var vegetation_mesh := TowerBuilder.mesh_from(result.vegetation)
	if vegetation_mesh != null:
		vegetation_mesh.surface_set_material(0, _material)
		var vegetation := MeshInstance3D.new()
		vegetation.name = "Vegetacao"
		vegetation.mesh = vegetation_mesh
		vegetation.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vegetation.visibility_range_end = VEGETATION_DISTANCE
		root.add_child(vegetation)
	add_child(root)
	return root


## Colisão pela malha da pedra: dá para subir a escada, entrar pela porta e andar nos escombros.
func _add_collision(root: Node3D) -> void:
	if root.has_node("Colisao"):
		return
	var stone := root.get_node("Pedra") as MeshInstance3D
	var shape := CollisionShape3D.new()
	shape.shape = stone.mesh.create_trimesh_shape()
	assert(shape.shape != null, "Torre sem colisão")
	var body := StaticBody3D.new()
	body.name = "Colisao"
	body.add_child(shape)
	root.add_child(body)


## Quantas estruturas estão na tela agora (para testes e depuração).
func placed_count() -> int:
	return _placed.size()
