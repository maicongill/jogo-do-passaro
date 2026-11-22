// Vento das árvores, igual no tronco e galhos (prop_toon) e na copa (prop_textured). É um campo
// de deslocamento no espaço do objeto: o tronco enverga pouco, crescendo com a altura, e os
// galhos balançam mais quanto mais longe do eixo do tronco. As folhas leem o campo no centro do
// cartão, então andam junto com o galho onde estão, sem balanço próprio.

uniform float wind_strength : hint_range(0.0, 3.0) = 1.0;
// Multiplica as velocidades do tronco e dos galhos.
uniform float wind_speed : hint_range(0.1, 3.0) = 1.0;
uniform vec2 wind_direction = vec2(1.0, 0.3);
// Quanto o topo do tronco anda, em fração da altura da árvore.
uniform float trunk_bend = 0.025;
uniform float trunk_speed = 0.3;
// Quanto a ponta do galho anda, em fração da altura da árvore, e a que distância do eixo o
// galho chega no balanço cheio.
uniform float branch_sway = 0.035;
uniform float branch_speed = 0.9;
uniform float branch_reach = 0.35;
uniform float tree_height = 10.0;

float wind_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Ruído de valor, de -0.5 a 0.5.
float wind_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = wind_hash(i);
	float b = wind_hash(i + vec2(1.0, 0.0));
	float c = wind_hash(i + vec2(0.0, 1.0));
	float d = wind_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y) - 0.5;
}

float wind_noise(vec2 p) {
	return wind_value_noise(p) + wind_value_noise(p * 2.03 + 17.0) * 0.5;
}

// Deslocamento, no espaço do objeto, do ponto `local` de uma árvore com a matriz `model`.
vec3 tree_wind(vec3 local, mat4 model, float time) {
	if (wind_strength <= 0.0) {
		return vec3(0.0);
	}
	// A escala da instância é uniforme: a transposta leva a direção do mundo para o objeto.
	vec3 drift = normalize(transpose(mat3(model)) * vec3(wind_direction.x, 0.0, wind_direction.y));
	vec2 origin = model[3].xz;
	float t = time * wind_speed;

	// Tronco: a rajada é a mesma na árvore inteira, empurra a favor do vento e oscila um pouco.
	float gust = wind_noise(origin * 0.03 - wind_direction * t * trunk_speed) + 0.35;
	float side = wind_noise(origin * 0.03 + 57.0 - wind_direction * t * trunk_speed) * 0.4;
	vec3 across = vec3(-drift.z, 0.0, drift.x);
	float height = clamp(local.y / tree_height, 0.0, 1.0);
	vec3 offset = (drift * gust + across * side) * trunk_bend * tree_height * height * height;

	// Galhos: mais rápidos e cada região da copa com o próprio ritmo. A ponta sobe e desce mais
	// do que vai para os lados, como galho que verga.
	float reach = clamp(length(local.xz) / (branch_reach * tree_height), 0.0, 1.0);
	vec2 at = local.xz * 0.35 + local.y * 0.2 + origin * 0.1 - wind_direction * t * branch_speed;
	vec3 sway = vec3(wind_noise(at), wind_noise(at + 41.0) * 1.3, wind_noise(at + 83.0));
	sway += drift * 0.2 * gust;
	offset += sway * branch_sway * tree_height * reach * sqrt(reach) * height;
	return offset * wind_strength;
}
