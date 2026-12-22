extends "res://tools/test/sys_test.gd"
## La búsqueda de piezas: rumbos que se cruzan, rastro, modo guiado, los seis retos y que todo
## siga igual al guardar y volver.

const Search := preload("res://scripts/systems/search.gd")

var s: GameSystem

func _at(p: Vector2) -> Vector3:
	return Vector3(p.x, 0, p.y)

func _me() -> Vector2:
	return Vector2(w.player.global_position.x, w.player.global_position.z)

func _go(p: Vector2) -> void:
	await move(_at(p))
	await until(func(): return w.chunks.has(w.chunk_of(_at(p))) and s.tasks.values().all(func(t): return t.awake() or t.distance(p) > 90.0), 90.0)
	await seconds(0.3)

func _part(p: String) -> Dictionary:
	return w.feature("part_" + p)

## Con las piezas anteriores recuperadas, la siguiente de la historia es `p`.
func _until_part(p: String) -> void:
	for q in Data.planet("fronda").parts:
		if q == p:
			break
		if not q in Game.parts_found:
			Game.parts_found.append(q)
			Game.set_flag("part_" + q)
			Game.planet_state().harvested["part_" + q] = -1.0
	Events.quest_updated.emit()
	await frames(3)

func _scan() -> void:
	w.player._scan_cd = 0.0
	w.player.scan()
	await frames(2)

## Coge la pieza con la tecla E, como cualquiera.
func _grab(p: String) -> bool:
	var f := _part(p)
	await _go(f.pos + Vector2(4.6, 0).rotated(0.4))
	await seconds(0.4)
	w.player.interact()
	await seconds(3.6)
	return p in Game.parts_found

func run() -> void:
	Loc.set_setting("general", "search", "cones")
	Game.guide_state["act1"] = true
	Game.battery_max = 5000.0
	Game.battery = 5000.0
	Clock.speed = 0.0              # la hora la ponen las pruebas
	s = w.systems.get_system("search")
	ok(s != null, "la mecánica existe")
	ok(s.tasks.size() == 6, "hay seis retos")
	await _sites()
	await _geometry()
	await _search()
	await _reactor()
	await _antenna()
	await _radar()
	await _gear()
	await _shield()
	await _wing()
	await _engine()
	await _guided()
	await _others()
	Clock.speed = 1.0

# ------------------------------------------------------------------ sitios
func _sites() -> void:
	for t in s.tasks.values():
		ok(not t.done(), "%s empieza sin resolver" % t.part)
	var r = s.tasks.reactor
	near(r.earth.distance_to(r.f.pos), s.cfg.reactor.earth, "la toma de tierra queda a tres postes", 0.6)
	ok(w.gen.height(r.earth.x, r.earth.y) > w.gen.water, "la toma de tierra está en seco")
	ok(not w.site_at(_at(r.earth), 0.0).is_empty(), "encima de la toma de tierra no se construye")
	var e = s.tasks.jump_engine
	for i in [1, 2]:
		var d: float = e.pits[i].distance_to(e.pits[0])
		ok(d >= s.cfg.engine.apart[0] - 0.5 and d <= s.cfg.engine.apart[1] + 0.5, "cráter %d a la distancia justa (%d m)" % [i, d])
	ok(e.pits[1].distance_to(e.pits[2]) > 30.0, "los dos cráteres nuevos no se pisan")
	var h = s.tasks.heat_shield
	near(h.plants[-1].distance_to(h.f.pos), 6.9, "la última planta está al lado del Escudo", 0.1)
	for i in h.plants.size() - 1:
		ok(h.plants[i].distance_to(h.plants[i + 1]) < 11.2, "de una planta a la siguiente se llega")
	var g = s.tasks.landing_gear
	ok(g.spots.filter(func(x): return x.firm).size() >= g.need() and g.need() > 0, "hay suelo firme para todos los cables")

# ------------------------------------------------------------------ rumbos
## Los números aprobados: mediana de la zona con una, dos y tres lecturas a unos 280 m.
func _geometry() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var sides := [[], [], []]
	var inside := true
	for n in 60:
		var f := {"id": "prueba_%d" % n, "kind": "part", "part": "", "pos": Vector2.from_angle(rng.randf() * TAU) * 280.0}
		var from := Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		for i in 3:
			var r: Dictionary = s.read(f, from, 9.0)
			sides[i].append(s.zone(f).side)
			inside = inside and Geometry2D.is_point_in_polygon(f.pos, s.zone(f).poly)
			# La segunda, 100 m en diagonal; la tercera, desde el centro de la zona
			from = s.zone(f).c if i == 1 else from + Vector2.from_angle(r.bearing[2] + deg_to_rad(48.0)) * 100.0
			if from.distance_to(f.pos) < s.cfg.trail:
				break
		s.here.bear.erase(f.id)
	ok(inside, "lo que se busca está siempre dentro de la zona")
	for l in sides:
		l.sort()
	var m := sides.map(func(l): return int(l[l.size() / 2]))
	print("[search] lado de la zona con 1, 2 y 3 lecturas: ", m)
	ok(m[0] > m[1] * 1.3 and m[1] > m[2] * 1.2, "cada lectura desde otro sitio afina: %s" % [m])
	var f := _part("reactor")
	var p: Vector2 = f.pos + Vector2(150, 0)
	var a: Dictionary = s.read(f, p, 9.0)
	var b: Dictionary = s.read(f, p + Vector2(0.5, 0), 9.0)
	ok(b.again and s.bearings(f.id).size() == 1, "repetir sin moverse no suma otra lectura")
	near(a.bearing[2], (f.pos - p).angle(), "el rumbo apunta a la pieza", deg_to_rad(9.0))
	for i in 8:
		s.read(f, f.pos + Vector2.from_angle(i) * 180.0, 9.0)
	ok(s.bearings(f.id).size() == int(s.cfg["keep"]), "solo se guardan las últimas lecturas")
	s.here.bear.clear()
	s._zones.clear()

func _search() -> void:
	await _until_part("hull_panel")
	await _go(w.gen.landing + Vector2(5, 5))
	await _scan()
	ok(w.hud.scan_t > 0.0, "el Panel del casco conserva la flecha exacta")
	w.hud.scan_t = 0.0
	await _until_part("reactor")
	var f := _part("reactor")
	var heard := []
	var ear_ := func(k): heard.append(k)
	Events.tutorial_event.connect(ear_)
	ok(not s.pinned(f), "sin verlo, el Reactor no sale en el mapa")
	await _go(f.pos + Vector2(170, 20))
	await _scan()
	ok(w.hud.scan_t <= 0.0 and s.bearings(f.id).size() == 1, "el Reactor da un rumbo, no una flecha")
	ok("search:read" in heard, "se avisa de la primera lectura")
	ok(s.check("bearing") and not s.check("crossed"), "la lección de los rumbos toca ahora")
	var one: float = s.zone(f).side
	await _go(f.pos + Vector2(110, 120))
	await _scan()
	ok(s.bearings(f.id).size() == 2 and s.zone(f).side < one * 0.8, "la segunda lectura cruza la primera")
	ok("search:cross" in heard and s.check("crossed"), "se avisa del cruce")
	ok(not s.gauge.visible, "lejos no hay termómetro")
	await _go(f.pos + Vector2(50, 0))
	await seconds(0.6)
	ok(s.trailing() and s.gauge.visible and s.heat_word(50.0) == "cold", "a 50 m empieza el rastro, frío")
	ok("search:trail" in heard, "se avisa del rastro")
	ok(s._trails.has(f.id), "hay marcas en el suelo")
	await _scan()
	ok(s.bearings(f.id).size() == 2, "dentro del rastro el escáner no da rumbos")
	await _go(f.pos + Vector2(33, 0))
	ok(s.heat_word(33.0) == "warm" and s.heat_word(26.5) == "hot", "tibio y caliente")
	ok(s.glow(f.id) < 0.4, "la columna de luz todavía no se ve")
	await _go(f.pos + Vector2(22, 0))
	await seconds(0.4)
	ok(s.seen(f) and s.pinned(f) and "search:found" in heard, "visto a 22 m: queda marcado")
	ok(not s.trailing(), "al verlo se acaba el rastro")
	await seconds(1.5)
	near(s.glow(f.id), 1.0, "cerca, la columna de luz se enciende del todo", 0.05)
	Events.tutorial_event.disconnect(ear_)

# ------------------------------------------------------------------ retos
func _reactor() -> void:
	var t = s.tasks.reactor
	ok(t.awake(), "el reto del Reactor se monta al llegar")
	ok(not await _grab("reactor"), "cargado no se puede coger")
	var e0 := Game.battery
	await _go(t.f.pos + Vector2(3.6, 0))
	await seconds(0.4)
	ok(Game.battery < e0 - 5.0, "tocarlo suelta una descarga")
	await _go(t.f.pos + Vector2(14, 0))
	ok(t.missing() == 3, "hacen falta tres postes, no %d" % t.missing())
	ok(w.systems.grid_sources().size() == 2, "el constructor enseña el alcance del Reactor y de la tierra")
	for i in 3:
		var p: Vector2 = t.next_post()
		Game.add_item("wood", 2)
		Game.add_item("copper_ore", 2)
		ok(w.colony.check_place("pylon", _at(p)) == "", "el poste %d cabe donde dice la guía" % (i + 1))
		var b: Node = w.colony.place("pylon", _at(p) + Vector3.UP * w.height_at(p.x, p.y), 0.0)
		await seconds(0.4)
		ok(b in t.chain and not b.needs_grid(), "el poste %d entra en la cadena" % (i + 1))
		ok(b.connected or s.building_status(b).contains("%d/3" % (i + 1)) or i == 2, "el poste cuenta por dónde va")
		if i == 1:
			ok(t._fire < 0.0, "con dos postes no basta")
			await reload()
			s = w.systems.get_system("search")
			t = s.tasks.reactor
			await _go(t.f.pos + Vector2(14, 0))
			await seconds(0.8)
			ok(t.chain.size() == 2, "al volver a la partida la cadena sigue ahí")
			Clock.speed = 0.0
	ok(await until(func(): return t.done(), 5.0), "con tres postes se descarga")
	ok(await _grab("reactor"), "descargado, se recupera")
	await frames(20)
	ok(not s.tasks.has("reactor"), "el reto se desmonta")

func _antenna() -> void:
	var t = s.tasks.antenna
	var f: Dictionary = t.f
	ok(s.current().get("id", "") == f.id, "ahora se busca la Antena")
	await _go(f.pos + Vector2(5, 0))
	await seconds(0.6)
	ok(w.player.target_act.get("text", "") == tr("search_act_tune"), "se ofrece conectarse")
	w.player.interact()
	await seconds(0.3)
	ok(t.linked, "conectada")
	var home: float = (Vector2(w.colony.find_one("beacon").global_position.x, w.colony.find_one("beacon").global_position.z) - f.pos).angle()
	await _go(f.pos + Vector2.from_angle(home + PI) * 6.0)
	await seconds(2.5)
	ok(t.q < 0.4 and int(t.data.get("stage", 0)) == 0, "del lado contrario solo hay ruido")
	await _go(f.pos + Vector2.from_angle(home) * 6.0)
	ok(await until(func(): return int(t.data.get("stage", 0)) == 1, 6.0), "mirando a la baliza suena limpia")
	var other: Dictionary = t.goal()
	ok(other.has("f"), "la segunda señal es de otra pieza")
	await _go(f.pos + Vector2.from_angle((other.pos - f.pos).angle()) * 6.0)
	ok(await until(func(): return t.done(), 6.0), "la segunda señal también se encuentra")
	ok(s.bearings(other.f.id).size() == 1 and s.bearings(other.f.id)[0][3] < 3.0, "y deja un rumbo fino en el mapa")
	ok(await _grab("antenna"), "la Antena se recupera")

func _radar() -> void:
	var b: Node = await build("radar", w.colony.find_one("beacon").global_position + Vector3(10, 0, 8))
	Game.set_flag("radar")
	await seconds(0.6)
	var left := w.features.filter(func(f): return f.kind == "part" and not s.gone(f)) as Array
	ok(b != null and left.size() == 4, "quedan cuatro piezas")
	for f in left:
		ok(s.bearings(f.id).any(func(x): return x.size() > 4 and x[4] == "radar"), "el Radar da un rumbo de " + f.id)
		ok(not s.pinned(f), "pero no el punto exacto de " + f.id)

func _gear() -> void:
	var t = s.tasks.landing_gear
	await _go(t.f.pos + Vector2(10, 0))
	await seconds(0.6)
	var low: float = t.thing().thing.p.y
	ok(not await _grab("landing_gear"), "hundido no se puede coger")
	near(w.systems.mult("move_speed"), s.cfg.gear.slow, "el barro frena")
	await _go(t.f.pos + Vector2(150, 0) * (1.0 if t.f.pos.x < 0.0 else -1.0))
	ok(not t.awake(), "lejos, el reto se desmonta")
	await _go(t.f.pos + Vector2(10, 0))
	near(t.thing().thing.p.y, low, "al volver no se ha hundido más", 0.05)
	for i in t.spots.size():
		if not t.spots[i].firm:
			await _go(t.spots[i].p)
			w.player.interact()
			await seconds(1.6)
			ok(t._has(t.failed(), i) and t.anchored().is_empty(), "en blando el cable se suelta")
			ok(w.player.target_act.get("no", "") != "", "y no se vuelve a intentar ahí")
			break
	var n := 0
	for i in t.spots.size():
		if t.spots[i].firm and n < t.need():
			n += 1
			await _go(t.spots[i].p)
			w.player.interact()
			await seconds(1.6)
			ok(t.anchored().size() == n, "cable %d en suelo firme" % n)
	ok(await until(func(): return t.done(), 6.0), "con tres cables sale del barro")
	near(t.thing().thing.p.y, low + s.cfg.gear.depth, "ha subido entero", 0.1)
	near(w.systems.mult("move_speed"), 1.0, "ya no frena")
	ok(await _grab("landing_gear"), "el Tren se recupera")

func _shield() -> void:
	var t = s.tasks.heat_shield
	await _go(t.plants[0] + Vector2(12, 0))
	await seconds(1.0)
	ok(t.is_lit(0) and not t.is_lit(1), "solo la primera planta está encendida")
	await _go(t.plants[1])
	ok(not t.is_lit(1), "sin luz no se enciende nada")
	await _go(t.plants[0])
	ok(t.carry > 3.0, "la planta encendida da luz")
	await seconds(0.2)
	await _go(t.plants[0] + Vector2(6, 0))
	await seconds(5.0)
	ok(t.carry <= 0.0, "la luz se acaba")
	ok(t._shades.size() > 0, "hay chispas de sombra, también de día")
	await _go(t.plants[0])
	t.steal()
	ok(t.carry <= 0.0, "una chispa se la lleva")
	for i in range(1, t.plants.size()):
		await _go(t.plants[i - 1])
		await _go(t.plants[i])
		ok(t.is_lit(i), "de planta en planta: %d" % i)
		if i == 2:
			ok(w.colony.lit(_at(t.plants[2])), "donde hay planta encendida, hay luz")
			await reload()
			s = w.systems.get_system("search")
			t = s.tasks.heat_shield
			Clock.speed = 0.0
			await _go(t.plants[2])
			await seconds(0.5)
			ok(t.is_lit(2) and not t.is_lit(3), "lo encendido se recuerda")
	ok(t.done() and t._shades.is_empty(), "el Escudo queda a la luz")
	ok(await _grab("heat_shield"), "el Escudo se recupera")

func _wing() -> void:
	var t = s.tasks.wing
	await _go(t.f.pos + Vector2(12, 0))
	await seconds(0.6)
	var p: Vector3 = w.resolve_collision(_at(t.f.pos + Vector2(3, 0)), 0.45)
	ok(Vector2(p.x, p.z).distance_to(t.f.pos) > 5.0, "la cúpula no deja pasar")
	await _go(t.pillars[0] + Vector2(1.5, 0))
	w.player._pulse_cd = 0.0
	w.player.pulse()
	ok(t.lit[0] > 0.0 and t.lit[1] <= 0.0, "un pulso enciende el cristal de al lado")
	await seconds(s.cfg.wing.hold + 0.3)
	ok(t.lit[0] <= 0.0, "y se apaga solo")
	await _wing_light(t)
	for i in 3:
		await _go(t.pillars[i] + (t.pillars[i] - t.f.pos).normalized() * 1.5)
		w.player._pulse_cd = 0.0
		w.player.pulse()
	await frames(2)
	ok(t.done(), "los tres a la vez abren el cierre")
	p = w.resolve_collision(_at(t.f.pos + Vector2(4.4, 0)), 0.45)
	near(Vector2(p.x, p.z).distance_to(t.f.pos), 4.4, "la cúpula ya no estorba", 0.05)
	ok(await _grab("wing"), "el Ala se recupera")

## El otro modo de abrir el Ala: soltar luz rosa junto al cierre (mecánica «light», si está).
func _wing_light(t: Node) -> void:
	var light: GameSystem = w.systems.get_system("light")
	if light == null:
		return
	Game.apply_upgrade("lantern")
	var out: Vector2 = (t.pillars[0] - t.f.pos).normalized().rotated(PI / 3.0)      # entre dos cristales
	await _go(t.f.pos + out * 7.2)
	for c in ["blue", "pink"]:
		light.state.flasks = [c, "", ""]
		light.state.sel = 0
		await seconds(0.5)
		ok((light.goal.get("what", "") == "lock") == (c == "pink"), "T ofrece el cierre solo con su luz: %s, %s" % [c, light.goal.get("what", "")])
		press("light_use")
		ok(await until(func(): return t.done(), 4.0) == (c == "pink"), "con luz %s el Ala %s" % [c, "se abre" if c == "pink" else "sigue cerrada"])
	# Se vuelve a cerrar, para probarlo también con el pulso
	t.data.erase("done")
	t._strike()
	await seconds(12.5)

func _engine() -> void:
	var t = s.tasks.jump_engine
	Clock.speed = 1.0
	await _set_phase("blue")
	await _go(t.pits[1] + Vector2(9, 0))
	await seconds(0.8)
	ok(s.seen(t.f), "cualquiera de sus cráteres descubre el Motor")
	ok(not t.thing().thing.alive, "la pieza de siempre está escondida")
	ok(t.next().phase == "mixed" and t.next().pit == 1, "lo siguiente es la mezcla, en el cráter 2")
	await _go(t.pits[1] + Vector2(4.4, 0))
	await seconds(0.3)
	ok(w.player.target_act.get("no", "") != "", "en un cráter vacío solo se lee la piedra")
	await _set_phase("mixed")
	await seconds(0.2)
	ok(t.spot == 1 and t.caught(), "con la mezcla, aparece ahí")
	await seconds(s.cfg.engine.window + 0.5)
	ok(not t.caught() and w.player.target_act.get("no", "") != "", "pasados unos segundos ya no se puede coger")
	await _set_phase("pink")
	ok(t.spot == 2, "con luz rosa salta al tercero")
	await _go(t.pits[1] + Vector2(4.4, 0))
	await _set_phase("night")
	await seconds(0.4)
	ok(t.caught(), "de noche vuelve al segundo")
	w.player.interact()
	await seconds(s.cfg.engine.take + 0.6)
	ok("jump_engine" in Game.parts_found, "se coge al vuelo")
	await frames(20)
	ok(s.tasks.is_empty(), "no quedan retos")
	Clock.speed = 0.0

## Pone el reloj justo al empezar una fase y espera a que se note.
func _set_phase(p: String) -> void:
	for q in Clock.phases:
		if q.id == p:
			Clock.hour = q.start + 0.01
	await frames(3)

# ------------------------------------------------------------------ lo demás
func _guided() -> void:
	Loc.set_setting("general", "search", "guided")
	Quests.guide_feature = "core"
	await _go(w.gen.landing + Vector2(4, 4))
	var f: Dictionary = s.pick("core")
	w.hud.scan_t = 0.0
	Game.guide_state["track"] = ""
	await _scan()
	ok(w.hud.scan_t > 0.0 and s.bearings(f.id).is_empty(), "en modo guiado, flecha exacta")
	w.hud.scan_t = 0.0
	Loc.set_setting("general", "search", "cones")

func _others() -> void:
	# Núcleos y ecos: conos y rastro, sin reto
	for f in w.features:
		if f.kind == "echo":
			await _go(f.pos + Vector2(45, 0))
			await until(func(): return s._trails.has(f.id), 8.0)
			if w.is_liquid_at(_me().x, _me().y):
				continue
			ok(s._trails.has(f.id), "los ecos también dejan marcas")
			ok(not s.exact(f) and not s.seen(f), "y también se buscan")
			break
	# Una partida de la 0.7.1 no trae nada de esto
	var ps: Dictionary = Game.planet_state()
	ps.sys.erase("search")
	Game.systems.erase("search")
	await reload()
	s = w.systems.get_system("search")
	ok(s.tasks.is_empty() and s.here.get("sites", {}).is_empty(), "con las piezas ya recogidas, una partida antigua no gana retos")
	ps = Game.planet_state()
	for p in ["wing", "jump_engine"]:
		Game.parts_found.erase(p)
		Game.flags.erase("part_" + p)
		ps.harvested.erase("part_" + p)
	ps.sys.erase("search")
	await reload()
	s = w.systems.get_system("search")
	ok(s.tasks.size() == 2 and s.tasks.has("wing"), "y a medias, solo los de las piezas que faltan")
