// Cor do chão, num lugar só para o terreno e a grama (guias/grama-pintada.md, 4.C). A grama
// chama a mesma função na posição da raiz e sai com a cor exata do chão onde nasce.
// O ruído `terrain_large` tem uma cópia em GDScript em scripts/terrain/grass_field.gd, que usa
// a mesma conta para a densidade da grama: se mudar aqui, mude lá também.

uniform float sea_level = 0.0;
uniform float snow_line = 105.0;
uniform float rock_slope = 0.3;
uniform float sand_height = 2.0;

// Manchas de tom dentro do gramado, em ruído Perlin com fbm e domínio entortado: as manchas
// são grandes, de borda macia e escorrem umas nas outras, como tinta. O lado escuro puxa para
// o verde frio, o claro para o amarelo. Cada bioma tem a sua força (0 desliga) e o seu
// tamanho de mancha, em metros; a floresta vale também para os vales da montanha.
uniform float detail_plains : hint_range(0.0, 1.0) = 0.6;
uniform float detail_forest : hint_range(0.0, 1.0) = 0.6;
uniform float detail_size_plains = 14.0;
uniform float detail_size_forest = 10.0;
uniform vec3 detail_dark = vec3(0.66, 0.79, 0.72);
uniform vec3 detail_light = vec3(1.0, 1.0, 0.8);
uniform float detail_light_boost : hint_range(1.0, 1.5) = 1.15;

// Terra nas clareiras do gramado. A clareira é o mesmo ruído que o GrassField usa para a
// densidade (terrain_large mais um detalhe), com os limites de cada bioma: onde a grama acaba,
// aparece a textura de terra, que se repete a cada `dirt_size` metros.
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float dirt_size = 6.0;
uniform float dirt_plains : hint_range(0.0, 1.0) = 1.0;
uniform float dirt_forest : hint_range(0.0, 1.0) = 1.0;
uniform float clearing_plains = 0.35;
uniform float full_plains = 0.65;
uniform float clearing_forest = 0.35;
uniform float full_forest = 0.65;
// Tamanho das clareiras: escala o ruído grande, 2 deixa cada clareira duas vezes maior.
uniform float clearing_size_plains = 1.0;
uniform float clearing_size_forest = 1.0;
// Até que parte da densidade a grama vira terra: 0.15 quer dizer onde a grama tem menos de 15%.
uniform float dirt_edge = 0.15;
// Largura da passagem de grama para terra: 0 é borda seca, 1 é uma faixa larga e manchada.
uniform float dirt_softness : hint_range(0.0, 1.0) = 0.6;
// Aparência: 0 em `dirt_mix` usa uma leitura só da textura (repete mais); `dirt_tone` é a
// força das manchas de terra úmida e seca, que têm `dirt_tone_size` metros.
uniform float dirt_mix : hint_range(0.0, 1.0) = 1.0;
uniform float dirt_brightness = 1.0;
uniform float dirt_tone = 1.0;
uniform float dirt_tone_size = 25.0;

uniform vec3 rock_color : source_color = vec3(0.47, 0.47, 0.54);
uniform vec3 snow_color : source_color = vec3(0.87, 0.91, 0.97);
uniform vec3 sand_color : source_color = vec3(0.93, 0.84, 0.6);

// Sorteio sem seno: o `sin` de número grande perde precisão na placa de vídeo e dava valores
// diferentes da cópia em GDScript longe da origem (a terra cortava em linha reta).
float terrain_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float terrain_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(terrain_hash(i), terrain_hash(i + vec2(1.0, 0.0)), u.x),
			mix(terrain_hash(i + vec2(0.0, 1.0)), terrain_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Manchas de tom de 15 a 55 m.
float terrain_large(vec2 p) {
	return terrain_noise(p * 0.018) * 0.65 + terrain_noise(p * 0.07) * 0.35;
}

// Ruído Perlin (gradiente) de 0 a 1. Diferente do ruído de valor, não marca a grade.
float terrain_perlin(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = terrain_hash(i) * 6.2831853;
	float b = terrain_hash(i + vec2(1.0, 0.0)) * 6.2831853;
	float c = terrain_hash(i + vec2(0.0, 1.0)) * 6.2831853;
	float d = terrain_hash(i + vec2(1.0, 1.0)) * 6.2831853;
	float n = mix(mix(dot(vec2(cos(a), sin(a)), f), dot(vec2(cos(b), sin(b)), f - vec2(1.0, 0.0)), u.x),
			mix(dot(vec2(cos(c), sin(c)), f - vec2(0.0, 1.0)),
					dot(vec2(cos(d), sin(d)), f - vec2(1.0, 1.0)), u.x), u.y);
	return n * 0.7 + 0.5;
}

// Quatro oitavas, cada uma girada para as camadas não se alinharem.
float terrain_fbm(vec2 p) {
	const mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float sum = 0.0;
	float amp = 0.5;
	for (int k = 0; k < 4; k++) {
		sum += terrain_perlin(p) * amp;
		p = turn * p * 2.03 + 7.1;
		amp *= 0.5;
	}
	return sum / 0.9375;
}

// Fator de tom das manchas: menor que 1 nas escuras, maior nas claras. O domínio entortado
// pelo próprio fbm faz as manchas se ligarem em veios em vez de ficarem soltas.
vec3 terrain_brush(vec2 p, float size, float strength) {
	if (strength <= 0.0) {
		return vec3(1.0);
	}
	vec2 q = p / max(size, 0.5);
	vec2 warp = vec2(terrain_fbm(q * 0.6), terrain_fbm(q * 0.6 + vec2(5.2, 1.3))) - 0.5;
	float n = terrain_fbm(q + warp * 3.0);
	// O fbm fica quase todo entre 0.35 e 0.65, por isso os limites abaixo são estreitos.
	// Fibra fina esticada na direção do entortamento, como o rastro do pincel.
	vec2 along = normalize(warp + vec2(0.001, 0.0));
	vec2 fiber = vec2(dot(p, along), dot(p, vec2(-along.y, along.x)));
	n += (terrain_perlin(fiber * vec2(0.35, 1.4)) - 0.5) * 0.06;
	vec3 dark = mix(detail_dark, vec3(1.0), smoothstep(0.39, 0.46, n));
	vec3 light = mix(vec3(1.0), detail_light * detail_light_boost, smoothstep(0.54, 0.61, n));
	return mix(vec3(1.0), dark * light, strength);
}

// Média das manchas, para o chão longe (terrain_ground_color_lod): o fbm cai no lado escuro
// em 22,1% do chão e no claro em 22% (medido numa cópia do ruído em 200 mil pontos). Os dois
// lados nunca se somam no mesmo ponto, então a média do produto é a soma das duas médias.
vec3 terrain_brush_average(float strength) {
	vec3 average = 1.0 + (detail_dark - 1.0) * 0.221
			+ (detail_light * detail_light_boost - 1.0) * 0.22;
	return mix(vec3(1.0), average, strength);
}

// As manchas de cada bioma. Na faixa de transição as duas são calculadas e misturadas, para o
// tamanho não esticar o desenho.
vec3 terrain_brush_mix(vec2 p, float forest) {
	if (forest <= 0.01) {
		return terrain_brush(p, detail_size_plains, detail_plains);
	}
	if (forest >= 0.99) {
		return terrain_brush(p, detail_size_forest, detail_forest);
	}
	return mix(terrain_brush(p, detail_size_plains, detail_plains),
			terrain_brush(p, detail_size_forest, detail_forest), forest);
}

// Ruído das clareiras (cópia em GrassField._clearing_noise): o grande no tamanho pedido e
// um detalhe pequeno que quebra a borda redonda.
float terrain_clearing_noise(vec2 p, float size) {
	return terrain_large(p / max(size, 0.05)) + (terrain_noise(p * 0.4) - 0.5) * 0.25;
}

// Quanto o ponto é terra sem grama, de 0 a 1. `meadow` é o peso de grama do chão (0 fora
// da planície, floresta e vales, e na água). Com `smooth_edge` a borda sai sem os ruídos
// Perlin que a entortam: fica a forma grande da clareira, para o chão longe.
float terrain_bare(vec2 p, float forest, float meadow, bool smooth_edge) {
	float strength = mix(dirt_plains, dirt_forest, forest) * step(0.5, meadow);
	if (strength <= 0.0) {
		return 0.0;
	}
	float n = terrain_clearing_noise(p, clearing_size_plains);
	if (clearing_size_forest != clearing_size_plains && forest > 0.0) {
		n = mix(n, terrain_clearing_noise(p, clearing_size_forest), forest);
	}
	float amount = smoothstep(mix(clearing_plains, clearing_forest, forest),
			mix(full_plains, full_forest, forest), n);
	float soft = max(dirt_softness, 0.02);
	if (smooth_edge) {
		return (1.0 - smoothstep(dirt_edge * (1.0 - soft * 0.8), dirt_edge * (1.0 + soft * 1.5),
				amount)) * strength;
	}
	// Borda torta, como pincelada.
	amount += (terrain_perlin(p * 0.35) - 0.5) * 0.12;
	float bare = 1.0 - smoothstep(dirt_edge * (1.0 - soft * 0.8), dirt_edge * (1.0 + soft * 1.5),
			amount);
	// Na faixa de passagem a terra entra em manchas, não num degradê liso.
	float wobble = terrain_perlin(p * 0.6) * 0.6 + terrain_perlin(p * 1.7) * 0.4 - 0.5;
	bare = clamp(bare + wobble * bare * (1.0 - bare) * 4.0 * soft, 0.0, 1.0);
	return bare * strength;
}

// Terra sem cara de ladrilho: duas leituras da textura, em tamanhos e giros diferentes,
// trocadas por um ruído, e manchas grandes de terra mais úmida ou mais seca por cima.
vec3 terrain_dirt(vec2 p) {
	vec2 a = p / dirt_size;
	vec2 b = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / (dirt_size * 2.3) + 0.37;
	float pick = smoothstep(0.35, 0.65,
			terrain_perlin(p / (dirt_size * 2.5)) * 0.7 + terrain_perlin(p / dirt_size) * 0.3);
	vec3 dirt = mix(texture(dirt_tex, a).rgb, texture(dirt_tex, b).rgb, pick * dirt_mix);
	vec2 t = p / max(dirt_tone_size, 1.0);
	float tone = terrain_perlin(t) * 0.6 + terrain_perlin(t * 2.75) * 0.4;
	vec3 shade = mix(vec3(0.78, 0.8, 0.84), vec3(1.15, 1.08, 1.0), smoothstep(0.3, 0.7, tone));
	return dirt * mix(vec3(1.0), shade, dirt_tone) * dirt_brightness;
}

// Cor média da terra, para o chão longe: o último mipmap é a média da textura, e as manchas
// úmidas e secas ocupam metade do chão cada (medido como em terrain_brush_average).
vec3 terrain_dirt_average() {
	vec3 dirt = textureLod(dirt_tex, vec2(0.5), 16.0).rgb;
	vec3 shade = mix(vec3(0.78, 0.8, 0.84), vec3(1.15, 1.08, 1.0), 0.5);
	return dirt * mix(vec3(1.0), shade, dirt_tone) * dirt_brightness;
}

// `biome` é a cor do bioma em sRGB, como vem da malha; `river` é o COLOR.a da malha, que zera
// perto dos rios. `forest` vai de 0 na planície a 1 na floresta e nos vales da montanha;
// `valley` é o fundo do vale, que fica gramado mesmo acima da linha da neve; `meadow` é o
// peso de grama. Com `dirt_color` falso a terra não pinta, só tira a grama (para os tufos,
// que leem a cor no vertex e não podem ler a textura).
// `grass` sai 1 onde o chão é gramado (nem areia, rocha, neve ou fundo d'água).
// `far` vai de 0 a 1 com a distância: em 1 as manchas e a textura de terra viram as suas
// cores médias, e só a forma grande das clareiras continua. Longe o desenho fino já não se
// lê (e cintila), e é a parte mais cara do chão.
vec3 terrain_ground_color_lod(vec3 biome, float river, float forest, float valley,
		float meadow, bool dirt_color, vec3 position, float slope, float far, out float grass) {
	vec2 p = position.xz;
	float large = terrain_large(p);
	float small = terrain_noise(p * 0.3);
	float height = position.y;

	vec3 brush = vec3(1.0);
	float bare = 0.0;
	vec3 dirt = vec3(0.0);
	if (far < 1.0) {
		brush = terrain_brush_mix(p, forest);
		bare = terrain_bare(p, forest, meadow, false);
		if (dirt_color && bare > 0.0) {
			dirt = terrain_dirt(p);
		}
	}
	if (far > 0.0) {
		brush = mix(brush, mix(terrain_brush_average(detail_plains),
				terrain_brush_average(detail_forest), forest), far);
		float far_bare = terrain_bare(p, forest, meadow, true);
		if (dirt_color && max(bare, far_bare) > 0.0) {
			dirt = mix(dirt, terrain_dirt_average(), far);
		}
		bare = mix(bare, far_bare, far);
	}

	// A cor da malha é sRGB; o shader trabalha em espaço linear.
	vec3 color = pow(biome, vec3(2.2)) * brush;
	if (dirt_color) {
		color = mix(color, dirt, bare);
	}

	float sand = step(height, sea_level + sand_height + (large - 0.5) * 2.0);
	color = mix(color, sand_color, sand);

	// O barranco cavado pelo rio é íngreme, mas não é rocha.
	float rock = step(rock_slope + (small - 0.5) * 0.08, slope) * step(0.5, river);
	color = mix(color, rock_color * mix(0.85, 1.05, step(0.5, large)), rock);

	float snow = step(snow_line + (large - 0.5) * 30.0, height)
			* step(slope, rock_slope * 1.5 + 0.1) * step(valley, 0.5);
	color = mix(color, snow_color, snow);

	// Abaixo da água o fundo escurece em degraus.
	float depth = clamp((sea_level - height) / 24.0, 0.0, 1.0);
	color *= 1.0 - floor(depth * 3.0) / 3.0 * 0.6;

	grass = (1.0 - max(max(max(sand, rock), snow), bare)) * step(sea_level, height);
	return color;
}

vec3 terrain_ground_color(vec3 biome, float river, float forest, float valley, float meadow,
		bool dirt_color, vec3 position, float slope, out float grass) {
	return terrain_ground_color_lod(biome, river, forest, valley, meadow, dirt_color, position,
			slope, 0.0, grass);
}
