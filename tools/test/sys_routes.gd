extends "res://tools/test/sys_test.gd"
## Rutas entre mundos (docs/mecanicas/routes.md): elegir, mandar, volver, averiarse y lo que
## guardan las colonias que RIKO dejó atrás.

var rt: GameSystem
var heard: Array[String] = []

func run() -> void:
	Events.tutorial_event.connect(func(n): heard.append(n))
	rt = w.systems.get_system("routes")
	Game.guide_state["act1"] = true
	for q in Data.quests.main.fronda:
		if q.get("act1", false):
			Game.quest_state.done.append(q.id)
	await _before()
	await _leave()
	await _numbers()
	await _fly()
	await _broken()
	await _ships()
	await _home()
	await _old()

func _before() -> void:
	ok(not rt.is_open(), "en FRONDA no hay rutas")
	for c in ["open", "ready", "flying", "sent", "broken", "stock"]:
		ok(not rt.check(c), "ni sale la lección de «%s»" % c)
	await press("routes")
	ok(w.hud.window == null, "la tecla N no abre nada")
	ok(w.systems.travel_block().is_empty(), "y se puede viajar")

## Una colonia con máquinas en FRONDA, y RIKO se va a CENIZA.
func _leave() -> void:
	var home: Vector3 = w.colony.find_one("beacon").global_position
	Game.set_flag("part_heat_shield")
	await build("solar", home + Vector3(8, 0, 0))
	await build("solar", home + Vector3(8, 0, 5))
	await build("harvester", home + Vector3(-9, 0, 0))
	await build("greenhouse", home + Vector3(0, 0, 10))
	await seconds(1.5)
	w.on_upgrade("robot", null)
	w.on_upgrade("robot", null)
	Game.set_flag("planet_ceniza")
	await travel("ceniza")
	rt = w.systems.get_system("routes")
	ok(rt.is_open() and rt.left_colonies() == ["fronda"], "en CENIZA empiezan las rutas")
	await seconds(1.0)
	ok(rt.stock("fronda").is_empty(), "FRONDA todavía no guarda nada")
	Clock.day += 1
	var kept: Dictionary = rt.stock("fronda")
	ok(kept.get("fiber", 0) > 20 and kept.get("pollen", 0) > 10, "en un día la colonia guarda fibra y polen (%s)" % str(kept))
	Clock.day += 60
	kept = rt.stock("fronda")
	ok(kept.values().max() == 200, "con el mismo tope de 200 (%s)" % str(kept))
	ok(Game.count("fiber") < 200, "y a RIKO no le llega sola")
	ok(rt.check("ready") and rt.check("stock"), "hora de mandar la primera nave")

func _numbers() -> void:
	near(rt.chance("errante", "brisa", rt.zone("orbit"), 6), pow(1.0 - 0.005 * 0.9, 6), "la órbita baja casi nunca falla", 0.001)
	ok(rt.chance("errante", "vigia", rt.zone("belt"), 12) > rt.chance("errante", "pixel", rt.zone("belt"), 12), "VIGÍA vuela con menos riesgo que PIXEL")
	ok(rt.hold("errante", "pixel", rt.zone("belt"), 12) > rt.hold("errante", "vigia", rt.zone("belt"), 12), "y PIXEL carga más")
	near(rt.hold("errante", "brisa", rt.zone("belt"), 12), 78.0, "una ruta de 12 h por el Cinturón carga unos 78 titanios")
	var plain: float = rt.risk("errante", "brisa", rt.zone("belt"))
	Game.upgrades["ship_faro"] = 1
	near(rt.risk("errante", "brisa", rt.zone("belt")) / plain, 0.6, "la luz del Faro baja un 40 % el riesgo de todas")
	Game.upgrades.erase("ship_faro")
	ok(not rt.zone_open(rt.zone("storm")) and not rt.zone_open(rt.zone("unknown")), "las zonas lejanas esperan")

func _fly() -> void:
	await press("routes")
	ok(w.hud.window != null, "la tecla N abre el mapa del sistema")
	await frames(3)
	var names := {}
	for c in w.hud.window.find_children("*", "Control", true, false):
		if c.has_meta("guide"):
			names[c.get_meta("guide")] = true
	for n in ["route:ship:errante", "route:pilot:brisa", "route:zone:orbit", "route:hours:6", "route:send"]:
		ok(names.has(n), "la guía puede señalar " + n)
	w.hud.close_window()
	var before: Dictionary = rt.stock("fronda")
	heard.clear()
	ok(rt.send("errante", "brisa", "orbit", 6), "BRISA sale con el Errante")
	ok("route:depart:errante" in heard and Game.duty("brisa") == "pilot", "y se avisa")
	ok(not rt.send("errante", "kobalt", "orbit", 6), "una nave no sale dos veces")
	ok(not w.systems.travel_block().is_empty(), "sin el Errante no se cambia de planeta")
	var f: Dictionary = rt.flights()[0]
	ok(rt.stock("fronda") != before, "se lleva lo que guardaba FRONDA (%s)" % str(f.cargo))
	near(rt.cargo_value(f.cargo), rt.hold("errante", "brisa", rt.zone("orbit"), 6), "y llena la bodega", 5.0)
	w.hud.open_station(w.colony.find_one("beacon"))
	await frames(3)
	w.hud.close_window()
	var brisa: Node = w.companion_node("brisa")
	ok(await until(func(): return not brisa.visible, 25.0), "BRISA se sube a la nave")
	ok(rt._rows.visible and rt._rows.get_child_count() == 1, "la ruta sale en pantalla")
	await seconds(8.0)
	f.ok = true
	var cargo: Dictionary = f.cargo.duplicate()
	var had := {}
	for id in cargo:
		had[id] = Game.count(id)
	await _skip(6)
	ok(rt.flights().is_empty() and "route:return:errante" in heard, "a las 6 horas vuelve")
	for id in cargo:
		ok(Game.count(id) - had[id] == int(cargo[id]), "y entrega %s" % id)
	ok(Game.duty("brisa") == "" and Game.last_fact("route").get("ok", false), "el piloto vuelve a la colonia y se recuerda")
	ok(await until(func(): return brisa.visible, 20.0), "se le ve bajar de la nave")
	ok(brisa.global_position.distance_to(w.colony.find_one("beacon").global_position) < 40.0, "junto a la baliza")
	ok(w.systems.travel_block().is_empty(), "y ya se puede viajar")
	await seconds(6.0)

## Adelanta el reloj sin pasar por las horas de en medio.
func _skip(h: float) -> void:
	Clock.hour += h
	while Clock.hour >= Clock.day_hours:
		Clock.hour -= Clock.day_hours
		Clock.day += 1
	await seconds(1.2)

func _broken() -> void:
	ok(rt.send("errante", "kobalt", "belt", 12), "KOBALT sale hacia el Cinturón")
	rt.flights()[0].ok = false
	var wood := Game.inventory.duplicate()
	await _skip(12)
	ok(rt.is_broken("errante") and rt.check("broken"), "una avería")
	ok(wood == Game.inventory, "pierde la carga, y nada más")
	ok(Game.duty("kobalt") == "" and Game.has_upgrade("ship_errante") == Game.has_upgrade("ship_errante"), "el robot vuelve siempre")
	ok(not rt.send("errante", "brisa", "orbit", 6), "averiada no sale")
	ok(w.systems.travel_block().is_empty(), "pero RIKO puede viajar con ella")
	Game.inventory.erase("iron_plate")
	ok(not rt.repair("errante"), "sin materiales no se repara")
	give({"iron_plate": 3, "copper_wire": 2, "circuit": 1})
	await press("routes")
	await frames(3)
	w.hud.close_window()
	ok(rt.repair("errante") and not rt.is_broken("errante") and "route:repair:errante" in heard, "se repara con chapa, cable y un circuito")
	await seconds(12.0)

func _ships() -> void:
	for s in ["semilla", "grulla", "vagabundo"]:
		Game.upgrades["ship_" + s] = 1
	Game.set_flag("planet_nacar")
	w.on_upgrade("robot", null)
	w.on_upgrade("robot", null)
	await frames(3)
	ok(rt.ships() == ["errante", "semilla", "grulla", "vagabundo"], "cada nave construida puede salir")
	ok(not rt.can_send("errante", "brisa", "unknown") and rt.can_send("vagabundo", "brisa", "unknown"), "a lo desconocido solo va el Vagabundo")
	ok(rt.finds("semilla", rt.zone("belt")) == ["fiber", "sap", "pollen"], "Semilla trae cultivos")
	var crew: Array = rt.idle_pilots()
	ok(crew.size() >= 4, "hay cuatro robots")
	ok(rt.send("semilla", crew[0], "belt", 6) and rt.send("grulla", crew[1], "orbit", 12) and rt.send("vagabundo", crew[2], "unknown", 6), "salen tres naves a la vez")
	ok(not rt.send("errante", crew[3], "orbit", 6), "y ni una más")
	await press("routes")
	await seconds(0.5)
	w.hud.close_window()
	for f in rt.flights():
		f.ok = true
	await reload()
	rt = w.systems.get_system("routes")
	ok(rt.flights().size() == 3, "las rutas se guardan")
	await seconds(1.0)
	ok(crew.slice(0, 3).all(func(r): return not w.companion_node(r).visible), "y sus pilotos siguen fuera")
	await _skip(12)
	ok(rt.flights().is_empty(), "vuelven las tres")
	ok(int(rt.state.get("seen", {}).get("umbra", {}).get("echoes", 0)) == 2, "Grulla localiza dos ecos en el planeta que falta")
	await seconds(10.0)

func _home() -> void:
	Clock.day += 1
	Game.inventory["fiber"] = 190
	await travel("fronda")
	rt = w.systems.get_system("routes")
	ok(Game.count("fiber") == 200, "al volver, FRONDA entrega lo que cabe")
	ok(int(rt.here.stock.get("fiber", 0)) > 0, "y lo demás espera")
	Game.inventory["fiber"] = 0
	await seconds(1.2)
	ok(Game.count("fiber") > 0, "a que haya sitio")
	Game.set_flag("planet_umbra")
	await travel("umbra")
	var eco: GameSystem = w.systems.get_system("economy")
	ok(eco.here.get("hints", []).size() == 2 and eco.here.get("known", false), "en UMBRA esperan los dos ecos y la sonda que vio Grulla")

## Una partida de la 0.7.1 no sabe nada de esto.
func _old() -> void:
	Game.save_game()
	Game.systems.erase("routes")
	Game.systems.erase("economy")
	for pid in Game.planets_state:
		Game.planets_state[pid].erase("sys")
		for e in Game.planets_state[pid].get("buildings", []):
			e.erase("connected")
			e.get("extra", {}).erase("near")
	Game.planet_id = "ceniza"
	get_parent().start_world()
	await _world()
	rt = w.systems.get_system("routes")
	ok(rt.is_open() and rt.stock("fronda").is_empty(), "una partida antigua abre las rutas")
	Clock.day += 1
	ok(rt.stock("fronda").get("fiber", 0) > 20, "y sus colonias empiezan a guardar (%s)" % str(rt.stock("fronda")))
	ok(rt.send("semilla", rt.idle_pilots()[0], "orbit", 23), "y se puede mandar una nave")
