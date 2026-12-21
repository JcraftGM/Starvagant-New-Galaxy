extends Node3D
## Partículas de ambiente alrededor de la cámara: polen y luciérnagas en FRONDA, brasas y
## ceniza en CENIZA, nieve en NÁCAR, lluvia y motas violetas en UMBRA. Se configuran en el
## JSON de cada planeta ("ambient_fx"); "when" indica si salen de día, de noche o siempre.

const KINDS := {
	"pollen":    {"amount": 90, "life": 9.0, "size": 0.085, "color": "#fff2c0", "energy": 0.8, "dir": Vector3(0.4, 0.12, 0.2), "speed": [0.15, 0.6], "turb": 0.9, "y": [0.5, 7.0], "when": "day", "alpha": 0.75},
	"firefly":   {"amount": 70, "life": 6.0, "size": 0.12, "color": "#c8ff6a", "color2": "#6affe0", "energy": 5.0, "dir": Vector3(0, 0.1, 0), "speed": [0.1, 0.5], "turb": 1.6, "y": [0.4, 3.5], "when": "night", "blink": true},
	"leaves":    {"amount": 16, "life": 9.0, "size": 0.20, "color": "#a8c44a", "color2": "#f08ac8", "energy": 0.0, "dir": Vector3(0.7, -1.0, 0.4), "speed": [0.6, 1.1], "turb": 1.4, "y": [6.0, 10.0], "when": "day", "spin": true},
	"embers":    {"amount": 110, "life": 5.0, "size": 0.075, "color": "#ff8a2a", "color2": "#ff4a1a", "energy": 5.0, "dir": Vector3(0.5, 1.0, 0.3), "speed": [0.7, 2.0], "turb": 1.8, "y": [0.0, 3.0], "when": "always", "blink": true},
	"ash":       {"amount": 170, "life": 9.0, "size": 0.085, "color": "#8a7e7a", "energy": 0.0, "dir": Vector3(0.6, -1.0, 0.3), "speed": [0.5, 1.1], "turb": 0.8, "y": [5.0, 11.0], "when": "always", "alpha": 0.7},
	"snow":      {"amount": 420, "life": 8.0, "size": 0.085, "color": "#f4faff", "energy": 0.12, "dir": Vector3(0.8, -1.0, 0.35), "speed": [1.1, 2.1], "turb": 0.7, "y": [7.0, 13.0], "when": "always", "alpha": 0.9},
	"rain":      {"amount": 520, "life": 0.75, "size": 0.022, "stretch": 34.0, "color": "#a8a0e8", "energy": 0.25, "dir": Vector3(0.28, -1.0, 0.12), "speed": [19.0, 24.0], "turb": 0.0, "y": [13.0, 16.0], "when": "always", "alpha": 0.30},
	"void":      {"amount": 60, "life": 8.0, "size": 0.12, "color": "#d08aff", "color2": "#ff8ae0", "energy": 3.5, "dir": Vector3(0, 0.6, 0), "speed": [0.1, 0.5], "turb": 1.2, "y": [0.3, 5.0], "when": "always", "blink": true},
}
const REACH := 34.0

var target: Node3D
var _emitters := []      # [GPUParticles3D, when]

func setup(cfg: Dictionary, p_target: Node3D) -> void:
	target = p_target
	for k in cfg.get("ambient_fx", []):
		if KINDS.has(k):
			var p := _emitter(KINDS[k])
			p.name = k
			add_child(p)
			_emitters.append([p, KINDS[k].when])

func _emitter(d: Dictionary) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(4, int(d.amount * float(GfxQuality.get_value("particles"))))
	p.lifetime = d.life
	p.preprocess = minf(d.life, 5.0)
	p.randomness = 0.5
	p.local_coords = false
	p.fixed_fps = 0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-REACH - 10, -12, -REACH - 10), Vector3(REACH * 2 + 20, 34, REACH * 2 + 20))
	var y: Array = d.y
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(REACH, (y[1] - y[0]) * 0.5, REACH)
	m.emission_shape_offset = Vector3(0, (y[0] + y[1]) * 0.5, 0)
	m.direction = (d.dir as Vector3).normalized()
	m.spread = 2.0 if d.has("stretch") else 28.0
	m.gravity = Vector3.ZERO
	m.initial_velocity_min = d.speed[0]
	m.initial_velocity_max = d.speed[1]
	m.scale_min = 0.6
	m.scale_max = 1.35
	if d.turb > 0.0:
		m.turbulence_enabled = true
		m.turbulence_noise_strength = d.turb
		m.turbulence_noise_scale = 3.5
		m.turbulence_influence_min = 0.05
		m.turbulence_influence_max = 0.16
	if d.get("spin", false):
		m.angle_min = 0.0
		m.angle_max = 360.0
		m.angular_velocity_min = -120.0
		m.angular_velocity_max = 120.0
	# Aparecen y se apagan suavemente; las que parpadean laten varias veces
	var g := Gradient.new()
	if d.get("blink", false):
		g.offsets = PackedFloat32Array([0.0, 0.15, 0.32, 0.5, 0.66, 0.82, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.25), Color(1, 1, 1, 1), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	else:
		g.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = g
	m.color_ramp = ramp
	var two := Gradient.new()
	two.colors = PackedColorArray([Color(d.color), Color(d.get("color2", d.color))])
	var two_t := GradientTexture1D.new()
	two_t.gradient = two
	m.color_initial_ramp = two_t
	p.process_material = m

	var q := QuadMesh.new()
	q.size = Vector2(d.size, d.size * float(d.get("stretch", 1.0)))
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_color = Color(1, 1, 1, d.get("alpha", 1.0))
	mat.albedo_texture = _dot()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if d.has("stretch") else BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.disable_receive_shadows = true
	if d.energy > 0.0:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0 + d.energy, 1.0 + d.energy, 1.0 + d.energy, d.get("alpha", 1.0))
	q.material = mat
	p.draw_pass_1 = q
	return p

static var _dot_tex: GradientTexture2D

## Punto redondo de borde suave.
static func _dot() -> GradientTexture2D:
	if _dot_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
		_dot_tex = GradientTexture2D.new()
		_dot_tex.gradient = g
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(1.0, 0.5)
		_dot_tex.width = 32
		_dot_tex.height = 32
	return _dot_tex

func _process(_delta: float) -> void:
	if target and is_instance_valid(target):
		global_position = target.global_position
	var night := Clock.is_night()
	for e in _emitters:
		e[0].emitting = e[1] == "always" or (e[1] == "night") == night
