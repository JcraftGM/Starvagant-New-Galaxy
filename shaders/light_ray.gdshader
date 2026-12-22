shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Haz de una lámpara a un espejo: un cilindro que se ve como un hilo brillante con halo. Tapa un
// poco lo que tiene detrás para que su color se distinga también sobre la nieve.
// UV.y va a lo largo; `len`, su largo en metros.

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(0.43, 0.69, 1.0);
uniform float on = 1.0;
uniform float len = 4.0;

void fragment() {
	float f = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float n = texture(noise_pack, vec2(UV.y * len * 0.06 + TIME * 0.35, UV.x)).r;
	float core = pow(f, 26.0);
	float halo = pow(f, 2.4) * (0.50 + 0.30 * n);
	vec3 deep = pow(color, vec3(1.7));
	float a = clamp((core + halo) * on, 0.0, 1.0);
	ALBEDO = mix(deep * 1.3, mix(color, vec3(1.0), 0.7) * 1.7, core) * a;
	ALPHA = a * 0.85;
}
