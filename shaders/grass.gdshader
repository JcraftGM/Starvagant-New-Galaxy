shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;
// Hierba: un mismo parche de 8×8 m repetido por todo el chunk. La altura del suelo, su
// color y la densidad salen de dos texturas pequeñas por chunk, así que la CPU no coloca
// ninguna mata. Se dobla con las ráfagas y se aparta al paso del robot.

#include "common.gdshaderinc"

uniform sampler2D height_tex : filter_linear, repeat_disable;             // 67×67, borde de 1 m
uniform sampler2D ctrl_tex : source_color, filter_linear, repeat_disable; // rgb suelo, a densidad
uniform vec2 chunk_origin;
uniform float water_level = -1000.0;
uniform vec3 tip_color : source_color = vec3(0.6, 0.8, 0.3);
uniform float tip_mix = 0.35;
uniform float tip_gain = 1.9;
uniform float height_mul = 1.0;
uniform float sway = 1.0;
uniform float night_tip = 0.0;      // puntas que brillan de noche

varying vec3 vcol;
varying vec3 vnrm;
varying float vtip;

float ground_h(vec2 l) {
	return textureLod(height_tex, (l + 1.5) / 67.0, 0.0).r;
}

void vertex() {
	// CUSTOM0: base de la brizna (x, z), azar, altura relativa (0 raíz, 1 punta)
	vec3 b = (MODEL_MATRIX * vec4(CUSTOM0.x, 0.0, CUSTOM0.y, 1.0)).xyz;
	vec2 l = b.xz - chunk_origin;
	vec4 ctrl = textureLod(ctrl_tex, (l + 0.5) / 65.0, 0.0);
	float h = ground_h(l);
	vec3 gn = normalize(vec3(ground_h(l - vec2(1.0, 0.0)) - ground_h(l + vec2(1.0, 0.0)), 2.0, ground_h(l - vec2(0.0, 1.0)) - ground_h(l + vec2(0.0, 1.0))));
	float patchy = textureLod(noise_pack, b.xz * 0.031, 0.0).r;
	float dens = ctrl.a * smoothstep(0.18, 0.52, patchy + ctrl.a * 0.35);
	dens *= smoothstep(0.70, 0.84, gn.y) * smoothstep(0.10, 0.55, h - water_level);
	float grow = smoothstep(CUSTOM0.z - 0.12, CUSTOM0.z + 0.12, dens * 1.12);
	float t = CUSTOM0.w;
	vec3 off = VERTEX - b;          // la malla ya viene en mundo: desplazamiento respecto a la raíz
	off *= grow * height_mul * (0.62 + 0.75 * patchy);
	// Viento
	float g = wind_gust(b.xz);
	float ph = b.x * 0.9 + b.z * 1.3;
	float bend = (0.10 + g * 0.75 + sin(wind_time * 2.6 + ph) * 0.09) * sway * t * t * off.y;
	off.x += bend * 0.86;
	off.z += bend * 0.52;
	off.y -= bend * bend * 0.6;
	// El robot aparta la hierba
	vec2 away = b.xz - player_world_pos.xz;
	float pd = length(away);
	float push = (1.0 - smoothstep(0.35, 1.5, pd)) * step(abs(h - player_world_pos.y), 2.5);
	off.xz += away / max(pd, 0.05) * push * t * 0.55;
	off.y *= 1.0 - push * 0.65;

	VERTEX = vec3(b.x, h - 0.04, b.z) + off;
	if (grow < 0.02) {
		VERTEX = vec3(b.x, h - 5.0, b.z);
	}
	vec3 base = ctrl.rgb * (0.86 + 0.3 * patchy);
	vec3 tip = mix(base * tip_gain, tip_color, tip_mix) * (0.82 + 0.36 * fract(CUSTOM0.z * 17.0)) * (0.92 + g * 0.35);
	vcol = mix(base * 0.62, tip, t * t * 0.35 + t * 0.65);
	vtip = t;
	NORMAL = normalize(mix(gn, NORMAL, 0.16) + vec3(0.0, 0.35, 0.0));
	vnrm = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ALBEDO = vcol * cloud_light(wp.xz);
	NORMAL = normalize(vnrm);
	ROUGHNESS = 1.0;
	BACKLIGHT = vcol * 0.35 * vtip;
	AO = 0.45 + 0.55 * vtip;
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = tip_color * night_tip * night_glow * vtip * vtip * vtip;
}
