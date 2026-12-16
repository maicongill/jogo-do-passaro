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
##
## Flores do campo nascem no lugar de alguns tufos, em manchas de uma espécie só, com outras
## espalhadas no meio. Herdam do tufo tudo o que decide onde há grama (bioma, clareiras,
## depósitos, chão cavado) e a cor do chão, que entra na mesma imagem depois dos tufos. Ficam
## num MultiMesh à parte (shaders/flower.gdshader), sem o raleio de longe e sem a pisada: o
## jogador não amassa as flores.
##
## Algumas flores ganham uma borboleta que voa em volta delas (Butterflies), num terceiro
## MultiMesh do bloco.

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
## Espécies, na ordem do atlas e do HEAD_HEIGHT do flower.gdshader.
const FLOWER_KINDS := ["malva", "tremoço", "papoula", "margarida", "centáurea", "dedaleira",
		"genciana"]
## Nome de cada espécie nos parâmetros "flower_<bioma>_amount_<nome>" do painel (TerrainParams),
## na mesma ordem: o peso dela no sorteio daquele bioma.
const FLOWER_IDS := ["malva", "tremoco", "papoula", "margarida", "centaurea", "dedaleira",
		"genciana"]
## Cartão de uma flor na escala 1, em metros: dois de pé, cruzados, e um deitado com a flor
## vista de cima.
const FLOWER_WIDTH := 0.45
const FLOWER_HEIGHT := 0.9
const FLOWER_HEAD := 0.3
## Pixels de cada desenho de lado (FLOWER_CELL x 2 FLOWER_CELL) e de cima (FLOWER_CELL x
## FLOWER_CELL) no atlas.
const FLOWER_CELL := 256
## Parte das flores que não segue a espécie da mancha.
const FLOWER_MIX := 0.2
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
## Modelo dos materiais das flores dos blocos.
var _flower_material := ShaderMaterial.new()
var _flower_mesh: ArrayMesh
## Um material só para as borboletas de todos os blocos: elas não leem nada do bloco.
var _butterfly_material: ShaderMaterial
var _butterfly_mesh: ArrayMesh
## Até onde o voo das borboletas vai do ponto, para a caixa de visibilidade de cada bloco.
var _butterfly_reach := 3.0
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
	_flower_mesh = _flower_card_mesh()
	_flower_material.shader = preload("res://shaders/flower.gdshader")
	_flower_material.set_shader_parameter("flowers", _flower_atlas())
	_flower_material.set_shader_parameter("flower_height", FLOWER_HEIGHT)
	_flower_material.set_shader_parameter("side_rows", 2.0 / 3.0)
	_butterfly_material = Butterflies.make_material()
	_butterfly_mesh = Butterflies.make_mesh()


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
	for name: String in SHARED_UNIFORMS:
		_flower_material.set_shader_parameter(name, _material.get_shader_parameter(name))
	for block: Dictionary in _blocks.values():
		for material: ShaderMaterial in block.materials:
			for name: String in SHARED_UNIFORMS:
				material.set_shader_parameter(name, _material.get_shader_parameter(name))
	var settings := {"seed": seed_value}
	for biome in ["plains", "forest"]:
		var each := {}
		for name in ["density", "scale", "variety"]:
			each[name] = params.f("grass_%s_%s" % [biome, name])
		each.clearing = clearing_threshold(params.f("grass_%s_clearings" % biome))
		each.full = each.clearing + params.f("grass_%s_transition" % biome)
		each.size = params.f("grass_%s_clearing_size" % biome)
		each.flowers = params.f("flower_%s_density" % biome) if params.b("flowers_on") else 0.0
		# Pesos das espécies somados, de 0 a 1: a espécie k sai quando o sorteio fica abaixo
		# do k-ésimo valor. Com todos em zero o bioma não tem flor.
		var total := 0.0
		for id: String in FLOWER_IDS:
			total += params.f("flower_%s_amount_%s" % [biome, id])
		var odds: Array[float] = []
		var sum := 0.0
		for id: String in FLOWER_IDS:
			sum += params.f("flower_%s_amount_%s" % [biome, id])
			odds.append(sum / total if total > 0.0 else 0.0)
		each.odds = odds
		if total <= 0.0:
			each.flowers = 0.0
		settings[biome] = each
	settings.flower_patches = params.f("flower_patches")
	settings.flower_patch_size = params.f("flower_patch_size")
	settings.flower_scale = params.f("flower_scale")
	# Chance de cada flor ganhar uma borboleta, e o tamanho delas.
	settings.butterflies = params.f("butterfly_per_100") / 100.0 \
			if params.b("butterflies_on") else 0.0
	settings.butterfly_size = params.f("butterfly_size")
	Butterflies.configure(_butterfly_material, params)
	_butterfly_material.set_shader_parameter("grass_radius", _radius)
	_butterfly_reach = params.f("butterfly_radius") + params.f("butterfly_height") * 1.6 + 0.3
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
		if _blocks.has(key) and _blocks[key].version == chunk.grass_version() \
				and _blocks[key].settings == _settings:
			continue
		var source := chunk.grass_source()
		var settings := _settings
		var task := WorkerThreadPool.add_task(_build.bind(key, source, settings))
		_tasks[key] = {"task": task, "version": chunk.grass_version()}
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
		var block := {"node": node, "material": material, "materials": [material],
				"version": version, "settings": result.settings}
		var buffer: PackedFloat32Array = result.buffer
		if not buffer.is_empty():
			node.multimesh = _multimesh(_mesh, buffer)
			material.set_shader_parameter("tuft_count", node.multimesh.instance_count)
		var flowers: PackedFloat32Array = result.flowers
		if not flowers.is_empty():
			var flower_node := MultiMeshInstance3D.new()
			flower_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var flower_material: ShaderMaterial = _flower_material.duplicate()
			# A cor do chão das flores vem depois da dos tufos, na mesma imagem.
			flower_material.set_shader_parameter("bake_offset", buffer.size() / 16)
			flower_node.material_override = flower_material
			flower_node.multimesh = _multimesh(_flower_mesh, flowers)
			node.add_child(flower_node)
			block.materials.append(flower_material)
		var butterflies: PackedFloat32Array = result.butterflies
		if not butterflies.is_empty():
			node.add_child(Butterflies.make_node(butterflies, _butterfly_mesh,
					_butterfly_material, _butterfly_reach))
		if not result.roots.is_empty():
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
	for material: ShaderMaterial in block.materials:
		material.set_shader_parameter("ground_colors", viewport.get_texture())
	block.viewport = viewport
	block.bake = bake


static func _multimesh(mesh: Mesh, buffer: PackedFloat32Array) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = buffer.size() / 16
	multimesh.buffer = buffer
	return multimesh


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
	# Flores: instâncias e a cor do chão de cada uma, que vai depois da dos tufos.
	var flowers := PackedFloat32Array()
	var flower_roots := PackedFloat32Array()
	var butterflies := PackedFloat32Array()
	var flower_grounds := PackedFloat32Array()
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
	# Onde o jogador mexeu no chão (TerrainSculpt): uma célula por CUT_STEP metros.
	var cut: PackedByteArray = source.cut
	var cut_side := roundi(res * step / TerrainSculpt.CUT_STEP)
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
		if not cut.is_empty():
			var ux := clampi(int((px - chunk_origin.x) / TerrainSculpt.CUT_STEP), 0, cut_side - 1)
			var uz := clampi(int((pz - chunk_origin.z) / TerrainSculpt.CUT_STEP), 0, cut_side - 1)
			if cut[uz * cut_side + ux] != 0:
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
		var local_density := lerpf(plains.density, woods.density, forest)
		var density := local_density / top_density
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
		var root := PackedFloat32Array([px, y - 0.03, pz, 1.0 - normal.y])
		# Vale e marca de rio na parte inteira, floresta na fracionária
		# (grass_ground_bake.gdshader).
		var under := PackedFloat32Array([color.r, color.g, color.b,
				(1.0 if valley > 0.5 else 0.0) + (2.0 if color.a >= 0.5 else 0.0)
				+ clampf(forest, 0.0, 1.0) * 0.99])
		roots.append_array(root)
		grounds.append_array(under)

		# Parte dos tufos ganha uma flor: a conta dá `flowers` flores por m² no meio da
		# mancha, e menos onde a grama rareia perto das clareiras.
		var flower_density := lerpf(plains.flowers, woods.flowers, forest)
		if flower_density <= 0.0:
			continue
		var patch := _flower_patch(p, settings)
		if _rand(cx, cz, seed_value + 70) >= patch * flower_density / maxf(local_density, 0.1):
			continue
		# A espécie da mancha, ou uma sorteada no meio dela; as duas seguem as quantidades.
		var pick := _flower_patch_pick(p, settings)
		if _rand(cx, cz, seed_value + 71) < FLOWER_MIX:
			pick = _rand(cx, cz, seed_value + 72)
		var kind := _flower_kind(pick, _flower_odds(plains, woods, forest))
		var flower_up := (Vector3.UP.lerp(normal, GROUND_FOLLOW) + lean * 0.25).normalized()
		var size: float = settings.flower_scale * lerpf(0.8, 1.2, _rand(cx, cz, seed_value + 73))
		var turn := Basis(Quaternion(Vector3.UP, flower_up)) \
				* Basis(Vector3.UP, _rand(cx, cz, seed_value + 74) * TAU)
		turn = turn.scaled(Vector3.ONE * size)
		flowers.append_array(PackedFloat32Array([
			turn.x.x, turn.y.x, turn.z.x, px,
			turn.x.y, turn.y.y, turn.z.y, y - 0.03,
			turn.x.z, turn.y.z, turn.z.z, pz,
			normal.x, normal.y, normal.z,
			kind + clampf(forest, 0.0, 1.0) * 0.99,
		]))
		flower_roots.append_array(root)
		flower_grounds.append_array(under)
		if _rand(cx, cz, seed_value + 75) < settings.butterflies:
			Butterflies.append(butterflies, Vector3(px, y, pz),
					settings.butterfly_size * lerpf(0.85, 1.2, _rand(cx, cz, seed_value + 76)),
					_rand(cx, cz, seed_value + 77),
					mini(int(_rand(cx, cz, seed_value + 78) * Butterflies.VARIANTS.size()),
							Butterflies.VARIANTS.size() - 1))
	roots.append_array(flower_roots)
	grounds.append_array(flower_grounds)
	_done_mutex.lock()
	_done.append({"key": key, "buffer": buffer, "flowers": flowers,
			"butterflies": butterflies, "roots": roots,
			"grounds": grounds, "settings": settings})
	_done_mutex.unlock()


## Quanto o ponto está dentro de uma mancha de flores, de 0 a 1. Mesmo ruído das clareiras,
## deslocado para as manchas não seguirem as clareiras, e com a mesma régua: `flower_patches`
## é a parte do chão coberta.
static func _flower_patch(p: Vector2, settings: Dictionary) -> float:
	var noise := _clearing_noise(p + Vector2(5021.0, -3117.0), settings.flower_patch_size)
	var edge := clearing_threshold(1.0 - settings.flower_patches)
	return smoothstep(edge, edge + 0.06, noise)


## Sorteio da espécie da mancha, de 0 a 1 e igual em toda ela: outro ruído das clareiras,
## levado para uma régua uniforme, para as quantidades do painel valerem na área do mundo.
static func _flower_patch_pick(p: Vector2, settings: Dictionary) -> float:
	return _clearing_fraction(_clearing_noise(p + Vector2(-2203.0, 4409.0),
			settings.flower_patch_size))


## Pesos somados das espécies num chão que é `forest` floresta: a mistura dos dois biomas, cada
## um na proporção das flores que ele põe ali.
static func _flower_odds(plains: Dictionary, woods: Dictionary, forest: float) -> Array[float]:
	var from_plains: float = (1.0 - forest) * plains.flowers
	var from_woods: float = forest * woods.flowers
	var share := from_woods / (from_plains + from_woods)
	var odds: Array[float] = []
	for k in FLOWER_IDS.size():
		odds.append(lerpf(plains.odds[k], woods.odds[k], share))
	return odds


## Espécie do sorteio `pick` (0 a 1) pelos pesos somados em `odds`.
static func _flower_kind(pick: float, odds: Array) -> int:
	for k in odds.size():
		if pick < odds[k]:
			return k
	# Sorteio em 1 ou arredondamento: a última espécie que tem peso.
	for k in range(odds.size() - 1, -1, -1):
		if k == 0 or odds[k] > odds[k - 1]:
			return k
	return 0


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


## O contrário de clearing_threshold: a parte do chão que fica abaixo do valor `noise`.
static func _clearing_fraction(noise: float) -> float:
	var stops: Array[float] = [0.0, 0.05, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 0.95]
	if noise <= CLEARING_QUANTILES[0]:
		return 0.0
	for k in range(1, stops.size()):
		if noise <= CLEARING_QUANTILES[k]:
			var t := (noise - CLEARING_QUANTILES[k - 1]) \
					/ (CLEARING_QUANTILES[k] - CLEARING_QUANTILES[k - 1])
			return lerpf(stops[k - 1], stops[k], t)
	# Acima da última medida, os 5% que sobram até o maior valor que o ruído alcança.
	return minf(lerpf(0.95, 1.0, (noise - CLEARING_QUANTILES.back()) / 0.15), 0.9999)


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


## Dois cartões de pé, cruzados em 90°, e um deitado no meio, como os impostores da
## referência. Os de pé usam os dois terços de cima do atlas (UV.y de 0 a 2/3) e o deitado, o
## terço de baixo. O deitado tem UV2.x = 1: o flower.gdshader sobe ele até a altura da flor de
## cada espécie. UV2.y é o número do cartão, para o shader saber para onde cada um está virado.
static func _flower_card_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := FLOWER_WIDTH * 0.5
	var top := Vector3.UP * FLOWER_HEIGHT
	for card in 2:
		var side := Vector3.RIGHT.rotated(Vector3.UP, card * PI * 0.5) * half
		vertices.append_array(PackedVector3Array([-side, side, side + top, -side + top]))
		uvs.append_array(PackedVector2Array([
			Vector2(0, 2.0 / 3.0), Vector2(1, 2.0 / 3.0), Vector2(1, 0), Vector2(0, 0),
		]))
	var head := FLOWER_HEAD * 0.5
	var y := FLOWER_HEIGHT * 0.8
	vertices.append_array(PackedVector3Array([
		Vector3(-head, y, head), Vector3(head, y, head), Vector3(head, y, -head),
		Vector3(-head, y, -head),
	]))
	uvs.append_array(PackedVector2Array([
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 2.0 / 3.0), Vector2(0, 2.0 / 3.0),
	]))
	var marks := PackedVector2Array()
	for k in vertices.size():
		marks.append(Vector2(1.0 if k >= 8 else 0.0, floorf(k / 4.0)))
	for card in 3:
		var first := card * 4
		indices.append_array(PackedInt32Array([
			first, first + 2, first + 1, first, first + 3, first + 2,
		]))
	var normals := PackedVector3Array()
	for k in vertices.size():
		normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = marks
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Desenhos das flores, uma coluna por espécie: de lado em cima (FLOWER_CELL x 2 FLOWER_CELL)
## e vista de cima embaixo. As coordenadas dos desenhos estão numa grade de 128 por coluna, e
## DRAW_SCALE leva para os pixels do atlas.
## Duas tintas: pétalas e miolos com cor própria, em degradê da base até a ponta, borda mais
## escura e nervuras; caule e folhas só no canal verde, com vermelho e azul em zero. O verde
## diz a luz da folha (borda escura, nervura clara), e o flower.gdshader troca pela cor da
## grama do chão com essa luz por cima.
static func _flower_atlas() -> ImageTexture:
	var image := Image.create(FLOWER_CELL * FLOWER_KINDS.size(), FLOWER_CELL * 3, false,
			Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for k in FLOWER_KINDS.size():
		var side := Rect2i(k * FLOWER_CELL, 0, FLOWER_CELL, FLOWER_CELL * 2)
		var top := Rect2i(k * FLOWER_CELL, FLOWER_CELL * 2, FLOWER_CELL, FLOWER_CELL)
		_draw_flower(image, FLOWER_KINDS[k], side, top)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Luz das folhas no canal verde (flower.gdshader): escuro na borda, médio, claro na nervura.
const LEAF_DARK := Color(0, 0.05, 0)
const LEAF := Color(0, 0.14, 0)
const LEAF_LIGHT := Color(0, 0.24, 0)
const DRAW_SCALE := FLOWER_CELL / 128.0


static func _draw_flower(image: Image, kind: String, side: Rect2i, top: Rect2i) -> void:
	# Na grade de 128: o pé do caule fica em o + (64, 255) e o centro da vista de cima em c.
	var o := Vector2(side.position) / DRAW_SCALE
	var c := Vector2(top.position) / DRAW_SCALE + Vector2(64, 64)
	match kind:
		"malva":
			for leaf: Vector3 in [Vector3(-26, -14, 19), Vector3(26, -22, 18), Vector3(-6, -36, 15),
					Vector3(-20, -54, 12), Vector3(18, -60, 11)]:
				_round_leaf(image, o + Vector2(64 + leaf.x, 255 + leaf.y), leaf.z, side)
			_stem(image, o + Vector2(64, 255), o + Vector2(64, 20), 2, 3.0, side)
			for i in 4:
				var bud := o + Vector2(64 + (i % 2 * 2 - 1) * 2, 18 + i * 6)
				_shaded_disc(image, bud, 4.0 - i * 0.4, LEAF_DARK, LEAF_LIGHT, side, Vector2(-1, -1))
			# Botões que já mostram a cor, entre os verdes e as flores abertas.
			for bud in [Vector2(58, 44), Vector2(70, 50)]:
				_shaded_disc(image, o + bud, 5, Color(0.62, 0.12, 0.25), Color(0.95, 0.5, 0.6),
						side, Vector2(-1, -2))
			for i in 9:
				var t := i / 8.0
				var at := o + Vector2(64 + (i % 2 * 2 - 1) * lerpf(11, 5, t), 172 - 116 * t)
				_rose(image, at, lerpf(15, 7, t), i * 0.7, side)
			for i in 5:
				_rose(image, c + Vector2.from_angle(i * TAU / 5) * 12, 8, i, top)
			_shaded_disc(image, c, 4, LEAF_DARK, LEAF_LIGHT, top, Vector2(-1, -1))
		"tremoço":
			for base: Vector3 in [Vector3(64, 208, 38), Vector3(64, 174, 26)]:
				for i in 9:
					var angle := deg_to_rad(lerpf(-165, -15, i / 8.0))
					var from := o + Vector2(base.x, base.y)
					_leaf(image, from, from + Vector2.from_angle(angle) * base.z, 4.5, side)
			_stem(image, o + Vector2(64, 255), o + Vector2(64, 22), 1, 3.0, side)
			# Cacho: as flores de baixo abrem primeiro e são mais escuras; em cima, botões.
			for i in 26:
				var t := i / 25.0
				var at := o + Vector2(64 + sin(i * 2.4) * lerpf(9, 3, t), 152 - 126 * t)
				var r := lerpf(8, 3, t)
				if t > 0.84:
					_shaded_disc(image, at, r, LEAF_DARK, LEAF_LIGHT, side, Vector2(-1, -1))
					continue
				_pea(image, at, r, t, side)
			for i in 10:
				_pea(image, c + Vector2.from_angle(i * TAU / 10) * 9, 4, 0.3, top)
			for i in 6:
				_pea(image, c + Vector2.from_angle(i * TAU / 6 + 0.4) * 4.5, 3, 0.7, top)
			_shaded_disc(image, c, 2.5, LEAF_DARK, LEAF_LIGHT, top, Vector2.ZERO)
		"papoula":
			_serrated_leaf(image, o + Vector2(64, 208), o + Vector2(26, 168), 8, side)
			_serrated_leaf(image, o + Vector2(64, 184), o + Vector2(104, 150), 7, side)
			_stem(image, o + Vector2(64, 255), o + Vector2(60, 56), 6, 2.5, side)
			# Cálice em taça: pétalas de trás, mais escuras, e as da frente, que abrem para
			# fora com a ponta clara e a dobra marcada.
			var cup := o + Vector2(60, 58)
			for tip in [Vector2(34, 32), Vector2(86, 32)]:
				_petal_shaded(image, cup, o + tip, 15, Color(0.5, 0.05, 0.04),
						Color(0.6, 0.07, 0.05), Color(0.86, 0.2, 0.12), side)
			for tip in [Vector2(44, 24), Vector2(76, 24), Vector2(60, 20)]:
				_petal_shaded(image, cup, o + tip, 13, Color(0.6, 0.07, 0.05),
						Color(0.72, 0.1, 0.07), Color(1.0, 0.45, 0.3), side)
				_vein(image, cup + Vector2(0, -4), o + tip, Color(0.68, 0.1, 0.07), side)
			for i in 4:
				var tip := c + Vector2.from_angle(i * TAU / 4 + 0.4) * 34
				_petal_shaded(image, c, tip, 24, Color(0.55, 0.06, 0.05),
						Color(0.7, 0.08, 0.06), Color(1.0, 0.42, 0.28), top)
			for i in 4:
				var angle := i * TAU / 4 + 0.4
				var tip := c + Vector2.from_angle(angle) * 34
				for v in [-0.35, 0.0, 0.35]:
					_vein(image, c, c + Vector2.from_angle(angle + v) * 30,
							Color(0.78, 0.15, 0.1), top)
				# Mancha escura na base de cada pétala, típica da papoula.
				_shaded_disc(image, c + (tip - c) * 0.36, 3.5, Color(0.2, 0.04, 0.06),
						Color(0.3, 0.06, 0.08), top, Vector2.ZERO)
			for i in 16:
				_blot(image, c + Vector2.from_angle(i * TAU / 16) * 9, 1.6,
						Color(0.22, 0.08, 0.22), top)
			_shaded_disc(image, c, 6, Color(0.35, 0.42, 0.25), Color(0.6, 0.68, 0.45), top,
					Vector2(-1, -1))
			for i in 7:
				_stroke(image, c, c + Vector2.from_angle(i * TAU / 7) * 5.5, 0.7, 0.5,
						Color(0.3, 0.12, 0.32), top)
		"margarida":
			for angle in [-152, -128, -54, -28]:
				var from := o + Vector2(64, 252)
				_leaf(image, from, from + Vector2.from_angle(deg_to_rad(angle)) * 30, 6, side)
			_leaf(image, o + Vector2(64, 162), o + Vector2(86, 142), 4, side)
			_stem(image, o + Vector2(64, 255), o + Vector2(64, 92), 4, 2.5, side)
			var head := o + Vector2(64, 88)
			# Pétalas de trás, o miolo e as da frente, achatadas como um disco visto de lado.
			for front in [false, true]:
				if front:
					_shaded_disc(image, head + Vector2(0, -3), 9, Color(0.78, 0.48, 0.06),
							Color(1.0, 0.86, 0.3), side, Vector2(-1, -3))
					for i in 7:
						_blot(image, head + Vector2(-6 + i * 2, -3 + (i % 2) * 2), 0.8,
								Color(0.75, 0.45, 0.06), side)
				for i in 14:
					var angle := i * TAU / 14 + 0.13
					if (sin(angle) > 0.0) != front:
						continue
					var tip := head + Vector2(cos(angle) * 31, sin(angle) * 7 + 2)
					if front:
						_petal_shaded(image, head, tip, 4.5, Color(0.7, 0.72, 0.7),
								Color(0.86, 0.87, 0.82), Color(1.0, 1.0, 0.97), side)
					else:
						_petal_shaded(image, head, tip, 4.5, Color(0.6, 0.62, 0.62),
								Color(0.72, 0.74, 0.72), Color(0.86, 0.87, 0.85), side)
			for i in 22:
				var tip := c + Vector2.from_angle(i * TAU / 22 + (i % 2) * 0.06) \
						* (44 if i % 2 == 0 else 40)
				_petal_shaded(image, c, tip, 6, Color(0.72, 0.74, 0.72),
						Color(0.84, 0.85, 0.8), Color(1.0, 1.0, 0.97), top)
				_vein(image, c + (tip - c) * 0.35, tip, Color(0.84, 0.85, 0.82), top)
			_shaded_disc(image, c, 14, Color(0.8, 0.5, 0.06), Color(1.0, 0.9, 0.35), top,
					Vector2(-2, -2))
			# Florzinhas do miolo, em espiral.
			for i in 40:
				var at := c + Vector2.from_angle(i * 2.4) * sqrt(i / 40.0) * 12
				_blot(image, at, 0.9, Color(0.82, 0.55, 0.08), top)
		"centáurea":
			_leaf(image, o + Vector2(64, 192), o + Vector2(38, 120), 3.5, side)
			_leaf(image, o + Vector2(64, 152), o + Vector2(90, 94), 3.5, side)
			_leaf(image, o + Vector2(64, 122), o + Vector2(44, 80), 3, side)
			_stem(image, o + Vector2(64, 255), o + Vector2(64, 44), 3, 2.0, side)
			# Invólucro em escamas sob a flor.
			_shaded_disc(image, o + Vector2(64, 44), 7, LEAF_DARK, LEAF, side, Vector2(-1, -1))
			for i in 6:
				_blot(image, o + Vector2(60 + (i % 3) * 4, 42 + int(i / 3.0) * 4), 1.3, LEAF_LIGHT, side)
			for i in 13:
				var ray := Vector2.from_angle(deg_to_rad(lerpf(-172, -8, i / 12.0)))
				_floret(image, o + Vector2(64, 37), o + Vector2(64, 37) + ray * 18, 4, side)
			_shaded_disc(image, o + Vector2(64, 34), 5, Color(0.3, 0.14, 0.5),
					Color(0.55, 0.32, 0.75), side, Vector2(0, -1))
			for i in 16:
				_floret(image, c, c + Vector2.from_angle(i * TAU / 16) * 27, 5, top)
			_shaded_disc(image, c, 9, Color(0.3, 0.14, 0.52), Color(0.62, 0.38, 0.82), top,
					Vector2(-1, -1))
			for i in 12:
				_blot(image, c + Vector2.from_angle(i * 2.4) * sqrt(i / 12.0) * 7, 0.9,
						Color(0.95, 0.92, 1.0), top)
		"dedaleira":
			for tip in [Vector2(18, 214), Vector2(110, 218), Vector2(36, 188), Vector2(94, 184)]:
				_leaf(image, o + Vector2(64, 252), o + tip, 13 if tip.y > 200 else 10, side)
			_stem(image, o + Vector2(64, 255), o + Vector2(64, 22), 1, 3.0, side)
			for i in 13:
				var t := i / 12.0
				var stem := o + Vector2(64, 162 - 128 * t)
				if t > 0.8:
					_shaded_disc(image, stem, lerpf(3.5, 2, t), LEAF_DARK, LEAF_LIGHT, side,
							Vector2(-1, -1))
					continue
				var dir := -1.0 if i % 3 != 2 else 1.0
				var tip := stem + Vector2(dir * lerpf(19, 9, t), lerpf(12, 6, t))
				var width := lerpf(7.5, 3.5, t)
				_petal_shaded(image, stem, tip, width, Color(0.55, 0.16, 0.42),
						Color(0.72, 0.26, 0.56), Color(0.98, 0.6, 0.82), side)
				# Boca do sino, clara e pintada de pontos.
				_shaded_disc(image, tip, width * 0.55, Color(0.82, 0.42, 0.66),
						Color(1.0, 0.9, 0.96), side, Vector2.ZERO)
				_blot(image, tip + (stem - tip).normalized() * width * 0.2, width * 0.15,
						Color(0.5, 0.12, 0.36), side)
			for i in 8:
				var tip := c + Vector2.from_angle(i * TAU / 8) * 14
				_petal_shaded(image, c, tip, 5, Color(0.55, 0.16, 0.42),
						Color(0.72, 0.26, 0.56), Color(0.98, 0.6, 0.82), top)
				_shaded_disc(image, tip - (tip - c) * 0.12, 2.2, Color(0.85, 0.45, 0.7),
						Color(1.0, 0.9, 0.96), top, Vector2.ZERO)
			_shaded_disc(image, c, 3, LEAF_DARK, LEAF_LIGHT, top, Vector2(-1, -1))
		"genciana":
			for pair: Vector3 in [Vector3(200, 28, 8), Vector3(150, 24, 7), Vector3(244, 22, 7)]:
				for dir in [-1, 1]:
					_leaf(image, o + Vector2(64, pair.x),
							o + Vector2(64 + dir * pair.y, pair.x - 14), pair.z, side)
			_stem(image, o + Vector2(64, 255), o + Vector2(64, 108), 1, 2.5, side)
			# Trombeta: escura e estreita embaixo, clara e larga na boca, com listras.
			for k in 49:
				var t := k / 48.0
				_blot(image, o + Vector2(64, 114 - 48 * t), lerpf(5, 17, t * t),
						Color(0.08, 0.13, 0.5).lerp(Color(0.2, 0.34, 0.92), t), side)
			for x in [-8, -3, 3, 8]:
				_stroke(image, o + Vector2(64 + x * 0.3, 110), o + Vector2(64 + x, 72), 0.6, 0.9,
						Color(0.1, 0.16, 0.6), side)
			_shaded_disc(image, o + Vector2(64, 66), 11, Color(0.3, 0.45, 0.98),
					Color(0.7, 0.8, 1.0), side, Vector2(0, 2))
			for x in [-16, -8, 0, 8, 16]:
				_shaded_disc(image, o + Vector2(64 + x, 62 - (8 - absi(x)) * 0.5), 6,
						Color(0.12, 0.2, 0.7), Color(0.32, 0.5, 1.0), side, Vector2(0, -2))
			for i in 5:
				var tip := c + Vector2.from_angle(i * TAU / 5) * 31
				_petal_shaded(image, c, tip, 14, Color(0.08, 0.14, 0.55),
						Color(0.12, 0.22, 0.75), Color(0.35, 0.55, 1.0), top)
				_vein(image, c + (tip - c) * 0.3, tip, Color(0.12, 0.2, 0.68), top)
			_shaded_disc(image, c, 15, Color(0.3, 0.45, 0.95), Color(0.82, 0.9, 1.0), top,
					Vector2.ZERO)
			# Garganta com pintas esverdeadas.
			for i in 10:
				_blot(image, c + Vector2.from_angle(i * TAU / 10) * 8, 1.4,
						Color(0.28, 0.42, 0.32), top)
			_shaded_disc(image, c, 4, Color(0.1, 0.14, 0.45), Color(0.22, 0.3, 0.7), top,
					Vector2.ZERO)
		_:
			push_error("Flor sem desenho: %s" % kind)


## Flor aberta da malva: cinco pétalas que clareiam do centro para a borda, nervuras, a
## garganta clara e a coluna de estames amarela.
static func _rose(image: Image, at: Vector2, radius: float, turn: float, cell: Rect2i) -> void:
	for i in 5:
		var tip := at + Vector2.from_angle(turn + i * TAU / 5) * radius
		_petal_shaded(image, at, tip, radius * 0.62, Color(0.58, 0.1, 0.22),
				Color(0.76, 0.18, 0.33), Color(1.0, 0.62, 0.7), cell)
	for i in 10:
		var tip := at + Vector2.from_angle(turn + (i + 0.5) * TAU / 10) * radius * 0.8
		_stroke(image, at, tip, 0.5, 0.3, Color(0.74, 0.2, 0.34), cell)
	_shaded_disc(image, at, radius * 0.32, Color(0.85, 0.3, 0.4), Color(1.0, 0.95, 0.75), cell,
			Vector2.ZERO)
	_blot(image, at, radius * 0.13, Color(1.0, 0.82, 0.25), cell)


## Flor do tremoço: o corpo roxo em degradê e o estandarte claro em cima. `t` é a altura no
## cacho: as de cima puxam para o lilás.
static func _pea(image: Image, at: Vector2, radius: float, t: float, cell: Rect2i) -> void:
	var deep := Color(0.32, 0.16, 0.62).lerp(Color(0.5, 0.3, 0.82), t)
	var light := Color(0.62, 0.48, 0.95).lerp(Color(0.82, 0.7, 1.0), t)
	_shaded_disc(image, at, radius, deep, light, cell, Vector2(-0.4, -0.5) * radius)
	_blot(image, at + Vector2(0, -radius * 0.45), radius * 0.38, Color(0.95, 0.92, 1.0), cell)


## Raio da centáurea: um tubo que abre em leque, azul-escuro na base e claro nas pontas
## dentadas.
static func _floret(image: Image, base: Vector2, tip: Vector2, width: float, cell: Rect2i) -> void:
	_petal_shaded(image, base, tip, width, Color(0.12, 0.2, 0.62), Color(0.16, 0.28, 0.82),
			Color(0.45, 0.65, 1.0), cell)
	var across := (tip - base).normalized().orthogonal()
	for k in [-1, 0, 1]:
		_blot(image, tip + across * k * width * 0.45, width * 0.32, Color(0.6, 0.78, 1.0), cell)


## Folha com borda escura, miolo médio e nervura clara.
static func _leaf(image: Image, base: Vector2, tip: Vector2, width: float, cell: Rect2i) -> void:
	_petal(image, base, tip, width, LEAF_DARK, cell)
	_petal(image, base, tip, width * 0.72, LEAF, cell)
	_stroke(image, base, base.lerp(tip, 0.85), maxf(width * 0.12, 0.6), 0.4, LEAF_LIGHT, cell)


## Folha da papoula: recortada em dentes ao longo das duas bordas.
static func _serrated_leaf(image: Image, base: Vector2, tip: Vector2, width: float,
		cell: Rect2i) -> void:
	var across := (tip - base).normalized().orthogonal()
	for k in 7:
		var t := (k + 1) / 8.0
		var reach := width * sqrt(sin(PI * t)) * 1.25
		for side_sign in [-1.0, 1.0]:
			_petal(image, base.lerp(tip, t - 0.06), base.lerp(tip, t + 0.04) + across * side_sign * reach,
					width * 0.22, LEAF_DARK, cell)
	_leaf(image, base, tip, width, cell)


## Folha redonda da malva, em degradê do centro para a borda, com nervuras.
static func _round_leaf(image: Image, at: Vector2, radius: float, cell: Rect2i) -> void:
	_shaded_disc(image, at, radius, LEAF_DARK, LEAF, cell, Vector2(-0.2, -0.3) * radius)
	for i in 5:
		var tip := at + Vector2.from_angle(-PI * 0.5 + (i - 2) * 0.55) * radius * 0.8
		_stroke(image, at + Vector2(0, radius * 0.5), tip, 0.7, 0.4, LEAF_LIGHT, cell)


## Caule com uma curva leve para o lado e um filete de luz no lado de cima.
static func _stem(image: Image, from: Vector2, to: Vector2, bend: float, width: float,
		cell: Rect2i) -> void:
	var steps := maxi(int(from.distance_to(to) * DRAW_SCALE), 1)
	for k in steps + 1:
		var t := float(k) / steps
		var at := from.lerp(to, t) + Vector2(sin(t * PI) * bend, 0)
		var r := lerpf(width, width * 0.6, t)
		_blot(image, at, r, LEAF_DARK, cell)
		_blot(image, at + Vector2(-r * 0.3, 0), r * 0.45, LEAF_LIGHT, cell)


## Pétala com borda: a forma inteira na cor da borda e, por cima, o miolo dela em degradê da
## base até a ponta.
static func _petal_shaded(image: Image, base: Vector2, tip: Vector2, width: float, edge: Color,
		from_color: Color, to_color: Color, cell: Rect2i) -> void:
	_petal(image, base, tip, width, edge, cell)
	var steps := maxi(int(base.distance_to(tip) * DRAW_SCALE), 1)
	for k in steps + 1:
		var t := float(k) / steps
		_blot(image, base.lerp(tip, t), width * 0.75 * sqrt(sin(PI * lerpf(0.05, 0.9, t))),
				from_color.lerp(to_color, t), cell)


## Nervura fina da base até perto da ponta.
static func _vein(image: Image, base: Vector2, tip: Vector2, color: Color, cell: Rect2i) -> void:
	_stroke(image, base, base.lerp(tip, 0.75), 0.6, 0.3, color, cell)


## Disco em degradê, da cor de fora até a de dentro. O centro claro anda até `shift`, para o
## brilho ficar de um lado.
static func _shaded_disc(image: Image, at: Vector2, radius: float, outer: Color, inner: Color,
		cell: Rect2i, shift: Vector2) -> void:
	var steps := maxi(int(radius * DRAW_SCALE), 1)
	for k in steps:
		var t := float(k) / steps
		_blot(image, at + shift * t, radius * (1.0 - t), outer.lerp(inner, t), cell)


static func _stroke(image: Image, from: Vector2, to: Vector2, from_radius: float,
		to_radius: float, color: Color, cell: Rect2i) -> void:
	var steps := maxi(int(from.distance_to(to) * DRAW_SCALE), 1)
	for k in steps + 1:
		var t := float(k) / steps
		_blot(image, from.lerp(to, t), lerpf(from_radius, to_radius, t), color, cell)


## Pétala ou folha: larga no meio e fina nas duas pontas.
static func _petal(image: Image, base: Vector2, tip: Vector2, width: float, color: Color,
		cell: Rect2i) -> void:
	var steps := maxi(int(base.distance_to(tip) * DRAW_SCALE), 1)
	for k in steps + 1:
		var t := float(k) / steps
		_blot(image, base.lerp(tip, t), width * sqrt(sin(PI * lerpf(0.05, 0.95, t))), color, cell)


## Disco cheio, recortado no desenho `cell`. Posição e raio na grade de 128.
static func _blot(image: Image, at: Vector2, radius: float, color: Color, cell: Rect2i) -> void:
	at *= DRAW_SCALE
	radius *= DRAW_SCALE
	var r := ceili(radius)
	for dy in range(-r, r + 1):
		var span := sqrt(maxf(radius * radius - dy * dy, 0.0))
		var x_start := maxi(int(at.x - span), cell.position.x)
		var x_end := mini(int(at.x + span), cell.end.x - 1)
		var y := int(at.y) + dy
		if y < cell.position.y or y >= cell.end.y or x_end < x_start:
			continue
		image.fill_rect(Rect2i(x_start, y, x_end - x_start + 1, 1), color)
