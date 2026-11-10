// Cacto anime (models/cacto_anime.glb). Repete o material do Blender (fontes/cacto_anime):
// a luz vira um degrau de uma rampa de cores por peça, e o AO multiplica o resultado.
// Cada peça tem a própria rampa, que puxa para o azul na sombra e para o amarelo no sol, então
// a sombra não é a cor base escurecida. Sem brilho e sem rim, como no Blender.
// O UV.x da malha diz a peça (PropMeshes._merged) e a cor por vértice traz o tom do meio da
// rampa já com o AO e o tom da instância.
shader_type spatial;
// Os espinhos são triângulos soltos de uma face só: vistos de trás eles sumiriam.
render_mode cull_disabled;

#include "res://shaders/clouds.gdshaderinc"

// Sempre falso: a rugosidade 0,25 faz o contorno pular o cacto (lido também pelo impostor).
uniform bool outline = false;
// Largura da passagem entre dois degraus, para a borda não serrilhar.
uniform float step_softness : hint_range(0.0, 0.1) = 0.015;

// Rampas do Blender em sRGB, quatro degraus por peça: corpo, espinhos, flor e miolo.
// As peças com menos degraus repetem o último, com início 2 (a luz nunca chega lá).
const vec3 RAMP_COLORS[16] = {
	vec3(0.13, 0.32, 0.31), vec3(0.22, 0.47, 0.34), vec3(0.38, 0.63, 0.36), vec3(0.62, 0.80, 0.44),
	vec3(0.62, 0.58, 0.52), vec3(0.95, 0.92, 0.80), vec3(0.95, 0.92, 0.80), vec3(0.95, 0.92, 0.80),
	vec3(0.64, 0.30, 0.46), vec3(0.90, 0.47, 0.62), vec3(1.00, 0.72, 0.80), vec3(1.00, 0.72, 0.80),
	vec3(0.78, 0.52, 0.18), vec3(1.00, 0.82, 0.32), vec3(1.00, 0.82, 0.32), vec3(1.00, 0.82, 0.32)
};
const float RAMP_STARTS[16] = {
	0.0, 0.22, 0.48, 0.82,
	0.0, 0.40, 2.0, 2.0,
	0.0, 0.30, 0.75, 2.0,
	0.0, 0.35, 2.0, 2.0
};
// Degrau que é a cor da malha (a cor do material exportado).
const int RAMP_MID[4] = {2, 1, 1, 1};
// A luz do Blender: sol de força 4 sobre um difuso branco, sem luz do mundo.
const float SUN_TO_LEVEL = 4.0 / PI;

varying flat int part;

vec3 ramp(int index, float level) {
	vec3 color = RAMP_COLORS[index * 4];
	for (int i = 1; i < 4; i++) {
		int k = index * 4 + i;
		float start = RAMP_STARTS[k];
		color = mix(color, RAMP_COLORS[k], smoothstep(start - step_softness, start + step_softness, level));
	}
	return pow(color, vec3(2.2));
}

void fragment() {
	CLOUD_FRAGMENT;
	part = clamp(int(UV.x + 0.5), 0, 3);
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	SPECULAR = 0.0;
	ROUGHNESS = outline ? 1.0 : 0.25;
}

void light() {
	// Sombra das nuvens (shaders/clouds.gdshaderinc) entra junto com a sombra projetada.
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	float shadow = smoothstep(0.42, 0.58, attenuation);
	float level = max(dot(NORMAL, LIGHT), 0.0) * shadow * SUN_TO_LEVEL;
	// O ALBEDO já é o degrau do meio; a luz troca ele pelo degrau certo.
	vec3 mid = pow(RAMP_COLORS[part * 4 + RAMP_MID[part]], vec3(2.2));
	vec3 tone = ramp(part, level) / mid;
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
