extends Node
## Capturas de la interfaz: HUD con tutorial, cada ventana y el menú principal.
## Uso: godot --path . -- --uishots=/tmp/ui

var base := "/tmp/ui"
var n := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--uishots="):
			base = a.substr(10)
	_run()

func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [base, name], 0.88)
	print("[ui] ", name)

func _run() -> void:
	await _wait(7.0)
	var w: Node = Game.world
	await _shot("hud")
	for id in ["wood", "fiber", "stone", "iron_ore", "scrap", "crystal", "copper_ore", "iron_plate", "circuit", "robot_core"]:
		Game.add_item(id, 40)
	Game.part_found("reactor")
	Game.part_found("hull_panel")
	Game.add_item("wood", 3, w.player.global_position + Vector3(0, 2, 0))
	Events.say.emit(Data.game.ai_name, tr("say_low_battery"))
	await _wait(2.5)
	await _shot("hud2")
	var ws := {"build": "build_menu", "inventory": "inventory_panel", "quests": "journal_panel", "map": "map_panel", "help": "help_panel"}
	for act in ws:
		w.hud.press_action(act)
		await _wait(1.2)
		await _shot(ws[act])
		w.hud.close_window()
		await _wait(0.3)
	var b = w.colony.place("workshop", w.player.global_position + Vector3(8, 0, 0), 0.0, true)
	await _wait(0.5)
	w.hud.open_station(b)
	await _wait(1.0)
	await _shot("station")
	w.hud.close_window()
	for k in 3:
		w.on_upgrade("robot", null)
	await _wait(1.0)
	w.hud.press_action("companions")
	await _wait(1.0)
	await _shot("companions")
	w.hud.close_window()
	w.hud.press_action("pause")
	await _wait(1.0)
	await _shot("pause")
	w.hud.close_window()
	w.hud.build_ctrl.start("solar")
	await _wait(1.0)
	await _shot("placing")
	w.hud.build_ctrl.cancel()
	Events.request_travel.emit("__menu__")
	await _wait(4.0)
	await _shot("menu")
	OS.kill(OS.get_process_id())
