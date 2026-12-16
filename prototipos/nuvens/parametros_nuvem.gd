extends PanelContainer
## Painel lateral dos protótipos das nuvens. Em cima, os parâmetros das nuvens do jogo (grupo
## "Visual/Nuvens" do TerrainParams, os mesmos do painel F1), começando com os valores salvos
## no jogo. Embaixo, os do protótipo (`extra`, no mesmo formato do TerrainParams.schema()).
## Nada é gravado: mexer aqui só muda o protótipo aberto.

## Um valor mudou: `key` é do TerrainParams ou de `extra`.
signal changed(key: String, value: Variant)

const WIDTH := 380.0
const GROUP := "Visual/Nuvens"
## Uniformes globais (clouds.gdshaderinc): o céu e os cartões leem daqui.
const GLOBAL_KEYS := ["cloud_coverage", "cloud_speed", "cloud_size", "cloud_height",
		"cloud_softness", "cloud_variation", "cloud_shadow_size"]
## Uniformes do material do céu (sky_anime.gdshader e as cópias do protótipo).
const SKY_KEYS := ["cloud_color_light", "cloud_color_base", "cloud_color_half",
		"cloud_color_shadow", "cloud_band_light", "cloud_band_base", "cloud_band_half",
		"cloud_band_soft", "cloud_light_offset", "cloud_light_contrast", "cloud_core_dark",
		"cloud_noise_amount", "cloud_noise_scale"]

var params := TerrainParams.new()
## Valores dos parâmetros do protótipo.
var values: Dictionary = {}
## Materiais do céu das vistas abertas, para receber as cores e as faixas.
var sky_materials: Array[ShaderMaterial] = []

var _extra: Array[Dictionary] = []
var _rows := VBoxContainer.new()
var _setters: Dictionary = {}


func setup(extra: Array[Dictionary]) -> void:
	_extra = extra
	params.load_from_disk()
	for entry in extra:
		values[entry.key] = entry.default
	_build()
	apply_clouds()


## Põe os valores das nuvens nos uniformes globais e nos materiais do céu.
func apply_clouds() -> void:
	for key: String in GLOBAL_KEYS:
		RenderingServer.global_shader_parameter_set(key, params.f(key))
	RenderingServer.global_shader_parameter_set("cloud_shadows", params.b("cloud_shadows"))
	RenderingServer.global_shader_parameter_set("cloud_layer_weights", Vector3(
			params.f("cloud_weight_big"), params.f("cloud_weight_medium"),
			params.f("cloud_weight_small")))
	RenderingServer.global_shader_parameter_set("cloud_layer_scales", Vector2(
			params.f("cloud_scale_medium"), params.f("cloud_scale_small")))
	for material in sky_materials:
		apply_sky(material)


func apply_sky(material: ShaderMaterial) -> void:
	for key: String in SKY_KEYS:
		material.set_shader_parameter(key, params.values[key])


## Valor de um parâmetro, das nuvens ou do protótipo.
func value(key: String) -> Variant:
	return values[key] if values.has(key) else params.values[key]


## O corte da densidade (cloud_cut() do clouds.gdshaderinc) com a quantidade atual.
func cloud_cut() -> float:
	return lerpf(0.72, 0.3, params.f("cloud_coverage"))


func _build() -> void:
	theme = UiStyle.make_theme()
	var style := UiStyle.box(UiStyle.PANEL, 0)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size.x = WIDTH
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)

	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "Parâmetros"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var reset := Button.new()
	reset.text = "Voltar ao do jogo"
	reset.tooltip_text = "Volta todos os valores para os salvos no jogo e os padrões do protótipo."
	reset.pressed.connect(_reset)
	header.add_child(reset)
	column.add_child(header)
	var hint := Label.new()
	hint.text = "Só muda este protótipo; nada é gravado. Esc volta ao menu."
	hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	hint.add_theme_font_size_override("font_size", 13)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)

	if not _extra.is_empty():
		_section("Protótipo")
		for entry in _extra:
			_row(entry)
	_section("Nuvens (as mesmas do jogo, F1 › Visual › Nuvens)")
	for entry: Dictionary in TerrainParams.schema():
		# O tipo de nuvem (plana ou 3D) é do jogo; o protótipo já é um tipo só.
		if entry.group == GROUP and not entry.has("options"):
			_row(entry)


func _section(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", UiStyle.ACCENT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _rows.get_child_count() > 0:
		var gap := Control.new()
		gap.custom_minimum_size.y = 8
		_rows.add_child(gap)
	_rows.add_child(label)


## Uma linha: número (nome, valor e barra), cor ou liga/desliga.
func _row(entry: Dictionary) -> void:
	var key: String = entry.key
	var current: Variant = value(key)
	if current is Color:
		var line := HBoxContainer.new()
		line.add_child(_name(entry.label))
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(64, 28)
		picker.color = current
		picker.color_changed.connect(func(color: Color) -> void: set_value(key, color))
		line.add_child(picker)
		_rows.add_child(line)
		_setters[key] = func(v: Variant) -> void: picker.color = v
	elif current is bool:
		var check := CheckButton.new()
		check.text = entry.label
		check.button_pressed = current
		check.toggled.connect(func(on: bool) -> void: set_value(key, on))
		_rows.add_child(check)
		_setters[key] = func(v: Variant) -> void: check.set_pressed_no_signal(v)
	else:
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation", 2)
		var line := HBoxContainer.new()
		line.add_child(_name(entry.label))
		var shown := Label.new()
		shown.add_theme_color_override("font_color", UiStyle.ACCENT)
		line.add_child(shown)
		block.add_child(line)
		var slider := HSlider.new()
		slider.min_value = entry.min
		slider.max_value = entry.max
		slider.step = entry.step
		slider.value = current
		shown.text = _number(current, entry.step)
		slider.value_changed.connect(func(v: float) -> void:
			shown.text = _number(v, entry.step)
			set_value(key, v))
		block.add_child(slider)
		_rows.add_child(block)
		_setters[key] = func(v: Variant) -> void:
			slider.set_value_no_signal(v)
			shown.text = _number(v, entry.step)


func _name(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func _number(v: float, step: float) -> String:
	var digits := 0 if step >= 1.0 else clampi(ceili(-log(step) / log(10.0)), 0, 4)
	return ("%." + str(digits) + "f") % v


## Muda um valor, como se fosse pela barra.
func set_value(key: String, v: Variant) -> void:
	if values.has(key):
		values[key] = v
	else:
		params.values[key] = v
		apply_clouds()
	changed.emit(key, v)


func _reset() -> void:
	params.reset()
	params.load_from_disk()
	for entry in _extra:
		values[entry.key] = entry.default
	for key: String in _setters:
		_setters[key].call(value(key))
	apply_clouds()
	changed.emit("", null)
