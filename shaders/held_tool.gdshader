// Ferramentas na mão do jogador (models/picareta_pedra.glb; a de madeira e o machado de madeira
// usam as mesmas rampas). Repete o
// material do Blender (fontes/picareta_madeira/LEIAME.md), como o quero_quero: a luz vira um
// degrau da rampa da cor, e o AO da cor por vértice multiplica o resultado.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/clouds.gdshaderinc"

// 0 cabo, 1 cabeça ou lâmina de madeira, 2 corda, 3 pedra (fontes/picareta_pedra/LEIAME.md).
uniform int ramp : hint_range(0, 3) = 0;
// Largura da passagem entre dois degraus, para a borda não serrilhar.
uniform float step_softness : hint_range(0.0, 0.1) = 0.015;

// Rampas do Blender em sRGB, quatro degraus por cor. A corda só tem três: repete o último,
// com início 2 (a luz nunca chega lá).
const vec3 RAMP_COLORS[16] = {
	vec3(0.42, 0.25, 0.22), vec3(0.66, 0.43, 0.28), vec3(0.85, 0.62, 0.40), vec3(0.95, 0.78, 0.55),
	vec3(0.30, 0.15, 0.15), vec3(0.50, 0.28, 0.20), vec3(0.68, 0.42, 0.26), vec3(0.82, 0.57, 0.36),
	vec3(0.52, 0.42, 0.40), vec3(0.74, 0.63, 0.48), vec3(0.90, 0.81, 0.62), vec3(0.90, 0.81, 0.62),
	vec3(0.30, 0.31, 0.38), vec3(0.46, 0.48, 0.56), vec3(0.64, 0.66, 0.74), vec3(0.80, 0.82, 0.88)
};
const float RAMP_STARTS[16] = {
	0.0, 0.22, 0.50, 0.85,
	0.0, 0.22, 0.50, 0.85,
	0.0, 0.22, 0.50, 2.0,
	0.0, 0.22, 0.50, 0.85
};
const float AO_FLOOR = 0.45;
// Degrau que vira o ALBEDO, a cor que a luz ambiente pinta.
const int RAMP_MID = 1;
// A luz do Blender: sol de força 4 sobre um difuso branco, sem luz do mundo.
const float SUN_TO_LEVEL = 4.0 / PI;

vec3 ramp_color(float level) {
	vec3 color = RAMP_COLORS[ramp * 4];
	for (int i = 1; i < 4; i++) {
		int k = ramp * 4 + i;
		float start = RAMP_STARTS[k];
		color = mix(color, RAMP_COLORS[k], smoothstep(start - step_softness, start + step_softness, level));
	}
	return pow(color, vec3(2.2));
}

void fragment() {
	CLOUD_FRAGMENT;
	ALBEDO = pow(RAMP_COLORS[ramp * 4 + RAMP_MID], vec3(2.2)) * mix(AO_FLOOR, 1.0, COLOR.r);
	SPECULAR = 0.0;
	// Rugosidade 1: leva o contorno de personagem (shaders/outline_post.gdshader).
	ROUGHNESS = 1.0;
}

void light() {
	// Sombra das nuvens (shaders/clouds.gdshaderinc) entra junto com a sombra projetada.
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	float shadow = smoothstep(0.42, 0.58, attenuation);
	float level = max(dot(NORMAL, LIGHT), 0.0) * shadow * SUN_TO_LEVEL;
	// O ALBEDO já é o degrau do meio; a luz troca ele pelo degrau certo.
	vec3 mid = pow(RAMP_COLORS[ramp * 4 + RAMP_MID], vec3(2.2));
	DIFFUSE_LIGHT += ramp_color(level) / mid * LIGHT_COLOR / PI;
}
