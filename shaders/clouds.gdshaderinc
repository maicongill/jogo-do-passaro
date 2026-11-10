// Nuvens feitas de três imagens de ruído Perlin sobrepostas (textures/nuvem_perlin_1..3):
// a grande dá o formato da nuvem inteira, a média quebra o contorno e a pequena deixa a borda
// fofa. As três andam com o vento, cada uma num ritmo.
// As nuvens ficam numa camada plana a cloud_height metros. O céu acha o ponto da camada
// olhando da câmera e o chão acha o ponto olhando na direção do sol. Como os dois leem a mesma
// densidade, a sombra cai embaixo da nuvem que aparece no céu.
// Os valores do menu (Visual > Nuvens) chegam por uniformes globais (project.godot >
// shader_globals), então o céu e todos os materiais do chão mudam juntos.

global uniform float cloud_coverage;
global uniform float cloud_speed;
global uniform bool cloud_shadows;
// Metros que a imagem grande cobre no céu.
global uniform float cloud_size;
global uniform float cloud_height;
// Largura da borda da nuvem, em unidades de densidade.
global uniform float cloud_softness;
// Peso de cada imagem: grande, média, pequena.
global uniform vec3 cloud_layer_weights;
// Quantas vezes a média e a pequena se repetem dentro da grande.
global uniform vec2 cloud_layer_scales;
// Quanto cada região do céu foge da quantidade média: umas mais carregadas, outras limpas.
global uniform float cloud_variation;
// Tamanho da sombra no chão em relação à nuvem: 1 é igual, maior engorda e menor afina.
global uniform float cloud_shadow_size;
global uniform sampler2D cloud_noise_1 : filter_linear_mipmap, repeat_enable;
global uniform sampler2D cloud_noise_2 : filter_linear_mipmap, repeat_enable;
global uniform sampler2D cloud_noise_3 : filter_linear_mipmap, repeat_enable;

// Posição de mundo do pixel, gravada no fragment() com CLOUD_FRAGMENT (o light() não tem VERTEX).
// O céu define CLOUD_SKY antes do include, porque shader de céu não tem varying.
#ifndef CLOUD_SKY
varying vec3 cloud_world;
#define CLOUD_FRAGMENT cloud_world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz
#endif

#define CLOUD_WIND vec2(0.94, 0.33)

// Giro de um ângulo fixo. Cada imagem é lida girada num ângulo e numa escala que não fecham
// com as outras, então a grade das repetições nunca se alinha e o céu não forma fileiras.
vec2 cloud_turn(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Ponto da camada (metros, plano xz) para coordenada da imagem grande, já com o vento.
vec2 cloud_coords(vec2 world_xz, float time) {
	return world_xz / cloud_size + CLOUD_WIND * time * cloud_speed * 0.004;
}

// Densidade de 0 a 1: as três imagens somadas pelo peso. A média e a pequena andam um pouco
// mais rápido que a grande, então a nuvem muda de forma devagar enquanto anda.
// `blur` puxa um mipmap mais alto: dá a forma grande sem o ruído fino, boa para a luz.
float cloud_density_blur(vec2 p, float time, float blur) {
	vec2 drift = CLOUD_WIND * time * cloud_speed * 0.004;
	// A grande é lida duas vezes, giradas e em escalas diferentes: a soma só se repete muito
	// longe. A média das duas perde contraste, então ele é esticado de volta.
	float big_a = texture(cloud_noise_1, p, blur).r;
	float big_b = texture(cloud_noise_1, cloud_turn(p, 2.4) * 0.713 + vec2(0.37, 0.61), blur).r;
	float big = (big_a + big_b - 1.0) * 0.7 + 0.5;
	float medium = texture(cloud_noise_2, cloud_turn(p, 0.83) * cloud_layer_scales.x + drift * 0.6, blur).r;
	float small = texture(cloud_noise_3, cloud_turn(p, 1.91) * cloud_layer_scales.y + drift * 1.5, blur).r;
	float total = max(cloud_layer_weights.x + cloud_layer_weights.y + cloud_layer_weights.z, 0.001);
	float density = dot(vec3(big, medium, small), cloud_layer_weights) / total;
	// Regiões bem maiores que uma nuvem ficam mais carregadas ou mais limpas.
	float region = texture(cloud_noise_2, cloud_turn(p, 4.2) * 0.137 + vec2(0.19, 0.83), blur).r;
	return density + (region - 0.5) * cloud_variation;
}

float cloud_density(vec2 p, float time) {
	return cloud_density_blur(p, time, 0.0);
}

// Densidade a partir da qual já é nuvem.
float cloud_cut() {
	return mix(0.72, 0.3, cloud_coverage);
}

// Quanto o ponto é nuvem, de 0 a 1, com a borda suave do menu.
float cloud_mask(float density) {
	float cut = cloud_cut();
	return smoothstep(cut, cut + cloud_softness, density);
}

// Ponto da camada que fica entre `world` e o sol.
vec2 cloud_hit_toward(vec3 world, vec3 dir) {
	return world.xz + dir.xz * (cloud_height - world.y) / dir.y;
}

// Para o light(): 1 no sol, 0 embaixo de uma nuvem. Multiplica a ATTENUATION, e a luz toon
// recorta o resultado no mesmo degrau da sombra projetada.
float cloud_shadow(vec3 world, mat4 inv_view, vec3 light, float time) {
	if (!cloud_shadows) {
		return 1.0;
	}
	vec3 to_sun = normalize((inv_view * vec4(light, 0.0)).xyz);
	if (to_sun.y < 0.05 || world.y > cloud_height) {
		return 1.0;
	}
	vec2 p = cloud_coords(cloud_hit_toward(world, to_sun), time);
	// Baixar o corte engorda a mancha em volta do mesmo formato, então a sombra continua
	// embaixo da nuvem.
	float cut = cloud_cut() - (cloud_shadow_size - 1.0) * 0.12;
	return 1.0 - smoothstep(cut, cut + cloud_softness, cloud_density(p, time));
}
