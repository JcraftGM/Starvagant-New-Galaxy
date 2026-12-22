extends Node3D
## Una sala de la grieta. Se monta a partir de data/systems/rift_rooms.json con piezas sueltas:
## islas y puentes, luces que se llevan en la mano, diales, espejos, losas, pilares que cantan y
## peligros. Al fondo siempre hay un sello, a la vista desde la entrada: cuando tiene su luz, se
## paga con batería y suelta el botín.
##
## Las medidas del JSON son [derecha, frente] en metros desde la entrada. Con `flip`, la sala sale
## reflejada: point() y plane() hacen la cuenta.

const Art := preload("res://scripts/rifts/rift_art.gd")
const Guard := preload("res://scripts/rifts/rift_guard.gd")
const Sign := preload("res://scripts/rifts/rift_sign.gd")
const DIRS := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
const REACH := 2.0

signal opened

var place: Node3D              # la grieta (rift_place.gd)
var def: Dictionary
var cfg: Dictionary
var rng: RandomNumberGenerator
var cost := 0.0                # batería que pide el sello
var hit_cost := 0.0            # y la que quita cada golpe
var steps := 1                 # cuántas salas del camino largo vale
var depth := 0                 # tramo, de 0 a 3
var flip := 1.0
var length := 20.0
var width := 22.0
var accent := Color.WHITE
var entered := false
var solved := false
var hits := 0
var max_hits := 0

var shapes: Array[Dictionary] = []     # suelo y puentes de esta sala, en el plano de la grieta
var blocks: Array[Vector3] = []        # columnas (x, y, radio), en el plano de la sala
var phase := "blue"
var stands: Array[Dictionary] = []     # {at, id, takes, orb, node}
var seal := {}                         # {at, orbs: {color: puesta}, node, veil…}
var dials: Array[Dictionary] = []
var prisms: Array[Dictionary] = []
var emitters: Array[Dictionary] = []
var pillars: Array[Dictionary] = []
var guards: Array[Node3D] = []
var sweeps: Array[Dictionary] = []
var walls: Array[Dictionary] = []

var beams_in := 0                      # rayos que llegan al sello
var melody: Array[int] = []
var sung := 0
var song_done := false
var _playing := -1.0
var _played := -1

var path := {}                         # losas buenas
var tiles := {}                        # Vector2i -> {node, lit, bad}
var path_done := false
var _show_t := 0.0
var _last_tile := Vector2i(-1, -1)

var _wave_t := 0.0
var _wave_n := 0
var _safe := 0.0                       # respiro después de un golpe
var _t := 0.0

# ------------------------------------------------------------------ montaje
func build() -> void:
	var floors: Array = def.floor
	length = 0.0
	width = 0.0
	for f in floors:
		length = maxf(length, f[3])
		width = maxf(width, maxf(absf(f[0]), absf(f[2])) * 2.0)
	for i in floors.size():
		var f: Array = floors[i]
		var a := plane([f[0], f[1]])
		var b := plane([f[2], f[3]])
		var rect := Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())
		_floor(rect, rng.randi())
		shapes.append({"k": "rect", "r": Rect2(rect.position + _origin(), rect.size), "y": position.y})
	for b in def.get("bridges", []):
		_bridge(b)
	for b in def.get("blocks", []):
		var p := plane(b)
		blocks.append(Vector3(p.x, p.y, b[2]))
		var m := Art.model("rift_column", accent.lerp(Color.WHITE, 0.72))
		m.position = point(b)
		m.scale = Vector3.ONE * (float(b[2]) / 1.2)
		m.rotation.y = rng.randf() * TAU
		add_child(m)
	_build_seal()
	for s in def.get("stands", []):
		var m := Art.model("rift_stand")
		m.position = point(s.at)
		add_child(m)
		var st := {"at": plane(s.at), "id": s.get("id", ""), "takes": s.get("takes", ""), "orb": "", "node": null, "model": m}
		if st.takes != "":
			var g := Art.glow_disc(1.5, Color(Art.ORB[st.takes], 0.5))
			g.position = point(s.at, 0.06)
			add_child(g)
		stands.append(st)
		if s.has("orb"):
			_put(st, s.orb, _new_orb(s.orb))
		blocks.append(Vector3(st.at.x, st.at.y, 0.55))
	for d in def.get("dials", []):
		var m := Art.model("rift_dial")
		m.position = point(d)
		add_child(m)
		var g := Art.glow_disc(1.7, Color(Art.BLUE, 0.6))
		g.position = point(d, 0.06)
		add_child(g)
		dials.append({"at": plane(d), "node": m, "glow": g})
		blocks.append(Vector3(plane(d).x, plane(d).y, 0.5))
	_build_prisms()
	_build_tiles()
	_build_song()
	for i in def.get("guards", []).size():
		_add_guard(def.guards[i].route, "patrol")
	for h in def.get("hunters", []):
		_add_guard([h], "hunt")
	for s in def.get("sweeps", []):
		_build_sweep(s)
	if place.pact == "watch" and max_hits == 0:
		max_hits = int(cfg.pacts.watch_hits)
		var x := width * 0.5 - 3.5
		_add_guard([[-x, length * 0.3], [x, length * 0.3], [x, length * 0.72], [-x, length * 0.72]], "patrol")
	_refresh(true)

func _origin() -> Vector2:
	return Vector2(position.x, -position.z)

## [derecha, frente] del JSON -> plano de la sala (ya reflejado).
func plane(a: Array) -> Vector2:
	return Vector2(float(a[0]) * flip, a[1])

## [derecha, frente] del JSON -> posición de un hijo de este nodo.
func point(a: Array, up: float = 0.0) -> Vector3:
	return Vector3(float(a[0]) * flip, up, -float(a[1]))

func _at(p: Vector2, up: float = 0.0) -> Vector3:
	return Vector3(p.x, up, -p.y)

func _world(p: Vector2, up: float = 0.0) -> Vector3:
	return to_global(_at(p, up))

func _floor(rect: Rect2, s: int) -> void:
	var i := Art.isle(rect.size * 0.5, 1.6, accent, s)
	i.position = _at(rect.get_center())
	add_child(i)

func _bridge(b: Dictionary) -> void:
	var when: String = b.get("when", "")
	var color := accent.lerp(Color.WHITE, 0.35)
	if when in ["blue", "pink"]:
		color = Art.ORB[when]
	elif when != "":
		color = Art.GOLD
	var half: float = b.get("w", 1.5)
	var m := Art.bridge(point(b.a), point(b.b), half, color)
	add_child(m)
	var o := _origin()
	shapes.append({"k": "bridge", "a": plane(b.a) + o, "b": plane(b.b) + o, "w": half, "ya": position.y, "yb": position.y,
		"on": when == "", "when": when, "node": m, "lit": 0.0})

func _build_seal() -> void:
	var s: Dictionary = def.seal
	var at := Vector2(0, length - 0.9)
	var arch := Art.model("rift_arch", accent.lerp(Color.WHITE, 0.6))
	arch.position = _at(at)
	add_child(arch)
	var veil := Art.inst(Art.curtain_mesh(3.3, 4.1), Art.mat("veil", {"color": accent.lerp(Color.WHITE, 0.25)}))
	veil.position = _at(at, 0.1)
	add_child(veil)
	seal = {"at": at, "node": arch, "veil": veil, "orbs": {}, "orb_nodes": [], "ready": 0.0, "gone": 0.0, "drink": 0.0}
	for c in s.get("orbs", []):
		seal.orbs[c] = false
	var n: int = seal.orbs.size()
	var i := 0
	for c in seal.orbs:      # huecos encima del arco, del color de la luz que piden
		var g := Art.glow_disc(0.55, Color(Art.ORB[c], 0.9))
		(g.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		(g.mesh as PlaneMesh).orientation = PlaneMesh.FACE_Z
		g.position = _at(at, 5.15) + Vector3((i - (n - 1) * 0.5) * 1.5, 0, 0.25)
		g.name = "slot_" + c
		add_child(g)
		i += 1
	var tag := Sign.make("%d" % roundi(cost), "", Art.GOLD, 34.0, true)
	tag.position = _at(at, 5.9)
	add_child(tag)
	seal["tag"] = tag
	for side in [-1.0, 1.0]:
		blocks.append(Vector3(at.x + side * 2.2, at.y, 0.6))

## Aparta a RIKO de columnas y pedestales y, mientras el sello esté cerrado, de su velo.
func push(p: Vector2, radius: float) -> Vector2:
	for b in blocks:
		var d := p - Vector2(b.x, b.y)
		var r := b.z + radius
		if d.length_squared() < r * r and d.length_squared() > 0.000001:
			p = Vector2(b.x, b.y) + d.normalized() * r
	if not solved and absf(p.x - seal.at.x) < 3.0:
		p.y = minf(p.y, seal.at.y - 0.3 - radius)
	return p

func _new_orb(c: String) -> Node3D:
	var o := Art.orb(Art.ORB[c])
	add_child(o)
	return o

func _put(st: Dictionary, c: String, node: Node3D) -> void:
	st.orb = c
	st.node = node
	if node.get_parent() != self:
		node.reparent(self)
	node.position = _at(st.at, 1.75)

func _add_guard(route: Array, how: String) -> void:
	var g := Guard.new()
	g.room = self
	g.how = how
	g.route = route.map(func(a): return plane(a))
	add_child(g)
	g.setup()
	guards.append(g)

# ------------------------------------------------------------------ cada instante
func tick(delta: float, p: Vector2) -> void:
	_t += delta
	_safe = maxf(0.0, _safe - delta)
	for s in shapes:
		if s.k != "bridge":
			continue
		var want := 1.0 if s.on else 0.0
		if s.lit != want:
			s.lit = move_toward(s.lit, want, delta * 1.8)
			s.node.material_override.set_shader_parameter("on", s.lit)
	for st in stands:
		if st.node:
			st.node.position.y = 1.75 + 0.12 * sin(_t * 2.0 + st.at.x)
	_tick_seal(delta)
	if not tiles.is_empty():
		_tick_tiles(delta, p)
	if not pillars.is_empty():
		_tick_song(delta)
	if not solved and (not entered or hits < max_hits):
		# Desde fuera ya se los ve moverse, pero todavía no hacen nada
		var prey := p if entered else Vector2(INF, INF)
		for g in guards:
			g.tick(delta, prey)
		for s in sweeps:
			_tick_sweep(s, delta, prey)
		if def.has("waves"):
			_tick_waves(delta, prey)
	else:
		for g in guards:
			g.sleep(delta)
		_fade_dangers(delta)

func enter() -> void:
	entered = true
	if not tiles.is_empty():
		_show_t = cfg.tiles.show
	if not pillars.is_empty():
		play_melody()

## Un golpe: el mismo precio que el sello, tres veces como mucho.
func hurt(from: Vector3) -> void:
	if _safe > 0.0 or solved or hits >= max_hits:
		return
	hits += 1
	_safe = cfg.safe
	place.bite(self, from)

func ready_to_open() -> bool:
	var s: Dictionary = def.seal
	return seal.orbs.values().all(func(v): return v) and beams_in >= int(s.get("beams", 0)) \
		and (not s.has("song") or song_done) and (not s.has("path") or path_done)

func _tick_seal(delta: float) -> void:
	var m: ShaderMaterial = seal.veil.material_override
	var want := 1.0 if ready_to_open() else 0.0
	if seal.ready != want:
		if seal.ready == 0.0:
			Sfx.play("unlock", -6.0, 1.15)
		seal.ready = move_toward(seal.ready, want, delta * 2.0)
		m.set_shader_parameter("ready", seal.ready)
	seal.drink = maxf(0.0, seal.drink - delta * 2.0)
	m.set_shader_parameter("drink", seal.drink)
	if solved and seal.gone < 1.0:
		seal.gone = minf(1.0, seal.gone + delta * 0.9)
		m.set_shader_parameter("gone", seal.gone)
		seal.veil.visible = seal.gone < 1.0

## Lo llama la grieta cuando ya ha cobrado la batería.
func open() -> void:
	solved = true
	seal.tag.visible = false
	opened.emit()

func _refresh(instant: bool = false) -> void:
	for s in shapes:
		if s.k != "bridge" or s.when == "":
			continue
		if s.when.begins_with("s:"):
			var id: String = s.when.substr(2)
			s.on = stands.any(func(st): return st.id == id and st.orb != "")
		else:
			s.on = s.when == phase
	for s in shapes:
		if s.k == "bridge" and instant:
			s.lit = 1.0 if s.on else 0.0
			s.node.material_override.set_shader_parameter("on", s.lit)
	for d in dials:
		d.node.rotation.y = 0.0 if phase == "blue" else PI
		(d.glow.material_override as StandardMaterial3D).albedo_color = Color(Art.ORB[phase], 0.6)
	_trace()

# ------------------------------------------------------------------ tecla E
## Lo que se puede hacer desde `p`: lista de acciones en el formato de GameSystem.interaction.
func offers(p: Vector2) -> Array:
	var out := []
	var hand: Dictionary = place.carried
	for st in stands:
		var d: float = p.distance_to(st.at)
		if d > REACH:
			continue
		if st.orb != "" and hand.is_empty():
			out.append(_offer(d, st.at, tr("rift_take").format({"c": tr("rift_orb_" + st.orb)}), take.bind(st)))
		elif st.orb == "" and not hand.is_empty():
			if st.takes in ["", hand.c]:
				out.append(_offer(d, st.at, tr("rift_put").format({"c": tr("rift_orb_" + hand.c)}), put.bind(st)))
			else:
				out.append(_offer(d, st.at, tr("rift_socket"), Callable(), {"no": tr("rift_socket_no").format({"c": tr("rift_orb_" + st.takes)})}))
		elif st.orb == "" and hand.is_empty() and st.takes != "":
			out.append(_offer(d, st.at, tr("rift_socket"), Callable(), {"no": tr("rift_socket_no").format({"c": tr("rift_orb_" + st.takes)})}))
	for d in dials:
		var l: float = p.distance_to(d.at)
		if l < REACH:
			out.append(_offer(l, d.at, tr("rift_dial"), turn_dial))
	for q in prisms:
		var l: float = p.distance_to(q.at)
		if l < REACH:
			out.append(_offer(l, q.at, tr("rift_prism"), turn_prism.bind(q)))
	for i in pillars.size():
		var l: float = p.distance_to(pillars[i].at)
		if l < REACH + 0.3 and not song_done:
			out.append(_offer(l, pillars[i].at, tr("rift_pillar"), sing.bind(i)))
	if not solved:
		var l: float = p.distance_to(seal.at)
		if l < 3.4 and p.y < seal.at.y + 0.5:
			out.append(_seal_offer(l, hand))
	return out

func _offer(d: float, at: Vector2, text: String, act: Callable, more: Dictionary = {}) -> Dictionary:
	return {"dist": maxf(0.0, d - 0.6), "text": text, "act": act, "pos": _world(at)}.merged(more)

func _seal_offer(d: float, hand: Dictionary) -> Dictionary:
	if not hand.is_empty() and seal.orbs.has(hand.c) and not seal.orbs[hand.c]:
		return _offer(d, seal.at, tr("rift_put").format({"c": tr("rift_orb_" + hand.c)}), feed)
	if ready_to_open():
		var short: bool = Game.battery <= cost
		return _offer(d, seal.at, tr("rift_seal"), place.pay.bind(self), {"hold": cfg.hold.seal,
			"extra": tr("rift_seal_short" if short else "rift_seal_cost").format({"n": roundi(cost)}),
			"during": func(_delta: float, _k: float) -> void: seal.drink = 1.0})
	if not pillars.is_empty() and not song_done:
		return _offer(d, seal.at, tr("rift_listen"), play_melody)
	if hand.is_empty():      # la luz puesta hace falta en un pedestal: el sello la devuelve
		for c in seal.orbs:
			if seal.orbs[c] and stands.any(func(st): return st.takes == c):
				return _offer(d, seal.at, tr("rift_take").format({"c": tr("rift_orb_" + c)}), unfeed.bind(c), {"extra": tr("rift_seal_lacks").format({"c": tr("rift_orb_" + _lacks())})})
	return _offer(d, seal.at, tr("rift_seal"), Callable(), {"no": tr(missing())})

func _lacks() -> String:
	for c in seal.orbs:
		if not seal.orbs[c]:
			return c
	return ""

## Clave del texto que dice qué le falta al sello.
func missing() -> String:
	for c in seal.orbs:
		if not seal.orbs[c]:
			return "rift_need_orbs" if seal.orbs.size() > 1 else "rift_need_orb"
	if beams_in < int(def.seal.get("beams", 0)):
		return "rift_need_beam"
	return "rift_need_song" if def.seal.has("song") else "rift_need_path"

func take(st: Dictionary) -> void:
	place.carry(st.orb, st.node)
	st.orb = ""
	st.node = null
	Sfx.play("pop", -6.0, 1.2)
	for g in guards:
		g.wake()
	_refresh()

func put(st: Dictionary) -> void:
	_put(st, place.carried.c, place.carried.node)
	place.carried = {}
	Sfx.play("click", -4.0, 0.8)
	_refresh()

func feed() -> void:
	var c: String = place.carried.c
	seal.orbs[c] = true
	var o: Node3D = place.carried.node
	place.carried = {}
	o.reparent(self)
	seal.orb_nodes.append([c, o])
	var slot: Node3D = get_node("slot_" + c)
	create_tween().tween_property(o, "position", slot.position, 0.5).set_trans(Tween.TRANS_CUBIC)
	Sfx.play("harvest_stone", -6.0, 1.4)

func unfeed(c: String) -> void:
	for e in seal.orb_nodes.duplicate():
		if e[0] == c:
			seal.orb_nodes.erase(e)
			seal.orbs[c] = false
			place.carry(c, e[1])
			Sfx.play("pop", -6.0, 1.2)

func turn_dial() -> void:
	phase = "pink" if phase == "blue" else "blue"
	Sfx.play("click", -2.0, 0.7)
	Sfx.play("scan", -12.0, 1.3 if phase == "pink" else 1.0)
	for d in dials:
		place.fx_ring(_world(d.at, 0.4), Art.ORB[phase], 3.0)
	_refresh()

# ------------------------------------------------------------------ espejos
func _build_prisms() -> void:
	for e in def.get("emitters", []):
		var m := Art.model("rift_emitter")
		m.position = point(e.at)
		m.rotation.y = _yaw(_dir(int(e.dir)))
		add_child(m)
		emitters.append({"at": plane(e.at), "dir": _dir(int(e.dir)), "color": Art.PINK if emitters.size() % 2 else Art.BLUE, "beams": []})
		blocks.append(Vector3(plane(e.at).x, plane(e.at).y, 0.8))
	for q in def.get("prisms", []):
		var m := Art.model("rift_prism")
		m.position = point(q.at)
		add_child(m)
		m.rotation.y = _yaw(_dir(int(q.dir)))
		prisms.append({"at": plane(q.at), "d": int(q.dir), "node": m, "yaw": m.rotation.y})
		blocks.append(Vector3(plane(q.at).x, plane(q.at).y, 0.6))

func _dir(d: int) -> Vector2:
	var v: Vector2 = DIRS[posmod(d, 4)]
	return Vector2(v.x * flip, v.y)

## Giro para que el frente del modelo (-Z) mire hacia `d`.
func _yaw(d: Vector2) -> float:
	return atan2(-d.x, d.y)

func turn_prism(q: Dictionary) -> void:
	q.d = posmod(q.d + 1, 4)
	q.yaw += PI * 0.5 * flip
	create_tween().tween_property(q.node, "rotation:y", q.yaw, 0.18)
	Sfx.play("harvest_stone", -9.0, 1.2)
	_trace()

## Sigue cada rayo de espejo en espejo hasta que topa con algo. Sin `draw`, solo echa la cuenta.
func _trace(draw: bool = true) -> void:
	beams_in = 0
	for e in emitters:
		if draw:
			for b in e.beams:
				b.queue_free()
			e.beams.clear()
		var from: Vector2 = e.at
		var dir: Vector2 = e.dir
		var seen := []
		for hop in 14:
			var hit := _cast(from, dir)
			if draw:
				_beam(e, from, from + dir * hit.dist)
			if hit.what == "seal":
				beams_in += 1
			if hit.what != "prism" or hit.prism in seen:
				break
			var q: Dictionary = prisms[hit.prism]
			seen.append(hit.prism)
			var out := _dir(q.d)
			if out.dot(dir) < -0.5:
				break
			from = q.at
			dir = out

func _cast(from: Vector2, dir: Vector2) -> Dictionary:
	var best := {"what": "", "dist": 60.0, "prism": -1}
	var see := func(c: Vector2, r: float, what: String, i: int) -> void:
		var along := (c - from).dot(dir)
		if along > 0.3 and absf((c - from).cross(dir)) < r and along < best.dist:
			best.dist = along
			best.what = what
			best.prism = i
	for i in prisms.size():
		if prisms[i].at != from:
			see.call(prisms[i].at, 0.6, "prism", i)
	for b in def.get("blocks", []):
		see.call(plane(b), float(b[2]), "block", -1)
	for e in emitters:
		if e.at != from:
			see.call(e.at, 0.7, "block", -1)
	see.call(seal.at, 1.2, "seal", -1)
	if best.what == "":      # se pierde fuera de la isla
		best.dist = width if absf(dir.x) > 0.5 else length
	return best

func _beam(e: Dictionary, a: Vector2, b: Vector2) -> void:
	var l := a.distance_to(b)
	if l < 0.2:
		return
	var m := Art.inst(Art.beam_mesh(0.55, l), Art.mat("beam", {"color": e.color, "len": l}))
	m.position = _at(a, 1.35)
	m.rotation.y = _yaw((b - a) / l)
	add_child(m)
	e.beams.append(m)

# ------------------------------------------------------------------ losas
func _build_tiles() -> void:
	if not def.has("tiles"):
		return
	var t: Dictionary = def.tiles
	var cols := int(t.cols)
	var rows := int(t.rows)
	# Camino al azar: avanza de fila en fila y a veces se va de lado
	var c := rng.randi_range(1, cols - 2)
	var list: Array[Vector2i] = []
	for r in rows:
		list.append(Vector2i(c, r))
		if r > 0 and r < rows - 1 and rng.randf() < float(t.get("wander", 0.7)):
			var to := rng.randi_range(0, cols - 1)
			while c != to:
				c += signi(to - c)
				list.append(Vector2i(c, r))
	for cell in list:
		path[cell] = true
	var box := BoxMesh.new()
	box.size = Vector3(1.86, 0.5, 1.86)
	var m := Art.mat("tile", {"accent": accent})
	for r in rows:
		for k in cols:
			var n := Art.inst(box, m, true)
			n.position = _at(_tile_at(Vector2i(k, r)), -0.25)
			add_child(n)
			tiles[Vector2i(k, r)] = {"node": n, "lit": 0.0, "bad": 0.0, "mine": false}
	var a := plane([float(t.at[0]), float(t.at[1]) - 0.4])
	var b := plane([float(t.at[0]) + cols * 2.0, float(t.at[1]) + rows * 2.0 + 0.4])
	shapes.append({"k": "rect", "r": Rect2(Vector2(minf(a.x, b.x), a.y) + _origin(), (b - a).abs()), "y": position.y})

func _tile_at(c: Vector2i) -> Vector2:
	return plane([float(def.tiles.at[0]) + c.x * 2.0 + 1.0, float(def.tiles.at[1]) + c.y * 2.0 + 1.0])

func tile_of(p: Vector2) -> Vector2i:
	var t: Dictionary = def.tiles
	return Vector2i(floori((p.x * flip - float(t.at[0])) / 2.0), floori((p.y - float(t.at[1])) / 2.0))

func _tick_tiles(delta: float, p: Vector2) -> void:
	_show_t = maxf(0.0, _show_t - delta)
	var t: Dictionary = def.tiles
	if entered and not path_done:
		var c := tile_of(p)
		if p.y >= float(t.at[1]) + int(t.rows) * 2.0 + 0.3:
			path_done = true
			Sfx.play("done", -8.0, 1.2)
		elif tiles.has(c) and c != _last_tile:
			_last_tile = c
			if path.has(c):
				tiles[c].mine = true
				Sfx.play("step", -8.0, 1.3)
			else:
				_slip(c)
		elif p.y < float(t.at[1]):
			_last_tile = Vector2i(-1, -1)
	for c in tiles:
		var q: Dictionary = tiles[c]
		var good: bool = path.has(c)
		var want := 1.0 if good and (path_done or _show_t > 0.0 or q.mine) else 0.0
		if q.lit != want or q.bad > 0.0:
			q.lit = move_toward(q.lit, want, delta * 3.0)
			q.bad = maxf(0.0, q.bad - delta * 1.1)
			q.node.set_instance_shader_parameter("lit", q.lit)
			q.node.set_instance_shader_parameter("bad", q.bad)
			q.node.position.y = -0.25 - 0.5 * sin(clampf(q.bad, 0.0, 1.0) * PI)

## Losa equivocada: cede y RIKO vuelve a empezar. No cuesta batería, solo tiempo.
func _slip(c: Vector2i) -> void:
	tiles[c].bad = 1.0
	for k in tiles:
		tiles[k].mine = false
	_last_tile = Vector2i(-1, -1)
	_show_t = cfg.tiles.slip
	Sfx.play("deny", -4.0, 0.8)
	place.put_back(_world(plane([0, float(def.tiles.at[1]) - 2.0])))

## El pulso vuelve a enseñar el camino y deja ciegos a los vigías que alcanza.
func on_pulse(p: Vector2) -> void:
	if not tiles.is_empty() and not path_done:
		_show_t = cfg.tiles.again
	for g in guards:
		if g.at.distance_to(p) < 8.5:
			g.stun()

# ------------------------------------------------------------------ canción
const TONES := [1.0, 1.25, 1.5, 2.0]
const VOICES := [Color("5aa0ff"), Color("8dff9a"), Color("ffc25a"), Color("ff6fc4")]

func _build_song() -> void:
	for a in def.get("pillars", []):
		var i := pillars.size()
		var m := Art.model("rift_pillar", VOICES[i].lerp(Color.WHITE, 0.35))
		m.position = point(a)
		add_child(m)
		var g := Art.glow_disc(2.0, Color(VOICES[i], 0.0))
		g.position = point(a, 0.07)
		add_child(g)
		pillars.append({"at": plane(a), "node": m, "glow": g, "on": 0.0})
		blocks.append(Vector3(plane(a).x, plane(a).y, 0.7))
	if pillars.is_empty():
		return
	var last := -1
	for i in int(cfg.song.notes) + roundi(depth * float(cfg.song.deeper)):
		var n := rng.randi_range(0, pillars.size() - 1)
		if n == last:
			n = (n + 1) % pillars.size()
		melody.append(n)
		last = n

func play_melody() -> void:
	sung = 0
	_playing = -0.7
	_played = -1

func sing(i: int) -> void:
	if song_done:
		return
	_playing = -1.0
	_played = melody.size()
	_voice(i)
	if melody[sung] == i:
		sung += 1
		if sung == melody.size():
			song_done = true
			Sfx.play("done", -8.0, 1.2)
	else:
		Sfx.play("deny", -8.0)
		play_melody()

func _voice(i: int) -> void:
	pillars[i].on = 1.0
	Sfx.play("rift_note", -4.0, TONES[i])

func _tick_song(delta: float) -> void:
	if _played < melody.size() and not song_done and entered:
		_playing += delta
		var k := floori(_playing / float(cfg.song.beat))
		if k > _played:
			_played = k
			if k < melody.size():
				_voice(melody[k])
	for q in pillars:
		q.on = maxf(0.25 if song_done else 0.0, q.on - delta * 1.8)
		var m: StandardMaterial3D = q.glow.material_override
		m.albedo_color.a = q.on

# ------------------------------------------------------------------ peligros
func _build_sweep(s: Dictionary) -> void:
	var m := Art.model("rift_beacon")
	m.position = point(s.at)
	add_child(m)
	var out := {"at": plane(s.at), "len": float(s.len), "a": rng.randf() * TAU, "spin": float(s.get("spin", 1)) * flip, "arms": [], "node": m, "fade": 1.0}
	for i in int(s.arms):
		var b := Art.inst(Art.beam_mesh(1.0, 1.0), Art.mat("beam", {"color": Color(1.0, 0.24, 0.16)}))
		b.position = _at(out.at, 0.9)
		add_child(b)
		out.arms.append(b)
	sweeps.append(out)
	blocks.append(Vector3(out.at.x, out.at.y, 0.8))

func _tick_sweep(s: Dictionary, delta: float, p: Vector2) -> void:
	var speed: float = deg_to_rad(cfg.sweep.speed) * (1.0 + depth * float(cfg.guard.deeper))
	s.a += speed * s.spin * delta
	var n: int = s.arms.size()
	for i in n:
		var a: float = s.a + i * TAU / n
		var dir := Vector2(cos(a), sin(a))
		var reach := clear_run(s.at, dir, s.len)
		var b: MeshInstance3D = s.arms[i]
		b.rotation.y = _yaw(dir)
		b.scale = Vector3(float(cfg.sweep.width) * 1.6, 1.0, reach)
		b.material_override.set_shader_parameter("len", reach)
		var rel: Vector2 = p - s.at
		var along := rel.dot(dir)
		if along > 0.5 and along < reach and absf(rel.cross(dir)) < float(cfg.sweep.width):
			hurt(_world(s.at, 1.2))

## Metros libres de columnas desde `from` hacia `dir`, hasta `most`.
func clear_run(from: Vector2, dir: Vector2, most: float) -> float:
	var best := most
	for b in def.get("blocks", []):
		var c := plane(b)
		var along := (c - from).dot(dir)
		var off := absf((c - from).cross(dir))
		if along > 0.0 and off < float(b[2]):
			best = minf(best, along - sqrt(float(b[2]) * float(b[2]) - off * off))
	return maxf(best, 0.1)

func _tick_waves(delta: float, p: Vector2) -> void:
	var w: Dictionary = cfg.wave
	var quick: float = float(def.waves.get("quick", 1.0)) * (1.0 + depth * float(cfg.guard.deeper))
	_wave_t -= delta * quick
	if _wave_t <= 0.0:
		_wave_t = w.every
		var gaps: Array = def.waves.gaps
		_new_wall(float(gaps[_wave_n % gaps.size()]) * flip)
		_wave_n += 1
	for q in walls.duplicate():
		q.v -= float(w.speed) * quick * delta
		if q.v < 0.4:
			q.node.queue_free()
			walls.erase(q)
			continue
		q.node.position.z = -q.v
		var k := clampf(minf(length - 2.0 - q.v, q.v) * 0.8, 0.0, 1.0)
		for part in q.node.get_children():
			part.material_override.set_shader_parameter("power", k)
		if absf(p.y - q.v) < 0.45 and absf(p.x - q.gap) > float(w.gap) * 0.5 - 0.25 and k > 0.4:
			hurt(_world(Vector2(p.x, q.v + 1.0), 1.0))

func _new_wall(gap: float) -> void:
	var root := Node3D.new()
	var half := width * 0.5
	var g := float(cfg.wave.gap) * 0.5
	for side in [[-half, gap - g], [gap + g, half]]:
		var w: float = side[1] - side[0]
		if w < 0.2:
			continue
		var c := Art.inst(Art.curtain_mesh(w, 1.9), Art.mat("beam", {"color": Color(1.0, 0.26, 0.2), "solid": 1.0, "len": w}))
		c.position.x = (side[0] + side[1]) * 0.5
		root.add_child(c)
	add_child(root)
	root.position = Vector3(0, 0.02, -(length - 2.2))
	walls.append({"v": length - 2.2, "gap": gap, "node": root})
	Sfx.play("zap", -20.0, 0.6)

func _fade_dangers(delta: float) -> void:
	for s in sweeps:
		if not entered:
			continue
		s.fade = maxf(0.0, s.fade - delta * 1.5)
		for b in s.arms:
			b.material_override.set_shader_parameter("power", s.fade)
			b.visible = s.fade > 0.0
	if not walls.is_empty() and (solved or hits >= max_hits):
		for q in walls:
			q.node.queue_free()
		walls.clear()

# ------------------------------------------------------------------ guía
## Dónde está lo siguiente que hay que hacer, para «Guíame»: [texto, punto].
func hint() -> Array:
	if ready_to_open():
		return ["gd_rift_seal", _world(seal.at)]
	if not place.carried.is_empty():
		var c: String = place.carried.c
		if seal.orbs.has(c):
			return ["gd_rift_bring", _world(seal.at)]
		for st in stands:
			if st.takes == c:
				return ["gd_rift_bring", _world(st.at)]
	if beams_in < int(def.seal.get("beams", 0)):
		return ["gd_rift_prisms", _world(prisms[0].at)]
	if not pillars.is_empty() and not song_done:
		return ["gd_rift_song", _world(pillars[melody[sung]].at)]
	if not tiles.is_empty() and not path_done:
		return ["gd_rift_tiles", _world(Vector2(0, float(def.tiles.at[1]) - 1.0))]
	for st in stands:
		if st.orb != "" and st.takes == "":
			return ["gd_rift_orb", _world(st.at)]
	return ["gd_rift_seal", _world(seal.at)]
