class_name TerrainSculpt
extends Node3D
## Edição do terreno pelo jogador. Colunas de 8 x 8 m viram voxels (malha por surface nets,
## montada numa thread pelo VoxelMesher) quando editadas, e aí dá para esculpir em qualquer direção: paredes, túneis, saliências.
## As edições ficam aqui, fora dos chunks, então sobrevivem quando um chunk é descartado ou
## refeito em outro nível de detalhe. O chunk só abre um buraco na malha dele onde há coluna
## esculpida (TerrainChunk.apply_sculpt). A resolução (células por eixo) pode mudar com o
## jogo rodando: o que já foi editado é reamostrado.
##
## Camadas: cada amostra guarda também quanto foi mexida (`m`, de 0 a 1). Onde nada mudou o
## chão continua com a cara de antes (grama, rocha nas encostas...). O que foi mexido mostra o
## material da amostra (`ground_at`): o natural vem da profundidade (`natural_ground`, terra até
## `dirt_depth` metros abaixo do chão original, pedra mais fundo e os veios de minério do
## OreVeins no meio da pedra); o que o jogador pôs fica
## gravado no `p` do bloco (0 = natural, senão Ground + 1). A grama só some onde a superfície de
## cima mudou (grass_cut).
##
## Quem edita no jogo é a pá (Digger). As edições vão para o save do mundo (`save_state`).

## ADD/REMOVE/FLATTEN/SMOOTH são os pincéis do sandbox. DIG/FILL são da pá: tiram ou põem uma
## esfera sólida (subtração e união), o que mantém o campo de distância certo mesmo no fundo de
## um buraco já cavado, e então cada golpe anda sempre o mesmo tanto.
enum Brush { ADD, REMOVE, FLATTEN, SMOOTH, DIG, FILL }
## Material do chão. O número vai para a malha (CUSTOM0.y) e para o `p` dos blocos.
enum Ground { DIRT, STONE, COPPER, TIN, IRON }

const SIZE := 8.0 # lado de uma coluna, e de um bloco de voxels, em metros
const T := 2.0 # truncamento do campo de distância (densidade > 0 = sólido)
## Tempo por quadro para preparar malhas (ler o chão embaixo dos blocos) e aplicar as prontas.
const MESH_BUDGET_USEC := 4000
## Espera depois da última edição antes de reposicionar objetos e grama dos chunks.
const PROPS_DELAY := 0.3
## Lado da célula da máscara de grama, em metros.
const CUT_STEP := 0.5
const CUT_SIDE := 16 # células por lado de uma coluna (SIZE / CUT_STEP)
## A grama sai onde o topo subiu ou desceu mais que isto, ou onde foi mexido.
const CUT_HEIGHT := 0.12
const CUT_MARK := 0.3

var manager: ChunkManager
var columns := {} # Vector2i -> Vector2i(y_min, y_max) dos blocos da coluna
## Por coluna, o ponto mais baixo do chão original nela (para a água não aparecer no buraco).
var floors := {}
var blocks := {} # Vector3i -> Dictionary
var wire_material: Material = null
## Por coluna, onde a grama não nasce mais: CUT_SIDE x CUT_SIDE bytes (1 = cortada).
var grass_cut := {}
## Profundidade da camada de terra, abaixo do chão original.
var dirt_depth := 3.0
## Os veios de minério. Refeitos quando muda a semente do mundo ou um parâmetro deles.
var veins := OreVeins.new()
var _veins_seed := -1
var _params: TerrainParams = null

## Células por eixo em um bloco; as amostras locais vão de -1 a cells + 1.
var cells := 16:
	set(value):
		cells = value
		vox = SIZE / cells
		n = cells + 3
		n2 = n * n
var vox := 0.5
var n := 19
var n2 := 361

var _dirty := {}
var _material := ShaderMaterial.new()
## Colunas criadas e colunas editadas desde o último aviso aos chunks.
var _new_columns := {}
var _touched_columns := {}
var _props_timer := 0.0

## Malhas sendo montadas nas threads: Vector3i -> {"task": id, "mesher": VoxelMesher}.
var _jobs := {}


func setup(chunk_manager: ChunkManager) -> void:
	manager = chunk_manager
	_material.shader = preload("res://shaders/terrain_sculpt.gdshader")


## Os voxels usam uma cópia do shader do chão que entende as camadas: os mesmos valores.
func sync_material(terrain_material: ShaderMaterial) -> void:
	for uniform: Dictionary in _material.shader.get_shader_uniform_list():
		var value: Variant = terrain_material.get_shader_parameter(uniform.name)
		if value != null:
			_material.set_shader_parameter(uniform.name, value)


## Os parâmetros dos veios mudaram (ou é a primeira vez): refaz e pinta tudo de novo.
func set_ore_params(params: TerrainParams) -> void:
	_params = params
	_veins_seed = -1
	_update_veins()
	for key: Vector3i in blocks:
		_dirty[key] = true


## Mundo novo tem outra semente e outros veios.
func _update_veins() -> void:
	assert(_params != null, "TerrainSculpt sem set_ore_params")
	if manager.world.seed_value == _veins_seed:
		return
	_veins_seed = manager.world.seed_value
	veins = OreVeins.new()
	veins.setup(_veins_seed, _params)


func set_dirt_depth(depth: float) -> void:
	if is_equal_approx(depth, dirt_depth):
		return
	dirt_depth = depth
	for key: Vector3i in blocks:
		_dirty[key] = true


func _process(delta: float) -> void:
	# A cor dos voxels vem do chunk embaixo: o bloco de um chunk que ainda não carregou (save
	# aberto agora, ou longe do jogador) espera por ele.
	# A malha é montada numa thread; um bloco editado de novo enquanto a dele roda espera ela
	# acabar e entra de novo.
	var waiting := 0
	var t0 := Time.get_ticks_usec()
	for key: Vector3i in _jobs.keys():
		if Time.get_ticks_usec() - t0 > MESH_BUDGET_USEC:
			break
		var job: Dictionary = _jobs[key]
		if not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_jobs.erase(key)
		if blocks.has(key):
			_apply_mesh(blocks[key], job.mesher)
	for key: Vector3i in _dirty.keys():
		if Time.get_ticks_usec() - t0 > MESH_BUDGET_USEC:
			break
		if _jobs.has(key):
			continue
		if not _ground_loaded(key):
			waiting += 1
			continue
		_dirty.erase(key)
		if blocks.has(key):
			_start_mesh(blocks[key])
	# Só depois da malha pronta: o buraco no chão não pode aparecer antes dos voxels.
	if _dirty.size() > waiting or not _jobs.is_empty():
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


## Material do chão gerado neste ponto: terra até `dirt_depth` abaixo do chão original, pedra
## ou minério mais fundo (OreVeins). Acima do chão original (terra posta pelo jogador) é terra.
func natural_ground(point: Vector3) -> Ground:
	_update_veins()
	return veins.ground(point, manager.ground_height(point.x, point.z) - point.y, dirt_depth)


## Material neste ponto: o que o jogador pôs na amostra mais próxima, ou o natural.
func ground_at(point: Vector3) -> Ground:
	var s := Vector3i((point / vox).round())
	var key := Vector3i(_fdiv(s.x, cells), _fdiv(s.y, cells), _fdiv(s.z, cells))
	if blocks.has(key):
		var l := s - key * cells
		var placed: int = blocks[key].p[(l.x + 1) + (l.y + 1) * n + (l.z + 1) * n2]
		if placed > 0:
			return placed - 1 as Ground
	return natural_ground(point)


## As densidades, marcações e materiais postos vão comprimidos (zstd) e em base64, um texto
## curto no save.
func save_state() -> Dictionary:
	var saved := {}
	for key: Vector3i in blocks:
		saved[key] = [_pack(blocks[key].d), _pack(blocks[key].m), _pack_bytes(blocks[key].p)]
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
		var saved: Array = data.blocks[key]
		# Saves de antes dos materiais postos têm só densidade e marcações: tudo natural.
		var placed := PackedByteArray()
		placed.resize(n * n2)
		if saved.size() == 3:
			placed = _unpack_bytes(saved[2], n * n2)
		_add_block(key, _unpack(saved[0], size), _unpack(saved[1], size), placed)
	for col: Vector2i in columns:
		_new_columns[col] = true
		floors[col] = _column_floor(col)
	set_cells(wanted)


static func _pack(values: PackedFloat32Array) -> String:
	return Marshalls.raw_to_base64(values.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))


static func _pack_bytes(values: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(values.compress(FileAccess.COMPRESSION_ZSTD))


static func _unpack_bytes(text: String, size: int) -> PackedByteArray:
	var values := Marshalls.base64_to_raw(text).decompress(size, FileAccess.COMPRESSION_ZSTD)
	assert(values.size() == size, "Materiais do bloco de voxels do save com tamanho errado")
	return values


static func _unpack(text: String, size: int) -> PackedFloat32Array:
	var values := Marshalls.base64_to_raw(text).decompress(size, FileAccess.COMPRESSION_ZSTD) \
			.to_float32_array()
	assert(values.size() * 4 == size, "Bloco de voxels do save com tamanho errado")
	return values


## Mundo novo: as edições eram do mundo antigo.
func clear() -> void:
	for key: Vector3i in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[key].task)
	_jobs.clear()
	for key: Vector3i in blocks:
		blocks[key].body.queue_free()
	blocks.clear()
	columns.clear()
	floors.clear()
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
	var old_placed := {}
	for key: Vector3i in blocks:
		old.data[key] = blocks[key].d
		old.marks[key] = blocks[key].m
		old_placed[key] = blocks[key].p
	var old_cells := cells
	var old_n := n
	var old_n2 := n2
	cells = new_cells
	for key: Vector3i in blocks:
		var d := PackedFloat32Array()
		d.resize(n * n2)
		var marks := PackedFloat32Array()
		marks.resize(n * n2)
		var placed := PackedByteArray()
		placed.resize(n * n2)
		var src: PackedByteArray = old_placed[key]
		var o := Vector3(key) * SIZE
		var ratio: float = vox / old.vox
		for lz in range(-1, n - 1):
			for ly in range(-1, n - 1):
				for lx in range(-1, n - 1):
					var i := (lx + 1) + (ly + 1) * n + (lz + 1) * n2
					d[i] = _sample_old(old, "data", key, o, lx * ratio, ly * ratio, lz * ratio)
					marks[i] = _sample_old(old, "marks", key, o, lx * ratio, ly * ratio, lz * ratio)
					# O material não se mistura: vale o da amostra antiga mais próxima.
					var near := Vector3i((Vector3(lx, ly, lz) * ratio).round()).clamp(-Vector3i.ONE, Vector3i.ONE * old_cells + Vector3i.ONE)
					placed[i] = src[(near.x + 1) + (near.y + 1) * old_n + (near.z + 1) * old_n2]
		blocks[key].d = d
		blocks[key].m = marks
		blocks[key].p = placed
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
## FILL, `center` e `radius` são a esfera tirada ou posta, e `amount` não conta. Em DIG,
## `only` (um Ground) faz o golpe tirar só esse material: a pá tira a terra e a pedra fica.
## O que ADD e FILL põem onde era ar fica gravado como terra. Devolve quanto saiu de cada
## material, em m³ ({Ground: volume}; vazio fora de DIG).
func apply_brush(center: Vector3, radius: float, amount: float, mode: Brush, target := 0.0,
		only := -1) -> Dictionary:
	var removed := {}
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
		var placed: PackedByteArray = block.p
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
							if v > dist - sphere_radius and only >= 0 \
									and _sample_ground(placed[i], o + Vector3i(lx, ly, lz)) != only:
								continue
							v = minf(v, dist - sphere_radius)
						Brush.FILL:
							v = maxf(v, sphere_radius - dist)
					v = clampf(v, -T, T)
					# Só conta como mexido o que está perto da superfície e mudou de fato.
					var old_v := d[i]
					if absf(v - old_v) > 0.002 and (absf(old_v) < T or absf(v) < T):
						marks[i] = maxf(marks[i], smoothstep(0.0, 0.35, w))
					# Volume tirado: quanto da amostra deixou de ser sólido. Cada amostra conta uma
					# vez só, no bloco dono dela (as margens repetem as do vizinho).
					if mode == Brush.DIG and v < old_v and lx >= 0 and ly >= 0 and lz >= 0 \
							and lx < cells and ly < cells and lz < cells:
						var gone := clampf(0.5 + old_v / vox, 0.0, 1.0) - clampf(0.5 + v / vox, 0.0, 1.0)
						if gone > 0.0:
							var what := _sample_ground(placed[i], o + Vector3i(lx, ly, lz))
							removed[what] = float(removed.get(what, 0.0)) + gone * sv * sv * sv
					if old_v <= 0.0 and v > old_v:
						placed[i] = Ground.DIRT + 1
					d[i] = v
					changed = true
		if changed:
			block.d = d
			block.m = marks
			block.p = placed
			_dirty[key] = true
			_touched_columns[Vector2i(key.x, key.z)] = true
	_props_timer = PROPS_DELAY
	return removed


## Material de uma amostra (coordenadas globais da grade), com o valor do `p` dela.
func _sample_ground(placed: int, s: Vector3i) -> Ground:
	if placed > 0:
		return placed - 1 as Ground
	return natural_ground(Vector3(s) * vox)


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
	floors[col] = mn
	for y in range(r.x, r.y + 1):
		_create_block(Vector3i(col.x, y, col.y))
	_new_columns[col] = true
	# As vizinhas mudam quem gera as arestas da borda.
	for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_mark_column_dirty(col + off)


## Ponto mais baixo do chão original na coluna, em 3 x 3 pontos (coluna vinda do save, talvez
## longe dos chunks carregados).
func _column_floor(col: Vector2i) -> float:
	var lowest := INF
	for k in 3:
		for m in 3:
			lowest = minf(lowest, manager.ground_height((col.x + m * 0.5) * SIZE,
					(col.y + k * 0.5) * SIZE))
	return lowest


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
	var placed := PackedByteArray()
	placed.resize(n * n2)
	_add_block(key, d, marks, placed)


## Corpo, malha e colisão do bloco, com densidades `d`, marcações `marks` e materiais postos
## `placed` já prontos.
func _add_block(key: Vector3i, d: PackedFloat32Array, marks: PackedFloat32Array,
		placed: PackedByteArray) -> void:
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
	blocks[key] = {"key": key, "d": d, "m": marks, "p": placed, "body": body, "mesh": mesh, "wire": wire,
			"shape": shape}
	_dirty[key] = true


# --- Malha (surface nets) ----------------------------------------------------

## Copia o bloco e o chão embaixo dele para um VoxelMesher e o manda para uma thread. Bloco
## todo sólido ou todo ar fica sem malha na hora.
func _start_mesh(block: Dictionary) -> void:
	var key: Vector3i = block.key
	var d: PackedFloat32Array = block.d
	var has_pos := false
	var has_neg := false
	for v in d:
		if v > 0.0:
			has_pos = true
		else:
			has_neg = true
		if has_pos and has_neg:
			break
	if not (has_pos and has_neg):
		_apply_mesh(block, null)
		return
	var mesher := VoxelMesher.new()
	# Cópias: o jogador pode cavar de novo enquanto a thread lê.
	mesher.d = d.duplicate()
	mesher.m = (block.m as PackedFloat32Array).duplicate()
	mesher.p = (block.p as PackedByteArray).duplicate()
	mesher.cells = cells
	mesher.vox = vox
	# Sem vizinho esculpido, este bloco também gera as arestas da borda +, que entram um
	# pouco por baixo do chão do chunk e fecham a emenda.
	mesher.ex = cells if not columns.has(Vector2i(key.x + 1, key.z)) else cells - 1
	mesher.ez = cells if not columns.has(Vector2i(key.x, key.z + 1)) else cells - 1
	mesher.ey = cells if not blocks.has(key + Vector3i.UP) else cells - 1
	mesher.sample_origin = key * cells
	mesher.dirt_depth = dirt_depth
	_update_veins()
	mesher.veins = veins
	# O chão gerado em cada coluna de amostras: a thread não pode ler os chunks.
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var ground_colors := PackedColorArray()
	ground_colors.resize(n * n)
	var ground_uvs := PackedVector2Array()
	ground_uvs.resize(n * n)
	var ground_uv2s := PackedVector2Array()
	ground_uv2s.resize(n * n)
	for lz in range(-1, n - 1):
		for lx in range(-1, n - 1):
			var x := (mesher.sample_origin.x + lx) * vox
			var z := (mesher.sample_origin.z + lz) * vox
			var i := (lx + 1) + (lz + 1) * n
			heights[i] = manager.ground_height(x, z)
			var ground := manager.ground_attributes(x, z)
			ground_colors[i] = ground[0]
			ground_uvs[i] = ground[1]
			ground_uv2s[i] = ground[2]
	mesher.heights = heights
	mesher.ground_colors = ground_colors
	mesher.ground_uvs = ground_uvs
	mesher.ground_uv2s = ground_uv2s
	_jobs[key] = {"task": WorkerThreadPool.add_task(mesher.run, false, "Malha de voxels"),
			"mesher": mesher}


## Malha, linhas e colisão prontas no bloco; `mesher` nulo (ou sem triângulos) tira a malha.
func _apply_mesh(block: Dictionary, mesher: VoxelMesher) -> void:
	var mesh_node: MeshInstance3D = block.mesh
	var shape_node: CollisionShape3D = block.shape
	(block.wire as MeshInstance3D).mesh = null
	if mesher == null or mesher.indices.is_empty():
		mesh_node.mesh = null
		shape_node.shape = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = mesher.verts
	arrays[Mesh.ARRAY_NORMAL] = mesher.normals
	arrays[Mesh.ARRAY_COLOR] = mesher.colors
	arrays[Mesh.ARRAY_TEX_UV] = mesher.uvs
	arrays[Mesh.ARRAY_TEX_UV2] = mesher.uv2s
	arrays[Mesh.ARRAY_CUSTOM0] = mesher.layers
	arrays[Mesh.ARRAY_INDEX] = mesher.indices
	var mesh := ArrayMesh.new()
	# CUSTOM0: quanto o ponto foi mexido e o material dele (terrain_sculpt.gdshader).
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, _material)
	mesh_node.mesh = mesh
	if wire_material != null:
		(block.wire as MeshInstance3D).mesh = wire_mesh(mesher.verts, mesher.normals,
				mesher.indices, wire_material)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(mesher.faces)
	shape_node.shape = shape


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
