shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_schlick_ggx, shadows_disabled;
// Capa que cubre una máquina por encima de su material: ceniza que se posa en lo que mira al
// cielo, escarcha que la envuelve entera o el resplandor de un rayo. La pone SkyFront.coat().

#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(0.4);
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float wrap : hint_range(0.0, 1.0) = 0.0;      // 0 = solo por arriba, 1 = por todas partes
uniform float shine : hint_range(0.0, 1.0) = 0.0;     // 0 = polvo, 1 = hielo o luz

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	VERTEX += NORMAL * (0.015 + 0.035 * wrap) * amount;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float n = texture(noise_pack, wpos.xz * 0.23 + wpos.y * 0.17).g * 0.6 + texture(noise_pack, wpos.zx * 0.9 - wpos.y * 0.6).r * 0.4;
	float up = mix(smoothstep(0.0, 0.7, wnrm.y), 0.62 + 0.38 * wnrm.y, wrap);
	float k = smoothstep(1.02 - amount, 1.30 - amount, up * 0.72 + n * 0.5) * step(0.001, amount);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = color * (0.72 + 0.5 * n) * cloud_light(wpos.xz);
	ROUGHNESS = mix(1.0, 0.18, shine);
	SPECULAR = mix(0.1, 0.6, shine);
	EMISSION = color * shine * (0.10 + 0.55 * rim) * k;
	ALPHA = k * mix(0.96, 0.62 + 0.3 * rim, shine);
}
