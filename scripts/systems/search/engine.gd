extends "res://scripts/systems/search/task.gd"
## Motor de salto: sigue saltando. Cada vez que cambia la luz del cielo aparece en otro de sus tres
## cráteres, y solo se puede coger recién llegado; después se queda a medias entre dos sitios. Las
## piedras de cada cráter enseñan qué luz lo trae: hay que mirar el cielo y esperarlo donde toca.

const Marker := preload("res://scripts/entities/part_marker.gd")
const PHASE := {"blue": Color("6fa8ff"), "mixed": Color("c08cff"), "pink": Color("ff8ad0"), "night": Color("4fd8c8")}
const GHOST := Color("7fd8ff")

var pits: Array[Vector2] = []
var spot := 0                  # cráter en el que está
var since := INF               # segundos desde que llegó
var _ship: MeshInstance3D
var _ghost: ShaderMaterial
var _lamp: OmniLight3D
var _gems := []                # {pit, phase, node}
var _warned := ""

func sites(taken: Array) -> Array:
	return [site("jump_engine", 12.0, 8.0, false, func(): return f.pos),
		site("jump_engine_b", 11.0, 8.0, true, _choose_pit.bind(taken, [])),
		site("jump_engine_c", 11.0, 8.0, true, _choose_pit.bind(taken, ["jump_engine_b"]))]

func _choose_pit(taken: Array, others: Array) -> Vector2:
	var rng := sys.rng(hash(part) + others.size())
	var best: Vector2 = f.pos + Vector2(cfg.apart[0], 0)
	var bs := -INF
	for i in 160:
		var p: Vector2 = f.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(cfg.apart[0], cfg.apart[1])
		if maxf(absf(p.x), absf(p.y)) > world.gen.half - 75.0:
			continue
		var h: float = world.gen.height(p.x, p.y)
		var s := 0.0
		for k in 8:
			var e := p + Vector2.from_angle(k * TAU / 8.0) * 8.0
			s -= absf(world.gen.height(e.x, e.y) - h) * 0.4 + (0.0 if dry(e, 0.6) else 2.0)
		for q in taken:
			if q.distance_to(p) < 34.0 and q != f.pos:
				s -= 4.0
		for o in others:
			s -= maxf(0.0, 50.0 - site_pos(o).distance_to(p)) * 0.2
		if houses(p, 11.0):
			s -= 6.0
		if s > bs:
			bs = s
			best = p
	return best

func setup() -> void:
	pits = [f.pos, site_pos("jump_engine_b"), site_pos("jump_engine_c")]
	spot = pit_of(Clock.phase)

func pit_of(phase: String) -> int:
	return int(cfg.sites.get(phase, 0))

func phases_of(i: int) -> Array:
	return cfg.sites.keys().filter(func(p): return int(cfg.sites[p]) == i)

func distance(p: Vector2) -> float:
	var d: float = f.pos.distance_to(p)
	for q in pits:
		d = minf(d, q.distance_to(p))
	return d

func aim() -> Vector2:
	return pits[spot] if caught() else pits[next().pit]

## Lo suyo se enciende aquí: en el cráter de la pieza puede no haber nada.
func glow() -> float:
	return 0.0

func build() -> void:
	var o := thing()
	o.chunk.veil(o.index, true)
	_gems.clear()
	for i in pits.size():
		if i > 0:
			var m := Marker.new()
			m.position = at(pits[i])
			var n := ChunkBuilder.CRATER_N
			var heights := PackedFloat32Array()
			heights.resize(n * n)
			for z in n:
				for x in n:
					heights[z * n + x] = world.height_at(pits[i].x + x - n / 2, pits[i].y + z - n / 2) - m.position.y
			m.setup(i * 1.3, Basis(), heights, false)
			stage.add_child(m)
		_stele(i)
	_ship = MeshInstance3D.new()
	_ship.mesh = Models.mesh("part_jump_engine")
	stage.add_child(_ship)
	_ghost = Ground.veil_mat(GHOST, 0.75, 2.2)
	_lamp = Ground.lamp(Vector3.ZERO, Color("bfe8ff"), 13.0, 2.0)
	stage.add_child(_lamp)
	_place()

## Piedra con un cristal por cada luz que trae aquí el Motor.
func _stele(i: int) -> void:
	var out := (world.gen.landing - pits[i]).normalized().rotated(0.5) as Vector2
	var p := pits[i] + out * 8.6
	stage.add_child(Ground.model("ruin_pillar_1", at(p, -0.2), i * 2.0, 0.6))
	var list := phases_of(i)
	for k in list.size():
		var gem := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.55
		sm.height = 1.5
		sm.radial_segments = 4
		sm.rings = 1
		gem.mesh = sm
		gem.material_override = Ground.light_mat(PHASE[list[k]], 1.6)
		gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gem.position = at(p, 4.1 + k * 1.7)
		stage.add_child(gem)
		_gems.append({"phase": list[k], "node": gem})
	stage.add_child(Ground.lamp(at(p, 4.4), PHASE[list[0]], 8.0, 1.6))

func _place() -> void:
	_ship.position = at(pits[spot], 0.1)
	_ship.rotation.y = spot * 2.1 + 0.4
	_lamp.position = at(pits[spot], 5.0)
	solids = [Vector3(pits[spot].x, pits[spot].y, Kinds.collide_radius("part"))]
	sys.solids_changed()

func caught() -> bool:
	return since < cfg.window

func on_phase(p: String) -> void:
	var to := pit_of(p)
	if done() or to == spot:
		return
	var from := spot
	spot = to
	since = 0.0
	if stage == null or world.interior != null:
		return
	stage.add_child(FX.burst(at(pits[from], 3.0), GHOST, 50))
	stage.add_child(FX.ring(at(pits[from], 1.0), GHOST, 9.0))
	_place()
	stage.add_child(FX.beam(at(pits[to], 40.0), at(pits[to], 1.0), PHASE[p]))
	stage.add_child(FX.ring(at(pits[to], 1.0), PHASE[p], 13.0))
	if near < 90.0:
		Sfx.play("jump", -8.0 - near * 0.12, 1.2)
	if sys.seen(f):
		Events.toast.emit(tr("search_landed").format({"p": tr("phase_" + p)}), PHASE[p])

func tick(delta: float) -> void:
	since += delta
	var on := caught()
	_ship.material_override = null if on else _ghost
	_lamp.light_energy = (2.6 if on else 1.0) + 0.4 * sin(Time.get_ticks_msec() * 0.006)
	if not on:
		_ship.position.y = at(pits[spot], 0.1).y + 0.25 * sin(Time.get_ticks_msec() * 0.0013)
	var n := next()
	for g in _gems:
		var k := 1.6 + (1.4 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)) if g.phase == n.phase else -0.7)
		var c: Color = PHASE[g.phase]
		g.node.material_override.albedo_color = Color(c.r * k, c.g * k, c.b * k)
		g.node.rotation.y += delta * 0.7
	if done() or not sys.seen(f) or near > 70.0:
		return
	if on:
		sys.gauge.show_value(tr(f.id), "%d s" % ceili(cfg.window - since), 1.0 - since / cfg.window, [0.3, 0.6], 0, [Color("ff6a5a"), Color("ffd36a"), Color("8dff9a")])
	else:
		var c: Color = PHASE[n.phase]
		sys.gauge.show_value(tr("search_jump_in").format({"p": tr("phase_" + n.phase)}), world.hud.tutorial.guide.clock(n.secs), clampf(1.0 - n.secs / 120.0, 0.0, 1.0), [0.34, 0.67], 0, [c, c, c])
		if n.secs < cfg.warn and _warned != n.phase + str(Clock.day):
			_warned = n.phase + str(Clock.day)
			Events.say.emit(Data.game.ai_name, tr("say_engine_soon").format({"p": tr("phase_" + n.phase)}))

## Siguiente salto: {phase, pit, secs}.
func next() -> Dictionary:
	var best := {}
	for p in cfg.sites:
		if p == Clock.phase:
			continue
		var h := Clock.hours_until([p])
		if best.is_empty() or h < best.h:
			best = {"phase": p, "pit": pit_of(p), "h": h}
	best["secs"] = Clock.to_seconds(best.h)
	return best

func interaction(p: Vector2, _facing: Vector3) -> Dictionary:
	me = p
	for i in pits.size():
		var d := pits[i].distance_to(me) - Kinds.collide_radius("part")
		if d > 2.6:
			continue
		var a := {"dist": d, "text": "%s %s" % [tr("act_recover"), tr(f.id)], "pos": at(pits[i])}
		if i == spot and caught():
			# Agarrado: ya no salta hasta terminar
			return a.merged({"hold": cfg.take, "act": _take, "anim": "interactuar", "during": func(_dt, _k): since = minf(since, cfg.window * 0.5)})
		var names := " · ".join(phases_of(i).map(func(x): return tr("phase_" + x)))
		if i == spot:
			return a.merged({"extra": "(%s)" % tr("search_locked"), "no": tr("search_lock_jump_engine")})
		return a.merged({"text": tr("search_act_crater"), "no": tr("search_crater").format({"p": names})})
	return {}

## Cogido al vuelo: cuenta como recoger la pieza de siempre.
func _take() -> void:
	var o := thing()
	if o.is_empty() or done():
		return
	data["done"] = true
	var here := at(pits[spot])
	o.chunk.veil(o.index, false)
	var res: Dictionary = world.harvest(o)
	res["pos"] = here
	var p: Node = world.player
	Sfx.play("pop", -6.0)
	p.model.actuar("recoger")
	p.harvested.emit(res)
	world.add_child(FX.ring(here + Vector3.UP * 0.8, UiTheme.GOLD, 11.0))
	world.add_child(FX.burst(here + Vector3.UP * 2.5, UiTheme.GOLD, 60))
	Game.note("search", {"part": part})
	Events.tutorial_event.emit("search:task:" + part)
	Events.say.emit(Data.game.ai_name, tr("say_part_" + part))

func guide(g: RefCounted) -> Dictionary:
	if stage == null:
		return {}
	var x := a_part(g)
	if caught() and pits[spot].distance_to(me) < 60.0:
		return g._step("act:engine", "gd_engine_take", {"x": x}, {"pos": at(pits[spot]), "keys": "E", "name": tr(f.id), "size": 3.2, "tall": 8.4, "ring": false})
	var n := next()
	var args := {"x": x, "p": tr("phase_" + n.phase), "t": g.clock(n.secs)}
	var to := pits[n.pit]
	if to.distance_to(me) > 16.0:
		return g._step("site:engine", "gd_engine_go", args, {"pos": at(to), "name": tr("search_pit"), "size": 2.0, "hint": tr("gd_h_engine")})
	return g._step("wait:engine", "gd_engine_wait", args, {"wait": true, "pos": at(to), "name": tr("search_pit"), "secs": n.secs, "hint": tr("gd_h_engine")})

func draw_map(map: Control) -> void:
	if done() or not sys.seen(f):
		return
	for i in pits.size():
		var at_: Vector2 = map._to_map(pits[i])
		var list := phases_of(i)
		for k in list.size():
			map.overlay.draw_arc(at_, 6.0 + k * 3.0, 0, TAU, 20, PHASE[list[k]], 2.0, true)

func draw_radar(hud: Node, at_: Callable) -> void:
	if done() or not awake() or not sys.seen(f):
		return
	for i in pits.size():
		var list := phases_of(i)
		for k in list.size():
			hud.radar.draw_arc(at_.call(at(pits[i])), 4.0 + k * 2.5, 0, TAU, 16, PHASE[list[k]], 1.5, true)
	hud.radar.draw_circle(at_.call(at(pits[spot])), 3.0, UiTheme.GOLD)
