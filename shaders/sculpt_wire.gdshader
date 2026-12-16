// Linhas da malha (wireframe) do terreno, ligadas no painel em "Edição do terreno".
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, blend_mix;

uniform vec4 line_color : source_color = vec4(0.05, 0.05, 0.08, 1.0);
uniform float fade_start = 60.0;
uniform float fade_end = 160.0;

void vertex() {
	// Desloca as linhas pela normal para não brigarem com a superfície.
	VERTEX += NORMAL * 0.04;
}

void fragment() {
	ALBEDO = line_color.rgb;
	// Some com a distância para não virar uma mancha escura no horizonte.
	ALPHA = line_color.a * (1.0 - smoothstep(fade_start, fade_end, length(VERTEX)));
}
