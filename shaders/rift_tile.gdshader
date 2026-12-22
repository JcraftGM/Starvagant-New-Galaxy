shader_type spatial;
render_mode specular_schlick_ggx;
// Losa del camino que se apaga: `lit` la enciende (camino bueno) y `bad` la pone roja al ceder.

#include "common.gdshaderinc"

uniform vec3 accent : source_color = vec3(0.35, 0.6, 1.0);
uniform vec3 stone : source_color = vec3(0.36, 0.33, 0.50);
instance uniform float lit = 0.0;
instance uniform float bad = 0.0;

varying vec3 lpos;
varying float up;

void vertex() {
	lpos = VERTEX;
	up = NORMAL.y;
}

void fragment() {
	vec2 p = lpos.xz;
	float m = max(abs(p.x), abs(p.y));
	float n = texture(noise_pack, (MODEL_MATRIX * vec4(lpos, 1.0)).xz * 0.21).r;
	float groove = exp(-abs(m - 0.70) * 34.0);
	float dot_ = 1.0 - smoothstep(0.16, 0.20, length(p));
	vec3 c = stone * (0.6 + 0.7 * n);
	ALBEDO = c * (1.0 - 0.5 * groove);
	ROUGHNESS = 0.75;
	vec3 hot = mix(accent, vec3(1.0, 0.18, 0.08), bad);
	float top = step(0.5, up);
	EMISSION = hot * top * (groove * (0.18 + 2.2 * max(lit, bad)) + (0.55 + 0.4 * n) * max(lit, bad) * 0.9 + dot_ * max(lit, bad) * 1.5);
}
