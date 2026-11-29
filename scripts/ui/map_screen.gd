class_name MapScreen
extends CanvasLayer
## Mapa do jogador: um minimapa redondo no canto de cima à direita, que gira com a câmera (para
## cima é para onde ela olha), e o mapa em tela cheia na tecla da ação "map" (M), com o norte
## para cima, a seta do jogador, zoom na roda e a legenda dos biomas. M, Esc ou clicar fecham.
##
## As imagens vêm do ChunkManager, que já desenha os mapas do painel do desenvolvedor: o pequeno
## (map_ready), sempre em volta do jogador, e o grande (big_map_ready), com zoom, só enquanto
## `big_map_open` está ligado.
##
## Por cima, marca o quero-quero (círculo claro; fora do minimapa, preso na borda apontando para
## ele) e cada peça construída pelo jogador (quadradinho cor de madeira).

signal toggled(open: bool)

## Diâmetro do minimapa na tela e quantos metros cabem do centro até a borda.
const MINI_SIZE := 180.0
const MINI_RADIUS := 900.0
const MINI_MARGIN := 16.0
## Fim do minimapa (com o "N" e a borda): os avisos de item começam abaixo disso.
const MINI_BOTTOM := MINI_MARGIN + MINI_SIZE + 12.0
const ZOOM_STEP := 1.4
const MIN_UNITS := 6.0
const MAX_UNITS := 96.0
const ARROW_SHAPE := [Vector2(0, -9), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)]
const BIRD_COLOR := Color(0.95, 0.95, 0.92)
const BIRD_RADIUS := 5.0
const BUILD_COLOR := Color(0.78, 0.52, 0.3)
const BUILD_SIZE := 5.0
const MARK_OUTLINE := Color(0.05, 0.05, 0.08, 0.9)

var manager: ChunkManager
var player: TestPlayer
var builder: Builder
## O quero-quero, posto pela cena depois de nascer (null: sem marca).
var bird: Node3D = null

var _mini := Control.new()
var _mini_map := TextureRect.new()
var _mini_center := Vector2.ZERO
var _mini_marks := Control.new()
var _big_marks := Control.new()
var _north := Label.new()
var _catcher := Control.new()
var _big := TextureRect.new()
var _big_arrow := Control.new()
var _big_center := Vector2.ZERO
var _big_units := ChunkManager.MAP_UNITS_PER_PIXEL
var _caption := Label.new()


func setup(chunk_manager: ChunkManager, target_player: TestPlayer, target_builder: Builder) -> void:
	manager = chunk_manager
	player = target_player
	builder = target_builder
	layer = 4
	_build_mini()
	_build_big()
	manager.map_ready.connect(func(texture: ImageTexture, center: Vector2) -> void:
		_mini_map.texture = texture
		_mini_center = center
		# Enquanto o mapa grande não chega, ele mostra o pequeno.
		if _big.texture == null:
			_big.texture = texture
			_big_center = center)
	manager.big_map_ready.connect(func(texture: ImageTexture, center: Vector2, units: float) -> void:
		if not is_open():
			return
		_big.texture = texture
		_big_center = center
		_big_units = units)
	_catcher.visible = false


func is_open() -> bool:
	return _catcher.visible


func set_open(open: bool) -> void:
	if open == is_open():
		return
	_catcher.visible = open
	_mini.visible = not open
	manager.big_map_open = open
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var side := minf(get_viewport().get_visible_rect().size.y - 140.0, 760.0)
		_big.custom_minimum_size = Vector2.ONE * side
	toggled.emit(open)


## Esc fecha antes de chegar ao menu de pausa: esta tela entra na árvore depois dele.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if is_open() and key != null and key.pressed and not key.echo \
			and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		set_open(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		get_viewport().set_input_as_handled()
		set_open(not is_open())


func _process(_delta: float) -> void:
	var here := Vector2(player.global_position.x, player.global_position.z)
	if _mini.visible and _mini_map.texture != null:
		# Metros -> pixels da tela, e o mapa gira para a frente da câmera ficar para cima.
		var scale := MINI_SIZE / (MINI_RADIUS * 2.0)
		var span := ChunkManager.MAP_SIZE * ChunkManager.MAP_UNITS_PER_PIXEL
		_mini_map.size = Vector2.ONE * span * scale
		_mini_map.pivot_offset = _mini_map.size * 0.5
		_mini_map.rotation = player.rig.yaw
		var offset := ((here - _mini_center) * scale).rotated(player.rig.yaw)
		_mini_map.position = Vector2.ONE * MINI_SIZE * 0.5 - _mini_map.size * 0.5 - offset
		_north.position = Vector2.ONE * MINI_SIZE * 0.5 - _north.size * 0.5 \
				+ Vector2(0, -MINI_SIZE * 0.5 + 2.0).rotated(player.rig.yaw)
		_mini_marks.queue_redraw()
	if is_open():
		var span := _big_units * ChunkManager.BIG_MAP_SIZE
		if _big.texture == _mini_map.texture:
			span = ChunkManager.MAP_UNITS_PER_PIXEL * ChunkManager.MAP_SIZE
		_big_arrow.position = _big.size * (Vector2.ONE * 0.5 + (here - _big_center) / span)
		# Norte para cima: girar a câmera para a esquerda (yaw maior) gira a seta no sentido
		# anti-horário.
		_big_arrow.rotation = -player.rig.yaw
		_big_marks.queue_redraw()
		_caption.text = "%.1f km de lado   ·   roda: zoom   ·   %s ou Esc fecha" % [
				span / 1000.0, GameSettings.key_name("map")]


func _build_mini() -> void:
	_mini.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_mini.offset_left = -MINI_MARGIN - MINI_SIZE
	_mini.offset_right = -MINI_MARGIN
	_mini.offset_top = MINI_MARGIN
	_mini.offset_bottom = MINI_MARGIN + MINI_SIZE
	_mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mini)
	# O disco desenha o fundo e recorta o mapa no círculo; a borda e a seta ficam por cima.
	var disc := Control.new()
	disc.set_anchors_preset(Control.PRESET_FULL_RECT)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	disc.draw.connect(func() -> void:
		disc.draw_circle(Vector2.ONE * MINI_SIZE * 0.5, MINI_SIZE * 0.5, UiStyle.PANEL))
	_mini.add_child(disc)
	_mini_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mini_map.stretch_mode = TextureRect.STRETCH_SCALE
	_mini_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mini_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(_mini_map)
	_mini_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mini_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini_marks.draw.connect(_draw_mini_marks)
	_mini.add_child(_mini_marks)
	var ring := Control.new()
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(func() -> void:
		var center := Vector2.ONE * MINI_SIZE * 0.5
		ring.draw_arc(center, MINI_SIZE * 0.5 - 2.0, 0.0, TAU, 64, UiStyle.PANEL, 4.0, true)
		ring.draw_arc(center, MINI_SIZE * 0.5 - 4.5, 0.0, TAU, 64, Color(1, 1, 1, 0.25), 1.0, true))
	_mini.add_child(ring)
	var arrow := _make_arrow()
	arrow.position = Vector2.ONE * MINI_SIZE * 0.5
	_mini.add_child(arrow)
	_north.text = "N"
	_north.add_theme_font_size_override("font_size", 13)
	_north.add_theme_color_override("font_color", UiStyle.ACCENT)
	_north.add_theme_constant_override("outline_size", 5)
	_north.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_mini.add_child(_north)


func _build_big() -> void:
	_catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_catcher.theme = UiStyle.make_theme()
	_catcher.gui_input.connect(_on_big_input)
	add_child(_catcher)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catcher.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catcher.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	var title := Label.new()
	title.text = "Mapa"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	_big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big.stretch_mode = TextureRect.STRETCH_SCALE
	_big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_big.clip_contents = true
	_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := PanelContainer.new()
	var border := UiStyle.box(UiStyle.PANEL, 6, Color(1, 1, 1, 0.15))
	border.set_content_margin_all(4)
	frame.add_theme_stylebox_override("panel", border)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A legenda é mais larga que o mapa: sem isso ele esticaria e deixaria de ser quadrado.
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_child(_big)
	column.add_child(frame)
	_big_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_big_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_marks.draw.connect(_draw_big_marks)
	_big.add_child(_big_marks)
	_big_arrow = _make_arrow()
	_big.add_child(_big_arrow)

	# Legenda: a cor de cada bioma, como no mapa.
	var legend := HBoxContainer.new()
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("separation", 16)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(legend)
	for biome in WorldGen.BIOME_COUNT:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var swatch := ColorRect.new()
		swatch.color = WorldGen.BIOME_MAP_COLORS[biome]
		swatch.custom_minimum_size = Vector2(14, 14)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(swatch)
		var label := Label.new()
		label.text = WorldGen.BIOME_NAMES[biome]
		label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
		item.add_child(label)
		legend.add_child(item)
	legend.add_child(_legend_mark("Construção", _draw_build_mark))
	legend.add_child(_legend_mark("Quero-quero", _draw_bird_mark))
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_caption.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	column.add_child(_caption)


func _on_big_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_LEFT:
			set_open(false)
		MOUSE_BUTTON_WHEEL_UP:
			_zoom(1.0 / ZOOM_STEP)
		MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(ZOOM_STEP)


func _zoom(factor: float) -> void:
	manager.big_map_units = clampf(manager.big_map_units * factor, MIN_UNITS, MAX_UNITS)


func _here() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z)


## Marcas do minimapa: a mesma conta do mapa (metros -> pixels, girado para a câmera).
func _draw_mini_marks() -> void:
	var center := Vector2.ONE * MINI_SIZE * 0.5
	var scale := MINI_SIZE / (MINI_RADIUS * 2.0)
	var inside := MINI_SIZE * 0.5 - 8.0
	for point: Vector3 in builder.placed_positions():
		var offset := ((Vector2(point.x, point.z) - _here()) * scale).rotated(player.rig.yaw)
		if offset.length() <= inside:
			_draw_build_mark(_mini_marks, center + offset)
	if bird != null:
		var offset := ((Vector2(bird.global_position.x, bird.global_position.z) - _here()) * scale) \
				.rotated(player.rig.yaw)
		_draw_bird_mark(_mini_marks, center + offset.limit_length(inside))


## Marcas do mapa grande, com o norte para cima. O pássaro fora do mapa fica preso na borda.
func _draw_big_marks() -> void:
	var span := _big_units * ChunkManager.BIG_MAP_SIZE
	if _big.texture == _mini_map.texture:
		span = ChunkManager.MAP_UNITS_PER_PIXEL * ChunkManager.MAP_SIZE
	var area := Rect2(Vector2.ZERO, _big.size).grow(-6.0)
	for point: Vector3 in builder.placed_positions():
		var at := _big.size * (Vector2.ONE * 0.5 + (Vector2(point.x, point.z) - _big_center) / span)
		if area.has_point(at):
			_draw_build_mark(_big_marks, at)
	if bird != null:
		var bird_2d := Vector2(bird.global_position.x, bird.global_position.z)
		var at := _big.size * (Vector2.ONE * 0.5 + (bird_2d - _big_center) / span)
		_draw_bird_mark(_big_marks, at.clamp(area.position, area.end))


func _draw_build_mark(canvas: CanvasItem, at: Vector2) -> void:
	var rect := Rect2(at - Vector2.ONE * BUILD_SIZE * 0.5, Vector2.ONE * BUILD_SIZE)
	canvas.draw_rect(rect.grow(1.0), MARK_OUTLINE)
	canvas.draw_rect(rect, BUILD_COLOR)


func _draw_bird_mark(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_circle(at, BIRD_RADIUS + 1.5, MARK_OUTLINE)
	canvas.draw_circle(at, BIRD_RADIUS, BIRD_COLOR)
	canvas.draw_circle(at, BIRD_RADIUS * 0.4, MARK_OUTLINE)


## Item da legenda com a marca desenhada ao lado do nome.
func _legend_mark(text: String, draw_mark: Callable) -> Control:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 6)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var swatch := Control.new()
	swatch.custom_minimum_size = Vector2(14, 14)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.draw.connect(func() -> void: draw_mark.call(swatch, Vector2(7, 7)))
	item.add_child(swatch)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	item.add_child(label)
	return item


## Seta vermelha com borda branca, apontando para cima com rotação 0.
func _make_arrow() -> Control:
	var arrow := Control.new()
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(func() -> void:
		var outline := PackedVector2Array()
		for point: Vector2 in ARROW_SHAPE:
			outline.append(point * 1.45)
		arrow.draw_colored_polygon(outline, Color.WHITE)
		arrow.draw_colored_polygon(PackedVector2Array(ARROW_SHAPE), Color(1.0, 0.15, 0.12)))
	return arrow
