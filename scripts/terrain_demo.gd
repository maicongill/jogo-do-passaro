extends Node3D
## Cena de teste do terreno: liga parâmetros, chunks, jogador, câmera, menu e ambiente.

const SKY_TOP := Color(0.28, 0.56, 0.86)
const SKY_HORIZON := Color(0.74, 0.88, 0.94)

var params := TerrainParams.new()

@onready var _manager: ChunkManager = $ChunkManager
@onready var _player: TestPlayer = $Player
@onready var _rig: OrbitCamera = $CameraRig
@onready var _panel: ControlPanel = $ControlPanel
@onready var _sun: DirectionalLight3D = $Sun
@onready var _environment: WorldEnvironment = $WorldEnvironment
@onready var _camera: Camera3D = $CameraRig/Camera3D


func _ready() -> void:
	# Sem arquivo salvo, continua com os valores padrão.
	params.load_from_disk()
	_build_environment()
	_manager.setup(params, _player)
	_player.params = params
	_player.manager = _manager
	_player.rig = _rig
	_rig.params = params
	_rig.manager = _manager
	_rig.target = _player
	_player.place_at_spawn()
	_rig.snap()
	_panel.setup(params, _manager, _player)
	params.changed.connect(_on_param_changed)
	_apply_visuals()


func _on_param_changed(_key: String, scope: int) -> void:
	match scope:
		TerrainParams.Scope.WORLD:
			_manager.request_regen(false)
		TerrainParams.Scope.RESET:
			_manager.request_regen(true)
		TerrainParams.Scope.STREAM:
			_manager.refresh_streaming()
			_apply_visuals()
		TerrainParams.Scope.VISUAL:
			_manager.apply_visuals()
			_apply_visuals()


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = SKY_TOP
	sky_material.sky_horizon_color = SKY_HORIZON
	sky_material.ground_bottom_color = SKY_HORIZON
	sky_material.ground_horizon_color = SKY_HORIZON
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.8, 0.92)
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = SKY_HORIZON
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0
	environment.fog_depth_curve = 1.0
	_environment.environment = environment


func _apply_visuals() -> void:
	_sun.rotation_degrees = Vector3(-params.f("sun_height"), params.f("sun_angle"), 0.0)
	_sun.light_energy = params.f("sun_energy")
	_sun.directional_shadow_max_distance = params.f("shadow_distance")
	var environment := _environment.environment
	environment.ambient_light_energy = params.f("ambient")
	environment.fog_enabled = params.b("fog_on")


## A névoa esconde a borda do que foi carregado. Ela é medida a partir da câmera, então a
## altitude entra na conta para a vista do alto não ficar toda branca.
func _process(_delta: float) -> void:
	var view := _manager.view_distance() + maxf(_camera.global_position.y, 0.0)
	var environment := _environment.environment
	environment.fog_depth_begin = view * params.f("fog_start")
	environment.fog_depth_end = view * 0.95
