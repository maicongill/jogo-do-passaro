// Quero-quero anime (models/quero_quero_anime.glb). Repete o material do Blender
// (fontes/quero_quero_anime/LEIAME.md), como o prop_cactus: a luz vira um degrau da rampa da
// cor, e o AO da cor por vértice multiplica o resultado. A sombra de cada cor puxa para o
// lavanda, então ela não é a cor base escurecida. Sem brilho e sem rim.
// Um material por cor: `ramp` diz qual rampa usar.
shader_type spatial;

#include "res://shaders/clouds.gdshaderinc"

// 0 branco, 1 cinza, 2 preto, 3 oliva, 4 bronze, 5 vermelho, 6 bico, 7 pupila.
uniform int ramp : hint_range(0, 7) = 0;
// Largura da passagem entre dois degraus, para a borda não serrilhar.
uniform float step_softness : hint_range(0.0, 0.1) = 0.015;

// Rampas do Blender em sRGB, quatro degraus por cor. As cores com menos degraus repetem o
// último, com início 2 (a luz nunca chega lá).
const vec3 RAMP_COLORS[32] = {
	vec3(0.56, 0.58, 0.72), vec3(0.78, 0.80, 0.88), vec3(0.97, 0.96, 0.92), vec3(0.97, 0.96, 0.92),
	vec3(0.40, 0.41, 0.53), vec3(0.60, 0.61, 0.67), vec3(0.79, 0.79, 0.78), vec3(0.79, 0.79, 0.78),
	vec3(0.07, 0.07, 0.12), vec3(0.14, 0.14, 0.20), vec3(0.27, 0.27, 0.33), vec3(0.27, 0.27, 0.33),
	vec3(0.26, 0.27, 0.30), vec3(0.41, 0.40, 0.35), vec3(0.56, 0.53, 0.42), vec3(0.70, 0.66, 0.50),
	vec3(0.36, 0.23, 0.24), vec3(0.60, 0.37, 0.24), vec3(0.79, 0.53, 0.31), vec3(0.79, 0.53, 0.31),
	vec3(0.46, 0.17, 0.25), vec3(0.74, 0.29, 0.32), vec3(0.89, 0.44, 0.42), vec3(0.89, 0.44, 0.42),
	vec3(0.58, 0.24, 0.32), vec3(0.86, 0.39, 0.40), vec3(0.97, 0.56, 0.52), vec3(0.97, 0.56, 0.52),
	vec3(0.03, 0.03, 0.05), vec3(0.10, 0.08, 0.10), vec3(0.10, 0.08, 0.10), vec3(0.10, 0.08, 0.10)
};
const float RAMP_STARTS[32] = {
	0.0, 0.22, 0.50, 2.0,
	0.0, 0.22, 0.50, 2.0,
	0.0, 0.22, 0.62, 2.0,
	0.0, 0.22, 0.50, 0.82,
	0.0, 0.22, 0.50, 2.0,
	0.0, 0.22, 0.50, 2.0,
	0.0, 0.22, 0.50, 2.0,
	0.0, 0.60, 2.0, 2.0
};
// O AO é elevado a esta força (0,6 no preto) e esticado de 0,45 a 1, como no Blender.
const float AO_POWER[8] = {1.0, 1.0, 0.6, 1.0, 1.0, 1.0, 1.0, 1.0};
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
	float ao = mix(AO_FLOOR, 1.0, pow(COLOR.r, AO_POWER[ramp]));
	ALBEDO = pow(RAMP_COLORS[ramp * 4 + RAMP_MID], vec3(2.2)) * ao;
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
