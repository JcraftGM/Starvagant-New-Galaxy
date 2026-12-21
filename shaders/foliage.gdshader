shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;
// Follaje: tarjetas con textura de hojas. Las normales vienen de Blender apuntando hacia
// fuera de la copa, así cada árbol se ilumina como un volumen suave. Color por vértice
// (× color de instancia), luz que atraviesa las hojas, viento y recorte del dosel.

#include "common.gdshaderinc"

uniform sampler2D leaf_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind = 0.25;
uniform float fade_canopy = 0.0;
uniform float cutoff = 0.42;
uniform float translucency = 0.55;
uniform float night_edge = 0.0;       // bordes que brillan de noche
uniform vec3 night_color : source_color = vec3(0.2, 1.0, 0.8);
uniform vec4 tint : source_color = vec4(1.0);

varying vec3 vnrm;
varying float world_y;
varying vec2 world_xz;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	float g = wind_gust(o.xz);
	float ph = o.x * 0.13 + o.z * 0.17;
	// Balanceo del tronco + temblor de cada ramillete
	float sway = (sin(wind_time * 1.5 + ph) * 0.35 + g * 1.1) * wind * h * h * 0.012;
	float flutter = sin(wind_time * 4.1 + wp.x * 2.1 + wp.y * 1.7) * 0.05 * (0.35 + g) * min(wind * 3.0, 1.0);
	VERTEX += (vec4(sway * 0.86, 0.0, sway * 0.5, 0.0) * MODEL_MATRIX).xyz / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.01);
	VERTEX += NORMAL * flutter;
	world_y = wp.y;
	world_xz = wp.xz;
	vnrm = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 leaf = texture(leaf_tex, UV);
	if (leaf.a < cutoff) {
		discard;
	}
	if (fade_canopy > 0.0 && !IN_SHADOW_PASS && canopy_hidden(VERTEX, world_y, FRAGCOORD.xy)) {
		discard;
	}
	vec3 c = COLOR.rgb * tint.rgb * (0.42 + 1.15 * leaf.r);
	c *= cloud_light(world_xz);
	ALBEDO = c;
	NORMAL = normalize(vnrm);
	ROUGHNESS = 1.0;
	BACKLIGHT = c * translucency;
	AO = 0.55 + 0.45 * smoothstep(0.25, 0.75, leaf.r);
	AO_LIGHT_AFFECT = 0.2;
	EMISSION = night_color * night_edge * night_glow * smoothstep(0.62, 0.85, leaf.r);
}
