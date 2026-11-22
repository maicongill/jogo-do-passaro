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

void vertex() {
	// Só o tronco e os galhos das árvores balançam, com o mesmo vento da copa.
	if (vegetation) {
		VERTEX += tree_wind(VERTEX, MODEL_MATRIX, TIME);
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
