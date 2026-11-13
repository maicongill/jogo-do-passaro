class_name ItemIcons
extends RefCounted
## Desenho dos itens nas telas (inventário, hotbar, avisos): ícone e quantidade.

## Espaço entre a borda do espaço e o ícone.
const MARGIN := 12.0


static func draw_count(canvas: CanvasItem, rect: Rect2, count: int, fade := 1.0) -> void:
	if count <= 1:
		return
	var font := ThemeDB.fallback_font
	var size := 15
	var text := str(count)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := rect.end - Vector2(width + 6, 6)
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4,
			Color(0, 0, 0, 0.8 * fade))
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, fade))


## Ícones provisórios desenhados em código até os itens ganharem os seus. Item sem desenho
## próprio mostra a inicial do nome num círculo.
static func draw_icon(canvas: CanvasItem, id: String, rect: Rect2, fade := 1.0) -> void:
	var center := rect.get_center()
	var s := rect.size.x
	var outline := Color(0.08, 0.06, 0.05, fade)
	match id:
		"wood":
			# Duas toras empilhadas, com o corte claro e os anéis na ponta.
			for row: Array in [[Vector2(-0.06, 0.16), Color(0.55, 0.36, 0.22)],
					[Vector2(0.06, -0.14), Color(0.62, 0.42, 0.26)]]:
				var middle: Vector2 = center + (row[0] as Vector2) * s
				var body := Rect2(middle - Vector2(s * 0.42, s * 0.14), Vector2(s * 0.7, s * 0.28))
				var bark: Color = row[1]
				canvas.draw_rect(body.grow(2), outline)
				canvas.draw_rect(body, Color(bark, fade))
				canvas.draw_line(body.position + Vector2(4, body.size.y * 0.4),
						body.position + Vector2(body.size.x - 6, body.size.y * 0.4),
						Color(bark.darkened(0.3), fade), 2)
				var end := Vector2(body.end.x, middle.y)
				canvas.draw_circle(end, s * 0.16, outline)
				canvas.draw_circle(end, s * 0.14 - 1, Color(0.88, 0.74, 0.52, fade))
				canvas.draw_arc(end, s * 0.08, 0, TAU, 16, Color(0.7, 0.52, 0.32, fade), 1.5)
				canvas.draw_circle(end, s * 0.025, Color(0.6, 0.42, 0.26, fade))
		"stone":
			var points := PackedVector2Array()
			for corner: Vector2 in [Vector2(-0.42, 0.22), Vector2(-0.3, -0.18), Vector2(-0.02, -0.36),
					Vector2(0.3, -0.26), Vector2(0.44, 0.06), Vector2(0.3, 0.32), Vector2(-0.18, 0.36)]:
				points.append(center + corner * s)
			var border := points.duplicate()
			border.append(points[0])
			canvas.draw_colored_polygon(points, Color(0.6, 0.62, 0.66, fade))
			canvas.draw_colored_polygon(PackedVector2Array([points[1], points[2], points[3],
					center + Vector2(0.06, -0.04) * s]), Color(0.78, 0.8, 0.84, fade))
			canvas.draw_colored_polygon(PackedVector2Array([points[4], points[5], points[6],
					center + Vector2(0.1, 0.12) * s]), Color(0.46, 0.48, 0.53, fade))
			canvas.draw_polyline(border, outline, 2.5)
		_:
			canvas.draw_circle(center, s * 0.42, Color(UiStyle.BUTTON.lightened(0.2), fade))
			var font := ThemeDB.fallback_font
			var letter := String(Items.info(id).name).left(1)
			var size := int(s * 0.5)
			var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			canvas.draw_string(font, center + Vector2(-width * 0.5, size * 0.35), letter,
					HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, fade))
