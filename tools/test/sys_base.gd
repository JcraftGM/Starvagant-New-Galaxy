extends "res://tools/test/sys_test.gd"
## Los enganches comunes a todas las mecánicas (docs/MECANICAS.md), con una mecánica de mentira.

class Fake extends GameSystem:
	var done := 0
	var spot := Vector3.ZERO
	var hold := 0.0
	var no := ""
	func provides() -> Array:
		return ["machine", "use", "harvest", "drain", "crew", "move_speed"]
	func mult(what: String, _who: Variant) -> float:
		return {"machine": 2.0, "use": 3.0, "harvest": 2.0, "crew": 0.5, "move_speed": 1.0}.get(what, 1.0)
	func add(what: String, _who: Variant) -> float:
		return 5.0 if what == "drain" else 0.0
	func interaction(pos: Vector3, _facing: Vector3) -> Dictionary:
		if pos.distance_to(spot) > 3.0:
			return {}
		return {"dist": 0.0, "text": "Probar", "act": func(): done += 1, "hold": hold, "pos": spot, "no": no}
	func companion_tick(robot: Node, _delta: float) -> bool:
		if robot.duty() != "follow":
			return false
		robot.global_position = spot
		return true
	func objective_value(o: Dictionary) -> int:
		return done if o.t == "fake" else -1
	func objective_label(o: Dictionary) -> String:
		return "De mentira" if o.t == "fake" else ""
	func guide_objective(o: Dictionary, _left: int, guide: RefCounted) -> Dictionary:
		return guide._step("act:fake", "gd_go", {"x": "x"}, {"pos": spot}) if o.t == "fake" else {}
	func check(cond: String) -> bool:
		return cond == "a:b"
	func building_status(b: Node) -> String:
		return "!" if b.id == "lamp" else ""

class Room extends Node3D:
	func height_at(_x: float, _z: float) -> float: return 50.0
	func is_liquid_at(_x: float, _z: float) -> bool: return false
	func resolve_collision(p: Vector3, _r: float) -> Vector3: return p
	func nearest_thing(_p: Vector3, _f: Vector3, _d: float) -> Dictionary: return {}
	func guide_step(guide: RefCounted) -> Dictionary: return guide._step("room", "gd_go", {"x": "x"})

func _add_fake() -> Fake:
	var f := Fake.new()
	f.id = "fake"
	f.world = w
	w.systems.add_child(f)
	w.systems.list.append(f)
	w.systems._by_id["fake"] = f
	for k in f.provides():
		w.systems._by_key.get_or_add(k, []).append(f)
	return f

func run() -> void:
	var beacon: Vector3 = w.colony.find_one("beacon").global_position
	Game.guide_state["act1"] = true
	Clock.hour = 3.0
	# --- mejoras A o B
	var lamp := await build("lamp", beacon + Vector3(8, 0, 0))
	near(lamp.light_range(), 14.0, "la farola ilumina 14 m")
	near(lamp.consumption(), 0.5, "la farola gasta 0,5")
	ok(not lamp.set_mode("focus"), "una mejora sin materiales no se instala")
	give({"crystal": 4, "copper_wire": 2, "sap": 4})
	Game.set_flag("part_reactor")
	Game.set_flag("part_hull_panel")
	w.hud.open_station(lamp)
	await frames(3)
	ok(w.hud.window != null, "la farola abre su panel")
	w.hud.close_window()
	ok(lamp.set_mode("focus"), "la mejora se instala")
	ok(Game.count("copper_wire") == 0, "la mejora se cobra")
	near(lamp.light_range(), 19.04, "con el foco ilumina 19 m")
	near(lamp.consumption(), 0.77, "con el foco gasta más")
	ok(lamp.set_mode("trap") and lamp.mode_value("trap", 0.0) == 40.0, "se puede cambiar por la otra")
	give({"crystal": 2, "copper_wire": 2})
	lamp.set_mode("focus")
	# --- batería
	var room: float = Game.power_capacity
	await build("battery", beacon + Vector3(-9, 0, 0))
	await seconds(1.2)
	near(Game.power_capacity - room, 1500.0, "la batería de la colonia guarda 1.500")
	# --- multiplicadores, sumas y estado
	var f := _add_fake()
	var used: float = lamp.consumption()
	near(used, 0.77 * 3.0, "«use» multiplica el consumo")
	await seconds(1.2)
	near(Game.power_consumed, used + 5.0, "«drain» se suma al consumo", 0.05)
	near(lamp.pace(), 2.0, "«machine» multiplica el ritmo")
	await seconds(0.4)
	ok(lamp.status.text == "!", "building_status se ve encima del edificio")
	# --- cosechar con otra luz
	var t: Dictionary = w.nearest_thing(w.player.global_position, Vector3.FORWARD, 60.0)
	ok(not t.is_empty(), "hay algo que cosechar cerca")
	ok(Kinds.opens("crystal", "blue") and not Kinds.opens("crystal", "night"), "el cristal se abre con luz azul y no de noche")
	# --- tecla E
	f.spot = beacon + Vector3(0, 0, -7)
	await move(f.spot + Vector3(0.6, 0, 0))
	await seconds(0.3)
	ok(not w.player.target_act.is_empty(), "la acción de la mecánica sale")
	ok(w.hud.prompt.visible, "y se ve la indicación")
	await press("interact")
	ok(f.done == 1, "E la hace al momento")
	f.hold = 1.0
	await seconds(0.3)
	await press("interact")
	ok(f.done == 1 and w.player.harvest_progress() >= 0.0, "si pide esperar, hay barra")
	await seconds(1.2)
	ok(f.done == 2, "y se completa al terminar")
	f.no = "Todavía no"
	await seconds(0.3)
	await press("interact")
	await seconds(1.2)
	ok(f.done == 2, "con «no» no pasa nada")
	f.no = ""
	# --- misiones, guía y lecciones
	var o := {"t": "fake", "n": 5}
	ok(Quests.objective_value("q", 0, o) == 2 and Quests.objective_label(o) == "De mentira", "un objetivo propio cuenta y tiene nombre")
	ok(w.hud.tutorial.guide.next_step({"id": "q", "obj": [o]}).get("sig", "") == "act:fake", "y la guía sabe llevar a él")
	ok(w.systems.check("sys:fake:a:b") and not w.systems.check("sys:nada:a"), "las lecciones pueden preguntar")
	# --- robots
	w.on_upgrade("robot", null)
	await frames(3)
	var brisa: Node = w.companion_node("brisa")
	near(brisa.efficiency(), (0.7 + 0.6 * 0.7) * 1.1 * 0.5, "con luz azul trabajan un 10 % más", 0.02)
	brisa.state.task = "operate"
	Game.set_duty("brisa", "follow")
	await frames(3)
	ok(brisa.global_position.distance_to(f.spot) < 1.0, "a un robot con encargo lo mueve la mecánica")
	ok(brisa.bonus_for(lamp) == 0.0, "y mientras no ayuda en la colonia")
	Game.note("fake", {"n": 3})
	ok(Game.last_fact("fake").get("n", 0) == 3, "se recuerda lo que ha pasado")
	# --- lugar cerrado
	var place := Room.new()
	w.add_child(place)
	var out: Vector3 = w.player.global_position
	w.enter_interior(place, Vector3(3000, 0, 0))
	await seconds(2.6)
	near(w.player.global_position.y, 50.0, "dentro, el suelo es el del lugar")
	ok(w.height_at(beacon.x, beacon.z) < 45.0, "y fuera, el de siempre")
	ok(w.hud.tutorial.step.get("sig", "") == "room", "la guía habla del lugar")
	Game.save_game()
	near(Game.planet_state().player[0], out.x, "si se guarda dentro, se vuelve a la entrada", 0.5)
	w.leave_interior()
	await frames(3)
	ok(w.player.global_position.distance_to(out) < 2.0, "al salir se vuelve a la entrada")
	# --- guardar y volver
	Game.systems["fake"] = {"x": 2}
	await reload()
	var l2: Node = w.colony.find_one("lamp")
	ok(l2.mode() == "focus" and is_equal_approx(l2.light_range(), 19.04), "la mejora se guarda")
	ok(Game.duty("brisa") == "follow" and Game.systems.fake.x == 2 and Game.last_fact("fake").n == 3, "encargos, mecánicas y recuerdos se guardan")
