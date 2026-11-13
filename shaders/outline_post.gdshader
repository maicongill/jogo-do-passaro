// Contorno em pós-processamento: um quadrado que cobre a tela lê profundidade e normal e
// escurece as bordas dos objetos. Vale para tudo de uma vez, sem material extra por objeto.
// - Silhueta: onde o vizinho está bem mais longe, a linha fica do lado do objeto da frente.
// - Quina: onde a normal vira de repente (pedra facetada, encontro de objetos).
// A cor é a da própria tela escurecida e puxada para um roxo escuro: contorno no matiz do
// objeto, nunca preto chapado. Afina e some com a distância.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;

uniform float width_px : hint_range(0.0, 4.0) = 1.5;
// Diferença relativa de profundidade que já conta como silhueta.
uniform float depth_threshold : hint_range(0.01, 1.0) = 0.12;
// 1 - cos do ângulo entre normais que conta como quina.
uniform float normal_threshold : hint_range(0.05, 1.5) = 0.55;
uniform vec4 outline_tint : source_color = vec4(0.16, 0.1, 0.2, 1.0);
// Quanto da cor do objeto fica na linha (0 = só a cor do contorno).
uniform float keep_color : hint_range(0.0, 1.0) = 0.3;
uniform float strength : hint_range(0.0, 1.0) = 0.85;
// Pula árvores e grama: esses shaders gravam rugosidade 0,5 como marca.
uniform bool skip_vegetation = false;
uniform float fade_start = 60.0;
uniform float fade_end = 220.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_projection) {
	float depth = texture(depth_tex, uv).r;
	// Céu: profundidade 0 no Z invertido. Vira "muito longe" em vez de dividir por zero.
	if (depth < 0.000001) {
		return 1e6;
	}
	vec4 view = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return -view.z / view.w;
}

vec3 view_normal(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

// Medido no jogo: rugosidade 0,5 chega aqui perto de 0,52, e o resto (rugosidade 1) chega
// em 1,0; o céu fica em 0. A faixa larga aguenta a perda de precisão da codificação.
bool is_vegetation(vec2 uv) {
	float stored = texture(normal_tex, uv).a;
	return stored > 0.3 && stored < 0.64;
}

// Rugosidade 0,75, usada nas estruturas de blocos: só a silhueta, sem linha de quina.
bool is_silhouette_only(vec2 uv) {
	float stored = texture(normal_tex, uv).a;
	return stored > 0.64 && stored < 0.9;
}

// Rugosidade 0,25, usada no cacto: nunca leva contorno.
bool is_unlined(vec2 uv) {
	float stored = texture(normal_tex, uv).a;
	return stored > 0.1 && stored < 0.3;
}

bool skips(vec2 uv) {
	return is_unlined(uv) || (skip_vegetation && is_vegetation(uv));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 color = texture(screen_tex, uv).rgb;
	float center = linear_depth(uv, INV_PROJECTION_MATRIX);
	float fade = 1.0 - smoothstep(fade_start, fade_end, center);
	// Longe a linha afina até meio pixel, para não virar sujeira no horizonte.
	vec2 step_px = mix(min(0.5, width_px), width_px, fade) / VIEWPORT_SIZE;
	vec3 normal = view_normal(uv);

	float skip = skips(uv) ? 0.0 : 1.0;
	float silhouette = 0.0;
	float crease = 0.0;
	vec2 offsets[4] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
	for (int i = 0; i < 4; i++) {
		// Preso dentro da tela: fora dela a leitura dá a volta e desenha linha na borda.
		vec2 other_uv = clamp(uv + offsets[i] * step_px, 0.5 / VIEWPORT_SIZE,
				1.0 - 0.5 / VIEWPORT_SIZE);
		float other = linear_depth(other_uv, INV_PROJECTION_MATRIX);
		silhouette = max(silhouette, step(depth_threshold, (other - center) / center));
		// Só compara normais na mesma superfície aproximada, senão a silhueta conta duas vezes.
		if (abs(other - center) / center < depth_threshold && !skips(other_uv)
				&& !is_silhouette_only(uv) && !is_silhouette_only(other_uv)) {
			crease = max(crease, step(normal_threshold, 1.0 - dot(normal, view_normal(other_uv))));
		}
	}
	float edge = max(silhouette, crease) * fade * strength * skip;
	// Só a linha é desenhada. Repintar a tela inteira com a cópia dela apagaria o que vem
	// depois da cópia, como a água.
	ALBEDO = mix(outline_tint.rgb, color * outline_tint.rgb * 4.0, keep_color);
	ALPHA = edge;
}
