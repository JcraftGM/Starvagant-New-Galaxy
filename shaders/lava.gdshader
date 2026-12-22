shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// Lava: costra oscura que se agrieta y fluye despacio sobre roca fundida.

#include "common.gdshaderinc"

uniform vec4 hot : source_color = vec4(1.0, 0.36, 0.06, 1.0);
uniform vec4 crust : source_color = vec4(0.10, 0.05, 0.05, 1.0);
uniform float strength = 1.7;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += (sin(wpos.x * 0.22 + wind_time * 0.5) + cos(wpos.z * 0.19 + wind_time * 0.4)) * 0.06;
}

// Avance en dos fases para que el dibujo fluya sin estirarse.
float plates(vec2 p, vec2 flow) {
	float a = fract(wind_time * 0.05);
	float b = fract(wind_time * 0.05 + 0.5);
	float na = texture(noise_pack, p + flow * a).b;
	float nb = texture(noise_pack, p + flow * b + 0.37).b;
	return mix(na, nb, abs(a * 2.0 - 1.0));
}

void fragment() {
	vec2 uv = wpos.xz;
	vec2 f = (texture(noise_pack, uv * 0.006).rg - 0.5) * 0.9;
	float warp = texture(noise_pack, uv * 0.035 + wind_time * 0.003).r;
	float big = plates(uv * 0.026 + warp * 0.12, f);
	float small = plates(uv * 0.085 + warp * 0.18, f);
	float open = smoothstep(0.44, 0.66, texture(noise_pack, uv * 0.012 - wind_time * 0.0022).r) * (0.35 + 0.65 * small);
	float heat = clamp(big * 0.95 + small * 0.30 + open * 0.42 - 0.14, 0.0, 1.35);

	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float edge = max(VERTEX.z - v.z / v.w, 0.0);
	heat = max(heat, 0.8 - 0.8 * smoothstep(0.0, 0.6, edge));

	float skin = 1.0 - smoothstep(0.12, 0.5, heat);
	float grain = texture(noise_pack, uv * 0.3).g;
	ALBEDO = crust.rgb * (0.5 + grain) * skin;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3((grain - 0.5) * 0.6, 1.0, (small - 0.3) * 0.5)), 0.0)).xyz);
	vec3 col = mix(hot.rgb * vec3(0.55, 0.16, 0.10), hot.rgb, smoothstep(0.12, 0.6, heat));
	col = mix(col, vec3(1.0, 0.62, 0.16), smoothstep(0.75, 1.3, heat));
	EMISSION = col * smoothstep(0.08, 0.55, heat) * strength * (0.85 + 0.15 * sin(wind_time * 0.7 + warp * 12.0)) * (0.75 + 0.35 * night_glow);
}
