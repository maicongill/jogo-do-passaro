class_name GrassField
extends Node3D
## Grama pintada perto do jogador (guias/grama-pintada.md, 4.B). O raio em volta da câmera é
## dividido em blocos de 16 m, e cada bloco é um MultiMesh gerado numa thread. Os blocos
## entram e saem conforme a câmera anda; a cor e a luz vêm do chão, no shader.
##
## A cor do chão na raiz de cada tufo é desenhada uma vez por bloco, numa SubViewport com um
## pixel por tufo (grass_ground_bake.gdshader), e a grama só lê o pixel. Calcular no
## grass.gdshader repetiria a conta em cada vértice a cada frame, e calcular em GDScript
## tomaria as threads que geram os chunks. Cada bloco tem então a própria cópia do material.
##
## A densidade segue um ruído grande: em parte a grama é cheia, em parte fica rala ou abre
## clareiras. `_large` é uma cópia exata do `terrain_large` de shaders/terrain_color.gdshaderinc.
##
## Longe, cada bloco desenha só uma parte dos tufos (`_keep`), e os que ficam são mais largos,
## para o gramado continuar cheio. Os tufos estão em ordem sorteada, então cortar o fim da
## lista raleia o bloco por igual; o shader encolhe cada um antes de ele ser cortado.
##
## Planície e floresta têm parâmetros próprios; os vales da montanha usam os da floresta. O
## chunk diz, por vértice, quanto do chão é floresta, e cada tufo mistura os dois conjuntos.

const BLOCK := 16.0
const VARIANTS := 4
## Até THIN_START metros da câmera todos os tufos aparecem; a partir de THIN_END, só a parte
## THIN_KEEP deles.
const THIN_START := 25.0
const THIN_END := 90.0
const THIN_KEEP := 0.3
## Faixa da lista em que os tufos encolhem antes de serem cortados.
const THIN_FADE := 0.12
## Quanto a câmera pode andar entre um `update` e o próximo (no voo, até 60 m/s).
const THIN_MARGIN := 16.0
## Blocos começados por atualização, para entrar na tela sem travar o jogo.
const MAX_STARTS := 4
const CARD_SIZE := 256
## Tamanho do tufo na escala 1, em metros. A base fica na origem.
const TUFT_WIDTH := 0.7
const TUFT_HEIGHT := 0.55
## Quanto a ponta de cada cartão do tufo abre para fora.
const TUFT_OPEN := 0.35
## Inclinação aleatória de cada tufo, e quanto ele segue a normal do chão.
const TUFT_TILT := 0.25
const GROUND_FOLLOW := 0.5
## Rastro do jogador: um ponto novo a cada tanto de caminho, até o tamanho do array do shader.
const TRAMPLE_POINTS := 24
const TRAMPLE_SPACING := 0.7
## Dos pés até o centro da cápsula do jogador.
const FEET_OFFSET := 0.9
## Largura da imagem de cor dos tufos: o tufo k fica na coluna k % largura, linha k / largura.
const BAKE_WIDTH := 64
## Uniformes do material da grama que valem para todos os blocos. A pisada fica de fora: só
## os blocos perto do jogador recebem.
const SHARED_UNIFORMS := ["grass_radius", "wind_strength", "wind_speed", "base_shade_plains",
		"tip_brightness_plains", "base_shade_forest", "tip_brightness_forest", "trample_flatten"]
## Uniformes do terreno que decidem a cor do chão.
const GROUND_UNIFORMS := ["sea_level", "snow_line", "rock_slope", "sand_height",
		"detail_plains", "detail_forest", "detail_size_plains", "detail_size_forest",
		"dirt_plains", "dirt_forest", "clearing_plains", "full_plains", "clearing_forest",
		"full_forest", "clearing_size_plains", "clearing_size_forest", "dirt_edge",
		"dirt_softness"]

## Modelo dos materiais dos blocos: cada bloco usa uma cópia, com a própria imagem de cor.
var _material := ShaderMaterial.new()
## Modelo do material que desenha a cor dos tufos de um bloco.
var _bake_material := ShaderMaterial.new()
## Blocos que receberam a pisada, para zerar quando o jogador se afasta.
var _trampled: Dictionary = {}
var _mesh: ArrayMesh
var _blocks: Dictionary = {}
var _tasks: Dictionary = {}
var _done: Array[Dictionary] = []
var _done_mutex := Mutex.new()
var _enabled := true
var _radius := 60.0
## O que muda o resultado de um bloco. Quando muda, tudo é refeito.
var _settings: Dictionary = {}
var _player: Node3D
## Pontos do rastro, do mais novo para o mais velho: xyz nos pés e w = segundos desde a pisada.
var _trail: Array[Vector4] = []
var _trample_on := true
var _trample_time := 3.0
var _trample_uniform := PackedVector4Array()


## `player` amassa a grama por onde anda.
func setup(player: Node3D) -> void:
	_player = player
	_trample_uniform.resize(TRAMPLE_POINTS)
	_mesh = _tuft_mesh()
	_material.shader = preload("res://shaders/grass.gdshader")
	_material.set_shader_parameter("cards", _card_atlas())
	_material.set_shader_parameter("variants", VARIANTS)
	_material.set_shader_parameter("thin_start", THIN_START)
	_material.set_shader_parameter("thin_end", THIN_END)
	_material.set_shader_parameter("thin_keep", THIN_KEEP)
	_material.set_shader_parameter("thin_fade", THIN_FADE)
	_bake_material.shader = preload("res://shaders/grass_ground_bake.gdshader")


func _exit_tree() -> void:
	for key: Vector2i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[key].task)


## Copia do material do terreno o que decide a cor do chão, para a grama bater com ele. Se
## mudou, a cor dos blocos é desenhada de novo, sem refazer os tufos.
func match_ground(terrain_material: ShaderMaterial) -> void:
	var changed := false
	for name: String in GROUND_UNIFORMS:
		var value: Variant = terrain_material.get_shader_parameter(name)
		if _bake_material.get_shader_parameter(name) != value:
			_bake_material.set_shader_parameter(name, value)
			changed = true
	if not changed:
		return
	for block: Dictionary in _blocks.values():
		if block.has("viewport"):
			for name: String in GROUND_UNIFORMS:
				block.bake.set_shader_parameter(name, _bake_material.get_shader_parameter(name))
			block.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func configure(params: TerrainParams, seed_value: int) -> void:
	_enabled = params.b("grass_on")
	visible = _enabled
	_radius = params.f("grass_radius")
	_material.set_shader_parameter("grass_radius", _radius)
	_material.set_shader_parameter("wind_strength", params.f("wind_strength"))
	_material.set_shader_parameter("wind_speed", params.f("wind_speed"))
	for biome in ["plains", "forest"]:
		_material.set_shader_parameter("base_shade_" + biome,
				params.f("grass_%s_base_shade" % biome))
		_material.set_shader_parameter("tip_brightness_" + biome,
				params.f("grass_%s_tip_brightness" % biome))
	_trample_on = params.b("grass_trample_on")
	_trample_time = params.f("grass_trample_time")
	_material.set_shader_parameter("trample_flatten", params.f("grass_trample_flatten"))
	for block: Dictionary in _blocks.values():
		for name: String in SHARED_UNIFORMS:
			block.material.set_shader_parameter(name, _material.get_shader_parameter(name))
	var settings := {"seed": seed_value}
	for biome in ["plains", "forest"]:
		var each := {}
		for name in ["density", "scale", "variety"]:
			each[name] = params.f("grass_%s_%s" % [biome, name])
		each.clearing = clearing_threshold(params.f("grass_%s_clearings" % biome))
		each.full = each.clearing + params.f("grass_%s_transition" % biome)
		each.size = params.f("grass_%s_clearing_size" % biome)
		settings[biome] = each
	if settings != _settings:
		_settings = settings
		clear()
	if not _enabled:
		clear()


## O rastro anda todo frame: a pisada atual acompanha os pés, e as antigas perdem força até
## a grama ficar de pé de novo. Os blocos prontos também entram a cada frame, assim que a
## thread termina, em vez de todos juntos no frame do `update`.
func _process(delta: float) -> void:
	_collect()
	if _player == null or not _enabled:
		return
	for k in _trail.size():
		_trail[k].w += delta
	while not _trail.is_empty() and _trail.back().w > _trample_time:
		_trail.pop_back()
	var feet := _player.global_position - Vector3.UP * FEET_OFFSET
	if _trample_on and (_trail.is_empty()
			or Vector3(_trail[0].x, _trail[0].y, _trail[0].z).distance_to(feet) > TRAMPLE_SPACING):
		_trail.push_front(Vector4(feet.x, feet.y, feet.z, 0.0))
		if _trail.size() > TRAMPLE_POINTS - 1:
			_trail.pop_back()
	if not _trample_on:
		_trail.clear()
	_trample_uniform.fill(Vector4.ZERO)
	if _trample_on:
		_trample_uniform[0] = Vector4(feet.x, feet.y, feet.z, 1.0)
	var reach := 0.0
	for k in _trail.size():
		var point := _trail[k]
		# A grama se levanta devagar no começo e mais rápido no fim.
		var strength := 1.0 - smoothstep(0.0, _trample_time, point.w)
		_trample_uniform[k + 1] = Vector4(point.x, point.y, point.z, strength)
		reach = maxf(reach, Vector2(point.x - feet.x, point.z - feet.z).length())
	# Só os blocos ao alcance do rastro recebem a pisada; os que saíram dele voltam a zero.
	var feet_2d := Vector2(feet.x, feet.z)
	var touch := reach + 2.0 + BLOCK * 0.71
	for key: Vector2i in _blocks:
		var middle := (Vector2(key) + Vector2.ONE * 0.5) * BLOCK
		var material: ShaderMaterial = _blocks[key].material
		if middle.distance_to(feet_2d) < touch:
			material.set_shader_parameter("trample", _trample_uniform)
			material.set_shader_parameter("trample_reach", reach + 2.0)
			_trampled[key] = true
		elif _trampled.has(key):
			material.set_shader_parameter("trample_reach", 0.0)
			_trampled.erase(key)


func clear() -> void:
	for key: Vector2i in _blocks:
		_blocks[key].node.queue_free()
	_blocks.clear()
	_trampled.clear()


## Chamado poucas vezes por segundo pelo ChunkManager.
func update(manager: ChunkManager, eye: Vector3) -> void:
	if not _enabled:
		return
	var reach := _radius + BLOCK
	var wanted: Dictionary = {}
	var center := Vector2(eye.x, eye.z)
	for bz in range(floori((eye.z - reach) / BLOCK), ceili((eye.z + reach) / BLOCK)):
		for bx in range(floori((eye.x - reach) / BLOCK), ceili((eye.x + reach) / BLOCK)):
			var middle := (Vector2(bx, bz) + Vector2.ONE * 0.5) * BLOCK
			if middle.distance_to(center) < _radius + BLOCK * 0.71:
				wanted[Vector2i(bx, bz)] = middle.distance_squared_to(center)

	for key: Vector2i in _blocks.keys():
		if not wanted.has(key):
			_blocks[key].node.queue_free()
			_blocks.erase(key)
		elif _blocks[key].node.multimesh != null:
			_thin(_blocks[key].node.multimesh, sqrt(wanted[key]))

	var order := wanted.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return wanted[a] < wanted[b])
	var started := 0
	for key: Vector2i in order:
		if started >= MAX_STARTS:
			break
		if _tasks.has(key):
			continue
		var origin := Vector2(key) * BLOCK
		var chunk := manager.chunk_at(origin.x + 0.1, origin.y + 0.1)
		# Só o detalhe completo tem a cor e a normal em cada ponto da grade da grama.
		if chunk == null or chunk.version < 0 or chunk.lod > 0:
			continue
		if _blocks.has(key) and _blocks[key].version == chunk.version \
				and _blocks[key].settings == _settings:
			continue
		var source := chunk.grass_source()
		var settings := _settings
		var task := WorkerThreadPool.add_task(_build.bind(key, source, settings))
		_tasks[key] = {"task": task, "version": chunk.version}
		started += 1


## Parte dos tufos que aparece a esta distância da câmera. Mesma conta no grass.gdshader.
static func _keep(distance: float) -> float:
	return lerpf(1.0, THIN_KEEP, smoothstep(THIN_START, THIN_END, distance))


## Desenha só os tufos que podem aparecer, pelo ponto do bloco mais perto da câmera.
func _thin(multimesh: MultiMesh, distance: float) -> void:
	var nearest := distance - BLOCK * 0.71 - THIN_MARGIN
	var shown := minf(_keep(nearest) * (1.0 + THIN_FADE), 1.0)
	multimesh.visible_instance_count = ceili(multimesh.instance_count * shown)


func _collect() -> void:
	_done_mutex.lock()
	var finished := _done
	_done = []
	_done_mutex.unlock()
	for result: Dictionary in finished:
		var key: Vector2i = result.key
		WorkerThreadPool.wait_for_task_completion(_tasks[key].task)
		var version: int = _tasks[key].version
		_tasks.erase(key)
		# Configuração mudou enquanto a thread trabalhava: o bloco é refeito na próxima vez.
		if result.settings != _settings or not _enabled:
			continue
		if _blocks.has(key):
			_blocks[key].node.queue_free()
			_trampled.erase(key)
		var node := MultiMeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material: ShaderMaterial = _material.duplicate()
		material.set_shader_parameter("trample_reach", 0.0)
		node.material_override = material
		var block := {"node": node, "material": material, "version": version,
				"settings": result.settings}
		var buffer: PackedFloat32Array = result.buffer
		if not buffer.is_empty():
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = true
			multimesh.mesh = _mesh
			multimesh.instance_count = buffer.size() / 16
			multimesh.buffer = buffer
			node.multimesh = multimesh
			material.set_shader_parameter("tuft_count", multimesh.instance_count)
			_bake(block, result.roots, result.grounds)
		add_child(node)
		_blocks[key] = block


## Desenha a cor do chão de cada tufo do bloco, um pixel por tufo, uma vez só. A viewport fica
## no bloco: o material da grama lê a imagem dela.
func _bake(block: Dictionary, roots: PackedFloat32Array, grounds: PackedFloat32Array) -> void:
	var rows := ceili(roots.size() / 4.0 / BAKE_WIDTH)
	roots.resize(BAKE_WIDTH * rows * 4)
	grounds.resize(BAKE_WIDTH * rows * 4)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BAKE_WIDTH, rows)
	viewport.disable_3d = true
	viewport.transparent_bg = true
	# Cor em ponto flutuante e linear, sem a conversão para sRGB da tela.
	viewport.use_hdr_2d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var bake: ShaderMaterial = _bake_material.duplicate()
	bake.set_shader_parameter("roots", ImageTexture.create_from_image(Image.create_from_data(
			BAKE_WIDTH, rows, false, Image.FORMAT_RGBAF, roots.to_byte_array())))
	bake.set_shader_parameter("grounds", ImageTexture.create_from_image(Image.create_from_data(
			BAKE_WIDTH, rows, false, Image.FORMAT_RGBAF, grounds.to_byte_array())))
	var rect := ColorRect.new()
	rect.size = Vector2(viewport.size)
	rect.material = bake
	viewport.add_child(rect)
	block.node.add_child(viewport)
	block.material.set_shader_parameter("ground_colors", viewport.get_texture())
	block.viewport = viewport
	block.bake = bake


## Verdadeiro se o ponto (no chunk) cai num círculo sem grama de um depósito.
static func _in_hole(holes: PackedFloat32Array, x: float, z: float) -> bool:
	for k in holes.size() / 3:
		var dx := x - holes[k * 3]
		var dz := z - holes[k * 3 + 1]
		if dx * dx + dz * dz < holes[k * 3 + 2] * holes[k * 3 + 2]:
			return true
	return false


## Roda numa thread. Usa só cópias dos dados do chunk, nada da cena.
func _build(key: Vector2i, source: Dictionary, settings: Dictionary) -> void:
	var buffer := PackedFloat32Array()
	# Entrada do grass_ground_bake.gdshader, um texel por tufo.
	var roots := PackedFloat32Array()
	var grounds := PackedFloat32Array()
	var seed_value: int = settings.seed
	var plains: Dictionary = settings.plains
	var woods: Dictionary = settings.forest
	# A grade usa a densidade maior; o bioma de menos grama descarta parte dos pontos.
	var top_density := maxf(maxf(plains.density, woods.density), 0.1)
	var cell := 1.0 / sqrt(top_density)
	var chunk_origin: Vector3 = source.origin
	var res: int = source.res
	var step: float = source.step
	var ground: PackedFloat32Array = source.ground
	var colors: PackedColorArray = source.colors
	var normals: PackedVector3Array = source.normals
	var weights: PackedFloat32Array = source.weights
	var forests: PackedVector2Array = source.forest
	var holes: PackedFloat32Array = source.holes
	var row := res + 1
	var x0 := key.x * BLOCK
	var z0 := key.y * BLOCK
	for spot: Vector2i in _shuffled_cells(key, cell, seed_value):
		var cx := spot.x
		var cz := spot.y
		var px := (cx + _rand(cx, cz, seed_value + 61)) * cell
		var pz := (cz + _rand(cx, cz, seed_value + 62)) * cell
		if px < x0 or px >= x0 + BLOCK or pz < z0 or pz >= z0 + BLOCK:
			continue
		if _in_hole(holes, px - chunk_origin.x, pz - chunk_origin.z):
			continue
		var fx := clampf((px - chunk_origin.x) / step, 0.0, res - 0.001)
		var fz := clampf((pz - chunk_origin.z) / step, 0.0, res - 0.001)
		var i := int(fx)
		var j := int(fz)
		fx -= i
		fz -= j
		var a := j * row + i
		var b := a + 1
		var c := a + row
		var d := c + 1
		var biome := _mix(weights[a], weights[b], weights[c], weights[d], fx, fz)
		if biome <= 0.01:
			continue
		var forest := _mix(forests[a].x, forests[b].x, forests[c].x, forests[d].x, fx, fz)
		var valley := _mix(forests[a].y, forests[b].y, forests[c].y, forests[d].y, fx, fz)
		var density := lerpf(plains.density, woods.density, forest) / top_density
		var p := Vector2(px, pz)
		var noise := _clearing_noise(p, plains.size)
		if woods.size != plains.size and forest > 0.0:
			noise = lerpf(noise, _clearing_noise(p, woods.size), forest)
		var amount := smoothstep(lerpf(plains.clearing, woods.clearing, forest),
				lerpf(plains.full, woods.full, forest), noise)
		if _rand(cx, cz, seed_value + 63) >= amount * minf(biome, 1.0) * density:
			continue
		var y := _mix(ground[a], ground[b], ground[c], ground[d], fx, fz)
		var normal := (normals[a].lerp(normals[b], fx)).lerp(
				normals[c].lerp(normals[d], fx), fz).normalized()
		var color := (colors[a].lerp(colors[b], fx)).lerp(colors[c].lerp(colors[d], fx), fz)

		var lean := Vector3(_rand(cx, cz, seed_value + 64) - 0.5, 0.0,
				_rand(cx, cz, seed_value + 65) - 0.5) * TUFT_TILT * 2.0
		var up := (Vector3.UP.lerp(normal, GROUND_FOLLOW) + lean).normalized()
		# Perto das clareiras os tufos ficam menores: a grama afina em vez de acabar.
		# A variação sorteia para mais ou para menos em volta do tamanho do bioma.
		var variety := lerpf(plains.variety, woods.variety, forest)
		var s := lerpf(plains.scale, woods.scale, forest) * lerpf(0.5, 1.0, amount) \
				* (1.0 + (_rand(cx, cz, seed_value + 66) * 2.0 - 1.0) * variety)
		var basis := Basis(Quaternion(Vector3.UP, up)) \
				* Basis(Vector3.UP, _rand(cx, cz, seed_value + 67) * TAU)
		basis = basis.scaled(Vector3.ONE * s)
		var variant := float(mini(int(_rand(cx, cz, seed_value + 68) * VARIANTS), VARIANTS - 1))
		buffer.append_array(PackedFloat32Array([
			basis.x.x, basis.y.x, basis.z.x, px,
			basis.x.y, basis.y.y, basis.z.y, y - 0.03,
			basis.x.z, basis.y.z, basis.z.z, pz,
			# Desenho na parte inteira, floresta na fracionária (grass.gdshader).
			normal.x, normal.y, normal.z,
			variant + clampf(forest, 0.0, 1.0) * 0.99,
		]))
		roots.append_array(PackedFloat32Array([px, y - 0.03, pz, 1.0 - normal.y]))
		# Vale e marca de rio na parte inteira, floresta na fracionária
		# (grass_ground_bake.gdshader).
		grounds.append_array(PackedFloat32Array([color.r, color.g, color.b,
				(1.0 if valley > 0.5 else 0.0) + (2.0 if color.a >= 0.5 else 0.0)
				+ clampf(forest, 0.0, 1.0) * 0.99]))
	_done_mutex.lock()
	_done.append({"key": key, "buffer": buffer, "roots": roots, "grounds": grounds,
			"settings": settings})
	_done_mutex.unlock()


## As células da grade do bloco em ordem sorteada, sempre a mesma para a mesma seed.
static func _shuffled_cells(key: Vector2i, cell: float, seed_value: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var x0 := key.x * BLOCK
	var z0 := key.y * BLOCK
	for cz in range(floori(z0 / cell), ceili((z0 + BLOCK) / cell)):
		for cx in range(floori(x0 / cell), ceili((x0 + BLOCK) / cell)):
			cells.append(Vector2i(cx, cz))
	var random := RandomNumberGenerator.new()
	random.seed = WorldGen.hash_int(key.x, key.y, seed_value + 69)
	for k in range(cells.size() - 1, 0, -1):
		var other := random.randi_range(0, k)
		var swap := cells[k]
		cells[k] = cells[other]
		cells[other] = swap
	return cells


static func _mix(a: float, b: float, c: float, d: float, fx: float, fz: float) -> float:
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)


static func _rand(x: int, z: int, salt: int) -> float:
	return float(WorldGen.hash_int(x, z, salt)) / 2147483647.0


## Cópia de terrain_hash, terrain_noise e terrain_large do terrain_color.gdshaderinc.
static func _hash(p: Vector2) -> float:
	var p3 := Vector3(p.x, p.y, p.x) * 0.1031
	p3 -= p3.floor()
	p3 += Vector3.ONE * p3.dot(Vector3(p3.y, p3.z, p3.x) + Vector3.ONE * 33.33)
	var v := (p3.x + p3.y) * p3.z
	return v - floorf(v)


static func _noise(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	var u := f * f * (Vector2.ONE * 3.0 - 2.0 * f)
	return lerpf(lerpf(_hash(i), _hash(i + Vector2(1, 0)), u.x),
			lerpf(_hash(i + Vector2(0, 1)), _hash(i + Vector2(1, 1)), u.x), u.y)


static func _large(p: Vector2) -> float:
	return _noise(p * 0.018) * 0.65 + _noise(p * 0.07) * 0.35


## Cópia de terrain_clearing_noise: o ruído grande no tamanho pedido, e um detalhe pequeno
## que quebra a borda redonda das clareiras.
static func _clearing_noise(p: Vector2, size: float) -> float:
	return _large(p / maxf(size, 0.05)) + (_noise(p * 0.4) - 0.5) * 0.25


## Valor do ruído das clareiras abaixo do qual fica a fração `amount` do chão. Medido em
## amostras do próprio ruído, que não é uniforme: se junta perto de 0,5.
const CLEARING_QUANTILES: Array[float] = [-0.01, 0.226, 0.28, 0.351, 0.405, 0.453, 0.498,
		0.543, 0.592, 0.647, 0.718, 0.775]


static func clearing_threshold(amount: float) -> float:
	if amount <= 0.0:
		return -0.2
	# Pontos em 0, 0.05, 0.1, 0.2 ... 0.9, 0.95.
	var stops: Array[float] = [0.0, 0.05, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 0.95]
	for k in range(1, stops.size()):
		if amount <= stops[k]:
			var t := (amount - stops[k - 1]) / (stops[k] - stops[k - 1])
			return lerpf(CLEARING_QUANTILES[k - 1], CLEARING_QUANTILES[k], t)
	return CLEARING_QUANTILES.back()


## Três cartões em leque, a 60° um do outro, de pé e com a base na origem. A ponta de cada
## um abre um pouco para fora, então o tufo parece cheio de cima, e não um X. UV de 0 a 1 em
## cada cartão; o shader escolhe o desenho do atlas. A normal aponta para cima, como o chão.
static func _tuft_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var half := TUFT_WIDTH * 0.5
	for card in 3:
		var side := Vector3.RIGHT.rotated(Vector3.UP, card * TAU / 6.0)
		var out := side.cross(Vector3.UP) * (TUFT_OPEN if card % 2 == 0 else -TUFT_OPEN)
		var top := (Vector3.UP + out).normalized() * TUFT_HEIGHT
		var first := vertices.size()
		vertices.append_array(PackedVector3Array([
			-side * half, side * half, side * half + top, -side * half + top,
		]))
		uvs.append_array(PackedVector2Array([
			Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0),
		]))
		for k in 4:
			normals.append(Vector3.UP)
		indices.append_array(PackedInt32Array([
			first, first + 2, first + 1, first, first + 3, first + 2,
		]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Desenhos dos tufos lado a lado, brancos com alpha: folhas como pinceladas que afinam até a
## ponta, com uma curva leve. Fazem o papel dos cartões recortados do Blender (4.A) até eles
## existirem.
static func _card_atlas() -> ImageTexture:
	var image := Image.create(CARD_SIZE * VARIANTS, CARD_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for variant in VARIANTS:
		var left := variant * CARD_SIZE
		for blade in random.randi_range(7, 11):
			var base := Vector2(left + CARD_SIZE * random.randf_range(0.28, 0.72), CARD_SIZE - 1)
			var height := CARD_SIZE * random.randf_range(0.5, 0.97)
			var lean := random.randf_range(-0.45, 0.45)
			var curl := random.randf_range(-0.25, 0.25)
			var width := random.randf_range(9.0, 16.0)
			for k in 48:
				var t := k / 47.0
				var spot := base + Vector2(sin(lean + curl * t) * height * t, -height * t)
				_stamp(image, spot, width * 0.5 * pow(1.0 - t, 0.8) + 0.6,
						left, left + CARD_SIZE)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _stamp(image: Image, at: Vector2, radius: float, from_x: int, to_x: int) -> void:
	var r := ceili(radius)
	for dy in range(-r, r + 1):
		var span := sqrt(maxf(radius * radius - dy * dy, 0.0))
		var x_start := maxi(int(at.x - span), from_x)
		var x_end := mini(int(at.x + span), to_x - 1)
		var y := int(at.y) + dy
		if y < 0 or y >= CARD_SIZE or x_end < x_start:
			continue
		image.fill_rect(Rect2i(x_start, y, x_end - x_start + 1, 1), Color.WHITE)
