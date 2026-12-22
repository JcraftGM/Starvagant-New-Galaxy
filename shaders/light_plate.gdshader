shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Suelo de luz de una sala: el puente azul, que se tiende desde su lámpara en escamas, y el
// contorno a trazos de lo que podría haber ahí, del color de la luz que lo trae. `on` va de 0
// (solo el contorno) a 1 (firme). Todo se mide en metros desde el centro de la placa.

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(0.43, 0.69, 1.0);
uniform float on = 0.0;
uniform float hint = 1.0;            // fuerza del contorno mientras no hay nada
uniform vec2 half_size = vec2(1.0);
uniform vec2 from = vec2(0.0);       // de dónde llega la luz
uniform float far = 8.0;             // y hasta dónde tiene que llegar

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

float hexd(vec2 p) {
	p = abs(p);
	return max(dot(p, vec2(0.5, 0.8660254)), p.x);
}

void fragment() {
	vec2 p = lp.xz;
	vec2 q = half_size - abs(p);
	float edge = min(q.x, q.y);
	float away = distance(p, from);
	float n = texture(noise_pack, p * 0.13).r;
	float front = on * 1.25 - away / far - (n - 0.4) * 0.2;
	float lit = smoothstep(0.0, 0.06, front);
	float burn = exp(-abs(front) * 24.0) * step(0.004, on) * step(on, 0.995);
	// Escamas hexagonales de medio metro
	const vec2 s = vec2(0.56, 0.9699);
	vec2 a = mod(p, s) - s * 0.5;
	vec2 b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	float h = fract(sin(dot(p - g, vec2(12.99, 78.23))) * 43758.55);
	float cell = hexd(g) / 0.28;
	float seam = smoothstep(0.78, 0.96, cell);
	float flow = 0.5 + 0.5 * sin(away * 2.4 - TIME * 3.0 + h * 2.5);
	float rail = 1.0 - smoothstep(0.02, 0.13, edge);
	float inner = 1.0 - smoothstep(0.0, 0.7, edge);
	float top = step(0.5, ln.y);
	// Contorno de lo que falta
	float along = q.x < q.y ? p.y : p.x;
	float dash = smoothstep(0.40, 0.46, abs(fract(along * 0.9 - TIME * 0.18) - 0.5) + 0.18);
	float ghost = (1.0 - lit) * hint * (dash * (1.0 - smoothstep(0.07, 0.11, edge)) * 0.75 + inner * 0.07) * top;
	float body = lit * mix(0.95, 0.46 + 0.20 * flow + 0.34 * seam + 0.5 * rail, top);
	vec3 c = color * mix(0.65 + 0.35 * smoothstep(-0.2, 0.0, lp.y), 0.55 + 0.55 * flow * (1.0 - seam) + 1.1 * seam * (0.35 + flow) + 1.5 * rail + 0.3 * inner, top);
	ALBEDO = mix(c, vec3(1.0), clamp(rail * 0.35 + burn * 0.7, 0.0, 0.85) * top) + color * burn * 2.0;
	ALPHA = clamp(body + ghost + burn, 0.0, 1.0);
}
