class_name Crosshair
extends CanvasLayer
## Mira no centro da tela: um ponto e quatro traços com contorno escuro, para aparecer sobre o
## céu e sobre o chão. Some na vista de cima e com o inventário aberto (quem liga e desliga é
## scripts/terrain_demo.gd).

const GAP := 5.0
const LINE := 7.0
const WIDTH := 2.0
const COLOR := Color(1, 1, 1, 0.9)
const OUTLINE := Color(0, 0, 0, 0.55)

var params: TerrainParams

var _mark := Control.new()


func setup(terrain_params: TerrainParams) -> void:
	params = terrain_params
	layer = 3
	_mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	add_child(_mark)


func _process(_delta: float) -> void:
	_mark.visible = params.i("camera_mode") != OrbitCamera.Mode.TOP_DOWN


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
