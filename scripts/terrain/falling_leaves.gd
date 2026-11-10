class_name FallingLeaves
extends Node3D
## Folhas caindo das copas (guias/arvore-anime-folhagem.md, 4.E). Só as árvores mais perto da
## câmera soltam folhas: um grupo pequeno de emissores passa de árvore em árvore conforme a
## câmera anda, e o resto da floresta não custa nada.

const MAX_TREES := 10
const RADIUS := 45.0
const LIFETIME := 7.0
const LEAF_SIZE := 0.45

var _emitters: Array[GPUParticles3D] = []
## Árvore de cada emissor, pela posição da base. INF quando está livre.
var _trees: Array[Vector3] = []
var _crown_center := Vector3.ZERO
var _amount := 8
var _enabled := true


## `tree_mesh` é a árvore de PropMeshes: a copa e a cor das folhas vêm do material dela.
func setup(tree_mesh: Mesh) -> void:
	var source := tree_mesh.surface_get_material(1) as ShaderMaterial
	_crown_center = source.get_shader_parameter("crown_center")
	var crown_radius: float = source.get_shader_parameter("crown_radius")

	var leaf_material := source.duplicate() as ShaderMaterial
	leaf_material.set_shader_parameter("billboard", false)
	leaf_material.set_shader_parameter("wind_strength", 0.0)
	leaf_material.set_shader_parameter("side_darkening", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * LEAF_SIZE
	quad.material = leaf_material

	var process := ParticleProcessMaterial.new()
	# Nascem na casca da copa: as que nascessem lá dentro cairiam escondidas pelas folhas.
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	process.emission_sphere_radius = crown_radius * 0.6
	process.spread = 180.0
	process.initial_velocity_min = 0.1
	process.initial_velocity_max = 0.4
	# Queda lenta, puxada pelo mesmo vento do shader da copa.
	process.gravity = Vector3(0.3, -0.75, 0.1)
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -140.0
	process.angular_velocity_max = 140.0
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 1.5
	process.turbulence_noise_scale = 3.0
	process.turbulence_influence_min = 0.05
	process.turbulence_influence_max = 0.15
	process.scale_min = 0.7
	process.scale_max = 1.2
	# Some no fim da vida, em vez de atravessar o chão.
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 1.0))
	fade.add_point(Vector2(0.85, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var fade_texture := CurveTexture.new()
	fade_texture.curve = fade
	process.scale_curve = fade_texture

	for k in MAX_TREES:
		var emitter := GPUParticles3D.new()
		emitter.process_material = process
		emitter.draw_pass_1 = quad
		emitter.amount = _amount
		emitter.lifetime = LIFETIME
		emitter.preprocess = LIFETIME
		emitter.randomness = 1.0
		emitter.local_coords = false
		emitter.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		emitter.visibility_aabb = AABB(Vector3(-8, -14, -8), Vector3(16, 20, 16))
		emitter.emitting = false
		add_child(emitter)
		_emitters.append(emitter)
		_trees.append(Vector3.INF)


func configure(enabled: bool, amount: int) -> void:
	_enabled = enabled
	visible = enabled
	if amount != _amount:
		_amount = amount
		for emitter in _emitters:
			emitter.amount = amount
	if not enabled:
		for k in _emitters.size():
			_release(k)


## Passa os emissores para as árvores mais perto de `eye`. Emissor que continua na mesma
## árvore não é mexido; as folhas já soltas ficam no mundo quando ele troca de árvore.
func update(chunks: Array, eye: Vector3, chunk_size: float) -> void:
	if not _enabled or _emitters.is_empty():
		return
	var nearest: Array[Transform3D] = []
	var reach := RADIUS + chunk_size
	for chunk: TerrainChunk in chunks:
		var middle := chunk.position + Vector3(chunk_size, 0.0, chunk_size) * 0.5
		if Vector2(middle.x - eye.x, middle.z - eye.z).length() > reach:
			continue
		for tree in chunk.tree_transforms():
			if tree.origin.distance_to(eye) < RADIUS:
				nearest.append(tree)
	nearest.sort_custom(func(a: Transform3D, b: Transform3D) -> bool:
		return a.origin.distance_squared_to(eye) < b.origin.distance_squared_to(eye))
	nearest.resize(mini(nearest.size(), MAX_TREES))

	var wanted := {}
	for tree in nearest:
		wanted[tree.origin] = tree
	for k in _emitters.size():
		if wanted.has(_trees[k]):
			wanted.erase(_trees[k])
		else:
			_release(k)
	for tree: Transform3D in wanted.values():
		var k := _trees.find(Vector3.INF)
		_trees[k] = tree.origin
		var emitter := _emitters[k]
		emitter.global_position = tree * _crown_center
		emitter.emitting = true


func _release(k: int) -> void:
	_trees[k] = Vector3.INF
	_emitters[k].emitting = false
