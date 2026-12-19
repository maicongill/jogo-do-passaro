class_name OrbitCamera
extends Node3D
## Câmera do jogador de teste. Segure o botão direito para girar e, para o zoom, a roda com a
## tecla da ação "zoom_modifier" (Alt) segura. A roda sozinha troca o espaço da hotbar.
## Fora do arrasto o mouse fica livre para mexer no menu. Com `mouse_locked` o cursor fica
## preso e o mouse gira a câmera o tempo todo.

enum Mode { THIRD_PERSON, FIRST_PERSON, TOP_DOWN }

const MIN_PITCH := -1.45
const MAX_PITCH := 1.45
const ZOOM_STEP := 1.12
## Altura dos olhos em primeira pessoa, a partir do centro do jogador (a cápsula tem 1,8 m). A
## altura do alvo ("camera_height") vale na terceira pessoa e montado.
const EYE_HEIGHT := 0.7
## No túnel, distância que a câmera guarda da parede, em metros.
const WALL_MARGIN := 0.3

var params: TerrainParams
## Terreno do mundo. Nulo na cena de teste do desenvolvedor, onde o chão é o plano em y = 0.
var manager: ChunkManager
var target: TestPlayer
var yaw := 0.0
var pitch := -0.35
var mouse_locked := false

var _pivot := Vector3.ZERO
var _was_locked := false
@onready var _camera: Camera3D = $Camera3D


## A câmera anda em `_process`, a cada frame desenhado, e não nos passos da física: a
## interpolação da física (project.godot) fica desligada nela.
func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func snap() -> void:
	_pivot = _target_point()


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_RIGHT when not mouse_locked:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if button.pressed \
						else Input.MOUSE_MODE_VISIBLE
			MOUSE_BUTTON_WHEEL_UP:
				if _wheel_is_mine(button):
					_zoom(1.0 / ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				if _wheel_is_mine(button):
					_zoom(ZOOM_STEP)
		return
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var speed := params.f("camera_sensitivity") * 0.01
		yaw -= motion.relative.x * speed
		pitch = clampf(pitch - motion.relative.y * speed, MIN_PITCH, MAX_PITCH)


## A roda gera um evento ao apertar e outro ao soltar: só o primeiro conta. Só com a tecla do
## zoom segura, porque a roda sozinha é da hotbar. E com o mouse em cima do menu ou do mapa a
## roda é deles.
func _wheel_is_mine(button: InputEventMouseButton) -> bool:
	return button.pressed and Input.is_action_pressed("zoom_modifier") \
			and get_viewport().gui_get_hovered_control() == null


func _zoom(factor: float) -> void:
	params.set_value("camera_distance", clampf(params.f("camera_distance") * factor, 2.0, 400.0))


## O jogador anda nos passos da física; a posição interpolada é onde ele está desenhado
## neste frame. Seguir a posição da física fazia a câmera andar aos trancos com o FPS acima
## de 60.
func _target_point() -> Vector3:
	return target.get_global_transform_interpolated().origin + Vector3.UP * params.f("camera_height")


## Recaptura a cada frame porque o menu de pausa solta o cursor ao abrir. Ao destravar,
## devolve o cursor uma vez só, sem atrapalhar o arrasto com o botão direito.
func _apply_mouse_lock() -> void:
	if mouse_locked and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif not mouse_locked and _was_locked:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_was_locked = mouse_locked


func _process(delta: float) -> void:
	if target == null:
		return
	_apply_mouse_lock()
	_camera.fov = params.f("camera_fov")
	_camera.far = params.f("camera_far")
	_pivot = _pivot.lerp(_target_point(), minf(params.f("camera_smooth") * delta, 1.0))
	var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var distance := params.f("camera_distance")
	target.show_body(params.i("camera_mode") != Mode.FIRST_PERSON)
	match params.i("camera_mode"):
		Mode.FIRST_PERSON:
			# Montado, a altura dos olhos ficaria com o pescoço da montaria na frente.
			var eye := _target_point() if target.mount != null else \
					target.get_global_transform_interpolated().origin + Vector3.UP * EYE_HEIGHT
			_camera.global_transform = Transform3D(look, eye)
		Mode.TOP_DOWN:
			var above := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)
			_camera.global_transform = Transform3D(above, _pivot + Vector3.UP * distance * 4.0)
		_:
			# A câmera e o ponto para onde ela olha vão juntos para a esquerda: o jogador fica à
			# direita do centro e a mira (scripts/ui/crosshair.gd) não cai em cima dele.
			var aim := _pivot - look.x * distance * params.f("camera_shoulder")
			var position_3d := aim + look.z * distance
			if _in_dug_column():
				# Num buraco ou túnel cavado, as paredes ficariam entre a câmera e o jogador (e a
				# câmera podia parar dentro da terra, vendo o chão por baixo): ela chega perto até
				# não ter parede no meio.
				var head := target.get_global_transform_interpolated().origin \
						+ Vector3.UP * EYE_HEIGHT
				# Só aproxima na mesma linha: a direção do olhar não muda (e a câmera pode chegar
				# até o ponto de mira, onde não daria para olhar para ele).
				aim = _clear_of_walls(head, aim)
				_camera.global_transform = Transform3D(look, _clear_of_walls(aim, position_3d))
				return
			var ground := 0.0 if manager == null else maxf(
					manager.height_at(position_3d.x, position_3d.z), manager.world.sea_level)
			position_3d.y = maxf(position_3d.y, ground + 0.8)
			_camera.global_transform = Transform3D(Basis.IDENTITY, position_3d) \
					.looking_at(aim, Vector3.UP)


## O jogador está numa coluna cavada (buraco, poço ou túnel)?
func _in_dug_column() -> bool:
	if manager == null:
		return false
	var at := target.global_position
	return manager.sculpt.is_sculpted(at.x, at.z)


## O ponto entre `from` e `wanted` mais perto de `wanted` sem parede no meio.
func _clear_of_walls(from: Vector3, wanted: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(from, wanted, 1, [target.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return wanted
	var toward := wanted - from
	var reach := maxf(from.distance_to(hit.position) - WALL_MARGIN, 0.0)
	return from + toward.normalized() * minf(reach, toward.length())
