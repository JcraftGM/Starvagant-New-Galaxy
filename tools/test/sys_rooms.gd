extends "res://tools/test/sys_test.gd"
## Salas de luz. Primero demuestra que las doce tienen solución y que desde ningún estado se queda
## nadie atascado; después, en el planeta de --planet, un jugador automático abre las tres puertas con
## luz, entra, resuelve cada sala con las teclas de verdad y sale con su premio.

const Logic := preload("res://scripts/systems/light/logic.gd")
const SPEED := 5.0             # metros por segundo que se le suponen a RIKO al contar tiempos

var light: Node
var rooms: Node
var said: Array[String] = []

func run() -> void:
	Game.guide_state["act1"] = true
	Events.say.connect(func(_who, t): said.append(t))
	Events.toast.connect(func(t, _c): said.append(t))
	light = w.systems.get_system("light")
	rooms = light.rooms
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sala="):
			only = a.trim_prefix("--sala=")
	if "--acompanado" in OS.get_cmdline_user_args():      # con un robot al lado, la luz llega más lejos
		friend = "kobalt"
		Game.companions.append({"id": friend, "task": "rest", "mood": 70.0, "missions": 0, "perks": []})
		Events.companions_changed.emit()
		await frames(3)
		Game.set_duty(friend, "follow")
	if only == "":
		_proof()
		await _doors()
		await _shut()
	else:
		Game.apply_upgrade("lantern")
	for k in rooms.doors.size():
		if only in ["", rooms.doors[k].id]:
			await _open(k)
			await _play(k)
	if only == "":
		await _after()

# ------------------------------------------------------------------ las doce, con lápiz y papel
func _proof() -> void:
	var cfg := Data.system("light_rooms")
	ok(cfg.rooms.size() == 12, "son doce salas y hay %d" % cfg.rooms.size())
	for def in cfg.rooms:
		for reach in [Logic.REACH, Logic.REACH + float(cfg.ally_reach)]:
			var l: RefCounted = Logic.new(def, reach)
			var s: int = l.start()
			var at: int = l.areas(l.open(s))[l.entry]
			var r: Dictionary = l.solve(s, at, 3, true)
			ok(r.done and r.lost == 0, "sala %s con alcance %.1f: resuelta %s, %d estados sin salida de %d" % [def.id, reach, r.done, r.lost, r.states])
			if reach == Logic.REACH:
				print("[r] %s: %d pasos, %d estados" % [def.id, r.path.size(), r.states])

# ------------------------------------------------------------------ las puertas en el mundo
func _doors() -> void:
	ok(rooms.doors.size() == 3, "hay tres puertas y son %d" % rooms.doors.size())
	var home: Vector3 = w.colony.find_one("beacon").global_position
	var spots := [home]
	for d in rooms.doors:
		var far := []
		for q in spots:
			far.append(roundi(Vector2(d.pos.x - q.x, d.pos.z - q.z).length()))
		print("[r] puerta %s: a %d m de casa; pide %s" % [d.id, far[0], ", ".join(d.def.gate)])
		ok(far.min() >= 38, "la puerta %s está a %s m de lo demás" % [d.id, far])
		ok(not w.is_liquid_at(d.pos.x, d.pos.z), "la puerta %s está en el agua" % d.id)
		spots.append(d.pos)
		await move(d.node.to_global(Vector3(0, 0, 3.0)))
		ok(w.player.global_position.distance_to(d.node.to_global(Vector3(0, 0, 3.0))) < 2.0, "se llega al rellano de %s" % d.id)
		var crowd := []
		for key in w.chunks:
			for t in w.chunks[key].things:
				if t.alive and Kinds.collide_radius(t.k) > 0.0 and light.flat(t.p, d.node.to_global(Vector3(0, 0, 2.5))) < 3.2:
					crowd.append(t.k)
		ok(crowd.is_empty(), "delante de %s hay %s" % [d.id, crowd])

func _shut() -> void:
	var d: Dictionary = rooms.doors[0]
	await move(d.node.to_global(Vector3(0, 0, 2.2)))
	w.player.facing = -d.node.global_basis.z
	await frames(4)
	ok(w.player.target_act.get("no", "") == tr("lr_need_lantern"), "sin linterna, la puerta dice que hace falta: %s" % [w.player.target_act])
	light.here["seen"] = {}
	await seconds(0.7)
	ok(rooms.known().size() == 1 and rooms.known()[0].id == d.id, "la puerta que se ve queda en el mapa")
	Game.apply_upgrade("lantern")
	light.state.flasks = ["", "", ""]
	await seconds(1.2)
	ok(said.any(func(t): return t.begins_with(tr("say_room_first").split("{m}")[0])), "SOLA habla de la primera puerta")
	ok(w.player.target_act.get("no", "") == tr("lr_need").format({"x": rooms.lacks(d)}), "la puerta dice qué luz pide: %s" % [w.player.target_act])
	ok(light.check("door"), "la lección de las puertas puede salir")
	w.hud.press_action("map")
	await seconds(0.5)
	ok(w.hud.window != null, "se abre el mapa")
	w.hud.close_window()
	await frames(3)

func _key(action: String, limit: float = 4.0) -> void:
	press(action)
	await until(func(): return not w.player.acting.is_empty(), 0.5)
	await until(func(): return w.player.acting.is_empty(), limit)
	await frames(4)

func _open(k: int) -> void:
	var d: Dictionary = rooms.doors[k]
	await move(d.node.to_global(Vector3(0, 0, 2.2)))
	w.player.facing = -d.node.global_basis.z
	var gate: Array = d.def.gate
	light.state.flasks = ["", "", ""]
	if not Game.has_flag("light_rooms"):
		ok(w.hud.tutorial.guide._unlock("light_rooms").get("text", "") != "", "%s: sin luz, la guía dice cómo conseguirla" % d.id)
	for c: String in gate:
		ok(not d.open, "%s no se abre antes de tiempo" % d.id)
		light.state.flasks[0] = c
		light.state.sel = 0
		light._look = 0.0
		await frames(3)
		if not Game.has_flag("light_rooms"):
			ok(_guide(d.pos), "%s: con luz %s, la guía lleva a esta puerta" % [d.id, c])
		ok(light.goal.get("what", "") == "gem", "T ofrece encender la gema %s de %s: %s" % [c, d.id, light.goal.get("text", "")])
		await _key("light_use")
		ok(d.gems.has(c), "la gema %s de %s se enciende" % [c, d.id])
		ok(light.state.flasks[0] == "", "y gasta el frasco")
	ok(d.open, "%s se abre con %s" % [d.id, gate])
	if not Game.has_flag("light_rooms"):
		ok(_guide(d.pos), "%s: y dice que se entre" % d.id)
	await seconds(2.0)
	ok(w.player.target_act.get("text", "") == tr("lr_enter"), "E ofrece entrar en %s: %s" % [d.id, w.player.target_act])

## Lo que contesta la guía a «cómo consigo los dos frascos de más».
func _guide(at: Vector3) -> bool:
	var s: Dictionary = w.hud.tutorial.guide._unlock("light_rooms")
	return s.get("pos") == at and s.text != "" and not s.text.contains("{")

# ------------------------------------------------------------------ dentro
var room: Node3D
var walked := 0.0              # metros que se llevan andados en esta sala
var clock := 0.0
var talk := "--pasos" in OS.get_cmdline_user_args()      # cuenta cada paso que da
var only := ""                 # --sala=f2: solo esa sala
var friend := ""               # --acompanado: el robot que va con RIKO

func _play(k: int) -> void:
	var d: Dictionary = rooms.doors[k]
	light.state.flasks = ["blue", "", "pink"]
	var coins: int = Game.count("titanium_coin")
	var bag := {}
	for id in d.def.prize:
		bag[id] = Game.count(id)
	await _key("interact")
	room = rooms.inside
	ok(room != null and w.interior == room, "RIKO entra en %s" % d.id)
	if room == null:
		return
	ok(light.flasks() == ["", "", ""], "dentro los frascos empiezan vacíos: %s" % [light.flasks()])
	ok(light.check("room"), "la lección de las salas puede salir")
	await _looks(d)
	d = rooms.doors[k]             # por si se ha vuelto a montar el mundo
	walked = 0.0
	clock = 0.0
	var steps := 0
	while not _can_win() and steps < 120:
		steps += 1
		await until(func(): return room._fall <= 0.0, 3.0)
		var path: Array = room.logic.solve(room.now, room.cell_of(w.player.global_position), light.count()).path
		if path.is_empty():
			bad.append("%s: sin salida en el paso %d (%d)" % [d.id, steps, room.now])
			break
		if talk:
			print("[p] %s %s: en %s, %s" % [d.id, room.now, room.logic.xy(room.cell_of(w.player.global_position)), path[0]])
		await _step(path[0])
	ok(_can_win(), "%s: no se llega al pedestal en %d pasos" % [d.id, steps])
	if friend != "":
		ok(room.logic.reach > Logic.REACH, "%s: en compañía la luz llega más lejos" % d.id)
		await seconds(2.5)
		var n: Node3D = w.companion_node(friend)
		var a: PackedInt32Array = room.logic.areas(room.opened)
		var i: int = room.cell_of(n.global_position)
		ok(i >= 0 and a[i] == a[room.cell_of(w.player.global_position)], "%s: el robot está con RIKO y no en %s" % [d.id, room.plane(n.global_position)])
	await _to_goal()
	_face(room.to_global(room.spot(room.logic.goal)))
	await frames(4)
	ok(w.player.target_act.get("text", "") == tr("lr_prize"), "%s: E ofrece el cristal: %s" % [d.id, w.player.target_act])
	await _key("interact")
	await frames(4)
	ok(room.solved and rooms.is_solved(d.id), "%s queda resuelta" % d.id)
	print("[r] %s: %d cambios, %.0f m andados, %.0f s, %d caídas" % [d.id, room.moves, walked, clock, room.falls])
	ok(Game.count("titanium_coin") - coins == int(d.def.coins), "%s da %d monedas y son %d" % [d.id, d.def.coins, Game.count("titanium_coin") - coins])
	for id in d.def.prize:
		ok(Game.count(id) - bag[id] == int(d.def.prize[id]), "%s da %d de %s" % [d.id, d.def.prize[id], id])
	ok(w.player.target_act.get("text", "") == tr("lr_up"), "%s: el pedestal lleva arriba: %s" % [d.id, w.player.target_act])
	await _key("interact")
	await frames(4)
	ok(rooms.inside == null and w.interior == null, "RIKO sale de %s" % d.id)
	ok(light.flasks() == ["blue", "", "pink"], "y recupera sus frascos: %s" % [light.flasks()])
	ok(light.flat(w.player.global_position, d.pos) < 6.0, "delante de la puerta")

## Hasta el pedestal. Un reloj que da un paso por el camino hace volver a empezar.
func _to_goal() -> void:
	var near_it := range(room.logic.map.size()).filter(func(i): return room.logic.beside(i, room.logic.goal))
	for k in 12:
		if room.cell_of(w.player.global_position) in near_it or not _can_win():
			return
		await _walk_to(near_it)

func _can_win() -> bool:
	var a: PackedInt32Array = room.logic.areas(room.opened)
	var me: int = room.cell_of(w.player.global_position)
	return me >= 0 and room.logic.walkable(me, room.opened) and room.logic.wins(a, a[me])

func _face(at: Vector3) -> void:
	var d: Vector3 = at - w.player.global_position
	d.y = 0.0
	w.player.facing = d.normalized()

## Hace un paso de la solución con las teclas. Un reloj que anda solo puede cambiar la sala a mitad
## de camino: entonces se vuelve a pensar.
func _step(s: Dictionary) -> void:
	var was: int = room.now
	if not await _walk_to(room.logic.firm(s.cells)) or room.now != was:
		return
	if s.do == "wait":
		await until(func(): clock += get_process_delta_time(); return room.now != was, 12.0)
		ok(room.now != was, "el reloj no anda")
		return
	_face(room.to_global(room.spot(room.logic.mirrors[s.what].at if s.do == "turn" else room.logic.lamps[s.what].at)))
	light._look = 0.0
	match s.do:
		"take":
			await frames(4)
			if talk and light.at_hand.get("lamp", -1) != s.what:
				print("[p] ojo: en %s mirando %s; alcanza %s" % [room.plane(w.player.global_position), w.player.facing, room._reached(w.player.global_position)])
			ok(light.at_hand.get("lamp", -1) == s.what, "%s: Z apunta a la lámpara %s y no a %s %s" % [room.def.id, s.what, light.at_hand.get("lamp", -1), light.at_hand.get("no", "")])
			await _key("light_store")
		"put":
			var k: int = light.flasks().find(s.light)
			ok(k >= 0, "%s: falta luz %s en los frascos %s" % [room.def.id, s.light, light.flasks()])
			await press("flask_%d" % (k + 1))
			light._look = 0.0
			await frames(4)
			if talk and light.goal.get("lamp", -1) != s.what:
				print("[p] ojo: en %s mirando %s; alcanza %s; %s" % [room.plane(w.player.global_position), w.player.facing, room._reached(w.player.global_position, Logic.LIGHTS.find(s.light)), room.logic.lamps.map(func(q): return "%s%s" % [q.id, room.logic.xy(q.at)])])
			ok(light.goal.get("lamp", -1) == s.what, "%s: T apunta a la lámpara %s y no a %s" % [room.def.id, s.what, light.goal])
			ok(light.goal.get("text", "") != tr("lr_do_keep"), "%s: T dice qué hará la luz %s en la lámpara %s" % [room.def.id, s.light, s.what])
			await _key("light_use")
		"turn":
			await frames(4)
			ok(w.player.target_act.get("text", "") == tr("lr_turn"), "%s: E ofrece girar el espejo: %s" % [room.def.id, w.player.target_act])
			await _key("interact")
	if room.logic.clock.has("every"):
		return
	ok(room.now != was, "%s: %s no cambia nada" % [room.def.id, s])

## Anda por casillas que se pisan hasta la primera de `cells`. false si por el camino cambió la sala.
func _walk_to(cells: Array) -> bool:
	var was: int = room.now
	var path: Array = room.logic.route(room.cell_of(w.player.global_position), cells, room.opened)
	if path.is_empty():
		bad.append("%s: no hay camino" % room.def.id)
		return false
	if room.logic.clock.has("every") and path.any(func(i): return room.logic.group_at(i) >= 0 and room.logic.groups[room.logic.group_at(i)].kind == "clock"):
		if float(room.logic.clock.every) - room._tick < path.size() * room.CELL / SPEED:      # no da tiempo: que pase otra vuelta
			await until(func(): clock += get_process_delta_time(); return room.now != was, 12.0)
			return false
	for i: int in path:
		var to: Vector3 = room.to_global(room.spot(i))
		var t := 0.0
		while light.flat(w.player.global_position, to) > 0.32:
			var me: Vector3 = w.player.global_position
			var d := Vector3(to.x - me.x, 0, to.z - me.z).normalized()
			var cam: Node = w.camera_rig
			_stick(d.dot(cam.right_flat()), -d.dot(cam.forward_flat()))
			await get_tree().process_frame
			var here: int = room.cell_of(w.player.global_position)
			if not room.logic.walkable(here, room.opened) and room._fall <= 0.0:
				bad.append("%s: RIKO se sale en la casilla %s" % [room.def.id, room.logic.xy(here) if here >= 0 else "fuera"])
			walked += me.distance_to(w.player.global_position)
			t += get_process_delta_time()
			clock += get_process_delta_time()
			if room.now != was:
				_stick(0, 0)
				await until(func(): return room._fall <= 0.0, 3.0)
				return false
			if t > 3.0:
				bad.append("%s: RIKO se atasca yendo a %s desde %s" % [room.def.id, room.logic.xy(i), room.plane(me)])
				_stick(0, 0)
				return false
	_stick(0, 0)
	await until(func(): return w.player.velocity.length() < 0.25, 1.0)      # hasta que se para no deja de girarse
	return true

func _stick(x: float, y: float) -> void:
	for k in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(k)
	if absf(x) > 0.01:
		Input.action_press("move_right" if x > 0.0 else "move_left", absf(x))
	if absf(y) > 0.01:
		Input.action_press("move_down" if y > 0.0 else "move_up", absf(y))

## Lo que no se ve al jugar bien: ayudas, caídas, salir a medias, guardar dentro.
func _looks(d: Dictionary) -> void:
	ok(not room.guide_step(w.hud.tutorial.guide).is_empty(), "%s: la guía dice adónde ir" % d.id)
	if d.n > 1:
		return
	# un frasco vacío no sirve de nada
	said.clear()
	await press("light_use")
	ok(tr("lr_empty") in said, "sin luz en los frascos lo dice: %s" % [said])
	# salir a medias y volver a entrar
	ok(w.player.target_act.get("text", "") == tr("lr_exit"), "por el arco se sale: %s" % [w.player.target_act])
	await _key("interact")
	ok(rooms.inside == null and light.flasks() == ["blue", "", "pink"], "salir a medias devuelve los frascos: %s" % [light.flasks()])
	await frames(4)
	await _key("interact")
	room = rooms.inside
	ok(room != null, "y se puede volver a entrar")
	# la guía, al rato, da el paso siguiente
	room._idle = 60.0
	await until(func(): return not room.next_move().is_empty(), 5.0)
	var a: Dictionary = room.next_move()
	var path: Array = room.logic.solve(room.now, room.cell_of(w.player.global_position), light.count()).path
	ok(not a.is_empty() and a.do == path[0].do and a.what == path[0].what, "la ayuda dice %s y la solución empieza por %s" % [a, path[0]])
	# guardar dentro
	Game.save_game()
	ok(Game.load_game(0), "se lee la partida guardada dentro")
	get_parent().start_world()
	await _world()
	light = w.systems.get_system("light")
	rooms = light.rooms
	ok(rooms.inside == null and light.flasks() == ["blue", "", "pink"], "guardar dentro no pierde los frascos: %s" % [light.flasks()])
	ok(light.flat(w.player.global_position, rooms.doors[0].pos) < 6.0, "y se vuelve delante de la puerta")
	ok(rooms.doors[0].open, "que sigue abierta")
	await move(rooms.doors[0].node.to_global(Vector3(0, 0, 2.2)))
	w.player.facing = -rooms.doors[0].node.global_basis.z
	await frames(4)
	await _key("interact")
	room = rooms.inside
	ok(room != null, "y se entra otra vez")

# ------------------------------------------------------------------ después
func _after() -> void:
	ok(said.any(func(t): return tr("say_rooms_" + w.planet_id) == t), "SOLA cuenta para qué servían")
	ok(Game.has_flag("light_rooms"), "se aprende a hacer más frascos")
	Game.apply_upgrade("flasks")
	await frames(3)
	ok(light.flasks().size() == 5, "con la mejora son cinco frascos: %d" % light.flasks().size())
	var d: Dictionary = rooms.doors[0]
	ok(light.lights(d.pos + Vector3(5, 0, 5)), "una puerta resuelta aleja a las chispas")
	Game.battery = 10.0
	await move(d.node.to_global(Vector3(0, 0, 2.2)))
	await hour(1.0 if w.planet_id != "umbra" else 19.0)
	var had: float = Game.battery
	await seconds(3.0)
	ok(Game.battery > had + 6.0, "y recarga: de %.1f a %.1f" % [had, Game.battery])
	# repetir una sala resuelta no da nada más
	w.player.facing = -d.node.global_basis.z
	await frames(4)
	var coins: int = Game.count("titanium_coin")
	await _key("interact")
	room = rooms.inside
	ok(room != null and not room._prize.visible, "se puede volver, sin premio en el pedestal")
	if room != null:
		await _key("interact")
	ok(rooms.inside == null and Game.count("titanium_coin") == coins, "y salir sin nada nuevo")
