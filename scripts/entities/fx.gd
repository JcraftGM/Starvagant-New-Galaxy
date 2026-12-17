extends Node3D
## Efectos visuales sencillos que se destruyen solos: anillos, rayos y chispas.

var life := 1.0
var age := 0.0
var kind := ""
var mat: StandardMaterial3D
var mesh_i: MeshInstance3D
var max_r := 6.0

static func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 3.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m

static func ring(pos: Vector3, color: Color, radius: float) -> Node3D:
	var f = load("res://scripts/entities/fx.gd").new()
	f.kind = "ring"
	f.life = 0.6
	f.max_r = radius
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 6
	f.mat = _mat(color)
	f.mesh_i = MeshInstance3D.new()
	f.mesh_i.mesh = tm
	f.mesh_i.material_override = f.mat
	f.mesh_i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(f.mesh_i)
	f.position = pos
	return f

static func beam(a: Vector3, b: Vector3, color: Color) -> Node3D:
	var f = load("res://scripts/entities/fx.gd").new()
	f.kind = "beam"
	f.life = 0.5
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.06
	var l := a.distance_to(b)
	cm.height = l
	cm.radial_segments = 6
	f.mat = _mat(color)
	f.mesh_i = MeshInstance3D.new()
	f.mesh_i.mesh = cm
	f.mesh_i.material_override = f.mat
	f.mesh_i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(f.mesh_i)
	f.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		f.basis = Basis(Quaternion(Vector3.UP, dir))
	return f

static func burst(pos: Vector3, color: Color, amount: int = 24) -> Node3D:
	var f = load("res://scripts/entities/fx.gd").new()
	f.kind = "burst"
	f.life = 1.2
	var p := CPUParticles3D.new()
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 1.0
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -6, 0)
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.18
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	p.mesh = sm
	p.material_override = _mat(color)
	p.emitting = true
	f.add_child(p)
	f.position = pos
	return f

func _process(delta: float) -> void:
	age += delta
	var t := age / life
	if t >= 1.0:
		queue_free()
		return
	match kind:
		"ring":
			var r := lerpf(0.3, max_r, ease(t, 0.4))
			scale = Vector3(r, 1.0 + r * 0.2, r)
			mat.albedo_color.a = 1.0 - t
		"beam":
			mat.albedo_color.a = 1.0 - t
