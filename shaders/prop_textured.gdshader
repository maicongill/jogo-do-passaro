// Folhagem em cartões com alpha, no estilo da árvore anime (guias/arvore-anime-folhagem.md).
// A normal vem da malha (esférica por tufo, feita no Blender) e vale nos dois lados do cartão.
// Luz: rampa de cores em degraus, AO gravado no Blender e um gradiente que escurece o lado da
// copa oposto ao sol. Vento em duas camadas: o cartão gira no próprio centro e o tufo balança.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/clouds.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
// A textura da folha é uma máscara branca; a cor base vem daqui.
uniform vec4 tint : source_color = vec4(1.0);
// AO do Blender no vermelho da cor por vértice. A potência reforça as manchas escuras.
uniform float ao_power : hint_range(0.0, 3.0) = 0.6;
// Ligado: cada cartão está fechado no centro e o UV2 guarda o canto, que abre de frente para
// a câmera. Na sombra a "câmera" é o sol, então os cartões encaram o sol.
uniform bool billboard = false;

// Rampa de luz: 0 é o lado contrário ao sol, 1 é de frente para ele. Multiplica a cor base,
// então o matiz se mantém. Interpolação Constant para sair em degraus.
uniform sampler2D light_ramp : source_color, filter_linear, repeat_disable;
// Gradiente lateral: a copa inteira escurece no lado oposto ao sol, igual em toda árvore.
uniform vec3 crown_center = vec3(0.0, 6.0, 0.0);
uniform float crown_radius = 4.0;
uniform float side_darkening : hint_range(0.0, 1.0) = 0.35;

// Vento. A camada grande move o tufo, com peso pela altura para o tronco ficar parado. A
// pequena gira cada folha no próprio centro.
uniform float wind_strength : hint_range(0.0, 3.0) = 1.0;
// Multiplica as duas velocidades abaixo.
uniform float wind_speed : hint_range(0.1, 3.0) = 1.0;
uniform vec2 wind_direction = vec2(1.0, 0.3);
uniform float wind_sway = 0.18;
uniform float wind_sway_scale = 0.06;
uniform float wind_sway_speed = 0.35;
uniform float wind_flutter = 0.6;
uniform float wind_flutter_scale = 0.8;
uniform float wind_flutter_speed = 1.6;
uniform float tree_height = 10.0;

varying vec3 view_normal;
varying vec3 crown_offset;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Ruído de valor, de -0.5 a 0.5, igual ao "Color − 0.5" do vídeo.
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y) - 0.5;
}

float wind_noise(vec2 p) {
	return value_noise(p) + value_noise(p * 2.03 + 17.0) * 0.5;
}

void vertex() {
	vec2 corner = UV2;
	if (wind_strength > 0.0) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 drift = normalize(wind_direction);
		// Folhas próximas leem o ruído perto umas das outras e se movem juntas.
		float flutter = wind_noise(world.xz * wind_flutter_scale + world.y * 0.3
				- drift * TIME * wind_flutter_speed * wind_speed);
		float angle = flutter * wind_flutter * wind_strength;
		corner = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * corner;

		vec2 gust_at = world.xz * wind_sway_scale - drift * TIME * wind_sway_speed * wind_speed;
		vec3 gust = vec3(wind_noise(gust_at), wind_noise(gust_at + 41.0) * 0.5,
				wind_noise(gust_at + 83.0));
		gust.xz += drift * 0.25;
		float weight = clamp(VERTEX.y / tree_height, 0.0, 1.0);
		vec3 sway_world = gust * wind_sway * wind_strength * weight * weight * tree_height * 0.1;
		VERTEX += transpose(mat3(MODEL_MATRIX)) * sway_world
				/ dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	}
	if (billboard) {
		// A escala da instância é uniforme, então a transposta leva direções para o objeto.
		mat3 to_object = transpose(mat3(MODEL_MATRIX));
		vec3 right = normalize(to_object * INV_VIEW_MATRIX[0].xyz);
		vec3 up = normalize(to_object * INV_VIEW_MATRIX[1].xyz);
		VERTEX += right * corner.x + up * corner.y;
	}
	view_normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	crown_offset = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz
			- (MODELVIEW_MATRIX * vec4(crown_center, 1.0)).xyz;
	crown_offset /= crown_radius * length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	CLOUD_FRAGMENT;
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < alpha_cut) {
		discard;
	}
	float ao = pow(max(COLOR.r, 0.001), ao_power);
	ALBEDO = tex.rgb * tint.rgb * ao;
	NORMAL = view_normal;
	SPECULAR = 0.0;
	// Marca de vegetação para o contorno (outline_post): a luz toon não usa a rugosidade.
	ROUGHNESS = 0.5;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	// Sombra das nuvens (shaders/clouds.gdshaderinc) entra junto com a sombra projetada.
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	float shadow = smoothstep(0.45, 0.55, attenuation);
	// Mesmo papel do "Gradient Texture (Easing)" mapeado na luz no vídeo.
	float side = smoothstep(-1.0, 0.6, dot(crown_offset, LIGHT));
	float light_amount = (ndotl * 0.5 + 0.5) * mix(0.35, 1.0, shadow);
	light_amount *= mix(1.0 - side_darkening, 1.0, side);
	vec3 tone = texture(light_ramp, vec2(clamp(light_amount, 0.01, 0.99), 0.5)).rgb;
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
