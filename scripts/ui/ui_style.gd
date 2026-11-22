class_name UiStyle
extends RefCounted
## Cores e tema das telas do jogo (menu de pausa, inventário), para todas terem a mesma cara.

const FONT_SIZE := 16
const PANEL := Color(0.1, 0.12, 0.15, 0.97)
const BUTTON := Color(0.17, 0.2, 0.25)
const HOVER := Color(0.23, 0.27, 0.33)
const ACCENT := Color(0.98, 0.72, 0.3)
const DANGER := Color(0.62, 0.22, 0.2)
const TEXT_DIM := Color(0.68, 0.72, 0.78)


static func box(color: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(8)
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(2)
	return style


## Botões arredondados, botão marcado na cor de destaque, interruptores soltos e fonte maior.
static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	var panel := box(PANEL, 12, Color(1, 1, 1, 0.08))
	panel.set_content_margin_all(24)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("normal", "Button", box(BUTTON, 8))
	theme.set_stylebox("hover", "Button", box(HOVER, 8))
	theme.set_stylebox("pressed", "Button", box(ACCENT.darkened(0.35), 8))
	theme.set_stylebox("hover_pressed", "Button", box(ACCENT.darkened(0.25), 8))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_stylebox("disabled", "Button", box(BUTTON.darkened(0.25), 8))
	theme.set_color("font_disabled_color", "Button", TEXT_DIM.darkened(0.15))
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	# Interruptor solto nas linhas de configuração; quem quiser caixa põe por cima.
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		theme.set_stylebox(state, "CheckButton", StyleBoxEmpty.new())
	var field := box(Color(0.08, 0.1, 0.13), 8, Color(1, 1, 1, 0.12))
	field.set_border_width_all(1)
	field.content_margin_left = 12
	theme.set_stylebox("normal", "LineEdit", field)
	var field_focus := box(Color(0.08, 0.1, 0.13), 8, ACCENT)
	field_focus.content_margin_left = 12
	theme.set_stylebox("focus", "LineEdit", field_focus)
	theme.set_color("caret_color", "LineEdit", ACCENT)
	theme.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	var track := box(Color(0.22, 0.25, 0.3), 3)
	track.set_content_margin_all(3)
	theme.set_stylebox("slider", "HSlider", track)
	var filled := box(ACCENT.darkened(0.15), 3)
	filled.set_content_margin_all(3)
	theme.set_stylebox("grabber_area", "HSlider", filled)
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, 3))
	return theme
