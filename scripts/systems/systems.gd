extends Node3D
## Las mecánicas del juego (docs/MECANICAS.md). Crea las que existan en scripts/systems y
## reparte entre ellas las preguntas del mundo, la colonia, RIKO y la interfaz.

## Orden en que se crean y responden.
const ORDER := ["sky", "light", "search", "crew", "economy", "routes", "song", "rifts"]

var world: Node
var list: Array[GameSystem] = []
var _by_id := {}
var _by_key := {}              # multiplicador o suma -> mecánicas que lo cambian
var _started := false

## Antes de generar el terreno: las mecánicas pueden pedir sitios.
func create(w: Node) -> void:
	world = w
	for id in ORDER:
		var path := "res://scripts/systems/%s.gd" % id
		if not ResourceLoader.exists(path):
			continue
		var s: GameSystem = load(path).new()
		s.id = id
		s.name = id.capitalize()
		s.world = w
		s.cfg = Data.system(id)
		s.state = Game.systems.get_or_add(id, {})
		s.here = Game.planet_state().get_or_add("sys", {}).get_or_add(id, {})
		add_child(s)
		list.append(s)
		_by_id[id] = s
		for k in s.provides():
			_by_key.get_or_add(k, []).append(s)

## Con el mundo ya montado.
func start() -> void:
	for s in list:
		s.setup()
	_started = true

func _process(delta: float) -> void:
	if not _started:
		return
	for s in list:
		s.tick(delta)

func save() -> void:
	if _started:
		for s in list:
			s.save()

## La mecánica con ese nombre, o null si no está en esta versión.
func get_system(id: String) -> GameSystem:
	return _by_id.get(id)

# ------------------------------------------------------------------ reglas
func mult(what: String, who: Variant = null) -> float:
	var m := 1.0
	for s: GameSystem in _by_key.get(what, []):
		m *= s.mult(what, who)
	return m

func add(what: String, who: Variant = null) -> float:
	var n := 0.0
	for s: GameSystem in _by_key.get(what, []):
		n += s.add(what, who)
	return n

func lights(pos: Vector3) -> bool:
	return list.any(func(s): return s.lights(pos))

func stops(b: Node) -> bool:
	return list.any(func(s): return s.stops(b))

func convergence_events() -> Array:
	var out := []
	for s in list:
		out.append_array(s.convergence_events())
	return out

func companion_tick(robot: Node, delta: float) -> bool:
	return list.any(func(s): return s.companion_tick(robot, delta))

func on_pulse(from: Vector3) -> void:
	for s in list:
		s.on_pulse(from)

func grid_sources() -> Array:
	var out := []
	for s in list:
		out.append_array(s.grid_sources())
	return out

func own_grid(b: Node) -> bool:
	return list.any(func(s): return s.own_grid(b))

func sites(taken: Array) -> Array:
	var out := []
	for s in list:
		for e in s.sites(taken):
			e["sys"] = s.id
			taken.append(e.pos)
			out.append(e)
	return out

# ------------------------------------------------------------------ tecla E
## La acción más cercana que ofrece alguna mecánica en este punto, o {}.
func interaction(pos: Vector3, facing: Vector3) -> Dictionary:
	var best := {}
	for s in list:
		var a := s.interaction(pos, facing)
		if not a.is_empty() and (best.is_empty() or a.dist < best.dist):
			best = a
	return best

# ------------------------------------------------------------------ interfaz
func draw_map(map: Control) -> void:
	for s in list:
		s.draw_map(map)

func map_legend() -> Array:
	var out := []
	for s in list:
		out.append_array(s.map_legend())
	return out

func draw_radar(hud: Node, at: Callable) -> void:
	for s in list:
		s.draw_radar(hud, at)

func station_section(panel: Control, b: Node) -> void:
	for s in list:
		s.station_section(panel, b)

func building_status(b: Node) -> String:
	for s in list:
		var t := s.building_status(b)
		if t != "":
			return t
	return ""

func place_hint(building: String, pos: Vector3) -> Dictionary:
	for s in list:
		var h := s.place_hint(building, pos)
		if not h.is_empty():
			return h
	return {}

# ------------------------------------------------------------------ misiones, guía y pruebas
func quests() -> Array:
	var out := []
	for s in list:
		out.append_array(s.quests())
	return out

func quest_done(q: Dictionary) -> void:
	get_system(q.sys).quest_done(q)

func travel_block() -> Dictionary:
	for s in list:
		var b := s.travel_block()
		if not b.is_empty():
			return b
	return {}

func objective_value(o: Dictionary) -> int:
	for s in list:
		var v := s.objective_value(o)
		if v >= 0:
			return v
	return -1

func objective_label(o: Dictionary) -> String:
	for s in list:
		var t := s.objective_label(o)
		if t != "":
			return t
	return ""

func guide_objective(o: Dictionary, left: int, guide: RefCounted) -> Dictionary:
	for s in list:
		var st := s.guide_objective(o, left, guide)
		if not st.is_empty():
			return st
	return {}

func guide_spot(f: Dictionary, guide: RefCounted) -> Dictionary:
	for s in list:
		var st := s.guide_spot(f, guide)
		if not st.is_empty():
			return st
	return {}

func guide_blocked(b: Node, guide: RefCounted) -> Dictionary:
	for s in list:
		var st := s.guide_blocked(b, guide)
		if not st.is_empty():
			return st
	return {}

func bot_step(step: Dictionary, bot: Node) -> bool:
	return list.any(func(s): return s.bot_step(step, bot))

## «sys:light:full» pregunta «full» a light.gd. Una mecánica que no está nunca se cumple.
func check(cond: String) -> bool:
	var s := get_system(cond.get_slice(":", 1))
	return s != null and s.check(cond.substr(cond.find(":", 4) + 1))
