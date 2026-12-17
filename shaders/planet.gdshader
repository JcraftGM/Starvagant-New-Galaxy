shader_type spatial;
// Planeta visto desde el espacio: ruido de color + atmósfera de borde.
uniform vec4 col_a : source_color = vec4(0.2, 0.5, 0.25, 1.0);
uniform vec4 col_b : source_color = vec4(0.1, 0.3, 0.2, 1.0);
uniform vec4 col_sea : source_color = vec4(0.05, 0.25, 0.3, 1.0);
uniform vec4 atmo : source_color = vec4(0.5, 1.0, 0.7, 1.0);
uniform float sea_level = 0.45;
uniform float emission_sea = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float spin = 0.02;
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
void fragment() {
	vec3 p = normalize(lpos);
	float lon = atan(p.z, p.x) / 6.2831 + TIME * spin;
	float lat = asin(p.y) / 3.1416 + 0.5;
	vec2 uv = vec2(lon, lat);
	float n = texture(noise_tex, uv * vec2(2.0, 1.0)).r * 0.65 + texture(noise_tex, uv * vec2(6.0, 3.0)).r * 0.35;
	vec3 land = mix(col_b.rgb, col_a.rgb, smoothstep(sea_level, sea_level + 0.25, n));
	vec3 c = n < sea_level ? col_sea.rgb : land;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = c;
	ROUGHNESS = 0.8;
	EMISSION = atmo.rgb * fres * 1.5 + (n < sea_level ? col_sea.rgb * emission_sea : vec3(0.0));
}
