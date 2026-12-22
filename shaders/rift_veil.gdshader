shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Velo de un sello. `ready`: ya tiene la luz que pedía y solo falta la batería.
// `gone`: se deshace al abrirse. `drink`: está bebiendo la batería de RIKO.

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(0.45, 0.40, 0.75);
uniform vec3 gold : source_color = vec3(1.0, 0.72, 0.30);
uniform float ready = 0.0;
uniform float gone = 0.0;
uniform float drink = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p * vec2(1.0, 0.92));
	float a = atan(p.y, p.x);
	float n = texture(noise_pack, UV * vec2(0.5, 0.8) + vec2(0.0, TIME * (0.03 + drink * 0.3))).r;
	float weave = pow(abs(sin(UV.y * 26.0 + n * 7.0 - TIME * (0.6 + drink * 6.0))), 10.0);
	float ring = exp(-abs(r - 0.55 - 0.02 * sin(TIME * 1.4)) * 34.0) + exp(-abs(r - 0.42) * 60.0) * 0.6;
	float spokes = exp(-abs(fract(a / 6.28318 * 8.0 + TIME * 0.03 * (1.0 - ready)) - 0.5) * 22.0) * step(r, 0.55) * step(0.2, r);
	float mark = clamp(ring + spokes * 0.7, 0.0, 1.0);
	vec3 c = mix(color, gold, ready);
	float rim = pow(clamp(max(abs(p.x), abs(p.y)), 0.0, 1.0), 6.0);
	float alpha = 0.50 + 0.22 * n + weave * 0.25 + (mark + rim) * 0.5;
	float hole = smoothstep(gone * 1.25 - 0.12, gone * 1.25 + 0.02, n * 0.7 + r * 0.35);
	float burn = (1.0 - smoothstep(0.0, 0.16, abs(gone * 1.25 - (n * 0.7 + r * 0.35)))) * step(0.01, gone);
	ALBEDO = c * (0.55 + n * 0.35 + rim * 0.9 + mark * (1.5 + ready) + weave * 0.5 + drink * 1.5) + gold * burn * 3.0;
	ALPHA = clamp(alpha * hole + burn * 0.8, 0.0, 1.0) * (1.0 - smoothstep(0.92, 1.0, gone));
}
