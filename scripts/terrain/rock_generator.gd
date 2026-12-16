class_name RockGenerator
extends RefCounted
## Pedras feitas por código. Há seis pedras-base fixas (Base), cada uma com a silhueta de uma
## pedra da referência: os pontos-chave dão o volume e muitos cortes lascados por cima dão as
## faces quebradas. O gerador não inventa formas: ele só junta de 1 a 5 pedras-base num grupo,
## mudando escala, esticada, giro e inclinação de cada uma. O grupo sai dos parâmetros
## (DEFAULT_PARAMS) e de uma semente: os mesmos dois dão sempre o mesmo grupo. As faces escurecem
## perto do chão e onde as pedras se encostam (AO por face, na cor de vértice).

## BOULDER: matacão largo e arredondado.
## PEAK: pico triangular, com um ombro mais baixo de um lado.
## SPIRE: agulha alta de base larga.
## OVAL: pedra rolada comprida e baixa.
## BALL: pedra quase redonda.
## WEDGE: laje grossa com o topo inclinado.
enum Base { BOULDER, PEAK, SPIRE, OVAL, BALL, WEDGE }

const BASE_NAMES := {
	Base.BOULDER: "Matacão", Base.PEAK: "Pico", Base.SPIRE: "Agulha",
	Base.OVAL: "Rolada", Base.BALL: "Bola", Base.WEDGE: "Laje inclinada",
}

## Quanto cada face varia de tom, para parecer pincelada.
const TONE_JITTER := 0.05
## Largura do chanfro fino das arestas, em metros (na pedra-base).
const BEVEL := 0.025
## AO mais escuro, no pé das pedras e nos encostos.
const AO_FLOOR := 0.5
## Cortes lascados de cada pedra-base e até quanto cada corte entra, em metros.
const CUTS := 44
const CHIP := 0.09

## Parâmetros de um grupo. `bases` são as pedras-base que podem sair; `main` é a pedra do meio
## (-1 sorteia entre `bases`). A pedra do meio sai com altura entre `main_size`, as outras com
## `side_size` dessa altura, a `spread` da soma dos raios (1 encosta, menos entra uma na outra).
## `stretch` estica cada eixo até essa fração; `tilt` inclina até esses graus; `sink` enterra
## essa fração da altura.
const DEFAULT_PARAMS := {
	"count": Vector2i(1, 5),
	"bases": [Base.BOULDER, Base.PEAK, Base.SPIRE, Base.OVAL, Base.BALL, Base.WEDGE],
	"main": -1,
	"main_size": Vector2(1.2, 2.2),
	"side_size": Vector2(0.25, 0.6),
	"spread": 0.85,
	"stretch": 0.2,
	"tilt": 12.0,
	"sink": 0.06,
}

## Parâmetros de cada tipo de pedra do mundo (por cima de DEFAULT_PARAMS) e a semente fixa. O
## grupo é escalado depois para a altura do jogo (PropMeshes.ROCK_HEIGHTS).
const RECIPES := {
	ChunkBuilder.Prop.ROCK: {"count": Vector2i(2, 3), "spread": 0.7, "seed": 11},
	ChunkBuilder.Prop.ROCK_BOULDER: {"count": Vector2i(1, 2), "main": Base.BOULDER,
			"side_size": Vector2(0.2, 0.35), "spread": 0.75, "seed": 12},
	ChunkBuilder.Prop.ROCK_GROUP: {"count": Vector2i(4, 5), "main": Base.BOULDER,
			"side_size": Vector2(0.25, 0.45), "spread": 0.65, "seed": 13},
	ChunkBuilder.Prop.ROCK_PEBBLES: {"count": Vector2i(5, 5), "bases": [Base.BALL, Base.OVAL,
			Base.BOULDER], "side_size": Vector2(0.55, 0.8), "spread": 0.8, "seed": 14},
	ChunkBuilder.Prop.ROCK_SPIRE: {"count": Vector2i(1, 2), "main": Base.SPIRE,
			"bases": [Base.BALL, Base.BOULDER], "side_size": Vector2(0.15, 0.22), "spread": 0.7,
			"seed": 15},
	ChunkBuilder.Prop.ROCK_SLAB: {"count": Vector2i(1, 2), "main": Base.WEDGE,
			"bases": [Base.BALL], "side_size": Vector2(0.3, 0.45), "spread": 0.7, "seed": 16},
	ChunkBuilder.Prop.ROCK_LEANING: {"count": Vector2i(2, 3), "main": Base.PEAK,
			"bases": [Base.PEAK], "side_size": Vector2(0.5, 0.7), "spread": 0.6, "tilt": 20.0,
			"seed": 17},
}

## Fração da vaga do terreno (ChunkBuilder.PROP_CLEARANCE) que o monte do mundo pode ocupar.
const FIT := 0.9

## Faces de cada pedra-base na escala 1, feitas na primeira vez que alguém pede.
static var _base_faces := {}


## O monte de `kind` (um de RECIPES) na cor `base`, escalado para o topo ficar em `height`, ou
## menor se assim o grupo passasse da vaga que o terreno reserva para ele
## (ChunkBuilder.PROP_CLEARANCE), para não entrar em árvores e em outras pedras.
static func pile(kind: int, height: float, base: Color) -> ArrayMesh:
	assert(RECIPES.has(kind), "Sem receita de pedra para o objeto %d" % kind)
	var recipe: Dictionary = RECIPES[kind]
	return build(group(DEFAULT_PARAMS.merged(recipe, true), recipe.seed), base, kind, height,
			ChunkBuilder.PROP_CLEARANCE[kind] * FIT)


## As pedras de um grupo com os parâmetros `params` (no formato de DEFAULT_PARAMS), sorteadas
## com `group_seed`. Cada pedra é um dicionário com a pedra-base e a transformação dela no grupo,
## pronto para `build`.
static func group(params: Dictionary, group_seed: int) -> Array:
	var bases: Array = params.bases
	assert(not bases.is_empty() or params.main >= 0, "Nenhuma pedra-base escolhida")
	var random := RandomNumberGenerator.new()
	random.seed = group_seed
	var count: int = random.randi_range(params.count.x, params.count.y)
	var main_height: float = random.randf_range(params.main_size.x, params.main_size.y)
	var stones := []
	var main_radius := 0.0
	for i in count:
		var base_kind: int = params.main if i == 0 and params.main >= 0 \
				else bases[random.randi() % bases.size()]
		var height := main_height
		if i > 0:
			height *= random.randf_range(params.side_size.x, params.side_size.y)
		var stretch: float = params.stretch
		var size := _base_size(base_kind)
		var scale := Vector3(1.0 + random.randf_range(-stretch, stretch),
				1.0 + random.randf_range(-stretch, stretch) * 0.5,
				1.0 + random.randf_range(-stretch, stretch)) * (height / size.y)
		var radius := maxf(size.x * scale.x, size.z * scale.z) * 0.5
		var at := Vector3.ZERO
		if i == 0:
			main_radius = radius
		else:
			# Em volta da pedra do meio, espalhadas pelo círculo para não se amontoarem.
			var angle := (i - 1 + random.randf_range(-0.3, 0.3)) * TAU / maxf(count - 1, 1) \
					+ random.randf() * 0.6
			var distance: float = (main_radius + radius) * params.spread
			at = Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		var tilt_toward := random.randf() * TAU
		var tilt: float = deg_to_rad(random.randf_range(0.0, params.tilt))
		var turn := Basis(Vector3(cos(tilt_toward), 0.0, sin(tilt_toward)), tilt) \
				* Basis(Vector3.UP, random.randf() * TAU) * Basis.from_scale(scale)
		var sink: float = params.sink
		stones.append({"base": base_kind,
				"transform": Transform3D(turn, at + Vector3.DOWN * sink * height)})
	return stones


## Largura, altura e profundidade da pedra-base, na escala 1.
static func _base_size(base_kind: int) -> Vector3:
	var low := Vector3(INF, INF, INF)
	var high := -Vector3(INF, INF, INF)
	for face in _base(base_kind):
		for point in face:
			low = low.min(point)
			high = high.max(point)
	return high - low


## Uma malha com as pedras de `stones` (no formato que `group` devolve) na cor `base`. Com
## `height`, escala para o topo ficar nessa altura; com `reach`, encolhe mais se preciso para
## nada passar desse raio em volta do centro; sem os dois, fica em metros.
static func build(stones: Array, base: Color, tone_seed: int, height := 0.0,
		reach := 0.0) -> ArrayMesh:
	var faces: Array[PackedVector3Array] = []
	var owners := PackedInt32Array()
	var centers := PackedVector3Array()
	var radii := PackedVector3Array()
	for i in stones.size():
		var low := Vector3(INF, INF, INF)
		var high := -Vector3(INF, INF, INF)
		for face in stone(stones[i]):
			faces.append(face)
			owners.append(i)
			for point in face:
				low = low.min(point)
				high = high.max(point)
		centers.append((low + high) * 0.5)
		radii.append((high - low) * 0.5)
	var top := 0.0
	var widest := 0.0
	for face in faces:
		for point in face:
			top = maxf(top, point.y)
			widest = maxf(widest, Vector2(point.x, point.z).length())
	var scale := height / top if height > 0.0 else 1.0
	if reach > 0.0:
		scale = minf(scale, reach / widest)

	var random := RandomNumberGenerator.new()
	random.seed = tone_seed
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
		var shade := _occlusion(center, owners[f], centers, radii)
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


## As faces de uma pedra do grupo, já no lugar. Cada face é um polígono convexo em sentido
## horário visto de fora (a frente na Godot). A transformação estica mas não espelha, então
## o sentido das faces se mantém.
static func stone(spec: Dictionary) -> Array[PackedVector3Array]:
	var transform: Transform3D = spec.transform
	var faces: Array[PackedVector3Array] = []
	for face in _base(spec.base):
		faces.append(transform * face)
	return faces


## As faces da pedra-base, com o pé em y = 0 e o meio no eixo Y.
static func _base(base_kind: int) -> Array[PackedVector3Array]:
	if not _base_faces.has(base_kind):
		_base_faces[base_kind] = _make_base(base_kind)
	return _base_faces[base_kind]


## Os pontos-chave de cada pedra-base, em metros: o volume dela é o fecho desses pontos.
static func _key_points(base_kind: int) -> PackedVector3Array:
	match base_kind:
		Base.BOULDER:
			return _dome(Vector3(1.0, 0.85, 0.85), 0.3)
		Base.PEAK:
			# Base de quatro cantos, ponta fora do meio e um ombro mais baixo do lado direito.
			return PackedVector3Array([Vector3(-0.95, 0.0, 0.45), Vector3(0.95, 0.0, 0.55),
					Vector3(0.75, 0.0, -0.55), Vector3(-0.8, 0.0, -0.45),
					Vector3(-0.15, 1.5, 0.0), Vector3(0.6, 0.5, 0.15), Vector3(-0.7, 0.3, 0.0),
					Vector3(0.0, 0.6, 0.4), Vector3(0.1, 0.55, -0.35)])
		Base.SPIRE:
			var points := PackedVector3Array()
			for ring: Vector3 in [Vector3(0.78, 0.0, 0.62), Vector3(0.58, 0.7, 0.46),
					Vector3(0.32, 1.5, 0.28)]:
				for k in 7:
					var angle := k * TAU / 7.0
					points.append(Vector3(cos(angle) * ring.x, ring.y, sin(angle) * ring.z))
			points.append_array([Vector3(0.05, 2.05, 0.0), Vector3(-0.12, 1.85, 0.08)])
			return points
		Base.OVAL:
			return _dome(Vector3(1.05, 0.6, 0.7), 0.15)
		Base.BALL:
			return _dome(Vector3(0.7, 0.7, 0.68), 0.6)
		Base.WEDGE:
			# Pé retangular e topo que sobe de um lado para o outro.
			return PackedVector3Array([Vector3(-1.0, 0.0, -0.6), Vector3(1.0, 0.0, -0.6),
					Vector3(1.0, 0.0, 0.6), Vector3(-1.0, 0.0, 0.6),
					Vector3(-0.95, 0.3, -0.5), Vector3(-0.95, 0.3, 0.5),
					Vector3(0.85, 0.72, -0.48), Vector3(0.85, 0.72, 0.48)])
	push_error("Pedra-base desconhecida: %d" % base_kind)
	return PackedVector3Array()


## Pontos de um elipsoide de raios `radii` com o centro `drop` abaixo do raio vertical: o chão
## corta o que fica abaixo de zero, o que achata o pé.
static func _dome(radii: Vector3, drop: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var count := 60
	for k in count:
		var y := 1.0 - 2.0 * (k + 0.5) / count
		var ring := sqrt(1.0 - y * y)
		var angle := k * PI * (3.0 - sqrt(5.0))
		var point := Vector3(cos(angle) * ring, y, sin(angle) * ring) * radii
		point.y += radii.y - drop
		point.y = maxf(point.y, 0.0)
		points.append(point)
	return points


## A pedra-base: planos que encostam nos pontos-chave vindos de várias direções, cada um
## entrando um pouco (a lasca), mais o chão e o chanfro fino.
static func _make_base(base_kind: int) -> Array[PackedVector3Array]:
	var points := _key_points(base_kind)
	var random := RandomNumberGenerator.new()
	random.seed = 7919 * (base_kind + 1)
	var planes: Array[Plane] = [Plane(Vector3.DOWN, 0.0)]
	for k in CUTS:
		var y := 1.0 - 2.0 * (k + 0.5) / CUTS
		if y < -0.35:
			continue
		var ring := sqrt(1.0 - y * y)
		var angle := k * PI * (3.0 - sqrt(5.0)) + random.randf_range(-0.25, 0.25)
		var direction := Vector3(cos(angle) * ring, y + random.randf_range(-0.12, 0.12),
				sin(angle) * ring).normalized()
		var reach := -INF
		for point in points:
			reach = maxf(reach, direction.dot(point))
		planes.append(Plane(direction, reach - random.randf_range(0.0, CHIP)))
	var faces := _faces(_beveled(planes, BEVEL))
	# Recentra no eixo Y, com o pé em zero.
	var low := Vector3(INF, INF, INF)
	var high := -Vector3(INF, INF, INF)
	for face in faces:
		for point in face:
			low = low.min(point)
			high = high.max(point)
	var shift := Vector3(-(low.x + high.x) * 0.5, -low.y, -(low.z + high.z) * 0.5)
	var centered: Array[PackedVector3Array] = []
	for face in faces:
		centered.append(Transform3D(Basis(), shift) * face)
	return centered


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


## Clareza da face: escurece perto do chão e dentro da folga das outras pedras do grupo.
## `centers` e `radii` são o meio e a meia caixa de cada pedra já no lugar.
static func _occlusion(center: Vector3, owner: int, centers: PackedVector3Array,
		radii: PackedVector3Array) -> float:
	var ground := smoothstep(0.0, radii[owner].y * 0.5, center.y)
	var contact := 1.0
	for i in centers.size():
		if i == owner:
			continue
		var reach := (center - centers[i]) / radii[i]
		contact = minf(contact, smoothstep(0.9, 1.5, reach.length()))
	return lerpf(AO_FLOOR, 1.0, minf(ground, contact))
