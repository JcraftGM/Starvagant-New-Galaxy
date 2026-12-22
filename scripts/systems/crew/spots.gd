extends Node3D
## Los sitios que abre cada talento: dónde caen en el planeta, su recuerdo con la partida y lo que
## ofrecen con la tecla E. Qué es y qué hace cada uno: spot.gd. Los números, en data/systems/crew.json.

const Spot := preload("res://scripts/systems/crew/spot.gd")
const COLOR := Color("ffb066")
const ISLET_REACH := 32.0     # lo más lejos que puede quedar la orilla del centro de un islote

var crew: GameSystem
var list: Array = []
var _made := {}                # «clase:n» -> sitio de world.sites
var _near_t := 0.0

## Lo que recuerda la partida de este planeta: clave -> {kind, st, seen, share, at, sx, sz…}.
func _mem() -> Dictionary:
	return crew.here.get_or_add("spots", {})

# ------------------------------------------------------------------ dónde caen
func sites(taken: Array) -> Array:
	var out := []
	var busy := taken.duplicate()
	for key in crew.cfg.spots.get(Game.planet_id, []):
		var kind: String = key.get_slice(":", 0)
		var mem: Dictionary = _mem().get_or_add(key, {"kind": kind, "st": 0})
		if kind in ["islet", "roots"] and not mem.has("sx") and mem.kind == kind and not _find_islet(key, mem, busy):
			mem.kind = "nest" if kind == "islet" else "garden"      # aquí no hay agua que cruzar
		var def: Dictionary = crew.cfg.kinds[mem.kind]
		var s: Dictionary = crew.place(key, def.r, def.rule, busy)
		busy.append(s.pos)
		s["bare"] = def.r * 0.6
		out.append(s)
		_made[key] = s
		if mem.has("sx"):
			var shore := {"id": key + "/b", "pos": Vector2(mem.sx, mem.sz), "r": 2.5, "flat": false, "bare": 1.5}
			busy.append(shore.pos)
			out.append(shore)
		if def.has("exit"):
			var e: Dictionary = crew.place(key + "/b", def.r, def.exit.merged({"sep": 60.0}), busy)
			e["bare"] = def.r * 0.6
			mem["sx"] = e.pos.x
			mem["sz"] = e.pos.y
			busy.append(e.pos)
			out.append(e)
	return out

## Un trozo de agua donde, al levantar un islote, no se pueda llegar a pie y la orilla quede cerca.
func _find_islet(key: String, mem: Dictionary, taken: Array) -> bool:
	var gen: PlanetGen = crew.world.gen
	if gen.liquid == "ice":
		return false
	var def: Dictionary = crew.cfg.kinds[mem.kind]
	var g := crew.rng(hash(key))
	var houses: Array = Game.planet_state().buildings.map(func(b): return Vector2(b.x, b.z))
	var tries := 0
	for i in 900:
		var p := gen.landing + Vector2.from_angle(g.randf() * TAU) * g.randf_range(def.rule.min, def.rule.max)
		if maxf(absf(p.x), absf(p.y)) > gen.half - 90.0 or gen.height(p.x, p.y) > gen.water - 0.6:
			continue
		if not taken.all(func(q): return p.distance_to(q) > 40.0) or not houses.all(func(q): return p.distance_to(q) > def.r + 24.0):
			continue
		tries += 1
		if tries > 40:
			return false
		gen.flatten(p, def.r)
		var shore = _shore(p, def.r)
		gen.flats.pop_back()
		if shore != null:
			crew.here.get_or_add("sites", {})[key] = [p.x, p.y]
			mem["sx"] = shore.x
			mem["sz"] = shore.y
			return true
	return false

## La orilla más cercana desde la que se ve el islote, o null si se llega andando o queda lejos.
func _shore(p: Vector2, r: float) -> Variant:
	var gen: PlanetGen = crew.world.gen
	const STEP := 1.5
	var limit := gen.water - 0.35
	# Se inunda desde el centro: si el suelo seco sale lejos, no es una isla.
	var seen := {Vector2i.ZERO: true}
	var todo: Array[Vector2i] = [Vector2i.ZERO]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if Vector2(c).length() * STEP > r + 13.0:
			return null
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q: Vector2i = c + d
			if seen.has(q):
				continue
			var at := p + Vector2(q) * STEP
			if gen.height(at.x, at.y) >= limit:
				seen[q] = true
				todo.append(q)
	var best = null
	for ring in range(int(r) + 6, int(ISLET_REACH), 2):
		for k in 24:
			var at := p + Vector2.from_angle(k * TAU / 24.0) * ring
			if seen.has(Vector2i(((at - p) / STEP).round())) or gen.height(at.x, at.y) < gen.water + 0.6:
				continue
			# Que detrás haya tierra firme, no otro peñón.
			var back := at + (at - p).normalized() * 8.0
			if gen.height(back.x, back.y) > gen.water + 0.6:
				return at
	return best

# ------------------------------------------------------------------ montarlos
func build() -> void:
	for key in _made:
		var s := Spot.new()
		s.key = key
		s.mem = _mem()[key]
		s.kind = s.mem.kind
		s.def = crew.cfg.kinds[s.kind]
		s.crew = crew
		s.at = _made[key].pos
		add_child(s)
		list.append(s)

func save() -> void:
	pass

func get_spot(key: String) -> Node3D:
	for s in list:
		if s.key == key:
			return s
	return null

## El sitio más cercano a un punto, a menos de `margin` metros de su borde. `shut`: solo cerrados.
func near(at: Vector3, margin: float, shut: bool = false) -> Node3D:
	var best: Node3D = null
	var bd := margin
	for s in list:
		var d: float = s.edge(at)
		if d < bd and not (shut and not s.wants_robot()):
			bd = d
			best = s
	return best

func action(pos: Vector3) -> Dictionary:
	var best := {}
	for s in list:
		if s.edge(pos) > 6.0:
			continue
		var a: Dictionary = s.action(pos)
		if not a.is_empty() and (best.is_empty() or a.dist < best.dist):
			best = a
	return best

func lights(pos: Vector3) -> bool:
	return list.any(func(s): return s.lights(pos))

func tick(delta: float) -> void:
	var p: Vector3 = crew.world.player.global_position
	for s in list:
		s.tick(delta, p)
	_near_t -= delta
	if _near_t <= 0.0:
		_near_t = 0.5
		for s in list:
			if not s.seen() and s.edge(p) < 24.0:
				s.see()

## Marca lo que haya sin descubrir más cerca de un punto (una sonda encendida por ÓRBITA).
func reveal(at: Vector3) -> void:
	var best: Node3D = null
	for s in list:
		if not s.seen() and (best == null or s.edge(at) < best.edge(at)):
			best = s
	if best != null:
		best.see()
		Events.toast.emit(tr("crew_spotted").format({"x": tr("crew_kind_" + best.kind)}), COLOR)

# ------------------------------------------------------------------ mapa y radar
func draw_map(map: Control) -> void:
	for s in list:
		if not s.seen():
			continue
		var c := COLOR if s.pending() else Color(UiTheme.DIM, 0.8)
		for p in s.points():
			var m: Vector2 = map._to_map(p)
			map.overlay.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -6), m + Vector2(6, 0), m + Vector2(0, 6), m + Vector2(-6, 0)]), c)
		map.overlay.draw_string(UiTheme.font(), map._to_map(s.at) + Vector2(9, 4), tr("crew_kind_" + s.kind), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)

func draw_radar(hud: Node, at: Callable) -> void:
	for s in list:
		if s.seen() and s.pending():
			for p in s.points():
				var m: Vector2 = at.call(crew.ground(p))
				hud.radar.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -5), m + Vector2(5, 0), m + Vector2(0, 5), m + Vector2(-5, 0)]), COLOR)
