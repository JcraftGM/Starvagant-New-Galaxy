extends "res://scripts/systems/search/task.gd"
## Tren de aterrizaje: medio hundido en el barro de la orilla. Se saca con tres cables clavados en
## suelo firme (grava clara y seca); en el blando (barro oscuro que burbujea) el cable se suelta.
## Enseña a mirar el terreno antes de conducir el deslizador.

var spots := []                # {p, firm}
var _y0 := INF
var _lift := 0.0               # cuánto ha subido (0..1), con suavidad
var _cable_mat: StandardMaterial3D
var _bits := {}                # punto -> lo que se ve en él
var _mud: MeshInstance3D

func sites(_taken: Array) -> Array:
	return [site("landing_gear", 12.5, 11.0, false, func(): return f.pos)]

func setup() -> void:
	var rng := sys.rng(hash(part))
	var all := []
	for i in 80:
		var p: Vector2 = f.pos + Vector2.from_angle(i * 2.399963 + rng.randf() * 0.3) * lerpf(cfg.ring[0], cfg.ring[1] + (2.0 if i > 40 else 0.0), rng.randf())
		if dry(p, 0.35 if i < 60 else 0.1) and all.all(func(e): return e.p.distance_to(p) > 3.6) and all.size() < int(cfg.spots):
			all.append({"p": p, "firm": false})
	var order := range(all.size())
	for i in range(order.size() - 1, 0, -1):
		var k := rng.randi_range(0, i)
		var x: int = order[i]
		order[i] = order[k]
		order[k] = x
	# Los firmes, repartidos: nunca menos que cables hacen falta
	for i in order.size():
		all[order[i]].firm = i < maxi(int(cfg.firm), need_of(all.size()))
	spots = all

func need_of(n: int) -> int:
	return mini(int(cfg.cables), n)

func need() -> int:
	return need_of(spots.size())

func anchored() -> Array:
	return data.get_or_add("on", [])

func failed() -> Array:
	return data.get_or_add("bad", [])

func _has(list: Array, i: int) -> bool:
	return list.any(func(v): return int(v) == i)

func build() -> void:
	# La altura de verdad se guarda en la propia cosa: puede que ya se haya hundido antes
	_y0 = thing().thing.get_or_add("y0", thing().thing.p.y)
	_lift = 1.0 if done() else float(anchored().size()) / maxi(1, need())
	_seat()
	if done():
		return
	_cable_mat = StandardMaterial3D.new()
	_cable_mat.albedo_color = Color("2a2f33")
	_cable_mat.metallic = 0.6
	_cable_mat.roughness = 0.4
	_mud = Ground.patch(f.pos, cfg.mud + 1.4, {"color_a": Color("1c1510"), "color_b": Color("3a2c1e"), "grain": 2.2, "rough": 0.55, "wet": 1.0, "edge": 0.3}, 0.1)
	stage.add_child(_mud)
	_bits.clear()
	for i in spots.size():
		_mark(i)
		if _has(anchored(), i):
			_cable(i)

func _mark(i: int) -> void:
	var s: Dictionary = spots[i]
	var rng := sys.rng(hash([part, i]))
	if s.firm:
		stage.add_child(Ground.patch(s.p, 2.1, {"color_a": Color("756d5b"), "color_b": Color("ada48c"), "grain": 3.4, "speckle": 1.0, "rough": 0.95, "edge": 0.4}, 0.07))
		for k in 7:
			var q: Vector2 = s.p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 1.7)
			stage.add_child(Ground.model("pebble", at(q), rng.randf() * TAU, rng.randf_range(0.6, 1.5)))
		return
	stage.add_child(Ground.patch(s.p, 2.1, {"color_a": Color("1a0f07"), "color_b": Color("40280f"), "grain": 2.8, "rough": 0.75, "wet": 0.55, "edge": 0.3}, 0.07))
	stage.add_child(_bubbles(s.p))
	if rng.randf() < 0.7:
		stage.add_child(Ground.model("reed", at(s.p + Vector2.from_angle(rng.randf() * TAU) * 1.5), rng.randf() * TAU, rng.randf_range(0.6, 0.9)))

func _bubbles(p: Vector2) -> CPUParticles3D:
	var b := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.18
	sm.radial_segments = 8
	sm.rings = 4
	b.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("4a3a28")
	m.roughness = 0.15
	b.material_override = m
	b.amount = 7
	b.lifetime = 1.6
	b.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	b.emission_sphere_radius = 1.0
	b.flatness = 1.0
	b.direction = Vector3.UP
	b.spread = 5.0
	b.gravity = Vector3.ZERO
	b.initial_velocity_min = 0.05
	b.initial_velocity_max = 0.12
	var c := Curve.new()
	c.add_point(Vector2(0, 0.1))
	c.add_point(Vector2(0.8, 1.0))
	c.add_point(Vector2(1, 0.0))
	b.scale_amount_curve = c
	b.position = at(p, 0.02)
	b.visibility_range_end = 60.0
	return b

func _cable(i: int) -> void:
	var p := at(spots[i].p, 0.5)
	var peg := Ground.rod(at(spots[i].p, -0.3), at(spots[i].p, 0.9), 0.09, _cable_mat)
	stage.add_child(peg)
	var c := Ground.rod(p, _hook(), 0.045, _cable_mat)
	stage.add_child(c)
	_bits[i] = c

func _hook() -> Vector3:
	return Vector3(f.pos.x, thing().thing.p.y + 3.6, f.pos.y)

## Coloca la pieza a la altura que le toca según lo que ha subido.
func _seat() -> void:
	var o := thing()
	if o.is_empty() or _y0 == INF:
		return
	o.thing.p.y = _y0 - cfg.depth * (1.0 - _lift)
	redraw()
	for i in _bits:
		Ground.stretch(_bits[i], at(spots[i].p, 0.5), _hook())

func _strike() -> void:
	super()
	_bits.clear()

func tick(delta: float) -> void:
	var want := 1.0 if done() else float(anchored().size()) / maxi(1, need())
	if _lift != want:
		_lift = move_toward(_lift, want, delta * 0.4)
		_seat()
	if done():
		return
	if _lift >= 1.0:
		open()
		if _mud != null:
			_mud.create_tween().tween_property(_mud, "transparency", 0.6, 1.5)
		return
	if near < cfg.mud and world.player.velocity.length() > 1.0:
		warn("search_mud", 40.0)

## El barro frena.
func mult(what: String, _who: Variant) -> float:
	return cfg.slow if what == "move_speed" and not done() and near < cfg.mud else 1.0

func offer(_facing: Vector3) -> Dictionary:
	var best := -1
	var bd := 2.4
	for i in spots.size():
		var d: float = spots[i].p.distance_to(me)
		if d < bd and not _has(anchored(), i):
			bd = d
			best = i
	if best < 0 or anchored().size() >= need():
		return {}
	var a := {"dist": maxf(0.0, bd - 1.6), "text": tr("search_act_anchor"), "pos": at(spots[best].p), "extra": "%d/%d" % [anchored().size(), need()]}
	if _has(failed(), best):
		return a.merged({"no": tr("search_soft")})
	return a.merged({"hold": 1.2, "act": _anchor.bind(best), "anim": "interactuar"})

func _anchor(i: int) -> void:
	if spots[i].firm:
		anchored().append(i)
		_cable(i)
		Sfx.play("harvest_stone", -2.0, 0.8)
		Sfx.play("build", -8.0, 0.8)
		stage.add_child(FX.burst(at(spots[i].p, 0.3), Color("c9c2ac"), 18))
		if anchored().size() < need():
			Events.toast.emit(tr("search_anchored").format({"n": anchored().size(), "m": need()}), UiTheme.GOLD)
		return
	failed().append(i)
	Game.use_energy(cfg.slip)
	Sfx.play("harvest_soft", 0.0, 0.6)
	stage.add_child(FX.burst(at(spots[i].p, 0.2), Color("4a3a28"), 26))
	Events.toast.emit(tr("search_slipped"), Color(1, 0.8, 0.5))

func guide(g: RefCounted) -> Dictionary:
	if stage == null:
		return {}
	if anchored().size() >= need():
		return g._step("wait:gear", "gd_gear_wait", {}, {"wait": true})
	var best := -1
	for i in spots.size():
		if spots[i].firm and not _has(anchored(), i) and (best < 0 or spots[i].p.distance_to(me) < spots[best].p.distance_to(me)):
			best = i
	return g._step("act:anchor", "gd_gear", {"x": a_part(g)}, {"pos": at(spots[best].p), "keys": "E", "name": tr("search_firm"), "size": 0.8, "hint": tr("gd_h_gear")})
