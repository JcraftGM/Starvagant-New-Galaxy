extends Node
## Capturas de todo lo que enseña a jugar: guía, marcador, lecciones, construcción con el alcance
## de la red, ventanas con lo que pide la guía, ayuda, diario, fin de los primeros pasos,
## recordatorio al volver y modos de ayuda en el menú.
## Uso: godot --path . --fixed-fps 10 -- --tutoshots=/tmp/t/es --lang=es [--solo=inicio,ayuda] [--quality=2]
## Solo dibuja los fotogramas que guarda; así va rápido también sin tarjeta gráfica.

const Lessons := preload("res://scripts/tutorial/lessons.gd")
const SCENES := ["inicio", "nucleo", "recoger", "leccion", "construir", "colocar", "estacion", "escaner", "noche", "fin", "pedir", "guiame", "ofrecer", "ayuda", "diario", "vuelta", "lleno", "otras", "menu"]

var base := "/tmp/tuto"
var only: PackedStringArray = []
var quality := 0
var w: Node
var hud: Node

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tutoshots="):
			base = a.substr(12)
		elif a.begins_with("--solo="):
			only = a.substr(7).split(",")
		elif a.begins_with("--quality="):
			quality = int(a.substr(10))
	Loc.settings.set_value("video", "quality", quality)
	Loc.settings.set_value("general", "guide", "full")
	RenderingServer.render_loop_enabled = false
	_run()

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(name: String) -> void:
	await get_tree().process_frame
	var t := Time.get_ticks_msec()
	for i in 2:
		RenderingServer.force_draw(false)
	get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [base, name], 0.9)
	print("[tuto] %5.1f s  %s (%.1f s en dibujar)" % [Time.get_ticks_msec() / 1000.0, name, (Time.get_ticks_msec() - t) / 1000.0])

func _run() -> void:
	while Game.world == null or not Game.world._boot_done:
		await _wait(0.2)
	w = Game.world
	hud = w.hud
	print("[tuto] %5.1f s  mundo listo" % (Time.get_ticks_msec() / 1000.0))
	await _wait(1.5)
	for s in SCENES:
		if only.is_empty() or s in only:
			await call("_" + s)
	OS.kill(OS.get_process_id())

# ------------------------------------------------------------------ montar cada momento
## Deja la partida al empezar una misión de los primeros pasos.
func _at(quest: String) -> void:
	hud._dialog_queue.clear()
	hud.dialog.visible = false
	Game.stats["distance"] = 50.0
	var list: Array = Data.quests.main.fronda
	for q in list:
		if q.id == quest:
			break
		if not q.id in Game.quest_state.done:
			Game.quest_state.done.append(q.id)
	# Pasados los primeros pasos, la tarjeta de fin solo sale en su escena.
	if quest == "f07":
		Game.guide_state.act1 = true
	_recover("ai_core")
	if quest in ["f06", "f06b", "f07"]:
		_recover("hull_panel")
	Events.quest_updated.emit()
	await _wait(0.6)
	hud._dialog_queue.clear()
	hud.dialog.visible = false

## Recoge una pieza de verdad, para que se apague su luz; si queda lejos, solo la da por hecha.
func _recover(part: String) -> void:
	for c in w.chunks.values():
		for i in c.things.size():
			var t: Dictionary = c.things[i]
			if t.k == "part" and t.alive and w.feature(t.id).part == part:
				w.harvest({"chunk": c, "index": i})
				return
	Game.part_found(part)

func _crew() -> void:
	Game.companions = []
	for id in ["kobalt", "lira"]:
		Game.companions.append({"id": id, "task": "rest", "mood": 70.0, "missions": 0, "perks": []})

func _lesson(id: String) -> void:
	var ls: Node = hud.tutorial.lessons
	ls.card.dismiss()
	await _wait(0.5)
	for l in Lessons.all():
		if l.id == id:
			ls.current = l
			ls.card.show_lesson(l)
	await _wait(1.2)

func _near(pos: Vector3, d: float) -> void:
	var p: Vector3 = pos + Vector3(d, 0, d * 0.3)
	p.y = w.height_at(p.x, p.z)
	w.player.global_position = p
	w.camera_rig.snap()

## Un punto de la pantalla, lejos de los paneles, que cae fuera de la red eléctrica.
func _off_grid() -> Vector2:
	var center: Vector3 = w.colony.find_one("beacon").global_position
	for i in 24:
		var q := center + Vector3(25, 0, 0).rotated(Vector3.UP, i * TAU / 24.0)
		q.y = w.height_at(q.x, q.z)
		var p: Vector2 = w.camera_rig.camera.unproject_position(q)
		if Rect2(420, 160, 740, 500).has_point(p) and w.colony.check_place("workshop", q) == "":
			return p
	return Vector2(1100, 640)

func _place(id: String, off: Vector3) -> Node:
	var p: Vector3 = w.colony.find_one("beacon").global_position + off
	return w.colony.place(id, p, 0.0, true)

# ------------------------------------------------------------------ escenas
func _inicio() -> void:
	await _shot("inicio")

func _nucleo() -> void:
	Game.stats["distance"] = 50.0
	_near(hud.tutorial.step.pos, 3.0)
	await _wait(1.5)
	await _shot("nucleo")

func _recoger() -> void:
	await _at("f02")
	Game.add_item("wood", 2)
	await _wait(0.6)
	await _shot("recoger")

func _leccion() -> void:
	await _at("f03b")
	await _lesson("phases")
	await _shot("leccion")

func _construir() -> void:
	await _at("f03")
	for id in ["wood", "stone"]:
		Game.add_item(id, 8)
	hud.press_action("build")
	await _wait(1.2)
	await _shot("construir")
	hud.close_window()

func _colocar() -> void:
	await _at("f03")
	for id in ["wood", "stone"]:
		Game.add_item(id, 8)
	hud.build_ctrl.start("workshop")
	await _lesson("grid")
	Input.warp_mouse(Vector2(980, 470))
	await _wait(0.6)
	await _shot("colocar")
	hud.tutorial.lessons.card.dismiss()
	Input.warp_mouse(_off_grid())
	await _wait(0.6)
	await _shot("colocar_lejos")
	hud.build_ctrl.cancel()

func _estacion() -> void:
	await _at("f03b")
	var b := _place("workshop", Vector3(7, 0, -3))
	for id in ["fiber", "sap", "pollen"]:
		Game.add_item(id, 6)
	await _wait(0.6)
	hud.open_station(b)
	await _wait(1.2)
	await _shot("estacion")
	hud.close_window()

func _escaner() -> void:
	await _at("f05")
	w.player.scan()
	await _wait(1.0)
	await _shot("escaner")
	hud.scan_t = 0.0

func _noche() -> void:
	await _at("f07")
	Clock.hour = 17.5
	await _wait(0.6)
	await _lesson("night")
	await _shot("noche")
	hud.tutorial.lessons.card.dismiss()

func _fin() -> void:
	await _at("f07")
	hud.tutorial._graduate()
	await _wait(1.2)
	await _shot("fin")
	hud.tutorial.summary.close()
	await _wait(0.5)

func _pedir() -> void:
	await _at("f07")
	Game.guide_state.act1 = true
	hud.tutorial.ask()
	await _wait(0.8)
	await _shot("pedir")

func _guiame() -> void:
	await _at("f07")
	Game.guide_state.asked = ""
	hud.press_action("build")
	await _wait(1.2)
	await _shot("guiame")
	hud.close_window()
	var b: Node = w.colony.find_one("workshop")
	hud.open_station(b if b != null else _place("workshop", Vector3(7, 0, -3)))
	await _wait(1.2)
	await _shot("guiame_taller")
	hud.tutorial.pin("build", "charger")
	hud.close_window()
	await _wait(1.0)
	await _shot("guiame_meta")
	hud.tutorial.unpin()

func _ofrecer() -> void:
	await _at("f07")
	Game.guide_state.asked = ""
	Game.guide_state.offered = {}
	await _wait(0.6)
	hud.tutorial._lost = 9999.0
	await _wait(0.9)
	await _shot("ofrecer")

## Todas las páginas, con lo de las mecánicas a la vista y «Guíame» donde ya se puede practicar.
func _ayuda() -> void:
	await _at("f07")
	_crew()
	Game.upgrades["lantern"] = 1
	Game.set_flag("assigned_task")
	_place("lamp", Vector3(7, 0, 3))
	Clock.hour = 11.0
	for id in ["camera", "phases", "grid", "station", "night", "forecast", "swarm", "trap", "scan", "bearings", "flasks", "release", "rift", "robots", "crew_invite", "crew_send", "launch"]:
		hud.tutorial.lessons._set_state(id, "seen")
	for id in ["charger", "eco_modes", "sap"]:
		hud.tutorial.lessons._set_state(id, "new")
	await _wait(1.0)
	hud.press_action("help")
	await _wait(1.2)
	await _shot("ayuda")
	for i in Lessons.TOPICS.size() + 1:
		hud.window._tabs.get_child(i).button_pressed = true
		hud.window._show_page(i)
		await _wait(0.4)
		await _shot("ayuda_%d" % i)
	hud.close_window()

func _diario() -> void:
	await _at("f07")
	Game.guide_state.act1 = true
	hud.press_action("quests")
	await _wait(1.2)
	await _shot("diario")
	hud.close_window()

func _vuelta() -> void:
	await _at("f07")
	hud.tutorial._recap()
	await _wait(1.2)
	await _shot("vuelta")
	hud.tutorial.summary.close()
	await _wait(0.5)

## El peor caso del panel del objetivo: historia, meta propia, dos misiones de robots y una pista.
func _lleno() -> void:
	await _at("f07")
	Game.guide_state.act1 = true
	_crew()
	hud.tutorial.pin("build", "charger")
	Events.quest_updated.emit()
	await _wait(1.0)
	hud.tutorial._ask_hint = true
	await _wait(0.8)
	await _shot("lleno")
	hud.tutorial.unpin()

## Ventanas que no son del tutorial, por si un cambio de estilo las toca.
func _otras() -> void:
	await _at("f07")
	_crew()
	for a in ["inventory", "map", "companions", "pause"]:
		hud.press_action(a)
		await _wait(1.2)
		await _shot("otras_" + a)
		hud.close_window()
		await _wait(0.3)

func _menu() -> void:
	Events.request_travel.emit("__menu__")
	await _wait(1.5)
	get_parent().menu_layer._new_dialog()
	await _wait(0.8)
	await _shot("menu")
	for p in ["options", "controls"]:
		get_parent().menu_layer.call("_" + p)
		await _wait(0.8)
		await _shot("menu_" + p)
