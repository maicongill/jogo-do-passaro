// Grava o atlas do impostor: a cor ou a normal do objeto, sem luz nenhuma.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform int pass_index = 0;
// Folhagem com textura: mesma cor, recorte e cartões do prop_textured.gdshader.
uniform bool use_texture = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float ao_power = 0.0;
uniform bool billboard = false;

varying vec3 object_normal;

void vertex() {
	if (billboard) {
		// Cada cópia do atlas está girada, então o cartão abre de frente para a câmera de cada vista.
		mat3 to_object = transpose(mat3(MODEL_MATRIX));
		vec3 right = normalize(to_object * INV_VIEW_MATRIX[0].xyz);
		vec3 up = normalize(to_object * INV_VIEW_MATRIX[1].xyz);
		VERTEX += right * UV2.x + up * UV2.y;
	}
	object_normal = NORMAL;
}

void fragment() {
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	if (use_texture) {
		vec4 tex = texture(albedo_tex, UV);
		if (tex.a < 0.5) {
			discard;
		}
		color = tex.rgb * tint.rgb * pow(max(COLOR.r, 0.001), ao_power);
	}
	if (pass_index == 0) {
		ALBEDO = color;
	} else {
		// A tela converte para sRGB na saída, então entra o inverso para sair o valor exato.
		ALBEDO = pow(normalize(object_normal) * 0.5 + 0.5, vec3(2.2));
	}
}
