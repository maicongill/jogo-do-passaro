// Terreno toon. Luz em shaders/toon_light.gdshaderinc: sombra fria em um degrau e sombra
// projetada um degrau mais escura. Sem brilho: grama e terra são foscas.
// A cor do bioma vem da malha; rocha, neve e areia são recortadas em
// shaders/terrain_color.gdshaderinc, com borda dura, que a grama também usa.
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

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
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
