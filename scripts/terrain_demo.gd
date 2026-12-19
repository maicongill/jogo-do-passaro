extends Node3D
## Cena de teste do terreno: liga parâmetros, chunks, jogador, câmera, menu e ambiente.

const SKY_TOP := Color(0.28, 0.56, 0.86)
const SKY_HORIZON := Color(0.74, 0.88, 0.94)

const OUTLINE_PRIORITY := -1
## O quero-quero nasce a esta distância do jogador.
const BIRD_SPAWN_DISTANCE := 12.0
var params := TerrainParams.new()
var settings := GameSettings.new()

@onready var _manager: ChunkManager = $ChunkManager
@onready var _player: TestPlayer = $Player
@onready var _rig: OrbitCamera = $CameraRig
@onready var _panel: ControlPanel = $ControlPanel
@onready var _sun: DirectionalLight3D = $Sun
@onready var _environment: WorldEnvironment = $WorldEnvironment
@onready var _camera: Camera3D = $CameraRig/Camera3D
var _pause_menu := PauseMenu.new()
var _loading := LoadingScreen.new()
var _inventory_screen := InventoryScreen.new()
var _hotbar := Hotbar.new()
var _crosshair := Crosshair.new()
var _fps := FpsCounter.new()
var _station_prompt := StationPrompt.new()
var _chest_screen := ChestScreen.new()
var _map_screen := MapScreen.new()
## Criar objetos do mundo pelo painel do desenvolvedor.
var _spawner := ResourceSpawner.new()
## Inventário do jogador; a interface lê daqui.
var inventory := Inventory.new()
var _harvester := Harvester.new()
var _held_tool := HeldTool.new()
## O mundo aberto e o save dele (sessão Logística). O menu de mundos escolhe qual.
var world := WorldSession.new()
## Construção do jogador com o martelo (sessão Construção).
var _builder := Builder.new()
var _build_thumbnails := BuildThumbnails.new()
var _build_menu := BuildMenu.new()
## Nuvens 3D; com o tipo de nuvem plana ficam escondidas.
var _cloud_meshes := CloudMeshes.new()
var _build_hud := BuildHud.new()
## Cavar com a pá e aterrar com terra (edição do terreno).
var _digger := Digger.new()
## Torres e outras estruturas do mundo (sessão Estruturas).
var _structures := StructureManager.new()
var _outline := MeshInstance3D.new()
var _outline_material := ShaderMaterial.new()
var _sky_material := ShaderMaterial.new()


func _ready() -> void:
	# Sem arquivo salvo, continua com os valores padrão.
	params.load_from_disk()
	# Depois dos parâmetros, porque as configurações do jogador valem por cima deles, e antes
	# de tudo que lê teclas.
	settings.load_and_apply(params)
	world.name = "World"
	add_child(world)
	# Antes do terreno: a seed vem do mundo, e o que foi quebrado não pode nascer.
	world.open(params)
	world.add_section("terreno", _manager.save_state, _manager.load_state)
	world.add_section("inventario", inventory.save_state, inventory.load_state)
	_build_environment()
	add_child(_cloud_meshes)
	_cloud_meshes.setup(params, SKY_HORIZON)
	_build_outline()
	_manager.setup(params, _player)
	_structures.name = "Structures"
	add_child(_structures)
	_structures.setup(_manager)
	_player.params = params
	_player.manager = _manager
	_player.rig = _rig
	_rig.params = params
	_rig.manager = _manager
	_rig.target = _player
	_player.place_at_spawn()
	world.add_section("jogador", _player.save_state, _player.load_state)
	_harvester.name = "Harvester"
	add_child(_harvester)
	_harvester.setup(_player, _manager, inventory)
	_held_tool.name = "HeldTool"
	_player.add_child(_held_tool)
	_held_tool.setup(inventory, params, _player, _camera)
	_harvester.swung.connect(_held_tool.swing)
	_harvester.swung.connect(_player.body.strike)
	# Depois do Harvester: com o martelo na mão, o clique de ataque é do Builder.
	_builder.name = "Builder"
	add_child(_builder)
	_builder.setup(_player, _rig, inventory, params)
	_builder.struck.connect(_held_tool.swing)
	_builder.struck.connect(_player.body.strike)
	world.add_section("construcao", _builder.save_state, _builder.load_state)
	# Depois do Builder: mirando o chão com a pá ou a terra, o clique é daqui; mirando uma peça,
	# segue para ele.
	_digger.name = "Digger"
	add_child(_digger)
	_digger.setup(_player, _manager, inventory, params)
	_digger.swung.connect(_held_tool.swing)
	_digger.swung.connect(_player.body.strike)
	world.add_section("terreno_editado", _manager.sculpt.save_state, _manager.sculpt.load_state)
	_build_thumbnails.name = "BuildThumbnails"
	add_child(_build_thumbnails)
	_rig.snap()
	# Antes do painel, que monta os botões dele. Só entra na árvore no fim do _ready.
	_spawner.name = "ResourceSpawner"
	_spawner.setup(_manager, _player)
	_panel.spawner = _spawner
	_panel.settings = settings
	_panel.setup(params, _manager, _player)
	_panel.set_dev_mode(settings.dev_mode)
	settings.dev_mode_changed.connect(_panel.set_dev_mode)
	settings.bindings_changed.connect(_panel.refresh_keys_help)
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.setup(settings, params, world)
	# Depois do menu de pausa: o Esc passa primeiro pelo inventário e fecha ele.
	_inventory_screen.name = "InventoryScreen"
	add_child(_inventory_screen)
	_inventory_screen.setup(inventory)
	# Antes do quero-quero (_spawn_bird): perto dele a tecla monta, e só chega aqui se ele não a usar.
	_station_prompt.name = "StationPrompt"
	add_child(_station_prompt)
	_station_prompt.setup(_builder, _player, _inventory_screen)
	_harvester.needs_tool.connect(_inventory_screen.show_needs_tool)
	_digger.needs_tool.connect(_inventory_screen.show_needs_tool)
	_digger.portion_changed.connect(_crosshair.show_portion)
	settings.bindings_changed.connect(_inventory_screen.refresh_hint)
	settings.creative_changed.connect(func(_on: bool) -> void: _inventory_screen.refresh_crafting())
	# Depois do inventário, pelo mesmo motivo: o Esc fecha o menu de peças antes da pausa.
	_build_menu.name = "BuildMenu"
	add_child(_build_menu)
	_build_menu.setup(_builder, inventory, _build_thumbnails)
	settings.bindings_changed.connect(_build_menu.refresh_hint)
	_build_hud.name = "BuildHud"
	add_child(_build_hud)
	_build_hud.setup(_builder, inventory, _build_thumbnails)
	settings.bindings_changed.connect(_build_hud.refresh_keys)
	_hotbar.name = "Hotbar"
	add_child(_hotbar)
	_hotbar.setup(inventory)
	# A tela do inventário já tem a linha da hotbar: a do pé da tela e a mira somem enquanto ela
	# está aberta.
	_fps.name = "FpsCounter"
	add_child(_fps)
	_crosshair.name = "Crosshair"
	add_child(_crosshair)
	_crosshair.setup(params)
	_inventory_screen.toggled.connect(func(open: bool) -> void:
		_hotbar.visible = not open
		_crosshair.visible = not open)
	_build_menu.toggled.connect(func(open: bool) -> void: _crosshair.visible = not open)
	# Depois do inventário e do menu de pausa: o Esc e a tecla do inventário fecham o baú primeiro.
	# Depois do menu de pausa, pelo mesmo motivo: o Esc fecha o mapa antes.
	_map_screen.name = "MapScreen"
	add_child(_map_screen)
	_map_screen.setup(_manager, _player, _builder)
	_map_screen.toggled.connect(func(open: bool) -> void:
		_hotbar.visible = not open
		_crosshair.visible = not open)
	_chest_screen.name = "ChestScreen"
	add_child(_chest_screen)
	_chest_screen.setup(_builder, inventory)
	_chest_screen.toggled.connect(func(open: bool) -> void:
		_hotbar.visible = not open
		_crosshair.visible = not open)
	_spawn_bird()
	# Por último: o clique, a roda e o Esc chegam primeiro nele que no Harvester, no Builder, na
	# hotbar e no menu de pausa.
	add_child(_spawner)
	_map_screen.bird = get_node("QueroQuero")
	params.changed.connect(_on_param_changed)
	_apply_visuals()
	# Cobre o jogo até os objetos e o chão em volta do jogador estarem prontos.
	_loading.name = "LoadingScreen"
	add_child(_loading)
	_loading.show_world(world.world_name, "Abrindo o mundo…")
	_loading.watch(_manager, _player)


## Por enquanto um quero-quero só, em terra firme ao lado do ponto de início do jogador.
func _spawn_bird() -> void:
	var bird := QueroQuero.new()
	bird.name = "QueroQuero"
	bird.setup(_manager, _player, _rig, params)
	# O gerador do terreno; `world` é o save do mundo aberto.
	var gen := _manager.world
	var spawn := gen.find_spawn()
	var point := Vector2.INF
	for step in 8:
		var candidate := spawn + Vector2.from_angle(step * TAU / 8.0) * BIRD_SPAWN_DISTANCE
		if gen.base_height(candidate.x, candidate.y) > gen.sea_level:
			point = candidate
			break
	assert(point != Vector2.INF, "Sem terra firme em volta do início para o quero-quero")
	bird.position = Vector3(point.x, gen.base_height(point.x, point.y), point.y)
	add_child(bird)
	world.add_section("quero_quero", bird.save_state, bird.load_state)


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
	_sky_material.shader = preload("res://shaders/sky_anime.gdshader")
	_sky_material.set_shader_parameter("top_color", SKY_TOP)
	_sky_material.set_shader_parameter("horizon_color", SKY_HORIZON)
	var sky := Sky.new()
	sky.sky_material = _sky_material
	# O reflexo só leva o degradê (as nuvens ficam fora dele), então não precisa ser grande.
	sky.radiance_size = Sky.RADIANCE_SIZE_64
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


## Contorno dos objetos em pós-processamento: um quadrado preso à câmera cobre a tela e lê
## profundidade e normal. O AABB enorme impede que ele seja descartado pelo frustum.
func _build_outline() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_outline_material.shader = preload("res://shaders/outline_post.gdshader")
	# Antes da água e das outras transparências: o contorno lê a tela de antes delas, então
	# depois delas ele riscaria o fundo do mar por cima da superfície.
	_outline_material.render_priority = OUTLINE_PRIORITY
	quad.material = _outline_material
	_outline.name = "Contorno"
	_outline.mesh = quad
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.extra_cull_margin = 16384.0
	_camera.add_child(_outline)


func _apply_visuals() -> void:
	_sun.rotation_degrees = Vector3(-params.f("sun_height"), params.f("sun_angle"), 0.0)
	_sun.light_energy = params.f("sun_energy")
	_sun.directional_shadow_max_distance = params.f("shadow_distance")
	var environment := _environment.environment
	environment.ambient_light_energy = params.f("ambient")
	environment.fog_enabled = params.b("fog_on")
	_apply_clouds()
	# Espessura 0 desliga o contorno inteiro, e o custo de ler a tela some junto.
	var outline_width := params.f("outline_width")
	_outline.visible = outline_width > 0.0
	_outline_material.set_shader_parameter("width_px", outline_width)
	_outline_material.set_shader_parameter("skip_vegetation", not params.b("outline_vegetation"))


## Formato das nuvens em globais, porque o céu e a sombra no chão leem os mesmos valores
## (shaders/clouds.gdshaderinc). A pintura só existe no céu, então vai no material dele.
func _apply_clouds() -> void:
	for key: String in ["cloud_coverage", "cloud_speed", "cloud_size", "cloud_height",
			"cloud_softness", "cloud_variation", "cloud_shadow_size"]:
		RenderingServer.global_shader_parameter_set(key, params.f(key))
	RenderingServer.global_shader_parameter_set("cloud_shadows", params.b("cloud_shadows"))
	RenderingServer.global_shader_parameter_set("cloud_layer_weights", Vector3(
			params.f("cloud_weight_big"), params.f("cloud_weight_medium"),
			params.f("cloud_weight_small")))
	RenderingServer.global_shader_parameter_set("cloud_layer_scales", Vector2(
			params.f("cloud_scale_medium"), params.f("cloud_scale_small")))
	for key: String in ["cloud_color_light", "cloud_color_base", "cloud_color_half",
			"cloud_color_shadow"]:
		_sky_material.set_shader_parameter(key, params.c(key))
	for key: String in ["cloud_band_light", "cloud_band_base", "cloud_band_half",
			"cloud_band_soft", "cloud_light_offset", "cloud_light_contrast", "cloud_core_dark",
			"cloud_noise_amount", "cloud_noise_scale"]:
		_sky_material.set_shader_parameter(key, params.f(key))
	_sky_material.set_shader_parameter("show_layer", params.i("cloud_mode") == 0)
	_cloud_meshes.apply(_sun.global_transform.basis.z)


## A névoa esconde a borda do que foi carregado. Ela é medida a partir da câmera, então a
## altitude entra na conta para a vista do alto não ficar toda branca.
func _process(_delta: float) -> void:
	# O painel do desenvolvedor já mostra o FPS no mesmo canto.
	_fps.visible = not _panel.is_open()
	# Com o painel do desenvolvedor, o inventário ou o baú aberto o mouse fica livre para clicar.
	# Em primeira pessoa ele trava sempre, mesmo com a opção do menu desligada.
	var first_person := params.i("camera_mode") == OrbitCamera.Mode.FIRST_PERSON
	_rig.mouse_locked = (settings.mouse_lock or first_person) and not _panel.is_open() \
			and not _inventory_screen.is_open() and not _build_menu.is_open() \
			and not _chest_screen.is_open() and not _map_screen.is_open()
	_builder.blocked = _inventory_screen.is_open() or _build_menu.is_open() \
			or _chest_screen.is_open() or _map_screen.is_open()
	_build_hud.left_inset = ControlPanel.WIDTH if _panel.is_open() else 0.0
	_hotbar.set_left_inset(ControlPanel.WIDTH if _panel.is_open() else 0.0)
	var view := _manager.view_distance() + maxf(_camera.global_position.y, 0.0)
	var environment := _environment.environment
	environment.fog_depth_begin = view * params.f("fog_start")
	environment.fog_depth_end = view * 0.95
