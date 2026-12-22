shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
// Marcas del impacto alrededor de algo escondido: vetas quemadas (o goterones de luz) que
// apuntan hacia ello. INSTANCE_CUSTOM: x = azar, y = metros hasta el centro.
// En la selva las tapan los helechos: el rescoldo se adivina a través de lo bajo, no de los árboles.

uniform vec4 stain : source_color = vec4(0.05, 0.035, 0.03, 0.85);
uniform vec4 ember : source_color = vec4(1.0, 0.45, 0.12, 1.0);
uniform float glow = 0.6;
uniform float fade = 1.0;        // las de otra cosa que no es la que se busca, apagadas
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float wave = -100.0;     // metros a los que va la onda del escáner

varying flat float v_seed;
varying flat float v_far;

varying vec3 v_world;

global uniform float night_glow;
global uniform vec3 player_world_pos;

void vertex() {
	v_seed = INSTANCE_CUSTOM.x;
	v_far = INSTANCE_CUSTOM.y;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// Gota alargada: redonda por el lado del impacto y afilada por el otro
	float x = UV.x;
	float y = (UV.y - 0.5) * 2.0;
	float n = noise(vec2(x * 7.0, y * 3.0) + v_seed * 37.0);
	float w = smoothstep(0.0, 0.75, x) * sqrt(max(1.0 - pow(max(x - 0.72, 0.0) / 0.28, 2.0), 0.0));
	float body = 1.0 - smoothstep(w * 0.55, w * 0.95 + 0.001, abs(y) + n * 0.28);
	float core = 1.0 - smoothstep(0.0, w * 0.42 + 0.001, abs(y) + n * 0.18);
	float lit = exp(-pow((v_far - wave) / 5.0, 2.0));
	float breathe = 0.75 + 0.25 * sin(TIME * 1.7 + v_seed * 20.0);
	ALBEDO = stain.rgb;
	ROUGHNESS = 0.9;
	EMISSION = ember.rgb * core * (glow * breathe * (1.0 + night_glow * 0.8) + lit * 5.0);
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0);
	float over = seen.z / seen.w - VERTEX.z;      // metros que hay por delante de la marca
	float through = mix(0.6, 0.1, smoothstep(2.0, 4.5, over));
	through *= smoothstep(1.8, 2.6, distance(v_world.xz, player_world_pos.xz));      // a RIKO no lo atraviesa
	float bare = clamp(body * stain.a + core * lit, 0.0, 1.0);
	ALPHA = mix(bare, core * clamp(0.55 + lit, 0.0, 1.0) * through, smoothstep(0.12, 0.3, over)) * fade;
}
