shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;
// Agua: refracción del fondo, absorción por profundidad, dos capas de ondas, espuma que
// respira en la orilla, brillo de los soles y plancton luminoso de noche.

#include "common.gdshaderinc"

uniform vec4 shallow : source_color = vec4(0.15, 0.45, 0.42, 1.0);
uniform vec4 deep : source_color = vec4(0.03, 0.14, 0.18, 1.0);
uniform vec3 foam_color : source_color = vec3(0.9, 0.97, 0.95);
uniform vec3 plankton : source_color = vec3(0.15, 0.95, 0.8);
uniform float plankton_day = 0.0;        // remolinos luminosos también de día (UMBRA)
uniform float clarity = 2.6;             // metros hasta perder el fondo
uniform float wave = 1.0;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += (sin(wpos.x * 0.35 + wind_time * 1.3) + cos(wpos.z * 0.3 + wind_time)) * 0.035 * wave;
}

float view_z(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.z / v.w;
}

void fragment() {
	vec2 uv = wpos.xz;
	vec3 n1 = texture(normal_tex, uv * 0.075 + wind_time * vec2(0.018, 0.011)).xyz - 0.5;
	vec3 n2 = texture(normal_tex, uv.yx * 0.19 - wind_time * vec2(0.021, 0.027)).xyz - 0.5;
	vec2 rip = (n1.xy + n2.yx * 0.7) * wave;
	vec3 wn = normalize(vec3(rip.x * 0.38, 1.0, rip.y * 0.38));

	float z0 = view_z(SCREEN_UV, INV_PROJECTION_MATRIX);
	float thick0 = max(VERTEX.z - z0, 0.0);
	vec2 off = rip * 0.022 * clamp(thick0, 0.0, 1.0);
	float z1 = view_z(SCREEN_UV + off, INV_PROJECTION_MATRIX);
	if (z1 > VERTEX.z) {      // lo refractado está delante del agua: sin desvío
		z1 = z0;
		off = vec2(0.0);
	}
	float down = abs((INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y);
	float depth = max(VERTEX.z - z1, 0.0) * down;       // profundidad vertical aproximada
	float edge = thick0 * down;

	vec3 bed = texture(screen_tex, SCREEN_UV + off).rgb;
	float k = 1.0 - exp(-depth / clarity * 2.2);
	vec3 body = mix(shallow.rgb, deep.rgb, smoothstep(0.0, 1.0, k));
	float cl = cloud_light(uv);

	// Espuma: anillos que avanzan hacia la orilla, rotos con ruido
	float fn = texture(noise_pack, uv * 0.16 + rip * 0.08 + wind_time * 0.008).g;
	float cells = texture(noise_pack, uv * 0.11 - wind_time * 0.01).b;
	float ring = sin(edge * 9.0 - wind_time * 1.6 + fn * 5.0) * 0.5 + 0.5;
	float foam = (1.0 - smoothstep(0.0, 0.05 + 0.05 * fn, edge)) * 0.65 + (1.0 - smoothstep(0.05, 0.42, edge)) * smoothstep(0.66, 0.95, ring * (0.45 + fn)) * 0.7;
	foam += smoothstep(0.62, 0.8, fn * (0.6 + 0.5 * cells)) * 0.12 * k;
	foam = clamp(foam, 0.0, 1.0) * (1.0 - night_glow * 0.65);

	// El fondo se ve por EMISSION (ya está iluminado); el cuerpo de agua recibe luz normal
	ALBEDO = mix(body * k, foam_color * 0.75, foam * 0.75) * cl;
	EMISSION = bed * mix(vec3(1.0), body * 1.6 + 0.25, clamp(k * 1.4, 0.0, 1.0)) * (1.0 - k) * (1.0 - foam * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = mix(0.16, 0.7, foam);
	SPECULAR = 0.5;
	METALLIC = 0.0;
	// Plancton
	float sw = texture(noise_pack, uv * 0.045 + rip * 0.05 + wind_time * 0.006).a * texture(noise_pack, uv * 0.13 - wind_time * 0.01).g;
	EMISSION += plankton * smoothstep(0.34, 0.68, sw) * (night_glow * 0.75 + plankton_day) * (0.35 + 0.65 * k);
	ALPHA = 1.0;
}
