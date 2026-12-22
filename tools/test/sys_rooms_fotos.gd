extends "res://tools/test/sys_rooms.gd"
## Capturas de las puertas y las salas de luz del planeta de --planet. Con --sala=c2, solo esa.
## Cada sala sale cinco veces: la puerta, al entrar, a mitad de la solución, en el pedestal y la puerta ya
## encendida. Con --dentro no se hacen las puertas; con --puertas, solo las puertas.

func run() -> void:
	Game.guide_state["act1"] = true
	light = w.systems.get_system("light")
	rooms = light.rooms
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sala="):
			only = a.trim_prefix("--sala=")
	Game.apply_upgrade("lantern")
	light.state["told"] = true
	Clock.day = 3
	w._hazard_t = 9999.0
	for k in rooms.doors.size():
		var d: Dictionary = rooms.doors[k]
		if not only in ["", d.id]:
			continue
		await hour([4.0, 12.5, 18.5][k])
		await move(d.node.to_global(Vector3(1.5, 0, 6.5)))
		w.player.facing = -d.node.global_basis.z
		light.state.flasks = [d.def.gate[0], "", ""]
		await seconds(1.5)
		if not "--dentro" in OS.get_cmdline_user_args():
			w.camera_rig.distance_target = 34.0
			w.camera_rig.distance = 34.0
			w.camera_rig.snap()
			await shot("%s_1_puerta" % d.id)
		for c: String in d.def.gate:
			rooms._feed(d, c)
		await seconds(2.6)
		if "--puertas" in OS.get_cmdline_user_args():
			await shot("%s_1_puerta_abierta" % d.id)
			continue
		light.state.flasks = ["", "", ""]
		rooms.enter(d)
		room = rooms.inside
		await seconds(1.4)
		await shot("%s_2_entrada" % d.id)
		var steps := 0
		var half: int = room.logic.solve(room.now, room.cell_of(w.player.global_position), light.count()).path.size() / 2 + 1
		while not _can_win() and steps < 60:
			steps += 1
			await until(func(): return room._fall <= 0.0, 3.0)
			var path: Array = room.logic.solve(room.now, room.cell_of(w.player.global_position), light.count()).path
			await _step(path[0])
			if steps == half:
				await seconds(1.0)
				await shot("%s_3_medias" % d.id)
		await seconds(1.0)
		await _to_goal()
		_face(room.to_global(room.spot(room.logic.goal)))
		await seconds(0.6)
		await shot("%s_4_pedestal" % d.id)
		room.win()
		await seconds(1.5)
		rooms.leave()
		await seconds(1.0)
		if not "--dentro" in OS.get_cmdline_user_args():
			w.camera_rig.snap()
			await shot("%s_5_resuelta" % d.id)
