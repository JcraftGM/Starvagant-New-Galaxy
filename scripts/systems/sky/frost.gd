extends "res://scripts/systems/sky/halt.gd"
## NÁCAR: la helada. Llega en ráfagas que barren la colonia de lado a lado y congelan las
## máquinas más frías. El calor de la baliza y el de una máquina caliente trabajando protegen del
## todo; el de una farola, a medias: aguanta una ráfaga y cae con la siguiente. El hielo para la
## máquina hasta que se derrite o RIKO lo rompe con un pulso.

const ICE := Color("a9e4ff")

var ice := {}                  # id de instancia -> {b, k}: hielo que lleva encima (1 = congelada)
var gusts: Array = []          # ráfagas en marcha: {dir, c, at, to, hits, node}
var _chill := 0.0              # segundos que le dura el frío a RIKO
var _rng := RandomNumberGenerator.new()

func setup() -> void:
	_rng.randomize()

func toast_key() -> String:
	return "sky_frozen"

func guide_keys() -> Array:
	return ["gd_thaw", "gd_h_thaw"]

func freed_loot() -> Dictionary:
	return {"ice": 1}

func tint() -> Color:
	return ICE

func active() -> int:
	return down.size() + gusts.size()

# ------------------------------------------------------------------ calor
## 1 = a salvo, 0,5 = tibia (farola), 0 = a la intemperie.
func warmth(b: Node) -> float:
	if is_hot(b):
		return 1.0
	var best := 0.0
	for o in world.colony.buildings:
		if o == b or not o.powered:
			continue
		var d := flat(o.global_position, b.global_position)
		if o.id == "beacon" and d < o.light_range():
			return 1.0
		if is_hot(o) and d < float(cfg.hot_range) + b.radius:
			return 1.0
		if o.id == "lamp" and d < o.light_range():
			best = 0.5
	return best

## Hornos en marcha: refinería, fundición, taller y Fábrica con algo en la cola.
func is_hot(b: Node) -> bool:
	return b.id in cfg.hot and b.powered and b.is_working()

func warm_place(p: Vector3) -> bool:
	return world.colony.lit(p) or world.colony.buildings.any(func(o): return is_hot(o) and flat(o.global_position, p) < float(cfg.hot_range))

# ------------------------------------------------------------------ ráfagas
func wave(n: int, side: float) -> void:
	var a := around(targets())
	var dir := -Vector3(cos(side), 0, sin(side))
	var hits := _coldest(n)
	hits.sort_custom(func(x, y): return (x.b.global_position - a.c).dot(dir) < (y.b.global_position - a.c).dot(dir))
	var node := _wall(dir)
	add_child(node)
	gusts.append({"dir": dir, "c": a.c, "at": -(a.r + float(cfg.from)), "to": a.r + float(cfg.from), "hits": hits, "node": node, "felt": false})
	Sfx.play("gust", loud(a.c, 30.0, 160.0, 0.0))

## Las `n` máquinas más frías y cuánto hielo les cae: entero a la intemperie, medio si están tibias.
func _coldest(n: int) -> Array:
	var list := []
	for b in targets():
		var w := warmth(b)
		if w < 1.0 and not stops(b):
			list.append({"b": b, "add": 1.0 - w, "cold": (1.0 - w) * 100.0 + _rng.randf() * 20.0})
	list.sort_custom(func(x, y): return x.cold > y.cold)
	return list.slice(0, n)

## Cortina de nieve que cruza la colonia: rachas finas en el sentido del viento y niebla baja.
func _wall(dir: Vector3) -> Node3D:
	var n := Node3D.new()
	var streak := PlaneMesh.new()
	streak.size = Vector2(2.6, 0.075)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	n.add_child(_snow(320, streak, m, 0.6, 1.5, 0.75, 4.0))
	n.add_child(_snow(54, QuadMesh.new(), SkyFront.soft_mat(), 5.0, 10.0, 0.13, 1.6))
	n.rotation.y = atan2(-dir.z, dir.x)      # +X del nodo hacia donde sopla
	return n

func _snow(amount: int, mesh: Mesh, mat: Material, small: float, big: float, alpha: float, high: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.5
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(4.0, high, 46.0)
	p.direction = Vector3.RIGHT
	p.spread = 7.0
	p.gravity = Vector3(0, -1.0, 0)
	p.initial_velocity_min = 13.0
	p.initial_velocity_max = 25.0
	p.scale_amount_min = small
	p.scale_amount_max = big
	p.position.y = high
	p.mesh = mesh
	p.material_override = mat
	var g := Gradient.new()
	g.set_color(0, Color(0.92, 0.98, 1.0, 0.0))
	g.set_color(1, Color(0.8, 0.92, 1.0, 0.0))
	g.add_point(0.25, Color(0.94, 0.98, 1.0, alpha))
	g.add_point(0.7, Color(0.94, 0.98, 1.0, alpha * 0.7))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func tick(delta: float) -> void:
	super(delta)
	_chill = maxf(0.0, _chill - delta)
	for i in range(gusts.size() - 1, -1, -1):
		var g: Dictionary = gusts[i]
		g.at += float(cfg.speed) * delta
		var p: Vector3 = g.c + g.dir * g.at
		g.node.global_position = Vector3(p.x, world.height_at(p.x, p.z), p.z)
		while not g.hits.is_empty() and (not is_instance_valid(g.hits[0].b) or (g.hits[0].b.global_position - g.c).dot(g.dir) < g.at):
			var h: Dictionary = g.hits.pop_front()
			if is_instance_valid(h.b):
				_freeze(h.b, h.add)
		if not g.felt and (world.player.global_position - g.c).dot(g.dir) < g.at:
			g.felt = true
			if world.interior == null and flat(world.player.global_position, g.c) < g.to + 10.0 and not warm_place(world.player.global_position):
				_chill = float(cfg.chill)
		if g.at > g.to:
			for c in g.node.get_children():
				c.emitting = false
			g.node.create_tween().tween_callback(g.node.queue_free).set_delay(2.0)
			gusts.remove_at(i)
	# El hielo se va solo, más deprisa cerca del calor
	for id in ice.keys():
		var f: Dictionary = ice[id]
		if not is_instance_valid(f.b):
			ice.erase(id)
			_coats.erase(id)
			continue
		if not down.has(id):
			f.k -= delta / float(cfg.thaw)
		coat(f.b, clampf(f.k, 0.0, 1.0), ICE, 1.0, 1.0)
		if f.k <= 0.01:
			ice.erase(id)

func _freeze(b: Node, add: float) -> void:
	var f: Dictionary = ice.get_or_add(b.get_instance_id(), {"b": b, "k": 0.0})
	f.k = minf(1.0, f.k + add)
	world.add_child(Fx.burst(b.global_position + Vector3.UP * b._top() * 0.5, ICE, 14))
	if f.k >= 0.99:
		Sfx.play("harvest_stone", loud(b.global_position, 10.0, 60.0, -6.0), 1.7)
		halt(b, float(cfg.hold))

func free_it(b: Node) -> void:
	super(b)
	if ice.has(b.get_instance_id()):
		ice[b.get_instance_id()].k = 0.35      # aún gotea un rato

func on_pulse(from: Vector3) -> void:
	super(from)
	for id in ice.keys():      # la escarcha también salta
		if is_instance_valid(ice[id].b) and flat(ice[id].b.global_position, from) < world.player.PULSE + ice[id].b.radius:
			coat(ice[id].b, 0.0, ICE, 1.0, 1.0)
			ice.erase(id)

## Durmiendo: cae primero lo que está a la intemperie.
func sleep(waves: int, n: int) -> void:
	var tepid := {}
	for i in waves:
		for h in _coldest(n):
			var id: int = h.b.get_instance_id()
			tepid[id] = tepid.get(id, 0.0) + h.add
			if tepid[id] >= 0.99 and not h.b.extra.has("dark"):
				sky.hit(h.b)

func dawn() -> void:
	super()
	for id in ice:
		ice[id].k = minf(ice[id].k, 0.3)

# ------------------------------------------------------------------ respuestas
func mult(what: String, who: Variant) -> float:
	match what:
		"machine":
			var f: Dictionary = ice.get(who.get_instance_id(), {}) if who is Node else {}
			return float(cfg.slow) if f.get("k", 0.0) > 0.4 else 1.0
		"move_speed":
			return float(cfg.chill_speed) if _chill > 0.0 else 1.0
	return 1.0

func status(b: Node) -> String:
	if stops(b):
		return tr("sky_ice")
	return tr("sky_rime") if ice.get(b.get_instance_id(), {}).get("k", 0.0) > 0.4 else ""
