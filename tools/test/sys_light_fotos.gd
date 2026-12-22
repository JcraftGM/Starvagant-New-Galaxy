extends "res://tools/test/sys_light.gd"
## Capturas de la luz capturada: llenar un frasco y lo que hace cada luz.

func run() -> void:
	Game.guide_state["act1"] = true
	light = w.systems.get_system("light")
	sky = w.systems.get_system("sky")
	beacon = w.colony.find_one("beacon").global_position
	Game.apply_upgrade("lantern")
	Clock.day = 3
	w._hazard_t = 9999.0
	w.camera_rig.distance_target = 24.0
	w.camera_rig.distance = 24.0
	light.state.flasks = ["blue", "", "mixed"]
	light.state.sel = 1
	await move(beacon + Vector3(6, 0, 9))
	await hour(12.5)
	await seconds(1.0)
	press("light_store")
	await seconds(1.5)
	await shot("1_llenar")
	await until(func(): return w.player.acting.is_empty(), 3.0)
	# una flor cerrada, de noche casi: la indicación y el momento de soltar
	await hour(5.0)
	var t := _find("flower")
	await _go(t)
	light.state.flasks = ["blue", "pink", "mixed"]
	light.state.sel = 1
	await _load("pink", t.thing.p)
	await seconds(0.6)
	await shot("2_flor")
	press("light_use")
	await seconds(0.72)
	await shot("3_flor_abierta")
	# panel de noche
	await hour(18.5)
	await seconds(1.0)
	var sun := await build("solar", beacon + Vector3(11, 0, 4))
	var ref := await build("refinery", beacon + Vector3(-3, 0, 13))
	await _beside(sun)
	await _load("blue", sun.global_position)
	await _hold("light_use")
	await _beside(ref)
	await _load("mixed", ref.global_position)
	await _hold("light_use")
	await move(beacon + Vector3(4, 0, 9))
	await seconds(1.5)
	await shot("4_maquinas")
	# chispas
	var p: Vector3 = w.player.global_position + Vector3(-18, 0, 22)
	await move(p)
	for i in 5:
		_spark(w.player.global_position + Vector3(cos(i * 1.3), 0, sin(i * 1.3)) * 9.0)
	await _load("blue", w.player.global_position + Vector3(6, 0, 0))
	await _hold("light_use")
	await seconds(1.0)
	await shot("5_frenar")
	await _load("mixed", w.player.global_position + Vector3(6, 0, 0))
	light.goal = {}
	light._call_ally("mixed")
	await seconds(1.5)
	await _load("night", w.player.global_position + Vector3(6, 0, 0))
	await _hold("light_use")
	await seconds(1.0)
	await shot("6_amiga_y_escondite")
