extends "res://scripts/systems/search/task.gd"
## Ala: cayó en un claro uriano y un cierre de luz la guarda. Se abre con la luz que pide el cierre
## (la mecánica de la luz capturada, si está) o encendiendo sus tres cristales con el pulso antes
## de que se apague el primero.

const PHASE := {"blue": Color("6fa8ff"), "mixed": Color("c08cff"), "pink": Color("ff8ad0"), "night": Color("4fd8c8")}

var pillars: Array[Vector2] = []
var lit: Array[float] = []
var _gems: Array[MeshInstance3D] = []
var _glows: Array[OmniLight3D] = []
var _dome: MeshInstance3D
var _hit := 0.0
var _poll := 0.0

func sites(_taken: Array) -> Array:
	return [site("wing", 12.5, 10.0, false, func(): return f.pos)]

func setup() -> void:
	var a0 := sys.rng(hash(part)).randf() * TAU
	for i in int(cfg.pillars):
		pillars.append(f.pos + Vector2.from_angle(a0 + i * TAU / cfg.pillars) * cfg.ring)
		lit.append(0.0)

func color() -> Color:
	return PHASE.get(cfg.light[0], Color("c08cff"))

func build() -> void:
	_gems.clear()
	_glows.clear()
	solids = []
	stage.add_child(Ground.patch(f.pos, cfg.ring + 1.8, {"color_a": Color(0.16, 0.17, 0.2, 0.9), "color_b": Color(0.36, 0.38, 0.42, 0.6), "grain": 3.0, "speckle": 0.3, "edge": 0.5}))
	for i in pillars.size():
		var p := pillars[i]
		var yaw := i * 2.0
		stage.add_child(Ground.model("ruin_pillar_%d" % (i % 2), at(p, -0.1), yaw, 0.62))
		var gem := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.5
		sm.radial_segments = 6
		sm.rings = 1
		gem.mesh = sm
		gem.material_override = Ground.light_mat(color(), 0.35)
		gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gem.position = at(p, 4.4)
		stage.add_child(gem)
		_gems.append(gem)
		var l := Ground.lamp(at(p, 4.6), color(), 8.0, 0.0)
		stage.add_child(l)
		_glows.append(l)
		solids.append(Vector3(p.x, p.y, 0.75))
	# Restos de un arco, fuera del corro
	var a: float = (pillars[0] - f.pos).angle() + PI
	stage.add_child(Ground.model("ruin_arch", at(f.pos + Vector2.from_angle(a) * 11.0, -0.2), -a + PI * 0.5, 0.8))
	if done():
		return
	_dome = MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = cfg.dome
	dm.height = 11.0
	dm.radial_segments = 40
	dm.rings = 20
	_dome.mesh = dm
	_dome.material_override = Ground.veil_mat(color(), 1.0, 1.4)
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dome.position = at(f.pos, 2.6)
	stage.add_child(_dome)
	solids.append(Vector3(f.pos.x, f.pos.y, cfg.dome - 0.1))

func tick(delta: float) -> void:
	for i in lit.size():
		lit[i] = maxf(0.0, lit[i] - delta)
		var k := 1.0 if done() else clampf(lit[i] / 1.5, 0.0, 1.0)
		if not done() and lit[i] > 0.0 and lit[i] < 2.0:
			k *= 0.6 + 0.4 * sin(lit[i] * 18.0)      # a punto de apagarse
		var c := color()
		_gems[i].material_override.albedo_color = c.darkened(0.55).lerp(Color(c.r * 2.4, c.g * 2.4, c.b * 2.4), k)
		_gems[i].rotation.y += delta * (0.4 + k * 2.0)
		_glows[i].light_energy = k * 3.0
		_glows[i].visible = k > 0.02
	if done():
		return
	_hit = maxf(0.0, _hit - delta * 1.8)
	_dome.material_override.set_shader_parameter("hit", _hit)
	_poll -= delta
	if _poll <= 0.0 and near < 14.0:
		_poll = 0.2
		var l: GameSystem = world.systems.get_system("light")
		if l != null and l.has_method("open_lock") and l.open_lock(at(f.pos, 1.0), cfg.light):
			_open_lock()

func on_pulse(from: Vector2) -> void:
	if done():
		return
	var n := 0
	for i in pillars.size():
		if pillars[i].distance_to(from) <= cfg.reach:
			if lit[i] <= 0.0:
				Sfx.play("search_ping", -4.0, 0.9 + 0.2 * i)
			lit[i] = cfg.hold
			n += 1
			stage.add_child(FX.burst(at(pillars[i], 4.4), color(), 14))
	if n == 0 and near < 10.0:
		_hit = 1.0
	if lit.all(func(t): return t > 0.0):
		_open_lock()

func _open_lock() -> void:
	solids = solids.slice(0, pillars.size())
	sys.solids_changed()
	for p in pillars:
		stage.add_child(FX.beam(at(p, 4.4), at(f.pos, 4.0), color()))
	var tw := _dome.create_tween().set_parallel()
	tw.tween_method(func(v): _dome.material_override.set_shader_parameter("strength", v), 1.6, 0.0, 0.9)
	tw.tween_property(_dome, "scale", Vector3.ONE * 1.5, 0.9)
	tw.chain().tween_callback(_dome.hide)
	open()

func guide(g: RefCounted) -> Dictionary:
	if stage == null:
		return {}
	var best := -1
	for i in pillars.size():
		if lit[i] <= 0.0 and (best < 0 or pillars[i].distance_to(me) < pillars[best].distance_to(me)):
			best = i
	if best < 0:
		return {}
	return g._step("lock:wing", "gd_lock", {}, {"pos": at(pillars[best]), "keys": "Space", "action": "pulse", "name": tr("search_crystal"), "size": 3.0, "tall": 5.2, "hint": tr("gd_h_lock")})

func bot(step: Dictionary, b: Node) -> bool:
	if step.sig != "lock:wing":
		return false
	if b._go(step.pos, 4.6):
		b._key("pulse", 1.25)
	return true
