shader_type spatial;
render_mode unshaded, cull_back;
// Luces de los robots del original (visor, antenas, pecho): en las UV, cuánto brillan y si laten.

global uniform float night_glow;

vec3 a_lineal(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	float pulso = 0.5 + 0.5 * sin(TIME * 3.2);
	float late = mix(1.0, 0.4 + pulso * 0.8, UV.y);
	ALBEDO = a_lineal(COLOR.rgb) * UV.x * late * (1.0 + night_glow * 0.5);
}
