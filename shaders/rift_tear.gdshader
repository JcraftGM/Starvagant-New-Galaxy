shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// El desgarrón: una raja en el aire con el vacío dentro y un borde azul por un lado y rosa por
// el otro. `open` va de 0 (cerrada) a 1. Mira siempre a la cámara, girando solo en vertical.

#include "common.gdshaderinc"

uniform float open = 1.0;
uniform vec3 left_color : source_color = vec3(0.25, 0.55, 1.0);
uniform vec3 right_color : source_color = vec3(1.0, 0.30, 0.68);
uniform float calm = 0.0;                    // 1 = salida de un Remanso: más quieta y redonda

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - o;
	to.y = 0.0;
	to = normalize(to);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to));
	float sc = length(MODEL_MATRIX[1].xyz);
	vec3 w = o + (side * VERTEX.x + vec3(0.0, 1.0, 0.0) * VERTEX.y) * sc;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;
	float t = TIME;
	float n = texture(noise_pack, vec2(p.y * 0.22, t * 0.035)).r - 0.5;
	float n2 = texture(noise_pack, vec2(p.y * 0.9 + 0.4, t * 0.11)).g - 0.5;
	float axis = (n * 0.34 + n2 * 0.10) * (1.0 - calm * 0.8) * (1.0 - p.y * p.y * 0.4);
	float x = p.x - axis;
	float h = clamp(1.0 - p.y * p.y / (0.92 * 0.92), 0.0, 1.0);
	float w = open * (mix(0.26, 0.46, calm) * pow(h, mix(1.5, 0.6, calm)) * (1.0 + n2 * 0.9 * (1.0 - calm * 0.6)));
	float d = abs(x) - w;
	float inside = smoothstep(0.015, -0.015, d) * step(0.001, w);
	vec3 rim = mix(left_color, right_color, smoothstep(-0.12, 0.12, x));
	float halo = exp(-max(d, 0.0) * mix(9.0, 12.0, calm)) * smoothstep(0.0, 0.25, h) * open;
	float line = exp(-abs(d) * 46.0) * smoothstep(0.0, 0.08, h) * open;
	// Dentro: el vacío, con estrellas que se alejan
	vec2 q = vec2(x, p.y) * (0.45 + 0.2 * w);
	float neb = texture(noise_pack, q * 0.55 + vec2(t * 0.012, -t * 0.02)).r;
	float neb2 = texture(noise_pack, q * 1.3 - vec2(t * 0.02, t * 0.03)).b;
	float star = smoothstep(0.86, 0.97, texture(noise_pack, q * 3.1 + vec2(0.0, t * 0.03)).g);
	vec3 deep = vec3(0.012, 0.012, 0.05) + mix(left_color, right_color, smoothstep(0.3, 0.7, neb2)) * pow(neb, 2.5) * 0.9 + star * 1.6;
	vec3 c = deep * inside + rim * (halo * 0.75 + line * 3.2);
	float a = max(inside * 0.97, clamp(halo * 0.75 + line, 0.0, 1.0));
	float frame = (1.0 - smoothstep(0.80, 1.0, abs(p.x))) * (1.0 - smoothstep(0.92, 1.0, abs(p.y)));
	ALBEDO = c;
	ALPHA = a * frame;
}
