class_name FpsCounter
extends CanvasLayer
## FPS no canto de cima à esquerda, com a cor dizendo se está bom (verde), médio (amarelo) ou
## baixo (vermelho). O painel do desenvolvedor já mostra o FPS no mesmo canto, então a cena
## esconde este enquanto o painel está aberto.

## Atualiza poucas vezes por segundo, para o número dar para ler.
const INTERVAL := 0.25
const GOOD := 55
const OK := 30
const GOOD_COLOR := Color(0.55, 0.95, 0.5)
const OK_COLOR := Color(1.0, 0.85, 0.35)
const BAD_COLOR := Color(1.0, 0.5, 0.42)

var _label := Label.new()
var _timer := 0.0


func _init() -> void:
	layer = 3
	_label.position = Vector2(12, 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_constant_override("outline_size", 5)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	add_child(_label)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = INTERVAL
	var fps := roundi(Engine.get_frames_per_second())
	_label.text = "%d FPS" % fps
	_label.add_theme_color_override("font_color",
			GOOD_COLOR if fps >= GOOD else OK_COLOR if fps >= OK else BAD_COLOR)
