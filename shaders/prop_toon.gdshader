// Vegetação e rochas. Versão enxuta do toon_base: sem rim, sem retícula e sem outline,
// como a arte do projeto pede para vegetação. A cor vem da malha e da instância.
shader_type spatial;

uniform vec4 shade_tint : source_color = vec4(0.55, 0.6, 0.72, 1.0);
uniform float shade_threshold : hint_range(-1.0, 1.0) = 0.05;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.04;

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float shadow = smoothstep(0.45, 0.55, ATTENUATION);
	float lit = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndotl) * shadow;
	vec3 tone = mix(shade_tint.rgb, vec3(1.0), lit);
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
