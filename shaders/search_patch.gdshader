shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx, shadows_disabled;
// Mancha de suelo distinto (barro, grava, tierra quemada, un corro de luz) con el borde roto.
// UV va de -1 a 1 desde el centro.

uniform vec4 color_a : source_color = vec4(0.2, 0.15, 0.1, 1.0);
uniform vec4 color_b : source_color = vec4(0.3, 0.24, 0.16, 1.0);
uniform float grain = 3.0;        // cuánto se repite el dibujo
uniform float speckle = 0.0;      // piedrecitas claras
uniform float rough = 0.9;
uniform float wet = 0.0;          // brillo que se mueve
uniform float glow = 0.0;         // luz propia
uniform float seed = 0.0;
uniform float edge = 0.35;        // parte del radio que se deshace

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV + seed;
	float n = noise(p * grain) * 0.6 + noise(p * grain * 2.7) * 0.4;
	float r = length(UV) + (n - 0.5) * edge;
	float a = 1.0 - smoothstep(1.0 - edge, 1.0 - edge * 0.35, r);
	vec3 c = mix(color_a.rgb, color_b.rgb, n);
	float s = step(0.80, hash(floor(p * grain * 9.0))) * speckle;
	c = mix(c, vec3(0.74, 0.71, 0.63), s * 0.7);
	ALBEDO = c;
	ROUGHNESS = clamp(rough - wet * 0.55 * smoothstep(0.35, 0.65, noise(p * grain * 1.3 + TIME * 0.12)), 0.05, 1.0);
	SPECULAR = mix(0.4, 0.75, wet);
	EMISSION = color_b.rgb * glow * (1.0 - smoothstep(0.0, 1.0, length(UV))) * (0.85 + 0.15 * sin(TIME * 2.0 + seed));
	ALPHA = a * mix(color_a.a, color_b.a, n);
}
