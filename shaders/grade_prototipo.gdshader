// Chão da cena de teste do desenvolvedor (dev_teste.tscn): grade de protótipo presa ao mundo,
// cinza-azulado escuro com uma linha fina clara a cada metro e uma mais marcada a cada 5 m,
// para medir os objetos. Recebe a luz toon do jogo para a sombra dos objetos aparecer.
shader_type spatial;

#define TOON_SHADE vec4(0.62, 0.66, 0.8, 1.0)
#define TOON_CAST_SHADE vec4(0.48, 0.53, 0.68, 1.0)
#define TOON_THRESHOLD 0.12
#define TOON_SOFTNESS 0.04
#define TOON_RIM 0.0
#include "res://shaders/toon_light.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.2, 0.23, 0.28);
uniform vec3 line_color : source_color = vec3(0.46, 0.51, 0.58);
uniform vec3 major_color : source_color = vec3(0.68, 0.74, 0.82);
uniform float major_every = 5.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Linha com a mesma largura em pixels a qualquer distância: `width` é em pixels.
float grid_line(vec2 coord, float width) {
	vec2 spread = max(fwidth(coord), vec2(0.0001));
	vec2 distance_px = abs(fract(coord - 0.5) - 0.5) / spread;
	return 1.0 - clamp(min(distance_px.x, distance_px.y) - width * 0.5 + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 coord = world_position.xz;
	float minor = grid_line(coord, 1.0);
	float major = grid_line(coord / major_every, 2.0);
	// Longe, a linha de 1 m vira um borrão claro: some antes disso, e só a de 5 m fica.
	float minor_fade = 1.0 - smoothstep(0.15, 0.4, max(fwidth(coord.x), fwidth(coord.y)));
	vec3 color = mix(base_color, line_color, minor * minor_fade);
	ALBEDO = mix(color, major_color, major);
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}

void light() {
	toon_light(NORMAL, LIGHT, VIEW, ATTENUATION, LIGHT_COLOR, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
