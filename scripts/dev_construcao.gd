extends "res://scripts/dev_teste.gd"
## Cena de teste da construção (dev_construcao.tscn): o chão em grade do modo desenvolvedor, de
## 200 x 200 m, com a construção do jogo montada como no terrain_demo.gd (Builder, martelo na
## hotbar, menu de peças e painel) e o modo criativo ligado, para construir sem gastar
## material. Num canto, degraus de 1 e 2 m e uma rampa, para testar peças fora do nível do chão.
## Nada é salvo. Esc fecha o menu de peças e, sem ele, volta ao menu de mundos.

## Tecla que troca a câmera: terceira pessoa, primeira pessoa e vista de cima. No jogo isso fica
## no menu de pausa, que esta cena não tem.
const CAMERA_KEY := KEY_F5
const CAMERA_NAMES: Array[String] = ["terceira pessoa", "primeira pessoa", "vista de cima"]
## Canto dos degraus e da rampa, longe de onde o jogador nasce.
const STEPS_CORNER := Vector3(-30.0, 0.0, -30.0)

var inventory := Inventory.new()
var _builder := Builder.new()
var _held_tool := HeldTool.new()
var _thumbnails := BuildThumbnails.new()
var _build_menu := BuildMenu.new()
var _piece_hud := BuildHud.new()
var _hotbar := Hotbar.new()
var _crosshair := Crosshair.new()
var _camera_label := Label.new()


func _init() -> void:
	ground_size = 200.0


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == CAMERA_KEY:
		get_viewport().set_input_as_handled()
		params.set_value("camera_mode", (params.i("camera_mode") + 1) % CAMERA_NAMES.size())
		_camera_label.text = "Câmera: %s" % CAMERA_NAMES[params.i("camera_mode")]
		return
	super(event)


## A construção do jogo, na mesma ordem do terrain_demo.gd.
func _setup_test() -> void:
	# Depois do settings.load_and_apply, que lê o criativo do arquivo de configurações.
	Crafting.creative = true
	var left := inventory.add(Builder.HAMMER, 1)
	assert(left == 0, "O martelo não coube no inventário")
	inventory.select(0)
	_held_tool.name = "HeldTool"
	_player.add_child(_held_tool)
	_held_tool.setup(inventory, params, _player, _camera)
	_builder.name = "Builder"
	add_child(_builder)
	_builder.setup(_player, _rig, inventory, params)
	_builder.struck.connect(_held_tool.swing)
	_builder.struck.connect(_player.body.strike)
	_thumbnails.name = "BuildThumbnails"
	add_child(_thumbnails)
	# Depois do Builder: o Esc fecha o menu de peças antes de sair da cena.
	_build_menu.name = "BuildMenu"
	add_child(_build_menu)
	_build_menu.setup(_builder, inventory, _thumbnails)
	_piece_hud.name = "BuildHud"
	add_child(_piece_hud)
	_piece_hud.setup(_builder, inventory, _thumbnails)
	_hotbar.name = "Hotbar"
	add_child(_hotbar)
	_hotbar.setup(inventory)
	_crosshair.name = "Crosshair"
	add_child(_crosshair)
	_crosshair.setup(params)
	_build_menu.toggled.connect(func(open: bool) -> void: _crosshair.visible = not open)
	_build_steps()


## Degraus de 1 e 2 m e uma rampa até o de 1 m, com colisão e a mesma grade do chão.
func _build_steps() -> void:
	_add_block(STEPS_CORNER + Vector3(0.0, 0.5, 0.0), Vector3(6.0, 1.0, 6.0), 0.0)
	_add_block(STEPS_CORNER + Vector3(-6.0, 1.0, 0.0), Vector3(6.0, 2.0, 6.0), 0.0)
	# Rampa de 6 m subindo 1 m, encostada no degrau de 1 m pelo lado do jogador (+X).
	var run := 6.0
	var angle := atan2(1.0, run)
	var length := sqrt(run * run + 1.0)
	_add_block(STEPS_CORNER + Vector3(3.0 + run * 0.5, 0.5 - 0.1 * cos(angle), 0.0),
			Vector3(length, 0.2, 6.0), -angle)


func _add_block(center: Vector3, size: Vector3, tilt: float) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = grid_material
	var body := StaticBody3D.new()
	body.position = center
	body.rotation.z = tilt
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	add_child(body)


func _build_hud() -> void:
	super()
	# Modo da câmera num canto, no mesmo painel escuro da faixa, para ler em cima do céu.
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = UiStyle.make_theme()
	var box := UiStyle.box(UiStyle.PANEL, 6)
	box.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", box)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	layer.add_child(panel)
	_camera_label.text = "Câmera: %s" % CAMERA_NAMES[params.i("camera_mode")]
	_camera_label.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_camera_label.add_theme_font_size_override("font_size", UiStyle.FONT_SIZE - 2)
	panel.add_child(_camera_label)


func _process(_delta: float) -> void:
	# Como no jogo: em primeira pessoa o mouse trava; com o menu de peças aberto ele fica livre.
	var first_person := params.i("camera_mode") == OrbitCamera.Mode.FIRST_PERSON
	_rig.mouse_locked = (settings.mouse_lock or first_person) and not _build_menu.is_open()
	_builder.blocked = _build_menu.is_open()


func _hud_title() -> String:
	return "Teste da construção"


func _hud_hint() -> String:
	return "Grade de 1 m  ·  %s peças  ·  %s girar  ·  %s desmontar  ·  F5 câmera  ·  " \
			% [GameSettings.key_name("build_menu"), GameSettings.key_name("build_rotate"),
			GameSettings.key_name("build_remove")] + "Esc volta aos mundos"
