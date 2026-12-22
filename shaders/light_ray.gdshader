shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Haz de una lámpara a un espejo: un cilindro que se ve como un hilo brillante con halo.
// UV.y va a lo largo; `len`, su largo en metros.

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(0.43, 0.69, 1.0);
uniform float on = 1.0;
uniform float len = 4.0;

void fragment() {
	float f = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float n = texture(noise_pack, vec2(UV.y * len * 0.06 + TIME * 0.35, UV.x)).r;
	float core = pow(f, 16.0);
	float halo = pow(f, 3.0) * (0.24 + 0.22 * n);
	ALBEDO = mix(color, vec3(1.0), core * 0.75) * (0.9 + core * 1.4);
	ALPHA = clamp((core * 0.95 + halo) * on, 0.0, 1.0);
}
