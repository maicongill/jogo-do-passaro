// Rochas, cactos e troncos. Luz em shaders/toon_light.gdshaderinc, com brilho macio e rim
// fino como a esfera de referência, mais contidos que nela porque são superfícies foscas.
// A cor vem da malha (sRGB) e da instância.
shader_type spatial;

#define TOON_SHADE vec4(0.55, 0.55, 0.74, 1.0)
#define TOON_CAST_SHADE vec4(0.4, 0.4, 0.58, 1.0)
#define TOON_HIGHLIGHT 0.22
#define TOON_HIGHLIGHT_SIZE 0.42
#define TOON_RIM 0.3
#define TOON_BOUNCE 0.25
#include "res://shaders/toon_light.gdshaderinc"
#include "res://shaders/clouds.gdshaderinc"
#include "res://shaders/tree_wind.gdshaderinc"

// Ligado nos troncos: o contorno (outline_post) reconhece a árvore pela rugosidade 0,5.
uniform bool vegetation = false;
// Desligado no cacto: a rugosidade 0,25 faz o contorno pular a peça sempre.
uniform bool outline = true;
// Ligado nas estruturas de blocos (torre): a rugosidade 0,75 faz o contorno desenhar só a
// silhueta, sem a linha de quina em cada bloco, que escurecia a parede inteira de longe.
uniform bool silhouette_only = false;
// Ligado nos depósitos: a base segue o relevo. O INSTANCE_CUSTOM traz os desníveis do chão numa
// grade 3 x 3 de meio lado `ground_fit_radius` (TerrainChunk._with_ground_fit), sem o centro.
uniform bool follow_ground = false;
uniform float ground_fit_radius = 2.2;
uniform float ground_fit_steps = 128.0;
uniform float ground_fit_levels = 1024.0;
// Do menu: 0 deixa a base reta, 1 segue o relevo por inteiro; e quanto o depósito sobe ou desce,
// em metros do mundo.
uniform float ground_fit_strength : hint_range(0.0, 1.0) = 1.0;
uniform float ground_height = 0.0;

// Desnível do chão, no espaço do objeto, sob o ponto (x, z) do objeto.
float ground_rise(vec2 at, vec4 packed) {
	float levels[8];
	for (int k = 0; k < 4; k++) {
		float high = floor(packed[k] / ground_fit_levels);
		levels[k * 2] = high;
		levels[k * 2 + 1] = packed[k] - high * ground_fit_levels;
	}
	float grid[9];
	int next = 0;
	for (int cell = 0; cell < 9; cell++) {
		if (cell == 4) {
			grid[cell] = 0.0;
		} else {
			grid[cell] = (levels[next] - ground_fit_levels * 0.5) / ground_fit_steps;
			next++;
		}
	}
	vec2 g = clamp(at / ground_fit_radius + 1.0, 0.0, 1.999);
	ivec2 c = ivec2(floor(g));
	vec2 f = g - vec2(c);
	float a = grid[c.y * 3 + c.x];
	float b = grid[c.y * 3 + c.x + 1];
	float d = grid[(c.y + 1) * 3 + c.x];
	float e = grid[(c.y + 1) * 3 + c.x + 1];
	return mix(mix(a, b, f.x), mix(d, e, f.x), f.y);
}

void vertex() {
	// Só o tronco e os galhos das árvores balançam, com o mesmo vento da copa.
	if (vegetation) {
		VERTEX += tree_wind(VERTEX, MODEL_MATRIX, TIME);
	}
	if (follow_ground) {
		VERTEX.y += ground_rise(VERTEX.xz, INSTANCE_CUSTOM) * ground_fit_strength
				+ ground_height / length(MODEL_MATRIX[0].xyz);
	}
}

void fragment() {
	CLOUD_FRAGMENT;
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	SPECULAR = 0.0;
	ROUGHNESS = !outline ? 0.25 : vegetation ? 0.5 : silhouette_only ? 0.75 : 1.0;
}

void light() {
	// Sombra das nuvens (shaders/clouds.gdshaderinc) entra junto com a sombra projetada.
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	toon_light(NORMAL, LIGHT, VIEW, attenuation, LIGHT_COLOR, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
