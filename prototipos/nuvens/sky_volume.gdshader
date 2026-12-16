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

// PROTÓTIPO do volume. A imagem vertical: x é a densidade da coluna (0 na borda da nuvem, 1 no
// miolo), y a altura dentro da nuvem (0 no topo da imagem = topo da nuvem). R: é nuvem.
// G: luz por altura.
uniform sampler2D cloud_profile : filter_linear, repeat_disable;
uniform float cloud_thickness = 700.0;
// Passos do raio pela fatia: mais passos, borda mais certa e mais custo.
uniform int cloud_steps = 48;

// R e G da imagem vertical no ponto `q` do mundo, ou zero fora da fatia ou fora da nuvem.
vec4 cloud_shape(vec3 q) {
	float h = (q.y - cloud_height) / cloud_thickness;
	if (h < 0.0 || h > 1.0) {
		return vec4(0.0);
	}
	vec2 p = cloud_coords(q.xz, TIME);
	// A borda vista de cima vem da densidade fina, como hoje. A altura vem da forma borrada
	// (mipmap alto): assim o topo sobe em cúpulas lisas, sem espinhos do ruído miúdo.
	if (cloud_density(p, TIME) < cloud_cut()) {
		return vec4(0.0);
	}
	float smooth_density = cloud_density_blur(p, TIME, 4.0);
	float core = clamp((smooth_density - cloud_cut() + 0.05) / 0.25, 0.0, 1.0);
	return texture(cloud_profile, vec2(core, 1.0 - h));
}

// A mesma forma só pelo borrado: para a sombra própria, que não precisa (e não deve) pegar o
// ruído miúdo, senão a sombra sai pontilhada.
float cloud_shape_soft(vec3 q) {
	float h = (q.y - cloud_height) / cloud_thickness;
	if (h < 0.0 || h > 1.0) {
		return 0.0;
	}
	float smooth_density = cloud_density_blur(cloud_coords(q.xz, TIME), TIME, 4.0);
	float core = clamp((smooth_density - cloud_cut() + 0.05) / 0.25, 0.0, 1.0);
	return smooth_density < cloud_cut() - 0.05 ? 0.0 : texture(cloud_profile, vec2(core, 1.0 - h)).r;
}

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

	// PROTÓTIPO: a camada tem espessura. O raio da câmera atravessa a fatia entre a base e o
	// topo e para na primeira amostra que é nuvem. A imagem vertical (cloud_profile) decide,
	// para cada altura dentro da fatia, quanta densidade a coluna precisa ter para ainda ser
	// nuvem: a base é reta e só o miolo denso sobe até o topo, o que arredonda a nuvem.
	float below = cloud_height - POSITION.y;
	if (!AT_CUBEMAP_PASS && height > 0.0 && below > 0.0) {
		float dy = max(height, 0.02);
		vec3 dir = normalize(vec3(EYEDIR.x, dy, EYEDIR.z));
		float t0 = below / dir.y;
		float t1 = (below + cloud_thickness) / dir.y;
		float dt = (t1 - t0) / float(cloud_steps);
		vec3 to_sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
		float cloud = 0.0;
		float light = 0.0;
		for (int i = 0; i < cloud_steps; i++) {
			float t = t0 + (float(i) + 0.5) * dt;
			vec4 shape = cloud_shape(POSITION + dir * t);
			if (shape.r > 0.5) {
				// Acha a borda entre o passo anterior e este, para o contorno não sair em degraus.
				float inside = t;
				float outside = t - dt;
				for (int b = 0; b < 5; b++) {
					float middle = (inside + outside) * 0.5;
					if (cloud_shape(POSITION + dir * middle).r > 0.5) {
						inside = middle;
					} else {
						outside = middle;
					}
				}
				vec3 q = POSITION + dir * inside;
				shape = cloud_shape(q);
				cloud = 1.0;
				// Altura dentro da nuvem (canal G da imagem): a base escurece, o topo clareia.
				light = 0.25 + shape.g * 0.75;
				// Sombra da própria nuvem: anda um pouco na direção do sol e vê se ainda é nuvem.
				float blocked = 0.0;
				for (int k = 1; k <= 4; k++) {
					float ahead = cloud_shape_soft(q + to_sun * cloud_thickness * 0.22 * float(k));
					blocked += ahead * 0.25;
				}
				light -= blocked * 0.3;
				// Sem o ruído fino da pintura: nas paredes ele muda a cada pixel e pontilha.
				break;
			}
		}

		float s = cloud_band_soft + 0.0005;
		vec3 cloud_color = cloud_color_shadow;
		cloud_color = mix(cloud_color, cloud_color_half, smoothstep(cloud_band_half - s, cloud_band_half + s, light));
		cloud_color = mix(cloud_color, cloud_color_base, smoothstep(cloud_band_base - s, cloud_band_base + s, light));
		cloud_color = mix(cloud_color, cloud_color_light, smoothstep(cloud_band_light - s, cloud_band_light + s, light));

		float distance_fade = smoothstep(0.0, 0.25, height);
		cloud_color = mix(horizon_color, cloud_color, 0.45 + 0.55 * distance_fade);
		cloud *= smoothstep(0.02, 0.1, height) * smoothstep(0.0, 150.0, below);
		color = mix(color, cloud_color, cloud);
	}

	COLOR = color;
}
