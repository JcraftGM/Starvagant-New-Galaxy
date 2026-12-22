shader_type spatial;
render_mode specular_schlick_ggx;
// Suelo de una sala de la grieta: losas urianas con círculos grabados que laten hacia fuera y un
// filo de luz en el borde. UV son metros desde el centro de la sala; COLOR.r vale 0 en el filo.

#include "common.gdshaderinc"

uniform vec3 accent : source_color = vec3(0.35, 0.6, 1.0);
uniform vec3 stone : source_color = vec3(0.36, 0.33, 0.50);
uniform float glow = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float stroke(float d, float w) {
	float aa = fwidth(d) + 0.001;
	return 1.0 - smoothstep(w - aa, w + aa, abs(d));
}

void fragment() {
	vec2 p = UV;
	float row = floor(p.y / 1.5);
	vec2 q = vec2(p.x / 2.1 + mod(row, 2.0) * 0.5, p.y / 1.5);
	vec2 cell = floor(q);
	vec2 f = fract(q);
	vec2 e = min(f, 1.0 - f) * vec2(2.1, 1.5);
	float joint = smoothstep(0.015, 0.075, min(e.x, e.y));
	float h = hash(cell);
	vec4 n = texture(noise_pack, p * 0.09);
	vec4 n2 = texture(noise_pack, p * 0.47 + 0.3);
	vec3 c = stone * (0.66 + 0.42 * h) * (0.62 + 0.72 * n.r) * (0.80 + 0.40 * n2.g);
	c *= mix(0.30, 1.0, joint);

	// Grabados: tres anillos con marcas, gastados a trozos
	float r = length(p);
	float a = atan(p.y, p.x);
	float worn = smoothstep(0.30, 0.52, texture(noise_pack, p * 0.05 + 0.61).r);
	float g = stroke(r - 3.2, 0.05) + stroke(r - 3.55, 0.022) + stroke(r - 6.6, 0.035);
	float tick = stroke(fract(a / 6.28318 * 24.0) - 0.5, 0.09) * step(3.62, r) * step(r, 3.95 + 0.4 * step(0.5, hash(vec2(floor(a / 6.28318 * 24.0), 3.0))));
	g = clamp(g + tick, 0.0, 1.0) * worn;
	float wave = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(r * 0.9 - TIME * 1.3), 4.0);

	float edge = COLOR.r;
	float rim = smoothstep(0.10, 0.30, edge) * (1.0 - smoothstep(0.42, 0.75, edge));
	c = mix(c, stone * 1.25, (1.0 - smoothstep(0.75, 0.95, edge)) * 0.7);

	ALBEDO = c;
	ROUGHNESS = 0.78 - 0.25 * n.b;
	SPECULAR = 0.35;
	EMISSION = accent * (g * wave * 1.5 + rim * (0.7 + 0.25 * sin(TIME * 1.7 + p.x * 0.6 + p.y * 0.4))) * glow;
	vec3 bump = normalize(vec3((n2.r - 0.5) * 0.5, 1.0, (n2.b - 0.5) * 0.5));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(bump, 0.0)).xyz);
	AO = mix(0.55, 1.0, joint);
	AO_LIGHT_AFFECT = 0.3;
}
