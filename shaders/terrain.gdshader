shader_type spatial;
render_mode specular_schlick_ggx;
// Terreno: color del bioma por vértice × cuatro capas de textura mezcladas por altura,
// roca en las pendientes, orilla mojada, cáusticas bajo el agua, sombras de nubes y
// brillos propios (lava, musgo nocturno).

#include "common.gdshaderinc"

uniform sampler2DArray ground_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 layer_ids = vec4(0.0);     // capa de ground_tex para cada peso del bioma
uniform float rock_id = 0.0;
uniform float shore_id = 0.0;
uniform vec3 rock_color : source_color = vec3(0.4);
uniform vec3 shore_color : source_color = vec3(0.4);
uniform vec3 macro_tint : source_color = vec3(1.0, 0.95, 0.6);   // color de las manchas secas
uniform float tex_scale = 0.15;
uniform float bump = 0.9;
uniform float roughness_v = 0.92;
uniform float sparkle = 0.0;            // destellos de nieve / hielo
uniform float liquid_level = -1.2;
uniform vec3 liquid_glow_color = vec3(0.0);
uniform float caustics = 1.0;
uniform vec3 vein_color : source_color = vec3(0.1, 0.9, 0.65);

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 lw;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
	lw = CUSTOM0;
}

// Muestra una capa con dos orientaciones para que no se note la repetición.
vec4 ground(float layer, vec2 uv, float pick) {
	vec4 a = texture(ground_tex, vec3(uv, layer));
	vec2 r = vec2(uv.x * 0.707 - uv.y * 0.707, uv.x * 0.707 + uv.y * 0.707) * 0.83 + vec2(0.37, 0.71);
	vec4 b = texture(ground_tex, vec3(r, layer));
	vec2 bn = b.xy - 0.5;
	b.xy = vec2(bn.x * 0.707 + bn.y * 0.707, -bn.x * 0.707 + bn.y * 0.707) + 0.5;
	return mix(a, b, smoothstep(0.42, 0.58, pick + (b.a - a.a) * 0.12));
}

void fragment() {
	vec2 uv = wpos.xz * tex_scale;
	vec3 big = texture(noise_pack, wpos.xz * 0.013).rga;
	vec3 mid = texture(noise_pack, wpos.xz * 0.047 + vec2(0.4, 0.2)).rga;
	vec3 n = normalize(wnrm);

	// Capas del bioma: gana la que tiene más altura en cada punto
	vec4 acc = vec4(0.0);
	float tot = 0.0;
	vec4 w = lw / max(dot(lw, vec4(1.0)), 0.001);
	vec4 jitter = vec4(mid.x, 1.0 - mid.x, big.y, 1.0 - big.y) - 0.5;
	for (int i = 0; i < 4; i++) {
		if (w[i] > 0.02) {
			vec4 s = ground(layer_ids[i], uv, mid.y);
			float k = pow(clamp(w[i] + jitter[i] * 0.5 * (1.0 - w[i]) * 2.0 + (s.a - 0.5) * 0.7, 0.001, 2.0), 5.0);
			acc += s * k;
			tot += k;
		}
	}
	vec4 g = acc / max(tot, 0.0001);

	vec3 base = to_linear(COLOR.rgb);
	// Variación grande: manchas secas y zonas más vivas
	base *= 0.80 + 0.42 * big.x;
	base = mix(base, base * macro_tint * 1.35, smoothstep(0.50, 0.72, mid.x) * 0.55);
	vec3 c = base * (0.30 + 1.42 * g.b);
	vec3 nd = vec3(g.x - 0.5, 0.0, g.y - 0.5) * 2.0;
	float rough = roughness_v;
	float hgt = g.a;

	// Pendientes: roca con estratos, proyectada desde los lados
	float slope = smoothstep(0.80, 0.62, n.y + (g.a - 0.5) * 0.16);
	if (slope > 0.01) {
		vec4 rx = texture(ground_tex, vec3(wpos.zy * vec2(0.11, 0.13), rock_id));
		vec4 rz = texture(ground_tex, vec3(wpos.xy * vec2(0.11, 0.13), rock_id));
		float bx = smoothstep(0.3, 0.7, abs(n.x) / max(abs(n.x) + abs(n.z), 0.001));
		vec4 r = mix(rz, rx, bx);
		vec3 rn = mix(vec3(rz.x - 0.5, rz.y - 0.5, 0.0), vec3(0.0, rx.y - 0.5, rx.x - 0.5), bx) * 2.2;
		float strata = texture(noise_pack, vec2(wpos.y * 0.16 + big.x * 0.35, 0.37)).r;
		vec3 rc = rock_color * (0.35 + 1.3 * r.b) * (0.72 + 0.56 * strata);
		c = mix(c, rc, slope);
		nd = mix(nd, rn, slope);
		hgt = mix(hgt, r.a, slope);
	}

	// Orilla: franja de arena/costra, más oscura y brillante donde está mojada
	float over = wpos.y - liquid_level;
	float edge = over + (mid.x - 0.5) * 0.7;
	float shore = 1.0 - smoothstep(0.35, 1.25, edge);
	if (shore > 0.01) {
		vec4 s = ground(shore_id, uv * 1.15, mid.y);
		c = mix(c, shore_color * (0.35 + 1.3 * s.b), shore);
		nd = mix(nd, vec3(s.x - 0.5, 0.0, s.y - 0.5) * 2.0, shore);
		hgt = mix(hgt, s.a, shore);
	}
	float wet = (1.0 - smoothstep(0.05, 0.55, edge)) * caustics;
	c *= 1.0 - 0.42 * wet;
	rough = mix(rough, 0.35, wet * step(0.0, over));

	// Cáusticas bajo el agua
	if (caustics > 0.0 && over < 0.0) {
		vec2 cu = wpos.xz * 0.075;
		float c1 = texture(noise_pack, cu + wind_time * vec2(0.011, 0.007)).b;
		float c2 = texture(noise_pack, cu * 1.3 - wind_time * vec2(0.009, 0.012) + 0.5).b;
		c *= 1.0 + min(c1, c2) * 5.0 * caustics * smoothstep(-0.05, -0.5, over) * (1.0 - night_glow * 0.8);
	}

	// Bosque profundo: el dosel apenas deja pasar la luz. Huecos del suelo más oscuros.
	c *= 1.0 - COLOR.a * 0.42;
	c *= cloud_light(wpos.xz);

	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = mix(0.22, 0.5, wet);
	AO = clamp(0.55 + hgt * 0.75, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.25;
	vec3 wn = normalize(n + nd * bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	vec3 em = vec3(0.0);
	// Grietas incandescentes cerca de la lava
	float hot = 1.0 - smoothstep(0.0, 3.2, over + (big.x - 0.5) * 3.0);
	float crack = 1.0 - smoothstep(0.16, 0.42, hgt);
	float pulse = 0.65 + 0.35 * sin(wind_time * 0.9 + big.y * 18.0);
	em += liquid_glow_color * (hot * crack * 2.2 * pulse + (1.0 - smoothstep(0.0, 0.5, over)) * 1.2);
	// Hilos de musgo que laten de noche en las zonas oscuras
	if (night_glow > 0.01 && COLOR.a > 0.02) {
		float v = texture(noise_pack, wpos.xz * 0.06 + 0.13).b * texture(noise_pack, wpos.xz * 0.021).r;
		float beat = 0.5 + 0.5 * sin(wind_time * 0.8 - (wpos.x + wpos.z) * 0.22);
		em += vein_color * smoothstep(0.12, 0.55, v) * COLOR.a * night_glow * (0.10 + 0.35 * beat) * (1.0 - slope);
	}
	// Destellos de la nieve
	if (sparkle > 0.0) {
		float s1 = texture(noise_pack, wpos.xz * 0.83).g * texture(noise_pack, wpos.zx * 0.71 + VIEW.xy * 0.35).g;
		em += vec3(0.75, 0.9, 1.0) * smoothstep(0.50, 0.62, s1) * sparkle * (1.0 - night_glow * 0.7) * (1.0 - slope);
	}
	EMISSION = em;
}
