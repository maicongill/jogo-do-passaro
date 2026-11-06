// Grava o atlas do impostor: a cor ou a normal do objeto, sem luz nenhuma.
shader_type spatial;
render_mode unshaded, cull_back;

uniform int pass_index = 0;

varying vec3 object_normal;

void vertex() {
	object_normal = NORMAL;
}

void fragment() {
	if (pass_index == 0) {
		ALBEDO = pow(COLOR.rgb, vec3(2.2));
	} else {
		// A tela converte para sRGB na saída, então entra o inverso para sair o valor exato.
		ALBEDO = pow(normalize(object_normal) * 0.5 + 0.5, vec3(2.2));
	}
}
