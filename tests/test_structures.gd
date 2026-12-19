extends SceneTree
## Confere as torres do mundo sem abrir o jogo:
## godot --headless --path . --script tests/test_structures.gd

var _failures := 0


func _init() -> void:
	var params := TerrainParams.new()
	params.values.rivers_on = true
	var world := WorldGen.new(params.values.duplicate(), 1)
	_test_sites(world)
	_test_ground(world)
	_test_builder()
	params.values.structures_on = false
	var off := WorldGen.new(params.values.duplicate(), 2)
	_check(off.structures.nearest(Vector2.ZERO, 6) == null, "desligado não gera torre")
	world.dispose()
	off.dispose()
	print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, text: String) -> void:
	print(("ok    " if ok else "FALHA ") + text)
	if not ok:
		_failures += 1


func _sites(world: WorldGen) -> Array:
	var found := []
	for rz in range(-4, 4):
		for rx in range(-4, 4):
			var site := world.structures.region_site(Vector2i(rx, rz))
			if not site.is_empty():
				found.append(site)
	return found


func _test_sites(world: WorldGen) -> void:
	var found := _sites(world)
	_check(found.size() > 5, "há torres no mundo (%d em 64 regiões)" % found.size())
	_check(world.structures.nearest(Vector2.ZERO, 6) != null, "nearest acha uma torre")
	var shapes := {}
	for site in found:
		var p: Dictionary = site.params
		shapes["%d %d %d %.2f" % [p.forma, p.fiadas, p.muralhas, p.raio]] = true
	_check(shapes.size() > found.size() * 0.7, "torres com formatos diferentes (%d de %d)"
			% [shapes.size(), found.size()])
	var again := WorldGen.new(world.p.duplicate(), 3)
	var same := true
	for site in found.slice(0, 5):
		var region := Vector2i(floori(site.x / float(world.p.tower_spacing)),
				floori(site.z / float(world.p.tower_spacing)))
		var other := again.structures.region_site(region)
		same = same and other.seed == site.seed and other.x == site.x
	_check(same, "a mesma seed dá as mesmas torres")
	again.dispose()


## Chão plano no raio de cada torre, sem árvore ou pedra em cima e sem degrau entre chunks.
func _test_ground(world: WorldGen) -> void:
	var size := world.chunk_size
	for site in _sites(world).slice(0, 4):
		var coord := world.chunk_of(site.x, site.z)
		var radius: float = site.radius
		var worst := 0.0
		var inside := 0
		var seam := 0.0
		var span := ceili(radius / size)
		var grounds := {}
		for dz in range(-span, span + 1):
			for dx in range(-span, span + 1):
				var c := coord + Vector2i(dx, dz)
				var data := ChunkBuilder.build(world, c, 0)
				grounds[c] = data
				var n: int = data.res
				var step: float = data.step
				var ground: PackedFloat32Array = data.ground
				for j in n + 1:
					for i in n + 1:
						var point := Vector2(c.x * size + i * step, c.y * size + j * step)
						if point.distance_to(Vector2(site.x, site.z)) < radius - 0.5:
							worst = maxf(worst, absf(ground[j * (n + 1) + i] - site.y))
				for kind in data.props.size():
					var buffer: PackedFloat32Array = data.props[kind]
					for k in buffer.size() / 16:
						var point := Vector2(c.x * size + buffer[k * 16 + 3],
								c.y * size + buffer[k * 16 + 11])
						if point.distance_to(Vector2(site.x, site.z)) < radius:
							inside += 1
		for c: Vector2i in grounds:
			var right := c + Vector2i(1, 0)
			if not grounds.has(right):
				continue
			var n: int = grounds[c].res
			var a: PackedFloat32Array = grounds[c].ground
			var b: PackedFloat32Array = grounds[right].ground
			for j in n + 1:
				seam = maxf(seam, absf(a[j * (n + 1) + n] - b[j * (n + 1)]))
		var label := "torre em (%.0f, %.0f), raio %.1f m" % [site.x, site.z, radius]
		_check(worst < 0.01, "chão plano sob a %s (erro %.3f)" % [label, worst])
		_check(inside == 0, "sem objetos em cima da %s" % label)
		_check(seam < 0.001, "bordas sem degrau em volta da %s" % label)


## A torre montada cabe no raio que o terreno aplaina, e sai inteira e com colisão.
func _test_builder() -> void:
	var base := TowerBuilder.defaults()
	var widest := 0.0
	var worst_time := 0
	for seed_value in range(1, 31):
		var values := TowerBuilder.random_params(seed_value, base)
		var started := Time.get_ticks_msec()
		var result := TowerBuilder.build_arrays(values, seed_value)
		worst_time = maxi(worst_time, Time.get_ticks_msec() - started)
		var reach := 0.0
		for key in ["stone", "vegetation"]:
			for vertex: Vector3 in result[key][Mesh.ARRAY_VERTEX]:
				reach = maxf(reach, Vector2(vertex.x, vertex.z).length())
		widest = maxf(widest, reach / TowerBuilder.footprint(values))
		if not (result.warnings as PackedStringArray).is_empty():
			_check(false, "semente %d sem aviso: %s" % [seed_value, result.warnings])
	_check(widest <= 1.0, "a torre cabe no chão aplainado (até %.1f%% do raio)" % (widest * 100.0))
	print("pior tempo de montagem: %d ms" % worst_time)
	var built := TowerBuilder.build(base, 1)
	_check(built.vegetation != null, "torre padrão com vegetação")
	_check((built.mesh as ArrayMesh).create_trimesh_shape() != null, "colisão da pedra")
