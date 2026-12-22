extends "res://tools/test/sys_test.gd"
## Capturas con todas las mecánicas a la vez, para ver que sus filas, botones y avisos caben.
##   godot --path . -- --sistema=juntas_fotos --fotos=/tmp/fotos/ [--lang=es]

var langs := ["es", "ja", "pt"]

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--langs="):
			langs = Array(a.substr(8).split(","))
	DirAccess.make_dir_recursive_absolute(photos)
	Game.guide_state["act1"] = true
	for f in ["radar", "depot", "unlock_ceniza", "unlock_nacar", "unlock_umbra", "game_completed"]:
		Game.set_flag(f)
	for id in Data.items:
		Game.add_item(id, 60, null, true)
	for k in 8:
		w._create_robot()
	var at: Vector3 = w.player.global_position
	for id in ["workshop", "solar", "battery", "lamp", "refinery", "robot_factory"]:
		await build(id, at + Vector3(12, 0, 4))
	Game.set_flag("planet_ceniza")
	Game.apply_upgrade("lantern")
	for q in Data.quests.main.fronda:
		if q.get("act1", false) and not Quests.is_done(q.id):
			Game.quest_state.done.append(q.id)
	var light: Node = w.systems.get_system("light")
	light.state.flasks = ["blue", "pink", ""]
	Clock.day = 4
	Game.set_duty("brisa", "follow")
	var routes: Node = w.systems.get_system("routes")
	for ship in routes.ready_ships():
		for z in routes.cfg.zones:
			if routes.send(ship, "kobalt" if ship == routes.ships()[0] else "orbita", z.id, 6):
				break
	Game.apply_upgrade("rover")
	for lang in langs:
		# Con el menú de pausa abierto, como al cambiarlo jugando
		w.hud.open_window(preload("res://scripts/ui/pause_menu.gd").new())
		Loc.set_lang(lang)
		await frames(20)
		await _photo(lang + "_pausa")
		w.hud.close_window()
		await hour(7.0)
		await seconds(4.0)
		await _photo(lang + "_convergencia")
		await hour(15.0)
		await seconds(3.0)
		await _photo(lang + "_aviso_noche")
		var windows := {"rutas": routes.open_panel, "cancion": w.systems.get_system("song").open,
			"puesto": w.systems.get_system("economy").open_trade}
		for win in windows:
			windows[win].call()
			await seconds(0.8)
			await _photo("%s_v_%s" % [lang, win])
			w.hud.close_window()
			await seconds(0.3)
		await hour(20.0)
		await seconds(5.0)
		await _photo(lang + "_noche")
		Clock.day += 1

func _photo(what: String) -> void:
	get_tree().root.disable_3d = false
	await frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(photos + what + ".jpg", 0.88)
	print("[fotos] ", what)
	get_tree().root.disable_3d = true
