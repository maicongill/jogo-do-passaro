// Chão esculpido pelo jogador (TerrainSculpt). Igual ao terrain_toon.gdshader, mais as
// camadas: CUSTOM0.x é quanto o ponto foi mexido e CUSTOM0.y quanto dele é pedra. Onde nada
// mudou a cor é a do chão de sempre; o que foi mexido vira terra, e pedra mais fundo.
// TerrainSculpt.sync_material copia para cá os uniforms do material do chão com o mesmo nome.
shader_type spatial;

// Sombra puxada para o azul do céu, como antes; a projetada desce um degrau.
#define TOON_SHADE vec4(0.62, 0.66, 0.8, 1.0)
#define TOON_CAST_SHADE vec4(0.48, 0.53, 0.68, 1.0)
#define TOON_THRESHOLD 0.12
#define TOON_SOFTNESS 0.04
#define TOON_RIM 0.12
#include "res://shaders/toon_light.gdshaderinc"
#include "res://shaders/clouds.gdshaderinc"

#include "res://shaders/terrain_color.gdshaderinc"

uniform bool contours_on = false;
// Onde o chão fica com cores lisas (terrain_ground_color_lod): o desenho fino some aos poucos
// de 70% desta distância até ela. O ChunkManager passa a distância do chão mais simples.
uniform float flat_distance = 800.0;
uniform float contour_interval = 10.0;
// Chão revolvido em volta da argila e da pedra (UV2.y, ChunkBuilder._clear_flat_grass). A
// textura se repete a cada `deposit_ground_size` metros; `deposit_ground_jag` é quanto o ruído
// recorta a borda, que é dura como as outras do chão.
uniform sampler2D deposit_ground_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float deposit_ground_size = 3.0;
uniform float deposit_ground_jag : hint_range(0.0, 1.0) = 0.35;
// Tamanho das manchas da pedra, em metros.
uniform float stone_size = 1.5;

varying vec3 world_position;
varying vec3 world_normal;
varying vec2 layers;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	layers = CUSTOM0.xy;
}

// A terra é lida nos três planos e misturada pela normal: nas paredes cavadas a textura não
// estica.
vec3 triplanar_dirt(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	return terrain_dirt(p.zy) * w.x + terrain_dirt(p.xz) * w.y + terrain_dirt(p.xy) * w.z;
}

vec3 stone(vec3 p) {
	vec3 q = p / stone_size;
	float n = terrain_noise(q.xz + q.y * 1.7) * 0.6 + terrain_noise(q.zy * 2.3) * 0.4;
	// Em degraus, como a pintura toon do resto.
	float band = floor(n * 3.0) / 3.0;
	return rock_color * mix(0.78, 1.05, band);
}

void fragment() {
	CLOUD_FRAGMENT;
	float height = world_position.y;
	float grass;
	// UV: quanto o chão é floresta ou vale, e quanto é fundo de vale; UV2.x: peso de grama
	// (ChunkBuilder).
	float far = smoothstep(flat_distance * 0.7, flat_distance,
			length(world_position.xz - CAMERA_POSITION_WORLD.xz));
	vec3 color = terrain_ground_color_lod(COLOR.rgb, COLOR.a, UV.x, UV.y, UV2.x, true,
			world_position, 1.0 - world_normal.y, far, grass);
	if (UV2.y > 0.0) {
		vec2 p = world_position.xz;
		float jag = (terrain_noise(p * 0.9) * 0.6 + terrain_noise(p * 2.7) * 0.4 - 0.5)
				* deposit_ground_jag;
		float ground = smoothstep(0.47, 0.53, UV2.y + jag);
		vec3 dug = mix(texture(deposit_ground_tex, p / deposit_ground_size).rgb,
				textureLod(deposit_ground_tex, vec2(0.5), 16.0).rgb, far);
		color = mix(color, dug, ground);
	}

	// Transição curta: num meio-termo a cor de baixo seria a do chão íngreme, que é rocha.
	float dug_amount = smoothstep(0.0, 0.08, layers.x);
	if (dug_amount > 0.0) {
		vec3 layer = mix(triplanar_dirt(world_position, world_normal), stone(world_position),
				step(0.5, layers.y));
		color = mix(color, layer, dug_amount);
	}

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
	// Sombra das nuvens (shaders/clouds.gdshaderinc) entra junto com a sombra projetada.
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	toon_light(NORMAL, LIGHT, VIEW, attenuation, LIGHT_COLOR, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
