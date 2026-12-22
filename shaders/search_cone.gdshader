shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Rumbo del escáner sobre el suelo: un cono con los dos bordes marcados y ondas que se alejan.
// UV.x va de borde a borde (0..1) y UV.y son los metros desde donde se escaneó.

uniform vec4 color : source_color = vec4(1.0, 0.76, 0.36, 1.0);
uniform float strength = 1.0;
uniform float reach = 60.0;      // metros que se dibujan
uniform float width = 9.0;       // metros de ancho al final, para que el borde no engorde

void fragment() {
	float d = UV.y;
	float half_w = max(width * d / reach * 0.5, 0.05);
	float edge = (0.5 - abs(UV.x - 0.5)) * 2.0 * half_w;      // metros hasta el borde más cercano
	float line = 1.0 - smoothstep(0.10, 0.26, edge);
	float wave = pow(fract(d / 9.0 - TIME * 0.55), 6.0);
	float far = 1.0 - smoothstep(reach * 0.45, reach, d);
	float near = smoothstep(1.5, 4.0, d);
	ALBEDO = color.rgb;
	ALPHA = clamp((line * 0.75 + 0.10 + wave * 0.22) * far * near * strength, 0.0, 1.0);
}
