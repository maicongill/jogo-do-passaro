// Flores do campo no meio da grama (GrassField). Cada flor são dois cartões de pé, cruzados,
// com o desenho de lado, e um cartão deitado na altura da flor, com o desenho visto de cima,
// como os impostores da referência (papoula, centáurea, genciana, margarida, tremoço, dedaleira
// e malva). No atlas, o caule e as folhas só têm o canal verde, que diz a luz do desenho: aqui
// eles pegam a cor da grama do chão onde a flor nasce, com o mesmo degradê dos tufos e essa
// luz por cima, e só as pétalas têm cor própria.
// A cor do chão vem da mesma imagem dos tufos (`ground_colors`), a partir de `bake_offset`.
// INSTANCE_CUSTOM = normal do chão na raiz e, no w: espécie na parte inteira e floresta na
// fracionária, como no grass.gdshader. O jogador não amassa as flores: só a grama tem pisada.
shader_type spatial;
render_mode cull_disabled;

// Mesma luz da grama e do terreno (terrain_toon.gdshader).
#define TOON_SHADE vec4(0.62, 0.66, 0.8, 1.0)
#define TOON_CAST_SHADE vec4(0.48, 0.53, 0.68, 1.0)
#define TOON_THRESHOLD 0.12
#define TOON_SOFTNESS 0.04
#define TOON_RIM 0.12
#include "res://shaders/toon_light.gdshaderinc"
#include "res://shaders/clouds.gdshaderinc"
#include "res://shaders/terrain_color.gdshaderinc"

const int KINDS = 7;
// Altura do cartão deitado em cada espécie, em fração da altura do cartão: onde fica a flor
// (ou a ponta do cacho) no desenho de lado. Mesma ordem do GrassField.FLOWER_KINDS.
const float HEAD_HEIGHT[KINDS] = float[](0.86, 0.9, 0.83, 0.66, 0.88, 0.9, 0.74);

uniform sampler2D ground_colors : filter_nearest;
uniform int bake_offset = 0;
uniform sampler2D flowers : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
uniform float flower_height = 0.9;
// Divisa no atlas entre os desenhos de lado (em cima) e os vistos de cima (embaixo).
uniform float side_rows = 0.6667;
uniform float grass_radius = 60.0;
uniform float base_shade_plains : hint_range(0.0, 1.0) = 0.68;
uniform float tip_brightness_plains : hint_range(1.0, 2.0) = 1.3;
uniform float base_shade_forest : hint_range(0.0, 1.0) = 0.68;
uniform float tip_brightness_forest : hint_range(1.0, 2.0) = 1.3;
uniform vec3 tip_tint : source_color = vec3(1.0, 1.0, 0.82);

// Vento: a mesma rajada da grama e um aceno próprio de cada flor. A flor inteira inclina a
// partir da raiz, como uma peça só, para os cartões de pé e o deitado não se separarem.
uniform float wind_strength = 1.0;
uniform float wind_speed = 1.0;
uniform float wind_scale = 0.18;
uniform float wind_bend = 0.25;
uniform float nod = 0.04;

// Cartão de quina para a câmera vira só uma tira e mostra que a flor é feita de planos: cada
// cartão some num pontilhado conforme fica de quina. Os de pé somem quando a câmera olha de
// cima e o deitado, quando ela olha de lado. Os números são o quanto o cartão está de frente
// (1 de frente, 0 de quina) onde ele começa e termina de aparecer.
uniform vec2 side_fade = vec2(0.25, 0.55);
uniform vec2 head_fade = vec2(0.2, 0.5);

varying vec3 stem_color;
varying float card_shown;
varying vec3 ground_normal;
varying float kind;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	ground_normal = normalize(INSTANCE_CUSTOM.xyz);
	kind = floor(INSTANCE_CUSTOM.w);
	float forest = clamp((INSTANCE_CUSTOM.w - kind) / 0.99, 0.0, 1.0);
	int width = textureSize(ground_colors, 0).x;
	int texel = INSTANCE_ID + bake_offset;
	vec4 ground = texelFetch(ground_colors, ivec2(texel % width, texel / width), 0);
	stem_color = ground.rgb;

	// O cartão deitado (UV2.x = 1 na malha) sobe até a flor da espécie.
	bool head_card = UV2.x > 0.5;
	// Para onde o cartão está virado: o 0 corre no X, o 1 no Z e o 2 é o deitado.
	int card = int(UV2.y + 0.5);
	vec3 facing_axis = card == 0 ? vec3(0.0, 0.0, 1.0)
			: (card == 1 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0));
	if (head_card) {
		VERTEX.y = HEAD_HEIGHT[int(kind)] * flower_height;
	}

	vec3 camera = INV_VIEW_MATRIX[3].xyz;
	float fade = 1.0 - smoothstep(grass_radius * 0.75, grass_radius, distance(root.xz, camera.xz));
	// Onde o chão não é gramado (areia, rocha, neve, água), a flor some junto com a grama.
	VERTEX *= ground.a * fade;

	if (wind_strength > 0.0) {
		vec2 flow = root.xz * wind_scale + vec2(TIME * 0.2 * wind_speed, 0.0);
		vec2 gust = vec2(terrain_noise(flow), terrain_noise(flow + 37.0)) - 0.5;
		// Aceno: cada flor balança no próprio ritmo, por cima da rajada.
		float phase = terrain_hash(root.xz + 11.0) * TAU;
		gust += vec2(sin(TIME * 2.6 * wind_speed + phase), cos(TIME * 2.1 * wind_speed + phase))
				* nod;
		// Direção do vento no espaço da flor, deitada no plano dela.
		vec3 along = transpose(mat3(MODEL_MATRIX)) * vec3(gust.x, 0.0, gust.y);
		along.y = 0.0;
		float angle = length(gust) * wind_bend * wind_strength;
		if (angle > 0.0001 && dot(along, along) > 0.0) {
			// Giro em volta do eixo que leva o alto da flor para o lado do vento (Rodrigues).
			vec3 axis = normalize(cross(vec3(0.0, 1.0, 0.0), along));
			float c = cos(angle);
			VERTEX = VERTEX * c + cross(axis, VERTEX) * sin(angle)
					+ axis * dot(axis, VERTEX) * (1.0 - c);
		}
	}

	vec3 to_camera = -normalize((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float facing = abs(dot(normalize((MODELVIEW_MATRIX * vec4(facing_axis, 0.0)).xyz), to_camera));
	vec2 fade_range = head_card ? head_fade : side_fade;
	card_shown = smoothstep(fade_range.x, fade_range.y, facing);

	UV.x = (UV.x + kind) / float(KINDS);
	// Caule com o degradê da grama: escuro embaixo, claro em cima. A flor deitada pega o topo.
	float tip = head_card ? HEAD_HEIGHT[int(kind)] : clamp(1.0 - UV.y / side_rows, 0.0, 1.0);
	float base_shade = mix(base_shade_plains, base_shade_forest, forest);
	float tip_brightness = mix(tip_brightness_plains, tip_brightness_forest, forest);
	stem_color *= mix(vec3(base_shade), tip_tint * tip_brightness, tip);
}

void fragment() {
	CLOUD_FRAGMENT;
	vec4 paint = texture(flowers, UV);
	if (paint.a < alpha_cut) {
		discard;
	}
	// Pontilhado de Bayer 4x4: some aos poucos, sem transparência.
	const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
			3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
	if (card_shown <= (BAYER[cell.y * 4 + cell.x] + 0.5) / 16.0) {
		discard;
	}
	// Caule e folha só têm verde no atlas; pétala e miolo têm vermelho ou azul. O atlas está
	// em linear: o tom de pétala mais escuro (0.2 em sRGB) fica em 0.03.
	float petal = smoothstep(0.005, 0.03, max(paint.r, paint.b));
	// O verde da folha é a luz do desenho (0 a 0.25 em sRGB): borda escura, nervura clara.
	float leaf_light = clamp(pow(paint.g, 1.0 / 2.2) / 0.25, 0.0, 1.0);
	vec3 leaf = stem_color * mix(0.65, 1.25, leaf_light);
	ALBEDO = mix(leaf, paint.rgb, petal);
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
	SPECULAR = 0.0;
	ROUGHNESS = 0.5;
}

void light() {
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	toon_light(NORMAL, LIGHT, VIEW, attenuation, LIGHT_COLOR, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
