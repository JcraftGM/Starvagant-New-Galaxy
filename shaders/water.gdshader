shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;
// Agua (o lava / hielo) estilizada: color por profundidad, espuma en la orilla y ondas.

uniform vec4 shallow : source_color = vec4(0.15, 0.45, 0.42, 1.0);
uniform vec4 deep : source_color = vec4(0.03, 0.14, 0.18, 1.0);
uniform float emission_strength = 0.0;   // >0 en lava
uniform float roughness_v = 0.08;
uniform float wave = 1.0;
uniform float alpha_v = 0.82;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D DEPTH_TEXTURE : hint_depth_texture, filter_linear_mipmap;
global uniform float wind_time;
global uniform float night_glow;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.x * 0.35 + wind_time * 1.3) * 0.05 * wave + cos(wpos.z * 0.3 + wind_time) * 0.05 * wave;
}

void fragment() {
	float depth = texture(DEPTH_TEXTURE, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	view.xyz /= view.w;
	float wdepth = clamp((VERTEX.z - view.z) * 0.35, 0.0, 1.0);
	vec2 uv = wpos.xz * 0.05;
	float n = texture(noise_tex, uv + vec2(wind_time * 0.02, wind_time * 0.013)).r;
	float n2 = texture(noise_tex, uv * 2.3 - vec2(wind_time * 0.015, 0.0)).r;
	vec3 col = mix(shallow.rgb, deep.rgb, wdepth);
	float foam = 1.0 - smoothstep(0.0, 0.12, wdepth);
	col = mix(col, vec3(0.85, 0.95, 0.9), foam * 0.6 * (0.6 + 0.4 * n));
	ALBEDO = col;
	ROUGHNESS = roughness_v;
	METALLIC = 0.1;
	NORMAL_MAP = normalize(vec3(n - 0.5, n2 - 0.5, 1.0) * vec3(0.6, 0.6, 1.0)) * 0.5 + 0.5;
	ALPHA = mix(alpha_v, 1.0, wdepth);
	EMISSION = col * emission_strength * (0.6 + 0.6 * n);
	// Plancton luminoso de noche
	EMISSION += vec3(0.2, 0.9, 0.8) * smoothstep(0.75, 0.85, n * n2 * 2.0) * night_glow * 0.5 * (1.0 - step(0.01, emission_strength));
}
