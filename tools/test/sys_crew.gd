extends "res://tools/test/sys_test.gd"
## La tripulación: quién va con RIKO, órdenes, talentos, sitios, peticiones, parejas y guardado.
##   godot --headless --fixed-fps 20 --path . -- --sistema=crew

const ALL := ["brisa", "kobalt", "pixel", "orbita", "musgo", "chatarra", "vigia", "lira"]
var crew: Node
var home: Vector3

## Entera, o por partes que no dependen unas de otras: --parte=robots | habla | sitios | <planeta>.
func run() -> void:
	Game.guide_state["act1"] = true
	Clock.hour = 9.0
	_find()
	var part := ""
	for a in OS.get_cmdline_user_args():
		part = a.trim_prefix("--parte=") if a.begins_with("--parte=") else part
	if part in ["", "robots"]:
		await _old_save()
		await _offer()
		await _follow()
		await _orders()
		await _talents()
	for r in ALL:
		await wake(r)
	if part in ["", "habla"]:
		await _pairs()
		await _requests()
	if part in ["", "sitios"]:
		await _spots()
		await _keep()
	for pid in ["ceniza", "nacar", "umbra"]:
		if part in ["", pid]:
			await _planet(pid)

func _find() -> void:
	crew = w.systems.get_system("crew")
	home = w.colony.find_one("beacon").global_position

func wake(rid: String) -> Node:
	if Game.companion(rid).is_empty():
		Game.companions.append({"id": rid, "task": "rest", "mood": 70.0, "missions": 0, "perks": []})
		Events.companions_changed.emit()
		await frames(2)
	return crew.robot(rid)

func only(list: Array) -> void:
	for r in crew.party():
		if not r in list:
			crew.leave(r)
	for r in list:
		await wake(r)
		if Game.duty(r) != "follow":
			ok(crew.join(r), r + " se une")
	await frames(2)

func far(a: Node, b: Vector3) -> float:
	return crew.flat(a.global_position, b)

## Suelo seco y despejado a unos metros de la Baliza, o de otro punto.
func open_ground(dist: float, center: Vector3 = home) -> Vector3:
	for i in 200:
		var a := i * 2.4
		var p := center + Vector3(cos(a), 0, sin(a)) * (dist + i * 0.1)
		if not w.is_liquid_at(p.x, p.z) and w.resolve_collision(p, 0.6).distance_to(p) < 0.1 and w.nearest_thing(p, Vector3.FORWARD, 2.5).is_empty():
			p.y = w.height_at(p.x, p.z)
			return p
	bad.append("no hay suelo despejado a %d m" % dist)
	return home

func spot(kind: String) -> Node:
	for s in crew.spots.list:
		if s.kind == kind:
			return s
	return null

# ------------------------------------------------------------------ partidas de antes
func _old_save() -> void:
	# Un robot de la 0.7.1: sin «duty» y sin nada de esta mecánica en la partida.
	Game.companions.append({"id": "kobalt", "task": "stone", "mood": 60.0, "missions": 1, "perks": []})
	Game.systems.erase("crew")
	Game.planet_state().get("sys", {}).erase("crew")
	await reload()
	_find()
	ok(crew.party().is_empty() and Game.duty("kobalt") == "", "en una partida antigua nadie sale solo")
	ok(crew.slots() == 1, "un sitio en la tripulación")
	ok(crew.robot("kobalt") != null, "el robot sigue en la colonia")
	ok(crew.spots.list.size() == crew.cfg.spots.fronda.size(), "los sitios aparecen también en partidas antiguas")

# ------------------------------------------------------------------ la Fábrica
func _offer() -> void:
	var o: Array = crew.offer()
	ok(o.size() == 3 and not "kobalt" in o, "tres núcleos entre los que elegir")
	ok(crew.offer() == o, "la oferta no cambia al volver a mirar")
	crew.pick(o[2])
	await build("robot_factory", home + Vector3(12, 0, 0))
	var f: Node = w.colony.find_one("robot_factory")
	w.hud.open_station(f)
	await frames(3)
	ok(w.hud.window != null, "la Fábrica se abre")
	w.hud.close_window()
	w.on_upgrade("robot", f)
	await frames(2)
	ok(not Game.companion(o[2]).is_empty() and Game.companions.size() == 2, "despierta el elegido")
	ok(Game.last_fact("robot").get("robot", "") == o[2], "queda apuntado quién ha despertado")
	ok(not o[2] in crew.offer() and crew.offer().size() == 3, "salen otros tres")
	for r in ALL:
		await wake(r)
	ok(crew.offer().is_empty(), "con los ocho despiertos no hay oferta")
	Game.companion("kobalt")["task"] = "rest"

# ------------------------------------------------------------------ ven conmigo
func _follow() -> void:
	var p := open_ground(20.0)
	await move(p)
	await only(["kobalt"])
	var k: Node = crew.robot("kobalt")
	ok(await until(func(): return far(k, w.player.global_position) < 3.6, 25.0), "llega junto a RIKO")
	ok(not crew.join("brisa") and crew.party() == ["kobalt"], "no cabe un segundo robot")
	ok(crew.join("brisa", true) and crew.party() == ["brisa"], "pero se puede cambiar uno por otro")
	crew.leave("brisa")
	await only(["kobalt"])
	# No se mete encima de RIKO y le sigue el paso.
	Input.action_press("move_up")
	var near_min := INF
	var far_max := 0.0
	var t := 0.0
	while t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.5:
			near_min = minf(near_min, far(k, w.player.global_position))
			far_max = maxf(far_max, far(k, w.player.global_position))
	Input.action_release("move_up")
	ok(near_min > 0.6 and far_max < 7.0, "va a su lado al andar (de %.1f a %.1f m)" % [near_min, far_max])
	# Lejos de repente: aparece a su lado.
	await move(open_ground(110.0))
	await seconds(1.0)
	ok(far(k, w.player.global_position) < 6.0, "si RIKO aparece lejos, va con él")
	# Mientras va con RIKO no trabaja ni cuenta como operario.
	Game.companion("kobalt")["task"] = "operate"
	ok(k.bonus_for(w.colony.find_one("robot_factory")) == 0.0, "quien sale no opera máquinas")
	Game.companion("kobalt")["task"] = "rest"
	# El segundo sitio llega con NÁCAR.
	Game.flags["planet_nacar"] = true
	ok(crew.slots() == 2 and crew.join("brisa"), "dos con NÁCAR")
	await seconds(4.0)
	var b: Node = crew.robot("brisa")
	ok(b.global_position.distance_to(k.global_position) > 1.2, "dos acompañantes no se pisan")
	Game.flags.erase("planet_nacar")
	await frames(2)
	ok(crew.party().size() == 1, "si no caben, el último vuelve a casa")
	# Quien vuelve a casa desde lejos no se queda por el camino.
	crew.leave(crew.party()[0])
	ok(await until(func(): return far(k, home) < 30.0, 25.0), "al dejarlo lejos vuelve a la colonia (%.0f m)" % far(k, home))

# ------------------------------------------------------------------ órdenes
func _orders() -> void:
	var at := open_ground(22.0)
	await move(at)
	await only(["kobalt"])
	var k: Node = crew.robot("kobalt")
	await seconds(2.0)
	var goal := open_ground(9.0, at)
	crew.point(goal)
	ok(await until(func(): return far(k, goal) < 1.6, 15.0), "va adonde se le señala (%.1f m)" % far(k, goal))
	await seconds(2.0)
	ok(crew.job("kobalt").o == "wait" and far(k, goal) < 2.5, "y espera allí (%s, %.1f m)" % [crew.job("kobalt").o, far(k, goal)])
	crew.order("kobalt", "follow")
	ok(crew.job("kobalt").o == "follow", "ven conmigo")
	# Recoger algo concreto.
	var thing: Dictionary = w.colony.find_resource(w.player.global_position, ["rock", "log", "tree", "scrap"], 70.0)
	ok(not thing.is_empty(), "hay algo que recoger cerca")
	await move(w.resolve_collision(thing.thing.p + Vector3(6, 0, 0), 0.6))
	crew.point(thing.thing.p)
	ok(crew.job("kobalt").o == "fetch", "señalar una cosa es pedir que la recoja")
	ok(await until(func(): return not thing.thing.alive, 40.0), "la recoge")
	ok(await until(func(): return crew.job("kobalt").o == "follow", 6.0), "y vuelve con RIKO")
	# Trabajar en un sitio.
	var had := _stock()
	crew.order("kobalt", "work", w.player.global_position)
	ok(await until(func(): return _stock() > had, 60.0), "«Trabaja aquí» recoge lo de alrededor")
	crew.order("kobalt", "wait")
	var where: Vector3 = k.global_position
	await seconds(3.0)
	ok(far(k, where) < 2.0, "«Espera» lo deja quieto")
	await move(open_ground(150.0))
	await seconds(1.5)
	ok(crew.job("kobalt").o == "follow", "si RIKO se va muy lejos, deja de esperar")
	crew.order("kobalt", "home")
	ok(Game.duty("kobalt") == "", "«Vuelve a casa»")
	await _mouse()

func _stock() -> int:
	var n := 0
	for i in Game.inventory:
		n += Game.count(i)
	return n

## El botón derecho de verdad: toque sobre un robot, toque en el suelo y rueda.
func _mouse() -> void:
	await move(open_ground(18.0))
	var k: Node = crew.robot("kobalt")
	k.place(w.player.global_position + Vector3(3, 0, 1), w)
	await seconds(1.5)
	var cam: Camera3D = w.camera_rig.camera
	var at := cam.unproject_position(k.global_position + Vector3.UP * 1.1)
	ok(crew.robot_at(at) != "", "se reconoce el robot que hay bajo el ratón")
	crew.click(at)
	ok(crew.party().size() == 1, "un clic derecho en un robot es «ven conmigo»")
	await only(["kobalt"])
	await seconds(2.0)
	_right(cam.unproject_position(w.player.global_position + Vector3(6, 0, 0)), true)
	await seconds(0.1)
	_right(Vector2.ZERO, false)
	await frames(2)
	ok(not crew.wheel.open, "un toque no saca la rueda")
	_right(Vector2(600, 400), true)
	await seconds(0.5)
	ok(crew.wheel.open and crew.wheel.team == ["kobalt"], "al mantenerlo sale la rueda")
	crew.wheel.picked = "home"
	crew.wheel.set_process(false)
	_right(Vector2(600, 400), false)
	await frames(3)
	crew.wheel.set_process(true)
	ok(not crew.wheel.open and Game.duty("kobalt") == "", "al soltar se da la orden")
	# En obras, el botón derecho sigue siendo cancelar.
	w.hud.build_ctrl.start("lamp")
	await frames(2)
	_right(Vector2(600, 400), true)
	await frames(2)
	ok(crew._press < 0.0 and not w.hud.build_ctrl.active, "construyendo, el clic derecho cancela")
	_right(Vector2(600, 400), false)

func _right(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = down
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	Input.flush_buffered_events()

# ------------------------------------------------------------------ talentos
func _talents() -> void:
	await move(open_ground(60.0))
	Clock.hour = 20.0
	await frames(2)
	# VIGÍA
	await only(["vigia"])
	await seconds(2.0)
	ok(w.colony.lit(w.player.global_position), "VIGÍA alumbra a RIKO")
	ok(not w.systems.guide_objective({"t": "dark"}, 1, w.hud.tutorial.guide).is_empty(), "la guía sabe que esa luz estorba para cazar chispas")
	var c := _chispa(w.player.global_position + Vector3(10, 2, 0))
	await seconds(3.0)
	ok(not is_instance_valid(c) or crew.flat(c.global_position, w.player.global_position) > 6.0, "las chispas no se acercan a su luz")
	crew.order("vigia", "home")
	await seconds(1.0)
	ok(w.systems.guide_objective({"t": "dark"}, 1, w.hud.tutorial.guide).is_empty(), "sin VIGÍA, la guía no dice nada")
	# LIRA
	for x in w.creatures.get_children():
		x.queue_free()
	await only(["lira"])
	await seconds(2.0)
	c = _chispa(w.player.global_position + Vector3(7, 2, 0))
	await seconds(1.0)
	ok(crew.calm.has(c), "LIRA calma a las chispas que se acercan")
	var charge: float = Game.battery
	await seconds(4.0)
	ok(is_instance_valid(c) and Game.battery >= charge - 0.6, "calmadas no pican")
	Clock.hour = 9.0
	await seconds(0.5)
	ok(crew.calm.is_empty(), "de día se van")
	# PIXEL
	await only(["pixel"])
	var f: Dictionary = {}
	for x in w.features:
		if x.kind == "echo" and not Game.planet_state().harvested.has(x.id):
			f = x
			break
	await move(w.resolve_collision(crew.ground(f.pos + Vector2(20, 0)), 0.6))
	ok(await until(func(): return crew.here.get("marks", {}).has(f.id), 6.0), "PIXEL marca los ecos cercanos")
	# CHATARRA
	await only(["chatarra"])
	await seconds(1.0)
	near(w.systems.mult("price_buy", "x"), 0.85, "CHATARRA abarata lo que se compra")
	near(w.systems.mult("price_sell", "x"), 1.15, "y vende más caro")
	var had := Game.count("scrap")
	w.player.harvested.emit({"kind": "scrap", "pos": w.player.global_position})
	ok(Game.count("scrap") == had + 1, "saca chatarra de más")
	await only([])
	near(w.systems.mult("price_buy", "x"), 1.0, "sin CHATARRA, los precios de siempre")
	# ÓRBITA
	await only(["orbita"])
	await seconds(1.0)
	had = Game.count("circuit")
	var known: int = crew.spots.list.filter(func(s): return s.seen()).size()
	w.player.harvested.emit({"kind": "probe", "pos": w.player.global_position})
	ok(Game.count("circuit") == had + 1, "ÓRBITA saca un circuito de cada sonda")
	ok(crew.spots.list.filter(func(s): return s.seen()).size() == mini(known + 1, crew.spots.list.size()), "y marca un sitio en el mapa")
	await only([])

func _chispa(at: Vector3) -> Node:
	var c: Node = preload("res://scripts/entities/creature.gd").new()
	c.kind = "chispa"
	c.home = at
	w.creatures.add_child(c)
	c.global_position = at
	return c

# ------------------------------------------------------------------ parejas y frases
func _pairs() -> void:
	Game.flags["planet_nacar"] = true
	await move(open_ground(18.0))
	var k: Node = crew.robot("kobalt")
	await only(["kobalt"])
	near(crew.mult("crew", k), 1.0, "solo, sin pareja")
	await only(["kobalt", "orbita"])
	near(crew.mult("crew", k), 1.15, "con ÓRBITA rinde un 15 % más")
	ok(not crew.talk.knows("kobalt", "orbita"), "la pareja está por descubrir")
	ok(await until(func(): return crew.talk.knows("kobalt", "orbita"), 90.0), "se descubre pasando un rato juntos")
	await only(["kobalt", "pixel"])
	near(crew.mult("crew", k), 0.9, "con PIXEL, un 10 % menos")
	await only([])
	for r in ["brisa", "musgo"]:
		Game.companion(r)["task"] = "fiber"
	near(crew.mult("crew", crew.robot("brisa")), 1.15, "en la colonia también cuenta")
	for r in ["brisa", "musgo"]:
		Game.companion(r)["task"] = "rest"
	Game.flags.erase("planet_nacar")
	# Frases que saben qué ha pasado, y cada una una sola vez.
	Game.facts.clear()
	Game.note("part", {"part": "reactor"})
	Game.note("night", {"lost": 2})
	var l: Array = crew.talk.line("brisa")
	ok(l[0] == "rob_brisa_night_bad", "habla de la mala noche: " + l[0])
	l = crew.talk.line("brisa")
	ok(l[0] == "rob_brisa_part" and l[1].x == tr("a_part_reactor"), "y luego de la pieza: " + l[0])
	Game.companion("musgo")["mood"] = 10.0
	ok(crew.talk.line("musgo")[0] == "rob_musgo_night_bad", "cada robot lo comenta por su cuenta")
	ok(crew.talk.line("brisa")[0] == "rob_brisa_sad", "y se da cuenta de quién está triste")
	ok(crew.talk.line("brisa")[0].begins_with("rob_brisa_idle"), "sin novedades, sus frases de siempre")
	Game.companion("musgo")["mood"] = 70.0
	Game.facts.clear()

# ------------------------------------------------------------------ peticiones
func _requests() -> void:
	await move(open_ground(14.0))
	crew.talk.open().clear()
	Game.note("night", {"lost": 0})
	Game.note("part", {"part": "wing"})
	Game.note("trip", {"robot": "chatarra", "far": 90})
	Game.note("robot", {"robot": "lira"})
	Game.companion("musgo")["mood"] = 20.0
	crew.state["req_next"] = 0.0
	ok(await until(func(): return not crew.talk.open().is_empty(), 20.0), "alguien pide algo")
	ok(crew.check("sys:crew:wants".get_slice(":", 2)), "y se nota que quiere hablar")
	crew.state["req_next"] = 1e9
	Game.companion("musgo")["mood"] = 70.0
	# Las dieciséis, una por una.
	for rid in crew.cfg.requests.list:
		for r in crew.cfg.requests.list[rid]:
			crew.talk.open().clear()
			var o := {"id": r.id, "heard": false, "secs": 0.0}
			var other: String = ALL[(ALL.find(rid) + 1) % 8]
			if r.t == "meet":
				o["who"] = other
			elif r.t == "build":
				o["n"] = w.colony.count(r.v) + 1
			crew.talk.open()[rid] = o
			crew.robot(rid).place(w.player.global_position + Vector3(2, 0, 0), w)
			crew.open_talk(rid)
			await frames(2)
			ok(o.heard and w.hud.window != null and crew.talk.wants(rid) == crew.talk.can_deliver(rid), r.id + ": se escucha al hablar")
			ok(crew.talk.progress(rid) != "" and not "{" in crew.talk.ask_text(rid), r.id + ": se dice qué hace falta")
			w.hud.close_window()
			Game.companion(rid)["mood"] = 50.0
			match r.t:
				"bring":
					for id in r.items:
						Game.inventory.erase(id)
					ok(not crew.talk.deliver(rid), r.id + ": sin nada no se entrega")
					give(r.items)
					ok(crew.talk.deliver(rid), r.id + ": se entrega")
				"trip":
					o.secs = float(r.secs) - 1.0
					Clock.hour = {"pink": 12.0, "night": 19.0, "": 9.0}[r.get("phase", "")]
					await frames(2)
					if r.has("phase"):
						ok(Clock.phase == r.phase, "%s: a las %d es %s" % [r.id, int(Clock.hour), Clock.phase])
					await only([rid])
					await move(open_ground(float(r.far) + 8.0))
					ok(await until(func(): return not crew.talk.open().has(rid), 8.0), r.id + ": la salida cuenta")
					await only([])
					await move(open_ground(14.0))
				"build":
					await build(r.v, home + Vector3(-14, 0, 6))
					await seconds(1.5)
				"meet":
					crew.open_talk(other)
					await frames(2)
					w.hud.close_window()
			ok(not crew.talk.open().has(rid), r.id + ": cumplida")
			ok(float(Game.companion(rid).mood) >= 74.0, r.id + ": sube el ánimo")
	Clock.hour = 9.0
	crew.state["req_next"] = 1e9

# ------------------------------------------------------------------ sitios
func _spots() -> void:
	Game.battery_max = 300.0
	for kind in ["buried", "rockfall", "islet", "nest", "roots", "garden", "machine", "tunnel", "sparks"]:
		var s := spot(kind)
		if s != null:
			await _open_with_robot(s)
	# A solas también se puede: un segundo derrumbe, más despacio y por menos.
	for s in crew.spots.list:
		if s.wants_robot():
			await _open_alone(s)

func _open_with_robot(s: Node) -> void:
	var who := ""
	for r in s.def.robots:
		who = r if r != "*" else "pixel"
	await only([who])
	await _go_to(s)
	var a: Dictionary = crew.interaction(w.player.global_position, w.player.facing)
	ok(a.get("text", "") == tr("crew_ask").format({"n": Data.robots[who].name}), "%s: con %s al lado se le pide a él (%s)" % [s.key, who, a.get("text", "nada")])
	var loot: Dictionary = crew.cfg.loot[Game.planet_id]
	var first: String = loot.keys()[0]
	var had := Game.count(first)
	crew.send_to_spot(who, s)
	ok(await until(func(): return not s.wants_robot(), 30.0), "%s: %s lo abre" % [s.key, who])
	ok(await until(func(): return crew.job(who).o == "follow", 20.0), "%s: y vuelve" % s.key)
	if s.def.get("cache", false):
		if s.mem.st == 1:
			await _go_to(s)
			a = crew.interaction(w.player.global_position, w.player.facing)
			ok(a.get("text", "") == tr("crew_open_cache"), "%s: queda la caja (%s)" % [s.key, a.get("text", "nada")])
			if a.has("act"):
				a.act.call()
		ok(Game.count(first) == had + int(loot[first]), "%s: botín entero" % s.key)
		ok(not s.pending(), "%s: ya no queda nada" % s.key)
	match s.kind:
		"roots", "garden":
			if s.kind == "roots":
				var mid: Vector3 = s._deck(0.5)
				ok(absf(w.height_at(mid.x, mid.z) - mid.y) < 0.1 and not w.is_liquid_at(mid.x, mid.z), "la raíz hace de puente")
				ok(await _walk(s._ends[0], s._ends[1]), "y se cruza andando")
			await _go_to(s)
			a = crew.interaction(w.player.global_position, w.player.facing)
			ok(a.get("text", "") == tr("crew_pick_garden"), "%s: hay cosecha (%s)" % [s.key, a.get("text", "nada")])
			if a.has("act"):
				a.act.call()
			ok(not s._ripe(), "y tarda en volver a darla")
			s.mem.at = Game.abs_hours()
			ok(s._ripe(), "al día siguiente hay otra vez")
		"machine":
			ok(w.colony.lit(s.global_position + Vector3(6, 0, 0)), "la máquina da luz")
			Game.battery = 10.0
			await _go_to(s)
			await seconds(2.0)
			ok(Game.battery > 20.0, "y carga la batería")
		"tunnel":
			a = crew.interaction(w.player.global_position, w.player.facing)
			ok(a.get("text", "") == tr("crew_cross"), "el túnel se puede cruzar")
			if a.has("act"):
				var before: Vector3 = w.player.global_position
				a.act.call()
				await seconds(0.5)
				ok(w.player.global_position.distance_to(before) > 60.0 and far(crew.robot(who), w.player.global_position) < 6.0, "se sale por la otra boca con el robot")

func _open_alone(s: Node) -> void:
	await only([])
	Game.battery = Game.battery_max
	give(s.def.solo.get("cost", {}))
	await _go_to(s)
	var a: Dictionary = crew.interaction(w.player.global_position, w.player.facing)
	var loot: Dictionary = crew.cfg.loot[Game.planet_id]
	var first: String = loot.keys()[0]
	var had := Game.count(first)
	if s.kind == "sparks":
		ok(a.get("no", "") != "", "%s: a solas, a pulsos" % s.key)
		for i in int(s.def.solo.pulses):
			w.player._pulse_cd = 0.0
			await frames(2)
			await press("pulse")
			await seconds(0.3)
	else:
		ok(a.has("hold") and a.get("no", "") == "" and a.get("extra", "") != "", "%s: a solas se puede (%s)" % [s.key, a])
		if a.has("act"):
			a.during.call(0.1, 0.5)
			a.act.call()
	ok(not s.wants_robot(), "%s: abierto a solas" % s.key)
	if s.mem.st == 1 and s.def.get("cache", false):
		await _go_to(s)
		a = crew.interaction(w.player.global_position, w.player.facing)
		a.act.call()
	if s.def.get("cache", false):
		ok(Game.count(first) == had + int(round(loot[first] * s.def.solo.share)), "%s: parte del botín" % s.key)

func _go_to(s: Node) -> void:
	var p: Vector2 = s._spot_for(crew.ground(s.at))
	var from: Vector3 = crew.ground(p)
	var out: Vector3 = s._front(p)
	if s.kind == "roots" and int(s.mem.st) == 0:
		out = (crew.ground(s.shore) - crew.ground(s.at)).normalized()
	await move(w.resolve_collision(from + out * {"tunnel": 3.8, "rockfall": 3.4 if int(s.mem.st) == 0 else 1.9, "nest": 3.0, "machine": 2.8, "sparks": 2.4, "buried": 2.4}.get(s.kind, 1.9), 0.55))
	for r in crew.party():
		crew._beside(crew.robot(r))
	await frames(4)

## RIKO camina en línea recta de un punto a otro.
func _walk(a: Vector3, b: Vector3) -> bool:
	await move(a)
	var t := 0.0
	while t < 12.0 and crew.flat(w.player.global_position, b) > 1.0:
		var d: Vector3 = (b - w.player.global_position).normalized()
		var next: Vector3 = w.player.global_position + d * 0.3
		if w.is_liquid_at(next.x, next.z):
			return false
		next.y = w.height_at(next.x, next.z)
		w.player.global_position = w.resolve_collision(next, 0.5)
		await get_tree().process_frame
		t += get_process_delta_time()
	return crew.flat(w.player.global_position, b) <= 1.0

# ------------------------------------------------------------------ guardar y volver
func _keep() -> void:
	await move(open_ground(20.0))
	await only(["vigia"])
	crew.order("vigia", "wait")
	var st := {}
	for s in crew.spots.list:
		st[s.key] = [s.mem.st, s.at]
	await reload()
	_find()
	ok(crew.party() == ["vigia"] and crew.job("vigia").o == "wait", "la tripulación y su orden se guardan")
	ok(crew.spots.list.all(func(s): return s.mem.st == st[s.key][0] and s.at == st[s.key][1]), "los sitios abiertos siguen abiertos y donde estaban")
	crew.order("vigia", "follow")
	await frames(2)
	Game.facts.clear()
	Events.part_found.emit("wing")
	ok(Game.facts.filter(func(f): return f.what == "part").size() == 1, "una pieza se apunta una sola vez, por muchas veces que se haya cargado la partida")
	# Todos los hechos, avisos, mapa y paneles con todo lleno.
	w.hud.open_window(preload("res://scripts/ui/map_panel.gd").new())
	await frames(3)
	w.hud.close_window()
	w.hud.open_window(preload("res://scripts/ui/companions_panel.gd").new())
	await frames(3)
	w.hud.close_window()

func _planet(pid: String) -> void:
	await only(["vigia"])
	Game.flags["planet_" + pid] = true
	await travel(pid)
	_find()
	ok(crew.party() == ["vigia"], pid + ": la tripulación viaja con RIKO")
	await seconds(1.0)
	ok(far(crew.robot("vigia"), w.player.global_position) < 8.0, pid + ": y llega a su lado")
	if pid == "ceniza":
		var b: Node = spot("buried")
		ok(b != null and crew.flat(b.global_position, home) < 60.0, "CENIZA: siempre hay una caja cerca de la llegada")
	await _spots()
	await only(["vigia"])
