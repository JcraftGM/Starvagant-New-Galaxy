shader_type spatial;
render_mode depth_draw_opaque, cull_disabled;
// Material común de los modelos low-poly: color por vértice (× color de instancia),
// viento, desvanecido del dosel cuando tapa al jugador y emisión para las partes "Glow".

uniform float wind = 0.0;          // 0 = rígido
uniform float emissive = 0.0;      // 0 = no emite
uniform float metallic_v = 0.0;
uniform float roughness_v = 0.85;
uniform vec4 tint : source_color = vec4(1.0);
uniform float fade_canopy = 0.0;   // 1 = se desvanece si tapa al jugador o le hace de techo; 0.5 = solo si lo tapa
uniform float glow_night_boost = 1.5;

global uniform float wind_time;
global uniform vec3 player_view_pos;
global uniform vec3 player_world_pos;
global uniform float canopy_fade;
global uniform float night_glow;

void vertex() {
	if (wind > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float h = max(VERTEX.y, 0.0);
		float ph = wp.x * 0.13 + wp.z * 0.17;
		float sway = sin(wind_time * 1.7 + ph) * 0.6 + sin(wind_time * 3.1 + ph * 2.3) * 0.25;
		VERTEX.x += sway * wind * h * h * 0.02;
		VERTEX.z += cos(wind_time * 1.3 + ph) * wind * h * h * 0.012;
	}
}

void fragment() {
	if (fade_canopy > 0.0 && !IN_SHADOW_PASS) {
		// Corte isométrico: lo que está entre la cámara y el robot se tramea.
		// 1) Cerca del robot en pantalla (cualquier altura).
		// 2) En el primer plano, todo lo que esté muy por encima del robot (copas altas; los edificios no).
		vec3 pv = player_view_pos;
		float fade = 1.0;
		if (-VERTEX.z < -pv.z - 1.5) {
			vec2 a = VERTEX.xy / -VERTEX.z;
			vec2 b = pv.xy / -pv.z;
			float d = length(a - b);
			fade = smoothstep(canopy_fade * 0.55, canopy_fade, d);
			vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
			float above = wp.y - player_world_pos.y;
			float closer = (-pv.z) - (-VERTEX.z);
			float band = max(1.0 - smoothstep(canopy_fade * 2.2, canopy_fade * 3.6, d), smoothstep(14.0, 24.0, closer));
			fade = min(fade, 1.0 - smoothstep(4.0, 7.0, above) * smoothstep(2.0, 8.0, closer) * band * step(0.75, fade_canopy));
		}
		if (fade < 0.999) {
			int x = int(FRAGCOORD.x) % 4;
			int y = int(FRAGCOORD.y) % 4;
			float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
			if (fade < (m[y * 4 + x] + 0.5) / 16.0 * 0.85 + 0.1) {
				discard;
			}
		}
	}
	vec3 c = COLOR.rgb * tint.rgb;
	ALBEDO = c;
	METALLIC = metallic_v;
	ROUGHNESS = roughness_v;
	if (emissive > 0.0) {
		EMISSION = c * emissive * (1.0 + night_glow * glow_night_boost);
	}
}
