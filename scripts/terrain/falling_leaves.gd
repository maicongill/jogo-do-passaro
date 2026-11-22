class_name FallingLeaves
extends Node3D
## Folhas caindo das copas (guias/arvore-anime-folhagem.md, 4.E). Só as árvores mais perto da
## câmera soltam folhas: um grupo pequeno de emissores passa de árvore em árvore conforme a
## câmera anda, e o resto da floresta não custa nada.

const MAX_TREES := 24
const RADIUS := 70.0
const LIFETIME := 7.0
## A copa usa um cacho de folhas por cartão; a que cai é uma folha só, do tamanho das do cacho.
const LEAF_SIZE := 0.16
const LEAF_TEXTURE := preload("res://textures/folha_pincelada.png")
const LEAF_COLOR := Color(0.5, 0.78, 0.26)
## Queda lenta, para a folha ficar quase a vida inteira no ar e dar tempo de o vento levá-la.
const FALL := 0.3
## Pontos de onde as folhas nascem, sorteados entre os cartões da copa.
const EMISSION_POINTS := 1024
## Quanto a escolha favorece a base e a borda da copa: no topo e no miolo a folha que cai fica
## escondida pela própria copa.
const EDGE_BIAS := 3.0

var _emitters: Array[GPUParticles3D] = []
## Árvore de cada emissor, pela posição da base. INF quando está livre.
var _trees: Array[Vector3] = []
var _crown_center := Vector3.ZERO
var _amount := 80
var _distance := 12.0
var _process: ParticleProcessMaterial
var _enabled := true


## `tree_mesh` é a árvore de PropMeshes: a copa e a cor das folhas vêm do material dela.
func setup(tree_mesh: Mesh) -> void:
	var source := tree_mesh.surface_get_material(1) as ShaderMaterial
	_crown_center = source.get_shader_parameter("crown_center")

	var leaf_material := source.duplicate() as ShaderMaterial
	leaf_material.set_shader_parameter("albedo_tex", LEAF_TEXTURE)
	leaf_material.set_shader_parameter("tint", LEAF_COLOR)
	leaf_material.set_shader_parameter("billboard", false)
	leaf_material.set_shader_parameter("wind_strength", 0.0)
	leaf_material.set_shader_parameter("side_darkening", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * LEAF_SIZE
	quad.material = leaf_material

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	process.emission_point_texture = _emission_points(tree_mesh)
	process.emission_point_count = EMISSION_POINTS
	# A velocidade sai do centro da copa (o emissor): a folha cai e se afasta para o seu lado da
	# copa, então cai folha em volta da árvore toda. Na base da copa, onde nasce a maior parte,
	# o "para fora" já aponta um pouco para baixo.
	process.velocity_pivot = Vector3.ZERO
	process.gravity = Vector3(0.0, -FALL, 0.0)
	_process = process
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
		emitter.emitting = false
		add_child(emitter)
		_emitters.append(emitter)
		_trees.append(Vector3.INF)
	_apply_distance()


## Cartões da copa sorteados com peso maior embaixo e na borda. O peso é o maior entre "quão
## baixo" e "quão longe do eixo" o cartão está, então o topo do miolo quase não solta folhas.
## Os pontos ficam relativos ao centro da copa, onde o emissor é posto.
func _emission_points(tree_mesh: Mesh) -> ImageTexture:
	var cards: PackedVector3Array = tree_mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var crown := AABB(cards[0], Vector3.ZERO)
	var reach := 0.0
	for card in cards:
		crown = crown.expand(card)
		reach = maxf(reach, Vector2(card.x - _crown_center.x, card.z - _crown_center.z).length())
	var weights := PackedFloat32Array()
	var total := 0.0
	for card in cards:
		var low := 1.0 - (card.y - crown.position.y) / crown.size.y
		var edge := Vector2(card.x - _crown_center.x, card.z - _crown_center.z).length() / reach
		total += pow(maxf(low, edge), EDGE_BIAS)
		weights.append(total)

	var image := Image.create(EMISSION_POINTS, 1, false, Image.FORMAT_RGBF)
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for k in EMISSION_POINTS:
		var pick := weights.bsearch(random.randf() * total)
		var point := cards[mini(pick, cards.size() - 1)] - _crown_center
		image.set_pixel(k, 0, Color(point.x, point.y, point.z))
	return ImageTexture.create_from_image(image)


## `distance` é quanto a folha se afasta do tronco, em metros, até sumir.
func configure(enabled: bool, amount: int, distance: float) -> void:
	_enabled = enabled
	visible = enabled
	if amount != _amount:
		_amount = amount
		for emitter in _emitters:
			emitter.amount = amount
	if distance != _distance:
		_distance = distance
		_apply_distance()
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


## A folha sai para fora do tronco numa velocidade que, na vida inteira, dá `_distance` metros;
## a turbulência e a gravidade fazem o resto.
func _apply_distance() -> void:
	var speed := _distance / LIFETIME
	_process.radial_velocity_min = speed * 0.6
	_process.radial_velocity_max = speed * 1.2
	# A caixa de desenho acompanha o caminho, senão a folha some quando o emissor sai da tela.
	var reach := _distance + 8.0
	for emitter in _emitters:
		emitter.visibility_aabb = AABB(Vector3(-reach, -14, -reach),
				Vector3(reach * 2.0, 20, reach * 2.0))


func _release(k: int) -> void:
	_trees[k] = Vector3.INF
	_emitters[k].emitting = false
