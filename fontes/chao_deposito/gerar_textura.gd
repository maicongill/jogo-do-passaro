## Gera textures/chao_deposito.png: terra revolvida com pedrisco, no traço de
## textures/terra_pincelada.png (manchas em poucos tons e pedrinhas com luz dura).
## Rodar da pasta do projeto:
##   godot --headless --script fontes/chao_deposito/gerar_textura.gd
extends SceneTree

const SIZE := 512
const OUT := "res://textures/chao_deposito.png"
## Terra um pouco mais escura e avermelhada que a das clareiras, perto da base dos depósitos.
const TONES: Array[Color] = [
	Color8(92, 58, 36), Color8(112, 72, 44), Color8(132, 88, 54), Color8(150, 104, 66),
]
const PEBBLE := Color8(176, 170, 168)
const PEBBLE_LIGHT := Color8(214, 210, 204)
const PEBBLE_SHADE := Color8(118, 108, 104)
const PEBBLE_SHADOW := Color8(70, 44, 28)


func _init() -> void:
	var blotch := FastNoiseLite.new()
	blotch.seed = 7
	blotch.frequency = 0.012
	blotch.fractal_octaves = 4
	var grain := FastNoiseLite.new()
	grain.seed = 11
	grain.frequency = 0.09
	var big := blotch.get_seamless_image(SIZE, SIZE)
	var small := grain.get_seamless_image(SIZE, SIZE)

	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			var v := big.get_pixel(x, y).r * 0.8 + small.get_pixel(x, y).r * 0.2
			# Poucos tons com borda dura, como pinceladas.
			var band := clampi(int((v - 0.25) / 0.5 * TONES.size()), 0, TONES.size() - 1)
			image.set_pixel(x, y, TONES[band])

	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	# Pedrisco miúdo e algumas pedras maiores, mais denso que na terra das clareiras.
	for k in 900:
		_pebble(image, rng, rng.randf_range(1.2, 2.6))
	for k in 140:
		_pebble(image, rng, rng.randf_range(3.0, 6.0))

	var error := image.save_png(OUT)
	assert(error == OK, "não salvou %s: %s" % [OUT, error_string(error)])
	print("salvo ", OUT)
	quit()


## Elipse com sombra no chão embaixo à direita, lado claro em cima à esquerda e lado escuro
## embaixo. Repete nas bordas para a textura emendar.
func _pebble(image: Image, rng: RandomNumberGenerator, radius: float) -> void:
	var center := Vector2(rng.randf() * SIZE, rng.randf() * SIZE)
	var stretch := rng.randf_range(0.55, 1.0)
	var angle := rng.randf() * TAU
	var tint := rng.randf_range(0.85, 1.1)
	var reach := int(ceil(radius)) + 2
	for pass_index in 2:
		for dy in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var offset := Vector2(dx, dy)
				if pass_index == 0:
					offset -= Vector2(1.0, 1.0)
				var local := offset.rotated(-angle)
				local.y /= stretch
				var d := local.length() / radius
				if d > 1.0:
					continue
				var color := PEBBLE_SHADOW
				if pass_index == 1:
					var lit := offset.normalized().dot(Vector2(-0.7, -0.7)) if offset != Vector2.ZERO else 0.0
					color = PEBBLE * tint
					if d > 0.45 and lit > 0.3:
						color = PEBBLE_LIGHT * tint
					elif d > 0.55 and lit < -0.3:
						color = PEBBLE_SHADE * tint
				var px := posmod(int(center.x) + dx, SIZE)
				var py := posmod(int(center.y) + dy, SIZE)
				image.set_pixel(px, py, color)
