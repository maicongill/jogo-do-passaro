class_name PropMeshes
extends RefCounted
## Malhas low-poly da vegetação e das rochas, feitas por código com cor por vértice.
## A ordem segue ChunkBuilder.Prop.

const TRUNK := Color(0.3, 0.2, 0.14)
const LEAVES_DARK := Color(0.13, 0.42, 0.16)
const LEAVES_LIGHT := Color(0.42, 0.7, 0.2)
const PINE_DARK := Color(0.07, 0.28, 0.2)
const PINE_LIGHT := Color(0.16, 0.45, 0.28)
const CACTUS_DARK := Color(0.16, 0.42, 0.24)
const CACTUS_LIGHT := Color(0.3, 0.58, 0.3)
const ROCK_DARK := Color(0.42, 0.45, 0.52)
const ROCK_LIGHT := Color(0.66, 0.68, 0.74)


static func build_all() -> Array[Mesh]:
	return [_tree(), _pine(), _cactus(), _rock()]


static func _tree() -> Mesh:
	var surface := _Surface.new()
	surface.add_cylinder(Vector3.ZERO, 0.32, 0.2, 5.0, TRUNK, TRUNK)
	surface.add_blob(Vector3(0, 7.0, 0), Vector3(3.4, 3.0, 3.4), LEAVES_DARK, LEAVES_LIGHT, 1)
	surface.add_blob(Vector3(1.7, 5.6, 0.7), Vector3(2.2, 1.9, 2.2), LEAVES_DARK, LEAVES_LIGHT, 2)
	surface.add_blob(Vector3(-1.5, 5.8, -1.0), Vector3(2.3, 2.0, 2.3), LEAVES_DARK, LEAVES_LIGHT, 3)
	return surface.commit()


static func _pine() -> Mesh:
	var surface := _Surface.new()
	surface.add_cylinder(Vector3.ZERO, 0.3, 0.2, 2.5, TRUNK, TRUNK)
	surface.add_cylinder(Vector3(0, 1.8, 0), 2.9, 0.0, 4.2, PINE_DARK, PINE_LIGHT)
	surface.add_cylinder(Vector3(0, 4.0, 0), 2.3, 0.0, 3.8, PINE_DARK, PINE_LIGHT)
	surface.add_cylinder(Vector3(0, 6.2, 0), 1.6, 0.0, 3.4, PINE_DARK, PINE_LIGHT)
	return surface.commit()


static func _cactus() -> Mesh:
	var surface := _Surface.new()
	surface.add_cylinder(Vector3.ZERO, 0.5, 0.42, 4.2, CACTUS_DARK, CACTUS_LIGHT)
	surface.add_cylinder(Vector3(0.45, 1.7, 0), 0.26, 0.26, 0.9, CACTUS_DARK, CACTUS_DARK, Vector3.RIGHT)
	surface.add_cylinder(Vector3(1.3, 1.6, 0), 0.28, 0.22, 1.5, CACTUS_DARK, CACTUS_LIGHT)
	surface.add_cylinder(Vector3(-0.45, 2.4, 0), 0.24, 0.24, 0.8, CACTUS_DARK, CACTUS_DARK, Vector3.LEFT)
	surface.add_cylinder(Vector3(-1.2, 2.3, 0), 0.26, 0.2, 1.2, CACTUS_DARK, CACTUS_LIGHT)
	return surface.commit()


static func _rock() -> Mesh:
	var surface := _Surface.new()
	surface.add_blob(Vector3(0, 1.3, 0), Vector3(1.8, 2.6, 1.5), ROCK_DARK, ROCK_LIGHT, 4)
	return surface.commit()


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

	## Esfera deformada. Mantém as normais da esfera para a sombra toon sair em manchas
	## grandes, como as copas da referência grama_3.
	func add_blob(center: Vector3, radius: Vector3, color_bottom: Color, color_top: Color,
			salt: int) -> void:
		var rings := 4
		var sides := 7
		var first := _vertices.size()
		for ring in rings + 1:
			var latitude := PI * ring / rings
			for k in sides:
				var angle := TAU * k / sides
				var unit := Vector3(sin(latitude) * cos(angle), cos(latitude),
						sin(latitude) * sin(angle))
				var bump := 1.0
				if ring > 0 and ring < rings:
					bump = 0.82 + float(WorldGen.hash_int(ring, k, salt) % 1000) / 1000.0 * 0.36
				_vertices.append(center + unit * radius * bump)
				_normals.append((unit / radius).normalized())
				_colors.append(color_bottom.lerp(color_top, unit.y * 0.5 + 0.5))
		for ring in rings:
			for k in sides:
				var a := first + ring * sides + k
				var b := first + ring * sides + (k + 1) % sides
				var c := a + sides
				var d := b + sides
				_triangle(a, c, b)
				_triangle(b, c, d)

	func _triangle(a: int, b: int, c: int) -> void:
		_indices.append(a)
		_indices.append(b)
		_indices.append(c)

	func commit() -> Mesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_INDEX] = _indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
