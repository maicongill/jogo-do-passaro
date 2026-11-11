// Cor do chão na raiz de cada tufo de grama, calculada uma vez por bloco. O GrassField desenha
// este shader numa SubViewport pequena, um pixel por tufo, e o grass.gdshader lê o pixel do
// próprio tufo. Na grama, a conta do terrain_color.gdshaderinc rodaria em cada vértice de
// cada tufo, a cada frame.
// Entrada, um texel por tufo:
// - roots: posição da raiz no mundo e, no w, a inclinação (1 - normal.y);
// - grounds: cor do bioma (sRGB) e, no w, 1 se for fundo de vale + 2 se não for marca de rio,
//   mais, na parte fracionária, quanto o chão é floresta (até 0.99).
// Saída: cor do chão em linear e, no alfa, quanto o chão é gramado (0 some com o tufo).
shader_type canvas_item;
render_mode blend_disabled, unshaded;

#include "res://shaders/terrain_color.gdshaderinc"

uniform sampler2D roots : filter_nearest;
uniform sampler2D grounds : filter_nearest;

void fragment() {
	ivec2 at = ivec2(UV * vec2(textureSize(roots, 0)));
	vec4 root = texelFetch(roots, at, 0);
	vec4 ground = texelFetch(grounds, at, 0);
	float packed = floor(ground.a);
	float forest = clamp((ground.a - packed) / 0.99, 0.0, 1.0);
	float valley = mod(packed, 2.0);
	float river = floor(packed * 0.5);
	float grass;
	// O tufo só existe onde há peso de grama, então meadow = 1. Na terra ele some.
	vec3 color = terrain_ground_color(ground.rgb, river, forest, valley, 1.0, false, root.xyz,
			root.w, grass);
	COLOR = vec4(color, grass);
}
