shader_type spatial;
render_mode specular_schlick_ggx;
// Cristal: facetas pulidas con el interior encendido, borde claro y vetas profundas.

#include "common.gdshaderinc"

uniform float emissive = 0.55;
uniform float night_boost = 0.9;
uniform float height_scale = 0.45;
uniform float fade_canopy = 0.0;
uniform vec4 tint : source_color = vec4(1.0);

varying vec3 lpos;
varying float world_y;

void vertex() {
	lpos = VERTEX;
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (fade_canopy > 0.0 && !IN_SHADOW_PASS && canopy_hidden(VERTEX, world_y, FRAGCOORD.xy)) {
		discard;
	}
	vec3 c = COLOR.rgb * tint.rgb;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	// Vetas con paralaje: se mueven un poco con la vista y parecen estar dentro
	vec2 q = lpos.xy * 0.33 + lpos.zz * 0.21 - VIEW.xy * 0.10;
	float vein = texture(noise_pack, q).b;
	float cloud = texture(noise_pack, q * 0.7 + 0.3).r;
	float up = clamp(lpos.y * height_scale, 0.0, 1.0);
	float beat = 0.88 + 0.12 * sin(wind_time * 1.6 + lpos.y * 2.0);
	ALBEDO = mix(c * 0.45, c, up) * (0.7 + 0.5 * cloud);
	ROUGHNESS = 0.22;
	METALLIC = 0.0;
	SPECULAR = 0.45;
	vec3 inner = c * (0.22 + 0.95 * up * up + vein * 0.6) + mix(c, vec3(1.0), 0.18) * fres * 0.55;
	EMISSION = inner * emissive * beat * (1.0 + night_glow * night_boost);
}
