// Terreno toon. Parte do toon_base do projeto: sombra em 2 tons no matiz da cor base.
// A cor do bioma vem da malha; rocha, neve e areia são recortadas aqui, com borda dura,
// para mudarem na hora quando o parâmetro muda (e sem depender da resolução da malha).
shader_type spatial;

uniform float sea_level = 0.0;
uniform float snow_line = 105.0;
uniform float rock_slope = 0.3;
uniform float sand_height = 2.0;
uniform bool contours_on = false;
uniform float contour_interval = 10.0;

uniform vec3 rock_color : source_color = vec3(0.47, 0.47, 0.54);
uniform vec3 snow_color : source_color = vec3(0.87, 0.91, 0.97);
uniform vec3 sand_color : source_color = vec3(0.93, 0.84, 0.6);

uniform vec4 shade_tint : source_color = vec4(0.62, 0.66, 0.78, 1.0);
uniform float shade_threshold : hint_range(-1.0, 1.0) = 0.12;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.03;

varying vec3 world_position;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 p = world_position.xz;
	float large = value_noise(p * 0.018) * 0.65 + value_noise(p * 0.07) * 0.35;
	float small = value_noise(p * 0.3);
	float slope = 1.0 - world_normal.y;
	float height = world_position.y;

	// Manchas de tom com borda dura, como o gramado da referência grama_3.
	// A cor da malha é sRGB; o shader trabalha em espaço linear.
	vec3 color = pow(COLOR.rgb, vec3(2.2)) * mix(0.88, 1.1, step(0.5, large));

	float sand = step(height, sea_level + sand_height + (large - 0.5) * 2.0);
	color = mix(color, sand_color, sand);

	// COLOR.a zera perto dos rios: o barranco cavado é íngreme, mas não é rocha.
	float rock = step(rock_slope + (small - 0.5) * 0.08, slope) * step(0.5, COLOR.a);
	color = mix(color, rock_color * mix(0.85, 1.05, step(0.5, large)), rock);

	float snow = step(snow_line + (large - 0.5) * 30.0, height)
			* step(slope, rock_slope * 1.5 + 0.1);
	color = mix(color, snow_color, snow);

	// Abaixo da água o fundo escurece em degraus.
	float depth = clamp((sea_level - height) / 24.0, 0.0, 1.0);
	color *= 1.0 - floor(depth * 3.0) / 3.0 * 0.6;

	// Linhas de topografia: uma a cada intervalo de altura, e a cada cinco uma mais grossa.
	// A largura em pixels vem da variação da altura na tela, então a linha não engrossa na
	// encosta nem some no plano.
	if (contours_on) {
		float level = height / contour_interval;
		float spread = max(fwidth(level), 0.0001);
		float line = 1.0 - smoothstep(0.0, spread * 1.2, abs(fract(level + 0.5) - 0.5));
		float major_level = level / 5.0;
		float major_spread = max(fwidth(major_level), 0.0001);
		float major = 1.0 - smoothstep(0.0, major_spread * 2.2,
				abs(fract(major_level + 0.5) - 0.5));
		color = mix(color, vec3(0.08, 0.06, 0.04), max(line * 0.65, major * 0.9));
	}

	ALBEDO = color;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float shadow = smoothstep(0.45, 0.55, ATTENUATION);
	float lit = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndotl) * shadow;
	vec3 tone = mix(shade_tint.rgb, vec3(1.0), lit);
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
