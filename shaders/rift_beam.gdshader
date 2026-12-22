shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Haz de luz (rayo de los espejos, barrido de los faros y muros de la marea). UV.x va de lado a
// lado y UV.y a lo largo. `solid` = 1 dibuja un muro en vez de un hilo.

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0, 0.35, 0.2);
uniform float power = 1.0;
uniform float solid = 0.0;
uniform float len = 6.0;

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float n = texture(noise_pack, vec2(UV.x * 0.3 + UV.y * len * 0.05, UV.y * 0.4 - TIME * 0.35)).r;
	float thread = pow(1.0 - x, 2.2) + exp(-x * 9.0) * 1.4;
	float wall = (0.30 + 0.75 * pow(UV.y, 1.6)) * (0.55 + 0.75 * n) + exp(-(1.0 - UV.y) * 22.0) * 1.6;
	float k = mix(thread * (0.75 + 0.4 * n), wall, solid);
	ALBEDO = mix(color, vec3(1.0), clamp(k - 1.0, 0.0, 0.7)) * (0.7 + k * 0.7);
	ALPHA = clamp(k * power, 0.0, 1.0);
}
