extends SceneTree
## Recorta a folha de ícones em um PNG por item (128x128, fundo transparente) em
## textures/itens/<id>.png. Rodar da raiz do projeto:
##   godot --headless --script fontes/icones/recortar_folha.gd
## Cada desenho é um pedaço ligado de pixels visíveis; eles são ordenados por linha (metade de
## cima e de baixo) e da esquerda para a direita, na ordem de TOP e BOTTOM.
const SRC := "res://fontes/icones/Ícones de Mineração e Recursos.png"
const OUT := "res://textures/itens/"
const SIZE := 128
const MIN_PIXELS := 2000
## Na ordem da folha: linha de cima e linha de baixo, da esquerda para a direita. "" é desenho
## que fica na folha mas não vira ícone (a picareta e o machado de madeira saíram do jogo).
const TOP := ["", "stone_pickaxe", "iron_pickaxe", "steel_pickaxe",
		"", "stone_axe", "iron_axe", "steel_axe"]
const BOTTOM := ["wood", "stone", "iron_ore", "iron_bar", "steel_bar"]

func _initialize() -> void:
	var img := Image.load_from_file(SRC)
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	## Número do desenho de cada pixel (0 = fundo ou pedaço pequeno).
	var label := PackedInt32Array()
	label.resize(w * h)
	var boxes: Array[Rect2i] = []
	var ids: Dictionary = {}
	for y in h:
		for x in w:
			if seen[y * w + x] or img.get_pixel(x, y).a8 <= 10:
				continue
			var stack: Array[Vector2i] = [Vector2i(x, y)]
			seen[y * w + x] = 1
			var lo := Vector2i(x, y)
			var hi := Vector2i(x, y)
			var count := 0
			var pixels: Array[int] = []
			while not stack.is_empty():
				var p: Vector2i = stack.pop_back()
				count += 1
				pixels.append(p.y * w + p.x)
				lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
				hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var q := p + Vector2i(dx, dy)
						if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or seen[q.y * w + q.x]:
							continue
						if img.get_pixelv(q).a8 > 10:
							seen[q.y * w + q.x] = 1
							stack.append(q)
			if count >= MIN_PIXELS:
				var box := Rect2i(lo, hi - lo + Vector2i.ONE)
				boxes.append(box)
				ids[box] = boxes.size()
				for index in pixels:
					label[index] = boxes.size()
	var top := boxes.filter(func(b: Rect2i) -> bool: return b.get_center().y < h / 2)
	var bottom := boxes.filter(func(b: Rect2i) -> bool: return b.get_center().y >= h / 2)
	var by_x := func(a: Rect2i, b: Rect2i) -> bool: return a.position.x < b.position.x
	top.sort_custom(by_x)
	bottom.sort_custom(by_x)
	print("pedaços: ", top.size(), " em cima, ", bottom.size(), " embaixo")
	assert(top.size() == TOP.size() and bottom.size() == BOTTOM.size(), "Folha com outra quantidade de desenhos")
	for pair: Array in [[top, TOP], [bottom, BOTTOM]]:
		for i in pair[0].size():
			var box: Rect2i = (pair[0][i] as Rect2i).grow(4).intersection(Rect2i(0, 0, w, h))
			var id: String = pair[1][i]
			if id == "":
				continue
			# A versão em pixel art (recortar_avulsos.gd) vale no lugar da pintada.
			if FileAccess.file_exists("res://fontes/icones/avulsos/%s.png" % id):
				print(id, " pulado: tem imagem avulsa")
				continue
			var side := maxi(box.size.x, box.size.y)
			var pad := int(side * 0.04)
			var square := Image.create(side + pad * 2, side + pad * 2, false, Image.FORMAT_RGBA8)
			square.fill(Color(0.29, 0.2, 0.15, 0.0))
			# Só os pixels deste desenho, mais a borda quase transparente encostada nele: a caixa
			# de uma picareta pega a ponta da vizinha.
			var own: int = ids[pair[0][i]]
			var piece := Image.create(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
			piece.fill(Color(0.29, 0.2, 0.15, 0.0))
			for y in box.size.y:
				for x in box.size.x:
					var at := box.position + Vector2i(x, y)
					var mine := label[at.y * w + at.x] == own
					if not mine and label[at.y * w + at.x] == 0 and img.get_pixelv(at).a8 > 0:
						for dy in range(-2, 3):
							for dx in range(-2, 3):
								var q := at + Vector2i(dx, dy)
								if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h \
										and label[q.y * w + q.x] == own:
									mine = true
					if mine:
						piece.set_pixel(x, y, img.get_pixelv(at))
			square.blit_rect(piece, Rect2i(Vector2i.ZERO, box.size),
					Vector2i(pad + (side - box.size.x) / 2, pad + (side - box.size.y) / 2))
			square.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
			square.save_png(OUT + id + ".png")
			print(id, " ", box)
	quit()
