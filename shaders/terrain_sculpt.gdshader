// Chão esculpido pelo jogador (TerrainSculpt). Igual ao terrain_toon.gdshader, mais as
// camadas: CUSTOM0.x é quanto o ponto foi mexido e CUSTOM0.y o material (TerrainSculpt.Ground:
// 0 terra, 1 pedra, 2 cobre, 3 estanho, 4 ferro). Onde nada mudou a cor é a do chão de sempre;
// o que foi mexido mostra o material. O material vai sem interpolar (flat): um triângulo é de
// um material só, e o veio aparece em facetas, sem cores misturadas na borda.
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
// Tamanho das manchas da pedra, em metros.
uniform float stone_size = 1.5;
// Minérios: pedra mais escura com pedras de cor. A mancha clara e a escura de cada um.
uniform vec3 copper_color : source_color = vec3(0.86, 0.5, 0.24);
uniform vec3 copper_accent : source_color = vec3(0.24, 0.66, 0.55);
uniform vec3 tin_color : source_color = vec3(0.86, 0.88, 0.92);
uniform vec3 tin_accent : source_color = vec3(0.36, 0.34, 0.4);
uniform vec3 iron_color : source_color = vec3(0.62, 0.28, 0.18);
uniform vec3 iron_accent : source_color = vec3(0.36, 0.18, 0.14);
// Tamanho das pedras de cor, em metros.
uniform float ore_size = 0.35;

varying vec3 world_position;
varying vec3 world_normal;
varying float dug;
varying flat float ground;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	dug = CUSTOM0.x;
	ground = CUSTOM0.y;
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

// Pedra tingida da cor escura do minério, com pedras da cor clara, em degraus como o resto:
// de longe o veio já se destaca da pedra.
vec3 ore(vec3 p, vec3 light, vec3 accent) {
	vec3 q = p / ore_size;
	float n = terrain_noise(q.xz + q.y * 1.3) * 0.55 + terrain_noise(q.zy * 1.7 + 3.1) * 0.45;
	vec3 color = mix(stone(p) * 0.8, accent, 0.5);
	color = mix(color, light, step(0.55, n));
	return color;
}

vec3 ground_color(float id, vec3 p, vec3 n) {
	if (id < 0.5) {
		return triplanar_dirt(p, n);
	} else if (id < 1.5) {
		return stone(p);
	} else if (id < 2.5) {
		return ore(p, copper_color, copper_accent);
	} else if (id < 3.5) {
		return ore(p, tin_color, tin_accent);
	}
	return ore(p, iron_color, iron_accent);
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

	// Transição curta: num meio-termo a cor de baixo seria a do chão íngreme, que é rocha.
	float dug_amount = smoothstep(0.0, 0.08, dug);
	if (dug_amount > 0.0) {
		color = mix(color, ground_color(ground, world_position, world_normal), dug_amount);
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
