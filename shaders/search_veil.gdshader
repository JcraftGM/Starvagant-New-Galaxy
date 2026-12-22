shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Velo de luz: la cúpula de un cierre uriano y el Motor de salto cuando no está del todo aquí.

uniform vec4 color : source_color = vec4(0.55, 0.6, 1.0, 1.0);
uniform float strength = 1.0;
uniform float lines = 5.0;       // rayas por metro
uniform float hit = 0.0;         // destello al tocarlo

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.4);
	float band = 0.5 + 0.5 * sin(v_local.y * lines * 6.2832 - TIME * 2.2);
	float sweep = pow(0.5 + 0.5 * sin(v_local.y * 1.3 - TIME * 1.1), 10.0);
	ALBEDO = color.rgb;
	ALPHA = clamp((rim * 0.75 + 0.05 + band * 0.07 + sweep * 0.22 + hit * 0.5) * strength, 0.0, 1.0);
}
