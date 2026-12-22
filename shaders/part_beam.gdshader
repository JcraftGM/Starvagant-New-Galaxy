shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Columna de luz que señala una pieza de la nave: tenue sobre la pieza para no taparla,
// intensa justo encima y disuelta hacia arriba,
// y sin bordes duros (se apaga donde la superficie se ve de canto).

uniform vec4 color : source_color = vec4(1.0, 0.76, 0.36, 1.0);
uniform float strength = 0.6;

global uniform float night_glow;

void fragment() {
	float up = 1.0 - UV.y * 2.0;                  // la pared del cilindro ocupa UV.y 0..0.5 (0 = arriba)
	float fade = pow(clamp(1.0 - up, 0.0, 1.0), 1.4) * mix(0.12, 1.0, smoothstep(0.12, 0.4, up));
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float bands = 0.8 + 0.2 * sin(up * 38.0 - TIME * 2.6) * sin(up * 11.0 - TIME * 1.1);
	ALBEDO = color.rgb;
	ALPHA = clamp(fade * rim * bands * strength * (1.0 - 0.35 * night_glow), 0.0, 1.0);
}
