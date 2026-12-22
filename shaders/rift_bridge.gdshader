shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;
// Puente de luz: escamas que se encienden de un lado a otro. `on` va de 0 (solo se adivina el
// contorno) a 1 (firme). UV.x cruza el puente (-1..1) y UV.y lo recorre en metros.

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(0.6, 0.75, 1.0);
uniform float on = 0.0;
uniform float len = 10.0;

float hexd(vec2 p) {
	p = abs(p);
	return max(dot(p, vec2(0.5, 0.8660254)), p.x);
}

void fragment() {
	vec2 p = vec2(UV.x * 1.6, UV.y);
	vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5;
	vec2 b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = p - g;
	float h = fract(sin(dot(id, vec2(12.99, 78.23))) * 43758.55);
	float along = UV.y / len;
	float lit = smoothstep(along * 0.75 + h * 0.18, along * 0.75 + h * 0.18 + 0.07, on);
	float cellr = hexd(g);
	float rim = smoothstep(0.36, 0.47, cellr) * (1.0 - smoothstep(0.47, 0.5, cellr));
	float flow = 0.5 + 0.5 * sin(UV.y * 1.4 - TIME * 3.0 + h * 2.0);
	float side = smoothstep(0.86, 0.97, abs(UV.x));
	float ghost = side * step(0.5, fract(UV.y * 0.9 - TIME * 0.25)) * 0.35 * (1.0 - on);
	float body = lit * (0.34 + 0.16 * flow + 0.55 * rim + 0.8 * side);
	ALBEDO = mix(color, vec3(1.0), 0.18 * rim + 0.25 * side) * (0.9 + 1.3 * rim * flow + 1.2 * side);
	ALPHA = clamp(body + ghost, 0.0, 0.95);
}
