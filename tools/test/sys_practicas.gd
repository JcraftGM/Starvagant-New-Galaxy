extends "res://tools/test/sys_test.gd"
## Las prácticas guiadas (data/practices.json) y el turno de las lecciones, jugando de verdad.
##   godot --headless --fixed-fps 20 --path . -- --sistema=practicas [--solo=rift,song,reglas]
## De cada práctica prepara su momento y comprueba que sale sola (o que la ofrece «Guíame»), que la
## acompaña su tarjeta y que se aprende haciendo solo lo que marca la guía: lo hacen las manos del
## jugador automático (tutorial_bot.gd), andando y con las mismas teclas y botones que una persona.
## Luego, las reglas: cuándo no sale ninguna, qué pasa con G, quién interrumpe a quién y qué
## lección habla antes. Con --fotos=<ruta base> y sin --headless guarda cómo se ve cada paso.

const Bot := preload("res://tools/test/tutorial_bot.gd")
const Practices := preload("res://scripts/tutorial/practices.gd")
const Lessons := preload("res://scripts/tutorial/lessons.gd")
const LIMIT := {"search": 600.0, "rift": 240.0, "door": 200.0}      # segundos para acabarla; las demás, 150

var bot: Node
var tut: Node
var home: Vector3

func run() -> void:
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--solo="):
			only = Array(a.trim_prefix("--solo=").split(","))
	bot = Bot.new()
	bot.mode = "manos"
	add_child(bot)
	_hands(false)
	_find()
	_past_act1()
	for id in ["search", "flask", "release", "door", "post", "order", "upgrade", "trap", "swarm", "song", "rift", "crew"]:
		if only.is_empty() or id in only:
			await _practice(id)
	if only.is_empty() or "reglas" in only:
		await _rules()
		await _turns()
	if only.is_empty() or "routes" in only:
		await _practice("routes")
		await _trip()

func _find() -> void:
	tut = w.hud.tutorial
	home = w.colony.find_one("beacon").global_position

## Por qué no sale nada: lo que mira el motor antes de dar paso a una práctica o a una lección.
func _why() -> String:
	return "modo %s, práctica «%s», paso «%s», tarjeta «%s», esperan %s, silencio %.1f, ventana «%s», hablando %s, celebra «%s», hueco %.0f, hora %.1f" % [tut.mode(), Practices.on(), tut.step.get("sig", ""), tut.lessons.current.get("id", ""),
		tut.lessons._waiting.map(func(l): return l.id), tut.lessons._quiet, w.hud.window_kind(), w.hud.talking(), tut.practices.won, tut.practices._gap, Clock.hour]

func _hands(on: bool) -> void:
	bot.set_physics_process(on)
	if not on:
		bot._release()

func sys(id: String) -> GameSystem:
	return w.systems.get_system(id)

## Como si se acabaran de completar los primeros pasos: lo siguiente es buscar el Reactor.
func _past_act1() -> void:
	for q in Data.quests.main.fronda:
		if q.id == "f07":
			break
		Game.quest_state.done.append(q.id)
		for f in q.get("flags", []):
			Game.set_flag(f)
	for p in ["ai_core", "hull_panel"]:
		Game.parts_found.append(p)
		Game.set_flag("part_" + p)
		Game.planet_state().harvested["part_" + p] = -1.0
	Game.guide_state.act1 = true
	Events.quest_updated.emit()

## Espera a que SOLA y los robots acaben de hablar: mientras tanto no sale nada.
func _calm() -> void:
	var t := 0.0
	while t < 2.0:
		t = 0.0 if w.hud.talking() else t + get_process_delta_time()
		await get_tree().process_frame

static func lesson(id: String) -> Dictionary:
	return Lessons.all().filter(func(l): return l.id == id)[0]

## Empieza de cero con las lecciones y las prácticas, con las de los primeros pasos ya vistas, y
## deja solo estas prácticas en juego.
func _fresh(list: Array) -> void:
	tut.lessons.restart()
	for l in Lessons.all():
		if not l.has("sys"):
			tut.lessons._set_state(l.id, "done")
	Game.guide_state.asked = ""
	Quests.unpin()
	var st: Dictionary = tut.practices._book().st
	for p in Practices.all():
		if not p.id in list:
			st[p.id] = "off"
	tut.practices._gap = 0.0
	# Los robots piden cosas al azar, y su tarjeta haría esperar a la práctica que se prueba
	sys("crew").talk.open().clear()
	sys("crew").state["req_next"] = 1e12

# ------------------------------------------------------------------ una práctica entera
func _practice(id: String) -> void:
	var def := Practices.get_def(id)
	await move(home + Vector3(0, 0, 5))      # lejos de donde acabó la anterior
	_fresh([id])
	tut.practices._gap = 999.0
	await call("_set_" + id)
	await _calm()
	tut.practices._gap = 0.0
	var l := lesson(def.lesson)
	if def.get("auto", true):
		ok(await until(func(): return Practices.on() == id, 40.0), "%s: no sale sola: %s; %s" % [id, _why(), sys("light").at_hand])
	else:
		await seconds(3.0)
		ok(Practices.on() == "", "%s: sale sin pedirla" % id)
		ok(tut.can_guide(l), "%s: su lección no ofrece «Guíame»" % id)
		tut.guide_lesson(l)
	if Practices.on() != id:
		return
	var t := 0.0
	var cards := []
	var steps := []
	var kinds := []
	var lost := 0.0
	# Como cualquiera, primero lee: la tarjeta sale con la práctica, en cuanto SOLA acabe de hablar.
	while def.get("auto", true) and t < 20.0 and cards.is_empty() and l.when.all(tut.lessons.check):
		await get_tree().process_frame
		t += get_process_delta_time()
		if tut.lessons.current.get("id", "") == l.id:
			cards.append(l.id)
	bot.indoors = id == "door"
	_hands(true)
	while Practices.on() == id and t < float(LIMIT.get(id, 150.0)):
		await get_tree().process_frame
		t += get_process_delta_time()
		var c: String = tut.lessons.current.get("id", "")
		if c != "" and not c in cards:
			cards.append(c)
		var s: Dictionary = tut.step
		lost = lost + get_process_delta_time() if s.is_empty() else 0.0
		if lost > 1.5:
			ok(false, "%s: la guía se queda sin paso tras %s" % [id, steps])
			lost = -99.0
		if not s.is_empty() and (steps.is_empty() or steps[-1] != s.sig):
			steps.append(s.sig)
			ok(s.text != "" and not "{" in s.text and not "gd_" in s.text, "%s: texto roto en %s: %s" % [id, s.sig, s.text])
			print("[practicas]    %s [%s] %s" % [Bot._clock(t), s.sig, s.text])
			if photos != "" and not s.sig.get_slice(":", 0) in kinds:
				kinds.append(s.sig.get_slice(":", 0))
				_hands(false)
				await seconds(0.8)
				await shot("%s_%s" % [id, kinds[-1]])
				_hands(true)
		if id == "rift" and w.interior != null:
			_hands(false)
			await _inside()
			_hands(true)
	_hands(false)
	ok(tut.practices.state(id) == "done", "%s: no se aprende en %d s; pasos %s; %s" % [id, t, steps.slice(-6), bot._where()])
	ok(tut.practices.won == l.id, "%s: no se celebra" % id)
	await seconds(0.5)
	await shot(id + "_fin")
	ok(l.id in cards or not def.get("auto", true), "%s: no sale su tarjeta, y sí %s; %s" % [id, cards, _why()])
	print("[practicas] %s: %s, %d pasos, tarjetas %s" % [id, Bot._clock(t), steps.size(), cards])
	await seconds(5.0)
	ok(Practices.on() == "" and not tut.guide_visible(), "%s: la guía no se retira al acabar" % id)
	if w.hud.window != null:
		w.hud.close_window()
	if id == "door":
		await _room()
	elif w.interior != null:
		await _leave()

# ------------------------------------------------------------------ el momento de cada una
func _set_search() -> void:
	await hour(9.0)

func _set_flask() -> void:
	Game.upgrades["lantern"] = 1
	Clock.day = 3
	await hour(9.0)
	for i in sys("light").flasks().size():
		sys("light").flasks()[i] = ""
	await move(home + Vector3(0, 0, 5))

func _set_release() -> void:
	await _set_flask()
	sys("light").flasks()[0] = "blue"
	tut.lessons.did("light_fill")

## De madrugada, con los frascos vacíos y la puerta de la primera sala, que pide azul, a la vista.
## Antes, lo que pasa al llegar a deshora: la lección no espera a que se pueda practicar.
func _set_door() -> void:
	await _set_flask()
	var d: Dictionary = sys("light").rooms.doors[0]
	var out: Vector3 = (home - d.pos).normalized()
	await hour(12.0)
	tut.lessons.did("light_fill")
	await move(d.pos + out * 10.0)
	await _calm()
	tut.practices._gap = 0.0
	ok(await until(func(): return tut.lessons.current.get("id", "") == "light_door", 40.0), "door: sin la luz que pide no sale la lección: %s" % _why())
	ok(Practices.on() == "", "door: la práctica sale sin poder hacerse")
	_fresh(["door"])
	tut.practices._gap = 999.0
	tut.lessons.did("light_fill")
	await hour(2.0)
	await move(d.pos + out * 36.0)

func _set_post() -> void:
	give(sys("economy").cfg.post.cost)
	await move(home + Vector3(0, 0, 5))
	sys("economy").here["known"] = true

func _set_order() -> void:
	await move(home + Vector3(6, 0, 9))

func _machine(id: String, at: Vector3) -> Node:
	var b: Node = w.colony.find_one(id)
	return b if b != null else await build(id, home + at)

func _set_upgrade() -> void:
	var b: Node = await _machine("lamp", Vector3(8, 0, 0))
	for m in b.def.modes.values():
		give(m.cost)
	await seconds(1.0)

func _set_trap() -> void:
	var b: Node = await _machine("lamp", Vector3(8, 0, 0))
	b.extra.erase("mode")
	give(b.def.modes.trap.cost)
	await seconds(1.0)

func _set_swarm() -> void:
	await _machine("workshop", Vector3(10, 0, 0))
	await _machine("harvester", Vector3(-9, 0, 4))
	var sky := sys("sky")
	Clock.day = 4
	await hour(14.0)
	sky.tonight()["kind"] = "normal"
	await hour(15.1)
	await seconds(0.6)
	Game.battery = Game.battery_max
	await move(home + Vector3(0, 0, 32))
	await hour(17.8)
	ok(await until(func(): return sky.check("stuck"), 80.0), "swarm: ninguna chispa se pega")

## Una noche sin enjambre: sus oleadas se dan por pasadas antes de que lleguen.
func _quiet_night(day: int) -> void:
	Clock.day = day
	await hour(15.5)
	await seconds(0.6)
	sys("sky").tonight()["wave"] = 99
	await hour(18.5)
	await frames(2)
	for f in sys("sky").fronts:
		f.dawn()
	await frames(2)

func _echoes() -> void:
	for e in ["echo_fronda_1", "echo_fronda_3", "echo_fronda_6", "echo_fronda_7"]:
		if not e in Game.echoes:
			Game.echoes.append(e)

func _set_song() -> void:
	_echoes()
	await _quiet_night(6)
	await move(home + Vector3(0, 0, 9))

func _set_rift() -> void:
	Clock.day = 8
	await hour(6.5)
	await seconds(0.3)
	sys("sky").state["event"] = {"day": 8, "id": "rift", "planet": w.planet_id}
	Game.battery = Game.battery_max * 0.4      # que mande a recargar antes
	await move(home + Vector3(0, 0, 12))
	await hour(7.3)

func _robot(rid: String) -> void:
	if Game.companion(rid).is_empty():
		Game.companions.append({"id": rid, "task": "rest", "mood": 70.0, "missions": 0, "perks": []})
		Events.companions_changed.emit()
	await frames(3)

func _set_crew() -> void:
	Clock.day = 9
	await hour(11.0)
	await _robot("brisa")
	Game.set_flag("assigned_task")
	await move(home + Vector3(0, 0, 9))

func _set_routes() -> void:
	await _robot("brisa")
	sys("crew").leave("brisa")
	for p in Data.planet("fronda").parts:
		Game.set_flag("part_" + p)
	for f in ["ship_repaired", "planet_ceniza", "robot_factory", "assigned_task"]:
		Game.set_flag(f)
	for q in Data.quests.main.fronda + Data.quests.main.ceniza.slice(0, 6):
		if not q.id in Game.quest_state.done:
			Game.quest_state.done.append(q.id)
	await travel("ceniza")
	_find()
	Game.add_item("fuel_cell", 4)      # de «Hacia el frío» solo falta lo que se hace aquí
	await seconds(1.0)

## Cuando la historia pide cambiar de planeta, la práctica de las rutas no sale: mandar el Errante
## dejaría al jugador en tierra, esperándolo. Si la pide él, sí.
func _trip() -> void:
	Clock.day += 1      # ya ha vuelto la de la práctica
	await seconds(1.0)
	_quiet(["routes"])
	Game.guide_state.lessons.erase("routes_first")
	sys("routes").state.erase("count")
	Game.quest_state.done.append("c07")
	Events.quest_updated.emit()
	await _calm()
	await seconds(8.0)
	ok(sys("routes").check("ready") and Quests.current_main().get("id", "") == "c08", "routes: no es el momento de viajar: %s" % Quests.current_main().get("id", ""))
	ok(Practices.on() == "", "routes: sale justo cuando hay que viajar")
	ok(tut.lessons.current.is_empty(), "routes: su lección sale justo cuando hay que viajar")
	ok(tut.can_guide(lesson("routes_first")), "routes: con «Guíame» no se puede")
	tut.guide_lesson(lesson("routes_first"))
	await seconds(2.0)
	ok(Practices.on() == "routes", "routes: la que pide el jugador se va sola")
	tut.toggle_guide()
	Game.quest_state.done.erase("c07")
	Events.quest_updated.emit()
	tut.practices._book().st.erase("routes")
	tut.practices._gap = 0.0
	ok(await until(func(): return Practices.on() == "routes", 20.0), "routes: pasado el viaje, no vuelve a salir: %s" % _why())
	# Con otra nave libre no hay que esperar a nadie: el Errante se queda para viajar
	Game.quest_state.done.append("c07")
	ok(sys("routes").check("trip"), "routes: no sabe que toca viajar")
	Game.upgrades["ship_semilla"] = true
	ok(not sys("routes").check("trip"), "routes: con otra nave libre también espera")
	sys("routes").open_panel()
	ok(w.hud.window.ship == "semilla", "routes: propone el Errante habiendo otra nave: %s" % w.hud.window.ship)
	w.hud.close_window()
	Game.upgrades.erase("ship_semilla")
	Game.quest_state.done.erase("c07")

# ------------------------------------------------------------------ dentro de la primera sala de luz
## Con la práctica acabada la sala es cosa del jugador, pero G ayuda: haciendo solo lo que dice la
## guía cada vez que uno se queda parado, se resuelve y se sale.
func _room() -> void:
	var rooms: Node = sys("light").rooms
	var room: Node3D = rooms.inside
	ok(room != null, "door: no está dentro de la sala")
	if room == null:
		return
	ok(tut.lessons.state("light_room") == "done", "door: dar luz a una lámpara no aprende su lección")
	tut.toggle_guide()
	_hands(true)
	var t := 0.0
	var steps := []
	while rooms.inside != null and t < 200.0:
		room._idle = 60.0      # sin esperar a la pista cada vez
		await get_tree().process_frame
		t += get_process_delta_time()
		var s: Dictionary = tut.step
		if tut.guide_visible() and not s.is_empty() and rooms.inside != null and (steps.is_empty() or steps[-1] != s.sig):
			steps.append(s.sig)
			print("[practicas]    %s [%s] %s" % [Bot._clock(t), s.sig, s.text])
	_hands(false)
	bot.indoors = false
	ok(rooms.is_solved(room.def.id if is_instance_valid(room) else rooms.doors[0].id), "door: siguiendo la guía no se resuelve la sala; pasos %s" % [steps.slice(-6)])
	ok(rooms.inside == null, "door: siguiendo la guía no se sale de la sala")
	if tut.guide_visible():
		tut.toggle_guide()

# ------------------------------------------------------------------ dentro de la grieta
func _stand(at: Vector3) -> void:
	w.player.global_position = Vector3(at.x, w.height_at(at.x, at.z), at.z)
	w.player.velocity = Vector3.ZERO
	await frames(3)

## Hace lo que ofrezca la tecla E mirando hacia el fondo de la grieta.
func _use_ahead() -> void:
	var p: Node3D = w.interior
	var o: Dictionary = sys("rifts").interaction(w.player.global_position, (p.world_pt(Vector2(0, 1), 0) - p.world_pt(Vector2.ZERO, 0)).normalized())
	ok(o.has("act") and not o.has("no"), "rift: no se puede hacer nada aquí: %s" % o.get("text", "nada"))
	if o.has("act"):
		o.act.call()
	await frames(3)

## La guía dice qué se puede tocar, pero resolver la sala es cosa del jugador (ya lo prueba
## sys_rifts.gd): aquí se da por resuelta y solo se paga el sello.
func _inside() -> void:
	var p: Node3D = w.interior
	await seconds(3.0)
	ok(tut.step.get("sig", "").begins_with("rift_pick"), "rift: al entrar la guía pide elegir puente: %s" % tut.step.get("sig", ""))
	ok(tut.lessons.current.is_empty() or tut.lessons.current.get("inside", false), "rift: dentro se habla de lo de fuera: %s" % tut.lessons.current.get("id", ""))
	var q: Node3D = p.rooms.filter(func(x): return x.get_meta("lane") == "short")[0]
	await _stand(q._world(Vector2(0, 1.4)))
	ok(await until(func(): return tut.lessons.current.get("id", "") == "rift_seal", 6.0), "rift: no sale la lección del sello")
	ok(tut.step.get("pos") != null and tut.step.text != "", "rift: la guía señala algo de la sala: %s" % tut.step.get("text", ""))
	print("[practicas]    dentro: %s" % tut.step.get("text", ""))
	await shot("rift_dentro")
	q._safe = INF
	for c in q.seal.orbs:
		q.seal.orbs[c] = true
	q.beams_in = 9
	q.song_done = true
	q.path_done = true
	await _stand(q._world(q.seal.at - Vector2(0, 1.8)))
	await _use_ahead()
	ok(q.solved, "rift: el sello no se abre")
	await seconds(1.0)
	ok(tut.step.get("sig", "").begins_with("rift_on"), "rift: con el sello abierto, a seguir: %s" % tut.step.get("sig", ""))
	await _stand(p.world_pt(p._stops[1].at - Vector2(0, 4.0), 0))
	await seconds(1.0)

func _leave() -> void:
	ok(await until(func(): return tut.lessons.current.get("id", "") == "rift_rest", 20.0), "rift: no sale la lección del Remanso: «%s», %s, %s" % [tut.lessons.current.get("id", ""), tut.lessons.state("rift_rest"), tut.lessons.check("sys:rifts:rest")])
	var p: Node3D = w.interior
	await _stand(p.world_pt(p._stops[p.stage].exit - Vector2(0, 1.9), 0))
	await _use_ahead()
	await seconds(1.0)
	ok(w.interior == null, "rift: no se puede salir")
	ok(tut.lessons.current.get("id", "") != "rift_rest" or not tut.lessons.card.visible or tut.lessons.card._busy, "rift: la tarjeta de dentro sigue fuera")

# ------------------------------------------------------------------ las reglas
## Como _fresh, pero sin que ninguna tarjeta se meta por medio.
func _quiet(list: Array) -> void:
	_fresh(list)
	for l in Lessons.all():
		tut.lessons._set_state(l.id, "done")

func _rules() -> void:
	_echoes()
	sys("song").state.erase("count")      # como si aún no hubiera cantado nunca
	sys("song").state.erase("sung")
	# «Solo consejos»: ninguna práctica, y la lección habla sola
	_quiet(["flask"])
	Game.guide_state.lessons.erase("flasks")
	tut.practices._gap = 999.0      # que no empiece mientras se prepara
	await _set_flask()
	tut.set_mode("tips")
	tut.practices._gap = 0.0
	ok(await until(func(): return tut.lessons.current.get("id", "") == "flasks", 60.0), "con «Solo consejos» no sale la lección")
	ok(Practices.on() == "", "con «Solo consejos» sale una práctica")
	tut.lessons.card.dismiss()
	tut.set_mode("full")
	ok(await until(func(): return Practices.on() == "flask", 8.0), "al volver a la guía completa, sale")
	# G: ahora no. No vuelve sola, pero la ayuda la ofrece
	tut.toggle_guide()
	ok(Practices.on() == "" and tut.practices.state("flask") == "off", "G no aparta la práctica")
	tut.practices._gap = 0.0
	await seconds(8.0)
	ok(Practices.on() == "", "una práctica apartada vuelve sola")
	ok(tut.can_guide(lesson("flasks")), "la ayuda no ofrece la que se apartó")
	tut.guide_lesson(lesson("flasks"))
	ok(Practices.on() == "flask", "«Guíame» no la empieza")
	# La pidió el jugador: sigue aunque quite la guía completa
	tut.set_mode("tips")
	await seconds(2.0)
	ok(Practices.on() == "flask", "la que pide el jugador se va con «Solo consejos»")
	tut.set_mode("full")
	# Siguiendo una meta propia no se le cambia de tema…
	_quiet(["flask", "song"])
	tut.pin("build", "warehouse")
	await seconds(8.0)
	ok(Practices.on() == "", "interrumpe una meta del jugador")
	# …salvo que sea cosa de un momento; al acabar, se sigue con la meta
	await _quiet_night(10)
	await move(home + Vector3(0, 0, 9))
	await _calm()
	ok(await until(func(): return Practices.on() == "song", 8.0), "la canción no se cuela, y solo se puede de noche: %s, %s, %s" % [_why(), sys("song").why_not(), sys("song").stone.visible])
	Clock.hour = 23.5
	Clock.day += 1
	await hour(9.0)
	ok(await until(func(): return Practices.on() == "", 6.0), "pasado su momento, no se retira")
	ok(tut.guide_visible() and tut.tracked().get("id", "") == "pin_warehouse", "no vuelve a la meta: %s" % tut.tracked().get("id", ""))
	tut.unpin()
	# Entre dos que salen solas, tiempo libre
	_quiet(["flask", "release"])
	await _set_release()
	Game.guide_state.did.erase("light_fill")
	sys("light").flasks()[0] = ""
	await _calm()
	ok(await until(func(): return Practices.on() == "flask", 8.0), "no sale la de los frascos: %s, %s" % [_why(), sys("light").at_hand])
	sys("light").flasks()[0] = "blue"
	tut.lessons.did("light_fill")
	await seconds(1.0)
	ok(Practices.on() == "" and tut.practices.state("flask") == "done", "no se da por aprendida")
	var t0 := float(Game.guide_state.t)
	ok(await until(func(): return Practices.on() == "release", Practices.GAP + 20.0), "la siguiente no llega")
	near(float(Game.guide_state.t) - t0, Practices.GAP, "tiempo libre entre dos", 6.0)
	# Lo que dura poco interrumpe a lo demás, y luego se retoma
	_quiet(["flask"])
	Clock.day = 14
	await hour(6.5)
	for i in sys("light").flasks().size():
		sys("light").flasks()[i] = ""
	await _calm()
	ok(await until(func(): return Practices.on() == "flask", 8.0), "no sale la de los frascos: %s" % _why())
	await seconds(0.3)
	sys("sky").state["event"] = {"day": 14, "id": "rift", "planet": w.planet_id}
	tut.practices._book().st.erase("rift")
	await hour(7.3)
	ok(await until(func(): return Practices.on() == "rift", 40.0), "la grieta no se cuela: %s, %s" % [_why(), sys("rifts").is_open()])
	await hour(10.5)
	ok(await until(func(): return Practices.on() == "flask", 40.0), "no se retoma la interrumpida: %s, %s" % [_why(), tut.practices._book()])
	# Tres veces y no insiste: la lección queda sola
	_quiet(["song"])
	for i in Practices.TRIES:
		await _quiet_night(20 + i)
		tut.practices._book().at.erase("song")
		ok(await until(func(): return Practices.on() == "song", 40.0), "la vez %d no sale: %s, %s" % [i + 1, _why(), sys("song").why_not()])
		await hour(12.0)
		await seconds(1.0)
	await _quiet_night(24)
	tut.practices._book().at.erase("song")
	await _calm()
	await seconds(4.0)
	ok(Practices.on() == "" and not tut.practices.leads("song"), "sigue insistiendo")
	# En los primeros pasos solo sale la que lo dice
	_quiet(["flask", "song", "crew", "release"])
	Game.guide_state.act1 = false
	await hour(9.0)
	await seconds(8.0)
	ok(Practices.on() == "", "sale una práctica en los primeros pasos: %s" % Practices.on())
	Game.guide_state.act1 = true

# ------------------------------------------------------------------ el turno de las lecciones
func _turns() -> void:
	_quiet([])
	await hour(12.0)
	var L: Node = tut.lessons
	await _calm()
	# Una que puede esperar y otra de lo que se está haciendo: primero, la segunda
	Game.guide_state.lessons.erase("eco_orders")
	Game.quest_state.done.append("f07")
	ok(L.check("sys:economy:orders") and L.check("free"), "hay encargos")
	L._quiet = 0.0
	await seconds(4.0)
	ok(L.current.is_empty(), "sale sin dejar respirar")
	Game.guide_state.lessons.erase("scan")
	var was: Array = lesson("scan").when
	lesson("scan")["when"] = ["free"]
	Game.guide_state.did.erase("scan")
	ok(await until(func(): return not L.current.is_empty(), 30.0) and L.current.id == "scan", "lo de ahora no pasa delante: %s" % _why())
	lesson("scan")["when"] = was
	L.did("scan")
	await until(func(): return L.current.is_empty(), 4.0)
	var t0 := float(Game.guide_state.t)
	ok(await until(func(): return L.current.get("id", "") == "eco_orders", 90.0), "la otra no llega: %s" % _why())
	ok(float(Game.guide_state.t) - t0 > L.CALM_FREE[3] - 4.0, "no deja respirar entre dos lecciones: %.0f s" % (float(Game.guide_state.t) - t0))
	L.card.dismiss()
	Game.quest_state.done.erase("f07")
