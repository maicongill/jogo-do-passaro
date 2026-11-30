class_name ItemIcons
extends RefCounted
## Desenho dos itens nas telas (inventário, hotbar, avisos): ícone e quantidade.

## Espaço entre a borda do espaço e o ícone.
const MARGIN := 10.0
## Imagem de cada item, pelo id, geradas a partir de fontes/icones (veja o LEIAME de lá):
## pixel art avulsa quando existe, senão o desenho pintado da folha. Quadradas, com fundo
## transparente.
const TEXTURES := {
	"wood": preload("res://textures/itens/wood.png"),
	"stone": preload("res://textures/itens/stone.png"),
	"iron_ore": preload("res://textures/itens/iron_ore.png"),
	"iron_bar": preload("res://textures/itens/iron_bar.png"),
	"steel_bar": preload("res://textures/itens/steel_bar.png"),
	"stone_pickaxe": preload("res://textures/itens/stone_pickaxe.png"),
	"iron_pickaxe": preload("res://textures/itens/iron_pickaxe.png"),
	"steel_pickaxe": preload("res://textures/itens/steel_pickaxe.png"),
	"stone_axe": preload("res://textures/itens/stone_axe.png"),
	"iron_axe": preload("res://textures/itens/iron_axe.png"),
	"steel_axe": preload("res://textures/itens/steel_axe.png"),
	"plank": preload("res://textures/itens/plank.png"),
	"stick": preload("res://textures/itens/stick.png"),
	"stone_block": preload("res://textures/itens/stone_block.png"),
	"fiber": preload("res://textures/itens/fiber.png"),
	"flint": preload("res://textures/itens/flint.png"),
	"clay": preload("res://textures/itens/clay.png"),
	"sand": preload("res://textures/itens/sand.png"),
	"copper_ore": preload("res://textures/itens/copper_ore.png"),
	"tin_ore": preload("res://textures/itens/tin_ore.png"),
	"hammer": preload("res://textures/itens/hammer.png"),
	"rope": preload("res://textures/itens/rope.png"),
	"wood_gear": preload("res://textures/itens/wood_gear.png"),
	"campfire": preload("res://textures/itens/campfire.png"),
	"coal": preload("res://textures/itens/coal.png"),
	"stone_saw": preload("res://textures/itens/stone_saw.png"),
	"pestle": preload("res://textures/itens/pestle.png"),
	"bronze_mix": preload("res://textures/itens/bronze_mix.png"),
	"copper_bar": preload("res://textures/itens/copper_bar.png"),
	"bronze_bar": preload("res://textures/itens/bronze_bar.png"),
	"brick": preload("res://textures/itens/brick.png"),
	"glass": preload("res://textures/itens/glass.png"),
}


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


## Ícone do item: a imagem de `textures/itens/<id>.png`. Item ainda sem imagem mostra a inicial
## do nome num círculo, até ganhar a sua.
static func draw_icon(canvas: CanvasItem, id: String, rect: Rect2, fade := 1.0) -> void:
	if TEXTURES.has(id):
		canvas.draw_texture_rect(TEXTURES[id], rect, false, Color(1, 1, 1, fade))
		return
	var center := rect.get_center()
	var s := rect.size.x
	canvas.draw_circle(center, s * 0.42, Color(UiStyle.BUTTON.lightened(0.2), fade))
	var font := ThemeDB.fallback_font
	var letter := String(Items.info(id).name).left(1)
	var size := int(s * 0.5)
	var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	canvas.draw_string(font, center + Vector2(-width * 0.5, size * 0.35), letter,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, fade))

