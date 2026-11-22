class_name StationPrompt
extends CanvasLayer
## Perto de uma estação de craft (a fornalha, peça da construção), mostra "E  usar fornalha" no pé
## da tela, e a tecla abre a tela do inventário com o painel da estação. Ao se afastar, a tela
## aberta pela estação fecha sozinha.
##
## A tecla é a mesma de montar (ação "mount"). O quero-quero entra na árvore depois e recebe a
## tecla primeiro: perto dele, ela monta; só quando ele não usa a tecla ela chega aqui.

## A busca de estações é uma consulta de física: poucas vezes por segundo basta.
const CHECK_INTERVAL := 0.2

var builder: Builder
var player: TestPlayer
var screen: InventoryScreen

var _box := PanelContainer.new()
var _label := Label.new()
var _near: Array = []
var _timer := 0.0


func setup(target_builder: Builder, target_player: TestPlayer, target_screen: InventoryScreen) -> void:
	builder = target_builder
	player = target_player
	screen = target_screen
	layer = 4
	var background := UiStyle.box(Color(UiStyle.PANEL, 0.7), 6)
	background.content_margin_left = 12
	background.content_margin_right = 12
	_box.add_theme_stylebox_override("panel", background)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# Acima do aviso do quero-quero (offset -120), para os dois caberem.
	_box.offset_top = -164
	_box.offset_bottom = -164
	_label.add_theme_font_size_override("font_size", 15)
	_box.add_child(_label)
	_box.visible = false
	add_child(_box)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = CHECK_INTERVAL
		_near = builder.stations_near(player.global_position) if player.mount == null else []
	if screen.station != "" and not _near.has(screen.station):
		screen.set_open(false)
	var station := _station()
	_box.visible = station != "" and not screen.is_open()
	if _box.visible:
		_label.text = "%s  usar %s" % [GameSettings.key_name("mount"),
				String(Crafting.STATIONS[station]).to_lower()]


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("mount") or screen.is_open():
		return
	var station := _station()
	if station == "":
		return
	get_viewport().set_input_as_handled()
	screen.open_station(station)


## A primeira estação perto, ou "".
func _station() -> String:
	return _near[0] if not _near.is_empty() else ""
