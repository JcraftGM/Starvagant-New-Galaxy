shader_type spatial;
render_mode cull_disabled;
// Terreno: color por vértice (bioma) + detalle de ruido + oscuridad del dosel en el alfa.

uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
uniform float detail_scale = 0.11;
uniform float detail_strength = 0.42;
uniform vec3 liquid_glow_color = vec3(0.0);
uniform float liquid_level = -1.2;
global uniform float night_glow;
global uniform vec4 sun_tint;

varying vec3 wpos;
varying float dark;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dark = COLOR.a;
}

void fragment() {
	float n1 = texture(detail_noise, wpos.xz * detail_scale).r;
	float n2 = texture(detail_noise, wpos.xz * detail_scale * 0.17 + vec2(0.37, 0.71)).r;
	float n3 = texture(detail_noise, wpos.xz * detail_scale * 3.1 + vec2(0.13, 0.29)).r;
	vec3 c = COLOR.rgb * (1.0 - detail_strength * 0.5 + detail_strength * n1);
	c *= 0.82 + 0.36 * n2;
	// Manchas de tierra y musgo seco
	c = mix(c, c * vec3(1.15, 1.0, 0.7), smoothstep(0.55, 0.75, n2) * 0.5);
	c *= 0.92 + 0.16 * n3;
	// Bosque profundo: el dosel apenas deja pasar la luz
	c *= 1.0 - dark * 0.55;
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	// Brillo de la orilla de lava / líquidos luminosos
	float near_liq = 1.0 - smoothstep(liquid_level, liquid_level + 0.8, wpos.y);
	EMISSION = liquid_glow_color * near_liq * 1.5;
	// Musgo bioluminiscente en zonas oscuras durante la noche
	float specks = smoothstep(0.82, 0.9, n1) * dark;
	EMISSION += vec3(0.25, 1.0, 0.75) * specks * night_glow * 0.6;
}
