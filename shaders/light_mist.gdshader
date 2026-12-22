shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// La niebla que hay bajo una sala: dos capas que se cruzan despacio, con vetas del color del
// planeta, más clara en el centro y casi negra lejos.

#include "common.gdshaderinc"

uniform vec3 glow : source_color = vec3(0.25, 0.56, 0.47);
uniform vec3 deep : source_color = vec3(0.05, 0.16, 0.17);
uniform vec3 accent : source_color = vec3(1.0, 0.54, 0.82);

varying vec2 lp;

void vertex() {
	lp = VERTEX.xz;
}

void fragment() {
	float a = texture(noise_pack, lp * 0.0085 + TIME * vec2(0.0036, 0.0021)).r;
	float b = texture(noise_pack, lp * 0.021 - TIME * vec2(0.0052, -0.0034) + a * 0.16).r;
	float k = smoothstep(0.32, 0.74, a * 0.58 + b * 0.42);
	vec3 c = mix(deep, glow, k);
	float vein = pow(1.0 - abs(b * 2.0 - 1.0), 9.0);
	c += accent * vein * 0.30 * smoothstep(0.35, 0.65, a);
	float r = length(lp) / 62.0;
	ALBEDO = c * mix(1.12, 0.22, smoothstep(0.18, 1.0, r));
}
