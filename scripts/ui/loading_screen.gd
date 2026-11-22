class_name LoadingScreen
extends CanvasLayer
## Tela de carregamento: o céu do jogo, o nome do mundo, a etapa atual e uma barra que corre.
## A tela de mundos mostra ela antes de trocar de cena (a troca trava a tela por um instante) e
## a cena do jogo mostra a mesma até o mundo estar pronto, então a passagem não pisca.
##
## No jogo, `watch` acompanha as etapas e some sozinha: primeiro os objetos (impostores), depois
## o chão com colisão embaixo do jogador.

## Depois de pronto, um instante para o jogador pousar no chão antes de mostrar o jogo.
const SETTLE_TIME := 0.3
const FADE_TIME := 0.4
const BAR_WIDTH := 320.0
const BAR_HEIGHT := 6.0
## Largura do trecho que corre na barra, em fração dela, e voltas por segundo.
const RUNNER := 0.3
const RUNNER_SPEED := 0.8

var _root := Control.new()
var _title := Label.new()
var _stage := Label.new()
var _bar := Control.new()
var _manager: ChunkManager
var _player: Node3D
var _time := 0.0
var _settle := -1.0


func _init() -> void:
	layer = 20
	# A tela de mundos chama show_world antes de entrar na árvore, e a pausa não pode pará-la.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


## Mostra a tela com o nome do mundo e a primeira etapa.
func show_world(world_name: String, stage: String) -> void:
	_title.text = world_name
	_stage.text = stage
	_root.modulate.a = 1.0
	visible = true


## Acompanha o carregamento na cena do jogo e some quando o chão embaixo do jogador está pronto.
func watch(manager: ChunkManager, player: Node3D) -> void:
	_manager = manager
	_player = player


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_bar.queue_redraw()
	if _manager == null:
		return
	if _settle >= 0.0:
		_settle -= delta
		if _settle < 0.0:
			_hide()
		return
	if _manager.impostors_baking():
		_stage.text = "Preparando árvores e pedras…"
	elif not _manager.ground_ready(_player.global_position.x, _player.global_position.z):
		_stage.text = "Gerando o terreno em volta…"
	else:
		_stage.text = "Pronto"
		_settle = SETTLE_TIME


func _hide() -> void:
	_manager = null
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(func() -> void: visible = false)



func _build() -> void:
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Segura os cliques enquanto carrega.
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var sky := TextureRect.new()
	var gradient := GradientTexture2D.new()
	gradient.gradient = Gradient.new()
	gradient.gradient.set_color(0, WorldMenu.SKY_TOP)
	gradient.gradient.set_color(1, WorldMenu.SKY_HORIZON)
	gradient.fill_to = Vector2(0, 1)
	sky.texture = gradient
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(sky)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 36)
	_title.add_theme_constant_override("outline_size", 10)
	_title.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.14, 0.8))
	column.add_child(_title)
	_bar.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	_bar.draw.connect(_draw_bar)
	var bar_center := CenterContainer.new()
	bar_center.add_child(_bar)
	column.add_child(bar_center)
	_stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE)
	_stage.add_theme_constant_override("outline_size", 6)
	_stage.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	column.add_child(_stage)


## Trilho escuro e um trecho claro que corre da esquerda para a direita: não há como saber
## quanto falta, então a barra só mostra que o jogo não travou.
func _draw_bar() -> void:
	var rect := Rect2(Vector2.ZERO, _bar.size)
	_bar.draw_style_box(UiStyle.box(Color(0.05, 0.07, 0.1, 0.6), int(BAR_HEIGHT * 0.5)), rect)
	var t := fmod(_time * RUNNER_SPEED, 1.0)
	var start := (t * (1.0 + RUNNER) - RUNNER) * rect.size.x
	var runner := Rect2(Vector2(maxf(start, 0.0), 0),
			Vector2(minf(start + RUNNER * rect.size.x, rect.size.x) - maxf(start, 0.0), rect.size.y))
	if runner.size.x > 0.0:
		_bar.draw_style_box(UiStyle.box(UiStyle.ACCENT, int(BAR_HEIGHT * 0.5)), runner)
