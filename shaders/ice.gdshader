shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// Hielo de lago: superficie pulida con grietas a dos profundidades (paralaje), burbujas
// atrapadas y nieve arrastrada por el viento.

#include "common.gdshaderinc"

uniform vec4 shallow : source_color = vec4(0.6, 0.85, 0.94, 1.0);
uniform vec4 deep : source_color = vec4(0.2, 0.5, 0.7, 1.0);
uniform sampler2D ice_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * 0.055;
	vec3 vw = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	vec2 par = -vw.xz / max(vw.y, 0.25);
	vec4 a = texture(ice_tex, uv);
	vec4 b = texture(ice_tex, uv * 0.62 + par * 0.030 + 0.31);
	vec4 c2 = texture(ice_tex, uv * 0.41 + par * 0.075 + 0.77);
	float cracks = smoothstep(0.52, 0.86, a.b) + smoothstep(0.52, 0.86, b.b) * 0.50 + smoothstep(0.52, 0.86, c2.b) * 0.28;
	float cloud = texture(noise_pack, wpos.xz * 0.016 + par * 0.02).r;

	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float edge = max(VERTEX.z - v.z / v.w, 0.0);
	float shore = 1.0 - smoothstep(0.0, 2.2, edge);

	vec3 c = mix(deep.rgb * 0.75, shallow.rgb * 0.8, clamp(cloud * 0.9 + shore * 0.6 - 0.15, 0.0, 1.0));
	c = mix(c, vec3(0.62, 0.80, 0.90), clamp(cracks * 0.55, 0.0, 1.0));
	// Nieve que se mueve a ras de hielo y se acumula en la orilla
	float drift = texture(noise_pack, wpos.xz * vec2(0.022, 0.05) + wind_time * vec2(0.012, 0.004)).r;
	float snow = clamp(smoothstep(0.55, 0.75, drift) * 0.40 + smoothstep(0.62, 1.15, shore + drift * 0.45) * 0.85, 0.0, 1.0);
	c = mix(c, vec3(0.52, 0.66, 0.78), snow);
	c *= cloud_light(wpos.xz);
	ALBEDO = c;
	ROUGHNESS = mix(0.10, 0.85, clamp(snow + cracks * 0.25, 0.0, 1.0));
	SPECULAR = 0.6;
	vec3 wn = normalize(vec3((a.x - 0.5) * 0.5, 1.0, (a.y - 0.5) * 0.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	EMISSION = deep.rgb * (0.05 + night_glow * 0.16) * (1.0 - snow) + vec3(0.35, 0.85, 1.0) * smoothstep(0.55, 0.9, b.b) * night_glow * 0.25;
}
