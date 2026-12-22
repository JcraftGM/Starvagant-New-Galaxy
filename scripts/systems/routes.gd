extends GameSystem
## Rutas entre mundos (docs/mecanicas/routes.md): se manda una nave con un robot al mando a una
## zona del sistema, y al volver trae lo que guardan las colonias que RIKO dejó atrás y lo que
## encuentra por el camino. Lo que va a pasar se decide al salir, con su propia semilla.
##
## state: flights [{ship, pilot, zone, hours, out, back, ok, cargo {objeto: n}, value}],
##        broken {nave: true}, count, seen {planeta: {echoes, post}} (lo que vio la Grulla antes
##        de que llegue RIKO)
## here:  left_at (hora en la que se fue RIKO), stock {objeto: n} (lo que ha guardado desde entonces)

const BuildingScript := preload("res://scripts/entities/building.gd")
const Economy := preload("res://scripts/systems/economy.gd")
const Guide := preload("res://scripts/tutorial/guide.gd")
const RoutesPanel := preload("res://scripts/ui/routes_panel.gd")
const RouteShip := preload("res://scripts/entities/route_ship.gd")
const COLOR := Color("8fd0ff")
const WALK := "move_to"        # con la mecánica de tripulación es pública; sin ella, _move_to

var _t := 0.0
var _rows: VBoxContainer
var _shown := ""               # lo que enseñan las filas de la interfaz
var _pads := {}                # piloto -> nave que está posada junto a la baliza

func setup() -> void:
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 5)
	_rows.visible = false
	world.hud.status_box.add_child(_rows)
	world.hud.add_action("routes", "ship", "N", "ui_routes", is_open)
	# Un piloto sin vuelo (una partida cortada a medias) vuelve a la colonia.
	for c in Game.companions:
		if c.get("duty", "") == "pilot" and flight_of(c.id).is_empty():
			Game.set_duty(c.id, "")
	_come_home()
	_meet()

func tick(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	for f in flights().duplicate():
		if Game.abs_hours() >= float(f.back):
			_return(f)
	_unload()
	_refresh_rows()

func save() -> void:
	here["left_at"] = Game.abs_hours()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("routes") and is_open() and world.hud.window == null and not world.hud.build_ctrl.active and not get_tree().paused:
		open_panel()
		get_viewport().set_input_as_handled()

func open_panel() -> void:
	var p := RoutesPanel.new()
	p.routes = self
	world.hud.open_window(p)

## Práctica «routes»: abrir el mapa del sistema y mandar una nave.
func guide_practice(_what: String, guide: RefCounted) -> Dictionary:
	if world.hud.window_kind() == "routes_panel":
		return guide._step("press:route", "gd_route_send", {}, {"window": "routes_panel", "focus": {"button": "route:send"}, "hint": tr("gd_h_route")})
	return guide._step("key:routes", "gd_route_open", {}, {"keys": "N", "action": "routes"})

func check(cond: String) -> bool:
	match cond:
		"open": return is_open()
		"ready": return is_open() and flights().is_empty() and not idle_pilots().is_empty() and not ready_ships().is_empty()
		"flying": return not flights().is_empty()
		"sent": return int(state.get("count", 0)) > 0
		"broken": return not state.get("broken", {}).is_empty()
		"stock": return is_open() and left_colonies().any(func(p): return not stock(p).is_empty())
		"trip": return _trip()
	return false

## ¿Lo siguiente es cambiar de planeta y no hay más nave que el Errante? Mandarlo ahora dejaría a
## RIKO en tierra, esperándolo.
func _trip() -> bool:
	if ready_ships() != ["errante"]:
		return false
	return Quests.current_main().get("obj", []).any(func(o): return o.t == "planet") or world.hud.tutorial.step.get("sig", "").begins_with("travel:")

# ------------------------------------------------------------------ quién puede ir y adónde
## Las rutas empiezan en CENIZA, con el Errante arreglado y alguien que lo pilote.
func is_open() -> bool:
	return Game.has_flag("planet_ceniza") and not Game.companions.is_empty()

func flights() -> Array:
	return state.get_or_add("flights", [])

func flight_of(rid: String) -> Dictionary:
	for f in flights():
		if f.pilot == rid:
			return f
	return {}

func flight_with(ship: String) -> Dictionary:
	for f in flights():
		if f.ship == ship:
			return f
	return {}

## Naves que existen ya: el Errante y las que han salido del astillero.
func ships() -> Array:
	return cfg.ships.keys().filter(func(s): return s == "errante" or Game.has_upgrade("ship_" + s))

func is_broken(ship: String) -> bool:
	return state.get("broken", {}).has(ship)

func ready_ships() -> Array:
	return ships().filter(func(s): return not is_broken(s) and flight_with(s).is_empty())

## Robots de la colonia que pueden ponerse a los mandos (el que acompaña a RIKO, no).
func idle_pilots() -> Array:
	return Game.companions.filter(func(c): return c.get("duty", "") == "").map(func(c): return c.id)

func zone(z: String) -> Dictionary:
	for e in cfg.zones:
		if e.id == z:
			return e
	return {}

func zone_open(z: Dictionary) -> bool:
	return Game.has_flag(z.get("unlock", "")) and (not z.has("ship") or z.ship in ships())

## Por qué esta nave no puede ir a esta zona, o "".
func refuses(ship: String, z: Dictionary) -> String:
	return "" if not z.has("ship") or z.ship == ship else tr("route_only").format({"x": ship_name(z.ship)})

## Los nombres de las naves son propios: iguales en los seis idiomas.
func ship_name(ship: String) -> String:
	return cfg.ships[ship].name

# ------------------------------------------------------------------ riesgo y carga
## Riesgo de avería por hora.
func risk(ship: String, pilot: String, z: Dictionary) -> float:
	var r: float = (1.0 - float(z.safe)) * float(cfg.ships[ship].risk) * float(cfg.pilots.get(pilot, {}).get("risk", 1.0))
	if Game.has_upgrade("ship_faro"):
		r *= cfg.faro
	return r * world.systems.mult("route_risk", pilot)

## Probabilidad de volver sin avería.
func chance(ship: String, pilot: String, z: Dictionary, hours: int) -> float:
	return pow(clampf(1.0 - risk(ship, pilot, z), 0.0, 1.0), hours)

## Lo que cabe en la bodega, en titanios.
func hold(ship: String, pilot: String, z: Dictionary, hours: int) -> float:
	return float(z.speed) * hours * float(cfg.unit) * float(cfg.ships[ship].load) * float(cfg.pilots.get(pilot, {}).get("load", 1.0)) * world.systems.mult("route_load", pilot)

## Lo que se encuentra en una zona: solo cosas de planetas que ya se conocen.
func finds(ship: String, z: Dictionary) -> Array:
	var list: Array = cfg.ships[ship].get("crops", z.finds)
	return list.filter(func(i): return not Data.items[i].has("from") or Game.has_flag("planet_" + Data.items[i].from))

## Llena la bodega: primero lo que guardan las colonias, y con el resto, lo que haya en la zona.
func _load_up(ship: String, pilot: String, z: Dictionary, hours: int, r: RandomNumberGenerator) -> Dictionary:
	var total := hold(ship, pilot, z, hours)
	var out := {}
	var left := total - _take_stock(total * float(z.stock), out)
	if cfg.ships[ship].has("crops"):
		left *= cfg.ships[ship].crop_load
	var list := finds(ship, z)
	var kinds := mini(3, list.size())
	for i in kinds:
		var id: String = list.pop_at(r.randi() % list.size())
		var part := left / kinds * r.randf_range(0.8, 1.2)
		out[id] = out.get(id, 0) + maxi(1, roundi(part / _value(id)))
	var coins: float = cfg.pilots.get(pilot, {}).get("coins", 0.0)
	if coins > 0.0:
		out["titanium_coin"] = out.get("titanium_coin", 0) + maxi(1, roundi(total * coins))
	return out

static func _value(id: String) -> float:
	return Data.items.get(id, {}).get("value", 1.0)

func cargo_value(cargo: Dictionary) -> float:
	var v := 0.0
	for id in cargo:
		v += _value(id) * int(cargo[id])
	return v

# ------------------------------------------------------------------ mandar y recibir
func can_send(ship: String, pilot: String, z: String) -> bool:
	return flights().size() < int(cfg.max) and ship in ready_ships() and pilot in idle_pilots() \
		and zone_open(zone(z)) and refuses(ship, zone(z)) == ""

func send(ship: String, pilot: String, z: String, hours: int) -> bool:
	if not can_send(ship, pilot, z):
		return false
	var n := int(state.get("count", 0)) + 1
	state["count"] = n
	var r := RandomNumberGenerator.new()
	r.seed = hash([Game.seed_value, "route", n])
	var fine := r.randf() < chance(ship, pilot, zone(z), hours)
	var cargo := _load_up(ship, pilot, zone(z), hours, r)
	var now := Game.abs_hours()
	flights().append({"ship": ship, "pilot": pilot, "zone": z, "hours": hours, "out": now, "back": now + hours, "ok": fine, "cargo": cargo})
	Game.set_duty(pilot, "pilot")
	_pad(ship, pilot, true)
	Events.say.emit(Data.robots[pilot].name, tr("route_go_%d" % (1 + n % 3)).format({"z": tr("zone_" + z), "s": ship_name(ship)}))
	Events.tutorial_event.emit("route:depart:" + ship)
	_refresh_rows()
	return true

func _return(f: Dictionary) -> void:
	flights().erase(f)
	Game.set_duty(f.pilot, "")
	var c := Game.companion(f.pilot)
	var info: Dictionary = Data.robots[f.pilot]
	var feel: float = cfg.mood.back if f.ok else cfg.mood.broken
	if info.get("likes", "") == "explore":
		feel += cfg.mood.likes
	c["mood"] = clampf(float(c.get("mood", 70.0)) + feel, 0.0, 100.0)
	var at = _pad(f.ship, f.pilot, false)
	if f.ok:
		var parts := []
		for id in f.cargo:
			Game.add_item(id, int(f.cargo[id]), at, true)
			parts.append("%d %s" % [int(f.cargo[id]), tr("item_" + id)])
		Events.toast.emit(tr("route_back").format({"s": ship_name(f.ship), "x": ", ".join(parts)}), COLOR)
		Sfx.play("quest_done", -5.0)
		if cfg.ships[f.ship].has("echo_h"):
			_scouted(maxi(1, int(f.hours) / int(cfg.ships[f.ship].echo_h)))
		Events.say.emit(info.name, tr("route_%s_%s" % [f.zone, f.pilot]))
	else:
		state.get_or_add("broken", {})[f.ship] = true
		Events.toast.emit(tr("route_broken").format({"s": ship_name(f.ship)}), UiTheme.RED)
		Sfx.play("deny", -3.0)
		Events.say.emit(info.name, tr("route_broken_" + f.pilot))
	Game.note("route", {"robot": f.pilot, "ship": f.ship, "zone": f.zone, "hours": f.hours, "ok": f.ok})
	Events.tutorial_event.emit("route:return:" + f.ship)

func repair(ship: String) -> bool:
	if not is_broken(ship) or not Game.take_items(cfg.repair):
		return false
	state.broken.erase(ship)
	Sfx.play("build")
	Events.tutorial_event.emit("route:repair:" + ship)
	return true

func hours_left(f: Dictionary) -> float:
	return maxf(0.0, float(f.back) - Game.abs_hours())

func progress(f: Dictionary) -> float:
	return clampf((Game.abs_hours() - float(f.out)) / maxf(0.01, float(f.back) - float(f.out)), 0.0, 1.0)

## Mientras vuela el Errante, RIKO se queda donde está.
func travel_block() -> Dictionary:
	var f := flight_with("errante")
	if f.is_empty():
		return {}
	var secs := Clock.to_seconds(hours_left(f))
	return {"text": tr("route_block").format({"p": Data.robots[f.pilot].name, "t": Guide.clock(secs)}), "secs": secs}

# ------------------------------------------------------------------ lo que vio la Grulla
## El planeta al que apuntan sus sensores: el siguiente por conocer o, si ya no quedan, aquel en
## el que más ecos faltan.
func scout_target() -> String:
	for pid in Data.planet_order:
		if not Game.has_flag("planet_" + pid):
			return pid
	var best := Game.planet_id
	var most := -1
	for pid in Data.planet_order:
		var total: int = Data.planet(pid).get("specials", {}).get("echo", 6)
		var left := total - Game.echoes.filter(func(e): return e.begins_with("echo_%s_" % pid)).size() - int(state.get("seen", {}).get(pid, {}).get("echoes", 0))
		if left > most:
			most = left
			best = pid
	return best

func _scouted(n: int) -> void:
	var pid := scout_target()
	var seen: Dictionary = state.get_or_add("seen", {}).get_or_add(pid, {"echoes": 0})
	seen.echoes = int(seen.echoes) + n
	Events.toast.emit(tr("route_scouted").format({"n": n, "p": tr("planet_" + pid)}), COLOR)
	if pid == Game.planet_id:
		_meet()

## Al llegar a un planeta que la Grulla ya miró, sus ecos y su sonda salen en el mapa.
func _meet() -> void:
	var seen: Dictionary = state.get("seen", {}).get(Game.planet_id, {})
	var eco: GameSystem = world.systems.get_system("economy")
	if seen.is_empty() or eco == null:
		return
	eco.here["known"] = true
	var list: Array = eco.hidden_echoes()
	for f in list.slice(0, int(seen.echoes)):
		eco.reveal_echo(f.id)
	state.seen.erase(Game.planet_id)

# ------------------------------------------------------------------ las colonias que quedaron atrás
func left_colonies() -> Array:
	return Data.planet_order.filter(func(p): return p != Game.planet_id and not Game.planets_state.get(p, {}).get("buildings", []).is_empty())

static func _own(pid: String) -> Dictionary:
	return Game.planets_state.get(pid, {}).get_or_add("sys", {}).get_or_add("routes", {})

## Lo que tiene guardado ahora mismo una colonia en la que no está RIKO.
func stock(pid: String) -> Dictionary:
	var own := _own(pid)
	var now := Game.abs_hours()
	var hours := now - float(own.get_or_add("left_at", now))
	var kept: Dictionary = own.get_or_add("stock", {})
	if hours > 0.05:
		own.left_at = now
		var top: float = stock_cap(pid)
		var per_hour := rates(pid)
		for id in per_hour:
			kept[id] = minf(maxf(top, float(kept.get(id, 0.0))), float(kept.get(id, 0.0)) + per_hour[id] * hours)
	var out := {}
	for id in kept:
		if int(kept[id]) > 0:
			out[id] = int(kept[id])
	return out

func stock_cap(pid: String) -> float:
	return float(Data.building("beacon").storage + Economy.warehouses(pid))

## Pasa a `out` lo que quepa por `value` titanios: primero lo que menos tiene RIKO, sin que una
## sola cosa llene la bodega. Devuelve lo que ha ocupado.
func _take_stock(value: float, out: Dictionary) -> float:
	var used := 0.0
	for pass_n in 2:
		var all := []
		for pid in left_colonies():
			for id in stock(pid):
				all.append([Game.count(id) + int(out.get(id, 0)), id, pid])
		all.sort_custom(func(a, b): return a[0] < b[0])
		for e in all:
			var share: float = (value - used) * (0.5 if pass_n == 0 else 1.0)
			var kept: Dictionary = _own(e[2]).stock
			var n := mini(int(kept[e[1]]), int(share / _value(e[1])))
			if n <= 0:
				continue
			kept[e[1]] = float(kept[e[1]]) - n
			out[e[1]] = out.get(e[1], 0) + n
			used += n * _value(e[1])
	return used

## Al volver RIKO en persona, la colonia le entrega lo que guardaba. Lo que no le cabe se queda
## esperando a que haga sitio.
func _come_home() -> void:
	if not here.has("left_at") and not here.has("stock"):
		return
	stock(Game.planet_id)
	here.erase("left_at")
	var got := _unload()
	if not got.is_empty():
		var parts := []
		for id in got:
			parts.append("%d %s" % [got[id], tr("item_" + id)])
		Events.toast.emit(tr("route_stock").format({"p": tr("planet_" + Game.planet_id), "x": ", ".join(parts)}), COLOR)

func _unload() -> Dictionary:
	var kept: Dictionary = here.get("stock", {})
	var got := {}
	for id in kept.keys():
		var n := mini(int(kept[id]), Game.room(id))
		if n > 0:
			Game.add_item(id, n)
			got[id] = n
			kept[id] = float(kept[id]) - n
		if int(kept[id]) <= 0:
			kept.erase(id)
	return got

## Lo que produce por hora de juego una colonia con lo que RIKO dejó en ella. Las estaciones no
## fabrican solas; trabajan las máquinas que recogen o cultivan, con la energía media del día.
static func rates(pid: String) -> Dictionary:
	var list: Array = Game.planets_state.get(pid, {}).get("buildings", []).filter(func(e): return e.get("connected", true))
	var made := 0.0
	var spent := 0.0
	for e in list:
		var d := Data.building(e.id)
		var m := _mode(e)
		made += maxf(0.0, d.get("power", 0.0)) + float(d.get("solar", 0.0)) * _mean_sun(m)
		if d.has("auto") or d.has("produce"):
			spent += maxf(0.0, -float(d.get("power", 0.0))) * float(m.get("use", 1.0))
	var power := 1.0 if spent <= 0.0 else clampf(made / spent, 0.0, 1.0)
	var out := {}
	for e in list:
		var one := _makes(pid, e)
		for id in one:
			out[id] = out.get(id, 0.0) + one[id] * power
	return out

static func _mode(e: Dictionary) -> Dictionary:
	return Data.building(e.id).get("modes", {}).get(e.get("extra", {}).get("mode", ""), {})

static func _mean_sun(m: Dictionary) -> float:
	var sum := 0.0
	for i in 46:
		sum += Clock.solar_factor(m.get("alfa", 1.0), m.get("omega", 1.0), i * Clock.day_hours / 46.0)
	return sum / 46.0

static func _makes(pid: String, e: Dictionary) -> Dictionary:
	var d := Data.building(e.id)
	var m := _mode(e)
	var out := {}
	var pace: float = m.get("speed", 1.0)
	if d.has("auto"):
		var near: Dictionary = e.get("extra", {}).get("near", {})
		var kinds: Array = near.keys() if not near.is_empty() else _guess(pid, d.auto.kinds + m.get("kinds", []))
		if kinds.is_empty():
			return out
		var turns: float = Clock.hour_seconds * pace / float(d.auto.period)
		if d.auto.get("infinite", false):
			for k in kinds:
				var y := BuildingScript.vein_yield(k)
				for id in y:
					out[id] = out.get(id, 0.0) + y[id] * turns / kinds.size()
			return out
		# Lo que recoge una Cosechadora depende de lo que tarda en volver a crecer.
		var grown := {}
		var all := 0.0
		for k in kinds:
			grown[k] = float(near.get(k, 2)) * Clock.hour_seconds / maxf(10.0, Kinds.get_kind(k).get("respawn", 60.0))
			all += grown[k]
		for k in kinds:
			var y: Dictionary = Kinds.get_kind(k).get("yield", {})
			for id in y:
				out[id] = out.get(id, 0.0) + y[id] * grown[k] * minf(1.0, turns / maxf(all, 0.001))
	elif d.has("produce"):
		for p in Clock.phases:
			var part: float = (p.end - p.start) / Clock.day_hours
			var grow := BuildingScript.growth(e.id, m, p.id)
			var y := BuildingScript.crop(d, m, p.id)
			for id in y:
				out[id] = out.get(id, 0.0) + y[id] * grow * part * Clock.hour_seconds * pace / float(d.get("period", 20.0))
	return out

## Partidas anteriores a las rutas no apuntaban qué tenía cerca cada máquina: vale lo que hay
## en ese planeta.
static func _guess(pid: String, kinds: Array) -> Array:
	return Guide.natives(pid).filter(func(k): return kinds.any(func(x): return k == x or k.begins_with(x + "_")))

# ------------------------------------------------------------------ la nave junto a la baliza
## La nave baja a por el piloto, o a dejarlo. Devuelve dónde se posa.
func _pad(ship: String, pilot: String, leaving: bool) -> Variant:
	var b: Node = world.colony.find_one("beacon")
	var robot: Node = world.companion_node(pilot)
	if b == null or robot == null:
		return null
	if world.interior != null or b.global_position.distance_to(world.player.global_position) > float(cfg.shown):
		_board(robot, not leaving)
		return null
	var s := RouteShip.new()
	s.setup("ship_" + ship, _landing(b, 6.5), leaving)
	world.add_child(s)
	s.aboard.connect(_board.bind(robot, not leaving))
	s.tree_exited.connect(func():
		if _pads.get(pilot) == s:
			_pads.erase(pilot))
	_pads[pilot] = s
	return s.spot + Vector3.UP * 2.0

## Un sitio llano y libre cerca de la baliza; si no lo hay, la nave espera en el aire.
func _landing(b: Node, r: float) -> Vector3:
	var home: Vector3 = b.global_position
	for i in range(1, 90):
		var a := i * 2.4
		var p: Vector3 = home + Vector3(cos(a), 0, sin(a)) * (9.0 + i * 0.16)
		if world.is_liquid_at(p.x, p.z) or world.colony.buildings.any(func(o): return Vector2(o.global_position.x - p.x, o.global_position.z - p.z).length() < o.radius + r - 1.0):
			continue
		if _pads.values().any(func(o): return is_instance_valid(o) and o.spot.distance_to(p) < 11.0):
			continue
		var h: float = world.height_at(p.x, p.z)
		if [0, 1, 2, 3].any(func(k): return absf(world.height_at(p.x + cos(k * PI / 2) * 3.0, p.z + sin(k * PI / 2) * 3.0) - h) > 0.9):
			continue
		if not world.nearest_thing(p, Vector3.FORWARD, r - 1.0).is_empty():
			continue
		return Vector3(p.x, h, p.z)
	return Vector3(home.x + 6.0, world.height_at(home.x, home.z) + 7.5, home.z + 4.0)

func _board(robot: Node, out: bool) -> void:
	if not is_instance_valid(robot):
		return
	robot.visible = out
	if out:
		var pad = _pads.get(robot.rid)
		var p: Vector3 = pad.spot if is_instance_valid(pad) else world.colony.find_one("beacon").global_position
		p = world.resolve_collision(p + Vector3(randf_range(-2.0, 2.0), 0, 3.5), 0.4)
		p.y = world.height_at(p.x, p.z)
		robot.global_position = p

func companion_tick(robot: Node, delta: float) -> bool:
	if robot.duty() != "pilot":
		return false
	if flight_of(robot.rid).is_empty():
		Game.set_duty(robot.rid, "")
		return false
	var pad = _pads.get(robot.rid)
	if not is_instance_valid(pad):
		robot.visible = false
	elif robot.visible and robot.call(WALK if robot.has_method(WALK) else "_" + WALK, pad.spot, delta, world, 3.2):
		pad.board()
	return true

# ------------------------------------------------------------------ interfaz
func _refresh_rows() -> void:
	var list := flights()
	var key := str(list.map(func(f): return [f.ship, f.pilot, f.back]))
	if key != _shown:
		_shown = key
		for c in _rows.get_children():
			c.queue_free()
		for f in list:
			_rows.add_child(_row(f))
	_rows.visible = not list.is_empty()
	for i in list.size():
		var row: Node = _rows.get_child(_rows.get_child_count() - list.size() + i)
		row.get_node("bar").value = progress(list[i])
		row.get_node("t").text = Guide.clock(Clock.to_seconds(hours_left(list[i])))

func _row(f: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	h.add_child(UiTheme.tex_rect(UiTheme.icon("ship_" + f.ship), 26))
	h.add_child(UiTheme.label(Data.robots[f.pilot].name, 13, UiTheme.readable(Color(Data.robots[f.pilot].color))))
	var bar := UiTheme.bar(COLOR, 6)
	bar.name = "bar"
	bar.max_value = 1.0
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bar)
	var t := UiTheme.label("", 13, UiTheme.DIM)
	t.name = "t"
	t.custom_minimum_size = Vector2(42, 0)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(t)
	return h

func station_section(panel: Control, b: Node) -> void:
	if b.id != "beacon" or not is_open():
		return
	panel.section(tr("ui_routes"), panel.body)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	panel.body.add_child(h)
	h.add_child(UiTheme.wrap(tr("route_about") if flights().is_empty() else tr("route_flying").format({"n": flights().size(), "m": int(cfg.max)}), 14, UiTheme.DIM, 600))
	var push := Control.new()
	push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(push)
	var open := UiTheme.icon_button("ship", tr("route_open"), open_panel)
	panel._mark(open, "route:open")
	h.add_child(open)
