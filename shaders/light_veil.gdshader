shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Cortina de luz entre dos postes: la barrera que la noche apaga, la sombra que la noche
// levanta (`shade` = 1) y el velo del arco de salida. `on` va de 0 (nada) a 1 (cerrada).

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0, 0.86, 0.55);
uniform float on = 1.0;
uniform float shade = 0.0;
uniform float soft = 0.0;            // 1 = se apaga hacia los bordes
uniform float fade = 1.0;            // fuerza de todo a la vez

void fragment() {
	float up = 1.0 - UV.y;
	float n = texture(noise_pack, vec2(UV.x * 0.30, up * 0.24 - TIME * mix(0.09, -0.05, shade))).r;
	float m = texture(noise_pack, vec2(UV.x * 0.85 + 0.37, up * 0.55 + TIME * 0.12)).r;
	float strands = pow(0.5 + 0.5 * sin((UV.x + (n - 0.5) * 0.16) * 40.0), 4.0);
	float full = smoothstep(on * 1.12, on * 1.12 - 0.14, up + (m - 0.5) * 0.08) * step(0.004, on);
	float lip = exp(-abs(up - on * 1.08) * 26.0) * step(0.004, on) * step(on, 0.99);
	float side = smoothstep(0.0, 0.06 + soft * 0.4, UV.x) * smoothstep(1.0, 0.94 - soft * 0.4, UV.x);
	float foot = exp(-up * 9.0);
	float k = 0.34 + 0.34 * strands + 0.26 * n + foot * 0.45 + smoothstep(0.88, 1.0, up) * 0.35 * (1.0 - soft);
	vec3 light = mix(color, vec3(1.0), clamp(strands * 0.45 + foot * 0.4, 0.0, 0.7)) * (0.8 + k * 0.7);
	vec3 dark = mix(color * 0.12, color * 1.25, clamp(strands * 0.55 + foot * 0.55 + pow(m, 4.0), 0.0, 1.0));
	ALBEDO = mix(light, dark, shade) + color * lip * 1.6;
	ALPHA = clamp((mix(k, 0.62 + 0.3 * n, shade) * full + lip * 0.8) * mix(1.0, side, 0.35 + 0.65 * soft), 0.0, 0.95) * fade;
}
