extends "res://tools/test/sys_test.gd"
## Capturas con todas las mecánicas a la vez, para ver que sus filas, botones y avisos caben.
##   godot --path . -- --sistema=juntas_fotos --fotos=/tmp/fotos/ [--lang=es]

func run() -> void:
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
	Clock.day = 4
	Game.set_duty("brisa", "follow")
	await hour(7.0)
	await seconds(6.0)
	await _photo("convergencia")
	await hour(15.0)
	await seconds(4.0)
	await _photo("aviso_noche")
	for act in ["map", "companions", "inventory", "routes", "song", "help"]:
		w.hud.press_action(act)
		await seconds(1.0)
		await _photo("v_" + act)
		w.hud.close_window()
		await seconds(0.3)
	await hour(20.0)
	await seconds(8.0)
	await _photo("noche")

func _photo(what: String) -> void:
	get_tree().root.disable_3d = false
	await frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(photos + what + ".jpg", 0.88)
	print("[fotos] ", what)
	get_tree().root.disable_3d = true
