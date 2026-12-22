extends "res://tools/test/sys_test.gd"
## Luz capturada: llenar los frascos, lo que hace cada luz con cada cosa y los cierres que otras
## mecánicas preguntan con open_lock().

const Creature := preload("res://scripts/entities/creature.gd")

var light: Node
var sky: Node
var beacon: Vector3
var clear: Vector3             # un claro lejos de todo, para probar «aquí no hay nada»

func run() -> void:
	Game.guide_state["act1"] = true
	light = w.systems.get_system("light")
	sky = w.systems.get_system("sky")
	beacon = w.colony.find_one("beacon").global_position
	await _none_yet()
	await _fill()
	await _things()
	await _buildings()
	await _sparks()
	await _locks()
	await _keeps()

func _hold(action: String, limit: float = 4.0) -> void:
	press(action)
	await until(func(): return not w.player.acting.is_empty(), 0.5)
	await until(func(): return w.player.acting.is_empty(), limit)
	await frames(3)

## Pone una luz en el frasco elegido y mira a `at`.
func _load(c: String, at: Vector3) -> void:
	light.flasks()[int(light.state.sel)] = c
	var to: Vector3 = at - w.player.global_position
	to.y = 0.0
	if to.length() > 0.1:
		w.player.facing = to.normalized()
	light._look = 0.0
	await frames(3)

## Lo más cercano de un tipo que haya alrededor de RIKO, sin otras cosas al lado si puede ser.
func _find(k: String) -> Dictionary:
	var best := {}
	var least := INF
	var me: Vector3 = w.player.global_position
	for key in w.chunks:
		var ch: Node = w.chunks[key]
		for i in ch.things.size():
			var t: Dictionary = ch.things[i]
			if t.k != k or not t.alive or t.has("gone"):
				continue
			var crowd: int = ch.things.filter(func(o): return o.alive and Kinds.interactive(o.k) and light.flat(o.p, t.p) < 5.0).size()
			var score: float = t.p.distance_to(me) + crowd * 60.0
			if score < least:
				least = score
				best = {"chunk": ch, "index": i, "thing": t}
	return best

func _go(t: Dictionary) -> void:
	await move(t.thing.p + Vector3(Kinds.collide_radius(t.thing.k) + 1.0, 0, 0.6))

# ------------------------------------------------------------------ antes de tener la linterna
func _none_yet() -> void:
	await hour(3.0)
	ok(not light._row.visible, "sin linterna no se ven los frascos")
	ok(not w.hud._action_buttons.light_use.visible, "ni el botón de la luz")
	light.store()
	ok(w.player.acting.is_empty(), "ni se puede guardar luz")
	Game.apply_upgrade("lantern")
	await frames(3)
	ok(light._row.visible and w.hud._action_buttons.light_use.visible, "con la linterna aparecen los dos")
	ok(light.flasks().size() == 3, "son tres frascos")
	ok(w.hud.part_rect("flasks").size.x > 10.0, "las lecciones pueden señalarlos")

# ------------------------------------------------------------------ guardar
func _fill() -> void:
	for want in [[3.0, "blue"], [8.5, "mixed"], [13.0, "pink"]]:
		await hour(want[0])
		await _hold("light_store")
		ok(want[1] in light.flasks(), "a las %d se guarda %s: %s" % [want[0], want[1], light.flasks()])
	ok(light.flasks() == ["blue", "mixed", "pink"], "cada una en su frasco: %s" % [light.flasks()])
	ok(Game.guide_state.did.has("light_fill") and Game.guide_state.did.has("light_fill:blue"), "las lecciones se enteran")
	# lleno: el cielo cambia la elegida
	await hour(3.0)
	light.select(2)
	await _hold("light_store")
	ok(light.flasks() == ["blue", "mixed", "blue"], "con todo lleno cambia la elegida: %s" % [light.flasks()])
	# moverse lo cancela
	light.state.flasks = ["", "", ""]
	await press("light_store")
	await seconds(0.4)
	ok(light.filling() > 0.05 and not w.player.acting.is_empty(), "se va llenando")
	Input.action_press("move_up")
	await seconds(0.4)
	Input.action_release("move_up")
	await seconds(0.3)
	ok(light.flasks() == ["", "", ""] and light.filling() == 0.0, "si RIKO se mueve, no se llena")
	# de noche, sin chispas, no hay luz que guardar
	await hour(18.0)
	await _hold("light_store", 1.0)
	ok(light.flasks() == ["", "", ""], "de noche el cielo no da luz")
	# de una chispa
	var c := _spark(w.player.global_position + Vector3(5, 0, 0))
	await seconds(0.2)
	ok(light.check("spark"), "una chispa cerca sirve")
	await _hold("light_store")
	ok("night" in light.flasks(), "la chispa da luz de noche: %s" % [light.flasks()])
	ok(not is_instance_valid(c) or c.is_queued_for_deletion(), "y desaparece")

func _spark(at: Vector3) -> Node:
	var c: Node = Creature.new()
	c.kind = "chispa"
	c.home = Vector3(at.x, w.height_at(at.x, at.z) + 1.0, at.z)
	w.creatures.add_child(c)
	c.global_position = c.home
	return c

# ------------------------------------------------------------------ cristales y flores
func _things() -> void:
	light.state.flasks = ["", "", ""]
	light.state.sel = 0
	for want in [[18.5, "crystal", "blue", "crystal", 2], [4.0, "flower", "pink", "pollen", 2], [12.0, "shroom", "night", "sap", 1]]:
		await hour(want[0])
		var t := _find(want[1])
		if t.is_empty():
			bad.append("no hay %s cerca" % want[1])
			continue
		await _go(t)
		await _load(want[2], t.thing.p)
		ok(light.goal.get("target", {}).get("thing", {}).get("k", "") == want[1], "T ofrece %s con luz %s y no %s" % [want[1], want[2], light.goal])
		var n: int = Game.count(want[3])
		var bat: float = Game.battery
		await _hold("light_use")
		ok(Game.count(want[3]) - n == want[4], "%s con luz %s da %d %s y son %d" % [want[1], want[2], want[4], want[3], Game.count(want[3]) - n])
		ok(not t.thing.alive, "%s queda cosechado" % want[1])
		ok(light.flasks()[0] == "", "gasta el frasco")
		ok(Game.battery > bat - 1.0, "no gasta batería")
	# la mezcla: el doble de cualquier cosa que vuelva a crecer
	await hour(12.0)
	for want in [["rock", "stone", 6], ["crystal", "crystal", 4]]:
		var t := _find(want[0])
		await _go(t)
		await _load("mixed", t.thing.p)
		ok(light.goal.get("target", {}).get("index", -1) == t.index, "T ofrece %s y no %s" % [want[0], light.goal.get("text", "nada")])
		var n: int = Game.count(want[1])
		await _hold("light_use")
		ok(Game.count(want[1]) - n == want[2], "%s con luz mezclada da %d y son %d" % [want[0], want[2], Game.count(want[1]) - n])
	# cada luz, a lo suyo
	await hour(12.0)
	ok(light.thing_effect("flower", "pink") == "", "la flor ya abierta no gasta luz rosa")
	ok(light.thing_effect("crystal", "pink") == "", "la rosa no abre cristales")
	ok(light.thing_effect("probe", "mixed") == "", "lo que no vuelve a crecer no se dobla")
	ok(light.thing_effect("exotic", "mixed") == "double" and light.thing_effect("exotic", "night") == "tap", "la materia exótica se abre con mezcla o de noche")
	await hour(8.0)
	ok(light.thing_effect("crystal", "mixed") == "" and light.thing_effect("rock", "mixed") == "double", "en la Convergencia lo que ya da doble no se dobla otra vez")

# ------------------------------------------------------------------ máquinas
func _buildings() -> void:
	await hour(18.5)
	Clock.day = 3
	give({"iron_ore": 40, "stone": 40})
	var sun := await build("solar", beacon + Vector3(9, 0, -6))
	var ref := await build("refinery", beacon + Vector3(-10, 0, 4))
	var gh := await build("greenhouse", beacon + Vector3(2, 0, 13))
	await seconds(0.6)
	near(sun.output(), 0.0, "de noche el panel no da nada", 0.6)
	await _beside(sun)
	await _load("blue", sun.global_position)
	ok(light.goal.get("what", "") == "solar", "T ofrece el panel: %s" % light.goal)
	await _hold("light_use")
	near(sun.output(), sun.def.solar, "con luz azul da su pleno sol", 0.6)
	ok(w.systems.building_status(sun) == "60 s" or w.systems.building_status(sun) == "59 s", "el cartel dice lo que queda: " + w.systems.building_status(sun))
	await _load("blue", sun.global_position)
	ok(light.goal.get("what", "") != "solar", "no se gasta otra luz en un panel ya iluminado")
	light.lit[sun.get_instance_id()].left = 0.2
	await seconds(0.5)
	near(sun.output(), 0.0, "y al acabarse vuelve a cero", 0.6)
	# invernadero
	await _beside(gh)
	await _load("pink", gh.global_position)
	near(w.systems.mult("crop", gh), 1.0, "el invernadero va a su ritmo")
	await _hold("light_use")
	near(w.systems.mult("crop", gh), 2.0, "con luz rosa, al doble")
	# máquina
	await _beside(ref)
	await _load("mixed", ref.global_position)
	near(w.systems.mult("machine", ref), 1.0, "la refinería va a su ritmo")
	await _hold("light_use")
	near(w.systems.mult("machine", ref), 2.0, "con luz mezclada, al doble")
	near(w.systems.mult("machine", gh), 1.0, "y solo ella")
	# energía
	await build("battery", beacon + Vector3(-3, 0, -10))
	await seconds(0.5)
	Game.power_stored = 10.0
	await _beside(w.colony.find_one("beacon"))
	await _load("night", beacon)
	ok(light.goal.get("what", "") == "charge", "la noche carga la Baliza: %s" % light.goal)
	var was := Game.power_stored
	await _hold("light_use")
	ok(Game.power_stored > was + 30.0, "carga 40 de energía (%.0f a %.0f)" % [was, Game.power_stored])
	# derribar un edificio iluminado no rompe nada
	w.colony.remove(ref)
	await seconds(0.3)
	ok(light.lit.size() == 1, "la luz de un edificio derribado se olvida")

func _beside(b: Node) -> void:
	var d: Vector3 = b.global_position - w.player.global_position
	d.y = 0.0
	await move(b.global_position - d.normalized() * (b.radius + 1.4))

# ------------------------------------------------------------------ chispas
func _sparks() -> void:
	await hour(18.0)
	for c in w.creatures.get_children():
		c.queue_free()
	clear = await _clearing()
	await move(clear)
	w._hazard_t = 9999.0      # sin chispas que nadie ha pedido
	for c in w.creatures.get_children():
		c.queue_free()
	await _load("blue", clear + Vector3(5, 0, 0))
	ok(light.goal.is_empty(), "sin chispas ni nada delante, la azul no se gasta: %s" % light.goal)
	await _hold("light_use", 1.0)
	ok(light.color() == "blue", "y T no la tira")
	var c := _spark(clear + Vector3(12, 0, 0))
	await _load("blue", clear + Vector3(5, 0, 0))
	ok(light.goal.get("what", "") == "slow", "con una chispa, la frena")
	await _hold("light_use")
	ok(sky.zones.any(func(z): return z.what == "slow"), "queda una zona lenta")
	await _load("pink", clear + Vector3(5, 0, 0))
	await _hold("light_use")
	ok(sky.zones.any(func(z): return z.what == "lure"), "la rosa pone un cebo")
	await seconds(3.0)
	await _load("night", clear + Vector3(5, 0, 0))
	await _hold("light_use")
	var hide: Array = sky.zones.filter(func(z): return z.what == "hide")
	ok(hide.size() == 1, "la noche esconde a RIKO")
	await move(clear + Vector3(-9, 0, 0))
	ok(light.flat(hide[0].pos, w.player.global_position) < 0.5, "y le sigue")
	if is_instance_valid(c):
		c.queue_free()
	await _load("mixed", clear)
	ok(light.goal.get("what", "") == "ally", "la mezclada llama a una chispa")
	await _hold("light_use")
	await seconds(1.5)
	ok(light.ally != null and light.lights(w.player.global_position) and not light.lights(w.player.global_position + Vector3(30, 0, 0)), "acompaña y mantiene lejos a las demás")
	await move(clear + Vector3(9, 0, 9))
	await seconds(3.0)
	ok(light.flat(light.ally.global_position, w.player.global_position) < 4.0, "sigue a RIKO")
	light._ally_left = 0.1
	await seconds(0.4)
	ok(light.ally == null, "y se va a su hora")

## Un punto sin cosas ni edificios a mano.
func _clearing() -> Vector3:
	for i in 400:
		var q := beacon + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (20.0 + 0.25 * i)
		await move(q)
		var free := true
		for k in Kinds.T:
			for l in ["blue", "pink", "mixed", "night"]:
				free = free and not (light._aim_thing(l).size() > 0 or light._aim_building(l).size() > 0)
			break
		if free:
			return q
	return beacon

# ------------------------------------------------------------------ cierres de otras mecánicas
func _locks() -> void:
	await hour(12.0)
	await move(clear)
	light._log.clear()
	var at: Vector3 = clear + Vector3(4, 0, 0)
	ok(not light.open_lock(at, ["blue", "pink"]), "el cierre está cerrado")
	await _load("blue", at)
	light.open_lock(at, ["blue", "pink"])
	light._look = 0.0
	await frames(2)
	ok(light.goal.get("what", "") == "lock", "T ofrece el cierre: %s" % light.goal)
	await _hold("light_use")
	ok(not light.open_lock(at, ["blue", "pink"]), "con una no basta")
	ok(light.open_lock(at, ["blue"]), "pero vale para uno que solo pida azul")
	await _load("pink", at)
	light.open_lock(at, ["blue", "pink"])
	light._look = 0.0
	await frames(2)
	await _hold("light_use")
	ok(light.open_lock(at, ["blue", "pink"]), "con las dos, se abre")
	ok(not light.open_lock(at + Vector3(40, 0, 0), ["blue"]), "otro cierre lejos no se entera")
	await seconds(12.5)
	ok(not light.open_lock(at, ["blue"]), "y la luz se gasta con el tiempo")

# ------------------------------------------------------------------ guardar la partida
func _keeps() -> void:
	light.state.flasks = ["blue", "", "night"]
	light.state.sel = 2
	Game.apply_upgrade("flasks")
	await frames(2)
	ok(light.flasks().size() == 5, "con la mejora son cinco")
	await reload()
	light = w.systems.get_system("light")
	ok(light.flasks() == ["blue", "", "night", "", ""] and int(light.state.sel) == 2, "se guardan con la partida: %s" % [light.state])
	ok(light._row.visible, "y se ven al volver")
