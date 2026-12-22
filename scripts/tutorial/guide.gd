extends RefCounted
## Planificador de la guía: mira la partida y calcula el siguiente paso concreto de
## cualquier objetivo, sea cual sea la misión o el planeta. No conoce ninguna misión:
## deduce la cadena (tener ← fabricar ← construir ← recolectar ← escanear ← viajar) de
## data/*.json y de Kinds, así que lo que se añada al juego funciona sin tocar esto.
##
## Un paso es un diccionario:
##   sig     identifica el paso (sirve para saber si el jugador avanza)
##   text    qué hacer, ya traducido          keys   teclas que se dibujan delante
##   pos     dónde está (Vector3) o null      name   nombre de lo marcado
##   cost    materiales {id: n}               for    para qué son
##   note    aclaración que se ve siempre     hint   pista que sale si se atasca
##   wait    true si solo queda esperar       focus  qué resaltar en las ventanas
##   scan    qué debe buscar el escáner       action botón de la barra que se resalta
##   secs    segundos que faltan, si se saben at     estación que lo está fabricando
##   away    true si hay que ir a otro planeta
##   errand  {id: n} que se va a buscar a otro planeta     ring   false si no lleva aro en el suelo
##   tall    altura de lo que se señala, si es más alto que un matorral
##   walk    nombre con artículo de lo que hay en pos, para «Camina hacia…»
##   window  ventana en la que se hace, si no es una de las de siempre
##   node    si lo marcado se mueve (un robot), el nodo al que sigue pos

const StationPanel := preload("res://scripts/ui/station_panel.gd")
const MAX_BATCH := 6              # unidades que se piden de una vez
const SIGHT := 26.0               # a esta distancia una pieza se da por vista
const SITE := 24.0                # y a esta, el sitio de un extractor o una geotérmica
const SHORT_WAIT := 20.0          # segundos de fabricación que se esperan sin mandar otra cosa
const SPARE_FUEL := 2             # células para poder volver de un planeta donde no se fabrican
const PACK := 30                  # unidades que se piden de una vez para llevar a otro planeta
const WANTED_CORES := 3           # núcleos que conviene llevar a CENIZA
const SHIPS := ["ship_semilla", "ship_grulla", "ship_faro", "ship_vagabundo"]

var hud: Node
var _path: Array = []             # objetos que se están resolviendo (evita ciclos)
var _stick := {}                  # último recurso elegido por tipo (evita que baile)
var _charging := false
var _memo := {}                   # respuestas de _local mientras no cambie la colonia
var _memo_key := ""
var _sites := {}                  # tipo de yacimiento -> el más cercano a la red
static var _sources := {}         # objeto -> {yield: tipos de cosa que lo dan, alt: los que lo dan fuera de su hora}
static var _native := {}          # planeta -> tipos de cosa que tiene
static var _joins := {}           # idioma -> [[RegEx, contracción]]

# ------------------------------------------------------------------ entrada
## Siguiente paso de una misión (o de cualquier diccionario con «obj»).
func next_step(q: Dictionary) -> Dictionary:
	if Game.world == null or q.is_empty():
		return {}
	_begin()
	var low := _charge()
	return low if not low.is_empty() else _quest(q)

## Siguiente paso de una práctica (practices.gd). Lo da la mecánica, que es quien la conoce.
func practice_step(sys: GameSystem, what: String) -> Dictionary:
	_begin()
	var low := _charge()
	return low if not low.is_empty() else sys.guide_practice(what, self)

func _begin() -> void:
	_path.clear()
	var now := str([Game.planet_id, _colony().buildings.size(), Game.flags.size()])
	if now != _memo_key:
		_memo_key = now
		_memo.clear()
		_sites.clear()

func _quest(q: Dictionary) -> Dictionary:
	var steps := []
	var objs: Array = q.get("obj", [])
	for i in objs.size():
		var left := int(objs[i].get("n", 1)) - Quests.objective_value(q.get("id", ""), i, objs[i])
		if left <= 0:
			continue
		var s := _objective(objs[i], left)
		if s.is_empty():
			continue
		if not s.wait:
			return s
		steps.append(s)
	return steps[0] if steps.size() > 0 else {}

func _objective(o: Dictionary, left: int) -> Dictionary:
	var v: String = o.get("v", "")
	match o.t:
		"have", "collect": return _item(v, Game.count(v) + left)
		"build": return _building(v)
		"part": return _part(v)
		"parts_all": return _part(Quests.next_part())
		"upgrade": return _recipe(_find_recipe("upgrade", v), 1)
		"craft": return _recipe(_find_recipe("id", v), left)
		"harvest": return _harvest([v]) if v in natives(Game.planet_id) else _elsewhere(v)
		"chispa": return _chispa()
		"echoes": return _feature("echo")
		"cores": return _feature("core")
		"robots": return _recipe(_find_recipe("id", "robot"), left)
		"planet": return _planet(v)
		"flag":
			match v:
				"assigned_task": return _assign()
				"ship_repaired": return _ship()
				"transmitted": return _transmit()
	return Game.world.systems.guide_objective(o, left, self)

func _step(sig: String, key: String, args: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	var s := {"sig": sig, "text": join(tr(key).format(args)) if key != "" else "", "keys": "", "pos": null, "name": "", "wait": false, "note": "", "hint": "", "scan": "", "action": "", "focus": {}}
	s.merge(extra, true)
	return s

## Los nombres llegan con su artículo («el Reactor»), así que tras una preposición hay que
## contraer: «de el Reactor» es «del Reactor». Solo hace falta en español y en portugués.
static func join(text: String) -> String:
	const PAIRS := {
		"es": [["\\b([Dd]e|[Aa]) el\\b", "$1l"]],
		"pt": [["\\b([Dd])e ([oa]s?)\\b", "$1$2"], ["\\bem ([oa]s?)\\b", "n$1"], ["\\bpor ([oa]s?)\\b", "pel$1"], ["\\b([Aa]) (os?)\\b", "$1$2"], ["\\ba a(s?)\\b", "à$1"]],
	}
	var lang := TranslationServer.get_locale().substr(0, 2)
	if not PAIRS.has(lang):
		return text
	if not _joins.has(lang):
		_joins[lang] = PAIRS[lang].map(func(p): return [RegEx.create_from_string(p[0]), p[1]])
	for j in _joins[lang]:
		text = j[0].sub(text, j[1], true)
	return text

## Entre varios caminos, el primero que se pueda hacer ya; si no, el primero de espera.
func _best(steps: Array) -> Dictionary:
	for s in steps:
		if not s.wait:
			return s
	return steps[0] if steps.size() > 0 else {}

# ------------------------------------------------------------------ utilidades
func _colony() -> Node:
	return Game.world.colony

func _me() -> Vector3:
	return Game.world.player.global_position

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

static func clock(seconds: float) -> String:
	var s := maxi(0, int(ceil(seconds)))
	return "%d:%02d" % [s / 60, s % 60]

## Nombre en minúscula inicial para usarlo en mitad de una frase («savia lumínica»).
static func low(text: String) -> String:
	if text.length() < 2 or text[1] != text[1].to_lower() or text[1] == text[1].to_upper():
		return text
	return text[0].to_lower() + text.substr(1)

## Nombre con su artículo («una veta de hierro», «el Reactor»). key: thing_*, bld_* o part_*.
func _a(key: String) -> String:
	var name := tr("a_" + key)
	return name if name != "a_" + key else low(tr(key))

## «Tala un árbol de fronda»: el verbo de cada cosa sale de Kinds.
func _do_text(verb: String, key: String) -> String:
	return tr("gd_act_" + verb.trim_prefix("act_")).format({"x": _a(key)})

func _scaled(cost: Dictionary, times: int) -> Dictionary:
	var out := {}
	for k in cost:
		out[k] = int(cost[k]) * times
	return out

func _window() -> String:
	return hud.window_kind()

func _inside(b: Node) -> bool:
	return _window() == "station_panel" and hud.window.building == b

# ------------------------------------------------------------------ batería
func _charge() -> Dictionary:
	var frac: float = Game.battery / maxf(1.0, Game.battery_max)
	if frac < 0.08:
		_charging = true
	elif frac > 0.35:
		_charging = false
	if not _charging or Game.world.player.driving:
		return {}
	return recharge()

## Ir a recargarse a la baliza o al cargador con energía más cercano.
func recharge() -> Dictionary:
	var best: Node = null
	var bd := INF
	for b in _colony().buildings:
		if (b.id == "beacon" or b.def.get("charger", false)) and b.powered:
			var d := _flat(b.global_position, _me())
			if d < bd:
				bd = d
				best = b
	if best == null:
		return {}
	return _step("charge", "gd_charge", {"x": _a("bld_" + best.id)}, {"pos": best.global_position, "name": tr("bld_" + best.id)})

# ------------------------------------------------------------------ objetos
func _item(id: String, need: int) -> Dictionary:
	if Game.count(id) >= need or id in _path or _path.size() > 9:
		return {}
	_path.append(id)
	var s := _item_step(id, need)
	_path.pop_back()
	return s

func _item_step(id: String, need: int) -> Dictionary:
	var left := need - Game.count(id)
	if id == "robot_core":
		return _feature("core")
	if id == "node_shard":
		return _feature("shard")
	var coming := _coming(id)
	if coming.n >= left:
		return _busy(coming.recipe)
	left -= coming.n
	var r := _recipe_for(id, left)
	var ready: bool = not r.is_empty() and _station(r.station) != null and Game.has_items(r.get("in", {}))
	if not ready and not _local(id, Game.planet_id):
		var away := _fetch(id, need)
		if not away.is_empty():
			return away
	var maker := _maker(id)
	var raw := _kinds_for(id)
	if maker != "" and raw.is_empty() and (id == "cold_plasma" or _can_make(maker)):
		return _machine(maker, id, need)
	if not r.is_empty():
		return _recipe(r, _times(r, id, left) + _colony().queued(r.id))
	if not raw.is_empty():
		return _harvest(raw, id)
	if id == "sap":
		return _chispa().merged({"note": tr("gd_note_sap"), "cost": {id: need}, "for": tr("item_sap")}, true)
	return {}

## Todo lo que falta de una lista de materiales. Se queda con lo que se pueda hacer ya y,
## entre lo que hay que recoger, con lo más cercano (sin cambiar de idea a cada paso).
func _items(cost: Dictionary, what: String) -> Dictionary:
	var key := "cost:" + "+".join(cost.keys())
	var waiting := {}
	var best := {}
	var pick := ""
	var bd := INF
	for id in cost:
		if Game.count(id) >= int(cost[id]):
			continue
		var s := _item(id, int(cost[id]))
		if s.is_empty():
			continue
		if not s.has("cost"):
			s["cost"] = cost
			s["for"] = what
		if s.wait:
			if waiting.is_empty():
				waiting = s
			continue
		var d := _reach(s) - (1000.0 if _stick.get(key, "") == id else 0.0) + (3000.0 if s.get("away", false) else 0.0)
		if d < bd:
			bd = d
			best = s
			pick = id
	# Nadie se va a otro planeta mientras aquí se está fabricando algo que hace falta.
	if best.is_empty() or (best.get("away", false) and not waiting.is_empty()):
		return waiting
	_stick[key] = pick
	return best

## Lo lejos que queda un paso. Lo que se fabrica en la ventana que ya está abierta, lo primero.
func _reach(s: Dictionary) -> float:
	if s.sig.begins_with("make:"):
		return -5000.0
	return _flat(s.pos, _me()) if s.pos != null else 40.0

## Tipos de cosa que dan un objeto en un planeta. Los que solo lo dan fuera de su hora (una flor
## de noche suelta fibra) valen si no hay nada mejor.
func _kinds_for(id: String, pid: String = Game.planet_id) -> Array:
	if _sources.is_empty():
		for k in Kinds.T:
			for by in ["yield", "alt"]:
				for it in Kinds.T[k].get(by, {}):
					_sources.get_or_add(it, {"yield": [], "alt": []})[by].append(k)
	var here := natives(pid)
	for by in ["yield", "alt"]:
		var out: Array = _sources.get(id, {}).get(by, []).filter(func(k): return k in here)
		if not out.is_empty():
			return out
	return []

## Tipos de cosa que genera un planeta (biomas y puntos de interés).
static func natives(pid: String) -> Array:
	if not _native.has(pid):
		var cfg := Data.planet(pid)
		var found := {}
		for b in cfg.get("biomes", {}).values():
			for t in b.get("things", []):
				found[t[2]] = true
		for p in cfg.get("pois", []):
			for it in ChunkBuilder.POIS.get(p[0], {}).get("items", []):
				found[it[1]] = true
		_native[pid] = found.keys()
	return _native[pid]

## Recoger algo de estos tipos. Con `id` vale solo lo que dé ese objeto; sin él, cualquier
## cosecha cuenta (misiones de «recoge 10 flores»).
func _harvest(kinds: Array, id: String = "") -> Dictionary:
	var now := []
	var soon := INF
	var later := ""
	for k in kinds:
		var kd := Kinds.get_kind(k)
		var main: Dictionary = kd.get("yield", {})
		var gives: Dictionary = main if not kd.has("need") or Clock.phase in kd.need else kd.get("alt", {})
		if gives.has(id) or (id == "" and not gives.is_empty()):
			now.append(k)
		elif id == "" or main.has(id):
			var h := Clock.hours_until(kd.need)
			if h < soon:
				soon = h
				later = k
	var t := _nearest(now) if now.size() > 0 else {}
	if t.is_empty() and later != "":
		var kind: String = {"flower": "pink", "crystal": "blue", "pearl": "pearl", "exotic": "exotic"}.get(later, "night")
		return _step("wait:" + later, "gd_wait_" + kind, {"t": clock(Clock.to_seconds(soon))}, {"wait": true, "hint": tr("gd_h_wait")})
	if now.is_empty():
		return {}
	if t.is_empty():
		return _step("search:" + now[0], "gd_search", {"x": _a("thing_" + now[0])}, {"hint": tr("gd_h_search")})
	return _step("take:" + (id if id != "" else str(t.k)), "", {}, {"text": _do_text(Kinds.get_kind(t.k).verb, "thing_" + t.k), "keys": "E", "pos": t.p,
		"name": tr("thing_" + t.k), "walk": _a("thing_" + t.k), "hint": tr("gd_h_take"), "size": maxf(Kinds.collide_radius(t.k) * t.s, 0.6)})

## Cosa viva más cercana de alguno de estos tipos, en todos los trozos cargados.
func _nearest(kinds: Array) -> Dictionary:
	var me := _me()
	var key := "+".join(kinds)
	var best := {}
	var bd := INF
	var half := ChunkBuilder.SIZE * 0.5
	for ck in Game.world.chunks:
		var c: Chunk = Game.world.chunks[ck]
		var cx: float = maxf(absf(c.position.x + half - me.x) - half, 0.0)
		var cz: float = maxf(absf(c.position.z + half - me.z) - half, 0.0)
		if cx * cx + cz * cz >= bd * bd:
			continue
		var sorted := by_kind(c)
		for k in kinds:
			for t in sorted.get(k, []):
				if not t.alive:
					continue
				var d := _flat(t.p, me)
				if d < bd:
					bd = d
					best = t
	var old: Dictionary = _stick.get(key, {})
	if not old.is_empty() and old.alive and old.k in kinds and _flat(old.p, me) < bd + 6.0:
		return old
	_stick[key] = best
	return best

## Las cosas de un trozo del mundo agrupadas por tipo. Se calcula una vez por trozo.
static func by_kind(c: Chunk) -> Dictionary:
	if c.has_meta("by_kind"):
		return c.get_meta("by_kind")
	var out := {}
	for t in c.things:
		out.get_or_add(t.k, []).append(t)
	if not c.things.is_empty():
		c.set_meta("by_kind", out)
	return out

## Edificio que produce este objeto sin parar (invernadero, condensador…).
func _maker(id: String) -> String:
	for b in Data.buildings:
		if Data.buildings[b].get("produce", {}).has(id):
			return b
	return ""

func _can_make(bid: String) -> bool:
	return _colony().count(bid) > 0 or (Game.has_flag(Data.building(bid).get("unlock", "start")) and Game.has_items(Data.building(bid).get("cost", {})))

func _machine(bid: String, id: String, need: int) -> Dictionary:
	var b: Node = _colony().find_one(bid)
	if b == null:
		return _building(bid)
	if not b.connected and b._t > 1.5:
		return _connect(b)
	var stop: Dictionary = Game.world.systems.guide_blocked(b, self)
	if not stop.is_empty():
		return stop
	return _step("machine:" + id, "gd_machine", {"s": tr("bld_" + bid), "x": low(tr("item_" + id))},
		{"wait": true, "cost": {id: need}, "for": tr("item_" + id), "hint": tr("gd_h_wait")})

# ------------------------------------------------------------------ qué hay en cada planeta
func _has_building(bid: String, pid: String) -> bool:
	if pid == Game.planet_id:
		return _colony().count(bid) > 0
	return Game.planets_state.get(pid, {}).get("buildings", []).any(func(e): return e.id == bid)

## ¿Se puede conseguir algo sin salir de un planeta? Vale lo que hay allí y lo que se puede
## fabricar con ello. `sure` son edificios que se dan por construidos.
func _local(id: String, pid: String, sure: Array = [], path: Array = []) -> bool:
	var key := "" if sure.size() + path.size() > 0 else pid + ":" + id
	if _memo.has(key):
		return _memo[key]
	var yes := _find_local(id, pid, sure, path)
	if key != "":
		_memo[key] = yes
	return yes

func _find_local(id: String, pid: String, sure: Array, path: Array) -> bool:
	match id:
		"robot_core": return pid == "fronda"
		"node_shard": return pid == "umbra"
	if not _kinds_for(id, pid).is_empty():
		return true
	if id in path:
		return false
	var deeper := path + [id]
	var here := func(x): return _local(x, pid, sure, deeper)
	var can_build := func(bid):
		var d := Data.building(bid)
		return bid in sure or _has_building(bid, pid) or (Game.has_flag(d.get("unlock", "start")) and d.get("cost", {}).keys().all(here))
	var maker := _maker(id)
	if maker != "" and can_build.call(maker):
		return true
	for st in Data.recipes:
		for r in Data.recipes[st]:
			if r.get("out", {}).has(id) and Game.has_flag(r.get("unlock", "")) and r["in"].keys().all(here) and can_build.call(_station_building(st)):
				return true
	return false

## Planeta conocido donde se puede conseguir algo; "" si en ninguno.
func _where(id: String) -> String:
	if _local(id, Game.planet_id):
		return Game.planet_id
	for pid in Data.planet_order:
		if Game.has_flag("planet_" + pid) and _local(id, pid):
			return pid
	return ""

## Traer algo de otro planeta. El recado se apunta al despegar (ver tutorial.gd) para que allí
## no se olvide a qué se iba.
func _fetch(id: String, need: int) -> Dictionary:
	var s := _go_for(_where(id), low(tr("item_" + id)))
	if not s.is_empty():
		s["errand"] = {id: need}
	return s

## Ir al primer planeta conocido que tenga esta cosa (una flor, una veta…).
func _elsewhere(kind: String) -> Dictionary:
	for pid in Data.planet_order:
		if Game.has_flag("planet_" + pid) and kind in natives(pid):
			return _go_for(pid, low(tr("thing_" + kind)))
	return {}

func _go_for(pid: String, what: String) -> Dictionary:
	var s := _planet(pid) if pid != "" else {}
	if s.is_empty():
		return {}
	s["away"] = true
	if not s.get("firm", false):
		s["note"] = tr("gd_note_elsewhere").format({"x": what, "p": tr("planet_" + pid)})
	return s

## Lo que hay que llevar hecho a un planeta: lo que piden sus próximas misiones y allí no se
## puede conseguir. Junta varias misiones mientras no sea demasiado (PACK).
func _pack(pid: String) -> Dictionary:
	var out := {}
	var sure := []
	for q in Data.quests.get("main", {}).get(pid, []):
		if Quests.is_done(q.id):
			continue
		var all := out.duplicate()
		for o in q.get("obj", []):
			match o.t:
				"build":
					if not _has_building(o.v, pid):
						_need(all, Data.building(o.v).get("cost", {}), int(o.n), pid, sure)
						sure.append(o.v)
				"have": _need(all, {o.v: o.n}, 1, pid, sure)
				"robots":
					# Sin fábrica en ningún sitio habrá que montarla allí.
					var left := int(o.n) - Game.companions.size()
					if left > 0 and not _factory_near():
						_need(all, Data.building("robot_factory").cost, 1, pid, sure)
						_need(all, _find_recipe("id", "robot")["in"], left, pid, sure)
				"craft": _need(all, _find_recipe("id", o.v).get("in", {}), int(o.n), pid, sure)
				"upgrade":
					if not Game.has_upgrade(o.v):
						_need(all, _find_recipe("upgrade", o.v).get("in", {}), 1, pid, sure)
		var n := 0
		for id in all:
			n += all[id]
		if n > PACK and not out.is_empty():
			break
		out = all
		if n > PACK:
			break
	var errand: Dictionary = Game.guide_state.get("errand", {})
	if errand.get("home", "") == pid:
		for id in errand.items:
			out[id] = maxi(out.get(id, 0), int(errand.items[id]))
	if out.has("fuel_cell"):
		out.fuel_cell += StationPanel.TRAVEL_FUEL
	return out

## Apunta en `out` lo que falta de una lista de materiales en un planeta. Lo que no se consigue
## ya hecho en ninguno se cambia por sus ingredientes.
func _need(out: Dictionary, cost: Dictionary, times: int, pid: String, sure: Array, depth: int = 0) -> void:
	for id in cost:
		var n := int(cost[id]) * times
		if _local(id, pid, sure):
			continue
		if _where(id) != "":
			out[id] = out.get(id, 0) + n
		elif depth < 4:
			var r := _find_recipe("id", id)
			if not r.is_empty():
				_need(out, r["in"], _times(r, id, n), pid, sure, depth + 1)

# ------------------------------------------------------------------ recetas
func _find_recipe(field: String, value: String) -> Dictionary:
	for st in Data.recipes:
		for r in Data.recipes[st]:
			if r.get(field, "") == value:
				return r.merged({"station": st})
	return {}

## Lo que ya está en cola en cualquier estación: {n: unidades, recipe: la última que las da}.
func _coming(id: String) -> Dictionary:
	var out := {"n": 0, "recipe": ""}
	for st in Data.recipes:
		for r in Data.recipes[st]:
			var q: int = _colony().queued(r.id) if r.get("out", {}).has(id) else 0
			if q > 0:
				out.n += q * int(r.out[id])
				out.recipe = r.id
	return out

## Tandas de una receta que hacen falta para `left` unidades de un objeto.
static func _times(r: Dictionary, id: String, left: int) -> int:
	return ceili(left / float(r.out[id]))

## La mejor receta para obtener un objeto: estación construida, receta desbloqueada y, después,
## la que ya se puede hacer entera. A igualdad, la que lleva su nombre (no el reciclaje).
func _recipe_for(id: String, left: int) -> Dictionary:
	var best := {}
	var top := -1
	for st in Data.recipes:
		for r in Data.recipes[st]:
			if not r.get("out", {}).has(id):
				continue
			var score := 0
			if _station(st) != null:
				score += 16
			elif Game.has_flag(Data.building(_station_building(st)).get("unlock", "start")):
				score += 4
			if Game.has_flag(r.get("unlock", "")):
				score += 8
			if r.id == id:
				score += 1
			if Game.has_items(_scaled(r.get("in", {}), mini(_times(r, id, left), MAX_BATCH))):
				score += 2
			if score > top:
				top = score
				best = r.merged({"station": st})
	return best

func _station(st: String) -> Node:
	var best: Node = null
	for b in _colony().buildings:
		if b.station() == st and (best == null or (b.powered and not best.powered)):
			best = b
	return best

## Otro planeta en cuya colonia ya está construido (la fábrica, el astillero…).
func _built_on(bid: String) -> String:
	for pid in Game.planets_state:
		if pid != Game.planet_id and _has_building(bid, pid):
			return pid
	return ""

func _station_building(st: String) -> String:
	for b in Data.buildings:
		if Data.buildings[b].get("station", "") == st:
			return b
	return ""

func _recipe(r: Dictionary, times: int) -> Dictionary:
	if r.is_empty():
		return {}
	if not Game.has_flag(r.get("unlock", "")):
		return _unlock(r.unlock)
	var st := _station(r.station)
	if st == null:
		var bid := _station_building(r.station)
		var home := _built_on(bid) if Data.building(bid).get("unique", false) else ""
		return _planet(home) if home != "" else _building(bid)
	if not st.connected and st._t > 1.5:
		return _connect(st)
	var coming: int = _colony().queued(r.id)
	if r.has("upgrade") and not r.get("repeatable", false):
		coming *= 99
	times -= coming
	if times <= 0:
		return _busy(r.id)
	times = mini(times, MAX_BATCH)
	var cost := _scaled(r.get("in", {}), times)
	if not Game.has_items(cost):
		var s := _items(cost, tr("rec_" + r.id))
		# Si queda mucha espera se va fabricando lo que ya se puede. Si es poca, o si lo que falta
		# sale de esta misma estación (hace una cosa cada vez), se espera a tenerlo todo.
		var some: bool = Game.has_items(r.get("in", {})) and s.get("secs", INF) > SHORT_WAIT and s.get("at") != st
		if not s.is_empty() and not (s.wait and some):
			return s
		if not Game.has_items(r.get("in", {})):
			return {}
		while times > 1 and not Game.has_items(_scaled(r["in"], times)):
			times -= 1
	return _make(st, r, times)

func _make(st: Node, r: Dictionary, times: int) -> Dictionary:
	var what := tr("rec_" + r.id) + (" ×%d" % times if times > 1 else "")
	var extra := {"cost": _scaled(r.get("in", {}), times), "for": tr("rec_" + r.id), "focus": {"recipe": r.id, "times": times}}
	if _inside(st):
		return _step("make:" + r.id, "gd_make", {"x": what}, extra)
	extra.merge({"keys": "E", "pos": st.global_position, "name": tr("bld_" + st.id), "size": st.radius, "hint": tr("gd_h_station")})
	return _step("enter:" + r.id, "gd_station", {"s": tr("bld_" + st.id), "x": what}, extra)

func _busy(rid: String) -> Dictionary:
	for b in _colony().buildings:
		var at: int = b.queue.rfind(rid)
		if at < 0:
			continue
		if not b.powered and b._t > 1.5:
			return _stopped(b)
		var t := -float(b.progress)
		for i in at + 1:
			t += b.recipe(b.queue[i]).get("time", 5.0)
		t /= maxf(0.1, b.pace())
		return _step("busy:" + rid, "gd_busy", {"s": tr("bld_" + b.id), "x": tr("rec_" + rid), "t": clock(t)}, {"wait": true, "secs": t, "at": b, "hint": tr("gd_h_wait")})
	return {}

# ------------------------------------------------------------------ edificios
func _building(id: String) -> Dictionary:
	var d := Data.building(id)
	if d.is_empty() or "bld:" + id in _path:
		return {}
	if not Game.has_flag(d.get("unlock", "start")):
		return _unlock(d.unlock)
	var cost: Dictionary = d.get("cost", {})
	if not Game.has_items(cost):
		_path.append("bld:" + id)
		var s := _items(cost, _a("bld_" + id))
		_path.pop_back()
		return s
	var extra := {"cost": cost, "for": _a("bld_" + id), "focus": {"building": id}}
	var site = _site(d)
	if site == null and _site_kinds(d).size() > 0:
		var kind: String = {"vent": "vent", "ore": "ore_iron"}.get(_site_kinds(d)[0], _site_kinds(d)[0])
		return _step("search:" + id, "gd_search", {"x": _a("thing_" + kind)}, {"hint": tr("gd_h_search")})
	if site != null:
		extra["pos"] = site
		extra["name"] = tr("bld_" + id)
		var there: bool = _stick.get("site", Vector3.INF) == site
		if _flat(site, _me()) > SITE * (1.5 if there else 1.0) and _window() == "" and not hud.build_ctrl.active:
			return _step("site:" + id, "gd_site", {"x": _a("bld_" + id)}, extra)
		_stick["site"] = site
	if hud.build_ctrl.active and hud.build_ctrl.id == id:
		extra["hint"] = tr("gd_h_place")
		var key := "gd_place"
		if d.has("needs"):
			key = "gd_place_vent"
		elif d.get("auto", {}).get("infinite", false):
			key = "gd_place_vein"
		elif hud.build_ctrl.off_grid:
			key = "gd_place_grid"
		if key != "gd_place_grid":
			extra["keys"] = tr("key_lmb")
		return _step("place:" + id, key, {}, extra)
	if _window() == "build_menu":
		return _step("pick:" + id, "gd_pick", {"x": tr("bld_" + id)}, extra)
	extra.merge({"keys": "B", "action": "build", "hint": tr("gd_h_build")})
	return _step("open:" + id, "gd_build", {"x": _a("bld_" + id)}, extra)

## Recursos junto a los que hay que construir esto (extractor, geotérmica…).
func _site_kinds(d: Dictionary) -> Array:
	if d.has("needs"):
		return [d.needs]
	return d.auto.kinds if d.get("auto", {}).get("infinite", false) else []

## Sitio para lo que solo se puede poner en un punto concreto: el recurso más cercano a la red.
func _site(d: Dictionary) -> Variant:
	var kinds := _site_kinds(d)
	if kinds.is_empty():
		return null
	var key := "%s/%d" % [kinds[0], Game.world.chunks.size()]
	if _sites.has(key) and _sites[key].alive:
		return _sites[key].p
	var nodes: Array = _colony().grid_nodes()
	var best = null
	var bd := INF
	for ck in Game.world.chunks:
		var sorted := by_kind(Game.world.chunks[ck])
		for k in sorted:
			if not kinds.any(func(x): return k == x or k.begins_with(x + "_")):
				continue
			for t in sorted[k]:
				for n in nodes:
					var dist := _flat(t.p, n.global_position)
					if t.alive and dist < bd:
						bd = dist
						best = t
	if best == null:
		return null
	_sites[key] = best
	return best.p

func _unlock(flag: String) -> Dictionary:
	if flag.begins_with("part_"):
		return _part(flag.substr(5))
	if flag.begins_with("planet_"):
		return _planet(flag.substr(7))
	match flag:
		"node_ready": return _item("node_core", 1)
		"robot_factory": return _building("robot_factory")
		"depot": return _quest(Quests.current_main())      # se abre al acabar los primeros pasos
	return Game.world.systems.guide_objective({"t": "unlock", "v": flag}, 1, self)      # lo abre una mecánica

## Un edificio sin red: hace falta un poste entre él y el nodo más cercano.
func _connect(b: Node) -> Dictionary:
	var best: Node = null
	var bd := INF
	for n in _colony().grid_nodes():
		var d := _flat(n.global_position, b.global_position)
		if d < bd:
			bd = d
			best = n
	var s := _building("pylon")
	if s.is_empty() or best == null:
		return s
	s["note"] = tr("gd_note_connect").format({"x": tr("bld_" + b.id)})
	if Game.has_items(Data.building("pylon").cost):
		var dir: Vector3 = (b.global_position - best.global_position).normalized()
		s["pos"] = best.global_position + dir * minf(best.def.grid_range - 1.0, bd * 0.6)
		s["name"] = tr("bld_pylon")
	return s

## Qué hacer con un edificio que no tiene energía.
func _stopped(b: Node) -> Dictionary:
	if not b.connected:
		return _connect(b)
	var s: Dictionary = Game.world.systems.guide_blocked(b, self)
	return s if not s.is_empty() else _power()

func _power() -> Dictionary:
	var s := _building("solar")
	if not s.is_empty():
		s["note"] = tr("gd_note_power")
	return s

# ------------------------------------------------------------------ piezas, núcleos y ecos
func _part(part: String) -> Dictionary:
	if part == "":
		return {}
	if Game.planet_id != "fronda":
		return _planet("fronda")
	# El escáner básico solo encuentra la siguiente pieza de la historia.
	if part in Game.parts_found or not Quests.is_next_part(part):
		part = Quests.next_part()
	if part == "":
		return {}
	return _spot(Game.world.feature("part_" + part), "part", "part_" + part)

func _feature(kind: String) -> Dictionary:
	var best := {}
	var bd := INF
	for f in Game.world.features:
		if f.kind != kind or Game.planet_state().harvested.has(f.id):
			continue
		var d := Vector2(f.pos.x - _me().x, f.pos.y - _me().z).length()
		if d < bd:
			bd = d
			best = f
	if not best.is_empty():
		return _spot(best, kind, "thing_" + kind)
	match kind:
		"core": return _planet("fronda")
		"shard": return _planet("umbra")
	for pid in Data.planet_order:
		if pid != Game.planet_id and Game.has_flag("planet_" + pid):
			return _planet(pid)
	return {}

## Algo escondido: escanear, seguir la señal y recogerlo cuando está a la vista.
func _spot(f: Dictionary, kind: String, key: String) -> Dictionary:
	if f.is_empty():
		return {}
	var own: Dictionary = Game.world.systems.guide_spot(f, self)
	if not own.is_empty():
		return own
	var p: Vector3 = Vector3(f.pos.x, Game.world.height_at(f.pos.x, f.pos.y), f.pos.y)
	var d := _flat(p, _me())
	var known: bool = kind == "part" and Game.has_flag("radar")
	if d < SIGHT or known:
		var extra := {"pos": p, "name": tr(key), "walk": _a(key), "size": maxf(Kinds.collide_radius(f.kind), 1.0), "hint": tr("gd_h_take"), "scan": kind, "ring": kind != "part"}
		if kind == "part":
			extra["tall"] = Models.aabb(f.model).end.y
		if d < SIGHT:
			extra.merge({"keys": "E", "text": _do_text(Kinds.get_kind(f.kind).verb, key)})
			return _step("grab:" + f.id, "", {}, extra)
		return _step("grab:" + f.id, "gd_go", {"x": _a(key)}, extra)
	if hud.scan_t > 0.0 and _flat(hud.scan_target, p) < 6.0:
		return _step("follow:" + f.id, "gd_follow", {"x": _a(key)}, {"hint": tr("gd_h_beam" if kind == "part" else "gd_h_follow"), "scan": kind})
	return _step("scan:" + f.id, "gd_scan", {"x": _a(key)}, {"keys": "F", "action": "scan", "scan": kind, "hint": tr("gd_h_scan")})

func _chispa() -> Dictionary:
	if Clock.phase != "night":
		return _step("wait:chispa", "gd_wait_chispa", {"t": clock(Clock.to_seconds(Clock.hours_until(["night"])))}, {"wait": true, "hint": tr("gd_h_wait")})
	if _colony().lit(_me()):
		var own: Dictionary = Game.world.systems.guide_objective({"t": "dark"}, 1, self)
		return own if not own.is_empty() else _step("chispa:dark", "gd_chispa_dark")
	return _step("chispa", "gd_chispa", {}, {"keys": "Space", "action": "pulse"})

# ------------------------------------------------------------------ robots, nave y viajes
func _assign() -> Dictionary:
	if Game.companions.is_empty():
		return _recipe(_find_recipe("id", "robot"), 1)
	if _window() == "companions_panel":
		return _step("assign:pick", "gd_assign_pick")
	return _step("assign", "gd_assign", {}, {"keys": "C", "action": "companions"})

func _ship() -> Dictionary:
	if Game.parts_found.size() < 8:
		return _part(Quests.next_part())
	var dock: Node = _colony().find_one("drydock")
	if dock == null:
		return _building("drydock")
	var n: int = dock.extra.get("installed", []).size()
	var at := {"keys": "E", "pos": dock.global_position, "name": tr("bld_drydock"), "size": dock.radius, "hint": tr("gd_h_station")}
	if _inside(dock):
		at = {}
	if n < 8:
		return _step("install", "gd_install", {"n": n}, at.merged({"focus": {"button": "install"}}))
	if not Game.has_items(StationPanel.REPAIR_COST):
		return _items(StationPanel.REPAIR_COST, tr("ui_repair_hull"))
	return _step("repair", "gd_repair", {}, at.merged({"focus": {"button": "repair"}, "cost": StationPanel.REPAIR_COST, "for": tr("ui_repair_hull")}))

func _launch() -> Dictionary:
	if not Game.has_flag("ship_repaired"):
		return _ship()
	var dock: Node = _colony().find_one("drydock")
	if dock == null:
		return _building("drydock")
	# Antes de irse: combustible para volver y núcleos, porque CENIZA no tiene ni lo uno ni lo otro.
	var fuel := _item("fuel_cell", StationPanel.LAUNCH_FUEL + SPARE_FUEL)
	if not fuel.is_empty():
		fuel["note"] = tr("gd_note_spare")
		return fuel
	if Game.count("robot_core") + Game.companions.size() < WANTED_CORES:
		var core := _feature("core")
		if not core.is_empty():
			core["note"] = tr("gd_note_cores").format({"n": Game.count("robot_core"), "m": WANTED_CORES})
			return core
	if _inside(dock):
		return _step("launch", "gd_launch_now", {}, {"focus": {"button": "launch"}})
	return _step("launch", "gd_launch", {}, {"keys": "E", "pos": dock.global_position, "name": tr("bld_drydock"), "size": dock.radius})

func _planet(pid: String) -> Dictionary:
	if Game.planet_id == pid or "planet:" + pid in _path or _path.filter(func(p): return p.begins_with("planet:")).size() > 1:
		return {}
	_path.append("planet:" + pid)
	var s := _planet_step(pid)
	_path.pop_back()
	return s

func _planet_step(pid: String) -> Dictionary:
	if pid != "fronda" and not Game.has_flag("unlock_" + pid) and not Game.has_flag("planet_" + pid):
		return _story()
	if not Game.has_flag("ship_repaired") or (pid == "ceniza" and not Game.has_flag("planet_ceniza")):
		return _launch()
	# Los núcleos solo están en FRONDA y los robots se montan en CENIZA: de paso, que no falten.
	if Game.planet_id == "fronda" and pid == "ceniza" and _robots_wanted() > Game.count("robot_core"):
		var core := _feature("core")
		if not core.is_empty() and core.sig.contains("core"):
			core["note"] = tr("gd_note_cores").format({"n": Game.count("robot_core"), "m": _robots_wanted()})
			return core
	# Lo que allí no se puede conseguir se lleva hecho: primero lo de este planeta.
	var pack := _items(_pack(pid), tr("gd_trip").format({"p": tr("planet_" + pid)}))
	if pack.is_empty() or pack.get("away", false):
		var crew := _crew(pid)
		if not crew.is_empty():
			return crew
	if not pack.is_empty():
		if pack.note == "":
			pack["note"] = tr("gd_note_pack").format({"p": tr("planet_" + pid)})
		return pack
	return _fly(pid)

## Despegar hacia un planeta. Sin combustible ni forma de hacerlo aquí, la vuelta a FRONDA es gratis.
func _fly(pid: String) -> Dictionary:
	var beacon: Node = _colony().find_one("beacon")
	if beacon == null:
		return {}
	var stop: Dictionary = Game.world.systems.travel_block()
	if not stop.is_empty():
		return _step("wait:travel", "", {}, {"text": stop.text, "wait": true, "secs": stop.secs, "hint": tr("gd_h_wait")})
	var have := Game.count("fuel_cell")
	var makes := _local("fuel_cell", Game.planet_id)
	var free: bool = have < StationPanel.TRAVEL_FUEL and (pid == "fronda" or not makes)
	var extra := {"focus": {"button": "travel:" + pid}}
	if free:
		extra = {"focus": {"button": "travel:fronda"}, "firm": pid != "fronda", "note": tr("gd_note_free") if pid != "fronda" else ""}
		pid = "fronda"
	elif makes:
		var need := StationPanel.TRAVEL_FUEL + (0 if _local("fuel_cell", pid) else SPARE_FUEL)
		var fuel := _item("fuel_cell", need)
		if not fuel.is_empty():
			return fuel
	if _inside(beacon):
		return _step("travel:" + pid, "gd_travel_free" if free else "gd_travel_pick", {"p": tr("planet_" + pid), "b": tr("ui_emergency")}, extra)
	extra.merge({"keys": "E", "pos": beacon.global_position, "name": tr("bld_beacon"), "size": beacon.radius})
	return _step("travel:" + pid, "gd_travel", {"p": tr("planet_" + pid)}, extra)

## Un planeta que aún no está abierto se abre siguiendo la historia.
func _story() -> Dictionary:
	if "story" in _path:
		return {}
	_path.append("story")
	var s := _quest(Quests.current_main())
	_path.pop_back()
	if not s.is_empty() and s.note == "":
		s["note"] = tr("gd_note_story")
	return s

## Robots que faltan para las próximas misiones que los piden.
func _robots_wanted() -> int:
	for pid in Data.planet_order:
		var n := 0
		for q in Data.quests.get("main", {}).get(pid, []):
			if not Quests.is_done(q.id):
				for o in q.get("obj", []):
					if o.t == "robots":
						n = maxi(n, int(o.n))
		if n > 0:
			return maxi(0, n - Game.companions.size())
	return 0

func _factory_near() -> bool:
	return _has_building("robot_factory", Game.planet_id) or _built_on("robot_factory") != ""

## Montar los robots que pide la próxima misión de un planeta que no tiene la fábrica.
func _crew(pid: String) -> Dictionary:
	if _has_building("robot_factory", pid) or not _factory_near():
		return {}
	for q in Data.quests.get("main", {}).get(pid, []):
		if Quests.is_done(q.id):
			continue
		for o in q.get("obj", []):
			if o.t == "robots" and int(o.n) > Game.companions.size():
				return _recipe(_find_recipe("id", "robot"), int(o.n) - Game.companions.size())
		break
	return {}

func _transmit() -> Dictionary:
	var t: Node = _colony().find_one("transmitter")
	if t == null:
		return _building("transmitter")
	if not Game.has_flag("node_online"):
		return _node()
	if not t.powered and t._t > 1.5:
		return _stopped(t)
	if _inside(t):
		return _step("transmit", "gd_transmit_now", {}, {"focus": {"button": "transmit"}})
	return _step("transmit", "gd_transmit", {}, {"keys": "E", "pos": t.global_position, "name": tr("bld_transmitter"), "size": t.radius})

func _node() -> Dictionary:
	var n: Node = _colony().find_one("node_station")
	if n == null:
		return _building("node_station")
	for s in SHIPS:
		if not Game.has_upgrade(s):
			return _recipe(_find_recipe("upgrade", s), 1)
	if not n.powered and n._t > 1.5:
		return _stopped(n)
	if _inside(n):
		return _step("node", "gd_node_now", {}, {"focus": {"button": "node"}})
	return _step("node", "gd_node", {}, {"keys": "E", "pos": n.global_position, "name": tr("bld_node_station"), "size": n.radius})
