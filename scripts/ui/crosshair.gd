class_name Crosshair
extends CanvasLayer
## Mira no centro da tela: um ponto e quatro traços com contorno escuro, para aparecer sobre o
## céu e sobre o chão. Some na vista de cima e com o inventário aberto (quem liga e desliga é
## scripts/terrain_demo.gd).
##
## Cavando, um anel em volta mostra quanto do material já saiu para o próximo item (Digger),
## na cor dele, e some pouco depois do último golpe.

const GAP := 5.0
const LINE := 7.0
const WIDTH := 2.0
const COLOR := Color(1, 1, 1, 0.9)
const OUTLINE := Color(0, 0, 0, 0.55)
const RING_RADIUS := 19.0
const RING_WIDTH := 3.0
## Segundos que o anel fica na tela depois do último golpe, e quanto leva para sumir.
const RING_HOLD := 1.2
const RING_FADE := 0.4

var params: TerrainParams

var _mark := Control.new()
var _ring_fraction := 0.0
var _ring_color := Color.WHITE
var _ring_time := INF


func setup(terrain_params: TerrainParams) -> void:
	params = terrain_params
	layer = 3
	_mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	add_child(_mark)


func _process(delta: float) -> void:
	_mark.visible = params.i("camera_mode") != OrbitCamera.Mode.TOP_DOWN
	if _ring_time < RING_HOLD + RING_FADE:
		_ring_time += delta
		_mark.queue_redraw()


## Quanto do material já saiu para o próximo item (0 a 1), na cor dele.
func show_portion(fraction: float, color: Color) -> void:
	_ring_fraction = fraction
	_ring_color = color
	_ring_time = 0.0
	_mark.queue_redraw()


func _draw_mark() -> void:
	var center := (_mark.size * 0.5).round()
	# Contorno primeiro, mais grosso, e o branco por cima.
	for pass_color: Color in [OUTLINE, COLOR]:
		var width := WIDTH + (2.0 if pass_color == OUTLINE else 0.0)
		var grow := 1.0 if pass_color == OUTLINE else 0.0
		for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_mark.draw_line(center + direction * (GAP - grow), center + direction * (GAP + LINE + grow),
					pass_color, width)
		_mark.draw_circle(center, 1.5 + grow, pass_color)
	var alpha := 1.0 - clampf((_ring_time - RING_HOLD) / RING_FADE, 0.0, 1.0)
	if alpha <= 0.0:
		return
	# Trilho escuro inteiro e, por cima, a parte cheia, começando no topo.
	_mark.draw_arc(center, RING_RADIUS, 0.0, TAU, 48, Color(OUTLINE, OUTLINE.a * alpha),
			RING_WIDTH + 2.0, true)
	if _ring_fraction > 0.0:
		_mark.draw_arc(center, RING_RADIUS, -PI * 0.5, -PI * 0.5 + TAU * _ring_fraction,
				maxi(4, int(48 * _ring_fraction)), Color(_ring_color, alpha), RING_WIDTH, true)
