shader_type spatial;
render_mode unshaded;
// Estrella: superficie turbulenta emisiva (ALFA azul, OMEGA rosa).
uniform vec4 color : source_color = vec4(0.3, 0.5, 1.0, 1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
void fragment() {
	vec3 p = normalize(lpos);
	vec2 uv = vec2(atan(p.z, p.x) / 6.2831 + TIME * 0.01, asin(p.y) / 3.1416);
	float n = texture(noise_tex, uv * 3.0 + vec2(TIME * 0.005, 0.0)).r;
	float n2 = texture(noise_tex, uv * 9.0 - vec2(0.0, TIME * 0.01)).r;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 c = color.rgb * (0.6 + n * 0.8 + n2 * 0.3) + vec3(1.0) * fres * 0.6;
	ALBEDO = c;
	EMISSION = c * 4.0;
}
