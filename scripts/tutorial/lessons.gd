extends Node
## Motor de lecciones: enseña una sola cosa cada vez, justo cuando aparece por primera vez.
## Las lecciones viven en data/lessons.json y las de cada mecánica, en data/lessons/<id>.json;
## sus textos, en tools/i18n/s_lessons.py y m_<id>.py (ls_<id>_title, ls_<id>_text, si pide hacer algo ls_<id>_do y, para la ayuda, ls_<id>_more).
##
## Campos de una lección:
##   when    condiciones para que salga (todas); «a|b» vale con una de las dos
##   done    con cualquiera de estas se da por aprendida, se haya visto la tarjeta o no
##   until   lo mismo, pero solo cuenta mientras la tarjeta está en pantalla
##   keys    teclas de lo que hay que hacer      spot    parte de la interfaz que se ilumina
##   urgent  se cuela en la cola                 during  «placing»: sale mientras se construye
##   now     va de lo que se está haciendo ahora: pasa delante de lo que puede esperar
##   guide   lo que hace el botón «Guíame»: una práctica (practices.gd) o «pin:build:<edificio>»
##   quiet   no saca tarjeta: va directa a la ayuda (F1)
##   inside  sale dentro de un lugar cerrado (una grieta); las demás esperan fuera
##
## Una lección espera su turno mientras se cumpla `when`; si su momento pasa sin haber salido,
## queda como «nueva» en la ayuda y tiene otra oportunidad la próxima vez que se cumpla. La que
## presenta una práctica sale cuando empieza la práctica, y mientras dura solo salen las suyas y
## lo que no puede esperar.
## Estado por lección en Game.guide_state.lessons: s = new | seen | done, n = veces mostrada.

const Card := preload("res://scripts/tutorial/lesson_card.gd")
const StationPanel := preload("res://scripts/ui/station_panel.gd")
const TOPICS := ["survive", "colony", "night", "explore", "robots", "travel"]
# Segundos sin ninguna tarjeta antes de que salga otra: de la práctica en marcha, urgente, de lo
# que se está haciendo ahora y del resto.
const CALM := [2.0, 3.0, 24.0, 24.0]           # en los primeros pasos…
const CALM_FREE := [2.0, 3.0, 12.0, 45.0]      # …y después, cuando ya se juega a su aire
const AGAIN := 300.0           # una lección sin practicar puede volver a salir tras este rato
const MAX_SHOWS := 2
const WATCH := ["probe", "hollow", "altar", "pearl", "vent"]

static var _list: Array = []
static var _facts := {}

var hud: Node
var skip_known := false        # partida de antes de la guía: lo que ya se vive no se explica
var card: PanelContainer
var current := {}
var _quiet := 15.0             # segundos sin ninguna tarjeta; la primera no sale nada más aterrizar
var _waiting: Array = []       # lecciones cuyo momento es ahora
var _yaw := INF
var _dist := 0.0
var _watched := {}             # trozo del mundo -> cosas señaladas en WATCH
var _slow := 0.0               # segundos seguidos con la red corta de energía

static func all() -> Array:
	if _list.is_empty():
		_list = JSON.parse_string(FileAccess.get_file_as_string("res://data/lessons.json")).lessons
		for f in DirAccess.get_files_at("res://data/lessons"):
			if f.ends_with(".json"):
				for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/lessons/" + f)).lessons:
					_list.append(l.merged({"sys": f.get_basename()}))
	return _list

## Texto de una lección con sus números puestos. part: title, text, do o more; "" si no tiene.
static func text(id: String, part: String) -> String:
	var key := "ls_%s_%s" % [id, part]
	var t := String(TranslationServer.translate(key))
	return t.format(facts()) if t != key else ""

## Números que citan los textos. Salen de los datos para que una lección no se quede vieja
## cuando cambia el equilibrio del juego.
static func facts() -> Dictionary:
	if not _facts.is_empty():
		return _facts
	var b := Data.buildings
	var f := {
		"grid": b.beacon.grid_range, "pylon": b.pylon.grid_range, "lamp": b.lamp.light,
		"beacon_w": b.beacon.power, "solar_w": b.solar.solar, "geo_w": b.geothermal.power,
		"harvest_m": b.harvester.auto.range, "extract_m": b.extractor.auto.range,
		"plasma_s": b.plasma_condenser.period, "dock_m": b.drydock.radius * 2.0,
		"node_m": b.node_station.radius * 2.0, "node_w": -b.node_station.power,
		"launch": StationPanel.LAUNCH_FUEL, "travel": StationPanel.TRAVEL_FUEL,
		"hull_plate": StationPanel.REPAIR_COST.iron_plate, "hull_circuit": StationPanel.REPAIR_COST.circuit,
		"hull_cell": StationPanel.REPAIR_COST.solar_cell, "robots": Data.game.max_companions,
		"short_pct": (1.0 - Data.planet("ceniza").day_mult) * 100.0, "long_pct": (Data.planet("nacar").day_mult - 1.0) * 100.0,
		"day_min": Data.game.day_hours * Data.game.hour_seconds / 60.0,
	}
	var li := Data.system("light")
	var sky := Data.system("sky")
	f.merge({
		"flasks": li.flasks, "s": li.burn, "n": li.charge,
		"trap": b.lamp.modes.trap.trap, "rod": b.rod.rod, "burst": sky.vents.burst, "burn": sky.vents.burn,
		"near_pct": (Data.system("economy").neighbour.boost - 1.0) * 100.0,
		"pact_pct": Data.system("rifts").pacts.bonus * 100.0, "trail_m": Data.system("search").trail,
	})
	for i in Data.game.phases.size():
		f["h%d" % (i + 1)] = Data.game.phases[i].end
	var names := {"robot": {"alloy": "alloy", "circuit": "circuit"},
		"fuel_cell": {"bioresin": "fc_resin", "crystal": "fc_crystal", "pollen": "fc_pollen"}, "bioresin": {"fiber": "br_fiber", "sap": "br_sap"}}
	for st in Data.recipes:
		for r in Data.recipes[st]:
			for id in names.get(r.id, {}):
				f[names[r.id][id]] = r["in"].get(id, 0)
	for k in f:
		f[k] = str(int(round(f[k])))
	_facts = f
	return f

func _ready() -> void:
	card = Card.new()
	card.hud = hud
	card.closed.connect(_on_closed)
	hud.root.add_child(card)
	hud.root.move_child(card, hud.backdrop.get_index())
	hud.place(card, Control.PRESET_CENTER_LEFT, 16)
	Events.tutorial_event.connect(did)
	Events.building_placed.connect(func(id, _n): did("build:" + id))
	Events.window_opened.connect(func(kind): did("window:" + kind))

# ------------------------------------------------------------------ estado
func state(id: String) -> String:
	return Game.guide_state.lessons.get(id, {}).get("s", "")

func _set_state(id: String, s: String) -> void:
	if not Game.guide_state.lessons.has(id):
		Game.guide_state.lessons[id] = {"n": 0}
	Game.guide_state.lessons[id]["s"] = s

## Apunta que el jugador ya ha hecho algo. «mode:solar:blue» cuenta también como «mode:solar» y
## como «mode».
func did(kind: String) -> void:
	kind = kind.trim_suffix(":")
	while kind != "":
		Game.guide_state.did[kind] = true
		kind = kind.substr(0, maxi(0, kind.rfind(":")))

## Lecciones que aún no se han leído y ya no esperan su turno: la ayuda las marca como nuevas.
func unread() -> int:
	return all().filter(func(l): return state(l.id) == "new" and not l in _waiting).size()

func mark(id: String, s: String) -> void:
	if state(id) != "done":
		_set_state(id, s)

func restart() -> void:
	Game.guide_state.lessons.clear()
	Game.guide_state.did.clear()
	_waiting.clear()
	_yaw = INF
	hud.tutorial.practices.restart()
	current = {}
	card.dismiss()
	_quiet = CALM[3] - 2.0

# ------------------------------------------------------------------ bucle
func tick(delta: float) -> void:
	_poll(delta)
	if skip_known:
		skip_known = false
		for l in all():
			if state(l.id) == "" and not l.has("sys") and _all(l.when):
				_set_state(l.id, "seen")
	if current.is_empty():
		_quiet += delta
	var off: bool = hud.tutorial.mode() == "off"
	_waiting.clear()
	for l in all():
		var s := state(l.id)
		if s == "done":
			continue
		var shown: bool = current.get("id", "") == l.id
		if _any(l.get("done", [])) or (shown and _any(l.get("until", []))):
			_set_state(l.id, "done")
			if shown:
				card.complete()
			continue
		if shown or (s == "seen" and not _again(l)) or not _all(l.when):
			continue
		if s == "":
			_set_state(l.id, "seen" if off else "new")
		if not l.get("quiet", false):
			_waiting.append(l)
	if current.is_empty():
		if not off:
			_show_next()
	elif not _fits(current):
		make_room()

## ¿Pide hacer algo? Entonces no basta con leerla.
static func _practice(l: Dictionary) -> bool:
	return l.has("done") or l.has("until")

## Una lección que no se llegó a practicar puede volver a salir más tarde.
func _again(l: Dictionary) -> bool:
	var e: Dictionary = Game.guide_state.lessons[l.id]
	var n := int(e.get("n", 0))
	return _practice(l) and n > 0 and n < MAX_SHOWS and float(Game.guide_state.t) - float(e.get("at", 0.0)) > AGAIN

## Turno de una lección: 0 la de la práctica en marcha, 1 lo urgente, 2 lo de ahora, 3 lo demás.
func _rank(l: Dictionary) -> int:
	if hud.tutorial.practices.covers(l.id):
		return 0
	return 1 if l.get("urgent", false) else (2 if l.get("now", false) else 3)

## ¿Es de aquí? Dentro de una grieta no se habla de lo de fuera, ni al revés.
func _fits(l: Dictionary) -> bool:
	return (Game.world.interior != null) == l.get("inside", false)

func _show_next() -> void:
	if _waiting.is_empty() or hud.window != null or hud.talking() or hud.tutorial.summary_open():
		return
	var practices: RefCounted = hud.tutorial.practices
	var pick := {}
	var best := 4
	for l in _waiting:
		var r := _rank(l)
		if r >= best or not _fits(l) or practices.leads(l.id) or (r == 3 and practices.on() != ""):
			continue
		if hud.build_ctrl.active and not l.get("urgent", false) and l.get("during", "") != "placing":
			continue
		pick = l
		best = r
	if pick.is_empty() or _quiet < (CALM if hud.tutorial.act1_on() else CALM_FREE)[best]:
		return
	current = pick
	_set_state(pick.id, "seen")
	var e: Dictionary = Game.guide_state.lessons[pick.id]
	e["n"] = int(e.get("n", 0)) + 1
	e["at"] = Game.guide_state.t
	card.show_lesson(pick)

## La tarjeta que haya deja el sitio a algo que no puede esperar y vuelve a la cola, como si no
## hubiera salido.
func make_room() -> void:
	if current.is_empty():
		return
	if state(current.id) != "done":
		_set_state(current.id, "new")
		Game.guide_state.lessons[current.id]["n"] = int(Game.guide_state.lessons[current.id].get("n", 1)) - 1
	current = {}
	_quiet = CALM[0] - 0.5
	card.leave()

func _on_closed(by_player: bool) -> void:
	if current.is_empty():
		return
	var id: String = current.id
	if state(id) != "done":
		if not _practice(current):
			_set_state(id, "done")
		elif by_player:
			Game.guide_state.lessons[id]["n"] = MAX_SHOWS
	current = {}
	_quiet = 0.0

## Lo que no avisa con una señal se mira aquí.
func _poll(delta: float) -> void:
	var w: Node = Game.world
	var p: Node = w.player
	var rig: Node = w.camera_rig
	if _yaw == INF:
		_yaw = rig.yaw_target
		_dist = rig.distance_target
	elif absf(rig.yaw_target - _yaw) > 1.0 or absf(rig.distance_target - _dist) > 3.0:
		did("camera")
	if p.driving:
		did("drive")
		if Input.is_action_pressed("sprint"):
			did("turbo")
	elif Input.is_action_pressed("sprint") and p.velocity.length() > 5.0:
		did("sprint")
	if p._scan_cd > 0.0:
		did("scan")
	if p._pulse_cd > 0.0:
		did("pulse")
	for b in w.colony.buildings:
		if b.repeat_recipe != "":
			did("repeat")
		if b.queue.size() > 0:
			did("enqueue")
	_slow = _slow + delta if Game.power_consumed > 0.0 and w.colony.efficiency < 0.7 else 0.0

# ------------------------------------------------------------------ condiciones
func _all(list: Array) -> bool:
	return list.all(check)

func _any(list: Array) -> bool:
	return list.any(check)

## Evalúa una condición con forma «nombre:a:b». Un «!» delante la niega y «|» separa alternativas.
func check(c: String) -> bool:
	if "|" in c:
		return _any(Array(c.split("|")))
	if c.begins_with("!"):
		return not check(c.substr(1))
	var a := c.split(":")
	var x := a[1] if a.size() > 1 else ""
	var col: Node = Game.world.colony
	match a[0]:
		"act1": return hud.tutorial.act1_on()
		"free": return not hud.tutorial.act1_on()
		"time": return float(Game.guide_state.t) >= float(x)
		"did": return Game.guide_state.did.has(c.substr(4))
		"quest": return Quests.current_main().get("id", "") == x
		"quest_done": return Quests.is_done(x)
		"side_quest": return Quests.active().any(func(q): return Data.robots.has(q.owner))
		"have": return Game.count(x) >= int(a[2])
		"parts": return Game.parts_found.size() >= int(x)
		"built": return col.count(x) > 0
		"flag": return Game.has_flag(c.substr(5))
		"upgrade": return Game.has_upgrade(x)
		"robots": return Game.companions.size() >= int(x)
		"sad_robot": return Game.companions.any(func(r): return float(r.get("mood", 70.0)) < float(x))
		"planet": return Game.planet_id == x
		"phase": return Clock.phase in x.split(",")
		"hours": return Clock.hour >= float(x) and Clock.hour < float(a[2])
		"battery_below": return Game.battery < Game.battery_max * float(x)
		"battery_above": return Game.battery > Game.battery_max * float(x)
		"harvested": return int(Game.stats.get("harvested", 0)) >= int(x)
		"offline": return col.buildings.any(func(b): return b.needs_grid() and not b.connected and b._t > 2.0)
		"brownout": return _slow > float(x)
		"placing": return hud.build_ctrl.active
		"dark": return Game.world.player._in_dark()
		"far": return _far(float(x))
		"near": return _near(x, float(a[2]))
		"sys": return Game.world.systems.check(c)
	push_warning("Lección con una condición desconocida: " + c)
	return false

func _far(dist: float) -> bool:
	var b: Node = Game.world.colony.find_one("beacon")
	return b != null and b.global_position.distance_to(Game.world.player.global_position) > dist

func _near(kind: String, dist: float) -> bool:
	var w: Node = Game.world
	var me: Vector3 = w.player.global_position
	for f in w.features:
		if f.kind == kind and Vector2(f.pos.x - me.x, f.pos.y - me.z).length() < dist and not Game.planet_state().harvested.has(f.id):
			return true
	if not kind in WATCH:
		return false
	for key in w.chunks:
		if not _watched.has(key):
			_watched[key] = w.chunks[key].things.filter(func(t): return t.k in WATCH)
		for t in _watched[key]:
			if t.k == kind and t.alive and Vector2(t.p.x - me.x, t.p.z - me.z).length() < dist:
				return true
	return false
