// Pinturas: cambia el naranja de fábrica (y el rojo del Vagabundo) por otro color y conserva sus
// sombras. Los colores llegan en lineal.

vec3 painted(vec3 c, vec4 color) {
	float r = max(c.r, 0.0001);
	float accent = (1.0 - smoothstep(0.26, 0.31, c.g / r)) * (1.0 - smoothstep(0.075, 0.1, c.b / r));
	return mix(c, color.rgb * min(r / 0.75, 1.25), accent * color.a);
}
