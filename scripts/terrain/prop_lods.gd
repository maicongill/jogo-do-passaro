class_name PropLods
extends RefCounted
## O que cada tipo de vegetação ou rocha usa em cada distância. A ordem segue ChunkBuilder.Prop.

enum Tier {
	NEAR,  ## Malha normal.
	FAR,  ## Impostor misturando 3 vistas, ainda com sombra.
	VERY_FAR,  ## Impostor com a vista mais próxima, sem sombra.
}

var meshes: Array[Mesh] = []
var quads: Array[Mesh] = []
var far_materials: Array[Material] = []
var very_far_materials: Array[Material] = []
## Colisão de cada tipo, usada só nos chunks perto do jogador.
var colliders: PropColliders
## Falso até os atlas ficarem prontos. Enquanto isso, tudo usa a malha normal.
var ready := false
## Verdadeiro enquanto os atlas são gerados. Sem GPU (headless) eles nunca ficam prontos, e
## então isto fica falso e os objetos usam a malha normal.
var baking := false


func mesh_for(kind: int, tier: int) -> Mesh:
	return meshes[kind] if tier == Tier.NEAR or not ready or ChunkBuilder.is_near_only(kind) \
			else quads[kind]


## Nulo na malha normal: ela já carrega os próprios materiais.
func material_for(kind: int, tier: int) -> Material:
	if tier == Tier.NEAR or not ready or ChunkBuilder.is_near_only(kind):
		return null
	return far_materials[kind] if tier == Tier.FAR else very_far_materials[kind]


func casts_shadow(tier: int) -> bool:
	return tier != Tier.VERY_FAR or not ready
