shader_type spatial;
render_mode depth_draw_opaque, cull_disabled, specular_schlick_ggx;
// Material común de máquinas, edificios, criaturas y plantas sencillas: color por vértice
// (× color de instancia), viento, recorte cuando tapa al jugador y emisión para "Glow".

#include "common.gdshaderinc"
#include "paint.gdshaderinc"

uniform float wind = 0.0;          // 0 = rígido
uniform float emissive = 0.0;      // 0 = no emite
uniform float metallic_v = 0.0;
uniform float roughness_v = 0.85;
uniform vec4 tint : source_color = vec4(1.0);
uniform float fade_canopy = 0.0;   // 1 = se desvanece si tapa al jugador o le hace de techo; 0.5 = solo si lo tapa
uniform float glow_night_boost = 1.0;
uniform vec4 paint : source_color = vec4(0.0);   // color que sustituye al naranja (0 de opacidad: ninguno)
uniform float soft_up = 0.0;       // 1 = hoja/pétalo: se ilumina como el suelo, sin caras negras

varying float world_y;
varying vec2 world_xz;

void vertex() {
	if (wind > 0.0) {
		vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float h = max(VERTEX.y, 0.0);
		float ph = o.x * 0.13 + o.z * 0.17;
		float sway = sin(wind_time * 1.7 + ph) * 0.35 + sin(wind_time * 3.1 + ph * 2.3) * 0.2 + wind_gust(o.xz) * 1.2;
		vec3 d = vec3(sway * wind * h * h * 0.02, 0.0, sway * wind * h * h * 0.012);
		VERTEX += (vec4(d, 0.0) * MODEL_MATRIX).xyz / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.01);
	}
	if (soft_up > 0.0) {
		NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.75 * soft_up));
	}
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_y = wp.y;
	world_xz = wp.xz;
}

void fragment() {
	if (fade_canopy > 0.0 && !IN_SHADOW_PASS) {
		// Con 0.5 (edificios) no cuenta la altura: solo se recorta lo que tapa al robot
		float cut_y = fade_canopy > 0.75 ? world_y : player_world_pos.y;
		// El corte no debe enseñar el interior oscuro del relleno de las copas
		if (canopy_hidden(VERTEX, cut_y, FRAGCOORD.xy) || (wind > 0.0 && !FRONT_FACING)) {
			discard;
		}
	}
	vec3 c = COLOR.rgb * tint.rgb;
	if (paint.a > 0.0 && emissive == 0.0) {
		c = painted(c, paint);
	}
	if (soft_up > 0.0 && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = c * (emissive > 0.0 ? 1.0 : cloud_light(world_xz));
	METALLIC = metallic_v;
	ROUGHNESS = roughness_v;
	BACKLIGHT = c * 0.35 * soft_up;
	if (emissive > 0.0) {
		EMISSION = c * emissive * (1.0 + night_glow * glow_night_boost);
	}
}
