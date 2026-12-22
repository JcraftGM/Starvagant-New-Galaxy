extends SceneTree
## Fotografía la búsqueda de piezas tal como se juega: rumbos, mapa, rastro y los seis retos.
## Uso (vale xvfb):  godot --fixed-fps 12 --path . -s tools/test/search_shots.gd -- --autostart --lang=es --seed=7 --out=/tmp/busca
##   [--only=conos,mapa,opciones,rastro,reactor,antena,tren,escudo,ala,motor] [--hud=0] [--at=9]

var out := "/tmp/busca"
var only := PackedStringArray()
var hud := true
var at := 5.0
var game: Node
var w: Node
var s: Node

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
		elif a.begins_with("--hud="):
			hud = a.substr(6) != "0"
		elif a.begins_with("--at="):
			at = float(a.substr(5))
	_run.call_deferred()

func _wait(seconds: float) -> void:
	for i in int(seconds * 12.0):
		await process_frame

## Lleva a RIKO a un punto y espera a que se cargue lo de alrededor.
func _go(p: Vector2, look := Vector2.ZERO) -> void:
	w.player.global_position = Vector3(p.x, w.height_at(p.x, p.y), p.y)
	if look != Vector2.ZERO:
		w.player.facing = Vector3(look.x - p.x, 0, look.y - p.y).normalized()
	var key: Vector2i = w.chunk_of(w.player.global_position)
	var ready := false
	while not ready:
		await process_frame
		ready = true
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				ready = ready and w.chunks.has(key + Vector2i(dx, dz))
	w.camera_rig.snap()
	await _wait(0.8)

func _shot(name: String, zoom := 52.0) -> void:
	w.camera_rig.distance_target = zoom
	w.camera_rig.distance = zoom
	w.camera_rig.snap()
	w.hud._dialog_queue.clear()
	if not name.begins_with("dialogo"):
		w.hud.dialog.visible = false
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [out, name], 0.9)
	RenderingServer.render_loop_enabled = false
	print("captura ", name)

func _want(n: String) -> bool:
	return only.is_empty() or n in only

func _scan() -> void:
	w.player._scan_cd = 0.0
	w.player.scan()
	await _wait(0.3)

## Lo anterior a `part`, recogido.
func _until(part: String) -> void:
	for p in root.get_node("Data").planet("fronda").parts:
		if p == part:
			break
		if not p in game.parts_found:
			game.parts_found.append(p)
			game.set_flag("part_" + p)
			game.planet_state().harvested["part_" + p] = -1.0
	await _wait(0.4)

func _run() -> void:
	root.get_node("Loc").settings.set_value("video", "quality", 1)      # solo en memoria
	RenderingServer.render_loop_enabled = false
	root.add_child(load("res://scenes/main.tscn").instantiate())
	print("montado ", Time.get_ticks_msec())
	await _wait(1.0)
	print("empieza ", Time.get_ticks_msec())
	game = root.get_node("Game")
	var clock: Node = root.get_node("Clock")
	w = game.world
	s = w.systems.get_system("search")
	clock.paused = true
	clock.hour = at
	game.battery_max = 900.0
	game.battery = 900.0
	game.guide_state["act1"] = true
	game.guide_state["mode"] = "off"
	for p in w.hud.tutorial.PARTS:
		w.hud.reveal(p, true)
	w.hud.visible = hud
	await _until("reactor")
	var f: Dictionary = w.feature("part_reactor")
	var dir: Vector2 = (f.pos - w.gen.landing).normalized()
	if _want("conos") or _want("mapa"):
		await _go(f.pos - dir * 175.0, f.pos)
		await _scan()
		await _wait(0.8)
		if _want("conos"):
			await _shot("conos_1")
		await _go(f.pos - dir.rotated(0.75) * 120.0, f.pos)
		await _scan()
		await _wait(0.8)
		if _want("conos"):
			await _shot("conos_2")
		if _want("mapa"):
			w.hud.press_action("map")
			await _wait(0.5)
			await _shot("mapa")
			w.hud.close_window()
	if _want("opciones"):
		w.hud.open_window(load("res://scripts/ui/pause_menu.gd").new())
		await _wait(0.5)
		await _shot("opciones")
		w.hud.close_window()
		root.get_tree().paused = false
	if _want("rastro"):
		await _go(f.pos - dir * 44.0, f.pos)
		await _wait(0.8)
		await _shot("rastro_1")
		await _go(f.pos - dir * 29.0, f.pos)
		await _scan()
		await _wait(0.3)
		await _shot("rastro_2")
		await _go(f.pos - dir * 19.0, f.pos)
		await _wait(0.8)
		await _shot("rastro_3")
	if _want("reactor"):
		var t = s.tasks.reactor
		await _go(f.pos - dir * 9.0, f.pos)
		await _wait(1.0)
		await _shot("reactor_1")
		for i in 2:
			var p: Vector2 = t.next_post()
			w.colony.place("pylon", Vector3(p.x, w.height_at(p.x, p.y), p.y), 0.0, true)
			await _wait(0.5)
		var q: Vector2 = t.next_post()
		await _go(q + Vector2(2, 2), t.earth)
		game.add_item("wood", 9)
		game.add_item("copper_ore", 9)
		w.hud.build_ctrl.start("pylon")
		await _wait(0.3)
		await _shot("reactor_2", 64.0)
		w.hud.build_ctrl.cancel()
		w.colony.place("pylon", Vector3(q.x, w.height_at(q.x, q.y), q.y), 0.0, true)
		await _wait(1.0)
		await _shot("reactor_3", 64.0)
		await _go(t.earth + Vector2(5, 5), t.earth)
		await _shot("reactor_4")
	if _want("antena"):
		await _until("antenna")
		var t = s.tasks.antenna
		await _go(t.f.pos + Vector2(3.5, 3.5), t.f.pos)
		await _wait(0.8)
		await _shot("antena_1")
		w.player.interact()
		await _wait(1.0)
		await _shot("antena_2")
		var home: Vector3 = w.colony.find_one("beacon").global_position
		await _go(t.f.pos + (Vector2(home.x, home.z) - t.f.pos).normalized() * 6.5, t.f.pos)
		await _wait(0.4)
		await _shot("antena_3")
	if _want("tren"):
		await _until("landing_gear")
		var t = s.tasks.landing_gear
		await _go(t.f.pos + Vector2(6, 6), t.f.pos)
		await _wait(1.2)
		await _shot("tren_1")
		await _shot("tren_cerca", 34.0)
		var n := 0
		for i in t.spots.size():
			if t.spots[i].firm and n < 2:
				n += 1
				await _go(t.spots[i].p)
				t._anchor(i)
		await _wait(2.0)
		await _shot("tren_2")
	if _want("escudo"):
		await _until("heat_shield")
		var t = s.tasks.heat_shield
		await _go(t.plants[0] + Vector2(1.5, 1.5), t.plants[1])
		await _wait(2.5)
		await _shot("escudo_1")
		for i in range(1, 4):
			await _go(t.plants[i - 1] + Vector2(1, 1))
			await _go(t.plants[i] + Vector2(1, 1), t.plants[i + 1])
		await _wait(0.5)
		await _shot("escudo_2", 64.0)
		await _go(t.f.pos + Vector2(8, 8), t.f.pos)
		await _wait(0.8)
		await _shot("escudo_3")
	if _want("ala"):
		await _until("wing")
		var t = s.tasks.wing
		await _go(t.f.pos + Vector2(9, 9), t.f.pos)
		await _wait(1.0)
		await _shot("ala_1")
		for i in 2:
			await _go(t.pillars[i] + (t.pillars[i] - t.f.pos).normalized() * 1.6, t.f.pos)
			w.player._pulse_cd = 0.0
			w.player.pulse()
		await _wait(0.2)
		await _shot("ala_2")
	if _want("motor"):
		await _until("jump_engine")
		var t = s.tasks.jump_engine
		await _go(t.pits[t.spot] + Vector2(7, 7), t.pits[t.spot])
		await _wait(1.5)
		await _shot("motor_1")
		var n: Dictionary = t.next()
		await _go(t.pits[n.pit] + Vector2(7, 7), t.pits[n.pit])
		await _wait(1.0)
		await _shot("motor_2")
		clock.phase = n.phase
		root.get_node("Events").phase_changed.emit(n.phase)
		await _wait(0.25)
		await _shot("motor_3")
	OS.kill(OS.get_process_id())
