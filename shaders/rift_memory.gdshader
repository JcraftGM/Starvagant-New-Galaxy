shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_opaque, shadows_disabled;
// Recuerdo: figuras de luz que tiemblan, como una grabación muy vieja. `seen` las hace aparecer.

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0, 0.80, 0.50);
instance uniform float seen = 0.0;

varying float wy;

void vertex() {
	float w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	wy = w;
	float jolt = step(0.985, fract(sin(floor(TIME * 9.0) * 12.9) * 4375.5));
	VERTEX.x += jolt * 0.10 * sin(w * 9.0);
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	float scan = 0.72 + 0.28 * sin(wy * 34.0 - TIME * 5.0);
	float n = texture(noise_pack, vec2(wy * 0.4, TIME * 0.05)).r;
	ALBEDO = color * (0.35 + 1.5 * rim) * scan;
	ALPHA = clamp(seen * (0.30 + 0.9 * rim) * (0.6 + 0.6 * n), 0.0, 1.0);
}
