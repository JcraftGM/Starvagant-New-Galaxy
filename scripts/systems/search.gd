extends GameSystem
## Las piezas del Errante se buscan. El escáner no da un punto sino un rumbo: un cono. Dos
## lecturas desde sitios distintos se cruzan, y dentro de la zona el rastro (frío, tibio,
## caliente) lleva hasta la pieza. Allí espera un reto corto que enseña lo que esa pieza va a
## desbloquear: cada uno es un archivo de scripts/systems/search/.
## Los núcleos, los ecos y los fragmentos se buscan igual, sin reto. En modo guiado (Opciones)
## vuelve la flecha exacta. Reglas y decisiones: docs/mecanicas/search.md.

const Ground := preload("res://scripts/systems/search/ground.gd")
const Trail := preload("res://scripts/systems/search/trail.gd")
const Gauge := preload("res://scripts/systems/search/gauge.gd")
const Task := preload("res://scripts/systems/search/task.gd")
const TASKS := {
	"reactor": preload("res://scripts/systems/search/reactor.gd"),
	"antenna": preload("res://scripts/systems/search/antenna.gd"),
	"landing_gear": preload("res://scripts/systems/search/gear.gd"),
	"heat_shield": preload("res://scripts/systems/search/shield.gd"),
	"wing": preload("res://scripts/systems/search/wing.gd"),
	"jump_engine": preload("res://scripts/systems/search/engine.gd"),
}
const KINDS := ["part", "core", "echo", "shard"]
const EDGE := 70.0               # el escáner no busca más allá: ahí no hay nada escondido

var gauge: PanelContainer
var tasks := {}                  # pieza -> su reto
var _t := 0.0
var _target := {}                # lo que se está buscando ahora
var _dist := INF                 # metros hasta ello
var _seen_dist := INF            # la última distancia comparada, para saber si se acerca
var _trend := 0
var _trend_t := 0.0
var _ping := 0.0
var _on_trail := ""              # rastro en el que ya ha entrado
var _trails := {}                # id -> marcas del suelo
var _cone: MeshInstance3D
var _cone_t := 0.0
var _zones := {}                 # id -> zona calculada
var _next := {}                  # id -> punto que propone la guía
var _wanted := ["", 0.0]         # lo que pide la guía y cuándo lo pidió
var _solids: Array = []
var _bot := {}

# ------------------------------------------------------------------ vida
func provides() -> Array:
	return ["move_speed"]

func sites(taken: Array) -> Array:
	var out := []
	for part in TASKS:
		var f: Dictionary = world.feature("part_" + part)
		if f.is_empty():
			continue
		var t: Task = TASKS[part].new()
		t.create(self, f)
		# Una pieza que ya se recogió antes de que existieran los retos no necesita sitio
		if not gone(f) or here.get("sites", {}).keys().any(func(k): return k.begins_with(part)):
			out.append_array(t.sites(taken + out.map(func(e): return e.pos)))
		if gone(f):
			t.free()
		else:
			tasks[part] = t
	return out

func setup() -> void:
	gauge = Gauge.new()
	world.hud.root.add_child(gauge)
	world.hud.place(gauge, Control.PRESET_CENTER_TOP, 14)
	gauge.grow_horizontal = Control.GROW_DIRECTION_BOTH
	for part in tasks:
		add_child(tasks[part])
		tasks[part].setup()
	Events.phase_changed.connect(func(p): for t in tasks.values(): t.on_phase(p))

func tick(delta: float) -> void:
	var me := _me()
	_t -= delta
	if _t <= 0.0:
		_t = 0.25
		_look(me)
	_fade_cone(delta)
	for part in tasks.keys():
		var t: Task = tasks[part]
		if gone(t.f):
			tasks.erase(part)
			t.finish()
			continue
		t.run(delta, me)
	_follow_trail(delta, me)

## Cada cuarto de segundo: qué se busca, qué se acaba de ver y qué marcas hay cerca.
func _look(me: Vector2) -> void:
	_target = current()
	_dist = distance(_target, me) if not _target.is_empty() else INF
	for f in world.features:
		if gone(f):
			_drop_trail(f.id)
			continue
		var d := distance(f, me)
		if d < cfg.sight and not seen(f):
			_discover(f)
		if d < 100.0 and not exact(f):
			if not _trails.has(f.id) and world.chunks.has(world.chunk_of(Vector3(f.pos.x, 0, f.pos.y))):
				var tr_ := Trail.new()
				add_child(tr_)
				tr_.setup(f, cfg.marks, color_of(f), hash([world.gen.seed_value, f.id]))
				_trails[f.id] = tr_
		elif d > 130.0:
			_drop_trail(f.id)
	for id in _trails:
		_trails[id].dim(trailing() and id != _target.id)
	if world.hud != null and Game.has_flag("radar"):
		_radar_readings()

func _drop_trail(fid: String) -> void:
	if _trails.has(fid):
		_trails[fid].queue_free()
		_trails.erase(fid)

func _discover(f: Dictionary) -> void:
	var sought: bool = f.id == _target.get("id", "")
	here.get_or_add("seen", {})[f.id] = true
	if sought and not exact(f):
		state["found"] = int(state.get("found", 0)) + 1
		Sfx.play("search_ping", -6.0, 1.8)
		Events.tutorial_event.emit("search:found")
	if tasks.has(f.get("part", "")):
		tasks[f.part].on_seen()

## Lo que ponen los retos y no se atraviesa, en la lista común del mundo.
func solids_changed() -> void:
	for v in _solids:
		world.solids.erase(v)
	_solids.clear()
	for t: Task in tasks.values():
		_solids.append_array(t.solids)
	for v in _solids:
		world.solids.append(v)

# ------------------------------------------------------------------ preguntas
func _me() -> Vector2:
	var p: Vector3 = world.player.global_position
	return Vector2(p.x, p.z)

func gone(f: Dictionary) -> bool:
	return Game.planet_state().harvested.has(f.id)

func seen(f: Dictionary) -> bool:
	return here.get("seen", {}).has(f.id)

static func guided() -> bool:
	return Loc.get_setting("general", "search", "cones") == "guided"

## ¿La flecha del escáner va directa? En modo guiado siempre; si no, solo con las dos primeras
## piezas, que son las que enseñan a escanear.
func exact(f: Dictionary) -> bool:
	return guided() or f.get("part", "") in cfg.exact

## ¿Se dibuja su sitio en el mapa y el radar? Lo ya visto, siempre; en modo guiado, además, todas
## las piezas en cuanto hay Radar.
func pinned(f: Dictionary) -> bool:
	return not gone(f) and (seen(f) or (guided() and f.kind == "part" and Game.has_flag("radar")))

func color_of(f: Dictionary) -> Color:
	return UiTheme.GOLD if f.get("kind", "") == "part" else UiTheme.CYAN

func name_of(f: Dictionary) -> String:
	return tr(f.id) if f.kind == "part" else tr("thing_" + f.kind)

## Metros hasta algo escondido (el Motor de salto cuenta desde el más cercano de sus cráteres).
func distance(f: Dictionary, p: Vector2) -> float:
	var t = tasks.get(f.get("part", ""))
	return t.distance(p) if t != null else f.pos.distance_to(p)

## Cuánto brilla lo que rodea a una pieza (0 apagado, 1 del todo). Lo pregunta part_marker.gd.
func glow(fid: String) -> float:
	var f: Dictionary = world.feature(fid)
	if f.is_empty() or world.player == null:
		return 1.0
	var t = tasks.get(f.part)
	var k: float = t.glow() if t != null else 1.0
	if exact(f):
		return k
	return k * clampf(inverse_lerp(cfg.glow[1], cfg.glow[0], f.pos.distance_to(_me())), 0.0, 1.0)

# ------------------------------------------------------------------ qué se busca
## Lo que toca encontrar ahora: lo que pide la misión o, sin misión, lo último que se escaneó.
func current() -> Dictionary:
	var kind := Quests.scan_target_kind()
	if kind != "":
		return pick(kind)
	var f: Dictionary = world.feature(here.get("aim", ""))
	return {} if f.is_empty() or gone(f) else f

## A quién apunta el escáner. No cambia de objetivo a mitad de búsqueda, salvo que aparezca otro
## del mismo tipo mucho más a mano.
func pick(kind: String) -> Dictionary:
	var me := _me()
	var near := {}
	var bd := INF
	for f in world.features:
		if gone(f) or not f.kind in KINDS or (kind != "" and f.kind != kind):
			continue
		# El escáner básico solo encuentra la siguiente pieza de la historia
		if f.kind == "part" and not Game.has_upgrade("scanner") and not Quests.is_next_part(f.part):
			continue
		if f.id == _wanted[0] and Time.get_ticks_msec() - _wanted[1] < 4000 and f.kind == "part":
			return f
		var d := distance(f, me)
		if d < bd:
			bd = d
			near = f
	return _keep(near, me)

## Sigue con lo que ya tenía lecturas, si vale lo mismo que `f`.
func _keep(f: Dictionary, me: Vector2) -> Dictionary:
	if f.is_empty():
		return f
	var old: Dictionary = world.feature(here.get("aims", {}).get(f.kind, ""))
	if old.is_empty() or old.id == f.id or gone(old) or bearings(old.id).is_empty():
		return f
	var d := distance(f, me)
	return f if d < cfg.trail and d < distance(old, me) else old

# ------------------------------------------------------------------ lecturas
## Rumbos tomados hacia algo: [x, z, ángulo, medio cono en grados y, si no lo
## tomó RIKO, "radar" o "antenna"].
func bearings(fid: String) -> Array:
	return here.get("bear", {}).get(fid, [])

## Escanear (tecla F). La energía y la espera las pone robot.gd.
func scan() -> void:
	var f := pick(Quests.scan_target_kind())
	if f.is_empty():
		Events.toast.emit(tr("toast_scan_nothing"), Color(0.7, 0.9, 1))
		return
	here["aim"] = f.id
	here.get_or_add("aims", {})[f.kind] = f.id
	_target = f
	var me := _me()
	var d := distance(f, me)
	if exact(f) or seen(f):
		var t = tasks.get(f.get("part", ""))
		world.hud.show_scan(f.merged({"pos": t.aim()}, true) if t != null else f, d)
		return
	if d < cfg.trail:
		# Demasiado cerca para un rumbo: el escáner enciende las marcas del suelo
		if _trails.has(f.id):
			_trails[f.id].light_up(d)
		Events.toast.emit(tr("search_close").format({"x": name_of(f)}), color_of(f))
		return
	_report(f, read(f, me, _half(me)))

## Medio cono en grados: desde una meseta se afina más.
func _half(p: Vector2) -> float:
	return (cfg.fine if on_height(p) else cfg.cone) * 0.5

func on_height(p: Vector2) -> bool:
	return world.gen.biome(p.x, p.y) == "highland"

## Toma un rumbo desde `from`. El cono siempre contiene lo que se busca, pero no lo centra: el
## desvío depende del sitio, así que repetir sin moverse no da más información.
func read(f: Dictionary, from: Vector2, half: float, by := "") -> Dictionary:
	var list: Array = here.get_or_add("bear", {}).get_or_add(f.id, [])
	var cell := Vector2i((from / cfg.cell).floor())
	var off: float = lerpf(-1.0, 1.0, fposmod(hash([world.gen.seed_value, f.id, cell.x, cell.y]) / 9973.0, 1.0)) * cfg.scatter
	var a: float = (f.pos - from).angle() + deg_to_rad(half) * off
	var now := [from.x, from.y, a, half]
	if by != "":
		now.append(by)
	var again := false
	for i in list.size():
		var b: Array = list[i]
		if (b.size() > 4) == (by != "") and Vector2(b[0], b[1]).distance_to(from) < cfg.apart:
			again = true
			if half <= b[3]:
				list[i] = now
			break
	if not again:
		list.append(now)
		var mine := list.filter(func(b): return b.size() < 5)
		if mine.size() > int(cfg.keep):
			list.erase(mine[0])
	_zones.erase(f.id)
	_next.erase(f.id)
	return {"again": again, "bearing": now, "n": list.size()}

func _report(f: Dictionary, r: Dictionary) -> void:
	var b: Array = r.bearing
	_show_cone(b, color_of(f))
	state["readings"] = int(state.get("readings", 0)) + 1
	Events.tutorial_event.emit("search:read")
	var z := zone(f)
	var text := "search_first"
	if r.again:
		text = "search_again"
	elif r.n > 1:
		text = "search_crossed"
		state["crossed"] = int(state.get("crossed", 0)) + 1
		Events.tutorial_event.emit("search:cross")
	Events.toast.emit(tr(text).format({"x": name_of(f), "m": rounded(z.side), "d": int(cfg.apart)}), color_of(f))

static func rounded(m: float) -> int:
	return maxi(10, int(round(m / 10.0)) * 10)

## Con el Radar en marcha, cada pieza que falta tiene ya un rumbo fino tomado desde él.
func _radar_readings() -> void:
	var r: Node = world.colony.find_one("radar")
	if r == null:
		return
	var from := Vector2(r.global_position.x, r.global_position.z)
	for f in world.features:
		if f.kind == "part" and not gone(f) and not exact(f) and not bearings(f.id).any(func(b): return b.size() > 4 and b[4] == "radar"):
			if f.pos.distance_to(from) > cfg.trail:
				read(f, from, cfg.fine * 0.5, "radar")

## Dónde puede estar, cruzando todos los conos: {poly, side (metros), c (centro)}.
func zone(f: Dictionary) -> Dictionary:
	if not _zones.has(f.id):
		var lim: float = world.gen.half - EDGE
		var poly := PackedVector2Array([Vector2(-lim, -lim), Vector2(lim, -lim), Vector2(lim, lim), Vector2(-lim, lim)])
		for b in bearings(f.id):
			var best := PackedVector2Array()
			for p in Geometry2D.intersect_polygons(poly, wedge(b, cfg.trail * 0.8)):
				if area(p) > area(best):
					best = p
			if best.size() > 2:
				poly = best
		_zones[f.id] = {"poly": poly, "side": sqrt(area(poly)), "c": _center(poly)}
	return _zones[f.id]

## El cono de una lectura como polígono. Empieza a `from` metros: más cerca ya habría rastro.
static func wedge(b: Array, from: float, to: float = 1500.0) -> PackedVector2Array:
	var o := Vector2(b[0], b[1])
	var h := deg_to_rad(b[3])
	var l := Vector2.from_angle(b[2] - h)
	var r := Vector2.from_angle(b[2] + h)
	return PackedVector2Array([o + l * from, o + l * to, o + r * to, o + r * from])

static func area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return absf(s) * 0.5

static func _center(p: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	var s := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		var k := p[i].cross(q)
		s += k
		c += (p[i] + q) * k
	return c / (3.0 * s) if absf(s) > 0.01 else (p[0] if p.size() > 0 else Vector2.ZERO)

# ------------------------------------------------------------------ lo que se ve
func _show_cone(b: Array, color: Color) -> void:
	if _cone != null:
		_cone.queue_free()
	_cone = Ground.cone(Vector2(b[0], b[1]), b[2], deg_to_rad(b[3]), 1.5, 62.0, color)
	add_child(_cone)
	_cone_t = cfg.show_guide if world.hud.tutorial.guide_visible() else cfg.show

func _fade_cone(delta: float) -> void:
	if _cone == null:
		return
	_cone_t -= delta
	_cone.material_override.set_shader_parameter("strength", clampf(_cone_t / 2.0, 0.0, 1.0))
	if _cone_t <= 0.0:
		_cone.queue_free()
		_cone = null

## 0 = al borde del rastro, 1 = encima.
func heat(d: float) -> float:
	return clampf(1.0 - (d - cfg.sight * 0.5) / (cfg.trail - cfg.sight * 0.5), 0.0, 1.0)

func heat_word(d: float) -> String:
	return "hot" if d < cfg.hot + 4.0 else ("warm" if d < cfg.warm else "cold")

func trailing() -> bool:
	return not _target.is_empty() and _dist < cfg.trail and not exact(_target) and not seen(_target)

func _follow_trail(delta: float, me: Vector2) -> void:
	if not trailing() or world.interior != null:
		_seen_dist = INF
		return
	var d := distance(_target, me)
	if _on_trail != _target.id:
		_on_trail = _target.id
		Events.tutorial_event.emit("search:trail")
	_trend_t -= delta
	if _trend_t <= 0.0:
		_trend_t = 0.35
		_trend = 0 if _seen_dist == INF or absf(d - _seen_dist) < 0.5 else (1 if d < _seen_dist else -1)
		_seen_dist = d
	gauge.show_value(name_of(_target), tr("search_" + heat_word(d)), heat(d), [heat(cfg.warm), heat(cfg.hot + 4.0)], _trend)
	_ping -= delta * (1.0 if world.player.velocity.length() > 0.5 or world.player.driving else 0.25)
	if _ping <= 0.0:
		var k := heat(d)
		_ping = lerpf(cfg.ping[0], cfg.ping[1], k)
		Sfx.play("search_ping", lerpf(-15.0, -8.0, k), lerpf(0.8, 1.5, k))

func draw_map(map: Control) -> void:
	var o: Control = map.overlay
	var font := UiTheme.font()
	var lim: float = world.gen.half
	var box := PackedVector2Array([Vector2(-lim, -lim), Vector2(lim, -lim), Vector2(lim, lim), Vector2(-lim, lim)])
	var to := func(p: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for v in p:
			out.append(map._to_map(v))
		return out
	for f in world.features:
		if gone(f):
			continue
		if pinned(f):
			if f.kind != "part":
				o.draw_circle(map._to_map(f.pos), 4.0, UiTheme.CYAN)
			continue
		var list := bearings(f.id)
		if list.is_empty() or (f.kind != "part" and f.id != _target.get("id", "")):
			continue
		var main: bool = f.id == _target.get("id", "")
		var c := color_of(f)
		var n := 0
		for b in list:
			for p in Geometry2D.intersect_polygons(box, wedge(b, 0.5)):
				var q: PackedVector2Array = to.call(p)
				_fill(o, q, Color(c, 0.18 if main else 0.05))
				q.append(q[0])
				if main:
					o.draw_polyline(q, Color(0.03, 0.07, 0.08, 0.45), 3.0, true)
				o.draw_polyline(q, Color(c, 0.8 if main else 0.2), 1.2, true)
			if main:
				n += 1
				var at: Vector2 = map._to_map(Vector2(b[0], b[1]))
				o.draw_circle(at, 8.0, Color(0.03, 0.07, 0.08, 0.9))
				o.draw_arc(at, 8.0, 0, TAU, 20, c, 1.5, true)
				o.draw_string(font, at + Vector2(-8, 4.5), str(n), HORIZONTAL_ALIGNMENT_CENTER, 16, 12, c)
		var z := zone(f)
		var tag: Vector2 = map._to_map(z.c)
		if main and list.size() > 1:
			var q: PackedVector2Array = to.call(z.poly)
			for v in q:
				tag.y = minf(tag.y, v.y)      # el rótulo, por encima de la zona
			_fill(o, q, Color(c, 0.45))
			q.append(q[0])
			o.draw_polyline(q, Color(0.03, 0.07, 0.08, 0.7), 5.0, true)
			o.draw_polyline(q, c, 2.5, true)
		var label := name_of(f)
		if main and list.size() > 1:
			label += "  ~%d m" % rounded(z.side)
		if main or f.kind == "part":
			o.draw_string_outline(font, tag + Vector2(-90, -10), label, HORIZONTAL_ALIGNMENT_CENTER, 180, 13, 4, Color(0, 0, 0, 0.8))
			o.draw_string(font, tag + Vector2(-90, -10), label, HORIZONTAL_ALIGNMENT_CENTER, 180, 13, c if main else Color(c, 0.7))
	for t in tasks.values():
		t.draw_map(map)

## Rellena un polígono, si se puede: un recorte casi sin área no tiene triángulos y Godot protesta.
static func _fill(on: Control, q: PackedVector2Array, c: Color) -> void:
	if not Geometry2D.triangulate_polygon(q).is_empty():
		on.draw_colored_polygon(q, c)

func map_legend() -> Array:
	return [[Color(UiTheme.GOLD, 0.5), "search_map_zone"]] if not here.get("bear", {}).is_empty() else []

func draw_radar(hud: Node, at: Callable) -> void:
	var c: Vector2 = hud.radar.size * 0.5
	for f in world.features:
		if f.kind != "part" and pinned(f):
			hud.radar.draw_circle(at.call(Vector3(f.pos.x, 0, f.pos.y)), 3.0, UiTheme.CYAN)
	for t in tasks.values():
		t.draw_radar(hud, at)
	if _target.is_empty() or exact(_target) or seen(_target):
		return
	var list := bearings(_target.id)
	if list.is_empty():
		return
	# Lo que cabe en el radar, recortado a su círculo
	var me := _me()
	var disc := PackedVector2Array()
	for i in 40:
		disc.append(me + Vector2.from_angle(i * TAU / 40.0) * hud.RADAR_RANGE * 0.94)
	var col := color_of(_target)
	var draw := func(poly: PackedVector2Array, fill: float, line: float) -> void:
		for p in Geometry2D.intersect_polygons(disc, poly):
			var q := PackedVector2Array()
			for v in p:
				q.append(at.call(Vector3(v.x, world.player.global_position.y, v.y)))
			_fill(hud.radar, q, Color(col, fill))
			q.append(q[0])
			hud.radar.draw_polyline(q, Color(col, line), 1.0, true)
	for b in list:
		draw.call(wedge(b, 0.5), 0.12, 0.35)
	var z := zone(_target)
	if list.size() > 1:
		draw.call(z.poly, 0.3, 0.9)
	if not Geometry2D.is_point_in_polygon(me, z.poly) and _dist > cfg.trail:
		# Hacia dónde queda la zona cuando no se ve
		var p: Vector2 = at.call(Vector3(z.c.x, world.player.global_position.y, z.c.y))
		var u := (p - c).normalized()
		hud.radar.draw_colored_polygon(PackedVector2Array([p + u * 3.0, p - u * 6.0 + u.orthogonal() * 5.0, p - u * 6.0 - u.orthogonal() * 5.0]), col)

# ------------------------------------------------------------------ lo que se reparte entre los retos
func interaction(pos: Vector3, facing: Vector3) -> Dictionary:
	var best := {}
	for t: Task in tasks.values():
		if t.awake():
			var a := t.interaction(Vector2(pos.x, pos.z), facing)
			if not a.is_empty() and (best.is_empty() or a.dist < best.dist):
				best = a
	return best

func mult(what: String, who: Variant) -> float:
	var m := 1.0
	for t: Task in tasks.values():
		if t.awake():
			m *= t.mult(what, who)
	return m

func lights(pos: Vector3) -> bool:
	return tasks.values().any(func(t): return t.awake() and t.lights(Vector2(pos.x, pos.z)))

func on_pulse(from: Vector3) -> void:
	for t: Task in tasks.values():
		if t.awake():
			t.on_pulse(Vector2(from.x, from.z))

func grid_sources() -> Array:
	var out := []
	for t: Task in tasks.values():
		if t.awake():
			out.append_array(t.grid_sources())
	return out

func own_grid(b: Node) -> bool:
	return tasks.values().any(func(t): return t.own_grid(b))

func building_status(b: Node) -> String:
	for t: Task in tasks.values():
		var s := t.building_status(b)
		if s != "":
			return s
	return ""

# ------------------------------------------------------------------ guía
func guide_spot(f: Dictionary, guide: RefCounted) -> Dictionary:
	if not f.kind in KINDS:
		return {}
	var me := _me()
	if f.kind == "part":
		_wanted = [f.id, Time.get_ticks_msec()]
	else:
		f = _keep(f, me)
	var x: String = guide._a(f.id if f.kind == "part" else "thing_" + f.kind)
	var d := distance(f, me)
	var t = tasks.get(f.get("part", ""))
	if seen(f):
		if t != null and not t.done():
			var s: Dictionary = t.guide(guide)
			if not s.is_empty():
				return s.merged({"scan": f.kind})
		if d >= guide.SIGHT or (t != null and not t.done()):
			var p := ground(f.pos)
			return guide._step("grab:" + f.id, "gd_go", {"x": x}, {"pos": p, "name": name_of(f), "walk": x, "scan": f.kind, "ring": f.kind != "part", "size": 2.0})
		return {}
	if exact(f):
		return {}
	if d < cfg.trail:
		return guide._step("trail:" + f.id, "gd_trail", {"x": x}, {"scan": f.kind, "hint": tr("gd_h_trail")})
	var list := bearings(f.id)
	var again := {"scan": f.kind, "keys": "F", "action": "scan"}
	if list.is_empty():
		return guide._step("scan:" + f.id, "gd_scan", {"x": x}, again.merged({"hint": tr("gd_h_bearing")}))
	# Con un solo rumbo, hay que cruzarlo desde otro sitio; con dos, ir a la zona y afinar
	var here_read := list.any(func(b): return b.size() < 5 and Vector2(b[0], b[1]).distance_to(me) < cfg.apart * 0.5)
	var go := next_point(f, me)
	if go.arrived and not here_read:
		return guide._step("scan:" + f.id, "gd_scan_again", {"x": x}, again.merged({"hint": tr("gd_h_cross")}))
	var key := "gd_cross" if go.why == "cross" else "gd_zone"
	return guide._step("site:%s:%s" % [go.why, f.id], key, {"x": x, "m": rounded(zone(f).side)},
		{"pos": ground(go.pos), "name": tr("search_spot_" + go.why), "scan": f.kind, "hint": tr("gd_h_cross" if go.why == "cross" else "gd_h_zone"), "size": 2.0})

## Punto al que conviene ir ahora: {pos, why: cross | zone, arrived}. Se recuerda hasta llegar o
## hasta que haya otra lectura, para que la guía no baile.
func next_point(f: Dictionary, me: Vector2) -> Dictionary:
	var list := bearings(f.id)
	if not _next.has(f.id):
		var why := "cross" if list.size() == 1 else "zone"
		var p: Vector2
		if why == "cross":
			p = _crossing(list[0], me)
		else:
			p = zone(f).c
			var last: Array = list[-1]
			if p.distance_to(me) < 20.0:
				# Ya en el centro y sin rastro: seguir el último rumbo
				p = me + Vector2.from_angle(last[2]) * 48.0
		_next[f.id] = {"pos": _dry(p), "why": why}
	var n: Dictionary = _next[f.id]
	var arrived: bool = n.pos.distance_to(me) < 15.0
	return {"pos": n.pos, "why": n.why, "arrived": arrived}

## Buen sitio para cruzar un rumbo: en diagonal, para avanzar y abrir ángulo a la vez, y si la
## hay, en una meseta. En la simulación, 100 m a unos 45° no alargan el camino.
func _crossing(b: Array, me: Vector2) -> Vector2:
	var o := Vector2(b[0], b[1])
	var best := me
	var bs := -INF
	for i in 48:
		var u := Vector2.from_angle(i * TAU / 24.0)
		var p: Vector2 = o + u * float(cfg.cross[0] if i < 24 else cfg.cross[1])
		if not _open(p):
			continue
		var s := -absf(absf(rad_to_deg(u.angle_to(Vector2.from_angle(b[2])))) - 48.0) - p.distance_to(me) * 0.1
		s += 25.0 if on_height(p) else 0.0
		if s > bs:
			bs = s
			best = p
	return best

func _open(p: Vector2) -> bool:
	var lim: float = world.gen.half - 40.0
	return absf(p.x) < lim and absf(p.y) < lim and world.gen.height(p.x, p.y) > world.gen.water + 0.3

func _dry(p: Vector2) -> Vector2:
	var lim: float = world.gen.half - 45.0
	p = p.clamp(-Vector2.ONE * lim, Vector2.ONE * lim)
	for i in 60:
		var q := p + Vector2.from_angle(i * 2.4) * i * 1.5
		if _open(q):
			return q
	return p

## Condiciones de las lecciones: sys:search:<cond>.
func check(cond: String) -> bool:
	match cond:
		"bearing": return not _target.is_empty() and not exact(_target) and not seen(_target) and not bearings(_target.id).is_empty()
		"crossed": return int(state.get("crossed", 0)) > 0
		"trail": return trailing()
		"found": return int(state.get("found", 0)) > 0
	if cond.begins_with("task:"):
		var t = tasks.get(cond.substr(5))
		return t != null and not t.done() and seen(t.f) and t.distance(_me()) < cfg.sight + 6.0
	if cond.begins_with("done:"):
		var part := cond.substr(5)
		return part in Game.parts_found or (tasks.has(part) and tasks[part].done())
	return false

# ------------------------------------------------------------------ jugador automático
func bot_step(step: Dictionary, bot: Node) -> bool:
	var kind: String = step.sig.get_slice(":", 0)
	if kind == "trail":
		if not _target.is_empty():
			_sniff(bot)
		return true
	for t: Task in tasks.values():
		if t.bot(step, bot):
			return true
	return false

## Seguir el rastro como una persona: mientras se caliente, recto; si se enfría, girar.
func _sniff(bot: Node) -> void:
	var me := _me()
	var d := distance(_target, me)
	var now := Time.get_ticks_msec()
	if _bot.get("id", "") != _target.get("id", "") or _bot.get("seen", 0) < Engine.get_physics_frames() - 60:
		_bot = {"id": _target.get("id", ""), "a": randf() * TAU, "d": d, "left": 1.0, "p": me, "now": now}
	_bot["seen"] = Engine.get_physics_frames()
	_bot.left -= bot._dt
	if _bot.left <= 0.0:
		var gain: float = _bot.d - d
		if gain < 1.0:
			_bot.a += (2.2 if gain < -1.0 else 1.3) * (1.0 if randf() < 0.7 else -1.0)
		elif gain < 4.0:
			_bot.a += 0.5 * (1.0 if randf() < 0.5 else -1.0)
		_bot.d = d
		_bot.left = 0.8
	var to := me + Vector2.from_angle(_bot.a) * 5.0
	bot._go(ground(to), 0.5)
