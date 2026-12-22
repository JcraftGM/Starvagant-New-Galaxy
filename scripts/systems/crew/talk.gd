extends Node
## Lo que dicen los robots: frases que saben qué ha pasado, charlas de pareja y peticiones.
## Las frases salen de Game.facts (Game.note) y cada robot comenta cada hecho una sola vez.
## Los textos, en tools/i18n/m_crew.py: rob_<robot>_<hecho>, pair_<a>_<b>_<n>, req_<id>_ask y _thanks.

const LINES := ["night_ok", "night_bad", "part", "trip", "sad", "low"]

var crew: GameSystem
var _gap := 0.0                # respiro entre dos frases
var _t := 0.0
var _script: Array = []        # charla en marcha: [[robot, clave], …]
var _script_t := 0.0
var _end := Callable()

func _state(key: String) -> Dictionary:
	return crew.state.get_or_add(key, {})

func quiet() -> bool:
	return _gap <= 0.0 and _script.is_empty()

func spoke() -> void:
	_gap = crew.cfg.talk.gap

func tick(delta: float) -> void:
	_gap = maxf(0.0, _gap - delta)
	_play(delta)
	_trip(delta)
	_t -= delta
	if _t <= 0.0:
		_t = 1.0
		_pairs(1.0)
		_ask()
		_check()

func _name(rid: String) -> String:
	return Data.robots[rid].name

func _near(rid: String, range_m: float) -> bool:
	var n: Node = crew.robot(rid)
	return n != null and n.visible and n.duty() in ["", "follow"] and crew.flat(n.global_position, crew.world.player.global_position) < range_m

# ------------------------------------------------------------------ frases sueltas
func chatter(n: Node) -> float:
	if quiet() and not crew.world.hud.talking() and n.duty() in ["", "follow"] and _near(n.rid, crew.cfg.talk.near):
		var l := line(n.rid)
		crew.say(n.rid, l[0], l[1])
		Sfx.play("robot_voice_%d" % n.info.voice, -14.0, randf_range(0.95, 1.05))
	return randf_range(crew.cfg.talk.every[0], crew.cfg.talk.every[1])

## Qué tiene que decir este robot: [clave, huecos]. Primero, lo que acaba de pasar.
func line(rid: String) -> Array:
	var said: Dictionary = _state("said").get_or_add(rid, {})
	for l in _news(rid):
		if said.get(l[0], -1.0) != l[2] and tr("rob_%s_%s" % [rid, l[0]]) != "rob_%s_%s" % [rid, l[0]]:
			said[l[0]] = l[2]
			return ["rob_%s_%s" % [rid, l[0]], l[1]]
	return ["rob_%s_idle_%d" % [rid, 1 + randi() % 4], {}]

## Hechos de los que puede hablar: [[frase, huecos, cuándo]]. Los de hace mucho ya no cuentan.
func _news(rid: String) -> Array:
	var out := []
	var night := _fresh("night")
	if not night.is_empty():
		var bad: float = float(night.get("lost", night.get("hits", 0)))
		out.append(["night_bad" if bad > 0.0 else "night_ok", {}, night.at])
	var part := _fresh("part")
	if not part.is_empty():
		out.append(["part", {"x": tr("a_part_" + part.part)}, part.at])
	var trip := _fresh("trip")
	if trip.get("robot", "") == rid:
		out.append(["trip", {}, trip.at])
	var day := float(Clock.day)
	var low: float = crew.cfg.talk.low_mood
	if float(Game.companion(rid).get("mood", 70.0)) < low:
		out.append(["low", {}, day])
	var sad := _sad(rid)
	if sad != "":
		out.append(["sad", {"n": _name(sad)}, day])
	return out

func _fresh(what: String) -> Dictionary:
	var f: Dictionary = Game.last_fact(what)
	return f if not f.is_empty() and Game.abs_hours() - float(f.at) < crew.cfg.talk.fresh else {}

## Otro robot que esté de mal humor, o "".
func _sad(but: String) -> String:
	for c in Game.companions:
		if c.id != but and float(c.get("mood", 70.0)) < crew.cfg.talk.low_mood:
			return c.id
	return ""

# ------------------------------------------------------------------ parejas
func pair_key(a: String, b: String) -> String:
	for list in [crew.cfg.pairs, crew.cfg.clashes]:
		for p in list:
			if a in p and b in p:
				return "%s_%s" % [p[0], p[1]]
	return ""

func knows(a: String, b: String) -> bool:
	return _state("pairs").has(pair_key(a, b))

## Cuando dos que se llevan bien (o mal) pasan un rato juntos y RIKO está cerca, hablan entre
## ellos: así se descubre. Su efecto cuenta desde el principio.
func _pairs(delta: float) -> void:
	var heard: Dictionary = _state("together")
	for list in [crew.cfg.pairs, crew.cfg.clashes]:
		for p in list:
			var key := "%s_%s" % [p[0], p[1]]
			if _state("pairs").has(key) or not crew.together(p[0], p[1]):
				continue
			heard[key] = float(heard.get(key, 0.0)) + delta
			if heard[key] < crew.cfg.pair_talk or not quiet() or crew.world.hud.talking() or not _near(p[0], 22.0) or not _near(p[1], 22.0):
				continue
			heard.erase(key)
			_talk([[p[0], "pair_%s_1" % key], [p[1], "pair_%s_2" % key], [p[0], "pair_%s_3" % key]], _met.bind(p[0], p[1], key, list == crew.cfg.pairs))
			return

func _met(a: String, b: String, key: String, good: bool) -> void:
	_state("pairs")[key] = true
	var pct := absf((crew.cfg.pair_bonus if good else crew.cfg.clash_bonus) - 1.0) * 100.0
	Events.toast.emit(tr("crew_pair_good" if good else "crew_pair_bad").format({"a": _name(a), "b": _name(b), "n": int(round(pct))}),
		Color("8dff9a") if good else Color("ff9a7a"))
	Events.tutorial_event.emit("crew_pair:" + key)

func _talk(lines: Array, end: Callable = Callable()) -> void:
	_script = lines
	_script_t = 0.0
	_end = end

func _play(delta: float) -> void:
	if _script.is_empty():
		return
	_script_t -= delta
	if _script_t > 0.0:
		return
	var l: Array = _script[0]
	if l.size() == 0:
		_script.clear()
		if _end.is_valid():
			_end.call()
		return
	_script_t = 2.2 + tr(l[1]).length() * 0.045
	crew.say(l[0], l[1], {}, _script_t + 0.6)
	Sfx.play("robot_voice_%d" % Data.robots[l[0]].voice, -10.0, randf_range(0.95, 1.05))
	_script.pop_front()
	if _script.is_empty():
		_script.append([])

# ------------------------------------------------------------------ peticiones
## Peticiones abiertas: robot -> {id, heard, got, n, who…}. No caducan ni castigan.
func open() -> Dictionary:
	return _state("req")

func request(rid: String) -> Dictionary:
	return open().get(rid, {})

func info_of(rid: String) -> Dictionary:
	for r in crew.cfg.requests.list.get(rid, []):
		if r.id == request(rid).get("id", ""):
			return r
	return {}

## ¿Quiere hablar con RIKO? (petición sin contar, o lista para entregar)
func wants(rid: String) -> bool:
	var r := request(rid)
	return not r.is_empty() and (not r.get("heard", false) or can_deliver(rid))

func can_deliver(rid: String) -> bool:
	var i := info_of(rid)
	return i.get("t", "") == "bring" and request(rid).get("heard", false) and Game.has_items(i.items)

## Cada cierto tiempo, un robot pide algo que tenga que ver con lo último que ha pasado.
func _ask() -> void:
	var now := Game.abs_hours()
	if Game.companions.is_empty():
		return
	if not crew.state.has("req_next"):
		crew.state["req_next"] = now + crew.cfg.requests.first
	if now < float(crew.state.req_next) or open().size() >= int(crew.cfg.requests.open) or not quiet():
		return
	var pool := []
	for c in Game.companions:
		if open().has(c.id) or not c.get("duty", "") in ["", "follow"] or not _near(c.id, 60.0):
			continue
		for r in crew.cfg.requests.list.get(c.id, []):
			if r.id != _state("req_last").get(c.id, "") and _suits(r, c.id):
				pool.append([c.id, r])
				if r.after != "":        # lo que viene a cuento, antes
					pool.append([c.id, r])
					pool.append([c.id, r])
	if pool.is_empty():
		return
	var got: Array = pool[randi() % pool.size()]
	var rid: String = got[0]
	var r: Dictionary = {"id": got[1].id, "heard": false, "secs": 0.0}
	if got[1].t == "meet":
		r["who"] = _friend(rid, got[1])
	elif got[1].t == "build":
		r["n"] = crew.world.colony.count(got[1].v) + 1
	open()[rid] = r
	_state("req_last")[rid] = got[1].id
	crew.state["req_next"] = now + randf_range(crew.cfg.requests.every[0], crew.cfg.requests.every[1])
	Events.toast.emit(tr("crew_asks").format({"n": _name(rid)}), Color(Data.robots[rid].color))
	crew.say(rid, "crew_psst")
	Events.tutorial_event.emit("crew_asks:" + rid)

func _suits(r: Dictionary, rid: String) -> bool:
	if r.t == "meet" and _friend(rid, r) == "":
		return false
	match r.after:
		"": return true
		"sad": return _sad(rid) != ""
	return not _fresh(r.after).is_empty() and _fresh(r.after).get("robot", "") != rid or r.after == "trip" and _fresh("trip").get("robot", "") == rid

## Con quién hay que hablar: el que está de mal humor, el recién llegado u otro cualquiera.
func _friend(rid: String, r: Dictionary) -> String:
	if r.after == "sad":
		return _sad(rid)
	if r.after == "robot":
		return _fresh("robot").get("robot", "")
	var others := Game.companions.filter(func(c): return c.id != rid)
	return others[randi() % others.size()].id if not others.is_empty() else ""

func hear(rid: String) -> void:
	if open().has(rid):
		open()[rid]["heard"] = true

## Texto de la petición, con lo que falta.
func ask_text(rid: String) -> String:
	return tr("req_%s_ask" % request(rid).id).format({"n": _name(request(rid).who) if request(rid).has("who") else ""})

func progress(rid: String) -> String:
	var i := info_of(rid)
	var r := request(rid)
	match i.get("t", ""):
		"bring": return UiTheme.cost_text(i.items)
		"trip":
			var t := tr("crew_req_trip_at").format({"p": tr("phase_" + i.phase)}) if i.has("phase") else tr("crew_req_trip")
			return "%s · %d/%d s" % [t.format({"m": int(i.far)}), int(r.get("secs", 0.0)), int(i.secs)]
		"build": return tr("obj_build") % tr("bld_" + i.v)
		"meet": return tr("crew_req_meet").format({"n": _name(r.who)})
	return ""

func deliver(rid: String) -> bool:
	if not can_deliver(rid) or not Game.take_items(info_of(rid).items):
		return false
	_thank(rid)
	return true

## Lejos de la colonia, con ese robot y a la hora que quería.
func _trip(delta: float) -> void:
	for rid in open():
		var i := info_of(rid)
		if i.get("t", "") != "trip" or not open()[rid].heard or not crew.with_riko(rid) or i.has("phase") and Clock.phase != i.phase:
			continue
		if crew.flat(crew.world.player.global_position, crew.home()) > i.far:
			open()[rid]["secs"] = float(open()[rid].get("secs", 0.0)) + delta

## Hablar con alguien también puede ser lo que había pedido otro.
func met(rid: String) -> void:
	for other in open().keys():
		if info_of(other).get("t", "") == "meet" and open()[other].get("who", "") == rid and open()[other].heard:
			_thank(other)

func _check() -> void:
	for rid in open().keys():
		var i := info_of(rid)
		if i.is_empty() or Game.companion(rid).is_empty():
			open().erase(rid)
			continue
		match i.t:
			"trip":
				if open()[rid].secs >= i.secs:
					_thank(rid)
			"build":
				if open()[rid].heard and crew.world.colony.count(i.v) >= int(open()[rid].n):
					_thank(rid)

func _thank(rid: String) -> void:
	var i := info_of(rid)
	open().erase(rid)
	var c := Game.companion(rid)
	c["mood"] = minf(100.0, float(c.get("mood", 70.0)) + crew.cfg.requests.mood)
	var n: Node = crew.robot(rid)
	for id in i.gift:
		Game.add_item(id, int(i.gift[id]), n.global_position + Vector3.UP * 2.2, true)
	Events.say.emit(_name(rid), tr("req_%s_thanks" % i.id))
	Events.toast.emit(tr("crew_thanks").format({"n": _name(rid), "m": int(crew.cfg.requests.mood)}), Color("8dff9a"))
	Sfx.play("quest_done", -6.0)
	n.model.saludar()
	Events.tutorial_event.emit("crew_thanks:" + rid)
