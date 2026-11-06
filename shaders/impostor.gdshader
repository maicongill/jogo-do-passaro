// Impostor octaédrico de hemisfério. Um quadrado virado para a câmera mostra a vista do atlas
// que corresponde ao ângulo de observação. As normais gravadas no atlas mantêm a sombra toon
// igual à da malha, então o objeto continua respondendo ao sol.
shader_type spatial;
render_mode cull_disabled;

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

const float MAX_ATLAS_LOD = 2.0;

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
	if (blend_frames) {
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
	object_to_view = mat3(MODELVIEW_MATRIX);
}

// Nas versões muito reduzidas do atlas a transparência vira uma média baixa, e o corte faria
// o objeto sumir ao longe. O limite mantém a silhueta inteira na distância.
vec4 sample_atlas(sampler2D atlas, vec2 uv) {
	return textureLod(atlas, uv, min(textureQueryLod(atlas, uv).y, MAX_ATLAS_LOD));
}

void fragment() {
	float size = 1.0 / float(frames);
	vec2 uv_a = (frame_a + UV) * size;
	vec4 albedo = sample_atlas(albedo_atlas, uv_a) * frame_weights.x;
	vec4 packed_normal = sample_atlas(normal_atlas, uv_a) * frame_weights.x;
	if (blend_frames) {
		vec2 uv_b = (frame_b + UV) * size;
		vec2 uv_c = (frame_c + UV) * size;
		albedo += sample_atlas(albedo_atlas, uv_b) * frame_weights.y
				+ sample_atlas(albedo_atlas, uv_c) * frame_weights.z;
		packed_normal += sample_atlas(normal_atlas, uv_b) * frame_weights.y
				+ sample_atlas(normal_atlas, uv_c) * frame_weights.z;
	}
	ALBEDO = albedo.rgb * pow(COLOR.rgb, vec3(2.2));
	ALPHA = albedo.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	NORMAL = normalize(object_to_view * (packed_normal.xyz * 2.0 - 1.0));
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float shadow = smoothstep(0.45, 0.55, ATTENUATION);
	float lit = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndotl) * shadow;
	vec3 tone = mix(shade_tint.rgb, vec3(1.0), lit);
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
