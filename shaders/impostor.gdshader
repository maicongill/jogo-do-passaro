// Impostor octaédrico de hemisfério. Um quadrado virado para a câmera mostra a vista do atlas
// que corresponde ao ângulo de observação. As normais gravadas no atlas mantêm a sombra toon
// igual à da malha, então o objeto continua respondendo ao sol.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/clouds.gdshaderinc"

uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_atlas : filter_linear_mipmap, repeat_disable;
uniform int frames = 8;
uniform vec3 center = vec3(0.0);
uniform float radius = 1.0;
// Ligado: mistura as 3 vistas vizinhas. Desligado: só a mais próxima, que custa um terço.
uniform bool blend_frames = true;

uniform vec4 shade_tint : source_color = vec4(0.55, 0.6, 0.72, 1.0);
uniform float shade_threshold : hint_range(-1.0, 1.0) = 0.05;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.04;
// Folhagem: a mesma rampa de luz da malha de perto, para a troca de LOD não mudar a cor.
uniform bool use_ramp = false;
// Copiado do material da malha: sem contorno, a rugosidade 0,25 faz o contorno pular.
uniform bool outline = true;
uniform sampler2D light_ramp : source_color, filter_linear, repeat_disable;

const float MAX_ATLAS_LOD = 1.5;
const float ALPHA_CUT = 0.55;

varying vec2 frame_main;
varying vec2 frame_a;
varying vec2 frame_b;
varying vec2 frame_c;
varying vec3 frame_weights;
varying mat3 object_to_view;

// Direção vista, em espaço do objeto, para o quadrado 0..1 do octaedro de hemisfério.
vec2 encode_hemi_octahedron(vec3 direction) {
	vec2 p = direction.xz / (abs(direction.x) + abs(direction.y) + abs(direction.z));
	return vec2(p.x + p.y, p.x - p.y) * 0.5 + 0.5;
}

void vertex() {
	vec3 object_center_world = (MODEL_MATRIX * vec4(center, 1.0)).xyz;
	// Na sombra a câmera é ortográfica: todos os objetos veem o sol na mesma direção.
	bool orthographic = PROJECTION_MATRIX[3][3] != 0.0;
	vec3 to_camera = orthographic ? INV_VIEW_MATRIX[2].xyz
			: INV_VIEW_MATRIX[3].xyz - object_center_world;
	vec3 view = normalize(inverse(mat3(MODEL_MATRIX)) * to_camera);
	view.y = max(view.y, 0.001);
	view = normalize(view);

	// Mesma base usada ao gravar o atlas.
	vec3 up = vec3(0.0, 1.0, 0.0) - view * view.y;
	up = dot(up, up) < 0.0001 ? vec3(0.0, 0.0, -1.0) : normalize(up);
	vec3 right = cross(up, view);
	VERTEX = center + (right * VERTEX.x + up * VERTEX.y) * radius;
	NORMAL = view;

	float last = float(frames - 1);
	vec2 grid = encode_hemi_octahedron(view) * last;
	// Na sombra uma vista só já basta.
	if (blend_frames && !orthographic) {
		vec2 base = clamp(floor(grid), vec2(0.0), vec2(last - 1.0));
		vec2 f = grid - base;
		frame_b = base + vec2(1.0, 0.0);
		frame_c = base + vec2(0.0, 1.0);
		if (f.x + f.y < 1.0) {
			frame_a = base;
			frame_weights = vec3(1.0 - f.x - f.y, f.x, f.y);
		} else {
			frame_a = base + vec2(1.0);
			frame_weights = vec3(f.x + f.y - 1.0, 1.0 - f.y, 1.0 - f.x);
		}
	} else {
		frame_a = clamp(round(grid), vec2(0.0), vec2(last));
		frame_b = frame_a;
		frame_c = frame_a;
		frame_weights = vec3(1.0, 0.0, 0.0);
	}
	frame_main = frame_a;
	if (frame_weights.y > frame_weights.x && frame_weights.y >= frame_weights.z) {
		frame_main = frame_b;
	} else if (frame_weights.z > frame_weights.x) {
		frame_main = frame_c;
	}
	object_to_view = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	CLOUD_FRAGMENT;
	float size = 1.0 / float(frames);
	vec2 uv_a = (frame_a + UV) * size;
	// Nas versões muito reduzidas do atlas a transparência vira uma média baixa, e o corte faria
	// o objeto sumir ao longe. O limite mantém a silhueta inteira na distância.
	// Calculado à mão: textureQueryLod não existe no renderizador de compatibilidade.
	vec2 texels = uv_a * vec2(textureSize(albedo_atlas, 0));
	vec2 dx = dFdx(texels);
	vec2 dy = dFdy(texels);
	float lod = clamp(0.5 * log2(max(dot(dx, dx), dot(dy, dy))), 0.0, MAX_ATLAS_LOD);
	vec4 albedo = textureLod(albedo_atlas, uv_a, lod);
	// O custo do impostor está nos pixels, então só mistura quando a mistura muda algo.
	if (frame_weights.x < 0.98) {
		albedo = albedo * frame_weights.x
				+ textureLod(albedo_atlas, (frame_b + UV) * size, lod) * frame_weights.y
				+ textureLod(albedo_atlas, (frame_c + UV) * size, lod) * frame_weights.z;
	}
	// Sair antes evita a leitura da normal nos pixels vazios, que são a maior parte do quadrado.
	if (albedo.a < ALPHA_CUT) {
		discard;
	}
	ALBEDO = albedo.rgb * pow(COLOR.rgb, vec3(2.2));
	// Na normal basta a vista de maior peso: a sombra toon é em degraus e não mostra a diferença.
	vec3 packed_normal = textureLod(normal_atlas, (frame_main + UV) * size, lod).xyz;
	NORMAL = normalize(object_to_view * (packed_normal * 2.0 - 1.0));
	SPECULAR = 0.0;
	// Só as árvores usam a rampa; nelas a rugosidade 0,5 marca vegetação para o contorno.
	ROUGHNESS = !outline ? 0.25 : use_ramp ? 0.5 : 1.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	// Sombra das nuvens (shaders/clouds.gdshaderinc) entra junto com a sombra projetada.
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	float shadow = smoothstep(0.45, 0.55, attenuation);
	vec3 tone;
	if (use_ramp) {
		float light_amount = (ndotl * 0.5 + 0.5) * mix(0.35, 1.0, shadow);
		tone = texture(light_ramp, vec2(clamp(light_amount, 0.01, 0.99), 0.5)).rgb;
	} else {
		float lit = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndotl) * shadow;
		tone = mix(shade_tint.rgb, vec3(1.0), lit);
	}
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
