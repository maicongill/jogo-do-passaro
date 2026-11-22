extends SceneTree
## Converte as imagens avulsas de fontes/icones/avulsos/<id>.png em textures/itens/<id>.png
## (128x128). Elas já vêm quadradas e com fundo transparente, em pixel art: a redução é sem
## suavizar, para cada pixel da arte continuar um quadrado nítido. Rodar da raiz do projeto:
##   godot --headless --script fontes/icones/recortar_avulsos.gd

const SRC := "res://fontes/icones/avulsos/"
const OUT := "res://textures/itens/"
const SIZE := 128


func _initialize() -> void:
	for file in DirAccess.get_files_at(SRC):
		if file.get_extension() != "png":
			continue
		var img := Image.load_from_file(SRC + file)
		assert(img.get_width() == img.get_height(), "%s não é quadrada" % file)
		assert(img.detect_alpha() != Image.ALPHA_NONE, "%s sem fundo transparente" % file)
		img.convert(Image.FORMAT_RGBA8)
		img.resize(SIZE, SIZE, Image.INTERPOLATE_NEAREST)
		var error := img.save_png(OUT + file)
		assert(error == OK, "Não gravou %s (erro %d)" % [file, error])
		print(file)
	quit()
