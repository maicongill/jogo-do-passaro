// Personagem do jogador (models/jogador.glb, fontes/jogador/). A cor vem da textura pintada do
// modelo; a luz é a toon comum (shaders/toon_light.gdshaderinc), com sombra lavanda, brilho
// contido e rim fino, como os props.
shader_type spatial;

#define TOON_SHADE vec4(0.6, 0.6, 0.78, 1.0)
#define TOON_CAST_SHADE vec4(0.44, 0.44, 0.62, 1.0)
#define TOON_HIGHLIGHT 0.15
#define TOON_HIGHLIGHT_SIZE 0.4
#define TOON_RIM 0.3
#define TOON_BOUNCE 0.2
#include "res://shaders/toon_light.gdshaderinc"
#include "res://shaders/clouds.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;

void fragment() {
	CLOUD_FRAGMENT;
	ALBEDO = texture(albedo_tex, UV).rgb;
	SPECULAR = 0.0;
	// Rugosidade 1: o contorno (outline_post) desenha o personagem inteiro.
	ROUGHNESS = 1.0;
}

void light() {
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	toon_light(NORMAL, LIGHT, VIEW, attenuation, LIGHT_COLOR, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
