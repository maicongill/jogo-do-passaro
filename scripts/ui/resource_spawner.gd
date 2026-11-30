class_name ResourceSpawner
extends Node3D
## Ferramenta do painel do desenvolvedor: cria árvores, pedras, depósitos e o resto dos objetos do
## mundo (ChunkBuilder.Prop). Escolhido o tipo, um fantasma segue a mira (o mouse, se ele estiver
## solto); o clique de ataque cria o objeto ali, a roda gira, e o botão direito ou Esc saem.
## Fantasma verde pode, vermelho não (chão ainda sem colisão).
##
## O objeto é criado por ChunkManager.spawn_prop: quebrável como os outros, mas não fica salvo.

## Nome de cada tipo no painel, na ordem de ChunkBuilder.Prop.
const NAMES: PackedStringArray = ["Árvore", "Pinheiro", "Cacto", "Pedra", "Árvore alta",
		"Árvore larga", "Árvore torta", "Rochedo", "Grupo de pedras", "Pedrinhas",
		"Minério de ferro", "Rochedo de ferro", "Grupo de ferro", "Pedrinhas de ferro", "Fibra",
		"Argila", "Areia", "Minério de cobre", "Rochedo de cobre", "Minério de estanho",
		"Rochedo de estanho", "Sílex", "Depósito de pedra", "Menir", "Laje", "Lajes encostadas"]
## Ordem dos botões no painel, por grupo.
const GROUPS := [
	["Árvores", [ChunkBuilder.Prop.TREE, ChunkBuilder.Prop.TREE_TALL, ChunkBuilder.Prop.TREE_WIDE,
			ChunkBuilder.Prop.TREE_BENT, ChunkBuilder.Prop.PINE, ChunkBuilder.Prop.CACTUS]],
	["Pedras", [ChunkBuilder.Prop.ROCK, ChunkBuilder.Prop.ROCK_BOULDER,
			ChunkBuilder.Prop.ROCK_GROUP, ChunkBuilder.Prop.ROCK_PEBBLES,
			ChunkBuilder.Prop.ROCK_SPIRE, ChunkBuilder.Prop.ROCK_SLAB,
			ChunkBuilder.Prop.ROCK_LEANING, ChunkBuilder.Prop.FLINT]],
	["Minérios", [ChunkBuilder.Prop.ORE, ChunkBuilder.Prop.ORE_BOULDER, ChunkBuilder.Prop.ORE_GROUP,
			ChunkBuilder.Prop.ORE_PEBBLES, ChunkBuilder.Prop.COPPER,
			ChunkBuilder.Prop.COPPER_BOULDER, ChunkBuilder.Prop.TIN, ChunkBuilder.Prop.TIN_BOULDER]],
	["Depósitos e chão", [ChunkBuilder.Prop.CLAY, ChunkBuilder.Prop.SAND,
			ChunkBuilder.Prop.STONE_DEPOSIT, ChunkBuilder.Prop.FIBER]],
]
## Até onde a mira alcança, em metros.
const REACH := 80.0
const TURN_STEP := PI / 12.0
const GHOST_OK := Color(0.45, 1.0, 0.55, 0.4)
const GHOST_BAD := Color(1.0, 0.32, 0.28, 0.4)

signal kind_changed(kind: int)

var manager: ChunkManager
var player: TestPlayer
## Tipo escolhido, ou -1 sem nenhum.
var kind := -1

var _ghost := MeshInstance3D.new()
var _material := StandardMaterial3D.new()
var _turn := 0.0
var _place := Transform3D.IDENTITY
var _valid := false
var _hint := Label.new()


func setup(chunk_manager: ChunkManager, target_player: TestPlayer) -> void:
	manager = chunk_manager
	player = target_player
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.no_depth_test = true
	_ghost.material_override = _material
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	var box := PanelContainer.new()
	var background := UiStyle.box(Color(UiStyle.PANEL, 0.8), 6)
	background.content_margin_left = 12
	background.content_margin_right = 12
	box.add_theme_stylebox_override("panel", background)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.offset_top = 16
	_hint.add_theme_font_size_override("font_size", 15)
	box.add_child(_hint)
	layer.add_child(box)
	box.visible = false
	kind_changed.connect(func(_k: int) -> void: box.visible = kind >= 0)


## Escolhe o tipo a criar (-1 sai). Escolher o mesmo de novo também sai.
func choose(new_kind: int) -> void:
	kind = -1 if new_kind == kind else new_kind
	_ghost.visible = kind >= 0
	if kind >= 0:
		_ghost.mesh = manager.prop_mesh(kind)
		_hint.text = "Criando: %s   ·   clique coloca   ·   roda gira   ·   botão direito ou Esc sai" \
				% NAMES[kind]
	kind_changed.emit(kind)


## Esc sai antes de abrir o menu de pausa: esta ferramenta entra na árvore depois dele.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if kind >= 0 and key != null and key.pressed and not key.echo \
			and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		choose(-1)


## Pega o clique, a roda e o botão direito antes do golpe, da hotbar e da câmera.
func _unhandled_input(event: InputEvent) -> void:
	if kind < 0:
		return
	if event.is_action_pressed("attack"):
		get_viewport().set_input_as_handled()
		if _valid:
			var created := manager.spawn_prop(kind, _place)
			assert(created, "Chunk sem colisão com o fantasma verde")
		return
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_RIGHT:
			choose(-1)
		MOUSE_BUTTON_WHEEL_UP:
			_turn += TURN_STEP
		MOUSE_BUTTON_WHEEL_DOWN:
			_turn -= TURN_STEP
		_:
			return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if kind < 0:
		return
	var hit := _aim()
	_valid = not hit.is_empty() and manager.ground_ready(hit.position.x, hit.position.z)
	_ghost.visible = not hit.is_empty()
	if hit.is_empty():
		return
	var basis := Basis(Vector3.UP, _turn).scaled(Vector3.ONE * manager.prop_size(kind))
	var origin: Vector3 = hit.position
	if ChunkBuilder.is_near_only(kind):
		# Deitado no chão, como os do mundo (ChunkBuilder).
		basis = Basis(Quaternion(Vector3.UP, (hit.normal as Vector3).normalized())) * basis
	else:
		# O pé um pouco enterrado, como os do mundo.
		origin.y -= 0.15
	_place = Transform3D(basis, origin)
	_ghost.global_transform = _place
	_material.albedo_color = GHOST_OK if _valid else GHOST_BAD


## O chão sob a mira: o mouse, se estiver solto, ou o meio da tela.
func _aim() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	var screen := get_viewport().get_visible_rect().size * 0.5
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		screen = get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(screen)
	var to := from + camera.project_ray_normal(screen) * (from.distance_to(player.global_position)
			+ REACH)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)
