class_name CloudMeshes
extends MultiMeshInstance3D
## Nuvens 3D: blocos de esferas em cima das partes grossas da camada de nuvens (a mesma conta
## do clouds.gdshaderinc, feita na CPU). O shader (shaders/cloud_mesh.gdshader) ilumina cada
## bloco como uma forma só e move as esferas com o vento, junto com a sombra no chão.
##
## As esferas guardam a posição "parada" (onde estariam com o tempo em zero); o shader tira o
## vento. Quando a câmera se afasta do centro do último bloco, as nuvens são refeitas em volta
## dela. A grade é fixa no mundo, então as nuvens que continuam no raio não mudam.

const CLOUD_WIND := Vector2(0.94, 0.33)
## Raio em volta da câmera onde as nuvens existem, em metros.
const AREA := 13000.0
## Refaz quando a câmera anda isto desde o último bloco.
const REBUILD_DISTANCE := 1500.0
## Parâmetros que mudam onde ficam as nuvens ou a forma delas.
const SHAPE_KEYS := ["cloud_coverage", "cloud_size", "cloud_variation", "cloud_weight_big",
		"cloud_weight_medium", "cloud_weight_small", "cloud_scale_medium", "cloud_scale_small",
		"cloud_height", "cloud3d_thick", "cloud3d_cell", "cloud3d_width_min",
		"cloud3d_width_max", "cloud3d_puffs", "cloud3d_puff_size", "cloud3d_tall",
		"cloud3d_seed"]
## [parâmetro, uniforme do shader]
const SHADER_KEYS := [["cloud3d_normal_blend", "normal_blend"], ["cloud3d_bump", "bump"],
		["cloud3d_bump_size", "bump_size"], ["cloud3d_bottom_dark", "bottom_dark"],
		["cloud3d_ambient", "ambient"], ["cloud3d_rim", "rim"]]
const COLOR_KEYS := ["cloud_color_light", "cloud_color_base", "cloud_color_half",
		"cloud_color_shadow"]
const BAND_KEYS := ["cloud_band_light", "cloud_band_base", "cloud_band_half", "cloud_band_soft"]

var _params: TerrainParams
var _noise: Array[Image] = []
var _material := ShaderMaterial.new()
## Densidade de cada célula da grade, guardada entre um bloco e outro.
var _field: Dictionary = {}
## Valores de forma do último bloco: se mudarem, a grade guardada não vale mais.
var _shape: Array = []
var _built_at := Vector2.INF


func setup(params: TerrainParams, horizon_color: Color) -> void:
	_params = params
	name = "Nuvens3D"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# O shader move as esferas com o vento e puxa as longe para perto: a caixa de corte
	# precisa cobrir tudo.
	custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6))
	var sphere := SphereMesh.new()
	sphere.radial_segments = 24
	sphere.rings = 12
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = sphere
	_material.shader = preload("res://shaders/cloud_mesh.gdshader")
	_material.set_shader_parameter("horizon_color", horizon_color)
	material_override = _material
	for k in 3:
		var texture: NoiseTexture2D = load("res://textures/nuvem_perlin_%d.tres" % (k + 1))
		while texture.get_image() == null:
			await texture.changed
		_noise.append(texture.get_image())


## Liga ou desliga e passa os valores. A forma só é refeita no próximo quadro.
func apply(sun_direction: Vector3) -> void:
	visible = _params.i("cloud_mode") == 1
	_material.set_shader_parameter("sun_direction", sun_direction)
	for key: String in COLOR_KEYS:
		_material.set_shader_parameter(key, _params.c(key))
	for key: String in BAND_KEYS:
		_material.set_shader_parameter(key, _params.f(key))
	for pair: Array in SHADER_KEYS:
		_material.set_shader_parameter(pair[1], _params.f(pair[0]))


func _process(_delta: float) -> void:
	if not visible or _noise.size() < 3:
		return
	var camera := get_viewport().get_camera_3d()
	_material.set_shader_parameter("draw_far", camera.far)
	var shape := SHAPE_KEYS.map(func(key: String) -> float: return _params.f(key))
	if shape != _shape:
		_shape = shape
		_field.clear()
		_built_at = Vector2.INF
	# Onde a câmera está na posição "parada" das nuvens.
	var at := Vector2(camera.global_position.x, camera.global_position.z) + _wind_offset()
	if at.distance_to(_built_at) > REBUILD_DISTANCE:
		_build(at)


## Quanto o vento já levou as nuvens, em metros (a mesma conta do cloud_coords). O TIME do
## shader volta a zero a cada rendering/limits/time/time_rollover_secs.
func _wind_offset() -> Vector2:
	var rollover: float = ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs")
	var time := fmod(Time.get_ticks_msec() / 1000.0, rollover)
	return CLOUD_WIND * time * _params.f("cloud_speed") * 0.004 * _params.f("cloud_size")


## Uma nuvem em cada parte grossa da camada (as células da grade cuja densidade passa do corte
## pela espessura mínima e é a maior entre as vizinhas), cada uma com as esferas dela.
func _build(at: Vector2) -> void:
	_built_at = at
	# Quem viaja muito junta células que não vê mais.
	if _field.size() > 20000:
		_field.clear()
	var cell := _params.f("cloud3d_cell")
	var cut := lerpf(0.72, 0.3, _params.f("cloud_coverage"))
	var thick := _params.f("cloud3d_thick")
	var base := _params.f("cloud_height")
	var count := _params.i("cloud3d_puffs")
	var from := Vector2i((at / cell).floor()) - Vector2i.ONE * int(AREA / cell)
	var side := int(AREA * 2.0 / cell) + 1
	var spheres: Array = []
	for j in range(1, side - 1):
		for i in range(1, side - 1):
			var c := from + Vector2i(i, j)
			var d := _density_at(c, cell)
			if d < cut + thick:
				continue
			var peak := true
			for dj in [-1, 0, 1]:
				for di in [-1, 0, 1]:
					if (di != 0 or dj != 0) and _density_at(c + Vector2i(di, dj), cell) > d:
						peak = false
			if not peak:
				continue
			var middle := (Vector2(c) + Vector2(0.5, 0.5)) * cell
			var distance := middle.distance_to(at)
			if distance > AREA:
				continue
			var width := lerpf(_params.f("cloud3d_width_min"), _params.f("cloud3d_width_max"),
					clampf((d - cut - thick) / 0.15, 0.0, 1.0))
			# Na borda do raio as nuvens nascem pequenas, para não aparecerem de repente.
			width *= smoothstep(AREA, AREA * 0.8, distance)
			_add_cloud(spheres, Vector3(middle.x, base, middle.y), width, c, count)
	multimesh.instance_count = spheres.size()
	for n in spheres.size():
		multimesh.set_instance_transform(n, spheres[n][0])
		multimesh.set_instance_custom_data(n, spheres[n][1])


## As esferas de uma nuvem. As do meio são maiores e mais altas, as da borda menores e rentes
## à base: o bloco fica com o topo fofo e, com a base reta do shader, o fundo chato.
func _add_cloud(spheres: Array, base: Vector3, width: float, cell: Vector2i, count: int) -> void:
	var size := _params.f("cloud3d_puff_size")
	var tall := _params.f("cloud3d_tall")
	var random := RandomNumberGenerator.new()
	random.seed = hash(cell) + _params.i("cloud3d_seed")
	var half := width * 0.5
	var placed: Array = []
	var top := base.y
	for k in count:
		# A primeira fica no meio: ela é o topo da nuvem.
		var dist := 0.0 if k == 0 else half * 0.72 * sqrt(random.randf())
		var angle := random.randf() * TAU
		var middle := 1.0 - dist / half
		var radius := width * size * lerpf(0.55, 1.15, middle) * random.randf_range(0.85, 1.1)
		var at := base + Vector3(cos(angle), 0.0, sin(angle)) * dist
		at.y += radius * tall * lerpf(-0.35, 0.45, middle)
		placed.append([at, radius])
		top = maxf(top, at.y + radius * tall)
	var center := Vector3(base.x, base.y + (top - base.y) * 0.3, base.z)
	for sphere: Array in placed:
		var radius: float = sphere[1]
		var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(
				Vector3(radius, radius * tall, radius))
		spheres.append([Transform3D(basis, sphere[0]),
				Color(center.x, center.y, center.z, top - base.y)])


## Densidade média da célula (cinco pontos), guardada para o próximo bloco.
func _density_at(c: Vector2i, cell: float) -> float:
	if _field.has(c):
		return _field[c]
	var middle := (Vector2(c) + Vector2(0.5, 0.5)) * cell
	var sum := 0.0
	for offset: Vector2 in [Vector2.ZERO, Vector2(180, 0), Vector2(-180, 0), Vector2(0, 180),
			Vector2(0, -180)]:
		sum += _density(middle + offset)
	_field[c] = sum / 5.0
	return _field[c]


## A mesma conta do clouds.gdshaderinc (cloud_density sem o vento e sem o deslize próprio das
## imagens média e pequena), na posição parada.
func _density(world_xz: Vector2) -> float:
	var p := world_xz / _params.f("cloud_size")
	var weights := Vector3(_params.f("cloud_weight_big"), _params.f("cloud_weight_medium"),
			_params.f("cloud_weight_small"))
	var big_a := _sample(0, p)
	var big_b := _sample(0, _turn(p, 2.4) * 0.713 + Vector2(0.37, 0.61))
	var big := (big_a + big_b - 1.0) * 0.7 + 0.5
	var medium := _sample(1, _turn(p, 0.83) * _params.f("cloud_scale_medium"))
	var small := _sample(2, _turn(p, 1.91) * _params.f("cloud_scale_small"))
	var total := maxf(weights.x + weights.y + weights.z, 0.001)
	var density := (big * weights.x + medium * weights.y + small * weights.z) / total
	var region := _sample(1, _turn(p, 4.2) * 0.137 + Vector2(0.19, 0.83))
	return density + (region - 0.5) * _params.f("cloud_variation")


static func _turn(p: Vector2, angle: float) -> Vector2:
	return Vector2(cos(angle) * p.x - sin(angle) * p.y, sin(angle) * p.x + cos(angle) * p.y)


## Leitura bilinear com repetição, como o texture() do shader.
func _sample(k: int, uv: Vector2) -> float:
	var image := _noise[k]
	var size := image.get_size()
	var fx := fposmod(uv.x, 1.0) * size.x - 0.5
	var fy := fposmod(uv.y, 1.0) * size.y - 0.5
	var x0 := floori(fx)
	var y0 := floori(fy)
	var tx := fx - x0
	var ty := fy - y0
	var a := image.get_pixel(posmod(x0, size.x), posmod(y0, size.y)).r
	var b := image.get_pixel(posmod(x0 + 1, size.x), posmod(y0, size.y)).r
	var c := image.get_pixel(posmod(x0, size.x), posmod(y0 + 1, size.y)).r
	var d := image.get_pixel(posmod(x0 + 1, size.x), posmod(y0 + 1, size.y)).r
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)
