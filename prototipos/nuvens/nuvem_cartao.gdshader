// PROTÓTIPO: cartão de nuvem pintada em pé sobre a camada do céu (clouds.gdshaderinc). A
// camada continua inteira; o cartão só acrescenta o volume que sobe dela. Vista de baixo, a
// camada fica na frente: onde o raio da câmera até o cartão cruza nuvem da camada, o cartão
// some. Assim ele parece sair de dentro da nuvem, em vez de ficar colado na frente dela.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#define CLOUD_SKY
#include "res://shaders/clouds.gdshaderinc"

uniform sampler2D art : source_color, filter_linear_mipmap;
// Gira para a câmera em volta do eixo de pé (em vez de ficar parado, como nos cruzados).
uniform bool facing = false;
uniform vec3 horizon_color : source_color = vec3(0.74, 0.88, 0.94);

void vertex() {
	// Anda com o vento da camada (cloud_coords): a mesma nuvem se desloca CLOUD_WIND * 0,004 *
	// cloud_size metros por segundo, para o lado contrário da leitura da imagem.
	mat4 model = MODEL_MATRIX;
	model[3].xz -= CLOUD_WIND * TIME * cloud_speed * 0.004 * cloud_size;
	if (facing) {
		vec3 up = vec3(0.0, 1.0, 0.0);
		vec3 to_camera = INV_VIEW_MATRIX[3].xyz - model[3].xyz;
		to_camera = normalize(vec3(to_camera.x, 0.0, to_camera.z));
		vec3 right = normalize(cross(up, to_camera));
		model = mat4(vec4(right, 0.0), vec4(up, 0.0), vec4(to_camera, 0.0), model[3]);
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * model;
}

void fragment() {
	vec4 paint = texture(art, UV);
	if (paint.a < 0.5) {
		discard;
	}
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 camera = CAMERA_POSITION_WORLD;
	if (camera.y < cloud_height && world.y > cloud_height) {
		float t = (cloud_height - camera.y) / (world.y - camera.y);
		vec2 hit = camera.xz + (world.xz - camera.xz) * t;
		if (cloud_mask(cloud_density(cloud_coords(hit, TIME), TIME)) > 0.5) {
			discard;
		}
	}
	// Longe puxa para a cor do horizonte, igual à camada (sky_anime.gdshader).
	float elevation = normalize(world - camera).y;
	ALBEDO = mix(horizon_color, paint.rgb, 0.45 + 0.55 * smoothstep(0.0, 0.25, elevation));
}
