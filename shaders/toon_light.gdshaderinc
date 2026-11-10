// Luz toon comum do jogo. Referência: a esfera branca (primeira) do quadro de materiais
// standard/metálico em cel shading.
// - Sombra própria em um degrau curto, num tom frio e lavanda da própria cor, nunca cinza.
// - Sombra projetada um degrau mais escura que a sombra própria.
// - Brilho grande e de borda macia, só onde a luz bate em cheio.
// - Rim fino e claro no contorno do lado da luz.
// - Luz rebatida fraca no contorno do lado da sombra.
// Quem inclui chama toon_light() dentro de light(). Cada material ajusta os uniforms.

// Valores padrão: cada shader pode trocar com #define antes do #include.
#ifndef TOON_SHADE
#define TOON_SHADE vec4(0.64, 0.64, 0.8, 1.0)
#endif
#ifndef TOON_CAST_SHADE
#define TOON_CAST_SHADE vec4(0.47, 0.47, 0.64, 1.0)
#endif
#ifndef TOON_THRESHOLD
#define TOON_THRESHOLD 0.05
#endif
#ifndef TOON_SOFTNESS
#define TOON_SOFTNESS 0.05
#endif
#ifndef TOON_HIGHLIGHT
#define TOON_HIGHLIGHT 0.0
#endif
#ifndef TOON_HIGHLIGHT_SIZE
#define TOON_HIGHLIGHT_SIZE 0.3
#endif
#ifndef TOON_RIM
#define TOON_RIM 0.0
#endif
#ifndef TOON_BOUNCE
#define TOON_BOUNCE 0.0
#endif

uniform vec4 shade_tint : source_color = TOON_SHADE;
uniform vec4 cast_shade_tint : source_color = TOON_CAST_SHADE;
uniform float shade_threshold : hint_range(-1.0, 1.0) = TOON_THRESHOLD;
uniform float shade_softness : hint_range(0.0, 0.5) = TOON_SOFTNESS;

uniform float highlight_strength : hint_range(0.0, 1.0) = TOON_HIGHLIGHT;
// 0 é um ponto; 1 cobre o lado claro inteiro.
uniform float highlight_size : hint_range(0.0, 1.0) = TOON_HIGHLIGHT_SIZE;
uniform float highlight_softness : hint_range(0.0, 0.3) = 0.035;

uniform float rim_strength : hint_range(0.0, 1.0) = TOON_RIM;
uniform float rim_width : hint_range(0.0, 1.0) = 0.25;
uniform float bounce_strength : hint_range(0.0, 1.0) = TOON_BOUNCE;

void toon_light(vec3 normal, vec3 light, vec3 view, float attenuation, vec3 light_color,
		inout vec3 diffuse, inout vec3 specular) {
	float ndotl = dot(normal, light);
	float form = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndotl);
	float cast = smoothstep(0.42, 0.58, attenuation);
	float lit = form * cast;
	// Onde a forma está virada para a luz mas outro objeto tapa o sol, entra o tom mais escuro.
	vec3 shade = mix(shade_tint.rgb, cast_shade_tint.rgb, form * (1.0 - cast));
	vec3 tone = mix(shade, vec3(1.0), lit);

	float facing = 1.0 - max(dot(normal, view), 0.0);
	float edge = smoothstep(1.0 - rim_width - 0.03, 1.0 - rim_width + 0.03, facing);
	tone += edge * lit * rim_strength;
	tone += edge * (1.0 - form) * bounce_strength * shade_tint.rgb;
	diffuse += tone * light_color / PI;

	float half_angle = max(dot(normal, normalize(light + view)), 0.0);
	float cut = 1.0 - highlight_size * highlight_size;
	float blob = smoothstep(cut - highlight_softness, cut + highlight_softness, half_angle);
	specular += blob * lit * highlight_strength * light_color / PI;
}
