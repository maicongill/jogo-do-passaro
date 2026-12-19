class_name OreVeins
extends RefCounted
## Onde ficam os veios de minério no subsolo, como função pura do ponto e da semente do mundo:
## nada é guardado, só o que o jogador cavou (TerrainSculpt). Cada minério é um tubo comprido
## e torto: o lugar onde dois ruídos 3D passam juntos perto de zero. Cada um vive numa faixa
## de profundidade abaixo do chão original, que some aos poucos nas pontas.
##
## Lido também nas threads das malhas (VoxelMesher): `ground` só lê os ruídos.

const Ground := TerrainSculpt.Ground
## Por minério: material, chave dos parâmetros ("sculpt_<chave>_from/_to") e sal da semente.
## A ordem é a de prioridade quando dois veios se cruzam.
const ORES := [
	[Ground.IRON, "iron", 31],
	[Ground.TIN, "tin", 37],
	[Ground.COPPER, "copper", 41],
]
## Profundidade em que o veio aparece e some de vez, nas pontas da faixa, em metros.
const FADE := 3.0

## Por minério: [material, de, até, ruído A, ruído B].
var _ores: Array = []
## Grossura do tubo, no valor do ruído (de 0 a 1).
var _thickness := 0.1


## Lê dos parâmetros o tamanho dos tubos, a grossura e a faixa de cada minério.
func setup(world_seed: int, params: TerrainParams) -> void:
	_ores.clear()
	_thickness = params.f("sculpt_ore_thickness")
	for ore: Array in ORES:
		var pair: Array[FastNoiseLite] = []
		for k in 2:
			var noise := FastNoiseLite.new()
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.seed = world_seed + int(ore[2]) * 1013 + k * 7919
			noise.frequency = 1.0 / params.f("sculpt_ore_scale")
			noise.fractal_type = FastNoiseLite.FRACTAL_NONE
			pair.append(noise)
		_ores.append([ore[0], params.f("sculpt_%s_from" % ore[1]),
				params.f("sculpt_%s_to" % ore[1]), pair[0], pair[1]])


## Material natural num ponto `depth` metros abaixo do chão original: terra até `dirt_depth`,
## depois pedra ou o minério do veio que passa ali.
func ground(point: Vector3, depth: float, dirt_depth: float) -> Ground:
	if depth <= dirt_depth:
		return Ground.DIRT
	for ore: Array in _ores:
		var from: float = ore[1]
		var to: float = ore[2]
		if depth < from or depth > to:
			continue
		# Nas pontas da faixa o tubo afina até sumir.
		var fade := minf(clampf((depth - from) / FADE, 0.0, 1.0),
				clampf((to - depth) / FADE, 0.0, 1.0))
		var width := _thickness * fade
		if absf((ore[3] as FastNoiseLite).get_noise_3dv(point)) < width \
				and absf((ore[4] as FastNoiseLite).get_noise_3dv(point)) < width:
			return ore[0]
	return Ground.STONE
