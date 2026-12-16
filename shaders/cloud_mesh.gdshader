// Nuvens 3D (scripts/terrain/cloud_meshes.gd). Cada nuvem é um bloco de esferas (MultiMesh);
// cada esfera guarda no INSTANCE_CUSTOM o centro da nuvem e a altura dela. A luz usa a direção
// que sai do centro da nuvem, e não a de cada esfera: assim a luz e a sombra cobrem a nuvem
// inteira como uma forma só, nas mesmas faixas de cor da camada (sky_anime.gdshader).
//
// As nuvens ficam a quilômetros, além do alcance da câmera. Cada ponto é puxado para perto ao
// longo da linha até a câmera: na tela ele fica no mesmo lugar, só a profundidade muda. Por
// isso a névoa de profundidade fica desligada (ela leria a distância puxada); o horizonte
// clareia pela altura na tela, como na camada.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, world_vertex_coords;

#define CLOUD_SKY
#include "res://shaders/clouds.gdshaderinc"

uniform vec3 cloud_color_light : source_color = vec3(1.0, 1.0, 0.97);
uniform vec3 cloud_color_base : source_color = vec3(0.92, 0.94, 1.0);
uniform vec3 cloud_color_half : source_color = vec3(0.78, 0.8, 0.95);
uniform vec3 cloud_color_shadow : source_color = vec3(0.62, 0.63, 0.85);
uniform float cloud_band_light = 0.6;
uniform float cloud_band_base = 0.36;
uniform float cloud_band_half = 0.22;
uniform float cloud_band_soft = 0.015;

// Direção para o sol, no mundo.
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 horizon_color : source_color = vec3(0.74, 0.88, 0.94);
// Alcance da câmera: até a metade dele a nuvem fica onde está; depois é puxada para caber.
uniform float draw_far = 3000.0;
// 0: cada esfera tem a luz dela; 1: a nuvem inteira é iluminada como uma bola só.
uniform float normal_blend : hint_range(0.0, 1.0) = 0.7;
// Quanto o ruído mexe a superfície, em fração do raio da esfera.
uniform float bump : hint_range(0.0, 0.5) = 0.12;
// Tamanho do ruído, em metros.
uniform float bump_size = 180.0;
// Quanto a base escurece (o topo recebe mais luz).
uniform float bottom_dark : hint_range(0.0, 1.0) = 0.25;
// Luz que chega no lado contra o sol (o céu ilumina a nuvem toda um pouco).
uniform float ambient : hint_range(0.0, 1.0) = 0.25;
// Borda clara no contorno, mais forte com o sol atrás da nuvem.
uniform float rim : hint_range(0.0, 1.0) = 0.6;

varying vec3 world_normal;
varying float height01;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Ruído de valor 3D, de 0 a 1.
float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	// Anda com o vento da camada: a sombra no chão (a mesma conta) anda junto.
	vec3 wind = vec3(CLOUD_WIND.x, 0.0, CLOUD_WIND.y) * TIME * cloud_speed * 0.004 * cloud_size;
	vec3 world = VERTEX - wind;
	vec3 sphere_normal = normalize(NORMAL);
	vec3 center = INSTANCE_CUSTOM.xyz - wind;
	float tall = INSTANCE_CUSTOM.w;
	float puff = length(MODEL_MATRIX[0].xyz);
	// O ruído segue a nuvem (em coordenadas dela), para a superfície não "escorrer" com o vento.
	world += sphere_normal * (value_noise((world - center) / bump_size) - 0.5) * 2.0 * bump * puff;
	// Base reta: nada desce abaixo da altura das nuvens.
	world.y = max(world.y, cloud_height);
	// A direção que sai do centro, achatada como a nuvem (mais larga que alta).
	vec3 from_center = normalize((world - center) * vec3(1.0, 2.2, 1.0));
	world_normal = normalize(mix(sphere_normal, from_center, normal_blend));
	height01 = clamp((world.y - cloud_height) / max(tall * 0.9, 1.0), 0.0, 1.0);
	// As bases de todas as esferas caem no mesmo plano e brigam pelo mesmo pixel: com a mesma
	// direção (para baixo) elas dão a mesma cor, e a briga não aparece.
	if (world.y <= cloud_height + 0.01) {
		world_normal = vec3(0.0, -1.0, 0.0);
	}
	// Puxa para dentro do alcance. A distância nova cresce sempre com a real (quem está mais
	// longe continua atrás) e nunca passa de 97% do alcance.
	vec3 camera = CAMERA_POSITION_WORLD;
	float near_part = draw_far * 0.5;
	float far_part = draw_far * 0.47;
	float distance_real = length(world - camera);
	if (distance_real > near_part) {
		float pulled = near_part + far_part * (1.0 - exp(-(distance_real - near_part) / far_part));
		world = camera + (world - camera) * (pulled / distance_real);
	}
	VERTEX = world;
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(world_normal);
	// Só a direção importa aqui, e ela não muda quando o ponto é puxado.
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - world);
	vec3 sun = normalize(sun_direction);
	float light = dot(n, sun) * 0.5 + 0.5;
	light = ambient + (1.0 - ambient) * light;
	light -= (1.0 - height01) * bottom_dark;
	float edge = pow(1.0 - clamp(dot(n, to_camera), 0.0, 1.0), 2.0);
	light += edge * rim * clamp(dot(-to_camera, sun) + 0.6, 0.0, 1.0);

	float s = cloud_band_soft + 0.0005;
	vec3 color = cloud_color_shadow;
	color = mix(color, cloud_color_half, smoothstep(cloud_band_half - s, cloud_band_half + s, light));
	color = mix(color, cloud_color_base, smoothstep(cloud_band_base - s, cloud_band_base + s, light));
	color = mix(color, cloud_color_light, smoothstep(cloud_band_light - s, cloud_band_light + s, light));
	// Longe puxa para a cor do horizonte, igual à camada.
	float elevation = -to_camera.y;
	ALBEDO = mix(horizon_color, color, 0.45 + 0.55 * smoothstep(0.0, 0.25, elevation));
}
