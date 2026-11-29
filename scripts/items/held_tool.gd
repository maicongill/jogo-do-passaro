class_name HeldTool
extends Node3D
## Modelo da ferramenta escolhida na hotbar, ao lado do jogador (que ainda é uma cápsula, sem
## mão) ou, em primeira pessoa, preso à câmera. Item sem modelo em MODELS não mostra nada.
## `swing` anima um golpe; quem chama é a cena, pelos sinais do Harvester e do Builder.

## Id do item -> modelo. Cabo em pé no Y, ponta de baixo na origem, cabeça abrindo para +X
## (como em fontes/picareta_madeira/LEIAME.md e fontes/machado_pedra/).
const MODELS := {
	"stone_axe": preload("res://models/machado_pedra.glb"),
	"stone_pickaxe": preload("res://models/picareta_pedra.glb"),
}
const SHADER := preload("res://shaders/held_tool.gdshader")
## Fim do nome da peça no glb -> rampa do shader.
const RAMPS := {"Cabo": 0, "Cabeca": 1, "Lamina": 1, "Amarra": 2, "Pedra": 3}
## Onde a mão segura o cabo, no modelo.
const GRIP := Vector3(0.0, 0.12, 0.0)
## A mão em relação ao centro do jogador: à direita e um pouco à frente (-Z).
const HAND := Vector3(0.66, 0.0, -0.15)
## Maior que o modelo (0,6 m), para dar para ver na câmera de terceira pessoa.
const SIZE := 1.6
## A mão em relação à câmera e o tamanho, em primeira pessoa.
const VIEW_HAND := Vector3(0.42, -0.38, -0.75)
const VIEW_SIZE := 1.0
const VIEW_TURN := 125.0
## Em primeira pessoa o golpe tomba menos e sobe um pouco, para não sumir atrás da hotbar.
const VIEW_STRIKE_LEAN := 72.0
const VIEW_STRIKE_REACH := Vector3(-0.28, 0.12, -0.15)
## O golpe desce rápido (o dano já conta no clique) e volta devagar, em segundos. Tudo menor que
## o intervalo entre golpes (Harvester.SWING_TIME).
const STRIKE_TIME := 0.09
const RETURN_TIME := 0.24
## No fim do golpe: quanto tomba, para onde a cabeça aponta e quanto a mão avança.
const STRIKE_LEAN := 105.0
const STRIKE_TURN := 90.0
const STRIKE_REACH := Vector3(-0.15, 0.0, -0.25)
## Quanto a ferramenta tomba para a frente, em graus.
const LEAN := 25.0
## Para onde a cabeça aponta, em graus: 90 é bem à frente. Um pouco para fora, senão a câmera
## de costas vê só o fio dela.
const TURN := 40.0

var inventory: Inventory
var params: TerrainParams
var player: Node3D
var camera: Camera3D

var _shown := ""
var _model: Node3D = null
var _swing: Tween = null
var _amount := 0.0


func setup(target_inventory: Inventory, terrain_params: TerrainParams, target_player: Node3D,
		target_camera: Camera3D) -> void:
	inventory = target_inventory
	params = terrain_params
	player = target_player
	camera = target_camera
	params.changed.connect(func(key: String, _scope: int) -> void:
		if key == "camera_mode":
			_place())
	# O golpe anima por quadro desenhado, e não nos passos da física.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_place()
	inventory.changed.connect(_refresh)
	inventory.selected_changed.connect(func(_k: int) -> void: _refresh())
	_refresh()


func swing() -> void:
	if _model == null:
		return
	if _swing != null:
		_swing.kill()
	_swing = create_tween()
	_swing.tween_method(_pose, 0.0, 1.0, STRIKE_TIME).set_ease(Tween.EASE_IN) \
			.set_trans(Tween.TRANS_QUAD)
	_swing.tween_method(_pose, 1.0, 0.0, RETURN_TIME).set_ease(Tween.EASE_IN_OUT) \
			.set_trans(Tween.TRANS_QUAD)


func _in_view() -> bool:
	return params.i("camera_mode") == OrbitCamera.Mode.FIRST_PERSON


## Na câmera em primeira pessoa, no jogador nas outras.
func _place() -> void:
	var holder: Node3D = camera if _in_view() else player
	if get_parent() != holder:
		reparent(holder, false)
	_pose(_amount)


## A ferramenta no golpe: 0 parada, 1 no fim da descida. A cabeça, que no modelo abre para +X,
## vira para a frente (-Z).
func _pose(amount: float) -> void:
	_amount = amount
	var view := _in_view()
	var lean := deg_to_rad(lerpf(LEAN, VIEW_STRIKE_LEAN if view else STRIKE_LEAN, amount))
	var turn := deg_to_rad(lerpf(VIEW_TURN if view else TURN, STRIKE_TURN, amount))
	position = VIEW_HAND + VIEW_STRIKE_REACH * amount if view else HAND + STRIKE_REACH * amount
	basis = (Basis(Vector3.RIGHT, -lean) * Basis(Vector3.UP, turn)) \
			.scaled(Vector3.ONE * (VIEW_SIZE if view else SIZE))


func _refresh() -> void:
	var id: String = inventory.selected_item().get("id", "")
	if not MODELS.has(id):
		id = ""
	if id == _shown:
		return
	_shown = id
	if _model != null:
		_model.queue_free()
		_model = null
	if id == "":
		return
	_model = MODELS[id].instantiate()
	_model.position = -GRIP
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var piece := part.name.get_slice("_", 1)
		assert(RAMPS.has(piece), "Peça sem rampa no modelo de %s: %s" % [id, part.name])
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("ramp", RAMPS[piece])
		part.material_override = material
	add_child(_model)
