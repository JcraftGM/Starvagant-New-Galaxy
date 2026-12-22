// Robots del Starvagant original: el color va en los vértices (sRGB) y, en las UV, la aspereza y
// el metal de cada pieza (los exporta tools/original/exportar_robots.ts).

#include "paint.gdshaderinc"

global uniform float night_glow;

instance uniform float destello = 0.0;   // 0-1: brillo al recibir un golpe o al pulsar
instance uniform vec4 destello_color : source_color = vec4(1.0);
instance uniform vec4 pintura : source_color = vec4(0.0);   // sustituye al naranja (solo RIKO)

vec3 a_lineal(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	ALBEDO = a_lineal(COLOR.rgb);
	if (pintura.a > 0.0) {
		ALBEDO = painted(ALBEDO, pintura);
	}
	ROUGHNESS = UV.x;
	METALLIC = UV.y * 0.75;
	// Un borde de luz muy suave: que el robot se despegue de la vegetación.
	float borde = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = ALBEDO * borde * (0.35 + night_glow * 0.25) + destello_color.rgb * destello;
}
