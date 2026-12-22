extends "res://tools/test/sys_rifts.gd"
## Capturas de las grietas, para ver el aspecto sin jugarlas. No comprueba nada.
##   godot --path . -- --sistema=rifts_fotos --fotos=/tmp/fotos/ [--salas=prisms_1,hunt_2] [--planet=ceniza]
## Sin --salas: el desgarrón, la entrada, los Remansos, el altar y el fondo.

var out := "/tmp/fotos/"

func run() -> void:
	r = w.systems.get_system("rifts")
	var rooms := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fotos="):
			out = a.substr(8)
		elif a.begins_with("--salas="):
			rooms = a.substr(8).split(",")
		elif a.begins_with("--calidad="):
			Loc.set_setting("video", "quality", int(a.substr(10)))
			w.day_cycle.apply_quality()
	DirAccess.make_dir_recursive_absolute(out)
	var t0 := Time.get_ticks_msec()
	await frames(4)
	print("ms por fotograma: ", (Time.get_ticks_msec() - t0) / 4)
	Game.guide_state["act1"] = true
	await hour(6.0)
	await _todays_is_rift()
	Clock.hour = 7.3
	await until(func(): return r.is_open(), 3.0)
	await move(r.ground(r.spot + Vector2(2.6, 2.6)))
	if rooms.is_empty():
		await _snap("0_fuera", 3.0, 40.0)
	Game.battery_max = 200.0
	Game.battery = 200.0
	r.enter()
	if rooms.is_empty():
		await _route()
	else:
		await _show(rooms)
	OS.kill(OS.get_process_id())

func _snap(file: String, wait: float, dist: float = 52.0) -> void:
	w.camera_rig.distance = dist
	w.camera_rig.distance_target = dist
	w.camera_rig.snap()
	w.hud.toast_box.visible = false
	w.hud._dialog_queue.clear()
	w.hud._dialog_t = 0.0
	await seconds(wait)
	get_tree().root.disable_3d = false      # las pruebas no dibujan el mundo si no se pide
	await frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out + file + ".jpg", 0.9)
	print("foto ", file, " a los ", Time.get_ticks_msec() / 1000, " s")

func _route() -> void:
	var p: Node3D = r.inside
	await _snap("1_entrada", 2.0)
	for i in range(1, 5):
		p.opened = [0, 2, 4, 6, 7][i]
		for id in p.cfg.loot[Game.planet_id]:
			p.loot[id] = float(p.cfg.loot[Game.planet_id][id]) * [0.0, 2.2, 5.6, 11.0, 15.0][i]
		p._arrive(i)
		w.player.global_position = p.world_pt(p._stops[i].at - Vector2(0, 2.5 if i < 4 else -0.6), p._stops[i].y)
		await seconds(2.6)
		if i == 4:
			p.listen()
			await seconds(4.0)
		await _snap("%d_parada" % (i + 1), 0.6)

func _show(ids: PackedStringArray) -> void:
	var p: Node3D = r.inside
	for id in ids:
		for list in Data.system("rift_rooms"):
			for d in Data.system("rift_rooms")[list]:
				if d.id != id:
					continue
				for q in p.rooms:
					q.queue_free()
				p.rooms.clear()
				p.lane = "long"
				var q: Node3D = p.make_room(d, Vector2(0, 30), -4.0, 20.0, 1, 1, 1.0)
				q.set_meta("lane", "long")
				q.set_meta("in", {"on": true})
				q.set_meta("out", {"on": false})
				p._collect()
				w.player.global_position = q._world(Vector2(0, minf(q.length * 0.45, 9.0)))
				for f in d.floor:
					if f[0] < 0 and f[2] > 0 and f[1] < 9.0 and f[3] < 9.0:
						w.player.global_position = q._world(Vector2(0, f[3] - 1.6))
				await _snap("sala_" + id, 1.6, 56.0)
