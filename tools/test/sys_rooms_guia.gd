extends "res://tools/test/sys_test.gd"
## Las salas de luz del planeta de --planet, resueltas haciendo solo lo que dice la guía: lo que le
## pasaría a quien se atasca en cada paso y pide ayuda con G. Con --sala=c2, solo esa; con --pasos,
## los cuenta. Antes, en cada sala, comprueba que las teclas sirven con RIKO pegado a cada cosa.
##   godot --headless --fixed-fps 20 --path . -- --sistema=rooms_guia --planet=ceniza

const Bot := preload("res://tools/test/tutorial_bot.gd")
const LIMIT := 400.0           # segundos para una sala

func run() -> void:
	Game.guide_state["act1"] = true
	Game.apply_upgrade("lantern")
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sala="):
			only = a.trim_prefix("--sala=")
	var bot := Bot.new()
	bot.mode = "manos"
	bot.indoors = true
	add_child(bot)
	bot.set_physics_process(false)
	var rooms: Node = w.systems.get_system("light").rooms
	var tut: Node = w.hud.tutorial
	Game.guide_state.asked = "main"
	for d in rooms.doors:
		if not only in ["", d.id]:
			continue
		await move(d.node.to_global(Vector3(0, 0, 2.2)))
		for c: String in d.def.gate:
			rooms._feed(d, c)
		await seconds(2.0)
		rooms.enter(d)
		await _lean(rooms.inside)
		rooms.leave()
		rooms.enter(d)
		var room: Node3D = rooms.inside
		bot.set_physics_process(true)
		var t := 0.0
		var steps := 0
		var last := ""
		var times := {}      # cuántas veces ha salido cada paso: si va y viene, la guía duda
		while rooms.inside != null and t < LIMIT:
			room._idle = 60.0      # la pista, sin esperar cada vez
			await get_tree().process_frame
			t += get_process_delta_time()
			if tut.step.get("sig", "") != last:
				last = tut.step.get("sig", "")
				steps += 1
				times[last] = int(times.get(last, 0)) + 1
				if "--pasos" in OS.get_cmdline_user_args():
					print("[rooms_guia]    %s [%s] %s" % [Bot._clock(t), last, tut.step.get("text", "")])
		bot.set_physics_process(false)
		bot._release()
		ok(rooms.is_solved(d.id), "%s: siguiendo la guía no se resuelve en %d s; se queda en «%s» [%s]" % [d.id, t, tut.step.get("text", ""), last])
		ok(rooms.inside == null, "%s: siguiendo la guía no se sale" % d.id)
		times.erase("room_" + d.id)
		var doubts := times.keys().filter(func(s): return times[s] > 2 and not s.begins_with("key:"))
		ok(doubts.is_empty(), "%s: la guía va y viene en %s" % [d.id, doubts])
		print("[rooms_guia] %s: %s, %d pasos" % [d.id, Bot._clock(t), steps])
		if rooms.inside != null:
			rooms.leave()
		await seconds(1.0)

## Anda recto hasta chocar con cada lámpara, cada espejo y el pedestal, desde cada lado por el que se
## puede: ahí, que es donde uno se para, tiene que poder usarlos.
func _lean(room: Node3D) -> void:
	var things: Array = room.logic.lamps.map(func(l): return l.at) + room.logic.mirrors.filter(func(m): return not m.fixed).map(func(m): return m.at) + [room.logic.goal]
	for at: int in things:
		for s in room.Logic.SIDES:
			var from: int = room.logic.cell(room.logic.xy(at) + s)
			if not room.logic.walkable(from, room.opened):
				continue
			await move(room.to_global(room.spot(from)))
			var dir: Vector3 = room.to_global(room.spot(at)) - w.player.global_position
			for i in 12:
				_push(dir)
				await frames(1)
			_push(Vector3.ZERO)
			await frames(2)
			var l: int = room.logic.lamps.find_custom(func(q): return q.at == at)
			var works: bool = l in room._reached(w.player.global_position) if l >= 0 else w.player.target_act.has("act") or w.player.target_act.has("no")
			ok(works and room._fall <= 0.0, "%s: pegado a %s por %s no se puede usar" % [room.def.id, room.logic.xy(at), s])

func _push(dir: Vector3) -> void:
	for k in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(k)
	if dir == Vector3.ZERO:
		return
	dir = Vector3(dir.x, 0, dir.z).normalized()
	var x: float = dir.dot(w.camera_rig.right_flat())
	var y: float = -dir.dot(w.camera_rig.forward_flat())
	Input.action_press("move_right" if x > 0.0 else "move_left", absf(x))
	Input.action_press("move_down" if y > 0.0 else "move_up", absf(y))
