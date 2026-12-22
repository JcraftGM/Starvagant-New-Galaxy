extends Node
## Prueba de humo: recorre los sistemas principales y deja trazas «[smoke]».
## Uso: godot --path . -- --smoke   (abre cada ventana, construye todo, viaja y lanza el final)

var main: Node

func _ready() -> void:
	_run()

func _w() -> Node:
	return Game.world

func _step(t: String) -> void:
	print("[smoke] ", t)

func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _run() -> void:
	await _wait(6.0)
	var w := _w()
	_step("mundo listo: %s chunks" % w.chunks.size())
	for id in Data.items:
		Game.add_item(id, 500)
	for f in ["unlock_ceniza", "unlock_nacar", "unlock_umbra"]:
		Game.set_flag(f)
	for b in Data.buildings.values():
		if b.has("unlock"):
			Game.set_flag(b.unlock)
	_step("inventario y desbloqueos")
	var p: Vector3 = w.player.global_position
	var i := 0
	for id in Data.buildings:
		if id == "beacon":
			continue
		var a := float(i) / Data.buildings.size() * TAU
		var pos := p + Vector3(cos(a), 0, sin(a)) * (14.0 + (i % 3) * 7.0)
		pos.y = w.height_at(pos.x, pos.z)
		var why: String = w.colony.check_place(id, pos)
		var bnode = w.colony.place(id, pos, 0.0, true)
		_step("edificio %s (%s) -> %s" % [id, why, bnode != null])
		i += 1
	await _wait(1.0)
	for b in w.colony.get_children():
		if b.has_method("enqueue") and b.get("def") and b.def.has("station"):
			w.hud.open_station(b)
			await _wait(0.3)
			w.hud.close_window()
	_step("paneles de estación")
	for act in ["build", "inventory", "map", "quests", "pause"]:
		var ev := InputEventAction.new()
		ev.action = act
		ev.pressed = true
		Input.parse_input_event(ev)
		await _wait(0.4)
		w.hud.close_window()
		if w.hud.build_ctrl.active:
			w.hud.build_ctrl.cancel()
	_step("ventanas")
	for u in ["rover"]:
		Game.apply_upgrade(u)
		w.on_upgrade(u, null)
	for k in 8:
		w.on_upgrade("robot", null)
		await _wait(0.2)
	_step("compañeros: %d" % Game.companions.size())
	var ev2 := InputEventAction.new()
	ev2.action = "companions"
	ev2.pressed = true
	Input.parse_input_event(ev2)
	await _wait(0.5)
	w.hud.close_window()
	w.toggle_vehicle()
	await _wait(2.0)
	w.toggle_vehicle()
	_step("vehículo")
	Clock.hour = 19.0
	await _wait(6.0)
	_step("noche, criaturas: %d" % w.creatures.get_child_count())
	Game.save_game()
	_step("guardado; cargando")
	Game.load_game(0)
	_step("misión principal: %s" % str(Quests.current_main().get("id", "-")))
	Events.request_travel.emit("ceniza")
	for k in 200:   # el render por software va muy lento: espera a llegar, no un tiempo fijo
		await _wait(1.0)
		if Game.planet_id == "ceniza" and Game.world != null:
			break
	await _wait(5.0)
	_step("tras viaje: planeta %s, mundo %s" % [Game.planet_id, Game.world != null])
	Events.request_travel.emit("__ending__")
	for k in 200:
		await _wait(1.0)
		if Game.has_flag("game_completed"):
			break
	_step("final terminado: %s" % Game.has_flag("game_completed"))
	OS.kill(OS.get_process_id())
