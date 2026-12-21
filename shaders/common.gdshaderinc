// Utilidades compartidas por los shaders del mundo: viento, sombras de nubes y recorte del dosel.

global uniform sampler2D noise_pack : filter_linear_mipmap, repeat_enable;
global uniform float wind_time;
global uniform float night_glow;
global uniform float cloud_amount;
global uniform vec3 player_view_pos;
global uniform vec3 player_world_pos;
global uniform float canopy_fade;

vec3 to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

// Nubes que pasan despacio por encima: 1 = sol, <1 = a la sombra de una nube.
float cloud_light(vec2 xz) {
	vec2 uv = xz * 0.0034 + wind_time * vec2(0.0019, 0.0011);
	float n = texture(noise_pack, uv).r * 0.72 + texture(noise_pack, uv * 2.9 + vec2(0.31, 0.17)).r * 0.28;
	return 1.0 - cloud_amount * (1.0 - smoothstep(0.40, 0.58, n));
}

// Ráfagas: onda de viento que recorre el mapa (0..1).
float wind_gust(vec2 xz) {
	return textureLod(noise_pack, xz * 0.011 - wind_time * vec2(0.034, 0.021), 0.0).r;
}

float bayer4(vec2 frag) {
	int x = int(frag.x) % 4;
	int y = int(frag.y) % 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[y * 4 + x] + 0.5) / 16.0;
}

// Corte isométrico: lo que está entre la cámara y el robot se tramea.
// 1) Cerca del robot en pantalla (cualquier altura).
// 2) En el primer plano, todo lo que esté muy por encima del robot (copas altas).
// Devuelve 1 si se ve entero y 0 si desaparece.
float canopy_visibility(vec3 v, float world_y) {
	vec3 pv = player_view_pos;
	if (-v.z >= -pv.z - 0.7) {
		return 1.0;
	}
	float d = length(v.xy / -v.z - pv.xy / -pv.z);
	float fade = smoothstep(canopy_fade * 0.55, canopy_fade, d);
	float above = world_y - player_world_pos.y;
	float closer = (-pv.z) - (-v.z);
	float band = max(1.0 - smoothstep(canopy_fade * 2.2, canopy_fade * 3.6, d), smoothstep(14.0, 24.0, closer));
	return min(fade, 1.0 - smoothstep(4.0, 7.0, above) * smoothstep(2.0, 8.0, closer) * band);
}

bool canopy_hidden(vec3 v, float world_y, vec2 frag) {
	float fade = canopy_visibility(v, world_y);
	return fade < 0.999 && fade < bayer4(frag) * 0.85 + 0.1;
}
