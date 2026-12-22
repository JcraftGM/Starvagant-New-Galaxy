extends "res://scripts/systems/search/task.gd"
## Reactor: está sobrecargado y suelta rayos. Hay que llevar la carga a tierra con una cadena de
## postes de energía hasta un afloramiento de cobre. Enseña la red eléctrica: los postes son los
## de siempre, con su alcance de siempre, y se quedan donde se pongan.

const COPPER := Color("ff9a4a")
const VOLT := Color("9fd0ff")

var earth := Vector2.ZERO
var chain := []                # postes enlazados con el Reactor
var back := []                 # postes enlazados con la toma de tierra
var _order := {}               # poste -> cuántos hay desde el Reactor hasta él
var _path := []                # puntos por los que irá la descarga
var _wires: Array[MeshInstance3D] = []
var _wire_mat: StandardMaterial3D
var _arc_t := 0.0
var _look_t := 0.0
var _zap_t := 0.0
var _fire := -1.0
var _spot := {}

func sites(_taken: Array) -> Array:
	var out := [site("reactor", 12.0, 8.5, false, func(): return f.pos)]
	out.append(site("reactor_earth", 5.0, 4.0, true, _choose_earth))
	return out

## A la distancia de tres postes, con el camino seco y poco empinado; mejor hacia la base.
func _choose_earth() -> Vector2:
	var home: Vector2 = (world.gen.landing - f.pos).normalized()
	var best: Vector2 = f.pos + home * cfg.earth
	var bs := -INF
	for i in 40:
		var u := Vector2.from_angle(i * TAU / 40.0)
		var end: Vector2 = f.pos + u * cfg.earth
		if maxf(absf(end.x), absf(end.y)) > world.gen.half - 60.0 or houses(end, 5.0):
			continue
		var s := u.dot(home) * 2.0
		var h0: float = world.gen.height(f.pos.x, f.pos.y)
		for k in range(1, 9):
			var q: Vector2 = f.pos + u * cfg.earth * k / 8.0
			var h: float = world.gen.height(q.x, q.y)
			s -= maxf(0.0, absf(h - h0) - 1.0) * 0.6 + (0.0 if dry(q, 0.5) else 4.0)
			h0 = h
		if s > bs:
			bs = s
			best = end
	return best

func setup() -> void:
	earth = site_pos("reactor_earth")

func build() -> void:
	stage.add_child(Ground.patch(earth, 4.2, {"color_a": Color("5a2f1c"), "color_b": Color("b4683a"), "grain": 2.4, "speckle": 0.5, "rough": 0.55}))
	for i in 3:
		var a := i * TAU / 3.0 + 0.4
		var p := earth + Vector2.from_angle(a) * 1.25
		stage.add_child(Ground.model("ore_copper", at(p, -0.1), a * 2.0, 1.25 - i * 0.18))
	solids = [Vector3(earth.x, earth.y, 2.0)]
	if done():
		return
	stage.add_child(Ground.patch(f.pos, 8.0, {"color_a": Color(0.03, 0.03, 0.05, 0.95), "color_b": Color(0.16, 0.15, 0.2, 0.7), "grain": 2.0, "edge": 0.55}))
	stage.add_child(Ground.lamp(at(earth, 2.2), COPPER, 7.0, 1.4))
	_wire_mat = Ground.light_mat(VOLT, 2.2)
	_wires.clear()

func _top(b: Node) -> Vector3:
	return b.global_position + Vector3.UP * 4.9

func _core() -> Vector3:
	return at(f.pos, 5.2)

func tick(delta: float) -> void:
	if done():
		return
	if _fire >= 0.0:
		_discharge(delta)
		return
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.25
		_link()
	for w in _wires:
		w.visible = randf() < 0.86
	_arc_t -= delta
	if _arc_t <= 0.0 and near < 60.0:
		_arc_t = randf_range(0.25, 0.8)
		var a := randf() * TAU
		var hit: Vector2 = f.pos + Vector2.from_angle(a) * randf_range(3.6, 6.8)
		stage.add_child(FX.beam(at(f.pos, randf_range(2.0, 6.5)), at(hit, 0.1), VOLT))
		if randf() < 0.4 and near < 30.0:
			Sfx.play("zap", -20.0 - near * 0.3, randf_range(0.7, 1.4))
	_zap_t -= delta
	if near < cfg.zap and _zap_t <= 0.0 and not world.player.driving:
		_zap_t = 1.0
		var p: Node = world.player
		var out: Vector2 = (me - f.pos).normalized()
		p.velocity = Vector3(out.x, 0, out.y) * 24.0
		p.harvesting = {}
		Game.use_energy(cfg.zap_cost)
		stage.add_child(FX.beam(_core(), p.global_position + Vector3.UP * 1.2, VOLT))
		Sfx.play("zap", -4.0)
		warn("search_reactor_zap")

## Qué postes forman cadena, desde el Reactor y desde la toma de tierra.
func _link() -> void:
	var posts: Array = world.colony.buildings.filter(func(b): return b.id == "pylon")
	_order.clear()
	var from := {}
	chain = _spread(posts, f.pos, cfg.reach + Kinds.collide_radius("part"), _order, from)
	back = _spread(posts, earth, cfg.reach + 1.2, {}, {})
	_draw_wires(from)
	# Vale llegar a la toma de tierra o a la red de la colonia, que también tiene tierra
	var last: Node = null
	for b in chain:
		if (b in back and _flat(b, earth) <= cfg.reach + 1.2) or b.connected:
			if last == null or _order[b] < _order[last]:
				last = b
	if last == null:
		return
	_path = [at(earth, 1.0) if not last.connected else last.global_position]
	var b: Node = last
	while b != null:
		_path.push_front(_top(b))
		b = from.get(b)
	_path.push_front(_core())
	_fire = 0.0
	say("say_reactor_fire")

func _flat(b: Node, p: Vector2) -> float:
	return Vector2(b.global_position.x, b.global_position.z).distance_to(p)

func _spread(posts: Array, start: Vector2, first: float, order: Dictionary, from: Dictionary) -> Array:
	var out := posts.filter(func(b): return _flat(b, start) <= first)
	for b in out:
		order[b] = 1
	var i := 0
	while i < out.size():
		var a: Node = out[i]
		i += 1
		for b in posts:
			if not b in out and a.global_position.distance_to(b.global_position) <= cfg.reach + b.radius:
				out.append(b)
				order[b] = order.get(a, 0) + 1
				from[b] = a
	return out

func _draw_wires(from: Dictionary) -> void:
	if chain.size() == _wires.size():
		return
	for w in _wires:
		w.queue_free()
	_wires.clear()
	for b in chain:
		var a := _top(from[b]) if from.has(b) else _core()
		var w := Ground.rod(a, _top(b), 0.05, _wire_mat)
		stage.add_child(w)
		_wires.append(w)
		Sfx.play("zap", -10.0, 1.3)

## La carga recorre la cadena, tramo a tramo, hasta la tierra.
func _discharge(delta: float) -> void:
	var before := int(_fire / 0.3)
	_fire += delta
	var now := int(_fire / 0.3)
	if now == before:
		return
	var i := before % _path.size()
	if i < _path.size() - 1:
		stage.add_child(FX.beam(_path[i], _path[i + 1], VOLT))
		Sfx.play("zap", -5.0, 0.8 + 0.12 * i)
	else:
		stage.add_child(FX.burst(_path[-1], COPPER, 50))
		stage.add_child(FX.ring(_path[-1], COPPER, 7.0))
		if before >= _path.size():
			_fire = -1.0
			for w in _wires:
				w.queue_free()
			_wires.clear()
			open()

func grid_sources() -> Array:
	if done():
		return []
	var out := [{"pos": at(f.pos), "range": cfg.reach + Kinds.collide_radius("part") - 0.5}, {"pos": at(earth), "range": cfg.reach + 0.7}]
	for b in chain + back:
		out.append({"pos": b.global_position, "range": cfg.reach})
	return out

func own_grid(b: Node) -> bool:
	return not done() and (b in chain or b in back)

func building_status(b: Node) -> String:
	return "⚡ %d/%d" % [_order[b], int(cfg.posts)] if not done() and _order.has(b) else ""

func offer(_facing: Vector3) -> Dictionary:
	return {}

# ------------------------------------------------------------------ guía
## Último punto de la cadena: el poste más cercano a la tierra, o el Reactor.
func _tip() -> Array:
	var best := [f.pos, cfg.reach + Kinds.collide_radius("part")]
	for b in chain:
		var p := Vector2(b.global_position.x, b.global_position.z)
		if p.distance_to(earth) < best[0].distance_to(earth):
			best = [p, cfg.reach + 0.5]
	return best

func missing() -> int:
	var tip := _tip()
	var d: float = tip[0].distance_to(earth)
	var hop: float = tip[1]
	var n := 0
	while d > (cfg.reach + 1.2 if n > 0 or not chain.is_empty() else 0.0) and n < 9:
		d -= hop
		hop = cfg.reach + 0.5
		n += 1
	return maxi(n, 1)

## Dónde va el siguiente poste: hacia la tierra, casi al límite del alcance.
func next_post() -> Vector2:
	var tip := _tip()
	var key := [chain.size(), tip[0]]
	if _spot.get("key") == key and world.colony.check_place("pylon", at(_spot.pos)) == "":
		return _spot.pos
	var d: float = tip[0].distance_to(earth)
	var want: Vector2 = tip[0] + (earth - tip[0]).normalized() * minf(tip[1] - 1.0, d - 8.0)
	var best := want
	for i in 90:
		var p := want + Vector2.from_angle(i * 2.4) * 0.35 * sqrt(i) * 1.6
		if p.distance_to(tip[0]) < tip[1] - 0.3 and world.colony.check_place("pylon", at(p)) == "":
			best = p
			break
	_spot = {"key": key, "pos": best}
	return best

func guide(g: RefCounted) -> Dictionary:
	if stage == null:
		return {}
	if _fire >= 0.0:
		return g._step("wait:reactor", "gd_react_wait", {}, {"wait": true})
	var n := missing()
	var busy: bool = world.hud.build_ctrl.active or g._window() == "build_menu"
	var cost: Dictionary = Data.building("pylon").cost
	if not Game.has_items(cost if busy else g._scaled(cost, n)):
		var s: Dictionary = g._items(g._scaled(cost, n), tr("gd_for_posts"))
		if not s.is_empty():
			s["note"] = tr("gd_note_reactor")
			return s
	var p := next_post()
	if me.distance_to(p) > 22.0 and not busy:
		return g._step("site:post", "gd_react_go", {}, {"pos": at(p), "name": tr("bld_pylon"), "size": 2.0})
	var s: Dictionary = g._building("pylon")
	if not s.is_empty():
		s["pos"] = at(p)
		s["name"] = tr("bld_pylon")
		s["note"] = tr("gd_note_reactor")
	return s

func draw_map(map: Control) -> void:
	if not done() and sys.seen(f):
		map.overlay.draw_circle(map._to_map(earth), 4.0, COPPER)

func draw_radar(hud: Node, at_: Callable) -> void:
	if not done() and awake():
		hud.radar.draw_circle(at_.call(at(earth)), 4.0, COPPER)
