class_name TerrainParams
extends RefCounted
## Todos os parâmetros ajustáveis. O menu lateral é montado a partir de schema(),
## então um parâmetro novo só precisa de uma linha aqui.

signal changed(key: String, scope: int)

## O que precisa acontecer quando o valor muda.
enum Scope {
	WORLD,  ## Regera os chunks mantendo os atuais na tela até os novos ficarem prontos.
	RESET,  ## A geometria do chunk mudou: descarta tudo.
	STREAM,  ## Só muda o carregamento.
	VISUAL,  ## Aplicado na hora em materiais, luz e ambiente.
	LIVE,  ## Lido a cada frame por quem usa (jogador e câmera).
}

const SAVE_PATH := "user://terreno_parametros.cfg"

var values: Dictionary = {}


func _init() -> void:
	reset()


func reset() -> void:
	for entry: Dictionary in schema():
		values[entry.key] = entry.default


func set_value(key: String, value: Variant) -> void:
	if values.get(key) == value:
		return
	values[key] = value
	for entry: Dictionary in schema():
		if entry.key == key:
			changed.emit(key, entry.scope)
			return


func f(key: String) -> float:
	return float(values[key])


func i(key: String) -> int:
	return int(values[key])


func b(key: String) -> bool:
	return bool(values[key])


func c(key: String) -> Color:
	return values[key]


func save_to_disk() -> void:
	var config := ConfigFile.new()
	for key: String in values:
		config.set_value("terreno", key, values[key])
	config.save(SAVE_PATH)


func load_from_disk() -> bool:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return false
	for key: String in values:
		values[key] = config.get_value("terreno", key, values[key])
	return true


static func _num(group: String, key: String, label: String, default: float, min_value: float,
		max_value: float, step: float, scope: int) -> Dictionary:
	return {
		"group": group, "key": key, "label": label, "default": default,
		"min": min_value, "max": max_value, "step": step, "scope": scope,
	}


static func _flag(group: String, key: String, label: String, default: bool, scope: int) -> Dictionary:
	return {"group": group, "key": key, "label": label, "default": default, "scope": scope}


static func _color(group: String, key: String, label: String, default: Color, scope: int) -> Dictionary:
	return {"group": group, "key": key, "label": label, "default": default, "scope": scope}


static func _choice(group: String, key: String, label: String, default: int,
		options: PackedStringArray, scope: int) -> Dictionary:
	return {
		"group": group, "key": key, "label": label, "default": default,
		"options": options, "scope": scope,
	}


## O grupo aceita um nível de submenu: "Relevo/Montanha".
static func schema() -> Array[Dictionary]:
	var w := Scope.WORLD
	var v := Scope.VISUAL
	var l := Scope.LIVE
	var s := Scope.STREAM
	var r := Scope.RESET
	var g := "Mundo/Geração"
	var list: Array[Dictionary] = [
		_num(g, "seed", "Seed", 1337, 0, 999999, 1, w),
		# Escolhido ao criar o mundo e gravado no save dele (WorldSession).
		_choice(g, "terrain_type", "Tipo de terreno", 0, ["Normal", "Plano"], w),
		_num(g, "chunk_size", "Tamanho do chunk", 64, 32, 128, 16, r),
		_choice(g, "chunk_res", "Quadrados por lado", 1, ["16", "32", "64"], r),
	]
	g = "Mundo/Carregamento"
	list.append_array([
		_num(g, "load_radius", "Raio de carregamento", 24, 2, 48, 1, s),
		_num(g, "unload_margin", "Margem de descarte", 2, 1, 6, 1, s),
		_num(g, "max_jobs", "Threads de geração", 3, 1, 8, 1, s),
		_num(g, "apply_per_frame", "Chunks aplicados por frame", 4, 1, 16, 1, s),
		_num(g, "terrain_lod_mid", "Detalhe total do chão até (m)", 400, 192, 3200, 16, s),
		_num(g, "terrain_lod_low", "Detalhe médio do chão até (m)", 800, 256, 3200, 16, s),
	])
	g = "Perlin noise/Ruído do relevo"
	list.append_array([
		_num(g, "noise_scale", "Escala do relevo", 1.0, 0.25, 4.0, 0.05, w),
		_num(g, "octaves", "Oitavas", 4, 1, 8, 1, w),
		_num(g, "lacunarity", "Lacunaridade", 2.0, 1.2, 3.5, 0.05, w),
		_num(g, "gain", "Ganho", 0.5, 0.2, 0.8, 0.01, w),
	])
	g = "Perlin noise/Bordas dos biomas"
	list.append_array([
		_num(g, "warp_amp", "Distorção das bordas", 170, 0, 2000, 5, w),
		_num(g, "warp_freq", "Frequência da distorção", 0.0035, 0.0005, 0.02, 0.0005, w),
	])
	g = "Biomas/Regiões"
	list.append_array([
		_num(g, "biome_size", "Tamanho das regiões", 460, 200, 6000, 10, w),
		_num(g, "biome_blend", "Largura da transição", 150, 20, 1500, 5, w),
		_num(g, "site_jitter", "Irregularidade", 0.8, 0.0, 0.95, 0.05, w),
		_num(g, "climate_freq", "Frequência do clima", 0.0006, 0.0001, 0.003, 0.0001, w),
	])
	g = "Biomas/Quantidade de cada bioma"
	list.append_array([
		_num(g, "w_plains", "Planície", 1.0, 0.0, 2.0, 0.05, w),
		_num(g, "w_forest", "Floresta", 1.0, 0.0, 2.0, 0.05, w),
		_num(g, "w_mountain", "Montanha", 1.0, 0.0, 2.0, 0.05, w),
		_num(g, "w_sea", "Mar", 1.0, 0.0, 2.0, 0.05, w),
		_num(g, "w_desert", "Deserto", 1.0, 0.0, 2.0, 0.05, w),
	])
	g = "Biomas/Tamanho de cada bioma"
	list.append_array([
		_num(g, "size_plains", "Planície", 1.0, 0.25, 10.0, 0.05, w),
		_num(g, "size_forest", "Floresta", 1.0, 0.25, 10.0, 0.05, w),
		_num(g, "size_mountain", "Montanha", 1.0, 0.25, 10.0, 0.05, w),
		_num(g, "size_sea", "Mar", 1.0, 0.25, 10.0, 0.05, w),
		_num(g, "size_desert", "Deserto", 1.0, 0.25, 10.0, 0.05, w),
	])
	g = "Sinergia entre biomas"
	list.append(_num(g, "synergy", "Força da sinergia", 1.2, 0.0, 3.0, 0.05, w))
	g = "Sinergia entre biomas/Deserto"
	list.append_array([
		_num(g, "aff_des_sea", "Deserto + Mar", 1.0, 0.0, 1.0, 0.05, w),
		_num(g, "aff_des_pla", "Deserto + Planície", 1.0, 0.0, 1.0, 0.05, w),
		_num(g, "aff_des_for", "Deserto + Floresta", 0.6, 0.0, 1.0, 0.05, w),
		_num(g, "aff_des_mou", "Deserto + Montanha", 0.0, 0.0, 1.0, 0.05, w),
	])
	g = "Sinergia entre biomas/Montanha"
	list.append_array([
		_num(g, "aff_mou_pla", "Montanha + Planície", 1.0, 0.0, 1.0, 0.05, w),
		_num(g, "aff_mou_for", "Montanha + Floresta", 1.0, 0.0, 1.0, 0.05, w),
		_num(g, "aff_mou_sea", "Montanha + Mar", 0.6, 0.0, 1.0, 0.05, w),
	])
	g = "Sinergia entre biomas/Planície, floresta e mar"
	list.append_array([
		_num(g, "aff_pla_for", "Planície + Floresta", 0.8, 0.0, 1.0, 0.05, w),
		_num(g, "aff_pla_sea", "Planície + Mar", 0.7, 0.0, 1.0, 0.05, w),
		_num(g, "aff_for_sea", "Floresta + Mar", 0.7, 0.0, 1.0, 0.05, w),
	])
	g = "Relevo"
	list.append(_num(g, "smooth_radius", "Raio da suavização", 6, 0, 400, 2, w))
	g = "Relevo/Planície"
	list.append_array([
		_num(g, "plains_base", "Altura", 7, 1, 30, 0.5, w),
		_num(g, "plains_amp", "Desnível", 2.5, 0, 15, 0.1, w),
		_num(g, "smooth_plains", "Suavização", 0.5, 0.0, 1.0, 0.05, w),
	])
	g = "Relevo/Floresta"
	list.append_array([
		_num(g, "forest_base", "Altura", 9, 1, 30, 0.5, w),
		_num(g, "forest_amp", "Desnível", 3.5, 0, 15, 0.1, w),
		_num(g, "smooth_forest", "Suavização", 0.4, 0.0, 1.0, 0.05, w),
	])
	g = "Relevo/Montanha"
	list.append_array([
		_num(g, "mountain_base", "Base", 22, 5, 80, 1, w),
		_num(g, "mountain_amp", "Altura dos picos", 190, 30, 400, 5, w),
		_num(g, "mountain_sharp", "Agudeza", 1.9, 0.6, 4.0, 0.05, w),
		_num(g, "mountain_freq", "Frequência", 0.0028, 0.0008, 0.01, 0.0002, w),
		_num(g, "smooth_mountain", "Suavização", 0.1, 0.0, 1.0, 0.05, w),
	])
	g = "Relevo/Mar"
	list.append_array([
		_num(g, "sea_level", "Nível do mar", 0, -15, 15, 0.5, w),
		_num(g, "sea_depth", "Profundidade", 26, 6, 80, 1, w),
		_num(g, "smooth_sea", "Suavização", 0.5, 0.0, 1.0, 0.05, w),
	])
	g = "Relevo/Deserto"
	list.append_array([
		_num(g, "desert_base", "Altura", 6, 1, 30, 0.5, w),
		_num(g, "dune_amp", "Altura das dunas", 7, 0, 25, 0.5, w),
		_num(g, "dune_freq", "Frequência das dunas", 0.012, 0.002, 0.04, 0.001, w),
		_num(g, "smooth_desert", "Suavização", 0.3, 0.0, 1.0, 0.05, w),
	])
	g = "Anomalias/Morros (planície e floresta)"
	list.append_array([
		_num(g, "hill_rate", "Incidência", 0.2, 0.0, 1.0, 0.01, w),
		_num(g, "hill_size", "Tamanho", 180, 40, 1500, 10, w),
		_num(g, "hill_spread", "Variação de tamanho", 0.6, 0.0, 3.0, 0.05, w),
		_num(g, "hill_height", "Altura", 30, 2, 120, 1, w),
	])
	g = "Anomalias/Vales (montanha)"
	list.append_array([
		_num(g, "valley_rate", "Incidência", 0.25, 0.0, 1.0, 0.01, w),
		_num(g, "valley_size", "Tamanho", 260, 40, 1500, 10, w),
		_num(g, "valley_spread", "Variação de tamanho", 0.6, 0.0, 3.0, 0.05, w),
		_num(g, "valley_depth", "Profundidade", 0.85, 0.1, 1.0, 0.05, w),
	])
	g = "Anomalias/Ilhas (mar)"
	list.append_array([
		_num(g, "island_rate", "Incidência", 0.15, 0.0, 1.0, 0.01, w),
		_num(g, "island_size", "Tamanho", 220, 40, 1500, 10, w),
		_num(g, "island_spread", "Variação de tamanho", 0.6, 0.0, 3.0, 0.05, w),
		_num(g, "island_height", "Altura acima da água", 10, 1, 80, 1, w),
	])
	g = "Rios e lagos"
	list.append(_flag(g, "rivers_on", "Gerar rios", false, w))
	g = "Rios e lagos/Nascentes e rotas"
	list.append_array([
		_num(g, "river_density", "Nascentes nas montanhas", 0.9, 0.0, 1.0, 0.01, w),
		_num(g, "river_reach", "Alcance até o destino", 16, 4, 30, 1, w),
		_num(g, "river_mouths", "Fozes no litoral", 0.12, 0.01, 1.0, 0.01, w),
		_num(g, "river_min_length", "Comprimento mínimo", 3, 0, 12, 0.5, w),
		_num(g, "river_meander", "Curvas no terreno plano", 90, 0, 200, 5, w),
	])
	g = "Rios e lagos/Pesos do curso"
	list.append_array([
		_num(g, "weight_length", "Rios mais compridos", 2.0, 0.0, 4.0, 0.05, w),
		_num(g, "weight_descent", "Seguir o declive", 1.0, 0.0, 4.0, 0.05, w),
		_num(g, "weight_valley", "Evitar cristas", 1.0, 0.0, 4.0, 0.05, w),
		_num(g, "weight_chance", "Acaso", 0.4, 0.0, 2.0, 0.05, w),
	])
	g = "Rios e lagos/Ramificações"
	list.append_array([
		_num(g, "river_fork", "Chance de ramificar", 0.6, 0.0, 1.0, 0.01, w),
		_num(g, "river_fork_gap", "Diferença de nota aceita", 0.5, 0.0, 2.0, 0.05, w),
		_num(g, "river_fork_height", "Altitude máxima", 45, 5, 120, 1, w),
	])
	g = "Rios e lagos/Física e terreno"
	list.append_array([
		_num(g, "river_impact", "Interferência no terreno", 0.7, 0.0, 1.5, 0.05, w),
		_num(g, "river_follow", "Busca pelo fundo do vale", 160, 0, 300, 10, w),
		_num(g, "river_uphill", "Aversão a subidas", 0.05, 0.0, 0.5, 0.01, w),
		_num(g, "river_valley", "Largura do vale", 26, 6, 100, 1, w),
		_num(g, "river_depth_scale", "Profundidade", 1.0, 0.2, 3.0, 0.05, w),
	])
	g = "Rios e lagos/Leito"
	list.append_array([
		_num(g, "river_width_min", "Largura na nascente", 3, 1, 40, 0.5, w),
		_num(g, "river_width_max", "Largura máxima", 44, 6, 240, 1, w),
		_num(g, "river_growth", "Aumento pelo caminho", 15, 0, 80, 0.5, w),
	])
	g = "Rios e lagos/Declives e cachoeiras"
	list.append_array([
		_flag(g, "falls_on", "Gerar cachoeiras", true, w),
		_num(g, "river_slope", "Declive máximo do rio", 0.06, 0.01, 0.5, 0.01, w),
		_num(g, "fall_height", "Altura mínima da queda", 4, 2, 30, 0.5, w),
		_num(g, "fall_pool", "Profundidade do poço", 2.5, 0, 8, 0.1, w),
	])
	g = "Rios e lagos/Lagos de cachoeira"
	list.append_array([
		_flag(g, "fall_lakes_on", "Formar lagos nas quedas", true, w),
		_num(g, "fall_lake_scale", "Tamanho pela largura do rio", 3, 0.5, 8, 0.1, w),
		_num(g, "fall_lake_flat", "Desnível aceito no terreno", 5, 1, 20, 0.5, w),
	])
	g = "Rios e lagos/Lagos soltos"
	list.append_array([
		_num(g, "lake_density", "Lagos", 0.05, 0.0, 0.3, 0.01, w),
		_num(g, "lake_radius", "Raio dos lagos", 60, 20, 140, 5, w),
	])
	# Terra nas clareiras do gramado, onde a grama não cresce (terrain_color.gdshaderinc).
	g = "Terra/Onde aparece"
	list.append_array([
		_num(g, "dirt_plains", "Força na planície", 1.0, 0.0, 1.0, 0.05, v),
		_num(g, "dirt_forest", "Força na floresta e vales", 1.0, 0.0, 1.0, 0.05, v),
		_num(g, "dirt_edge", "Onde a grama tem menos de", 0.15, 0.02, 0.6, 0.01, v),
		_num(g, "dirt_softness", "Suavidade da borda", 0.6, 0.0, 1.0, 0.05, v),
	])
	g = "Terra/Aparência"
	list.append_array([
		_num(g, "dirt_size", "Tamanho da textura (m)", 6, 1, 30, 0.5, v),
		_num(g, "dirt_mix", "Quebra da repetição", 1.0, 0.0, 1.0, 0.05, v),
		_num(g, "dirt_brightness", "Brilho", 1.0, 0.4, 1.6, 0.02, v),
		_num(g, "dirt_tone", "Manchas úmidas e secas", 1.0, 0.0, 2.0, 0.05, v),
		_num(g, "dirt_tone_size", "Tamanho das manchas (m)", 25, 4, 120, 1, v),
	])
	g = "Vegetação e rochas/Densidade"
	list.append_array([
		_num(g, "prop_spacing", "Espaçamento da grade", 7, 4, 16, 0.5, w),
		_num(g, "trees_forest", "Árvores na floresta", 0.72, 0.0, 1.0, 0.01, w),
		_num(g, "trees_plains", "Árvores na planície", 0.012, 0.0, 0.3, 0.002, w),
		_num(g, "pines_mountain", "Pinheiros na montanha", 0.1, 0.0, 0.6, 0.01, w),
		_num(g, "cactus_desert", "Cactos no deserto", 0.03, 0.0, 0.3, 0.005, w),
		_num(g, "rocks", "Rochas", 0.03, 0.0, 0.3, 0.005, w),
		_num(g, "ores", "Minério de ferro", 0.01, 0.0, 0.3, 0.002, w),
	])
	g = "Vegetação e rochas/Recursos do mundo"
	list.append_array([
		_num(g, "fibers", "Moitas de fibra", 0.05, 0.0, 0.3, 0.005, w),
		_num(g, "clays", "Argila (beira d'água, terra baixa e vales)", 0.4, 0.0, 0.6, 0.01, w),
		_num(g, "sands", "Areia na praia e no deserto", 0.08, 0.0, 0.5, 0.01, w),
		_num(g, "coppers", "Minério de cobre", 0.02, 0.0, 0.3, 0.002, w),
		_num(g, "tins", "Minério de estanho", 0.012, 0.0, 0.3, 0.002, w),
		_num(g, "flints", "Lascas soltas no chão", 0.03, 0.0, 0.3, 0.005, w),
		# Chance de cada pedra ou minério ter de 1 a 3 lascas em volta.
		_num(g, "flints_near", "Lascas perto das pedras", 0.8, 0.0, 1.0, 0.05, w),
		_num(g, "stone_deposits", "Depósitos de pedra", 0.012, 0.0, 0.2, 0.002, w),
	])	# Depósitos de argila, areia e pedra (ChunkBuilder.FLAT_KINDS): o shader dobra a base para o
	# relevo medido em volta (TerrainChunk._with_ground_fit).
	g = "Vegetação e rochas/Depósitos no chão"
	list.append_array([
		_num(g, "deposit_ground_fit", "Quanto a base segue o relevo", 1.0, 0.0, 1.0, 0.05, v),
		_num(g, "deposit_height", "Altura em relação ao chão (m)", 0.0, -0.5, 0.5, 0.01, v),
		# Metros a mais (ou a menos, negativo) de chão sem grama em volta de cada depósito.
		_num(g, "deposit_grass_margin", "Raio sem grama em volta (m)", 1.0, -1.5, 6.0, 0.05, w),
		# Chão revolvido (textures/chao_deposito.png) em volta da argila e da pedra.
		_num(g, "deposit_ground_ring", "Raio do chão revolvido (m)", 1.0, -2.0, 6.0, 0.25, w),
		_num(g, "deposit_ground_size", "Tamanho da textura do chão revolvido (m)", 3.0, 1.0, 10.0,
				0.25, v),
		_num(g, "deposit_ground_jag", "Recorte da borda do chão revolvido", 0.35, 0.0, 1.0,
				0.05, v),
	])

	g = "Vegetação e rochas/Aparência"
	list.append_array([
		_num(g, "prop_scale", "Escala geral", 1.0, 0.4, 2.5, 0.05, w),
		_num(g, "prop_max_slope", "Inclinação máxima", 0.75, 0.3, 1.0, 0.01, w),
	])
	# Variedade: quanto o tamanho de cada objeto pode fugir da escala, para mais ou para menos.
	g = "Vegetação e rochas/Tamanho de cada objeto"
	for prop: Array in [["tree", "da árvore"], ["pine", "do pinheiro"], ["cactus", "do cacto"],
			["rock", "da rocha"], ["ore", "do minério de ferro"], ["fiber", "da moita"],
			 ["clay", "da argila"],
			["sand", "da areia"], ["copper", "do cobre"], ["tin", "do estanho"], ["flint", "da lasca"],
			["stone_deposit", "do depósito de pedra"]]:
		list.append_array([
			_num(g, prop[0] + "_scale", "Escala " + prop[1], 1.0, 0.2, 3.0, 0.05, w),
			_num(g, prop[0] + "_variety", "Variedade " + prop[1], 0.33, 0.0, 0.9, 0.01, w),
		])
	g = "Vegetação e rochas/Vento"
	list.append_array([
		_num(g, "wind_strength", "Força do movimento", 1.0, 0.0, 3.0, 0.05, v),
		_num(g, "wind_speed", "Velocidade do vento", 1.0, 0.1, 3.0, 0.05, v),
		# Em fração da altura da árvore: quanto o topo do tronco e a ponta dos galhos andam.
		_num(g, "trunk_bend", "Balanço do tronco", 0.025, 0.0, 0.1, 0.005, v),
		_num(g, "branch_sway", "Balanço dos galhos", 0.035, 0.0, 0.15, 0.005, v),
	])
	g = "Vegetação e rochas/Distâncias"
	list.append_array([
		_flag(g, "impostors_on", "Usar impostores", true, v),
		_num(g, "lod_near", "Perto até (malha normal)", 80, 20, 500, 10, v),
		_num(g, "lod_far", "Longe até (impostor com sombra)", 160, 50, 1000, 10, v),
		_num(g, "prop_distance", "Muito longe até (fim do desenho)", 1600, 100, 3200, 20, v),
	])
	g = "Vegetação e rochas/Grama"
	list.append_array([
		_flag(g, "grass_on", "Grama", true, v),
		_num(g, "grass_radius", "Raio em volta do jogador", 60, 15, 200, 5, v),
		_flag(g, "grass_trample_on", "Jogador amassa a grama", true, v),
		_num(g, "grass_trample_flatten", "Quanto a grama deita", 0.7, 0.0, 1.0, 0.05, v),
		_num(g, "grass_trample_time", "Segundos para levantar", 3.0, 0.5, 10.0, 0.1, v),
	])
	# Grama e manchas do chão de cada bioma. Os vales da montanha usam os da floresta, que
	# começa com menos grama por causa da sombra (guias/grama-pintada.md, 4.B).
	for biome: Array in [["plains", "Grama da planície", 10.0, 14.0],
			["forest", "Grama da floresta e vales", 7.0, 10.0]]:
		g = "Vegetação e rochas/" + biome[1]
		var k: String = "grass_" + biome[0] + "_"
		list.append_array([
			_num(g, k + "density", "Tufos por m² (máximo)", biome[2], 0, 30, 0.5, v),
			_num(g, k + "clearings", "Quantidade de clareiras", 0.2, 0.0, 0.95, 0.01, v),
			_num(g, k + "clearing_size", "Tamanho das clareiras", 1.0, 0.2, 5.0, 0.05, v),
			_num(g, k + "transition", "Passagem até a grama cheia", 0.3, 0.02, 0.6, 0.01, v),
			_num(g, k + "scale", "Tamanho dos tufos", 1.3, 0.3, 3.0, 0.05, v),
			_num(g, k + "variety", "Variação de tamanho", 0.25, 0.0, 0.9, 0.01, v),
			_num(g, k + "base_shade", "Escuro da base", 0.68, 0.3, 1.0, 0.01, v),
			_num(g, k + "tip_brightness", "Brilho da ponta", 1.3, 1.0, 2.0, 0.01, v),
			_num(g, k + "detail", "Manchas de cor no chão", 0.6, 0.0, 1.0, 0.01, v),
			_num(g, k + "detail_size", "Tamanho das manchas (m)", biome[3], 2, 80, 1, v),
		])
	# Flores do campo no meio da grama (GrassField): nascem no lugar de alguns tufos, em
	# manchas de uma espécie só. O tamanho das manchas segue a régua das clareiras.
	g = "Vegetação e rochas/Flores"
	list.append_array([
		_flag(g, "flowers_on", "Flores", true, v),
		_num(g, "flower_plains_density", "Flores por m² na planície", 1.5, 0.0, 8.0, 0.1, v),
		_num(g, "flower_forest_density", "Flores por m² na floresta", 0.4, 0.0, 8.0, 0.1, v),
		_num(g, "flower_patches", "Quanto do campo tem flores", 0.3, 0.0, 1.0, 0.01, v),
		_num(g, "flower_patch_size", "Tamanho das manchas", 0.3, 0.05, 3.0, 0.05, v),
		_num(g, "flower_scale", "Tamanho das flores", 1.0, 0.4, 2.5, 0.05, v),
	])
	# Peso de cada espécie no sorteio de cada bioma (GrassField.FLOWER_IDS): 0 tira a espécie
	# do bioma, e uma em 2 sai duas vezes mais que uma em 1. Os vales da montanha usam os da
	# floresta, como a grama. Na floresta, mais flores de sombra (dedaleira e genciana).
	for biome: Array in [["plains", "na planície", [0.5, 0.7, 1.0, 1.0, 1.0, 0.5, 0.5]],
			["forest", "na floresta e vales", [0.2, 0.5, 0.3, 0.6, 0.4, 1.0, 1.0]]]:
		g = "Vegetação e rochas/Quantidade de cada flor " + biome[1]
		var amounts: Array = biome[2]
		var labels := ["Malva", "Tremoço", "Papoula", "Margarida", "Centáurea", "Dedaleira",
				"Genciana"]
		for k in labels.size():
			list.append(_num(g, "flower_%s_amount_%s" % [biome[0], GrassField.FLOWER_IDS[k]],
					labels[k], amounts[k], 0.0, 3.0, 0.05, v))
	# Borboletas em volta das flores (GrassField, Butterflies): cada flor tem uma chance de
	# ganhar uma, que voa em volta dela. Quantidade e tamanho refazem os blocos; o voo não.
	g = "Vegetação e rochas/Borboletas"
	list.append_array([
		_flag(g, "butterflies_on", "Borboletas", true, v),
		_num(g, "butterfly_per_100", "Borboletas a cada 100 flores", 1.0, 0.0, 10.0, 0.1, v),
		_num(g, "butterfly_size", "Tamanho", 1.0, 0.5, 3.0, 0.05, v),
		_num(g, "butterfly_radius", "Raio do voo (m)", 1.5, 0.3, 5.0, 0.1, v),
		_num(g, "butterfly_height", "Altura do voo (m)", 0.7, 0.2, 3.0, 0.05, v),
		_num(g, "butterfly_speed", "Velocidade do voo", 1.0, 0.2, 3.0, 0.05, v),
		_num(g, "butterfly_flap", "Batida das asas", 14.0, 4.0, 30.0, 0.5, v),
	])
	g = "Vegetação e rochas/Folhas caindo"
	list.append_array([
		_flag(g, "leaves_on", "Folhas caindo", true, v),
		_num(g, "leaves_amount", "Folhas por árvore", 80, 1, 300, 1, v),
		_num(g, "leaves_distance", "Quanto a folha se afasta da árvore (m)", 3, 0, 30, 0.5, v),
	])
	g = "Visual/Cores do terreno"
	list.append_array([
		_num(g, "snow_line", "Linha da neve", 125, 40, 300, 5, v),
		_num(g, "rock_slope", "Inclinação da rocha", 0.2, 0.05, 0.8, 0.01, v),
		_num(g, "sand_height", "Altura da areia", 2.0, 0, 8, 0.1, v),
	])
	g = "Visual/Sol e sombras"
	list.append_array([
		_num(g, "sun_height", "Altura do sol", 48, 5, 90, 1, v),
		_num(g, "sun_angle", "Direção do sol", 35, 0, 360, 1, v),
		_num(g, "sun_energy", "Força do sol", 0.85, 0.2, 2.0, 0.05, v),
		_num(g, "ambient", "Luz ambiente", 0.3, 0.0, 1.5, 0.05, v),
		_num(g, "shadow_distance", "Distância das sombras", 240, 50, 1000, 10, v),
	])
	# Nuvens: formato (três imagens de Perlin), pintura em quatro cores e sombra no chão.
	g = "Visual/Nuvens"
	list.append_array([
		# Plana: a camada pintada no céu. 3D: blocos de esferas (CloudMeshes) onde a camada
		# seria grossa; a camada some, e a sombra no chão continua sendo a dela.
		_choice(g, "cloud_mode", "Tipo de nuvem", 1, ["Plana", "3D"], v),
		_num(g, "cloud_coverage", "Quantidade", 0.45, 0.0, 1.0, 0.01, v),
		_num(g, "cloud_size", "Tamanho das nuvens", 3000, 300, 12000, 100, v),
		_num(g, "cloud_height", "Altura (m)", 1200, 300, 4000, 50, v),
		_num(g, "cloud_speed", "Velocidade", 1.0, 0.0, 10.0, 0.1, v),
		_num(g, "cloud_softness", "Suavidade da borda", 0.04, 0.0, 0.3, 0.005, v),
		_num(g, "cloud_variation", "Variação entre regiões", 0.35, 0.0, 1.0, 0.05, v),
		_num(g, "cloud_weight_big", "Peso da imagem grande", 1.0, 0.0, 1.0, 0.05, v),
		_num(g, "cloud_weight_medium", "Peso da imagem média", 0.4, 0.0, 1.0, 0.05, v),
		_num(g, "cloud_weight_small", "Peso da imagem pequena", 0.25, 0.0, 1.0, 0.05, v),
		_num(g, "cloud_scale_medium", "Escala da imagem média", 2.7, 1.0, 10.0, 0.1, v),
		_num(g, "cloud_scale_small", "Escala da imagem pequena", 7.3, 1.0, 30.0, 0.1, v),
		_color(g, "cloud_color_light", "Cor da luz", Color(1.0, 1.0, 0.97), v),
		_color(g, "cloud_color_base", "Cor base", Color(0.92, 0.94, 1.0), v),
		_color(g, "cloud_color_half", "Cor da meia sombra", Color(0.78, 0.8, 0.95), v),
		_color(g, "cloud_color_shadow", "Cor da sombra", Color(0.62, 0.63, 0.85), v),
		_num(g, "cloud_band_light", "Início da luz", 0.6, 0.0, 1.0, 0.01, v),
		_num(g, "cloud_band_base", "Início da base", 0.36, 0.0, 1.0, 0.01, v),
		_num(g, "cloud_band_half", "Início da meia sombra", 0.22, 0.0, 1.0, 0.01, v),
		_num(g, "cloud_band_soft", "Suavidade entre cores", 0.015, 0.0, 0.1, 0.005, v),
		_num(g, "cloud_light_offset", "Distância da luz", 0.03, 0.0, 0.2, 0.005, v),
		_num(g, "cloud_light_contrast", "Contraste da luz", 6.0, 0.0, 20.0, 0.5, v),
		_num(g, "cloud_core_dark", "Escurecer o miolo", 0.12, 0.0, 1.0, 0.05, v),
		_num(g, "cloud_noise_amount", "Ruído (fofura)", 0.15, 0.0, 1.0, 0.05, v),
		_num(g, "cloud_noise_scale", "Tamanho do ruído", 5.0, 1.0, 60.0, 1.0, v),
		_flag(g, "cloud_shadows", "Sombra no chão", true, v),
		_num(g, "cloud_shadow_size", "Tamanho da sombra", 1.0, 0.3, 2.0, 0.05, v),
	])
	# Só valem com o tipo de nuvem 3D (scripts/terrain/cloud_meshes.gd).
	g = "Visual/Nuvens 3D"
	list.append_array([
		_num(g, "cloud3d_thick", "Espessura mínima da camada para ter nuvem", 0.06, 0.0, 0.3,
				0.01, v),
		_num(g, "cloud3d_cell", "Distância mínima entre nuvens (m)", 650, 300, 2000, 50, v),
		_num(g, "cloud3d_width_min", "Largura da nuvem na camada fina (m)", 800, 200, 5000, 50,
				v),
		_num(g, "cloud3d_width_max", "Largura da nuvem na camada grossa (m)", 2200, 200, 6000,
				50, v),
		_num(g, "cloud3d_puffs", "Esferas por nuvem", 11, 3, 40, 1, v),
		_num(g, "cloud3d_puff_size", "Tamanho das esferas (fração da largura)", 0.24, 0.08, 0.6,
				0.01, v),
		_num(g, "cloud3d_tall", "Altura das esferas (1: redondas; menos: achatadas)", 0.85, 0.3,
				1.5, 0.05, v),
		_num(g, "cloud3d_seed", "Sorteio das formas", 1, 1, 50, 1, v),
		_num(g, "cloud3d_normal_blend", "Luz de forma só (0: cada esfera; 1: a nuvem inteira)",
				0.7, 0.0, 1.0, 0.05, v),
		_num(g, "cloud3d_bump", "Ruído na superfície (fração do raio)", 0.12, 0.0, 0.5, 0.01, v),
		_num(g, "cloud3d_bump_size", "Tamanho do ruído (m)", 180, 20, 1000, 10, v),
		_num(g, "cloud3d_bottom_dark", "Base mais escura", 0.25, 0.0, 1.0, 0.01, v),
		_num(g, "cloud3d_ambient", "Luz no lado contra o sol", 0.25, 0.0, 1.0, 0.01, v),
		_num(g, "cloud3d_rim", "Borda clara (mais forte com o sol atrás)", 0.6, 0.0, 1.0, 0.01,
				v),
	])
	g = "Visual/Névoa"
	list.append_array([
		_flag(g, "fog_on", "Névoa no horizonte", true, v),
		_num(g, "fog_start", "Início da névoa", 0.7, 0.1, 0.95, 0.05, v),
	])
	g = "Visual/Contorno"
	list.append_array([
		_num(g, "outline_width", "Espessura do contorno (0 desliga)", 1.5, 0.0, 4.0, 0.25, v),
		_flag(g, "outline_vegetation", "Contorno em árvores e grama", true, v),
	])
	g = "Jogador"
	list.append_array([
		_num(g, "walk_speed", "Velocidade", 10, 2, 40, 0.5, l),
		_num(g, "sprint_mult", "Multiplicador da corrida (Shift)", 3, 1, 8, 0.25, l),
		_num(g, "fly_speed", "Velocidade de voo", 45, 5, 300, 5, l),
		_num(g, "jump_force", "Pulo", 9, 2, 30, 0.5, l),
		_num(g, "gravity", "Gravidade", 24, 4, 60, 1, l),
	])
	# Cavar e aterrar com a pá (scripts/items/digger.gd, TerrainSculpt).
	g = "Edição do terreno"
	list.append_array([
		_flag(g, "sculpt_wireframe", "Mostrar malha (wireframe)", false, l),
		_choice(g, "sculpt_resolution", "Faces criadas ao editar (tamanho do voxel)", 1,
				["Baixa: 1 m", "Média: 0,5 m", "Alta: 0,33 m", "Muito alta: 0,25 m (pesado)"], l),
		_num(g, "sculpt_radius", "Raio do buraco da pá (m)", 1.0, 0.5, 4, 0.25, l),
		_num(g, "sculpt_strength", "Quanto cada golpe cava ou aterra (m)", 0.45, 0.1, 2, 0.05, l),
		# Camadas: grama na superfície intacta, terra até esta profundidade, pedra abaixo.
		_num(g, "sculpt_dirt_depth", "Camada de terra até (m de profundidade)", 3, 0.5, 20, 0.5, l),
	])
	g = "Câmera"
	list.append_array([
		_choice(g, "camera_mode", "Modo", 0,
				["Terceira pessoa", "Primeira pessoa", "Vista de cima"], l),
		_num(g, "camera_distance", "Distância", 16, 2, 400, 1, l),
		# Em terceira pessoa, para a mira no centro da tela não ficar em cima do jogador.
		_num(g, "camera_shoulder", "Deslocamento para a esquerda (× distância)", 0.12, 0.0, 0.5,
				0.01, l),
		_num(g, "camera_height", "Altura do alvo", 2, 0, 20, 0.5, l),
		_num(g, "camera_fov", "Campo de visão", 70, 30, 120, 1, l),
		_num(g, "camera_sensitivity", "Sensibilidade", 0.25, 0.05, 1.0, 0.01, l),
		_num(g, "camera_smooth", "Suavização", 12, 1, 30, 1, l),
		_num(g, "camera_far", "Alcance de desenho", 3000, 500, 8000, 100, l),
	])
	# Aba Quero-quero do menu (scripts/mobs/quero_quero.gd lê a cada frame). Ângulos em graus.
	g = "Quero-quero/Tamanho e montaria"
	list.append_array([
		_num(g, "qq_scale", "Tamanho (escala)", 6, 1, 15, 0.5, l),
		_num(g, "qq_rider_lift", "Altura do assento", 2, 0, 6, 0.1, l),
		_num(g, "qq_mount_distance", "Distância para montar", 7, 2, 25, 0.5, l),
		_num(g, "qq_dismount_side", "Distância ao descer", 4.5, 1, 15, 0.5, l),
	])
	g = "Quero-quero/Solto"
	list.append_array([
		_num(g, "qq_wild_walk", "Velocidade do passeio", 1.8, 0.5, 8, 0.1, l),
		_num(g, "qq_calm_distance", "Para com o jogador a", 12, 0, 50, 1, l),
		_num(g, "qq_wander_radius", "Raio do passeio", 20, 2, 100, 1, l),
	])
	g = "Quero-quero/No chão"
	list.append_array([
		_num(g, "qq_walk", "Velocidade andando", 3.6, 0.5, 20, 0.1, l),
		_num(g, "qq_run", "Correndo (Shift)", 8, 1, 40, 0.5, l),
		_num(g, "qq_ground_accel", "Aceleração", 8, 1, 50, 1, l),
		_num(g, "qq_ground_turn", "Rapidez da virada", 6, 1, 20, 0.5, l),
		_num(g, "qq_land_brake", "Freio no pouso", 30, 5, 100, 1, l),
	])
	g = "Quero-quero/Voo batendo as asas"
	list.append_array([
		_num(g, "qq_fly", "Velocidade", 14, 2, 80, 1, l),
		_num(g, "qq_fly_fast", "Rápida (Shift)", 45, 5, 150, 1, l),
		_num(g, "qq_max_speed", "Máxima no ar", 60, 10, 200, 1, l),
		_num(g, "qq_flap_accel", "Aceleração", 6, 0.5, 40, 0.5, l),
		_num(g, "qq_flap_brake", "Freio", 7, 0.5, 40, 0.5, l),
		_num(g, "qq_climb", "Subida", 6, 1, 40, 0.5, l),
		_num(g, "qq_dive", "Descida", 10, 1, 60, 0.5, l),
		_num(g, "qq_vertical_accel", "Aceleração vertical", 12, 1, 80, 1, l),
		_num(g, "qq_takeoff_climb", "Subida após decolar (s)", 1, 0, 5, 0.1, l),
		_num(g, "qq_climb_anim_speed", "Anim. subindo até (m/s)", 10, 0, 80, 1, l),
	])
	g = "Quero-quero/Curvas"
	list.append_array([
		_num(g, "qq_air_turn", "Giro sem subir (°/s)", 50, 5, 360, 5, l),
		_num(g, "qq_climb_turn", "Giro subindo (°/s)", 100, 5, 360, 5, l),
		_num(g, "qq_climb_turn_slow", "Fração da velocidade", 0.5, 0.1, 1, 0.05, l),
		_num(g, "qq_turn_sink", "Descida na curva", 1.5, 0, 15, 0.5, l),
		_num(g, "qq_turn_angle", "Ângulo que vira curva (°)", 20, 1, 90, 1, l),
	])
	g = "Quero-quero/Planeio"
	list.append_array([
		_num(g, "qq_gravity", "Gravidade", 9.8, 1, 30, 0.1, l),
		_num(g, "qq_drag", "Arrasto do ar", 0.0016, 0.0002, 0.01, 0.0001, l),
		_num(g, "qq_glide_trim", "Bico sem tecla (°)", -5, -30, 10, 1, l),
		_num(g, "qq_glide_up", "Bico empinando (°)", 25, 0, 70, 1, l),
		_num(g, "qq_glide_down", "Bico mergulhando (°)", -35, -80, 0, 1, l),
		_num(g, "qq_glide_pitch_rate", "Giro do bico (°/s)", 45, 5, 180, 5, l),
		_num(g, "qq_stall_speed", "Velocidade de estol", 7, 0, 40, 0.5, l),
		_num(g, "qq_stall_pitch", "Bico no estol (°)", -30, -80, 0, 1, l),
	])
	g = "Quero-quero/Inclinação do corpo"
	list.append_array([
		_num(g, "qq_max_pitch", "Máxima de frente (°)", 35, 0, 80, 1, l),
		_num(g, "qq_max_bank", "Máxima na curva (°)", 35, 0, 80, 1, l),
		_num(g, "qq_bank_per_turn", "Inclinação por giro", 0.5, 0, 2, 0.05, l),
		_num(g, "qq_tilt_smooth", "Suavidade", 3, 0.5, 20, 0.5, l),
	])
	# Aba Estruturas do menu (scripts/structures/structure_sites.gd).
	g = "Estruturas/Geral"
	list.append(_flag(g, "structures_on", "Gerar estruturas", true, w))
	g = "Estruturas/Torre abandonada"
	list.append_array([
		_num(g, "tower_scale", "Escala (1 = 9,9 m de altura)", 2.0, 0.5, 4.0, 0.1, w),
		_num(g, "tower_spacing", "Tamanho da região (m)", 700, 200, 3000, 50, w),
		_num(g, "tower_chance", "Chance por região", 0.6, 0.0, 1.0, 0.05, w),
		_num(g, "tower_max_drop", "Desnível máximo do chão (m)", 5, 0.5, 20, 0.5, w),
	])
	g = "Depuração"
	list.append_array([
		_flag(g, "debug_chunks", "Contorno dos chunks", false, v),
		_flag(g, "debug_rivers", "Rota dos rios", false, v),
		_flag(g, "debug_contours", "Linhas de topografia", false, v),
		_num(g, "contour_interval", "Intervalo entre linhas", 10, 1, 100, 1, v),
	])
	return list
