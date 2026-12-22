shader_type sky;
// Cielo con dos estrellas (ALFA azul y OMEGA rosa, como luces 0 y 1), estrellas de fondo
// y nebulosas azul/rosa. Los colores del gradiente los ajusta el ciclo del día.

uniform vec3 top_color : source_color = vec3(0.1, 0.25, 0.3);
uniform vec3 horizon_color : source_color = vec3(0.4, 0.7, 0.55);
uniform vec3 ground_color : source_color = vec3(0.1, 0.18, 0.12);
uniform float star_amount = 0.0;
uniform float nebula_amount = 0.3;
uniform sampler2D nebula_noise : filter_linear_mipmap, repeat_enable;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

vec3 sun_disc(vec3 dir, vec3 ldir, vec3 lcol, float size, bool enabled) {
	if (!enabled) return vec3(0.0);
	float d = dot(dir, ldir);
	float disc = smoothstep(cos(size * 1.6), cos(size), d);
	float halo = pow(max(d, 0.0), 32.0) * 0.6 + pow(max(d, 0.0), 6.0) * 0.18;
	return lcol * (disc * 12.0 + halo);
}

void sky() {
	vec3 dir = EYEDIR;
	float y = dir.y;
	vec3 col = mix(horizon_color, top_color, smoothstep(0.0, 0.6, y));
	col = mix(col, ground_color, smoothstep(0.0, -0.2, y));
	// Nebulosas azul y rosa
	vec2 uv = dir.xz / (abs(dir.y) + 0.35);
	float n1 = texture(nebula_noise, uv * 0.18 + vec2(0.1, TIME * 0.002)).r;
	float n2 = texture(nebula_noise, uv * 0.25 + vec2(0.6, 0.3)).r;
	vec3 neb = vec3(0.25, 0.45, 1.0) * smoothstep(0.55, 0.85, n1) + vec3(1.0, 0.35, 0.8) * smoothstep(0.6, 0.9, n2);
	col += neb * nebula_amount * smoothstep(-0.05, 0.3, y);
	// Estrellas
	vec3 sp = floor(dir * 300.0);
	float st = step(0.997, hash(sp));
	col += vec3(st) * star_amount * smoothstep(0.0, 0.2, y);
	// Soles
	col += sun_disc(dir, LIGHT0_DIRECTION, LIGHT0_COLOR, 0.035, LIGHT0_ENABLED);
	col += sun_disc(dir, LIGHT1_DIRECTION, LIGHT1_COLOR, 0.03, LIGHT1_ENABLED);
	COLOR = col;
}
