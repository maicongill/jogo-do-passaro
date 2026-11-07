class_name ImpostorBaker
extends Node
## Gera os atlas dos impostores ao abrir o jogo. Cada atlas guarda o objeto visto de várias
## direções do hemisfério de cima, numa grade octaédrica. A câmera é ortográfica, então a
## posição não muda a vista: em vez de mover a câmera, cada cópia do objeto é girada e posta
## na sua célula, e uma única renderização produz o atlas inteiro.

signal finished

const FRAMES := 8
const FRAME_SIZE := 128
const ALBEDO_PASS := 0
const NORMAL_PASS := 1
const RADIUS_MARGIN := 1.02


## Preenche `lods` com os materiais dos impostores. Sem GPU (modo headless) não faz nada, e
## o jogo continua usando as malhas normais.
func bake(lods: PropLods) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var bake_shader: Shader = preload("res://shaders/impostor_bake.gdshader")
	var impostor_shader: Shader = preload("res://shaders/impostor.gdshader")
	for kind in lods.meshes.size():
		var mesh := lods.meshes[kind]
		var bounds := mesh.get_aabb()
		var center := bounds.get_center()
		var radius := _bounding_radius(mesh, center)
		var albedo := await _render(mesh, center, radius, bake_shader, ALBEDO_PASS)
		var normal := await _render(mesh, center, radius, bake_shader, NORMAL_PASS)
		lods.quads.append(_make_quad(bounds))
		lods.far_materials.append(
				_make_material(impostor_shader, albedo, normal, center, radius, true))
		lods.very_far_materials.append(
				_make_material(impostor_shader, albedo, normal, center, radius, false))
	lods.ready = true
	finished.emit()


func _render(mesh: Mesh, center: Vector3, radius: float, shader: Shader, pass_index: int) -> Texture2D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i.ONE * FRAMES * FRAME_SIZE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = FRAMES * radius * 2.0
	camera.near = 0.1
	camera.far = radius * 4.0
	camera.rotation.x = -PI * 0.5
	camera.position.y = radius * 2.0
	viewport.add_child(camera)

	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("pass_index", pass_index)
	var copies := MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.mesh = mesh
	copies.instance_count = FRAMES * FRAMES
	for j in FRAMES:
		for i in FRAMES:
			var cell := Vector3((i + 0.5 - FRAMES * 0.5) * radius * 2.0, 0.0,
					(j + 0.5 - FRAMES * 0.5) * radius * 2.0)
			var view := frame_rotation(i, j)
			copies.set_instance_transform(j * FRAMES + i, Transform3D(view, cell - view * center))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = copies
	instance.material_override = material
	viewport.add_child(instance)
	add_child(viewport)

	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	# Puxa a cor para fora da silhueta, senão o filtro e os mipmaps trazem uma borda escura.
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Raio real do objeto em volta do centro. O impostor custa pela área do quadrado, então uma
## folga no raio é pixel gasto à toa.
func _bounding_radius(mesh: Mesh, center: Vector3) -> float:
	var radius := 0.0
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for vertex in vertices:
		radius = maxf(radius, vertex.distance_to(center))
	return radius * RADIUS_MARGIN


## Giro que leva a vista daquele quadro para a câmera, que olha de cima para baixo.
static func frame_rotation(i: int, j: int) -> Basis:
	var direction := frame_direction(float(i) / (FRAMES - 1), float(j) / (FRAMES - 1))
	var up := Vector3.UP - direction * direction.y
	up = Vector3.FORWARD if up.length_squared() < 0.0001 else up.normalized()
	var right := up.cross(direction)
	return Basis(right, direction, -up).transposed()


## Decodifica o octaedro de hemisfério: o quadrado 0..1 vira uma direção com y >= 0.
static func frame_direction(u: float, v: float) -> Vector3:
	var gx := u * 2.0 - 1.0
	var gy := v * 2.0 - 1.0
	var a := (gx + gy) * 0.5
	var b := (gx - gy) * 0.5
	return Vector3(a, 1.0 - absf(a) - absf(b), b).normalized()


## O impostor é só um quadrado. O shader o vira para a câmera, e o AABB é o do objeto real.
func _make_quad(bounds: AABB) -> Mesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-1, 1, 0), Vector3(1, 1, 0), Vector3(-1, -1, 0), Vector3(1, -1, 0),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK,
	])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1),
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = bounds
	return mesh


func _make_material(shader: Shader, albedo: Texture2D, normal: Texture2D, center: Vector3,
		radius: float, blend_frames: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("albedo_atlas", albedo)
	material.set_shader_parameter("normal_atlas", normal)
	material.set_shader_parameter("frames", FRAMES)
	material.set_shader_parameter("center", center)
	material.set_shader_parameter("radius", radius)
	material.set_shader_parameter("blend_frames", blend_frames)
	return material
