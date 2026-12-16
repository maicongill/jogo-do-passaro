// Céu anime: degradê azul até o horizonte claro, sol de borda dura com halo e nuvens fofas em
// quatro tons (luz, base, meia sombra e sombra).
// O formato das nuvens vem de shaders/clouds.gdshaderinc (três imagens de Perlin sobrepostas)
// e é o mesmo que faz sombra no chão. Aqui só entra a pintura: o lado virado para o sol
// clareia, o miolo grosso escurece e um ruído fino quebra as faixas, para a nuvem parecer
// fofa em vez de recortada em blocos. O passo do cubemap (reflexo) leva só o degradê, para o
// céu animado não refazer o mapa de reflexo a cada quadro.
shader_type sky;
render_mode use_debanding;

#define CLOUD_SKY
#include "res://shaders/clouds.gdshaderinc"

uniform vec3 top_color : source_color = vec3(0.28, 0.56, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.74, 0.88, 0.94);
// Expoente do degradê: menor deixa o azul forte descer mais perto do horizonte.
uniform float gradient_curve : hint_range(0.2, 2.0) = 0.55;

uniform vec3 sun_color : source_color = vec3(1.0, 0.98, 0.9);
// Raio do disco do sol, em graus.
uniform float sun_size : hint_range(0.5, 8.0) = 1.8;
uniform vec3 halo_color : source_color = vec3(1.0, 0.95, 0.82);
uniform float halo_strength : hint_range(0.0, 1.0) = 0.35;

// As quatro cores da nuvem, da mais clara para a mais escura.
uniform vec3 cloud_color_light : source_color = vec3(1.0, 1.0, 0.97);
uniform vec3 cloud_color_base : source_color = vec3(0.92, 0.94, 1.0);
uniform vec3 cloud_color_half : source_color = vec3(0.78, 0.8, 0.95);
uniform vec3 cloud_color_shadow : source_color = vec3(0.62, 0.63, 0.85);
// Onde cada cor começa no valor de luz da nuvem (0 = sombra, 1 = luz).
uniform float cloud_band_light : hint_range(0.0, 1.0) = 0.6;
uniform float cloud_band_base : hint_range(0.0, 1.0) = 0.36;
uniform float cloud_band_half : hint_range(0.0, 1.0) = 0.22;
// Suavidade entre uma cor e outra: perto de 0 fica em degraus duros.
uniform float cloud_band_soft : hint_range(0.0, 0.1) = 0.015;
// Distância (em frações da imagem grande) até onde se olha para saber se o sol chega.
uniform float cloud_light_offset : hint_range(0.0, 0.2) = 0.03;
// Quanto a diferença de espessura vira luz ou sombra.
uniform float cloud_light_contrast : hint_range(0.0, 20.0) = 6.0;
// Quanto o miolo grosso da nuvem escurece.
uniform float cloud_core_dark : hint_range(0.0, 1.0) = 0.12;
// Ruído fino que quebra as faixas e deixa a nuvem fofa.
uniform float cloud_noise_amount : hint_range(0.0, 1.0) = 0.15;
uniform float cloud_noise_scale : hint_range(1.0, 60.0) = 5.0;

// PROTÓTIPO do híbrido: a camada some perto do horizonte (lá ficam as nuvens pintadas) ou
// some toda (só os planos cruzados).
uniform bool show_layer = true;
uniform vec2 horizon_cut = vec2(0.02, 0.1);
// A folga do céu de hoje (0,05) aproxima as nuvens do horizonte. Com 0 a camada fica no lugar
// certo do mundo, e os cartões pousam em cima da nuvem que se vê.
uniform float layer_bias = 0.05;

void sky() {
	float height = EYEDIR.y;
	float up = pow(clamp(height, 0.0, 1.0), gradient_curve);
	vec3 color = mix(horizon_color, top_color, up);

	if (LIGHT0_ENABLED) {
		float to_sun = dot(EYEDIR, LIGHT0_DIRECTION);
		float halo = pow(max(to_sun, 0.0), 24.0) * halo_strength;
		color += halo_color * halo;
		if (!AT_CUBEMAP_PASS) {
			float disc_cos = cos(radians(sun_size));
			color = mix(color, sun_color, smoothstep(disc_cos - 0.00015, disc_cos + 0.00015, to_sun));
		}
	}

	float below = cloud_height - POSITION.y;
	if (!AT_CUBEMAP_PASS && height > 0.0 && below > 0.0) {
		// Ponto da camada visto daqui. A folga no divisor segura o tamanho das nuvens perto do
		// horizonte, onde a sombra no chão já está longe demais para notar a diferença.
		vec2 hit = POSITION.xz + EYEDIR.xz * below / (height + layer_bias);
		vec2 p = cloud_coords(hit, TIME);
		float density = cloud_density(p, TIME);
		float cloud = cloud_mask(density);

		// Luz: se a nuvem é mais fina no lado do sol, este ponto recebe luz; se é mais grossa,
		// fica atrás e escurece.
		vec2 toward_sun = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION.xz + vec2(0.0001)) : vec2(0.0, 1.0);
		float here = cloud_density_blur(p, TIME, 3.0);
		float ahead = cloud_density_blur(p + toward_sun * cloud_light_offset, TIME, 3.0);
		float light = 0.5 + (here - ahead) * cloud_light_contrast;
		float core = clamp((density - cloud_cut()) / 0.25, 0.0, 1.0);
		light -= core * cloud_core_dark;
		light += (texture(cloud_noise_3, p * cloud_noise_scale).r - 0.5) * cloud_noise_amount;

		float s = cloud_band_soft + 0.0005;
		vec3 cloud_color = cloud_color_shadow;
		cloud_color = mix(cloud_color, cloud_color_half, smoothstep(cloud_band_half - s, cloud_band_half + s, light));
		cloud_color = mix(cloud_color, cloud_color_base, smoothstep(cloud_band_base - s, cloud_band_base + s, light));
		cloud_color = mix(cloud_color, cloud_color_light, smoothstep(cloud_band_light - s, cloud_band_light + s, light));

		// Longe, a nuvem puxa para a cor do horizonte e some antes de encostar nele.
		float distance_fade = smoothstep(0.0, 0.25, height);
		cloud_color = mix(horizon_color, cloud_color, 0.45 + 0.55 * distance_fade);
		// Quem voa perto da camada vê as nuvens sumirem em vez de atravessá-las.
		cloud *= smoothstep(horizon_cut.x, horizon_cut.y, height) * smoothstep(0.0, 150.0, below);
		cloud *= show_layer ? 1.0 : 0.0;
		color = mix(color, cloud_color, cloud);
	}

	COLOR = color;
}
