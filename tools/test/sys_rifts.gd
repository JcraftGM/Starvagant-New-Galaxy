extends "res://tools/test/sys_test.gd"
## Grietas de la Convergencia: baja una grieta entera por el camino largo y otra por el corto,
## con sus puzles resueltos de verdad, y comprueba los precios, la caída, los Pactos y lo que
## queda al guardar dentro. También que ninguna sala pueda dejar encerrado a nadie.

var r: GameSystem
var c: Dictionary
var heard: Array[String] = []

func run() -> void:
	if Game.planet_id == "umbra":      # las cuentas de abajo son al precio normal; UMBRA va al final
		await travel("fronda")
	r = w.systems.get_system("rifts")
	c = r.cfg
	Events.tutorial_event.connect(func(k): heard.append(k))
	Game.guide_state["act1"] = false
	await _sites()
	await _opening()
	_rooms()
	await _long()
	await _short()
	await _falls()
	await _pacts()
	await _saving()
	await travel("umbra")
	r = w.systems.get_system("rifts")
	await _umbra()

# ------------------------------------------------------------------ fuera
func _sites() -> void:
	var mine: Array = r._mine()
	ok(mine.size() >= 8, "hay cicatrices por el planeta (%d)" % mine.size())
	var far := 0
	var tried := 0
	var g := RandomNumberGenerator.new()
	g.seed = 5
	while tried < 400:
		var p: Vector2 = w.gen.landing + Vector2.from_angle(g.randf() * TAU) * 500.0 * sqrt(g.randf())
		if absf(p.x) > w.gen.half - 90.0 or absf(p.y) > w.gen.half - 90.0 or w.gen.is_liquid(p.x, p.y):
			continue
		tried += 1
		if not mine.any(func(e): return e.pos.distance_to(p) < float(c.open.near)):
			far += 1
	ok(far <= 20, "casi siempre hay una a menos de %d m (falla %d de 400)" % [int(c.open.near), far])
	ok(mine.all(func(e): return not w.gen.is_liquid(e.pos.x, e.pos.y)), "ninguna cae en el agua")
	var p0: Vector2 = mine[0].pos
	await reload()
	r = w.systems.get_system("rifts")
	ok(r._mine()[0].pos.is_equal_approx(p0), "las cicatrices no se mueven al cargar")

func _opening() -> void:
	await hour(7.2)
	await seconds(0.5)
	ok(not r.is_open(), "antes de acabar los primeros pasos no se abre ninguna")
	ok(r.convergence_events().is_empty(), "ni se ofrece")
	Game.guide_state["act1"] = true
	await hour(6.0)
	ok(r.convergence_events().size() == 1 and r.convergence_events()[0].id == "rift", "se ofrece como acontecimiento")
	await _todays_is_rift()
	await hour(7.2)
	await until(func(): return r.is_open(), 2.0)
	ok(r.is_open(), "se abre con los dos soles")
	ok(r._dist() < 250, "a menos de 250 m (%d)" % r._dist())
	ok("rift:open" in heard, "avisa a las lecciones")
	var at: Vector2 = r.spot
	r.begin()
	ok(r.spot == at, "abrirla dos veces no la mueve")
	var whole := Clock.to_seconds(3.0)                     # la Convergencia dura 3 h; en segundos, según el planeta
	ok(r.left() > whole * 0.83 and r.left() <= whole, "queda abierta lo que dura la Convergencia (%.0f s)" % r.left())
	await move(r.ground(at + Vector2(2.0, 0)))
	await seconds(0.3)
	ok(w.player.target_act.get("text", "") == tr("rift_enter"), "la tecla E ofrece entrar")
	w.hud.open_window(preload("res://scripts/ui/map_panel.gd").new())
	await frames(4)
	w.hud.close_window()
	await hour(10.2)
	await seconds(1.5)
	ok(not r.is_open(), "se cierra al separarse los soles")

## «El cielo manda» sortea qué pasa en cada Convergencia; aquí tiene que tocar la grieta.
func _todays_is_rift() -> void:
	var sky: Node = w.systems.get_system("sky")
	if sky == null:
		return
	Clock.day = maxi(Clock.day, int(sky.cfg.events.first_day))
	await seconds(0.3)
	sky.state["event"] = {"day": Clock.day, "id": "rift", "planet": w.planet_id}

# ------------------------------------------------------------------ dentro
## Abre una grieta nueva y entra con esta batería.
func _go(battery: float, day: int) -> Node3D:
	await hour(6.0)
	Clock.day = day
	r.here.erase("day")
	await _todays_is_rift()
	await hour(7.3)
	await until(func(): return r.is_open(), 3.0)
	Game.battery_max = maxf(battery, 100.0)
	Game.battery = battery
	await move(r.ground(r.spot))
	r.enter()
	await frames(3)
	ok(w.interior == r.inside and r.inside != null, "RIKO está dentro")
	return r.inside

func _at(q: Node3D, p: Vector2) -> Vector3:
	return q._world(p)

func _stand(at: Vector3) -> void:
	w.player.global_position = Vector3(at.x, w.height_at(at.x, at.z), at.z)
	w.player.velocity = Vector3.ZERO
	await frames(2)

## Se acerca a un punto de la sala y pulsa E: hace lo que ofrezca con ese texto.
func _use(q: Node3D, p: Vector2, text: String) -> bool:
	for a in 12:
		var from := p + Vector2.from_angle(a * TAU / 12.0 - PI * 0.5) * 1.35
		var at := _at(q, from)
		if w.resolve_collision(at, 0.45).distance_to(at) > 0.4:
			continue
		await _stand(at)
		var to: Vector3 = _at(q, p) - w.player.global_position
		to.y = 0
		var o: Dictionary = r.interaction(w.player.global_position, to.normalized())
		if o.get("text", "") == text and not o.has("no"):
			o.act.call()
			await frames(2)
			return true
	ok(false, "%s: no se puede «%s» en %s" % [q.def.id, text, p])
	return false

## Camina en línea recta con los choques de verdad. true si llega.
func _walk(a: Vector3, b: Vector3) -> bool:
	var p := a
	for i in 200:
		var d := b - p
		d.y = 0
		if d.length() < 0.5:
			return true
		p = w.resolve_collision(p + d.normalized() * 0.3, 0.45)
	return false

# ------------------------------------------------------------------ resolver una sala
## Estado de una sala de luces y puentes: [isla, fase, luz en la mano, luces en pedestales, luces en el sello]
func _isle(d: Dictionary, a: Array) -> int:
	for i in d.floor.size():
		var f: Array = d.floor[i]
		if a[0] >= f[0] - 0.9 and a[0] <= f[2] + 0.9 and a[1] >= f[1] - 0.9 and a[1] <= f[3] + 0.9:
			return i
	return -1

func _moves(d: Dictionary, s: Array) -> Array:
	var out := []
	# Suelos que se tocan, o unidos por las losas
	for i in d.floor.size():
		var f: Array = d.floor[i]
		var g: Array = d.floor[s[0]]
		var touch: bool = f[0] < g[2] and g[0] < f[2] and f[1] < g[3] and g[1] < f[3]
		if i != s[0] and (touch or d.has("tiles")):
			out.append([["step", i], [i, s[1], s[2], s[3], s[4]]])
	for b in d.get("bridges", []):
		var i := _isle(d, b.a)
		var j := _isle(d, b.b)
		var when: String = b.get("when", "")
		var on: bool = when == "" or when == s[1]
		if when.begins_with("s:"):
			for k in d.stands.size():
				if d.stands[k].get("id", "") == when.substr(2) and s[3][k] != "":
					on = true
		if on and s[0] in [i, j]:
			out.append([["go", j if s[0] == i else i, b], [j if s[0] == i else i, s[1], s[2], s[3], s[4]]])
	for k in d.get("dials", []).size():
		if _isle(d, d.dials[k]) == s[0]:
			out.append([["dial", k], [s[0], "pink" if s[1] == "blue" else "blue", s[2], s[3], s[4]]])
	for k in d.get("stands", []).size():
		var st: Dictionary = d.stands[k]
		if _isle(d, st.at) != s[0]:
			continue
		var o: Array = s[3].duplicate()
		if o[k] != "" and s[2] == "":
			var had: String = o[k]
			o[k] = ""
			out.append([["take", k, had], [s[0], s[1], had, o, s[4]]])
		elif o[k] == "" and s[2] != "" and st.get("takes", "") in ["", s[2]]:
			o[k] = s[2]
			out.append([["put", k, s[2]], [s[0], s[1], "", o, s[4]]])
	var top := 0.0
	for f in d.floor:
		top = maxf(top, f[3])
	if s[2] != "" and s[2] in d.seal.get("orbs", []) and _isle(d, [0, top - 1.0]) == s[0]:
		var fed: Array = s[4].duplicate()
		fed.append(s[2])
		fed.sort()
		out.append([["feed", s[2]], [s[0], s[1], "", s[3], fed]])
	if s[2] == "" and s[4].size() < d.seal.get("orbs", []).size() and _isle(d, [0, top - 1.0]) == s[0]:
		for col in s[4]:      # el sello devuelve la luz que hace falta en un pedestal
			if d.stands.any(func(t): return t.get("takes", "") == col):
				var fed: Array = s[4].duplicate()
				fed.erase(col)
				out.append([["unfeed", col], [s[0], s[1], col, s[3], fed]])
	return out

## Camino más corto hasta tener el sello listo, y si desde cualquier sitio se puede llegar.
func _solve(d: Dictionary) -> Array:
	var start := [_isle(d, [0, 1]), "blue", "", d.get("stands", []).map(func(s): return s.get("orb", "")), []]
	var top := 0.0
	for f in d.floor:
		top = maxf(top, f[3])
	var goal := func(s: Array) -> bool: return s[4].size() == d.seal.get("orbs", []).size() and s[0] == _isle(d, [0, top - 1.0])
	var seen := {str(start): [[], start]}
	var todo := [start]
	var back := {}      # estado -> estados desde los que se llega
	var wins := []
	var best := []
	while not todo.is_empty():
		var s: Array = todo.pop_front()
		if goal.call(s):
			if wins.is_empty():
				best = seen[str(s)][0]
			wins.append(str(s))
		for m in _moves(d, s):
			back.get_or_add(str(m[1]), []).append(str(s))
			if not seen.has(str(m[1])):
				seen[str(m[1])] = [seen[str(s)][0] + [m[0]], m[1]]
				todo.append(m[1])
	var good := {}
	var q := wins.duplicate()
	while not q.is_empty():
		var s: String = q.pop_back()
		if good.has(s):
			continue
		good[s] = true
		q.append_array(back.get(s, []))
	return [best, seen.size() - good.size(), not wins.is_empty()]

## Todas las salas del JSON se pueden resolver y ninguna deja encerrado a nadie.
func _rooms() -> void:
	var all: Dictionary = Data.system("rift_rooms")
	var ids := {}
	for list in all:
		for d in all[list]:
			ok(not ids.has(d.id), "sala repetida: " + d.id)
			ids[d.id] = true
			var s := _solve(d)
			ok(s[2], "%s no tiene solución" % d.id)
			ok(s[1] == 0, "%s puede dejar encerrado (%d situaciones)" % [d.id, s[1]])
			ok(_isle(d, [0, 1]) >= 0, "%s no empieza en el suelo" % d.id)

func _play(q: Node3D) -> void:
	var d: Dictionary = q.def
	q._safe = INF      # nada le ve: se mide el precio limpio
	if d.has("prisms"):
		ok(q.beams_in < int(d.seal.beams), "%s no viene ya resuelta" % d.id)
		var keep: Array = q.prisms.map(func(m): return m.d)
		var found := []
		for n in int(pow(4, keep.size())):
			for i in keep.size():
				q.prisms[i].d = (n >> (i * 2)) & 3
			q._trace(false)
			if q.beams_in >= int(d.seal.beams):
				found = q.prisms.map(func(m): return m.d)
				break
		for i in keep.size():
			q.prisms[i].d = keep[i]
		q._trace()
		ok(not found.is_empty(), "%s tiene solución con los espejos" % d.id)
		for i in found.size():
			while q.prisms[i].d != found[i]:
				if not await _use(q, q.prisms[i].at, tr("rift_prism")):
					return
	if d.has("tiles"):
		var bad := Vector2i(-1, -1)
		for t in q.tiles:
			if not q.path.has(t) and t.y == 0:
				bad = t
		await _stand(_at(q, q._tile_at(bad)))
		await frames(3)
		ok(q.path_done == false and r.inside.to_plane(w.player.global_position).y < q._origin().y + 4.0, "una losa mala te devuelve al principio")
		for t in q.path:
			await _stand(_at(q, q._tile_at(t)))
		await _stand(_at(q, Vector2(0, q.length - 3.4)))
		await frames(3)
		ok(q.path_done, "%s se cruza por el camino bueno" % d.id)
	if d.has("pillars"):
		for i in q.melody.duplicate():
			if not await _use(q, q.pillars[i].at, tr("rift_pillar")):
				return
		ok(q.song_done, "%s se abre con su canción" % d.id)
	for m in _solve(d)[0]:
		match m[0]:
			"go":
				var a: Vector2 = q.plane(m[2].a)
				var b: Vector2 = q.plane(m[2].b)
				if _isle(d, m[2].a) == m[1]:
					var t := a
					a = b
					b = t
				ok(_walk(_at(q, a), _at(q, b)), "%s: el puente hacia %s se cruza andando" % [d.id, m[2].b])
				await _stand(_at(q, b))
			"dial": await _use(q, q.dials[m[1]].at, tr("rift_dial"))
			"take": await _use(q, q.stands[m[1]].at, tr("rift_take").format({"c": tr("rift_orb_" + m[2])}))
			"put": await _use(q, q.stands[m[1]].at, tr("rift_put").format({"c": tr("rift_orb_" + m[2])}))
			"feed":
				await _stand(_at(q, q.seal.at - Vector2(0, 1.8)))
				var o: Dictionary = r.interaction(w.player.global_position, _ahead())
				ok(o.get("text", "") == tr("rift_put").format({"c": tr("rift_orb_" + m[1])}), "%s: el sello acepta su luz" % d.id)
				o.act.call()
				await frames(2)
	ok(q.ready_to_open(), "%s queda lista para abrir" % d.id)

func _ahead() -> Vector3:
	return (r.inside.world_pt(Vector2(0, 1), 0) - r.inside.world_pt(Vector2.ZERO, 0)).normalized()

func _pay_seal(q: Node3D) -> void:
	await _stand(_at(q, q.seal.at - Vector2(0, 1.8)))
	var o: Dictionary = r.interaction(w.player.global_position, _ahead())
	ok(o.get("text", "") == tr("rift_seal") and o.get("hold", 0.0) > 0.0, "%s: el sello se puede pagar" % q.def.id)
	if o.has("act") and not o.has("no"):
		o.act.call()
	await frames(2)

## Entra en la sala `q` desde la parada: comprueba el puente y pisa la entrada.
func _step_in(q: Node3D) -> void:
	var l: Dictionary = q.get_meta("in")
	ok(l.on, "el puente de %s está encendido" % q.def.id)
	ok(_walk(r.inside.world_pt(l.a, 0), r.inside.world_pt(l.b, 0)), "se llega andando a %s" % q.def.id)
	await _stand(_at(q, Vector2(0, 1.4)))
	await frames(3)
	ok(q.entered, "%s empieza al pisarla" % q.def.id)
	ok(not l.on, "y el puente de detrás se apaga")

func _next_stop(p: Node3D, q: Node3D, i: int) -> void:
	var l: Dictionary = q.get_meta("out")
	ok(l.on, "el sello abre el puente de salida")
	ok(_walk(_at(q, q.seal.at + Vector2(0, 0.5)), p.world_pt(p._stops[i].at - Vector2(0, 6.0), 0)), "se baja andando a la parada %d" % i)
	await _stand(p.world_pt(p._stops[i].at - Vector2(0, 4.0), 0))
	await frames(4)
	ok(p.stage == i and p.at_stop, "llega a la parada %d" % i)

func _lane(p: Node3D, which: String) -> Array:
	return p.rooms.filter(func(q): return q.get_meta("lane") == which)

func _descend(p: Node3D, which: String, from: int, to: int) -> void:
	for i in range(from, to):
		var list := _lane(p, which if i < 3 else "long")
		ok(list.size() == (2 if which == "long" and i < 3 else 1), "el tramo %d tiene sus salas" % (i + 1))
		var was := Game.battery
		var cost := 0.0
		for q in list:
			await _step_in(q)
			ok(p.lane == which or i == 3, "el camino queda elegido")
			await _play(q)
			cost += q.cost
			await _pay_seal(q)
			ok(q.solved, "%s se abre" % q.def.id)
			if q != list[-1]:
				ok(_walk(_at(q, q.seal.at + Vector2(0, 0.5)), p.world_pt(q.get_meta("out").b, 0)), "se pasa andando a la segunda sala")
		near(was - Game.battery, cost, "el tramo %d cuesta lo que dice" % (i + 1), 0.05)
		await _next_stop(p, list[-1], i + 1)

func _exit(p: Node3D) -> void:
	var s: Dictionary = p._stops[p.stage]
	await _stand(p.world_pt(s.exit - Vector2(0, 1.9), 0))
	var o: Dictionary = r.interaction(w.player.global_position, _ahead())
	ok(o.get("text", "") == tr("rift_exit"), "se puede salir de la parada %d" % p.stage)
	if o.has("act"):
		o.act.call()
	await frames(3)

func _expect(rooms: int, times: float = 1.0) -> Dictionary:
	var sum := 0.0
	for k in rooms:
		sum += float(c["values"][k])
	var out := {}
	for id in c.loot[Game.planet_id]:
		out[id] = roundi(float(c.loot[Game.planet_id][id]) * sum * times)
	return out

func _got(before: Dictionary, want: Dictionary, what: String) -> void:
	for id in want:
		ok(Game.count(id) - int(before.get(id, 0)) == want[id], "%s: %s son %d y no %d" % [what, id, want[id], Game.count(id) - int(before.get(id, 0))])

func _long() -> void:
	var p := await _go(200.0, 10)
	var before := Game.inventory.duplicate()
	var outside: Vector3 = w._outside
	ok("rift:enter" in heard, "avisa de que ha entrado")
	press("map")
	await frames(3)
	ok(w.hud.window == null, "dentro no se abre el mapa")
	press("build")
	await frames(3)
	ok(w.hud.window == null, "ni la construcción")
	var b := Game.battery
	await seconds(1.0)
	near(Game.battery, b, "dentro no se recarga")
	await _descend(p, "long", 0, 4)
	near(Game.battery, 200.0 - 28.0 - 40.0 - 60.0 - 40.0, "bajar entera por el largo cuesta 168", 0.1)
	ok(p.stage == 4 and p.opened == 7, "llega al fondo con las siete salas")
	await _stand(p.world_pt(p._stops[4].at + Vector2(0, 1.4), 0))
	var o: Dictionary = r.interaction(w.player.global_position, _ahead())
	ok(o.get("text", "") == tr("rift_memory"), "al fondo se puede escuchar")
	o.act.call()
	await seconds(0.5)
	ok(int(r.state.memories) == 1 and "rift:bottom" in heard, "queda oído el primer recuerdo")
	await _exit(p)
	ok(w.interior == null and w.player.global_position.distance_to(outside) < 1.5, "vuelve a donde entró")
	_got(before, _expect(7), "botín entero")
	ok(not r.is_open(), "la grieta se cierra detrás")
	r.begin()
	ok(not r.is_open(), "y no hay otra hasta mañana")
	ok(Game.last_fact("rift").get("bottom", false), "queda apuntado para los robots")

func _short() -> void:
	var p := await _go(200.0, 11)
	var before := Game.inventory.duplicate()
	await _descend(p, "short", 0, 4)
	near(Game.battery, 200.0 - 14.0 - 20.0 - 30.0 - 40.0, "limpio, el corto cuesta la mitad", 0.1)
	await _exit(p)
	_got(before, _expect(7), "el corto da lo mismo que el largo")

func _falls() -> void:
	var p := await _go(100.0, 12)
	var before := Game.inventory.duplicate()
	await _descend(p, "short", 0, 1)
	var q: Node3D = _lane(p, "short")[0]
	await _step_in(q)
	# Golpes: el mismo precio que el sello, y tres como mucho
	var b := Game.battery
	for i in 5:
		q._safe = 0.0
		q.hurt(w.player.global_position)
	near(b - Game.battery, 60.0, "tres golpes cuestan 60 y ahí se quedan")
	await _play(q)
	Game.battery = 15.0
	await _pay_seal(q)
	ok(r.inside == null and "rift:fall" in heard, "sin batería, la grieta le echa")
	var half := {}
	for id in _expect(2):
		half[id] = floori(_expect(2)[id] * float(c.fall.keep))
	_got(before, half, "cae con la mitad")
	ok(Game.battery >= float(c.fall.battery), "y con batería para volver")
	# Asomarse y volver no gasta la grieta del día
	p = await _go(80.0, 13)
	await _exit(p)
	ok(r.is_open(), "si vuelve sin tocar nada, la grieta sigue ahí")
	r._close()

func _pacts() -> void:
	for pid in ["silence", "lead", "watch", "hunger", "clock", "bare"]:
		ok(tr("pact_" + pid) != "pact_" + pid and tr("pact_%s_desc" % pid) != "pact_%s_desc" % pid, "el Pacto %s tiene textos" % pid)
	var p := await _go(250.0, 14)
	var before := Game.inventory.duplicate()
	await _descend(p, "short", 0, 2)
	p.offered = ["watch", "hunger"]
	p._altars[0].id = "watch"
	p._altars[1].id = "hunger"
	await _stand(p.world_pt(p._altars[1].at + Vector2(-1.9, 0), 0))
	var o: Dictionary = r.interaction(w.player.global_position, (p.world_pt(p._altars[1].at, 0) - w.player.global_position).normalized())
	ok(o.get("text", "") == tr("rift_pact").format({"x": tr("pact_hunger")}), "el altar ofrece su Pacto")
	o.act.call()
	await frames(4)
	ok(p.pact == "hunger" and "rift:pact:hunger" in heard, "queda aceptado")
	near(_lane(p, "short")[0].cost, 36.0, "los sellos piden un 20 % más")
	await _descend(p, "short", 2, 3)
	await _exit(p)
	var want := {}
	for id in c.loot[Game.planet_id]:
		want[id] = roundi(float(c.loot[Game.planet_id][id]) * (5.6 + 5.4 * 1.3))
	_got(before, want, "lo de después del Pacto vale un 30 % más")
	# Los demás Pactos
	p = await _go(100.0, 15)
	p.pact = "silence"
	b_pulse(p)
	p.pact = "bare"
	near(p.keep_share(), 0.0, "sin red se pierde todo")
	p.pact = "watch"
	for q in p.rooms.duplicate():
		p.rooms.erase(q)
		q.queue_free()
	for l in p._links:
		l.node.queue_free()
	p._links.clear()
	p._stops[-1].node.queue_free()
	p._stops.pop_back()
	p._build_leg(0)
	ok(_lane(p, "long").all(func(q): return q.guards.size() == 1 and q.max_hits == 1), "con «Ojos abiertos» hay un vigía en las salas tranquilas")
	p.pact = "clock"
	await _step_in(_lane(p, "long")[0])
	var b := Game.battery
	await seconds(2.0)
	near(b - Game.battery, 2.0 * float(c.pacts.clock_drain), "contra el reloj, la batería se escapa", 0.1)
	p.leave()
	await frames(3)

func b_pulse(p: Node3D) -> void:
	var b := Game.battery
	w.player._pulse_cd = 0.0
	w.player.pulse()
	near(Game.battery, b, "con el Pacto del Silencio no hay pulso")
	p.pact = ""
	w.player._pulse_cd = 0.0
	w.player.pulse()
	near(b - Game.battery, 4.0, "sin él, sí")

func _saving() -> void:
	var p := await _go(150.0, 16)
	var before := Game.inventory.duplicate()
	await _descend(p, "short", 0, 1)
	await reload()
	r = w.systems.get_system("rifts")
	ok(w.interior == null and r.inside == null, "al cargar, RIKO está fuera")
	_got(before, _expect(2), "guardar en un Remanso conserva el botín")
	await frames(3)
	r.begin()
	ok(not r.is_open(), "y la grieta de hoy ya está usada")
	before = Game.inventory.duplicate()
	await reload()
	r = w.systems.get_system("rifts")
	_got(before, {"crystal": 0, "pollen": 0}, "no se cobra dos veces")

func _umbra() -> void:
	Game.guide_state["act1"] = true
	ok(r._mine().size() >= 8, "UMBRA tiene cicatrices (%d)" % r._mine().size())
	var p := await _go(300.0, 20)
	var q: Node3D = _lane(p, "short")[0]
	near(q.cost, 28.0, "en UMBRA el sello cuesta el doble")
	near(q.hit_cost, 28.0, "y los golpes también")
	var before := Game.inventory.duplicate()
	await _descend(p, "short", 0, 1)
	await _exit(p)
	_got(before, _expect(2, 2.0), "y el botín es el doble")
