shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
// Llama de la tobera de los robots flotantes.

vec3 a_lineal(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	ALBEDO = a_lineal(COLOR.rgb) * 1.4;
	ALPHA = smoothstep(0.0, 1.0, UV.y) * 0.75;
}
