class_name StationPrompt
extends CanvasLayer
## Mirando numa estação de craft (fornalha, bancada geral, mesa de corte: peças da construção)
## ao alcance, mostra "E  usar fornalha" (ou o nome da estação) no pé da tela, e a tecla abre a
## tela do inventário com o painel da estação. A mira é a do Builder (`aimed_station`), a mesma
## do baú. Ao se afastar da estação aberta, a tela fecha sozinha.
##
## A tecla é a mesma de montar (ação "mount"). O quero-quero entra na árvore depois e recebe a
## tecla primeiro: perto dele, ela monta; só quando ele não usa a tecla ela chega aqui.

var builder: Builder
var player: TestPlayer
var screen: InventoryScreen

var _box := PanelContainer.new()
var _label := Label.new()
## A peça da estação com a tela aberta, para fechar quando o jogador se afasta.
var _open_body: Node3D = null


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


func _process(_delta: float) -> void:
	if screen.station == "":
		_open_body = null
	elif _open_body != null:
		# Com a tela aberta o Builder não mira (fica bloqueado), então nada desmonta a estação.
		assert(is_instance_valid(_open_body), "A estação aberta sumiu")
		if player.global_position.distance_to(_open_body.global_position) > Builder.STATION_KEEP:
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
	_open_body = builder.aimed_station


## A estação sob a mira, ou "".
func _station() -> String:
	return builder.station_of(builder.aimed_station) if builder.aimed_station != null else ""
