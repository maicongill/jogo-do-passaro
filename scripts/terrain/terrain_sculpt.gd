class_name TerrainSculpt
extends Node3D
## Edição do terreno pelo jogador. Colunas de 8 x 8 m viram voxels (malha por surface nets)
## quando editadas, e aí dá para esculpir em qualquer direção: paredes, túneis, saliências.
## As edições ficam aqui, fora dos chunks, então sobrevivem quando um chunk é descartado ou
## refeito em outro nível de detalhe. O chunk só abre um buraco na malha dele onde há coluna
## esculpida (TerrainChunk.apply_sculpt). A resolução (células por eixo) pode mudar com o
## jogo rodando: o que já foi editado é reamostrado.
##
## Camadas: cada amostra guarda também quanto foi mexida (`m`, de 0 a 1). Onde nada mudou o
## chão continua com a cara de antes (grama, rocha nas encostas...). O que foi mexido vira
## terra até `dirt_depth` metros abaixo do chão original e pedra mais fundo; o que foi
## adicionado é terra. A grama só some onde a superfície de cima mudou (grass_cut).
##
## Quem edita no jogo é a pá (Digger). As edições vão para o save do mundo (`save_state`).

## ADD/REMOVE/FLATTEN/SMOOTH são os pincéis do sandbox. DIG/FILL são da pá: tiram ou põem uma
## esfera sólida (subtração e união), o que mantém o campo de distância certo mesmo no fundo de
## um buraco já cavado, e então cada golpe anda sempre o mesmo tanto.
enum Brush { ADD, REMOVE, FLATTEN, SMOOTH, DIG, FILL }

const SIZE := 8.0 # lado de uma coluna, e de um bloco de voxels, em metros
const T := 2.0 # truncamento do campo de distância (densidade > 0 = sólido)
const MESH_BUDGET_USEC := 8000
## Espera depois da última edição antes de reposicionar objetos e grama dos chunks.
const PROPS_DELAY := 0.3
## Lado da célula da máscara de grama, em metros.
const CUT_STEP := 0.5
const CUT_SIDE := 16 # células por lado de uma coluna (SIZE / CUT_STEP)
## A grama sai onde o topo subiu ou desceu mais que isto, ou onde foi mexido.
const CUT_HEIGHT := 0.12
const CUT_MARK := 0.3

const CORNER_POS := [
	Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0),
	Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)]
const EDGES := [0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7]

var manager: ChunkManager
var columns := {} # Vector2i -> Vector2i(y_min, y_max) dos blocos da coluna
var blocks := {} # Vector3i -> Dictionary
var wire_material: Material = null
## Por coluna, onde a grama não nasce mais: CUT_SIDE x CUT_SIDE bytes (1 = cortada).
var grass_cut := {}
## Profundidade da camada de terra, abaixo do chão original.
var dirt_depth := 3.0

## Células por eixo em um bloco; as amostras locais vão de -1 a cells + 1.
var cells := 16:
	set(value):
		cells = value
		vox = SIZE / cells
		n = cells + 3
		n2 = n * n
		_corner_offsets = PackedInt32Array([0, 1, n, n + 1, n2, n2 + 1, n2 + n, n2 + n + 1])
var vox := 0.5
var n := 19
var n2 := 361

var _corner_offsets := PackedInt32Array([0, 1, 19, 20, 361, 362, 380, 381])
var _dirty := {}
var _material := ShaderMaterial.new()
## Colunas criadas e colunas editadas desde o último aviso aos chunks.
var _new_columns := {}
var _touched_columns := {}
var _props_timer := 0.0

# Buffers usados durante a geração de uma malha.
var _md := PackedFloat32Array()
var _cell_vert := PackedInt32Array()
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _uv2s := PackedVector2Array()
var _layers := PackedFloat32Array()
var _mm := PackedFloat32Array()
var _indices := PackedInt32Array()
var _origin := Vector3.ZERO


func setup(chunk_manager: ChunkManager) -> void:
	manager = chunk_manager
	_material.shader = preload("res://shaders/terrain_sculpt.gdshader")


## Os voxels usam uma cópia do shader do chão que entende as camadas: os mesmos valores.
func sync_material(terrain_material: ShaderMaterial) -> void:
	for uniform: Dictionary in _material.shader.get_shader_uniform_list():
		var value: Variant = terrain_material.get_shader_parameter(uniform.name)
		if value != null:
			_material.set_shader_parameter(uniform.name, value)


func set_dirt_depth(depth: float) -> void:
	if is_equal_approx(depth, dirt_depth):
		return
	dirt_depth = depth
	for key: Vector3i in blocks:
		_dirty[key] = true


func _process(delta: float) -> void:
	# A cor dos voxels vem do chunk embaixo: o bloco de um chunk que ainda não carregou (save
	# aberto agora, ou longe do jogador) espera por ele.
	var waiting := 0
	if not _dirty.is_empty():
		var t0 := Time.get_ticks_usec()
		for key: Vector3i in _dirty.keys():
			if Time.get_ticks_usec() - t0 > MESH_BUDGET_USEC:
				break
			if not _ground_loaded(key):
				waiting += 1
				continue
			_dirty.erase(key)
			if blocks.has(key):
				_mesh_block(blocks[key])
	# Só depois da malha pronta: o buraco no chão não pode aparecer antes dos voxels.
	if _dirty.size() > waiting:
		return
	if not _new_columns.is_empty():
		var created := _new_columns
		_new_columns = {}
		manager.refresh_sculpt(created, true)
	_props_timer -= delta
	if not _touched_columns.is_empty() and _props_timer <= 0.0:
		var touched := _touched_columns
		_touched_columns = {}
		for col: Vector2i in touched:
			_update_grass_cut(col)
		manager.refresh_sculpt(touched, false)


func _ground_loaded(key: Vector3i) -> bool:
	return manager.chunk_at((key.x + 0.5) * SIZE, (key.z + 0.5) * SIZE) != null


## O que foi cavado aqui sai como pedra? Fundo demais em relação ao chão original (abaixo da
## camada de terra). Terra adicionada pelo jogador fica acima do chão, então é terra.
func is_stone(point: Vector3) -> bool:
	return manager.ground_height(point.x, point.z) - point.y > dirt_depth


## As densidades e marcações vão comprimidas (zstd) e em base64, um texto curto no save.
func save_state() -> Dictionary:
	var saved := {}
	for key: Vector3i in blocks:
		saved[key] = [_pack(blocks[key].d), _pack(blocks[key].m)]
	return {"cells": cells, "columns": columns.duplicate(), "blocks": saved,
			"grass_cut": grass_cut.duplicate()}


## Chamar depois do `setup`. Os blocos voltam na resolução gravada e depois são reamostrados
## para a atual, se ela mudou.
func load_state(data: Dictionary) -> void:
	var wanted := cells
	clear()
	cells = data.cells
	columns = data.columns.duplicate()
	grass_cut = data.grass_cut.duplicate()
	var size := n * n2 * 4
	for key: Vector3i in data.blocks:
		var pair: Array = data.blocks[key]
		_add_block(key, _unpack(pair[0], size), _unpack(pair[1], size))
	for col: Vector2i in columns:
		_new_columns[col] = true
	set_cells(wanted)


static func _pack(values: PackedFloat32Array) -> String:
	return Marshalls.raw_to_base64(values.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))


static func _unpack(text: String, size: int) -> PackedFloat32Array:
	var values := Marshalls.base64_to_raw(text).decompress(size, FileAccess.COMPRESSION_ZSTD) \
			.to_float32_array()
	assert(values.size() * 4 == size, "Bloco de voxels do save com tamanho errado")
	return values


## Mundo novo: as edições eram do mundo antigo.
func clear() -> void:
	for key: Vector3i in blocks:
		blocks[key].body.queue_free()
	blocks.clear()
	columns.clear()
	grass_cut.clear()
	_dirty.clear()
	_new_columns.clear()
	_touched_columns.clear()


func is_sculpted(x: float, z: float) -> bool:
	return columns.has(Vector2i(floori(x / SIZE), floori(z / SIZE)))


## Alguma coluna esculpida no quadrado [x0, x0 + size) x [z0, z0 + size)?
func has_columns_in(x0: float, z0: float, size: float) -> bool:
	if columns.is_empty():
		return false
	for cz in range(floori(z0 / SIZE), floori((z0 + size - 0.001) / SIZE) + 1):
		for cx in range(floori(x0 / SIZE), floori((x0 + size - 0.001) / SIZE) + 1):
			if columns.has(Vector2i(cx, cz)):
				return true
	return false


## Altura da superfície mais alta da coluna esculpida neste ponto, ou NAN.
func surface_height(x: float, z: float) -> float:
	return top_surface(x, z).x


## Superfície mais alta neste ponto: x é a altura (NAN fora das colunas esculpidas), y quanto
## ela foi mexida.
func top_surface(x: float, z: float) -> Vector2:
	var col := Vector2i(floori(x / SIZE), floori(z / SIZE))
	if not columns.has(col):
		return Vector2(NAN, 0.0)
	var r: Vector2i = columns[col]
	var sx := roundi(x / vox)
	var sz := roundi(z / vox)
	var above := -T
	for y in range(r.y, r.x - 1, -1):
		var key := Vector3i(col.x, y, col.y)
		if not blocks.has(key):
			continue
		var d: PackedFloat32Array = blocks[key].d
		var marks: PackedFloat32Array = blocks[key].m
		var o := key * cells
		var lx := clampi(sx - o.x, -1, n - 2)
		var lz := clampi(sz - o.z, -1, n - 2)
		for ly in range(cells - 1, -1, -1):
			var i := (lx + 1) + (ly + 1) * n + (lz + 1) * n2
			var v := d[i]
			if v > 0.0:
				# Entre esta amostra (sólida) e a de cima (ar).
				var mark := maxf(marks[i], marks[i + n] if ly < n - 2 else 0.0)
				return Vector2((o.y + ly + v / (v - above)) * vox, mark)
			above = v
	return Vector2(NAN, 0.0)


## Refaz a máscara de grama da coluna: corta onde o topo mudou de altura ou foi mexido.
func _update_grass_cut(col: Vector2i) -> void:
	if not columns.has(col):
		return
	var cut := PackedByteArray()
	cut.resize(CUT_SIDE * CUT_SIDE)
	var any := false
	for k in CUT_SIDE:
		for m in CUT_SIDE:
			var x := (col.x * CUT_SIDE + m + 0.5) * CUT_STEP
			var z := (col.y * CUT_SIDE + k + 0.5) * CUT_STEP
			var top := top_surface(x, z)
			if is_nan(top.x) or top.y > CUT_MARK \
					or absf(top.x - manager.ground_height(x, z)) > CUT_HEIGHT:
				cut[k * CUT_SIDE + m] = 1
				any = true
	if any:
		grass_cut[col] = cut
	else:
		grass_cut.erase(col)


func set_wireframe(material: Material) -> void:
	wire_material = material
	for key: Vector3i in blocks:
		_dirty[key] = true


## Muda a resolução e reamostra (trilinear) todos os blocos já editados.
func set_cells(new_cells: int) -> void:
	if new_cells == cells:
		return
	var old := {"cells": cells, "n": n, "n2": n2, "vox": vox, "data": {}, "marks": {}}
	for key: Vector3i in blocks:
		old.data[key] = blocks[key].d
		old.marks[key] = blocks[key].m
	cells = new_cells
	for key: Vector3i in blocks:
		var d := PackedFloat32Array()
		d.resize(n * n2)
		var marks := PackedFloat32Array()
		marks.resize(n * n2)
		var o := Vector3(key) * SIZE
		var ratio: float = vox / old.vox
		for lz in range(-1, n - 1):
			for ly in range(-1, n - 1):
				for lx in range(-1, n - 1):
					var i := (lx + 1) + (ly + 1) * n + (lz + 1) * n2
					d[i] = _sample_old(old, "data", key, o, lx * ratio, ly * ratio, lz * ratio)
					marks[i] = _sample_old(old, "marks", key, o, lx * ratio, ly * ratio, lz * ratio)
		blocks[key].d = d
		blocks[key].m = marks
		_dirty[key] = true


## `field` é "data" (densidade) ou "marks" (quanto foi mexido).
func _sample_old(old: Dictionary, field: String, key: Vector3i, o: Vector3, gx: float, gy: float,
		gz: float) -> float:
	var old_cells: int = old.cells
	var old_n: int = old.n
	var old_n2: int = old.n2
	var old_vox: float = old.vox
	var source: Dictionary = old[field]
	var src: PackedFloat32Array = source[key]
	var ix := floori(gx)
	var iy := floori(gy)
	var iz := floori(gz)
	var inside := ix >= -1 and iy >= -1 and iz >= -1 \
			and ix < old_cells + 1 and iy < old_cells + 1 and iz < old_cells + 1
	var v := PackedFloat32Array()
	v.resize(8)
	for c in 8:
		var sx := ix + (c & 1)
		var sy := iy + ((c >> 1) & 1)
		var sz := iz + ((c >> 2) & 1)
		if inside:
			v[c] = src[(sx + 1) + (sy + 1) * old_n + (sz + 1) * old_n2]
			continue
		# Fora da margem: o bloco vizinho antigo, ou o chão original.
		var w := o + Vector3(sx, sy, sz) * old_vox
		var k := Vector3i(floori(w.x / SIZE), floori(w.y / SIZE), floori(w.z / SIZE))
		if source.has(k):
			var l := Vector3i(roundi((w.x - k.x * SIZE) / old_vox),
					roundi((w.y - k.y * SIZE) / old_vox), roundi((w.z - k.z * SIZE) / old_vox))
			v[c] = source[k][(l.x + 1) + (l.y + 1) * old_n + (l.z + 1) * old_n2]
		elif field == "data":
			v[c] = _base_density(w.x, w.y, w.z)
		else:
			v[c] = 0.0
	var tx := gx - ix
	var ty := gy - iy
	var tz := gz - iz
	return lerpf(
		lerpf(lerpf(v[0], v[1], tx), lerpf(v[2], v[3], tx), ty),
		lerpf(lerpf(v[4], v[5], tx), lerpf(v[6], v[7], tx), ty), tz)


## Densidade do chão gerado: distância até a superfície, aproximada pela inclinação.
func _base_density(x: float, y: float, z: float) -> float:
	return clampf((manager.ground_height(x, z) - y) * _normal_y(x, z), -T, T)


func _normal_y(x: float, z: float) -> float:
	var dx := manager.ground_height(x + 0.5, z) - manager.ground_height(x - 0.5, z)
	var dz := manager.ground_height(x, z + 0.5) - manager.ground_height(x, z - 0.5)
	return 1.0 / sqrt(1.0 + dx * dx + dz * dz)


# --- Edição ------------------------------------------------------------------

## `amount` em metros por aplicação (ADD/REMOVE) ou taxa de 0 a 1 (FLATTEN/SMOOTH). Em DIG e
## FILL, `center` e `radius` são a esfera tirada ou posta, e `amount` não conta.
func apply_brush(center: Vector3, radius: float, amount: float, mode: Brush, target := 0.0) -> void:
	var sphere_radius := radius
	if mode == Brush.DIG or mode == Brush.FILL:
		# Um pouco além da esfera, para as amostras de fora ficarem coerentes com a borda nova.
		radius += vox * 2.0
	var smin := Vector3i(ceili((center.x - radius) / vox), ceili((center.y - radius) / vox),
			ceili((center.z - radius) / vox))
	var smax := Vector3i(floori((center.x + radius) / vox), floori((center.y + radius) / vox),
			floori((center.z + radius) / vox))
	# Todo bloco cuja região (com a margem) contém amostras afetadas.
	var keys: Array[Vector3i] = []
	for cz in range(_cdiv(smin.z - cells - 1, cells), _fdiv(smax.z + 1, cells) + 1):
		for cy in range(_cdiv(smin.y - cells - 1, cells), _fdiv(smax.y + 1, cells) + 1):
			for cx in range(_cdiv(smin.x - cells - 1, cells), _fdiv(smax.x + 1, cells) + 1):
				var key := Vector3i(cx, cy, cz)
				_ensure_block(key)
				keys.append(key)

	var snaps := {}
	if mode == Brush.SMOOTH:
		for key in keys:
			snaps[key] = (blocks[key].d as PackedFloat32Array).duplicate()

	var signed := -amount if mode == Brush.REMOVE else amount
	var sn := n
	var sn2 := n2
	var sv := vox
	var r2 := radius * radius
	var lmin := Vector3i(-1, -1, -1)
	var lmax := Vector3i(sn - 2, sn - 2, sn - 2)
	for key in keys:
		var block: Dictionary = blocks[key]
		var d: PackedFloat32Array = block.d
		var marks: PackedFloat32Array = block.m
		var o := key * cells
		var l0 := (smin - o).clamp(lmin, lmax)
		var l1 := (smax - o).clamp(lmin, lmax)
		var changed := false
		for lz in range(l0.z, l1.z + 1):
			var dz := (o.z + lz) * sv - center.z
			for ly in range(l0.y, l1.y + 1):
				var wy := (o.y + ly) * sv
				var dy := wy - center.y
				for lx in range(l0.x, l1.x + 1):
					var dx := (o.x + lx) * sv - center.x
					var dist2 := dx * dx + dy * dy + dz * dz
					if dist2 > r2:
						continue
					var dist := sqrt(dist2)
					var w := 1.0 - dist / radius
					w = w * w * (3.0 - 2.0 * w)
					var i := (lx + 1) + (ly + 1) * sn + (lz + 1) * sn2
					var v := d[i]
					match mode:
						Brush.ADD, Brush.REMOVE:
							v += signed * w
						Brush.FLATTEN:
							v = lerpf(v, clampf(target - wy, -T, T), clampf(amount * w, 0.0, 1.0))
						Brush.SMOOTH:
							var avg := _smooth_avg(snaps, key, o, lx, ly, lz)
							v = lerpf(v, avg, clampf(amount * w, 0.0, 1.0))
						Brush.DIG:
							v = minf(v, dist - sphere_radius)
						Brush.FILL:
							v = maxf(v, sphere_radius - dist)
					v = clampf(v, -T, T)
					# Só conta como mexido o que está perto da superfície e mudou de fato.
					var old_v := d[i]
					if absf(v - old_v) > 0.002 and (absf(old_v) < T or absf(v) < T):
						marks[i] = maxf(marks[i], smoothstep(0.0, 0.35, w))
					d[i] = v
					changed = true
		if changed:
			block.d = d
			block.m = marks
			_dirty[key] = true
			_touched_columns[Vector2i(key.x, key.z)] = true
	_props_timer = PROPS_DELAY


func _smooth_avg(snaps: Dictionary, key: Vector3i, o: Vector3i, lx: int, ly: int, lz: int) -> float:
	var src: PackedFloat32Array = snaps[key]
	var sum := 0.0
	for off: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0),
			Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		var l := Vector3i(lx, ly, lz) + off
		if l.x >= -1 and l.y >= -1 and l.z >= -1 and l.x <= n - 2 and l.y <= n - 2 and l.z <= n - 2:
			sum += src[(l.x + 1) + (l.y + 1) * n + (l.z + 1) * n2]
		else:
			sum += _density_global(snaps, o + l)
	return sum / 6.0


func _density_global(snaps: Dictionary, s: Vector3i) -> float:
	var key := Vector3i(_fdiv(s.x, cells), _fdiv(s.y, cells), _fdiv(s.z, cells))
	var l := s - key * cells
	var i := (l.x + 1) + (l.y + 1) * n + (l.z + 1) * n2
	if snaps.has(key):
		return snaps[key][i]
	if blocks.has(key):
		return blocks[key].d[i]
	return _base_density(s.x * vox, s.y * vox, s.z * vox)


# --- Colunas e blocos ----------------------------------------------------------

func _ensure_column(col: Vector2i) -> void:
	if columns.has(col):
		return
	var x0 := col.x * SIZE
	var z0 := col.y * SIZE
	var mn := INF
	var mx := -INF
	var probe := SIZE / 8.0
	for k in 11:
		for m in 11:
			var h := manager.ground_height(x0 + (m - 1) * probe, z0 + (k - 1) * probe)
			mn = minf(mn, h)
			mx = maxf(mx, h)
	var r := Vector2i(floori((mn - T - 1.0) / SIZE), floori((mx + T + 1.0) / SIZE))
	columns[col] = r
	for y in range(r.x, r.y + 1):
		_create_block(Vector3i(col.x, y, col.y))
	_new_columns[col] = true
	# As vizinhas mudam quem gera as arestas da borda.
	for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_mark_column_dirty(col + off)


func _ensure_block(key: Vector3i) -> void:
	if blocks.has(key):
		return
	var col := Vector2i(key.x, key.z)
	_ensure_column(col)
	if blocks.has(key):
		return
	var r: Vector2i = columns[col]
	if key.y > r.y:
		_dirty[Vector3i(col.x, r.y, col.y)] = true
		for y in range(r.y + 1, key.y + 1):
			_create_block(Vector3i(col.x, y, col.y))
		r.y = key.y
	elif key.y < r.x:
		for y in range(key.y, r.x):
			_create_block(Vector3i(col.x, y, col.y))
		r.x = key.y
	columns[col] = r


func _mark_column_dirty(col: Vector2i) -> void:
	if not columns.has(col):
		return
	var r: Vector2i = columns[col]
	for y in range(r.x, r.y + 1):
		_dirty[Vector3i(col.x, y, col.y)] = true


func _create_block(key: Vector3i) -> void:
	var d := PackedFloat32Array()
	d.resize(n * n2)
	var o := key * cells
	for lz in range(-1, n - 1):
		var wz := (o.z + lz) * vox
		for lx in range(-1, n - 1):
			var wx := (o.x + lx) * vox
			var h := manager.ground_height(wx, wz)
			var ny := _normal_y(wx, wz)
			var base := (lx + 1) + (lz + 1) * n2
			for ly in range(-1, n - 1):
				d[base + (ly + 1) * n] = clampf((h - (o.y + ly) * vox) * ny, -T, T)
	var marks := PackedFloat32Array()
	marks.resize(n * n2)
	_add_block(key, d, marks)


## Corpo, malha e colisão do bloco, com densidades `d` e marcações `marks` já prontas.
func _add_block(key: Vector3i, d: PackedFloat32Array, marks: PackedFloat32Array) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(key) * SIZE
	var mesh := MeshInstance3D.new()
	body.add_child(mesh)
	var wire := MeshInstance3D.new()
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(wire)
	var shape := CollisionShape3D.new()
	body.add_child(shape)
	add_child(body)
	blocks[key] = {"key": key, "d": d, "m": marks, "body": body, "mesh": mesh, "wire": wire,
			"shape": shape}
	_dirty[key] = true


# --- Malha (surface nets) ----------------------------------------------------

func _mesh_block(block: Dictionary) -> void:
	var key: Vector3i = block.key
	var mesh_node: MeshInstance3D = block.mesh
	var shape_node: CollisionShape3D = block.shape
	(block.wire as MeshInstance3D).mesh = null
	_md = block.d
	_mm = block.m
	var has_pos := false
	var has_neg := false
	for v in _md:
		if v > 0.0:
			has_pos = true
		else:
			has_neg = true
		if has_pos and has_neg:
			break
	if not (has_pos and has_neg):
		mesh_node.mesh = null
		shape_node.shape = null
		return

	# Sem vizinho esculpido, este bloco também gera as arestas da borda +, que entram um
	# pouco por baixo do chão do chunk e fecham a emenda.
	var ex := cells if not columns.has(Vector2i(key.x + 1, key.z)) else cells - 1
	var ez := cells if not columns.has(Vector2i(key.x, key.z + 1)) else cells - 1
	var ey := cells if not blocks.has(key + Vector3i.UP) else cells - 1

	var sn := n
	var sn2 := n2
	_origin = Vector3(key) * SIZE
	_cell_vert.resize(sn * sn2)
	_cell_vert.fill(-1)
	_verts = PackedVector3Array()
	_normals = PackedVector3Array()
	_colors = PackedColorArray()
	_uvs = PackedVector2Array()
	_uv2s = PackedVector2Array()
	_layers = PackedFloat32Array()
	_indices = PackedInt32Array()

	for z in range(0, ez + 1):
		for y in range(0, ey + 1):
			var row := 1 + (y + 1) * sn + (z + 1) * sn2
			for x in range(0, ex + 1):
				var i := row + x
				var s0 := _md[i] > 0.0
				if (_md[i + 1] > 0.0) != s0:
					_quad(i - sn - sn2, i - sn2, i, i - sn, s0)
				if (_md[i + sn] > 0.0) != s0:
					_quad(i - 1 - sn2, i - sn2, i, i - 1, not s0)
				if (_md[i + sn2] > 0.0) != s0:
					_quad(i - 1 - sn, i - sn, i, i - 1, s0)

	if _indices.is_empty():
		mesh_node.mesh = null
		shape_node.shape = null
		return

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2s
	arrays[Mesh.ARRAY_CUSTOM0] = _layers
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	# CUSTOM0: quanto o ponto foi mexido e quanto dele é pedra (terrain_sculpt.gdshader).
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, _material)
	mesh_node.mesh = mesh
	if wire_material != null:
		(block.wire as MeshInstance3D).mesh = wire_mesh(_verts, _normals, _indices, wire_material)

	var faces := PackedVector3Array()
	faces.resize(_indices.size())
	for k in _indices.size():
		faces[k] = _verts[_indices[k]]
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape_node.shape = shape


func _quad(a: int, b: int, c: int, d: int, flip: bool) -> void:
	var va := _cell_vertex(a)
	var vb := _cell_vertex(b)
	var vc := _cell_vertex(c)
	var vd := _cell_vertex(d)
	if flip:
		_indices.append_array(PackedInt32Array([va, vd, vc, va, vc, vb]))
	else:
		_indices.append_array(PackedInt32Array([va, vb, vc, va, vc, vd]))


func _cell_vertex(ci: int) -> int:
	var vi := _cell_vert[ci]
	if vi >= 0:
		return vi
	var cv := PackedFloat32Array()
	cv.resize(8)
	var cm := PackedFloat32Array()
	cm.resize(8)
	for k in 8:
		cv[k] = _md[ci + _corner_offsets[k]]
		cm[k] = _mm[ci + _corner_offsets[k]]
	var sum := Vector3.ZERO
	var count := 0
	for e in 12:
		var a: int = EDGES[e * 2]
		var b: int = EDGES[e * 2 + 1]
		if (cv[a] > 0.0) != (cv[b] > 0.0):
			sum += (CORNER_POS[a] as Vector3).lerp(CORNER_POS[b], cv[a] / (cv[a] - cv[b]))
			count += 1
	var cell := Vector3(ci % n - 1, (ci / n) % n - 1, ci / n2 - 1)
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
	var world := _origin + pos
	var ground := manager.ground_attributes(world.x, world.z)
	vi = _verts.size()
	_verts.append(pos)
	_normals.append(nrm)
	_colors.append(ground[0])
	_uvs.append(ground[1])
	_uv2s.append(ground[2])
	# Camada pela profundidade em relação ao chão original: terra em cima, pedra embaixo.
	var depth := manager.ground_height(world.x, world.z) - world.y
	var stone := 0.0
	if mark > 0.001:
		stone = smoothstep(dirt_depth - 0.3, dirt_depth + 0.3, depth)
	_layers.append(clampf(mark, 0.0, 1.0))
	_layers.append(stone)
	_cell_vert[ci] = vi
	return vi


## Malha de linhas com as arestas dos triângulos, para ver a malha.
static func wire_mesh(verts: PackedVector3Array, normals: PackedVector3Array,
		tri: PackedInt32Array, material: Material) -> ArrayMesh:
	var lines := PackedInt32Array()
	lines.resize(tri.size() * 2)
	for t in range(0, tri.size(), 3):
		var a := tri[t]
		var b := tri[t + 1]
		var c := tri[t + 2]
		var o := t * 2
		lines[o] = a
		lines[o + 1] = b
		lines[o + 2] = b
		lines[o + 3] = c
		lines[o + 4] = c
		lines[o + 5] = a
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = lines
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


static func _fdiv(a: int, b: int) -> int:
	return floori(float(a) / b)


static func _cdiv(a: int, b: int) -> int:
	return ceili(float(a) / b)
