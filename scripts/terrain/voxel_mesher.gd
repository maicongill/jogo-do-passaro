class_name VoxelMesher
extends RefCounted
## A malha (surface nets) e a colisão de um bloco do TerrainSculpt, montadas fora do quadro
## principal (WorkerThreadPool). Recebe cópias de tudo o que precisa, inclusive o chão gerado
## embaixo do bloco já lido dos chunks (`heights`, `ground_colors`...), então não toca em nada
## da cena enquanto roda. O TerrainSculpt preenche a entrada, chama `run` numa thread e depois
## lê a saída.

const CORNER_POS := [
	Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0),
	Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)]
const EDGES := [0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7]

# --- Entrada ---
## Densidades, marcações e materiais postos do bloco (TerrainSculpt).
var d: PackedFloat32Array
var m: PackedFloat32Array
var p: PackedByteArray
var cells: int
var vox: float
## Até que célula gerar as arestas em cada eixo (a borda + só sem vizinho esculpido).
var ex: int
var ey: int
var ez: int
## Primeira amostra do bloco na grade global.
var sample_origin: Vector3i
var dirt_depth: float
## Os veios de minério (só leitura na thread).
var veins: OreVeins
## Chão gerado em cada coluna de amostras do bloco, (lx + 1) + (lz + 1) * n: altura, cor, UV e
## UV2 (como ChunkManager.ground_height e ground_attributes).
var heights: PackedFloat32Array
var ground_colors: PackedColorArray
var ground_uvs: PackedVector2Array
var ground_uv2s: PackedVector2Array

# --- Saída ---
var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
## CUSTOM0: quanto o ponto foi mexido e o material dele (TerrainSculpt.Ground).
var layers := PackedFloat32Array()
var indices := PackedInt32Array()
## Triângulos para a ConcavePolygonShape3D.
var faces := PackedVector3Array()

var _n: int
var _n2: int
var _corner_offsets: PackedInt32Array
var _cell_vert := PackedInt32Array()


func run() -> void:
	_n = cells + 3
	_n2 = _n * _n
	_corner_offsets = PackedInt32Array([0, 1, _n, _n + 1, _n2, _n2 + 1, _n2 + _n, _n2 + _n + 1])
	_cell_vert.resize(_n * _n2)
	_cell_vert.fill(-1)
	var sn := _n
	var sn2 := _n2
	for z in range(0, ez + 1):
		for y in range(0, ey + 1):
			var row := 1 + (y + 1) * sn + (z + 1) * sn2
			for x in range(0, ex + 1):
				var i := row + x
				var s0 := d[i] > 0.0
				if (d[i + 1] > 0.0) != s0:
					_quad(i - sn - sn2, i - sn2, i, i - sn, s0)
				if (d[i + sn] > 0.0) != s0:
					_quad(i - 1 - sn2, i - sn2, i, i - 1, not s0)
				if (d[i + sn2] > 0.0) != s0:
					_quad(i - 1 - sn, i - sn, i, i - 1, s0)
	faces.resize(indices.size())
	for k in indices.size():
		faces[k] = verts[indices[k]]


func _quad(a: int, b: int, c: int, e: int, flip: bool) -> void:
	var va := _cell_vertex(a)
	var vb := _cell_vertex(b)
	var vc := _cell_vertex(c)
	var vd := _cell_vertex(e)
	if flip:
		indices.append_array(PackedInt32Array([va, vd, vc, va, vc, vb]))
	else:
		indices.append_array(PackedInt32Array([va, vb, vc, va, vc, vd]))


func _cell_vertex(ci: int) -> int:
	var vi := _cell_vert[ci]
	if vi >= 0:
		return vi
	var cv := PackedFloat32Array()
	cv.resize(8)
	var cm := PackedFloat32Array()
	cm.resize(8)
	# O material do vértice é o do canto mais sólido da célula.
	var solid := 0
	for k in 8:
		cv[k] = d[ci + _corner_offsets[k]]
		cm[k] = m[ci + _corner_offsets[k]]
		if cv[k] > cv[solid]:
			solid = k
	var sum := Vector3.ZERO
	var count := 0
	for e in 12:
		var a: int = EDGES[e * 2]
		var b: int = EDGES[e * 2 + 1]
		if (cv[a] > 0.0) != (cv[b] > 0.0):
			sum += (CORNER_POS[a] as Vector3).lerp(CORNER_POS[b], cv[a] / (cv[a] - cv[b]))
			count += 1
	var cell := Vector3(ci % _n - 1, (ci / _n) % _n - 1, ci / _n2 - 1)
	var inner := sum / maxi(count, 1)
	var pos := (cell + inner) * vox
	var mark := lerpf(
		lerpf(lerpf(cm[0], cm[1], inner.x), lerpf(cm[2], cm[3], inner.x), inner.y),
		lerpf(lerpf(cm[4], cm[5], inner.x), lerpf(cm[6], cm[7], inner.x), inner.y), inner.z)
	var grad := Vector3(
		cv[1] - cv[0] + cv[3] - cv[2] + cv[5] - cv[4] + cv[7] - cv[6],
		cv[2] - cv[0] + cv[3] - cv[1] + cv[6] - cv[4] + cv[7] - cv[5],
		cv[4] - cv[0] + cv[5] - cv[1] + cv[6] - cv[2] + cv[7] - cv[3])
	var nrm := -grad.normalized() if grad.length_squared() > 0.000001 else Vector3.UP
	# Cor do bioma, floresta e grama vêm do chão gerado logo abaixo; rocha, neve e areia o
	# shader do terreno decide pela inclinação e pela altura.
	var column := _column(roundi(pos.x / vox), roundi(pos.z / vox))
	vi = verts.size()
	verts.append(pos)
	normals.append(nrm)
	colors.append(ground_colors[column])
	uvs.append(ground_uvs[column])
	uv2s.append(ground_uv2s[column])
	var material := 0
	if mark > 0.001:
		var corner := Vector3i(cell) + Vector3i(CORNER_POS[solid])
		material = _ground(p[ci + _corner_offsets[solid]], corner)
	layers.append(clampf(mark, 0.0, 1.0))
	layers.append(material)
	_cell_vert[ci] = vi
	return vi


## Índice da coluna de amostras (coordenadas locais, de -1 a cells + 1) nos dados do chão.
func _column(lx: int, lz: int) -> int:
	return (clampi(lx, -1, _n - 2) + 1) + (clampi(lz, -1, _n - 2) + 1) * _n


## Material da amostra local `l`: o posto (`placed` > 0) ou o natural, como
## TerrainSculpt.natural_ground.
func _ground(placed: int, l: Vector3i) -> int:
	if placed > 0:
		return placed - 1
	var point := Vector3(sample_origin + l) * vox
	return veins.ground(point, heights[_column(l.x, l.z)] - point.y, dirt_depth)
