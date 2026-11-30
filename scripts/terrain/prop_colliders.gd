class_name PropColliders
extends RefCounted
## Formas de colisão de cada tipo de objeto, na ordem de ChunkBuilder.Prop. Valem na escala 1;
## cada instância usa a própria transformação por cima.

## Raio do tronco nas árvores (só o tronco bloqueia: a copa fica alta). Na pedra e no cacto é
## um raio aproximado da base, para achar o objeto mais perto de um ponto.
const RADIUS: PackedFloat32Array = [0.35, 0.45, 0.6, 1.6, 0.35, 0.35, 0.35, 1.8, 1.95, 1.2,
		1.6, 1.8, 1.95, 1.2, 0.8, 1.6, 1.6, 1.6, 1.8, 1.6, 1.8,
		0.45, 1.6, 1.0, 1.8, 1.8]
## Altura do cilindro do tronco nas árvores.
const TRUNK_HEIGHT := 4.0

var shapes: Array[Shape3D] = []
## Onde a forma fica dentro do objeto.
var offsets: Array[Transform3D] = []


## As árvores ganham um cilindro no tronco; o cacto, a pedra e os montes, o fecho convexo
## da malha. Os miúdos não têm colisão: a vaga deles fica nula para manter a ordem.
func _init(meshes: Array[Mesh]) -> void:
	for kind in ChunkBuilder.PROP_COUNT:
		if ChunkBuilder.is_near_only(kind):
			shapes.append(null)
			offsets.append(Transform3D())
		elif ChunkBuilder.is_tree(kind) or kind == ChunkBuilder.Prop.PINE:
			var cylinder := CylinderShape3D.new()
			cylinder.radius = RADIUS[kind]
			cylinder.height = TRUNK_HEIGHT
			shapes.append(cylinder)
			offsets.append(Transform3D(Basis(), Vector3.UP * TRUNK_HEIGHT * 0.5))
		else:
			var convex := meshes[kind].create_convex_shape(true, true)
			assert(convex != null, "Sem forma convexa para o objeto %d" % kind)
			shapes.append(convex)
			offsets.append(Transform3D())
