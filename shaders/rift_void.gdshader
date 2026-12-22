shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled, depth_draw_never;
// El vacío de la grieta: nebulosa de dos colores con estrellas y una luz que sube del fondo.

#include "common.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.012, 0.014, 0.045);
uniform vec3 cold : source_color = vec3(0.10, 0.28, 0.75);
uniform vec3 warm : source_color = vec3(0.70, 0.12, 0.45);
uniform vec3 below : source_color = vec3(0.35, 0.45, 1.0);
uniform float below_power = 0.5;

varying vec3 dir;

void vertex() {
	dir = normalize(VERTEX);
}

float cloud(vec3 d, float s, vec2 off) {
	vec3 b = pow(abs(d), vec3(3.0));
	b /= b.x + b.y + b.z;
	return texture(noise_pack, d.zy * s + off).r * b.x + texture(noise_pack, d.xz * s + off).r * b.y + texture(noise_pack, d.xy * s + off).r * b.z;
}

float stars(vec3 d, float s) {
	vec3 q = d * s;
	vec3 id = floor(q);
	vec3 f = fract(q) - 0.5;
	float h = fract(sin(dot(id, vec3(12.99, 78.23, 37.72))) * 43758.55);
	vec3 o = vec3(fract(h * 17.3), fract(h * 91.7), fract(h * 43.1)) - 0.5;
	float r = length(f - o * 0.7);
	return step(0.93, h) * smoothstep(0.10, 0.0, r) * (0.6 + 0.4 * sin(TIME * (1.0 + h * 3.0) + h * 40.0));
}

void fragment() {
	vec3 d = normalize(dir);
	float t = TIME * 0.004;
	float a = cloud(d, 0.55, vec2(t, -t * 0.6));
	float b = cloud(d, 1.35, vec2(-t * 1.4, t) + a * 0.25);
	float k = smoothstep(0.42, 0.78, a * 0.65 + b * 0.35);
	float side = smoothstep(-0.7, 0.7, d.x - d.z * 0.4 + (b - 0.5) * 1.2);
	vec3 c = deep + mix(cold, warm, side) * k * k * 0.55;
	float vein = 1.0 - abs(b * 2.0 - 1.0);
	c += mix(cold, warm, side) * pow(vein, 14.0) * 0.35 * smoothstep(0.35, 0.6, a);
	float down = clamp(-d.y, 0.0, 1.0);
	c += below * pow(down, 3.0) * below_power * (0.55 + 0.6 * a);
	c += vec3(0.8, 0.9, 1.0) * (stars(d, 38.0) + stars(d, 71.0) * 0.6) * (1.0 - 0.6 * k);
	ALBEDO = c;
}
