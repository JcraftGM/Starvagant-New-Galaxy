extends "res://tools/test/ui_shots.gd"
## Capturas de los robots en faena dentro del juego: talar, segar, picar, compañeros y deslizador.
## Uso: godot --path . -- --acciones=/tmp/ac/a

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--acciones="):
			base = a.trim_prefix("--acciones=")
	_run()

func _run() -> void:
	await _wait(6.0)
	var w: Node = Game.world
	var p: Node = w.player
	Clock.hour = 9.0
	w.camera_rig.distance_target = 24.0
	w.hud.visible = false
	for par in [["talar", ["tree"]], ["segar", ["bush"]], ["picar", ["rock", "ore_iron", "ore_copper"]]]:
		var t: Dictionary = w.colony.find_resource(p.global_position, par[1], 70.0)
		if t.is_empty():
			print("[acciones] no hay ", par[0])
			continue
		var cosa: Dictionary = t.thing
		var lado: Vector3 = w.camera_rig.right_flat()
		var q: Vector3 = cosa.p + lado * (Kinds.collide_radius(cosa.k) * cosa.s + 1.0)
		q.y = w.height_at(q.x, q.z)
		p.global_position = q
		await _wait(3.0)
		p.harvesting = t
		p.harvest_t = 0.0
		p.harvest_time = 99.0
		await _wait(4.0)
		await _shot(par[0])
		p.harvesting = {}
	p.global_position = _claro(w, p.global_position)
	await _wait(4.0)
	for k in 8:
		w.on_upgrade("robot", null)
	var i := 0
	for c in Game.companions:
		var n: Node = w.companion_node(c.id)
		var a := TAU * i / 8.0
		n.global_position = p.global_position + Vector3(cos(a), 0, sin(a)) * 3.4
		n.global_position.y = w.height_at(n.global_position.x, n.global_position.z)
		n.target_pos = n.global_position
		n.think = 99.0
		i += 1
	await _wait(4.0)
	await _shot("companeros")
	w.on_upgrade("rover", null)
	await _wait(0.5)
	w.vehicle.global_position = _claro(w, p.global_position + Vector3(14, 0, 0))
	p.global_position = w.vehicle.global_position
	w.toggle_vehicle()
	await _wait(4.0)
	await _shot("deslizador")
	Input.action_press("move_right")
	await _wait(1.6)
	await _shot("deslizador2")
	Input.action_release("move_right")
	Input.action_press("move_up")
	await _wait(0.5)
	await _shot("deslizador3")
	Input.action_release("move_up")
	OS.kill(OS.get_process_id())

## Un sitio cercano sin nada alrededor.
func _claro(w: Node, desde: Vector3) -> Vector3:
	for i in 400:
		var a := i * 2.4
		var q := desde + Vector3(cos(a), 0, sin(a)) * (sqrt(i) * 2.5)
		if w.is_liquid_at(q.x, q.z) or w.resolve_collision(q, 5.0).distance_to(q) > 0.05:
			continue
		q.y = w.height_at(q.x, q.z)
		return q
	return desde
