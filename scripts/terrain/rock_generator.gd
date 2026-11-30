class_name RockGenerator
extends RefCounted
## Pedras feitas por código: cada pedra é um elipsoide cortado por planos, o que dá faces
## grandes e planas, com um chanfro fino nas arestas para pegar a luz. Os montes juntam várias
## pedras e escurecem as faces perto do chão e onde as pedras se encostam (AO por face).

## Quanto cada face varia de tom, para parecer pincelada.
const TONE_JITTER := 0.05
## Largura do chanfro, em fração do raio médio da pedra.
const BEVEL := 0.05
## Quanto cada pedra entra no chão, em fração da própria altura.
const SINK := 0.08
## Onde a base reta corta o elipsoide, abaixo do centro, em fração do raio vertical.
const FLAT := 0.6
## AO mais escuro, no pé das pedras e nos encostos.
const AO_FLOOR := 0.5

## Os montes, na escala do Blender: cada pedra com o ponto no chão, raios, quantidade de cortes,
## giro em graus, semente e, se tiver, a inclinação em graus (para o lado, antes do giro). Mais
## cortes dão faces menores.
const PILES := {
	ChunkBuilder.Prop.ROCK: [
		{"at": Vector3(0.0, 0.0, 0.0), "radii": Vector3(0.82, 1.05, 0.7), "cuts": 14, "yaw": 0.0, "seed": 1},
		{"at": Vector3(0.8, 0.0, 0.3), "radii": Vector3(0.48, 0.6, 0.42), "cuts": 12, "yaw": 30.0, "seed": 2},
		{"at": Vector3(-0.65, 0.0, 0.45), "radii": Vector3(0.36, 0.36, 0.32), "cuts": 10, "yaw": 70.0, "seed": 3},
	],
	ChunkBuilder.Prop.ROCK_BOULDER: [
		{"at": Vector3(0.0, 0.0, 0.0), "radii": Vector3(1.0, 1.25, 0.82), "cuts": 20, "yaw": 15.0, "seed": 4},
		{"at": Vector3(1.0, 0.0, 0.5), "radii": Vector3(0.3, 0.28, 0.27), "cuts": 10, "yaw": 50.0, "seed": 5},
	],
	ChunkBuilder.Prop.ROCK_GROUP: [
		{"at": Vector3(0.0, 0.0, 0.0), "radii": Vector3(0.65, 0.72, 0.58), "cuts": 11, "yaw": 0.0, "seed": 6},
		{"at": Vector3(1.05, 0.0, -0.3), "radii": Vector3(0.5, 0.55, 0.45), "cuts": 10, "yaw": 40.0, "seed": 7},
		{"at": Vector3(0.35, 0.0, 0.9), "radii": Vector3(0.45, 0.45, 0.42), "cuts": 10, "yaw": 80.0, "seed": 8},
		{"at": Vector3(-0.8, 0.0, 0.35), "radii": Vector3(0.42, 0.48, 0.38), "cuts": 11, "yaw": 120.0, "seed": 9},
	],
	ChunkBuilder.Prop.ROCK_PEBBLES: [
		{"at": Vector3(0.00, 0.0, 0.00), "radii": Vector3(0.28, 0.3, 0.26), "cuts": 10, "yaw": 0.0, "seed": 10},
		{"at": Vector3(0.57, 0.0, 0.16), "radii": Vector3(0.2, 0.21, 0.18), "cuts": 10, "yaw": 25.0, "seed": 11},
		{"at": Vector3(-0.41, 0.0, 0.43), "radii": Vector3(0.22, 0.23, 0.17), "cuts": 11, "yaw": 60.0, "seed": 12},
		{"at": Vector3(0.16, 0.0, -0.54), "radii": Vector3(0.18, 0.18, 0.16), "cuts": 10, "yaw": 95.0, "seed": 13},
		{"at": Vector3(-0.57, 0.0, -0.27), "radii": Vector3(0.16, 0.17, 0.15), "cuts": 10, "yaw": 140.0, "seed": 14},
		{"at": Vector3(0.68, 0.0, -0.43), "radii": Vector3(0.13, 0.14, 0.12), "cuts": 10, "yaw": 170.0, "seed": 15},
	],
	# Menir: pedra alta em pé, levemente torta, com duas pedrinhas no pé.
	ChunkBuilder.Prop.ROCK_SPIRE: [
		{"at": Vector3(0.0, 0.0, 0.0), "radii": Vector3(0.55, 1.7, 0.45), "cuts": 13, "yaw": 20.0, "seed": 16, "tilt": 6.0},
		{"at": Vector3(0.75, 0.0, 0.3), "radii": Vector3(0.3, 0.3, 0.27), "cuts": 10, "yaw": 60.0, "seed": 17},
		{"at": Vector3(-0.5, 0.0, 0.55), "radii": Vector3(0.2, 0.18, 0.18), "cuts": 9, "yaw": 110.0, "seed": 18},
	],
	# Laje: pedra larga e baixa, meio deitada, com uma pedra média ao lado.
	ChunkBuilder.Prop.ROCK_SLAB: [
		{"at": Vector3(0.0, 0.0, 0.0), "radii": Vector3(1.5, 0.36, 1.1), "cuts": 14, "yaw": 0.0, "seed": 19, "tilt": 7.0},
		{"at": Vector3(1.5, 0.0, -0.7), "radii": Vector3(0.4, 0.42, 0.36), "cuts": 10, "yaw": 45.0, "seed": 20},
	],
	# Duas lajes em pé encostadas pelo topo, como um telhadinho.
	ChunkBuilder.Prop.ROCK_LEANING: [
		{"at": Vector3(0.0, 0.0, -0.8), "radii": Vector3(0.8, 1.2, 0.3), "cuts": 12, "yaw": 0.0, "seed": 21, "tilt": 30.0},
		{"at": Vector3(0.1, 0.0, 0.8), "radii": Vector3(0.7, 1.1, 0.28), "cuts": 12, "yaw": 8.0, "seed": 22, "tilt": -32.0},
		{"at": Vector3(1.0, 0.0, 0.2), "radii": Vector3(0.26, 0.24, 0.24), "cuts": 9, "yaw": 30.0, "seed": 23},
	],
}


## O monte de `kind` (um de PILES) na cor `base`, escalado para o topo ficar em `height`.
static func pile(kind: int, height: float, base: Color) -> ArrayMesh:
	assert(PILES.has(kind), "Sem monte gerado para o objeto %d" % kind)
	var stones: Array = PILES[kind]
	var faces: Array[PackedVector3Array] = []
	var owners := PackedInt32Array()
	var centers := PackedVector3Array()
	for i in stones.size():
		var middle := Vector3.ZERO
		var corners := 0
		for face in stone(stones[i]):
			faces.append(face)
			owners.append(i)
			for point in face:
				middle += point
			corners += face.size()
		centers.append(middle / corners)
	var top := 0.0
	for face in faces:
		for point in face:
			top = maxf(top, point.y)
	var scale := height / top

	var random := RandomNumberGenerator.new()
	random.seed = kind
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for f in faces.size():
		var face := faces[f]
		var center := Vector3.ZERO
		for point in face:
			center += point
		center /= face.size()
		var normal := (face[2] - face[0]).cross(face[1] - face[0]).normalized()
		var shade := _occlusion(center, owners[f], stones, centers)
		shade *= 1.0 + random.randf_range(-TONE_JITTER, TONE_JITTER)
		var color := Color(base.r * shade, base.g * shade, base.b * shade)
		# Leque a partir do primeiro ponto; a face já vem em sentido horário.
		for k in range(1, face.size() - 1):
			vertices.append_array([face[0] * scale, face[k] * scale, face[k + 1] * scale])
			for n in 3:
				normals.append(normal)
				colors.append(color)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## As faces de uma pedra de PILES, já no lugar do monte. Cada face é um polígono convexo em
## sentido horário visto de fora (a frente na Godot).
static func stone(spec: Dictionary) -> Array[PackedVector3Array]:
	var radii: Vector3 = spec.radii
	var random := RandomNumberGenerator.new()
	random.seed = spec.seed
	var planes: Array[Plane] = []
	# Direções espalhadas por igual (espiral de Fibonacci), sacudidas para não ficarem regulares.
	var cuts: int = spec.cuts
	var offset := random.randf() * TAU
	for k in cuts:
		var y := 1.0 - 2.0 * (k + 0.5) / cuts
		var ring := sqrt(1.0 - y * y)
		var angle := offset + k * PI * (3.0 - sqrt(5.0)) + random.randf_range(-0.3, 0.3)
		var direction := Vector3(cos(angle) * ring, y + random.randf_range(-0.15, 0.15),
				sin(angle) * ring).normalized()
		# Distância do plano que tangencia o elipsoide nessa direção, com lascas para dentro.
		var reach := (radii * direction).length() * random.randf_range(0.88, 1.0)
		planes.append(Plane(direction, reach))
	planes.append(Plane(Vector3.DOWN, radii.y * FLAT))
	planes = _beveled(planes, (radii.x + radii.y + radii.z) / 3.0 * BEVEL)

	var turn := Basis(Vector3.UP, deg_to_rad(spec.yaw)) \
			* Basis(Vector3.RIGHT, deg_to_rad(spec.get("tilt", 0.0)))
	var turned: Array[PackedVector3Array] = []
	var low := INF
	var high := -INF
	for face in _faces(planes):
		var points := Transform3D(turn, Vector3.ZERO) * face
		for point in points:
			low = minf(low, point.y)
			high = maxf(high, point.y)
		turned.append(points)
	# Assenta a pedra no chão, com SINK da altura enterrado.
	var lift: Vector3 = spec.at + Vector3.UP * (-low - SINK * (high - low))
	var faces: Array[PackedVector3Array] = []
	for face in turned:
		faces.append(Transform3D(Basis(), lift) * face)
	return faces


## Os planos com um plano a mais em cada aresta, recuado `width`, que vira o chanfro.
static func _beveled(planes: Array[Plane], width: float) -> Array[Plane]:
	var result := planes.duplicate()
	var faces := _faces(planes)
	for a in faces.size():
		for b in range(a + 1, faces.size()):
			var shared: Array[Vector3] = []
			for point in faces[a]:
				for other in faces[b]:
					if point.is_equal_approx(other):
						shared.append(point)
			if shared.size() < 2:
				continue
			var normal := (_face_plane(planes, faces[a]).normal
					+ _face_plane(planes, faces[b]).normal).normalized()
			var middle := (shared[0] + shared[1]) * 0.5
			result.append(Plane(normal, normal.dot(middle) - width))
	return result


static func _face_plane(planes: Array[Plane], face: PackedVector3Array) -> Plane:
	for plane in planes:
		if _on_plane(plane, face[0]) and _on_plane(plane, face[1]) and _on_plane(plane, face[2]):
			return plane
	push_error("Face sem plano")
	return Plane()


static func _on_plane(plane: Plane, point: Vector3) -> bool:
	return absf(plane.distance_to(point)) < 0.001


## Uma face por plano que encosta no sólido, com os cantos em volta do centro.
static func _faces(planes: Array[Plane]) -> Array[PackedVector3Array]:
	var corners := Geometry3D.compute_convex_mesh_points(planes)
	assert(corners.size() >= 4, "Os cortes não fecham uma pedra")
	var faces: Array[PackedVector3Array] = []
	for plane in planes:
		var points: Array[Vector3] = []
		for corner in corners:
			if _on_plane(plane, corner) and not points.any(corner.is_equal_approx):
				points.append(corner)
		if points.size() < 3:
			continue
		var center := Vector3.ZERO
		for point in points:
			center += point
		center /= points.size()
		var side := (points[0] - center).normalized()
		var up := plane.normal.cross(side)
		# Horário visto de fora: ângulo decrescente em volta da normal.
		points.sort_custom(func(p: Vector3, q: Vector3) -> bool:
			return atan2((p - center).dot(up), (p - center).dot(side)) \
					> atan2((q - center).dot(up), (q - center).dot(side)))
		faces.append(PackedVector3Array(points))
	return faces


## Clareza da face: escurece perto do chão e dentro da folga das outras pedras do monte.
## `centers` é o meio de cada pedra já assentada.
static func _occlusion(center: Vector3, owner: int, stones: Array,
		centers: PackedVector3Array) -> float:
	var own: Dictionary = stones[owner]
	var ground := smoothstep(0.0, (own.radii as Vector3).y * 0.6, center.y)
	var contact := 1.0
	for i in stones.size():
		if i == owner:
			continue
		var reach := (center - centers[i]) / (stones[i].radii as Vector3)
		contact = minf(contact, smoothstep(0.9, 1.5, reach.length()))
	return lerpf(AO_FLOOR, 1.0, minf(ground, contact))
