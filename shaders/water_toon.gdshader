// Água toon para mar, rios e lagos: faixas de cor pela profundidade e espuma dura na margem.
shader_type spatial;
render_mode blend_mix, unshaded, cull_back, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 shallow_color : source_color = vec3(0.36, 0.8, 0.8);
uniform vec3 mid_color : source_color = vec3(0.16, 0.56, 0.74);
uniform vec3 deep_color : source_color = vec3(0.08, 0.32, 0.58);
uniform vec3 foam_color : source_color = vec3(0.93, 0.98, 1.0);
uniform float foam_width = 0.9;
uniform float wave_speed = 0.35;
// Chão original de cada coluna cavada pelo jogador em volta dele (ChunkManager._update_dug_map):
// a água abaixo dele fica escondida, senão o plano do mar (que passa embaixo do mundo todo)
// aparece no fundo de um buraco.
uniform sampler2D dug_floor : filter_nearest, repeat_disable;
uniform vec2 dug_origin = vec2(0.0);
uniform float dug_size = 8.0;
uniform float dug_count = 128.0;

varying vec3 world_position;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 dug_uv = (world_position.xz - dug_origin) / (dug_size * dug_count);
	if (all(greaterThanEqual(dug_uv, vec2(0.0))) && all(lessThan(dug_uv, vec2(1.0)))
			&& world_position.y < texture(dug_floor, dug_uv).r - 0.05) {
		discard;
	}
	float raw_depth = texture(depth_texture, SCREEN_UV).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	scene.xyz /= scene.w;
	// Profundidade vertical real: medida na direção da câmera, as faixas mudariam ao girar.
	float scene_height = (INV_VIEW_MATRIX * vec4(scene.xyz, 1.0)).y;
	float depth = max(world_position.y - scene_height, 0.0);

	vec3 color = mix(shallow_color, mid_color, step(1.6, depth));
	color = mix(color, deep_color, step(7.0, depth));

	vec2 p = world_position.xz;
	float t = TIME * wave_speed;
	float waves = value_noise(p * 0.22 + vec2(t, t * 0.6)) * value_noise(p * 0.09 - vec2(t * 0.5, t));
	color = mix(color, mix(color, foam_color, 0.14), step(0.4, waves));

	float foam = step(depth, foam_width * (0.6 + value_noise(p * 0.4 + t) * 0.8));
	color = mix(color, foam_color, foam);

	// Quanto mais inclinada a água, mais branca: rampa vira corredeira, parede vira cachoeira.
	float steep = 1.0 - world_normal.y;
	float streaks = value_noise(vec2((p.x + p.y) * 0.8, world_position.y * 0.3 + TIME * 3.0));
	color = mix(color, foam_color, step(0.02, steep) * step(0.58, streaks));
	float fall = step(0.2, steep);
	color = mix(color, foam_color, fall * step(0.2, streaks));

	// COLOR.r cai perto do pé da queda.
	float splash = 1.0 - COLOR.r;
	float bubbles = value_noise(p * 0.7 + vec2(t * 4.0, -t * 3.0));
	color = mix(color, foam_color, step(1.0 - splash, bubbles + 0.25) * step(0.01, splash));

	ALBEDO = color;
	ALPHA = max(mix(0.72, 0.94, clamp(depth / 7.0, 0.0, 1.0)), fall);
}
