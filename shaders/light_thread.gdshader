shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Hilera de puntos que va de una lámpara a lo que mueve, del color de la luz que pide. Los
// puntos caminan hacia allí; con `on` = 1, la luz ya está pasando.

uniform vec3 color : source_color = vec3(0.43, 0.69, 1.0);
uniform float on = 0.0;
uniform float len = 4.0;
uniform float wide = 0.36;

void fragment() {
	float x = UV.x * len;
	float step_m = 0.62;
	vec2 c = vec2((fract(x / step_m - TIME * mix(0.35, 1.5, on)) - 0.5) * step_m, (UV.y - 0.5) * wide);
	float r = length(c);
	float dotk = smoothstep(0.095, 0.055, r) + 0.45 * smoothstep(0.18, 0.05, r) * on;
	float ends = smoothstep(0.0, 0.5, x) * smoothstep(len, len - 0.5, x);
	ALBEDO = mix(color, vec3(1.0), 0.25 + 0.25 * on);
	ALPHA = dotk * ends * mix(0.42, 1.0, on);
}
