// Borboletas voando em volta de um ponto fixo perto das flores (Butterflies, GrassField). Cada uma são
// dois planos, as asas, presos no eixo Z da malha, que é o corpo. Tudo anda aqui: as asas
// batem girando em volta do corpo, e o voo é uma soma de senos em volta da origem da
// instância, sempre virado para onde ela vai. De vez em quando a borboleta plana com as asas
// quase abertas.
// INSTANCE_CUSTOM: x = fase (0 a 1), y = desenho do atlas.
shader_type spatial;
render_mode cull_disabled;

// Mesma luz das flores e da grama (terrain_toon.gdshader).
#define TOON_SHADE vec4(0.62, 0.66, 0.8, 1.0)
#define TOON_CAST_SHADE vec4(0.48, 0.53, 0.68, 1.0)
#define TOON_THRESHOLD 0.12
#define TOON_SOFTNESS 0.04
#define TOON_RIM 0.12
#include "res://shaders/toon_light.gdshaderinc"
#include "res://shaders/clouds.gdshaderinc"

uniform sampler2D wings : source_color, filter_linear_mipmap, repeat_disable;
uniform int variants = 4;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
// Raio da área do voo em volta do ponto, em metros, e a altura média acima do chão.
uniform float flight_radius = 1.5;
uniform float flight_height = 0.7;
uniform float flight_speed = 1.0;
// Batidas de asa, em radianos por segundo (14 dá umas duas por segundo).
uniform float flap_speed = 14.0;
// Somem junto com a grama e as flores, nos últimos 25% do raio.
uniform float grass_radius = 60.0;

// Ponto do caminho no instante `t`, em metros a partir da origem da instância.
vec3 flight(float t, float phase) {
	vec3 at = vec3(
			sin(t * 0.53 + phase * 6.3) * 0.7 + sin(t * 1.31 + phase * 12.1) * 0.3,
			sin(t * 0.9 + phase * 18.4) * 0.6 + sin(t * 2.3 + phase * 3.7) * 0.25,
			sin(t * 0.71 + phase * 24.6) * 0.7 + sin(t * 1.13 + phase * 30.2) * 0.3);
	at.xz *= flight_radius;
	at.y = flight_height + at.y * flight_height * 0.55;
	return at;
}

void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float variant = INSTANCE_CUSTOM.y;
	float t = TIME * flight_speed + phase * 40.0;
	vec3 at = flight(t, phase);
	vec3 ahead = flight(t + 0.08, phase);

	// Batida: as asas sobem quase até se tocar e descem um pouco abaixo do corpo. Planando,
	// ficam paradas, levemente erguidas.
	float glide = smoothstep(0.75, 0.95, sin(t * 0.37 + phase * 50.0));
	float beat = sin(TIME * flap_speed + phase * 90.0);
	float open = mix(mix(-0.35, 1.25, 0.5 + 0.5 * beat), 0.2, glide);
	float x = VERTEX.x;
	vec3 wing = vec3(x * cos(open), abs(x) * sin(open), VERTEX.z);
	// O corpo sobe um pouco a cada batida.
	at.y += 0.025 * beat * (1.0 - glide);

	// Frente da borboleta (-Z da malha) para onde ela vai, com o corpo inclinado na subida.
	vec3 velocity = ahead - at;
	vec3 forward = normalize(vec3(velocity.x, clamp(velocity.y, -0.5, 0.5) * 0.5, velocity.z)
			+ vec3(0.0001, 0.0, 0.0));
	vec3 back = -forward;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), back));
	vec3 top = cross(back, side);
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float fade = 1.0 - smoothstep(grass_radius * 0.75, grass_radius,
			distance(root.xz, INV_VIEW_MATRIX[3].xz));
	VERTEX = (side * wing.x + top * wing.y + back * wing.z) * fade + at / size;

	UV.x = (UV.x + variant) / float(variants);
}

void fragment() {
	CLOUD_FRAGMENT;
	vec4 paint = texture(wings, UV);
	if (paint.a < alpha_cut) {
		discard;
	}
	ALBEDO = paint.rgb;
	// Luz como se a asa fosse o chão: as duas faces acendem igual, sem uma ficar escura.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	SPECULAR = 0.0;
	// Rugosidade 0,25: o contorno (outline_post) não desenha linha nas borboletas.
	ROUGHNESS = 0.25;
}

void light() {
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	toon_light(NORMAL, LIGHT, VIEW, attenuation, LIGHT_COLOR, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
