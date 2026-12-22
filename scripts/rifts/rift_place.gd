extends Node3D
## El interior de una grieta: Entrada, tres tramos con sus dos caminos, tres Remansos, la última
## sala y el fondo. Es un «lugar cerrado» (world.interior): el suelo, los choques y la tecla E
## son suyos. Las reglas de fuera y el premio están en scripts/systems/rifts.gd.
##
## Todo se mide en el plano de la grieta, (derecha, frente), girado para que el frente sea hacia
## arriba en la pantalla con la cámara de siempre. Cada parada queda 6 m más abajo que la otra.

const Art := preload("res://scripts/rifts/rift_art.gd")
const Room := preload("res://scripts/rifts/rift_room.gd")
const Sign := preload("res://scripts/rifts/rift_sign.gd")
const AmbientFx := preload("res://scripts/world/ambient_fx.gd")
const Fx := preload("res://scripts/entities/fx.gd")
const ORIGIN := Vector3(2620, 40, 0)
const STOP_R := 8.0
const LEG := 80.0
const DROP := 6.0
const LANE := 14.0

var sys: GameSystem
var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var rate := {"cost": 1.0, "loot": 1.0}      # lo que cambia el planeta

var stage := 0                 # última parada pisada: 0 Entrada, 1 a 3 Remansos, 4 el fondo
var at_stop := true
var rooms: Array[Node3D] = []  # salas montadas
var room: Node3D = null        # sala en la que está RIKO
var lane := ""                 # long o short, el camino de este tramo; "" sin elegir
var opened := 0                # salas del camino largo que ya se han cobrado (0 a 7)
var loot := {}                 # botín, con decimales
var pact := ""
var offered: Array = []        # los dos Pactos del altar
var carried := {}              # luz que lleva RIKO: {c, node}
var over := false
var heard := false             # ya ha oído el recuerdo del fondo
var crowd: Node3D = null       # las figuras del recuerdo

var _stops: Array[Dictionary] = []          # {at, y, r, shape, node, exit}
var _links: Array[Dictionary] = []          # puentes entre paradas y salas
var _shapes: Array[Dictionary] = []         # todo lo que se pisa
var _altars: Array[Dictionary] = []
var _signs: Array[Node3D] = []
var _sky: MeshInstance3D
var _ear: Node3D
var _t := 0.0
var _kept := {}                # luces del día, para devolverlas al salir

## Escucha el pulso de RIKO, que solo avisa a las criaturas del mundo.
class Ear extends Node3D:
	var place: Node3D
	var kind := "rift"
	func on_pulse(from: Vector3) -> void:
		place.on_pulse(from)

# ------------------------------------------------------------------ montaje
func build(p_sys: GameSystem, seed_value: int) -> void:
	sys = p_sys
	cfg = sys.cfg
	rng.seed = seed_value
	rate.merge(cfg.planets.get(Game.planet_id, {}), true)
	position = ORIGIN
	rotation_degrees.y = 45.0
	for g in cfg.pacts.offer:
		offered.append(g[rng.randi() % g.size()])
	_sky = Art.void_sphere()
	add_child(_sky)
	var motes := AmbientFx.new()
	motes.setup({"ambient_fx": ["void"]}, sys.world.camera_rig)
	add_child(motes)
	_ear = Ear.new()
	_ear.place = self
	sys.world.creatures.add_child(_ear)
	_debris()
	_add_stop(0)
	_build_leg(0)
	_paint_sky(0.0)

func _exit_tree() -> void:
	if is_instance_valid(_ear):
		_ear.queue_free()

## Dónde aparece RIKO al entrar.
func entrance() -> Vector3:
	return world_pt(Vector2(0, -3.0), 0.0)

func _add_stop(i: int) -> void:
	var last := i == 4
	var at := Vector2(0, LEG * mini(i, 3) + (57.0 if last else 0.0))
	var y := -DROP * mini(i, 3) - (5.5 if last else 0.0)
	var r := 10.0 if last else STOP_R
	var node := Node3D.new()
	node.position = Vector3(at.x, y, -at.y)
	add_child(node)
	node.add_child(Art.isle(Vector2(r, r), r, Art.DEPTH[i], rng.randi()))
	var s := {"at": at, "y": y, "r": r, "node": node, "shape": {"k": "disc", "c": at, "r": r, "y": y}, "blocks": []}
	_stops.append(s)
	# Salida: un desgarrón en calma sobre su peana
	var out := Vector2(0, 5.4) if i < 3 else (Vector2(-5.4, 2.0) if i == 3 else Vector2(7.0, -1.0))
	s["exit"] = at + out
	var base := Art.model("rift_exit")
	base.position = Vector3(out.x, 0, -out.y)
	node.add_child(base)
	var tear := Art.tear(4.0, 1.0)
	tear.position = Vector3(out.x, 2.5, -out.y)
	node.add_child(tear)
	s.blocks.append(Vector3(s.exit.x, s.exit.y, 1.1))
	for a in ([0.75, 2.4, 3.9, 5.5] if not last else [2.6, 3.5, 5.9]):
		var c := Vector2.from_angle(a) * (r - 1.0)
		if c.distance_to(out) < 2.5 or (c.y > 0.0 and i < 4) or absf(c.x) < 2.6:
			continue
		var m := Art.model("rift_column", Art.DEPTH[i].lerp(Color.WHITE, 0.75))
		m.position = Vector3(c.x, 0, -c.y)
		m.scale = Vector3.ONE * 0.7
		m.rotation.y = a * 3.0
		node.add_child(m)
		s.blocks.append(Vector3(at.x + c.x, at.y + c.y, 0.8))
	var light := OmniLight3D.new()
	light.position = Vector3(0, 5, 0)
	light.light_color = Art.DEPTH[i].lerp(Color.WHITE, 0.4)
	light.omni_range = 15.0
	light.light_energy = 1.6
	node.add_child(light)
	if i == int(cfg.pacts.at):
		_build_altars(s)
	if last:
		_build_bottom(s)

## Sala nueva con la entrada en `at`. `steps` es cuántas salas del camino largo vale.
func _add_room(list: String, at: Vector2, y: float, cost: float, steps: int, i: int) -> Node3D:
	var defs: Array = Data.system("rift_rooms")[list].filter(func(d): return not sys.seen_lately(d.id))
	if defs.is_empty():
		defs = Data.system("rift_rooms")[list]
	var fresh := defs.filter(func(d): return rooms.all(func(q): return q.def.kind != d.kind))
	var from: Array = fresh if not fresh.is_empty() else defs
	return make_room(from[rng.randi() % from.size()], at, y, cost, steps, i, 1.0 if rng.randf() < 0.5 else -1.0)

func make_room(def: Dictionary, at: Vector2, y: float, cost: float, steps: int, i: int, flip: float) -> Node3D:
	var q := Room.new()
	q.place = self
	q.def = def
	q.cfg = cfg
	q.depth = i
	q.flip = flip
	q.rng = RandomNumberGenerator.new()
	q.rng.seed = rng.randi()
	q.accent = Art.DEPTH[i]
	q.steps = steps
	q.cost = cost * float(rate.cost) * (float(cfg.pacts.hunger_cost) if pact == "hunger" else 1.0)
	q.hit_cost = cost * float(rate.cost)
	q.max_hits = int(cfg.hits) if Data.system("rift_rooms").danger.any(func(d): return d.id == def.id) else 0
	q.position = Vector3(at.x, y, -at.y)
	add_child(q)
	q.build()
	rooms.append(q)
	sys.saw_room(def.id)
	return q

func _link(a: Vector2, ya: float, b: Vector2, yb: float, on: bool, color: Color) -> Dictionary:
	var m := Art.bridge(Vector3(a.x, ya, -a.y), Vector3(b.x, yb, -b.y), 1.7, color)
	add_child(m)
	var l := {"k": "bridge", "a": a, "b": b, "w": 1.7, "ya": ya, "yb": yb, "on": on, "lit": 0.0, "node": m}
	_links.append(l)
	return l

## El tramo que sale de la parada `i`: sus dos caminos (o la última sala) y la parada siguiente.
func _build_leg(i: int) -> void:
	lane = ""
	var s: Dictionary = _stops[i]
	var v: float = s.at.y
	var y: float = s.y
	_add_stop(i + 1)
	var c: Color = Art.DEPTH[i].lerp(Color.WHITE, 0.3)
	if i == 3:
		var q := _add_room("last", Vector2(0, v + 15.0), y - 2.5, cfg["last"], 1, i)
		q.set_meta("in", _link(Vector2(0, v + 7.4), y, Vector2(0, v + 15.7), y - 2.5, true, c))
		q.set_meta("out", _link(Vector2(0, v + 38.3), y - 2.5, Vector2(0, v + 47.7), y - 5.5, false, c))
		q.set_meta("lane", "long")
		_sign("rift_way_last", {"n": roundi(q.cost)}, Vector2(0, v + 7.6), y, Art.GOLD)
	else:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var L := LANE * side
		var costs: Array = cfg.legs[i].long
		var a := _add_room("calm", Vector2(L, v + 15.0), y - 2.0, costs[0], 1, i)
		var b := _add_room("calm", Vector2(L, v + 43.0), y - 4.0, costs[1], 1, i)
		var z := _add_room("danger", Vector2(-L, v + 19.0), y - 3.0, cfg.legs[i].short, 2, i)
		a.set_meta("lane", "long")
		b.set_meta("lane", "long")
		z.set_meta("lane", "short")
		a.set_meta("in", _link(Vector2(5.4 * side, v + 5.4), y, Vector2(L, v + 15.7), y - 2.0, true, c))
		a.set_meta("out", _link(Vector2(L, v + 34.3), y - 2.0, Vector2(L, v + 43.7), y - 4.0, false, c))
		b.set_meta("in", a.get_meta("out"))
		b.set_meta("out", _link(Vector2(L, v + 62.3), y - 4.0, Vector2(5.4 * side, v + LEG - 5.4), y - DROP, false, c))
		z.set_meta("in", _link(Vector2(-5.4 * side, v + 5.4), y, Vector2(-L, v + 19.7), y - 3.0, true, c))
		z.set_meta("out", _link(Vector2(-L, v + 58.3), y - 3.0, Vector2(-5.4 * side, v + LEG - 5.4), y - DROP, false, c))
		_sign("rift_way_long", {"n": roundi(a.cost + b.cost)}, Vector2(5.8 * side, v + 5.8), y, Art.BLUE)
		_sign("rift_way_short", {"n": roundi(z.cost), "m": roundi(z.cost + z.hit_cost * z.max_hits)}, Vector2(-5.8 * side, v + 5.8), y, Art.PINK)
	_collect()

## Un puente que ya no hará falta: se apaga y no deja ni el contorno.
func _dissolve(l: Dictionary) -> void:
	l.on = false
	l["gone"] = true

func _sign(key: String, args: Dictionary, at: Vector2, y: float, color: Color) -> void:
	var t := tr(key).format(args).split("\n")
	var l := Sign.make(t[0], t[1], color)
	l.position = Vector3(at.x, y + 2.8, -at.y)
	add_child(l)
	_signs.append(l)

func _collect() -> void:
	_shapes.clear()
	for s in _stops:
		if s.node != null:
			_shapes.append(s.shape)
	for q in rooms:
		_shapes.append_array(q.shapes)
	_shapes.append_array(_links)

func _debris() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Models.mesh("rift_shard")
	mm.instance_count = 170
	for i in mm.instance_count:
		var v := rng.randf_range(-40.0, 330.0)
		var u := rng.randf_range(-75.0, 75.0)
		var y := -DROP * v / LEG - rng.randf_range(14.0, 46.0)
		var s := rng.randf_range(0.5, 3.4)
		mm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0.0)).scaled(Vector3.ONE * s), Vector3(u, y, -v)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# ------------------------------------------------------------------ el plano
func to_plane(p: Vector3) -> Vector2:
	var l := to_local(p)
	return Vector2(l.x, -l.z)

func world_pt(p: Vector2, y: float) -> Vector3:
	return to_global(Vector3(p.x, y, -p.y))

func _me() -> Vector2:
	return to_plane(sys.world.player.global_position)

## Punto de una forma más cercano a `p`, dejando `m` metros de margen con el borde.
static func closest(s: Dictionary, p: Vector2, m: float) -> Vector2:
	match s.k:
		"rect":
			var r: Rect2 = s.r.grow(-m)
			return p.clamp(r.position, r.end)
		"disc":
			var d: Vector2 = p - s.c
			return s.c + d.limit_length(s.r - m)
	var ab: Vector2 = s.b - s.a
	var dir := ab.normalized()
	var rel: Vector2 = p - s.a
	var side := Vector2(-dir.y, dir.x)
	return s.a + dir * clampf(rel.dot(dir), 0.0, ab.length()) + side * clampf(rel.dot(side), -s.w + m, s.w - m)

static func _height_on(s: Dictionary, p: Vector2) -> float:
	if s.k != "bridge":
		return s.y
	var ab: Vector2 = s.b - s.a
	return lerpf(s.ya, s.yb, clampf((p - s.a).dot(ab) / ab.length_squared(), 0.0, 1.0)) + 0.06

func height_at(x: float, z: float) -> float:
	var p := to_plane(Vector3(x, ORIGIN.y, z))
	var best := 2.0
	var y := -60.0
	for s in _shapes:
		if s.k == "bridge" and not s.on:
			continue
		var d := closest(s, p, 0.0).distance_to(p)
		if d < 0.01 and s.k != "bridge":
			return ORIGIN.y + s.y
		if d < best:
			best = d
			y = _height_on(s, p)
	return ORIGIN.y + y

func is_liquid_at(_x: float, _z: float) -> bool:
	return false

func nearest_thing(_pos: Vector3, _forward: Vector3, _d: float) -> Dictionary:
	return {}

## Choca con columnas y pedestales, y no deja salir de lo que se pisa.
func resolve_collision(pos: Vector3, radius: float) -> Vector3:
	var p := to_plane(pos)
	for q in rooms:
		var o := Vector2(q.position.x, -q.position.z)
		if absf(p.x - o.x) < q.width * 0.5 + 2.0 and p.y > o.y - 2.0 and p.y < o.y + q.length + 2.0:
			p = q.push(p - o, radius) + o
	for s in _stops:
		if s.node != null and p.distance_to(s.at) < s.r + 1.0:
			for b in s.blocks:
				var d := p - Vector2(b.x, b.y)
				if d.length() < b.z + radius and d.length() > 0.001:
					p = Vector2(b.x, b.y) + d.normalized() * (b.z + radius)
	var best := INF
	var to := p
	for s in _shapes:
		if s.k == "bridge" and not s.on:
			continue
		var q := closest(s, p, 0.3)
		var d := q.distance_squared_to(p)
		if d < best:
			best = d
			to = q
			if d == 0.0:
				break
	var out := world_pt(to, 0.0)
	return Vector3(out.x, pos.y, out.z)

# ------------------------------------------------------------------ cada instante
func tick(delta: float) -> void:
	if over:
		return
	_t += delta
	var player: Node3D = sys.world.player
	var p := _me()
	_sky.global_position = player.global_position
	_ear.global_position = player.global_position
	for l in _links:
		var want := 1.0 if l.on else 0.0
		if l.lit != want:
			l.lit = move_toward(l.lit, want, delta * 1.5)
			l.node.material_override.set_shader_parameter("on", l.lit)
		elif l.has("gone") and l.lit <= 0.0:
			l.node.visible = false
	if not carried.is_empty():
		var to := player.global_position + Vector3.UP * (3.0 + 0.1 * sin(_t * 3.0))
		carried.node.global_position = carried.node.global_position.lerp(to, 1.0 - exp(-delta * 10.0))
	for q in rooms.duplicate():
		if not is_instance_valid(q):
			continue
		var o := Vector2(q.position.x, -q.position.z)
		q.tick(delta, p - o)
		if over:
			return
		if not q.entered and p.y > o.y + 1.0 and p.y < o.y + q.length and absf(p.x - o.x) < q.width * 0.5:
			_enter(q)
	at_stop = _on_stop(p)
	if stage < 4 and _stops[stage + 1].at.distance_to(p) < _stops[stage + 1].r - 1.0:
		_arrive(stage + 1)
	if not at_stop:
		if pact == "clock":
			Game.use_energy(float(cfg.pacts.clock_drain) * delta)
		if Game.battery <= 0.0:
			fall()

func _on_stop(p: Vector2) -> bool:
	return _stops.any(func(s): return s.node != null and s.at.distance_to(p) < s.r)

## RIKO pisa una sala: el puente de detrás se apaga y el otro camino se pierde.
func _enter(q: Node3D) -> void:
	room = q
	q.enter()
	_dissolve(q.get_meta("in"))
	if lane == "":
		lane = q.get_meta("lane")
		for l in _signs:
			l.queue_free()
		_signs.clear()
		for other in rooms.duplicate():
			if other.get_meta("lane") != lane:
				_dissolve(other.get_meta("in"))
				_dissolve(other.get_meta("out"))
				_drop(other, 1.2)
	for other in rooms.duplicate():
		if other != q and other.solved:
			_drop(other, 2.0)
	_collect()
	sys.on_room(q)

## La sala se hunde y desaparece.
func _drop(q: Node3D, secs: float) -> void:
	rooms.erase(q)
	var tw := q.create_tween()
	tw.tween_property(q, "position:y", q.position.y - 30.0, secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(q.queue_free)

func _arrive(i: int) -> void:
	stage = i
	room = null
	for q in rooms.duplicate():
		_dissolve(q.get_meta("out"))
		_drop(q, 2.0)
	var old: Dictionary = _stops[i - 1]
	if old.node != null:
		old.node.queue_free()
		old.node = null
	if i < 4:
		_build_leg(i)
	else:
		_collect()
	_paint_sky(2.5)
	sys.on_stop(i)

func _paint_sky(secs: float) -> void:
	var m: ShaderMaterial = _sky.material_override
	# Cuanto más abajo, más cálido y más oscuro, para que las islas sigan destacando
	var dark := 0.30 + 0.10 * stage
	var a: Color = Art.DEPTH[stage].darkened(dark)
	var b: Color = Art.DEPTH[mini(stage + 1, 4)].darkened(dark + 0.08)
	if secs <= 0.0 or m.get_shader_parameter("cold") == null:
		m.set_shader_parameter("cold", a)
		m.set_shader_parameter("warm", b)
		m.set_shader_parameter("below", b)
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(m, "shader_parameter/cold", a, secs)
	tw.tween_property(m, "shader_parameter/warm", b, secs)
	tw.tween_property(m, "shader_parameter/below", b, secs)

# ------------------------------------------------------------------ batería y botín
func carry(c: String, node: Node3D) -> void:
	carried = {"c": c, "node": node}
	node.reparent(self)

## Un vigía, un faro o un muro ha alcanzado a RIKO.
func bite(q: Node3D, from: Vector3) -> void:
	var w: Node = sys.world
	Game.use_energy(q.hit_cost)
	w.camera_rig.shake = 1.2
	add_child(_local(Fx.beam(from, w.player.global_position + Vector3.UP, Color(1.0, 0.3, 0.2))))
	Sfx.play("zap", -2.0, 0.8)
	Events.toast.emit(tr("rift_hit").format({"n": roundi(q.hit_cost)}), Color(1.0, 0.5, 0.4))
	if q.hits >= q.max_hits:
		Events.toast.emit(tr("rift_full"), Color(0.7, 0.8, 1.0))

func _local(fx: Node3D) -> Node3D:
	fx.transform = global_transform.affine_inverse() * fx.transform
	return fx

func fx_ring(at: Vector3, color: Color, radius: float) -> void:
	add_child(_local(Fx.ring(at, color, radius)))

func put_back(at: Vector3) -> void:
	var pl: Node3D = sys.world.player
	add_child(_local(Fx.burst(pl.global_position + Vector3.UP, Color(1.0, 0.4, 0.3), 18)))
	pl.velocity = Vector3.ZERO
	pl.global_position = Vector3(at.x, height_at(at.x, at.z), at.z)

## Paga el sello de una sala. Si con eso se acaba la batería, RIKO cae.
func pay(q: Node3D) -> void:
	if over or q.solved:
		return
	Game.use_energy(q.cost)
	if Game.battery <= 0.0:
		fall()
		return
	var before := bag()
	for k in q.steps:
		var unit: Dictionary = cfg.loot.get(Game.planet_id, cfg.loot.fronda)
		var worth: float = float(cfg["values"][opened]) * float(rate.loot) * (1.0 + float(cfg.pacts.bonus) if pact != "" else 1.0)
		for id in unit:
			loot[id] = float(loot.get(id, 0.0)) + float(unit[id]) * worth
		opened += 1
	q.open()
	q.get_meta("out").on = true
	var at: Vector3 = q._world(q.seal.at, 2.0)
	add_child(_local(Fx.burst(at, Art.GOLD, 60)))
	fx_ring(at, Art.GOLD, 7.0)
	sys.world.camera_rig.shake = 0.5
	Sfx.play("rift_seal", -2.0)
	var got := {}
	for id in bag():
		var n: int = bag()[id] - before.get(id, 0)
		if n > 0:
			got[id] = n
			Events.item_gained.emit(id, n, at + Vector3(got.size() * 0.9 - 1.8, 0, 0))
	sys.on_loot(got)

## Botín en unidades enteras.
func bag(share: float = 1.0) -> Dictionary:
	var out := {}
	for id in loot:
		var n := roundi(loot[id])
		out[id] = n if share >= 1.0 else floori(n * share)
		if out[id] <= 0:
			out.erase(id)
	return out

func keep_share() -> float:
	return float(cfg.pacts.bare_keep) if pact == "bare" else float(cfg.fall.keep)

func fall() -> void:
	if over:
		return
	over = true
	sys.come_back(true)

func leave() -> void:
	if over:
		return
	over = true
	sys.come_back(false)

func on_pulse(from: Vector3) -> void:
	for q in rooms:
		q.on_pulse(to_plane(from) - Vector2(q.position.x, -q.position.z))

## El Pacto del silencio apaga el pulso (lo pregunta robot.gd).
func pulse_blocked() -> bool:
	return pact == "silence"

# ------------------------------------------------------------------ tecla E
func interaction(pos: Vector3, facing: Vector3) -> Dictionary:
	if over:
		return {}
	var p := to_plane(pos)
	var out := []
	for q in rooms:
		if q.entered:
			out.append_array(q.offers(p - Vector2(q.position.x, -q.position.z)))
	for s in _stops:
		if s.node == null or p.distance_to(s.at) > s.r + 0.5:
			continue
		var d: float = p.distance_to(s.exit)
		if d < 3.2:
			var i := _stops.find(s)
			out.append({"dist": maxf(0.0, d - 1.1), "text": tr("rift_exit"), "act": leave, "hold": cfg.hold.exit, "pos": world_pt(s.exit, s.y),
				"extra": tr("rift_exit_all") if i > 0 else ""})
	for a in _altars:
		var d: float = p.distance_to(a.at)
		if d < 2.8 and pact == "" and stage == int(cfg.pacts.at):
			out.append({"dist": maxf(0.0, d - 0.9), "text": tr("rift_pact").format({"x": tr("pact_" + a.id)}), "act": accept.bind(a.id), "hold": cfg.hold.pact,
				"pos": world_pt(a.at, a.y), "extra": tr("rift_pact_more").format({"n": roundi(float(cfg.pacts.bonus) * 100.0)})})
	if stage == 4 and not heard and cfg.bottom == "memories":
		var s: Dictionary = _stops[4]
		var at: Vector2 = s.at + Vector2(0, 3.0)
		var d := p.distance_to(at)
		if d < 3.0:
			out.append({"dist": maxf(0.0, d - 0.8), "text": tr("rift_memory"), "act": listen, "hold": cfg.hold.memory, "pos": world_pt(at, s.y)})
	var best := {}
	var score := INF
	for a in out:
		var to: Vector3 = a.pos - pos
		to.y = 0.0
		var k: float = a.dist + (0.0 if to.length() < 0.2 else 0.5 * (1.0 - facing.dot(to.normalized())))
		if k < score:
			score = k
			best = a
	return best

# ------------------------------------------------------------------ Pactos
func _build_altars(s: Dictionary) -> void:
	for i in 2:
		var at := Vector2((i * 2 - 1) * 5.6, -0.6)
		var m := Art.model("rift_altar", (Art.PINK if i else Art.BLUE).lerp(Color.WHITE, 0.6))
		m.position = Vector3(at.x, 0, -at.y)
		s.node.add_child(m)
		var g := Art.glow_disc(2.4, Color(Art.PINK if i else Art.BLUE, 0.6))
		g.position = Vector3(at.x, 0.07, -at.y)
		s.node.add_child(g)
		var l := Sign.make(tr("pact_" + offered[i]), tr("pact_%s_desc" % offered[i]), Art.PINK if i else Art.BLUE, 16.0)
		l.position = Vector3(at.x, 2.9, -at.y)
		s.node.add_child(l)
		s.blocks.append(Vector3(s.at.x + at.x, s.at.y + at.y, 0.9))
		_altars.append({"id": offered[i], "at": s.at + at, "y": s.y, "glow": g, "label": l})

## RIKO acepta un Pacto: vale desde aquí hasta que salga.
func accept(id: String) -> void:
	if pact != "" or not id in offered:
		return
	pact = id
	for a in _altars:
		if a.id != id:
			a.glow.visible = false
			a.label.visible = false
	# Las salas de este tramo ya estaban montadas: se vuelven a hacer con las reglas nuevas
	for q in rooms.duplicate():
		rooms.erase(q)
		q.queue_free()
	for l in _links:
		l.node.queue_free()
	_links.clear()
	for l in _signs:
		l.queue_free()
	_signs.clear()
	_stops[-1].node.queue_free()
	_stops.pop_back()
	_build_leg(stage)
	Sfx.play("rift_open", -6.0, 1.3)
	fx_ring(sys.world.player.global_position + Vector3.UP, Art.GOLD, 9.0)
	sys.on_pact(id)

# ------------------------------------------------------------------ el fondo
func _build_bottom(s: Dictionary) -> void:
	var ring := Art.model("rift_ring")
	ring.position = Vector3(0, 0, -5.6)
	s.node.add_child(ring)
	for x in [-4.2, 4.2]:
		s.blocks.append(Vector3(s.at.x + x, s.at.y + 5.6, 1.4))
	if cfg.bottom != "memories":
		return
	var stand := Art.model("rift_stand")
	stand.position = Vector3(0, 0, -3.0)
	s.node.add_child(stand)
	var o := Art.orb(Art.GOLD)
	o.position = Vector3(0, 1.75, -3.0)
	s.node.add_child(o)
	s.blocks.append(Vector3(s.at.x, s.at.y + 3.0, 0.55))
	# Las figuras: una fila que camina de la mano hacia el anillo
	crowd = Node3D.new()
	s.node.add_child(crowd)
	var m := Art.mat("memory")
	for i in 11:
		var f := Art.inst(Models.mesh("rift_urian_%d" % (i % 3)), m)
		var a := i / 10.0
		f.position = Vector3(lerpf(-5.8, 0.4, a) + sin(a * 5.0) * 0.8, 0.0, lerpf(4.6, -5.0, a))
		f.rotation.y = -0.5 + 0.35 * a
		f.scale = Vector3.ONE * (0.72 if i % 4 == 2 else 1.0)
		f.set_instance_shader_parameter("seen", 0.0)
		crowd.add_child(f)

func listen() -> void:
	heard = true
	var i := 0
	for f in crowd.get_children():
		create_tween().tween_method(func(v: float): f.set_instance_shader_parameter("seen", v), 0.0, 1.0, 1.4).set_delay(i * 0.22)
		i += 1
	Sfx.play("rift_open", -8.0, 0.7)
	sys.on_bottom()

# ------------------------------------------------------------------ guía, música y luz
func guide_step(guide: RefCounted) -> Dictionary:
	if not at_stop and room != null and not room.solved:
		var h: Array = room.hint()
		return guide._step("rift_%s_%d" % [h[0], opened], h[0], {}, {"pos": h[1], "keys": "E", "ring": true})
	if at_stop and stage == 4:
		if not heard and cfg.bottom == "memories":
			return guide._step("rift_memory", "gd_rift_memory", {}, {"pos": world_pt(_stops[4].at + Vector2(0, 3.0), _stops[4].y), "keys": "E"})
		return guide._step("rift_out", "gd_rift_out", {}, {"pos": world_pt(_stops[4].exit, _stops[4].y), "keys": "E"})
	if at_stop:
		var next := INF
		for q in rooms:
			if not q.entered:
				next = minf(next, q.cost * (2.0 if q.get_meta("lane") == "long" and stage < 3 else 1.0))
		if Game.battery <= next and stage > 0:
			return guide._step("rift_out", "gd_rift_out", {}, {"pos": world_pt(_stops[stage].exit, _stops[stage].y), "keys": "E"})
		return guide._step("rift_pick_%d" % stage, "gd_rift_pick")
	var s: Dictionary = _stops[mini(stage + 1, 4)]
	return guide._step("rift_on_%d" % opened, "gd_rift_on", {}, {"pos": world_pt(s.at, s.y)})

func audio() -> Array:
	return ["rift", "rift"]

## La luz del sitio: una fría desde arriba y otra del color del tramo. Lo llama day_cycle.gd
## después de poner la del día, así que solo hace falta decir lo que cambia.
func dress(day: Node) -> void:
	if _kept.is_empty():
		_kept = {"alfa": day.alfa.light_color, "star": day.starlight.light_color, "star_at": day.starlight.transform, "fog": day.env.fog_enabled}
	var a: Color = Art.DEPTH[stage]
	day.omega.visible = false
	day.alfa.visible = true
	day.alfa.light_color = Color("fff0e0").lerp(a, 0.12)
	day.alfa.light_energy = 1.55
	day.alfa.shadow_enabled = true
	day.alfa.look_at_from_position(Vector3.ZERO, Vector3(-0.35, -1.0, -0.75), Vector3.UP)
	day.starlight.visible = true
	day.starlight.shadow_enabled = false
	day.starlight.light_color = Art.DEPTH[mini(stage + 1, 4)]
	day.starlight.light_energy = 0.55
	day.starlight.look_at_from_position(Vector3.ZERO, Vector3(0.9, -0.35, 0.5), Vector3.UP)
	day.env.ambient_light_color = a.lerp(Color("a89cc4"), 0.55)
	day.env.ambient_light_energy = 0.5
	day.env.ambient_light_sky_contribution = 0.0
	day.env.fog_enabled = false
	day.env.volumetric_fog_density = 0.0
	day.env.glow_intensity = 0.75
	RenderingServer.global_shader_parameter_set("night_glow", 0.75)
	RenderingServer.global_shader_parameter_set("cloud_amount", 0.0)

func undress(day: Node) -> void:
	if _kept.is_empty():
		return
	day.alfa.light_color = _kept.alfa
	day.starlight.light_color = _kept.star
	day.starlight.transform = _kept.star_at
	day.env.fog_enabled = _kept.fog
	_kept = {}
