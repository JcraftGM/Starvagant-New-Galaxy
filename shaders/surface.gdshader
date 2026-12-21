shader_type spatial;
render_mode specular_schlick_ggx;
// Roca y corteza: color por vértice × textura proyectada por los tres ejes, con una capa
// encima (musgo, nieve, ceniza) en las caras que miran al cielo.

#include "common.gdshaderinc"

uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_scale = 0.4;
uniform float bump = 1.0;
uniform float roughness_v = 0.9;
uniform float metallic_v = 0.0;
uniform float specular_v = 0.35;
uniform float wind = 0.0;
uniform float fade_canopy = 0.0;
uniform float cover = 0.0;                                     // 0 = sin capa, 1 = mucha
uniform vec3 cover_color : source_color = vec3(0.25, 0.42, 0.14);
uniform float contact = 1.0;                                   // sombra de contacto en la base
uniform vec4 tint : source_color = vec4(1.0);

varying vec3 lpos;
varying vec3 lnrm;
varying vec3 wnrm;
varying float world_y;
varying vec2 world_xz;

void vertex() {
	if (wind > 0.0) {
		vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float h = max(VERTEX.y, 0.0);
		float sway = (sin(wind_time * 1.5 + o.x * 0.13 + o.z * 0.17) * 0.35 + wind_gust(o.xz) * 1.1) * wind * h * h * 0.012;
		VERTEX += (vec4(sway * 0.86, 0.0, sway * 0.5, 0.0) * MODEL_MATRIX).xyz / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.01);
	}
	lpos = VERTEX;
	lnrm = NORMAL;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_y = wp.y;
	world_xz = wp.xz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	if (fade_canopy > 0.0 && !IN_SHADOW_PASS && canopy_hidden(VERTEX, world_y, FRAGCOORD.xy)) {
		discard;
	}
	vec3 bl = pow(abs(lnrm), vec3(4.0));
	bl /= (bl.x + bl.y + bl.z);
	vec4 tx = texture(detail_tex, lpos.zy * tex_scale);
	vec4 ty = texture(detail_tex, lpos.xz * tex_scale);
	vec4 tz = texture(detail_tex, lpos.xy * tex_scale);
	vec4 t = tx * bl.x + ty * bl.y + tz * bl.z;
	vec3 dn = vec3(0.0, tx.y - 0.5, tx.x - 0.5) * bl.x + vec3(ty.x - 0.5, 0.0, ty.y - 0.5) * bl.y + vec3(tz.x - 0.5, tz.y - 0.5, 0.0) * bl.z;
	vec3 c = COLOR.rgb * tint.rgb * (0.34 + 1.32 * t.b);
	vec3 wn = normalize(wnrm + dn * 2.0 * bump);
	float k = 0.0;
	if (cover > 0.0) {
		float nz = texture(noise_pack, world_xz * 0.21).g;
		k = smoothstep(1.02 - cover * 0.55, 1.20 - cover * 0.55, wn.y + nz * 0.35 + (t.a - 0.5) * 0.25);
		c = mix(c, cover_color * (0.62 + 0.76 * nz), k);
		wn = normalize(mix(wn, wnrm, k * 0.6));
	}
	// La base se oscurece para que el objeto pose en el suelo
	c *= mix(1.0, smoothstep(-0.35, 0.75, lpos.y) * 0.6 + 0.4, contact);
	c *= cloud_light(world_xz);
	ALBEDO = c;
	ROUGHNESS = mix(roughness_v, 0.95, k);
	METALLIC = metallic_v * (1.0 - k);
	SPECULAR = specular_v;
	AO = clamp(0.5 + t.a * 0.8, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
