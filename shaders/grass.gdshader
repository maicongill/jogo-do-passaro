// Grama pintada (guias/grama-pintada.md). Cada tufo é um cartão recortado em pincelada que
// pega a cor e a luz do chão no ponto onde nasce, então ele sai do terreno sem emenda.
// A cor do chão na raiz vem pronta em `ground_colors`, um pixel por tufo, desenhado uma vez
// por bloco com grass_ground_bake.gdshader: aqui a conta inteira rodaria em cada vértice, a
// cada frame. INSTANCE_CUSTOM = normal do chão na raiz e, no w: desenho do atlas na parte
// inteira e, na fracionária, quanto o chão é floresta (até 0.99 na floresta e vales).
shader_type spatial;
render_mode cull_disabled;

// Mesma luz do terreno: estes valores copiam os do terrain_toon.gdshader.
#define TOON_SHADE vec4(0.62, 0.66, 0.8, 1.0)
#define TOON_CAST_SHADE vec4(0.48, 0.53, 0.68, 1.0)
#define TOON_THRESHOLD 0.12
#define TOON_SOFTNESS 0.04
#define TOON_RIM 0.12
#include "res://shaders/toon_light.gdshaderinc"
#include "res://shaders/clouds.gdshaderinc"
// Só o terrain_hash e o terrain_noise, para o vento e a pisada.
#include "res://shaders/terrain_color.gdshaderinc"

// Cor do chão (rgb, linear) e quanto ele é gramado (a), na linha INSTANCE_ID / largura.
uniform sampler2D ground_colors : filter_nearest;

uniform sampler2D cards : filter_linear_mipmap, repeat_disable;
uniform int variants = 4;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.45;
// A grama encolhe até sumir nos últimos 25% do raio, para a borda não aparecer.
uniform float grass_radius = 60.0;
// Longe, só parte dos tufos aparece (mesma conta em GrassField._keep). Os tufos estão em ordem
// sorteada: os do fim da lista encolhem primeiro, e os que ficam alargam para cobrir o lugar.
uniform float thin_start = 25.0;
uniform float thin_end = 90.0;
uniform float thin_keep = 0.3;
uniform int tuft_count = 1;
uniform float thin_fade = 0.12;
// Degradê da folha, como nas referências: base escura e ponta clara puxada para o amarelo.
// É o contraste que destaca a grama do chão, que tem a mesma cor da raiz. Um par por bioma.
uniform float base_shade_plains : hint_range(0.0, 1.0) = 0.68;
uniform float tip_brightness_plains : hint_range(1.0, 2.0) = 1.3;
uniform float base_shade_forest : hint_range(0.0, 1.0) = 0.68;
uniform float tip_brightness_forest : hint_range(1.0, 2.0) = 1.3;
uniform vec3 tip_tint : source_color = vec3(1.0, 1.0, 0.82);

// Vento: o tufo dobra pela base, na direção de um ruído que corre no X do mundo, como no
// vídeo. Os dois primeiros valores são os mesmos do menu de vento das árvores.
uniform float wind_strength = 1.0;
uniform float wind_speed = 1.0;
uniform float wind_scale = 0.18;
uniform float wind_bend = 0.35;

// Jogador amassando a grama. Cada ponto é onde os pés passaram: xyz no mundo e, no w, a
// força (1 agora, caindo até 0 conforme a grama se levanta). O primeiro é a posição atual.
const int TRAMPLE_POINTS = 24;
uniform vec4 trample[TRAMPLE_POINTS];
uniform float trample_radius = 1.2;
// Tufos mais longe que isso do primeiro ponto nem olham o rastro.
uniform float trample_reach = 0.0;
// Quanto o tufo deita: 0 nada, 1 quase no chão.
uniform float trample_flatten : hint_range(0.0, 1.0) = 0.7;

varying vec3 root_color;
varying vec3 ground_normal;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	ground_normal = normalize(INSTANCE_CUSTOM.xyz);
	float variant = floor(INSTANCE_CUSTOM.w);
	float forest = clamp((INSTANCE_CUSTOM.w - variant) / 0.99, 0.0, 1.0);
	int width = textureSize(ground_colors, 0).x;
	vec4 ground = texelFetch(ground_colors, ivec2(INSTANCE_ID % width, INSTANCE_ID / width), 0);
	root_color = ground.rgb;
	float grass = ground.a;

	vec3 camera = INV_VIEW_MATRIX[3].xyz;
	float camera_distance = distance(root.xz, camera.xz);
	float fade = 1.0 - smoothstep(grass_radius * 0.75, grass_radius, camera_distance);
	float far = smoothstep(thin_start, thin_end, camera_distance);
	float keep = mix(1.0, thin_keep, far);
	// Encolhe em vez de sumir de uma vez; com keep = 1 todos ficam inteiros.
	float rank = float(INSTANCE_ID) / float(tuft_count);
	fade *= clamp((keep * (1.0 + thin_fade) - rank) / thin_fade, 0.0, 1.0);
	// Onde o chão é areia, rocha, neve ou água, o tufo some, igual ao que o chão mostra.
	VERTEX *= grass * fade;
	VERTEX.xz *= mix(1.0, 1.5, far);

	// Pisada: o mais forte dos pontos do rastro vale. O tufo deita para longe do pé, então a
	// raiz fica no lugar e a ponta abre um caminho.
	float pressed = 0.0;
	vec2 away = vec2(0.0);
	bool near_player = distance(root.xz, trample[0].xz) < trample_reach;
	for (int k = 0; k < TRAMPLE_POINTS && near_player; k++) {
		vec4 step_at = trample[k];
		if (step_at.w <= 0.0) {
			continue;
		}
		vec2 offset = root.xz - step_at.xz;
		float dist = length(offset);
		float near = (1.0 - smoothstep(trample_radius * 0.35, trample_radius, dist))
				* (1.0 - smoothstep(0.4, 1.2, abs(root.y - step_at.y))) * step_at.w;
		if (near > pressed) {
			pressed = near;
			// Bem embaixo do pé não há direção: cada tufo deita para um lado sorteado.
			float spin = terrain_hash(root.xz) * TAU;
			away = dist > 0.05 ? offset / dist : vec2(cos(spin), sin(spin));
		}
	}
	if (pressed > 0.0) {
		vec3 side = transpose(mat3(MODEL_MATRIX)) * vec3(away.x, 0.0, away.y);
		side /= max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.0001);
		float height = VERTEX.y;
		VERTEX.y *= 1.0 - trample_flatten * pressed;
		VERTEX += side * length(MODEL_MATRIX[0].xyz) * height * pressed * 1.1;
	}

	if (wind_strength > 0.0) {
		vec2 flow = root.xz * wind_scale + vec2(TIME * 0.2 * wind_speed, 0.0);
		vec2 gust = vec2(terrain_noise(flow), terrain_noise(flow + 37.0)) - 0.5;
		// Direção do vento levada para o espaço do tufo, que tem giro e escala próprios.
		vec3 along = transpose(mat3(MODEL_MATRIX)) * vec3(gust.x, 0.0, gust.y);
		along /= max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.0001);
		// Peso pela altura ao quadrado: a raiz fica presa e a ponta curva.
		// Grama deitada pelo jogador quase não balança.
		VERTEX += along * wind_bend * wind_strength * VERTEX.y * VERTEX.y * 4.0
				* (1.0 - pressed);
	}

	UV.x = (UV.x + variant) / float(variants);
	float tip = 1.0 - UV.y;
	float base_shade = mix(base_shade_plains, base_shade_forest, forest);
	float tip_brightness = mix(tip_brightness_plains, tip_brightness_forest, forest);
	root_color *= mix(vec3(base_shade), tip_tint * tip_brightness, tip);
}

void fragment() {
	CLOUD_FRAGMENT;
	if (texture(cards, UV).a < alpha_cut) {
		discard;
	}
	ALBEDO = root_color;
	// A luz vem do chão, não do cartão: o tufo acende e apaga junto com a terra onde nasce.
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
	SPECULAR = 0.0;
	// Marca de vegetação para o contorno (outline_post): a luz toon não usa a rugosidade.
	ROUGHNESS = 0.5;
}

void light() {
	// Sombra das nuvens (shaders/clouds.gdshaderinc) entra junto com a sombra projetada.
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	toon_light(NORMAL, LIGHT, VIEW, attenuation, LIGHT_COLOR, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
