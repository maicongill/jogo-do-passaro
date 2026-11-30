class_name BuildThumbnails
extends Node
## Miniaturas das peças para o menu e o painel de construção: cada malha é desenhada uma vez
## numa SubViewport com mundo próprio, ao abrir o jogo, e vira uma textura.

## Todas as miniaturas ficaram prontas.
signal baked

const SIZE := 160
## De onde a câmera olha a peça: de cima, pela frente e um pouco de lado (do lado em que a
## escada começa e o telhado é baixo).
const VIEW_DIRECTION := Vector3(0.9, 0.8, -1.4)

## Peças com desenho próprio em pixel art (fontes/icones/avulsos), usado no lugar da miniatura.
const ICONS := {"chest": preload("res://textures/itens/chest.png")}

var _textures := {}
var _viewport := SubViewport.new()
var _camera := Camera3D.new()
var _view := MeshInstance3D.new()


func _ready() -> void:
	_viewport.size = Vector2i(SIZE, SIZE)
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_viewport.add_child(_camera)
	var sun := DirectionalLight3D.new()
	_viewport.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(-0.4, -1.0, 0.6), Vector3.UP)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.8, 0.92)
	environment.ambient_light_energy = 0.6
	var world := WorldEnvironment.new()
	world.environment = environment
	_viewport.add_child(world)
	_viewport.add_child(_view)
	# Sem tela (testes headless) nada é desenhado.
	if DisplayServer.get_name() != "headless":
		_bake()


## A miniatura da peça, ou null enquanto ainda não foi desenhada.
func texture(id: String, material: String) -> Texture2D:
	if ICONS.has(id):
		return ICONS[id]
	return _textures.get(_key(id, material))


static func _key(id: String, material: String) -> String:
	return "%s/%s" % [id, BuildPieces.material_of(id, material)]


func _bake() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for id: String in BuildPieces.DATA:
		var info := BuildPieces.info(id)
		var materials: Array = [info.material] if info.has("material") \
				else BuildPieces.MATERIALS.keys()
		for material: String in materials:
			var mesh := BuildPieces.mesh(id, material)
			_view.mesh = mesh
			var box := mesh.get_aabb()
			var center := box.get_center()
			_camera.size = box.size.length() * 0.82
			_camera.look_at_from_position(center + VIEW_DIRECTION.normalized() * 20.0, center,
					Vector3.UP)
			await RenderingServer.frame_post_draw
			_textures[_key(id, material)] = ImageTexture.create_from_image(
					_viewport.get_texture().get_image())
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	baked.emit()
