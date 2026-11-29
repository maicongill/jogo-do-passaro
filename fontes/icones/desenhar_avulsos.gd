extends SceneTree
## Desenha em código os ícones avulsos que não vieram prontos (corda, engrenagem de madeira e
## fogueira), em pixel art 16x16 no estilo dos outros: contorno quase preto, luz no alto à
## esquerda e sombra embaixo à direita. Grava em fontes/icones/avulsos/<id>.png; depois rode
## recortar_avulsos.gd. Rodar da raiz do projeto:
##   godot --headless --script fontes/icones/desenhar_avulsos.gd

const OUT := "res://fontes/icones/avulsos/"
const N := 16
const OUTLINE := Color8(11, 10, 20)
const WOOD := [Color8(166, 98, 52), Color8(124, 70, 38), Color8(70, 38, 24)]
const ROPE := [Color8(226, 196, 128), Color8(184, 146, 84), Color8(118, 86, 44)]
const STONE := [Color8(176, 180, 190), Color8(128, 132, 144), Color8(84, 88, 100)]
const FIRE := {"Y": Color8(255, 226, 102), "O": Color8(246, 152, 36), "R": Color8(214, 70, 28)}

## Fogueira desenhada à mão: chama, dois troncos e a roda de pedras.
## K contorno, Y/O/R fogo, w/m/d madeira, c ponta cortada do tronco, g/s/z pedra.
const CAMPFIRE := [
	"................",
	"........K.......",
	".......KRK......",
	"...K...KRK..K...",
	"..KRK.KROK.KRK..",
	"..KROKKROOKKROK.",
	"..KROOKROYOKROK.",
	"...KROOROYYOOK..",
	"...KROYOYYYYOK..",
	"..KKROYYYYYORKK.",
	"..KKKKOYYOKKKK..",
	".KcKwwKKKKwwKcK.",
	".KcKmmmmmmmmKcK.",
	".KKKKKKKKKKKKKK.",
	"KgszKgszKgszKgzK",
	".KKK.KKK.KKK.KK.",
]


func _initialize() -> void:
	_save("rope", _rope())
	_save("wood_gear", _gear())
	_save("campfire", _from_rows(CAMPFIRE))
	quit()


## Rolo de corda: um anel com as voltas em listras diagonais.
func _rope() -> Image:
	var img := _blank()
	for y in N:
		for x in N:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(8, 8))
			if d <= 7.5 and d >= 2.3:
				var shade := 2 if x + y > 20 else (0 if x + y < 11 else 1)
				var stripe := posmod(x - y, 3) == 0
				img.set_pixel(x, y, ROPE[mini(shade + (1 if stripe else 0), 2)])
	_outline(img)
	return img


## Engrenagem de madeira: seis dentes largos (o contorno come um pixel de cada lado) e o furo
## do eixo no meio.
func _gear() -> Image:
	var img := _blank()
	for y in N:
		for x in N:
			var p := Vector2(x + 0.5, y + 0.5) - Vector2(8, 8)
			var tooth := cos(6.0 * p.angle()) > -0.1
			var radius := 7.6 if tooth else 5.4
			if p.length() <= radius and p.length() >= 1.5:
				var shade := 2 if x + y > 20 else (0 if x + y < 12 else 1)
				# Aro de madeira mais escuro em volta do furo.
				if p.length() < 3.0:
					shade = mini(shade + 1, 2)
				img.set_pixel(x, y, WOOD[shade])
	_outline(img)
	return img


func _from_rows(rows: Array) -> Image:
	assert(rows.size() == N, "Desenho com %d linhas" % rows.size())
	var colors := {"K": OUTLINE, "w": WOOD[0], "m": WOOD[1], "d": WOOD[2],
			"c": ROPE[0], "g": STONE[0], "s": STONE[1], "z": STONE[2]}
	colors.merge(FIRE)
	var img := _blank()
	for y in N:
		var row: String = rows[y]
		assert(row.length() == N, "Linha %d com %d colunas" % [y, row.length()])
		for x in N:
			if row[x] != ".":
				assert(colors.has(row[x]), "Cor desconhecida: %s" % row[x])
				img.set_pixel(x, y, colors[row[x]])
	return img


## Pinta de contorno os pixels do desenho que encostam no fundo (ou na borda da imagem).
func _outline(img: Image) -> void:
	var edge: Array[Vector2i] = []
	for y in N:
		for x in N:
			if img.get_pixel(x, y).a == 0.0:
				continue
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var q := Vector2i(x, y) + step
				if q.x < 0 or q.y < 0 or q.x >= N or q.y >= N or img.get_pixelv(q).a == 0.0:
					edge.append(Vector2i(x, y))
					break
	for p in edge:
		img.set_pixelv(p, OUTLINE)


func _blank() -> Image:
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


func _save(id: String, img: Image) -> void:
	var error := img.save_png(OUT + id + ".png")
	assert(error == OK, "Não gravou %s (erro %d)" % [id, error])
	print(id)
