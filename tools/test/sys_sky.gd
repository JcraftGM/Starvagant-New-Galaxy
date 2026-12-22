extends "res://tools/test/sys_test.gd"
## El cielo manda. En FRONDA prueba qué noche toca, el enjambre, el amanecer y la Convergencia;
## con --planet=ceniza, nacar o umbra, lo propio de cada uno: fumarolas, helada y rayos.

class Fake extends GameSystem:
	func provides() -> Array:
		return ["mixed_seconds"]
	func add(_what: String, _who: Variant) -> float:
		return 60.0

var sky: Node
var front: Node
var beacon: Vector3

func run() -> void:
	Game.guide_state["act1"] = true
	sky = w.systems.get_system("sky")
	front = sky.fronts[0]
	beacon = w.colony.find_one("beacon").global_position
	match w.planet_id:
		"ceniza":
			await _vents()
		"nacar":
			await _frost()
			await _ice_song()
		"umbra":
			await _storm()
		_:
			_kinds()
			await _swarm()
			await _sleep()
			await _convergence()
			return
	# La sonda y la floración, en cualquier planeta
	await hour(8.0)
	sky.happen._drop_probe()
	sky.happen._open_bloom()
	ok(sky.happen.probe != null and sky.happen.flowers.size() > 3, "sonda %s, flores %d" % [sky.happen.probe != null, sky.happen.flowers.size()])
	await seconds(1.0)

# ------------------------------------------------------------------ qué noche toca
func _kinds() -> void:
	var saved: Dictionary = sky.state.duplicate(true)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var seen := {}
	var last: Array = []
	sky.state["last"] = []
	for i in 400:
		sky.state["nights"] = i
		var k: String = sky._kind(r)
		seen[k] = seen.get(k, 0) + 1
		if i == 0:
			ok(k == "calm", "la primera noche es tranquila")
		if i < 3:
			ok(k != "hard", "las tres primeras noches no son duras")
		if last.size() > 0:
			ok(not (k == "hard" and last[-1] == "hard"), "dos noches duras seguidas")
		if last.size() > 1:
			ok(not (k == "calm" and last[-1] == "calm" and last[-2] == "calm"), "tres noches tranquilas seguidas")
		last.append(k)
		sky.state["last"] = last.slice(-3)
	ok(seen.get("hard", 0) > 40 and seen.get("normal", 0) > 120 and seen.get("calm", 0) > 100, "el reparto de noches: %s" % seen)
	sky.state.clear()
	sky.state.merge(saved)

func _set_kind(kind: String) -> void:
	sky.tonight()["kind"] = kind

# ------------------------------------------------------------------ el enjambre
func _swarm() -> void:
	Clock.day = 4
	await hour(14.0)
	var shop := await build("workshop", beacon + Vector3(10, 0, 0))
	await build("pylon", beacon + Vector3(-15, 0, 0))
	var ref := await build("refinery", beacon + Vector3(-24, 0, 3))
	await build("harvester", beacon + Vector3(0, 0, 12))
	var bat := await build("battery", beacon + Vector3(4, 0, -11))
	var lamp := await build("lamp", bat.global_position + Vector3(3, 0, 0))
	await seconds(1.0)
	ok(front.targets().size() == 5, "la noche puede apagar 5 máquinas y son %d" % front.targets().size())
	ok(not front.lit(ref) and front.lit(bat), "la farola ilumina la batería y no la refinería")
	ok(not front.lit(lamp), "una farola no se ilumina a sí misma")
	_set_kind("normal")
	sky.tonight()["side"] = 4
	ok(not sky.check("warned"), "aún no ha avisado")
	await hour(15.0)
	await seconds(0.6)
	ok(sky.check("warned"), "avisa a las 15")
	ok(sky._rows[0].visible and "3 × 5" in sky._rows[0].get_child(1).text, "la fila dice lo que viene: " + sky._rows[0].get_child(1).text)
	ok(sky._coming() == [4], "el radar marca el oeste")
	Game.power_stored = 1200.0
	await hour(17.05)
	await move(beacon + Vector3(0, 0, 3))
	ok(front.sparks().is_empty(), "aún no ha llegado ninguna")
	await hour(17.8)
	await seconds(0.5)
	ok(front.sparks().size() == 5, "la primera oleada trae 5 y son %d" % front.sparks().size())
	var west := 0
	for s in front.sparks():
		if s.global_position.x < beacon.x - 15.0:
			west += 1
	ok(west == 5, "vienen por el oeste")
	ok(not sky.swarm_over(), "la noche no ha terminado")
	ok(await until(func(): return sky.check("stuck"), 25.0), "alguna se pega")
	var b: Node = null
	for x in front.targets():
		if front.stops(x):
			b = x
	ok(b == ref, "va primero a lo que está a oscuras y no a %s" % (b.id if b else "nada"))
	if b == null:
		return
	ok(not b.powered and b.extra.has("dark"), "la máquina se apaga")
	ok(sky.building_status(b) != "", "el cartel de la máquina lo dice")
	await until(func(): return front.stuck.size() >= 3, 15.0)
	var n: int = front.stuck.size()
	var before := Game.power_stored
	var rate: float = Game.power_produced - Game.power_consumed
	await seconds(1.0)
	ok(Game.power_stored < before - n * 4.0, "beben de la batería (%d pegadas, %.1f a %.1f, red %.1f)" % [n, before, Game.power_stored, rate])
	# el pulso
	var sap: int = Game.count("sap")
	await move(b.global_position + Vector3(b.radius + 2.0, 0, 0))
	w.player.pulse()
	await seconds(0.3)
	ok(not front.stops(b), "el pulso la suelta")
	await seconds(1.2)
	ok(b.powered, "y la máquina vuelve a funcionar")
	ok(Game.count("sap") > sap, "deja savia")
	ok(sky.check("freed"), "y cuenta como soltada")
	# las demás se llenan y se van
	ok(await until(func(): return front.active() == 0, 60.0), "las demás se llenan y se van (%d)" % front.active())
	for x in front.targets():
		ok(x.powered or not x.connected, "%s se queda apagada" % x.id)
	# la trampa
	give({"crystal": 4, "sap": 8, "copper_wire": 4})
	Game.set_flag("part_hull_panel")
	ok(lamp.set_mode("trap"), "la farola se convierte en trampa")
	await hour(19.71)
	Game.power_stored = 400.0
	await move(beacon + Vector3(0, 0, 30))
	var caught: int = sky.tonight().caught
	ok(await until(func(): return sky.tonight().caught > caught, 40.0), "la trampa caza")
	ok(float(sky.tonight().won) >= 40.0, "y da 40 de energía")
	# amanecer
	await until(func(): return front.active() == 0, 60.0)
	for x in front.targets():
		x.extra.erase("dark")
	b.extra["dark"] = true
	var coins: int = Game.count("titanium_coin")
	await hour(22.95)
	ok(await until(func(): return Clock.phase == "blue", 10.0), "amanece")
	await seconds(0.5)
	ok(Game.count("titanium_coin") - coins == 8, "4 máquinas en pie en noche normal dan 8 titanios y son %d" % (Game.count("titanium_coin") - coins))
	ok(int(Game.last_fact("night").get("kept", -1)) == 4 and int(Game.last_fact("night").get("lost", -1)) == 1, "queda apuntado el balance")
	ok(w.hud.root.get_children().any(func(c): return c.has_method("show_night")), "sale el balance de la noche")
	ok(int(sky.tonight().get("day", -1)) == Clock.day, "ya está decidida la noche siguiente")
	ok(sky.state.last == ["normal"], "la noche normal queda en la lista")

# ------------------------------------------------------------------ dormir
func _sleep() -> void:
	await hour(16.0)
	_set_kind("hard")
	await seconds(0.5)
	await hour(17.1)
	await seconds(0.5)
	w.hud.open_station(w.colony.find_one("beacon"))
	await frames(3)
	ok(w.hud.window != null, "la Baliza se abre de noche")
	Game.use_energy(50.0)
	Game.power_stored = 1000.0
	var coins: int = Game.count("titanium_coin")
	var day: int = Clock.day
	sky.sleep()
	ok(await until(func(): return Clock.phase == "blue" and not sky.sleeping, 20.0), "se despierta al amanecer")
	ok(Clock.day == day + 1, "ha pasado un solo día")
	near(Game.battery, Game.battery_max, "despierta con la batería llena", 1.0)
	ok(not w.player.input_locked, "RIKO se puede mover")
	ok(Game.power_stored < 1000.0, "la noche gastó energía")
	ok(Game.last_fact("night").get("slept", false), "el balance dice que durmió")
	ok(Game.count("titanium_coin") - coins <= 5, "el premio es menor")
	ok(front.sparks().is_empty(), "no queda ninguna chispa")

# ------------------------------------------------------------------ la Convergencia
func _convergence() -> void:
	var own: String = ["probe", "bloom"].pick_random()      # las demás mecánicas también ofrecen: aquí, lo suyo
	sky.state["event"] = {"day": Clock.day, "id": own, "planet": w.planet_id}
	await hour(7.0)
	ok(await until(func(): return sky.check("event"), 20.0), "en la Convergencia pasa algo")
	ok(sky._rows[1].visible and sky._rows[1].get_child(1).text != "", "la fila dice qué y dónde")
	var first: String = sky.state.event.id
	await hour(10.1)
	await seconds(0.6)
	ok(not sky.check("event"), "y se acaba con ella")
	sky.happen._drop()
	sky.happen._close_bloom()
	# la sonda
	await hour(8.0)
	sky.happen._drop_probe()
	ok(sky.happen.probe != null, "cae una sonda")
	ok(sky.interaction(sky.happen._to, Vector3.FORWARD).is_empty(), "no se abre mientras cae")
	await seconds(5.4)
	ok(sky.here.has("probe"), "la sonda queda en el suelo")
	await reload()
	sky = w.systems.get_system("sky")
	front = sky.fronts[0]
	ok(sky.happen.probe != null, "y sigue ahí al volver a cargar")
	if sky.happen.probe != null:
		await move(sky.happen.probe.global_position + Vector3(2.2, 0, 0))
		var act: Dictionary = sky.interaction(w.player.global_position, Vector3.LEFT)
		ok(act.has("act"), "se puede abrir")
		var circuits: int = Game.count("circuit")
		if act.has("act"):
			act.act.call()
		ok(Game.count("circuit") == circuits + 1 and sky.happen.probe == null, "da un circuito y desaparece")
	# la floración
	sky.happen._open_bloom()
	ok(sky.happen.flowers.size() >= 6, "se abre una floración de %d flores" % sky.happen.flowers.size())
	if not sky.happen.flowers.is_empty():
		var f: Dictionary = sky.happen.flowers[0]
		var pollen: int = Game.count("pollen")
		var act: Dictionary = sky.interaction(f.pos, Vector3.LEFT)
		ok(act.has("act"), "se puede recoger")
		act.act.call()
		ok(Game.count("pollen") == pollen + 3, "cada flor da 3 de polen")
	sky.happen._close_bloom()
	ok(sky.happen.flowers.is_empty(), "la floración se cierra")
	# alargar la Convergencia
	var fake := Fake.new()
	fake.id = "fake"
	fake.world = w
	w.systems.add_child(fake)
	w.systems._by_key["mixed_seconds"] = [fake]
	await seconds(0.5)
	near(Clock.speed, 2.0 / 3.0, "60 segundos más alargan la Convergencia", 0.01)
	await hour(10.2)
	await seconds(0.5)
	near(Clock.speed, 1.0, "y después el reloj vuelve a su paso")
	ok(first == own, "al cargar a mitad de la Convergencia sigue el mismo acontecimiento")
	# luces sueltas
	sky.zone("slow", beacon, 6.0, 2.0)
	ok(not sky.zone_at("slow", beacon + Vector3(3, 0, 0)).is_empty() and sky.zone_at("slow", beacon + Vector3(9, 0, 0)).is_empty(), "una luz en el suelo alcanza 6 m")
	await seconds(2.3)
	ok(sky.zones.is_empty(), "y se apaga sola")

## Dos postes seguidos desde la baliza hacia donde haya sitio. Devuelve la dirección.
func _line() -> Vector3:
	give(Data.building("workshop").cost)
	give(Data.building("pylon").cost)
	for i in 48:
		var d := Vector3(cos(i * TAU / 48.0), 0, sin(i * TAU / 48.0))
		if _free("pylon", beacon + d * 15.0) and _free("pylon", beacon + d * 27.0) and _free("workshop", beacon + d * 34.0):
			await build("pylon", beacon + d * 15.0)
			await build("pylon", beacon + d * 27.0)
			return d
	bad.append("no hay sitio para una línea de postes")
	return Vector3.RIGHT

func _free(what: String, at: Vector3) -> bool:
	return w.colony.check_place(what, at) in ["", "toast_locked"]

func _front(what: String) -> Node:
	for f in sky.fronts:
		if f.name == what:
			return f
	return null

# ------------------------------------------------------------------ CENIZA
func _vents() -> void:
	var f := _front("Vents")
	ok(f != null and f.vents.size() == 8, "hay ocho fumarolas mayores")
	var close := INF
	for v in f.vents:
		var d: float = f.flat(v.pos, beacon)
		close = minf(close, d)
		ok(d > 40.0, "ninguna encima de la baliza (%d m)" % d)
		ok(not w.is_liquid_at(v.pos.x, v.pos.z), "ninguna en la lava")
	ok(close < 95.0, "una queda a la vista de la baliza (%d m)" % close)
	ok(w.colony.check_place("lamp", f.vents[0].pos) != "", "encima no se construye")
	# el turno
	await hour(3.2)
	await seconds(0.3)
	var turn: int = f.next()
	var v: Dictionary = f.vents[turn]
	ok(f.wait() > 5.0 and f.wait() < 11.0, "faltan unos 9 s para el estallido: %.1f" % f.wait())
	await move(v.pos + Vector3(14, 0, 0))
	var bat: float = Game.battery
	ok(await until(func(): return not f.drops.is_empty(), 14.0), "estalla a su hora")
	ok(f.next() == (turn + 1) % 8, "y el turno pasa a la siguiente")
	ok(f.drops.size() >= 4, "escupe trozos: %d" % f.drops.size())
	ok(sky.check("eruption"), "SOLA lo explica la primera vez")
	near(Game.battery, bat, "a 14 metros no quema", 3.0)
	await seconds(1.8)
	var had: int = Game.count("obsidian") + Game.count("sulfur") + Game.count("titanium")
	var n: int = f.drops.size()
	if n > 0:
		await move(f.drops[0].pos)
		await seconds(0.3)
	ok(Game.count("obsidian") + Game.count("sulfur") + Game.count("titanium") > had and f.drops.size() < n, "se recogen al pasar por encima")
	var others: Array = f.drops.map(func(d): return d.node)
	ok(await until(func(): return not others.any(is_instance_valid), 60.0), "los demás se enfrían y desaparecen")
	# de cerca, quema
	Game.battery = 80.0
	await move(v.pos + Vector3(4.5, 0, 0))
	f._erupt(turn)
	ok(Game.battery < 70.0, "demasiado cerca quema la batería")
	# el golpe de energía y la ceniza
	var geo: Node = w.colony.place("geothermal", v.pos + Vector3(0, 0, 18), 0.0, true)
	var sun: Node = w.colony.place("solar", v.pos + Vector3(0, 0, -20), 0.0, true)
	await frames(2)
	await hour(4.0)
	Game.power_capacity = 3000.0
	Game.power_stored = 100.0
	geo.connected = true
	f._burst(v.pos)
	near(Game.power_stored, 700.0, "la central geotérmica recibe 600", 1.0)
	var clean: float = sun.output()
	f._soot(v.pos)
	near(sun.output(), clean * 0.25, "la ceniza deja el panel en la cuarta parte", 0.05)
	await seconds(0.2)
	ok(sky.building_status(sun) != "" and sun.mesh_inst.material_overlay != null, "y se ve")
	await move(sun.global_position + Vector3(3, 0, 0))
	w.player.pulse()
	await seconds(0.2)
	near(sun.output(), clean, "un pulso lo limpia", 0.3)
	ok(sun.mesh_inst.material_overlay == null, "sin rastro de ceniza")
	# se guarda en el mismo sitio
	var where: Vector3 = f.vents[3].pos
	await reload()
	sky = w.systems.get_system("sky")
	ok(_front("Vents").vents[3].pos.distance_to(where) < 0.5, "al volver a cargar siguen en su sitio")

# ------------------------------------------------------------------ NÁCAR
func _frost() -> void:
	var f := _front("Frost")
	Clock.day = 4
	await hour(14.0)
	var d := await _line()
	var cold := await build("workshop", beacon + d * 34.0)
	var tepid := await build("harvester", beacon + d * 17.0 + d.cross(Vector3.UP) * 7.0)
	var post := await build("lamp", tepid.global_position + d * 3.5)
	var safe := await build("battery", beacon + Vector3(6, 0, 0))
	await seconds(1.2)
	ok(cold.connected and tepid.connected, "todo está conectado")
	ok(f.warmth(cold) == 0.0 and f.warmth(tepid) == 0.5 and f.warmth(safe) == 1.0, "calor: %s %s %s" % [f.warmth(cold), f.warmth(tepid), f.warmth(safe)])
	_set_kind("normal")
	sky.tonight()["side"] = 4
	await hour(15.0)
	await seconds(0.6)
	ok(sky.check("warned") and sky._rows[0].visible, "avisa de la helada")
	Game.power_stored = 1400.0
	await hour(17.8)
	await move(beacon + Vector3(0, 0, 4))
	ok(await until(func(): return f.stops(cold), 12.0), "la ráfaga congela lo que está lejos del calor")
	ok(not cold.powered and sky.building_status(cold) != "", "y se queda parado")
	await until(func(): return f.gusts.is_empty(), 12.0)
	ok(not f.stops(safe) and not f.ice.has(safe.get_instance_id()), "junto a la baliza no pasa nada")
	ok(not f.stops(tepid) and f.mult("machine", tepid) == 0.5, "bajo la farola solo hay escarcha")
	# el pulso
	var got: int = Game.count("ice")
	await move(cold.global_position + Vector3(4, 0, 0))
	w.player.pulse()
	await seconds(1.3)
	ok(cold.powered and Game.count("ice") > got, "el pulso rompe el hielo y deja un trozo")
	# un horno en marcha calienta a su vecina
	give({"iron_plate": 40, "wood": 60, "stone": 60, "iron_ore": 60, "copper_ore": 60})
	cold.queue = ["iron_plate", "iron_plate"]
	ok(f.is_hot(cold) and f.warmth(cold) == 1.0, "un taller trabajando da calor")
	cold.queue = []
	f._freeze(cold, 1.0)
	ok(f.stops(cold), "vuelve a congelarse")
	ok(await until(func(): return not f.stops(cold), 60.0), "y con el tiempo se derrite solo")
	ok(sky.guide_blocked(cold, Game.world.hud.tutorial.guide if "guide" in Game.world.hud.tutorial else null) is Dictionary, "la guía responde")

func _ice_song() -> void:
	var s := _front("Ice Song")
	ok(s != null, "hay hielo que canta")
	if s == null:
		return
	s._melt(false)
	s._tries = 0
	await hour(20.0)
	ok(await until(func(): return s.slabs.size() == 8, 7.0), "ocho losas, una por nota: %d" % s.slabs.size())
	var found := 0      # tiene que caber casi siempre, también en lo más espeso
	var t := Time.get_ticks_usec()
	for i in 60:
		found += int(s._way().size() == 9)
	ok(found > 4, "el camino cabe en %d de cada 60 intentos" % found)
	print("[r] buscar sitio: %.2f ms por intento, %d de 60" % [(Time.get_ticks_usec() - t) / 60000.0, found])
	await seconds(0.3)
	ok(sky._rows[1].visible, "la fila dice por dónde seguir")
	var pearls: int = Game.count("pearl")
	for i in s.slabs.size():
		if s.slabs.is_empty():
			break
		await move(s.slabs[i].pos)
		await seconds(0.3)
	ok(Game.count("pearl") == pearls + 3 and s.slabs.is_empty(), "al final, la almeja da tres perlas")
	ok(int(sky.here.get("ice_day", -1)) == Clock.day, "una vez por noche")
	await until(s._lay, 10.0)
	ok(not s.slabs.is_empty() and await until(func(): return s.slabs.is_empty(), 40.0), "si no se sigue, se calla")

# ------------------------------------------------------------------ UMBRA
func _storm() -> void:
	var f := _front("Storm")
	Clock.day = 4
	Game.set_flag("planet_umbra")
	await hour(14.0)
	var d := await _line()
	var rod := await build("rod", beacon - d * 8.0)
	var safe := await build("workshop", beacon - d * 12.0)
	var bare := await build("workshop", beacon + d * 34.0)
	await seconds(1.2)
	ok(rod.connected and f.rod_for(safe.global_position) == rod and f.rod_for(bare.global_position) == null, "el pararrayos cubre 18 metros")
	ok(not rod in f.targets(), "un pararrayos no se apaga")
	_set_kind("normal")
	await hour(15.0)
	await seconds(0.6)
	ok(sky.check("warned"), "avisa de la tormenta")
	Game.power_stored = 0.0
	Game.battery = 100.0
	await hour(17.05)
	await move(beacon + Vector3(0, 0, 4))
	for i in 24:      # de uno en uno, hasta que le toca a cada una
		if f.stops(bare) and sky.tonight().caught > 0:
			break
		f.load_of.clear()
		f._n = 0
		f._aim()
		await seconds(3.0)
	ok(f.stops(bare) and sky.tonight().caught > 0, "un rayo para la máquina sin proteger y el pararrayos se lleva otro")
	ok(not f.stops(safe), "la protegida sigue en marcha")
	ok(float(sky.tonight().won) >= 60.0, "el rayo se guarda: %s" % sky.tonight().won)
	await move(bare.global_position + Vector3(4, 0, 0))
	w.player.pulse()
	await seconds(1.3)
	ok(bare.powered and not f.stops(bare), "un pulso la reinicia")
	f.load_of[rod.get_instance_id()] = 3.0
	ok(f.rod_for(safe.global_position) == null and sky.building_status(rod) != "", "al tercero se satura")
	await seconds(8.0)
	ok(f.rod_for(safe.global_position) == rod, "y al rato vuelve a servir")
	f.halt(bare, 1.0)
	await seconds(1.4)
	ok(not f.stops(bare), "la corriente vuelve sola")
	# cristales cargados
	var spot := {}
	for key in w.chunks:
		var c: Node = w.chunks[key]
		for i in c.things.size():
			if c.things[i].k == "exotic" and c.things[i].alive and spot.is_empty():
				spot = {"chunk": c, "index": i, "thing": c.things[i]}
	ok(not spot.is_empty(), "hay cristales exóticos cerca")
	if not spot.is_empty():
		await hour(18.5)
		w.harvest(spot, 1.0, true)
		ok(not spot.thing.alive, "un cristal gastado")
		f._charge(spot.thing.p)
		ok(spot.thing.alive and f.charged.has(spot.thing.id), "el rayo lo devuelve, cargado")
		var had: int = Game.count("exotic_matter")
		w.harvest(spot, 1.0, true)
		ok(Game.count("exotic_matter") == had + 4, "y da el doble: %d" % (Game.count("exotic_matter") - had))
	# dormir
	Game.power_stored = 0.0
	var won := float(sky.tonight().won)
	f.sleep(1, 4)
	ok(float(sky.tonight().won) - won == 120.0, "durmiendo, el pararrayos guarda dos por tanda")
	await hour(22.95)
	ok(await until(func(): return Clock.phase == "blue", 10.0), "amanece")
	await seconds(0.4)
	ok(f.down.is_empty() and f.charged.is_empty() and f.aimed.is_empty(), "y no queda nada de la tormenta")
