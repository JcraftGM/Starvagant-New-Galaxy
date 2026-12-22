extends SkyFront
## CENIZA: ocho fumarolas mayores que los urianos usaban de reloj. Cada hora estalla una, siempre
## en el mismo orden, y se puede ir a por lo que escupe antes de que se enfríe. Si hay una
## central geotérmica cerca, el golpe de presión da mucha energía; si hay paneles, la ceniza los
## tapa hasta que un pulso los limpia o se la lleva el viento.

const Fx := preload("res://scripts/entities/fx.gd")
const HOT := Color("ff8a3a")
const ASH := Color("5b524d")
const HEAT := 0.55             # cuánto tapa el brillo a una piedra recién caída

var vents: Array = []          # en orden de estallido: {pos, node, glow, smoke, ring}
var drops: Array = []          # trozos calientes en el suelo: {node, pos, item, left, wait}
var ash := {}                  # id de instancia de un panel -> {b, left}
var _count := 0                # estallidos contados (hora entera del reloj)
var _rng := RandomNumberGenerator.new()

static func sites(sky: GameSystem, c: Dictionary, taken: Array) -> Array:
	var out := []
	for i in int(c.count):
		var near := i == 0      # la primera, a la vista de la baliza
		var e: Dictionary = sky.place("clock_%d" % i, 4.2, {"min": c.near[0] if near else c.far[0], "max": c.near[1] if near else c.far[1],
			"sep": 26.0 if near else 55.0, "bare": 6.0}, taken)
		taken.append(e.pos)
		out.append(e)
	return out

func setup() -> void:
	_rng.randomize()
	var list: Array = world.sites.filter(func(e): return e.id.begins_with("clock_"))
	var c: Vector2 = world.gen.landing
	list.sort_custom(func(a, b): return (a.pos - c).angle() < (b.pos - c).angle())
	for i in list.size():
		vents.append(_make(sky.ground(list[i].pos), i))
	_count = _hours()

func _make(p: Vector3, i: int) -> Dictionary:
	var n := Node3D.new()
	add_child(n)
	n.global_position = p
	n.rotation.y = i * 0.9
	var m := MeshInstance3D.new()
	m.mesh = Models.mesh("clock_vent")
	n.add_child(m)
	# Cada una lleva encendidas tantas piedras como su turno
	for k in vents.size() + 1:
		var a := k * TAU / 8.0
		var g := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.13
		sm.height = 0.26
		sm.radial_segments = 8
		sm.rings = 4
		g.mesh = sm
		g.material_override = Fx._mat(HOT.lightened(0.2))
		g.position = Vector3(cos(a) * 3.25, 1.18, -sin(a) * 3.25)
		n.add_child(g)
	var glow := OmniLight3D.new()
	glow.light_color = HOT
	glow.omni_range = 11.0
	glow.light_energy = 0.8
	glow.position.y = 2.6
	n.add_child(glow)
	var smoke := _smoke(16, 5.0, 1.2, 2.2)
	smoke.position.y = 2.3
	n.add_child(smoke)
	world.solids.append(Vector3(p.x, p.z, 2.1))
	return {"pos": p, "node": n, "glow": glow, "smoke": smoke}

# ------------------------------------------------------------------ el reloj
## Horas enteras contadas a la mitad de cada una: así no caen en un cambio de luz.
func _hours() -> int:
	return int(floor(Game.abs_hours() + 0.5))

## Fumarola que toca en el próximo estallido.
func next() -> int:
	return posmod(_count, vents.size())

## Segundos reales que faltan.
func wait() -> float:
	return (float(_count) + 0.5 - Game.abs_hours()) * Clock.hour_seconds * Clock.day_mult / maxf(Clock.speed, 0.1)

func tick(delta: float) -> void:
	if vents.is_empty():
		return
	var h := _hours()
	if h != _count:
		var turn := next()
		var jump := h - _count
		_count = h
		if jump == 1:      # si el reloj ha dado un salto (dormir, cargar), ese no se vio
			_erupt(turn)
	var left := wait()
	for i in vents.size():
		var v: Dictionary = vents[i]
		var near: bool = flat(v.pos, world.player.global_position) < 150.0
		var hot := 0.0 if i != next() else clampf(1.0 - left / float(cfg.warn), 0.0, 1.0)
		v.smoke.emitting = near
		v.glow.visible = near
		if near:
			v.smoke.speed_scale = 1.0 + hot * 2.0
			v.glow.light_energy = 0.7 + hot * (3.0 + sin(Time.get_ticks_msec() / 60.0))
	_danger(left)
	_tick_drops(delta)
	_tick_ash(delta)

## Aro en el suelo si RIKO está demasiado cerca de la que va a estallar.
var _ring: MeshInstance3D
func _danger(left: float) -> void:
	var v: Dictionary = vents[next()]
	var show: bool = left < float(cfg.warn) and flat(v.pos, world.player.global_position) < 26.0 and world.interior == null
	if show and _ring == null:
		var tm := TorusMesh.new()
		tm.inner_radius = 0.97
		tm.outer_radius = 1.0
		tm.rings = 48
		tm.ring_segments = 4
		_ring = MeshInstance3D.new()
		_ring.mesh = tm
		_ring.material_override = Fx._mat(UiTheme.RED)
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)
	if _ring != null:
		_ring.visible = show
		if show:
			_ring.global_position = v.pos + Vector3.UP * 0.5
			_ring.scale = Vector3(cfg.burn, 1.0, cfg.burn)
			_ring.material_override.albedo_color.a = 0.35 + 0.5 * absf(sin(Time.get_ticks_msec() / 160.0))

# ------------------------------------------------------------------ el estallido
func _erupt(i: int) -> void:
	var v: Dictionary = vents[i]
	var d := flat(v.pos, world.player.global_position)
	var inside: bool = world.interior != null
	if d < 230.0 and not inside:
		v.node.add_child(_column())
		var flash: Tween = v.glow.create_tween()
		v.glow.visible = true
		v.glow.omni_range = 26.0
		v.glow.light_energy = 9.0
		flash.tween_property(v.glow, "omni_range", 11.0, 3.5)
		world.add_child(Fx.ring(v.pos + Vector3.UP * 0.6, HOT, 16.0))
		world.camera_rig.shake = maxf(world.camera_rig.shake, clampf(1.4 - d / 70.0, 0.0, 1.2))
	if not inside:
		Sfx.play("eruption", loud(v.pos, 20.0, 200.0, 0.0), _rng.randf_range(0.93, 1.06))
	if d < float(cfg.burn) and not inside:
		Game.use_energy(float(cfg.burn_drain))
		Events.toast.emit(tr("sky_vent_burn"), UiTheme.RED)
	_spit(v.pos)
	_soot(v.pos)
	_burst(v.pos)
	if d < 90.0 and not inside and not state().has("vents_seen"):
		state()["vents_seen"] = true
		Events.say.emit(Data.game.ai_name, tr("sky_vent_first"))
	Events.tutorial_event.emit("eruption")

func state() -> Dictionary:
	return sky.here

## Trozos calientes alrededor: se recogen al pasar por encima, antes de que se enfríen.
func _spit(at: Vector3) -> void:
	for i in _rng.randi_range(cfg.spit[0], cfg.spit[1]):
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(5.0, 12.0)
		var p := at + Vector3(cos(a), 0, sin(a)) * r
		if world.is_liquid_at(p.x, p.z):
			continue
		p = sky.ground(Vector2(p.x, p.z), 0.22)
		var item: String = sky.pick(cfg.loot, _rng)
		var n := MeshInstance3D.new()
		n.mesh = Models.mesh(cfg.models[item])
		n.scale = Vector3.ONE * 0.34
		var m: StandardMaterial3D = Fx._mat(Color(HOT, HEAT))
		n.material_overlay = m
		n.rotation = Vector3(_rng.randf() * 0.8, _rng.randf() * TAU, _rng.randf() * 0.8)
		add_child(n)
		n.global_position = at + Vector3.UP * 3.0
		var t := _rng.randf_range(0.8, 1.4)
		var tw := n.create_tween().set_parallel(true)
		tw.tween_property(n, "global_position:x", p.x, t)
		tw.tween_property(n, "global_position:z", p.z, t)
		tw.tween_property(n, "rotation", n.rotation + Vector3(7, 3, 5), t)
		var up := n.create_tween()
		up.tween_property(n, "global_position:y", at.y + 8.0 + _rng.randf() * 4.0, t * 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		up.tween_property(n, "global_position:y", p.y, t * 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		drops.append({"node": n, "pos": p, "item": item, "left": float(cfg.cool), "wait": t, "mat": m})

func _tick_drops(delta: float) -> void:
	var me: Vector3 = world.player.global_position
	for i in range(drops.size() - 1, -1, -1):
		var d: Dictionary = drops[i]
		d.wait -= delta
		if d.wait > 0.0:
			continue
		d.left -= delta
		var k := clampf(d.left / float(cfg.cool), 0.0, 1.0)
		d.mat.albedo_color.a = HEAT * k
		if flat(d.pos, me) < 1.5 and world.interior == null:
			Game.add_item(d.item, 1, d.pos + Vector3.UP * 1.6)
			Sfx.play("pop", -8.0, _rng.randf_range(0.9, 1.2))
			Events.tutorial_event.emit("hot_rock")
			d.node.queue_free()
			drops.remove_at(i)
		elif d.left <= 0.0:
			var tw: Tween = d.node.create_tween()
			tw.tween_property(d.node, "scale", Vector3.ONE * 0.01, 0.6)
			tw.tween_callback(d.node.queue_free)
			drops.remove_at(i)

## El golpe de presión: cada central geotérmica cercana y conectada mete energía en la red.
func _burst(at: Vector3) -> void:
	for b in world.colony.buildings:
		if b.def.get("needs", "") == "vent" and b.connected and flat(b.global_position, at) < float(cfg.burst_range):
			var e := float(cfg.burst)
			Game.power_stored = minf(Game.power_capacity, Game.power_stored + e)
			var top: Vector3 = b.global_position + Vector3.UP * (b._top() + 0.6)
			world.add_child(Fx.burst(top, HOT, 30))
			sky.float_text(top + Vector3.UP, "+%d ⚡" % int(e), HOT)
			Events.tutorial_event.emit("geo_burst")

# ------------------------------------------------------------------ la ceniza
func _soot(at: Vector3) -> void:
	var any := false
	for b in world.colony.buildings:
		if b.def.has("solar") and flat(b.global_position, at) < float(cfg.ash_range):
			ash[b.get_instance_id()] = {"b": b, "left": float(cfg.ash_time)}
			any = true
	if any and not state().has("ash_seen"):
		state()["ash_seen"] = true
		Events.say.emit(Data.game.ai_name, tr("sky_ash_first"))

func _tick_ash(delta: float) -> void:
	for id in ash.keys():
		var a: Dictionary = ash[id]
		if not is_instance_valid(a.b):
			ash.erase(id)
			_coats.erase(id)
			continue
		a.left -= delta
		coat(a.b, clampf(a.left / 12.0, 0.0, 1.0) * 0.92, ASH, 0.0, 0.0)
		if a.left <= 0.0:
			ash.erase(id)

func on_pulse(from: Vector3) -> void:
	for id in ash.keys():
		var b: Node = ash[id].b
		if is_instance_valid(b) and flat(b.global_position, from) < world.player.PULSE + b.radius:
			coat(b, 0.0, ASH, 0.0, 0.0)
			ash.erase(id)
			world.add_child(Fx.burst(b.global_position + Vector3.UP * 2.0, Color("b0a49a"), 34))
			Events.tutorial_event.emit("ash_clean")

func mult(what: String, who: Variant) -> float:
	return float(cfg.ash_solar) if what == "solar" and who is Node and ash.has(who.get_instance_id()) else 1.0

func status(b: Node) -> String:
	return tr("sky_ash") if ash.has(b.get_instance_id()) else ""

# ------------------------------------------------------------------ partículas
static func _smoke(amount: int, life: float, small: float, big: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.direction = Vector3(0.15, 1, 0.05)
	p.spread = 9.0
	p.gravity = Vector3(0.18, 0.1, 0.05)
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.4
	p.scale_amount_min = small
	p.scale_amount_max = big
	p.material_override = SkyFront.soft_mat()
	p.mesh = QuadMesh.new()
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.55, 0.25, 0.5))
	g.set_color(1, Color(0.32, 0.28, 0.27, 0.0))
	g.add_point(0.22, Color(0.3, 0.26, 0.25, 0.42))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## Columna de fuego y ceniza que sube unos segundos y se deshace.
func _column() -> Node3D:
	var n := Node3D.new()
	n.position.y = 2.2
	var fire := _smoke(130, 1.5, 1.6, 3.8)
	fire.preprocess = 0.0
	fire.spread = 13.0
	fire.initial_velocity_min = 12.0
	fire.initial_velocity_max = 22.0
	fire.gravity = Vector3(0, -7, 0)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.45, 0.95))
	g.set_color(1, Color(0.7, 0.12, 0.02, 0.0))
	g.add_point(0.35, Color(1.0, 0.42, 0.1, 0.85))
	fire.color_ramp = g
	n.add_child(fire)
	var dust := _smoke(60, 6.5, 3.0, 8.0)
	dust.preprocess = 0.0
	dust.spread = 20.0
	dust.initial_velocity_min = 5.0
	dust.initial_velocity_max = 13.0
	dust.damping_min = 1.5
	dust.damping_max = 2.6
	dust.gravity = Vector3(0.9, 0.5, 0.3)
	n.add_child(dust)
	var tw := n.create_tween()
	tw.tween_interval(3.2)
	tw.tween_callback(func(): fire.emitting = false)
	tw.tween_interval(1.0)
	tw.tween_callback(func(): dust.emitting = false)
	tw.tween_interval(7.0)
	tw.tween_callback(n.queue_free)
	return n

# ------------------------------------------------------------------ interfaz
func row() -> Dictionary:
	if vents.is_empty() or not state().has("vents_seen") or world.interior != null:
		return {}
	var p: Vector3 = vents[next()].pos
	var d := flat(p, world.player.global_position)
	if d > float(cfg.show):
		return {}
	return {"glyph": "pulse", "color": HOT, "text": tr("sky_vent_row").format({"n": next() + 1, "m": int(d), "d": sky.dir_to(p), "s": int(ceil(maxf(wait(), 0.0)))})}

func draw_radar(hud: Node, at: Callable) -> void:
	if vents.is_empty():
		return
	var p: Vector3 = vents[next()].pos
	var c: Vector2 = at.call(p)
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / (90.0 if wait() < float(cfg.warn) else 320.0))
	hud.radar.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(5.5, 4), c + Vector2(-5.5, 4)]), Color(HOT, 0.45 + 0.55 * beat))
	for d in drops:
		if d.wait <= 0.0 and flat(d.pos, world.player.global_position) < 60.0:
			hud.radar.draw_circle(at.call(d.pos), 1.8, HOT)

func draw_map(map: Control) -> void:
	if vents.is_empty():
		return
	var font := UiTheme.font()
	var turn := next()
	for i in vents.size():
		var c: Vector2 = map._to_map(Vector2(vents[i].pos.x, vents[i].pos.z))
		var on := i == turn
		map.overlay.draw_circle(c, 9.0 if on else 7.0, Color(HOT, 0.95) if on else Color(0.2, 0.12, 0.1, 0.85))
		map.overlay.draw_arc(c, 9.0 if on else 7.0, 0, TAU, 20, HOT, 1.5, true)
		if on:
			var k := clampf(wait() / (Clock.hour_seconds * Clock.day_mult), 0.0, 1.0)
			map.overlay.draw_arc(c, 13.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - k), 28, UiTheme.GOLD, 3.0, true)
		map.overlay.draw_string(font, c + Vector2(-4, 5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.12, 0.05, 0.02) if on else Color(1.0, 0.8, 0.65))
