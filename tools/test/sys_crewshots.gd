extends "res://tools/test/sys_test.gd"
## Capturas de la tripulación (necesita pantalla; con xvfb y lavapipe vale):
##   godot --path . --resolution 1280x720 --fixed-fps 10 -- --sistema=crewshots --fotos=/tmp/crew:seguir,rueda,sitios [--planet=ceniza]

var crew: Node
var home: Vector3
var base := "/tmp/crew"

func run() -> void:
	Game.guide_state["act1"] = true
	Game.guide_state["mode"] = "off"
	Loc.set_setting("video", "zoom", 30.0)
	crew = w.systems.get_system("crew")
	home = w.colony.find_one("beacon").global_position
	w.camera_rig.distance_target = 30.0
	Clock.hour = 11.0
	Game.flags["planet_nacar"] = true
	crew.state["req_next"] = 1e9
	for r in ["brisa", "kobalt", "pixel", "orbita", "musgo", "chatarra", "vigia", "lira"]:
		Game.companions.append({"id": r, "task": "rest", "mood": 70.0, "missions": 0, "perks": []})
	Events.companions_changed.emit()
	await frames(3)
	var what := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fotos="):
			base = a.trim_prefix("--fotos=").get_slice(":", 0)
			what = a.get_slice(":", 1).split(",")
	for f in what:
		await call("_" + f)
	OS.kill(OS.get_process_id())

func shot(name: String) -> void:
	w.hud._dialog_queue.clear()
	w.hud.dialog.visible = false
	await frames(1)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [base, name], 0.88)
	print("[foto] %s %d ms" % [name, Time.get_ticks_msec()])

func only(list: Array) -> void:
	for r in crew.party():
		if not r in list:
			crew.leave(r)
	for r in list:
		if Game.duty(r) != "follow":
			crew.join(r)
			crew._beside(crew.robot(r))
	await frames(2)

func dry(dist: float) -> Vector3:
	for i in 300:
		var p := home + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (dist + i * 0.1)
		if not w.is_liquid_at(p.x, p.z) and w.resolve_collision(p, 1.6).distance_to(p) < 0.1:
			return p
	return home

func go(at: Vector3) -> void:
	await move(at)
	w.camera_rig.snap()
	await until(func(): return w.pending.is_empty() and w.ready_queue.is_empty(), 20.0)
	await move(at)
	for r in crew.party():
		crew._beside(crew.robot(r))
	await seconds(1.0)

func _seguir() -> void:
	await only(["kobalt", "brisa"])
	await go(dry(24.0))
	await shot("quietos")
	Input.action_press("move_right")
	await seconds(2.0)
	await shot("andando")
	Input.action_release("move_right")
	await seconds(0.5)
	crew.point(w.player.global_position + Vector3(5, 0, -4))
	await seconds(0.6)
	await shot("mandar")

func _rueda() -> void:
	await only(["orbita", "musgo"])
	await go(dry(24.0))
	crew.wheel.show_at(Vector2(760, 330), ["orbita", "musgo"], w.player.global_position)
	Input.warp_mouse(Vector2(860, 335))
	await seconds(1.0)
	await shot("rueda")
	crew.wheel.close()

func _rover() -> void:
	await only(["kobalt", "lira"])
	await go(dry(30.0))
	w._spawn_vehicle(null)
	await seconds(0.5)
	await go(w.vehicle.global_position + Vector3(2, 0, 0))
	w.toggle_vehicle()
	await seconds(1.5)
	await shot("rover")
	Input.action_press("move_right")
	await seconds(1.5)
	await shot("rover2")
	Input.action_release("move_right")

func _sitios() -> void:
	for s in crew.spots.list:
		var who: String = "pixel" if s.def.robots[0] == "*" else s.def.robots[0]
		await only([who])
		var p: Vector2 = s.shore if s.kind in ["islet", "roots"] else s.at
		var out: Vector3 = s._front(p) * 6.0 if s.kind not in ["islet", "roots"] else (crew.ground(s.shore) - crew.ground(s.at)).normalized() * 2.2
		await go(w.resolve_collision(crew.ground(p) + out, 0.6))
		await shot("%s_%s_1" % [Game.planet_id, s.key.replace(":", "")])
		s.done_by(who)
		if s.mem.st == 2:
			s.give(1.0, w.player.global_position)
		await seconds(1.2)
		await shot("%s_%s_2" % [Game.planet_id, s.key.replace(":", "")])

## Cómo trabaja cada uno en su sitio.
func _talento() -> void:
	for s in crew.spots.list:
		if s.key in ["rockfall:1", "islet:1", "machine:1"]:
			var who: String = s.def.robots[0]
			await only([who])
			await go(w.resolve_collision(crew.ground(s.shore if s.kind == "islet" else s.at) + s._front(s.at) * 4.5, 0.6))
			crew.robot(who).place(s.stand(who), w)
			crew.send_to_spot(who, s)
			await until(func(): return crew.job(who).get("k", 0.0) > 0.4, 6.0)
			await shot("talento_" + who)
			crew.leave(who)

func _paneles() -> void:
	Game.companions = Game.companions.slice(0, 3)
	Events.companions_changed.emit()
	await frames(3)
	await go(dry(20.0))
	var f: Node = await build("robot_factory", w.player.global_position + Vector3(8, 0, 0))
	await seconds(1.0)
	w.hud.open_station(f)
	await seconds(1.2)
	await shot("fabrica")
	w.hud.close_window()
	await only(["brisa"])
	crew.talk.open()["kobalt"] = {"id": "kobalt_1", "heard": false, "secs": 0.0}
	crew.talk.open()["pixel"] = {"id": "pixel_1", "heard": true, "secs": 12.0}
	crew.state.get_or_add("pairs", {})["kobalt_pixel"] = true
	crew.state.pairs["brisa_musgo"] = true
	await seconds(1.0)
	await shot("fila")
	w.hud.press_action("companions")
	await seconds(1.2)
	await shot("robots")
	w.hud.close_window()
	for r in ["kobalt", "pixel", "brisa"]:
		crew.open_talk(r)
		await seconds(1.2)
		await shot("hablar_" + r)
		w.hud.close_window()
		await seconds(0.3)
	for s in crew.spots.list:
		s.see()
	w.hud.press_action("map")
	await seconds(1.2)
	await shot("mapa")
	w.hud.close_window()

func _noche() -> void:
	Clock.hour = 20.0
	await only(["vigia"])
	await go(dry(75.0))
	await shot("vigia")
	await only(["lira"])
	for i in 4:
		var c: Node = preload("res://scripts/entities/creature.gd").new()
		c.kind = "chispa"
		c.home = w.player.global_position + Vector3(7, 0, i * 2 - 4)
		w.creatures.add_child(c)
		c.global_position = c.home + Vector3.UP * 2
	await go(w.player.global_position)
	await seconds(4.0)
	await shot("lira")
