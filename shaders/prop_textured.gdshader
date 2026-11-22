// Folhagem em cartões com alpha, no estilo da árvore anime (guias/arvore-anime-folhagem.md).
// A normal vem da malha (esférica por tufo, feita no Blender) e vale nos dois lados do cartão.
// Luz: rampa de cores em degraus, AO gravado no Blender e um gradiente que escurece o lado da
// copa oposto ao sol. O vento (tree_wind.gdshaderinc) move a copa junto com os galhos.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/clouds.gdshaderinc"
#include "res://shaders/tree_wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
// A textura da folha é uma máscara branca; a cor base vem daqui.
uniform vec4 tint : source_color = vec4(1.0);
// AO do Blender no vermelho da cor por vértice. A potência reforça as manchas escuras.
uniform float ao_power : hint_range(0.0, 3.0) = 0.6;
// Ligado: cada cartão está fechado no centro e o UV2 guarda o canto, que abre de frente para
// a câmera. Na sombra a "câmera" é o sol, então os cartões encaram o sol.
uniform bool billboard = false;

// Rampa de luz: 0 é o lado contrário ao sol, 1 é de frente para ele. Multiplica a cor base,
// então o matiz se mantém. Interpolação Constant para sair em degraus.
uniform sampler2D light_ramp : source_color, filter_linear, repeat_disable;
// Gradiente lateral: a copa inteira escurece no lado oposto ao sol, igual em toda árvore.
uniform vec3 crown_center = vec3(0.0, 6.0, 0.0);
uniform float crown_radius = 4.0;
uniform float side_darkening : hint_range(0.0, 1.0) = 0.35;

// As versões reduzidas da textura (mipmaps) fazem a média do alfa, e um cacho de folhas pequenas
// com vãos cai abaixo do recorte de longe: a copa some. O alfa ganha força a cada redução.
uniform float mip_alpha_boost : hint_range(0.0, 1.0) = 0.35;

float leaf_alpha(float alpha, vec2 uv, vec2 texture_size) {
	vec2 dx = dFdx(uv * texture_size);
	vec2 dy = dFdy(uv * texture_size);
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	return alpha * (1.0 + lod * mip_alpha_boost);
}

varying vec3 view_normal;
varying vec3 crown_offset;

void vertex() {
	// O centro do cartão anda com o galho; o cartão abre em volta dele.
	VERTEX += tree_wind(VERTEX, MODEL_MATRIX, TIME);
	vec2 corner = UV2;
	if (billboard) {
		// A escala da instância é uniforme, então a transposta leva direções para o objeto.
		mat3 to_object = transpose(mat3(MODEL_MATRIX));
		vec3 right = normalize(to_object * INV_VIEW_MATRIX[0].xyz);
		vec3 up = normalize(to_object * INV_VIEW_MATRIX[1].xyz);
		VERTEX += right * corner.x + up * corner.y;
	}
	view_normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	crown_offset = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz
			- (MODELVIEW_MATRIX * vec4(crown_center, 1.0)).xyz;
	crown_offset /= crown_radius * length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	CLOUD_FRAGMENT;
	vec4 tex = texture(albedo_tex, UV);
	if (leaf_alpha(tex.a, UV, vec2(textureSize(albedo_tex, 0))) < alpha_cut) {
		discard;
	}
	float ao = pow(max(COLOR.r, 0.001), ao_power);
	ALBEDO = tex.rgb * tint.rgb * ao;
	NORMAL = view_normal;
	SPECULAR = 0.0;
	// Marca de vegetação para o contorno (outline_post): a luz toon não usa a rugosidade.
	ROUGHNESS = 0.5;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	// Sombra das nuvens (shaders/clouds.gdshaderinc) entra junto com a sombra projetada.
	float attenuation = ATTENUATION * cloud_shadow(cloud_world, INV_VIEW_MATRIX, LIGHT, TIME);
	float shadow = smoothstep(0.45, 0.55, attenuation);
	// Mesmo papel do "Gradient Texture (Easing)" mapeado na luz no vídeo.
	float side = smoothstep(-1.0, 0.6, dot(crown_offset, LIGHT));
	float light_amount = (ndotl * 0.5 + 0.5) * mix(0.35, 1.0, shadow);
	light_amount *= mix(1.0 - side_darkening, 1.0, side);
	vec3 tone = texture(light_ramp, vec2(clamp(light_amount, 0.01, 0.99), 0.5)).rgb;
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
