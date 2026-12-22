extends "res://tools/test/sys_test.gd"
## Capturas de «El cielo manda». En FRONDA: aviso, oleada, máquina apagada, trampa, balance, sonda y
## floración. Con --planet=ceniza, nacar o umbra, lo propio de cada uno.

var sky: Node
var beacon: Vector3

func run() -> void:
	Game.guide_state["act1"] = true
	sky = w.systems.get_system("sky")
	beacon = w.colony.find_one("beacon").global_position
	await until(func(): return w.pending.is_empty(), 10.0)
	Clock.day = 4
	match w.planet_id:
		"ceniza":
			await _ceniza()
		"nacar":
			await _nacar()
		"umbra":
			await _umbra()
		_:
			await _fronda()

func _ceniza() -> void:
	var f: Node = sky.fronts[1]
	await hour(8.0)
	f._count = f._hours()
	while f.next() != 0:      # la primera de la lista, a la vista de la baliza
		f._count += 1
	var v: Dictionary = f.vents[f.next()]
	for i in f.vents.size():
		if f.flat(f.vents[i].pos, beacon) < f.flat(v.pos, beacon):
			v = f.vents[i]
	var turn: int = f.vents.find(v)
	await build("geothermal", v.pos + Vector3(-9, 0, -9))
	var sun := await build("solar", v.pos + Vector3(10, 0, -5))
	await move(v.pos + Vector3(2, 0, 9))
	await seconds(1.5)
	await shot("c1_fumarola")
	f._erupt(turn)
	await seconds(0.9)
	await shot("c2_estallido")
	await seconds(3.5)
	await shot("c3_piedras")
	await move(sun.global_position + Vector3(-3, 0, 3))
	await seconds(2.0)
	await shot("c4_ceniza")
	w.hud.press_action("map")
	await seconds(1.0)
	await shot("c5_mapa")

func _nacar() -> void:
	var f: Node = sky.fronts[0]
	await hour(14.0)
	await build("pylon", beacon + Vector3(-15, 0, 0))
	await build("workshop", beacon + Vector3(-23, 0, 3))
	await build("harvester", beacon + Vector3(-20, 0, 12))
	await build("battery", beacon + Vector3(-13, 0, 9))
	await build("refinery", beacon + Vector3(-9, 0, -9))
	sky.tonight()["kind"] = "normal"
	sky.tonight()["side"] = 4
	await hour(15.0)
	await seconds(1.0)
	Game.power_stored = 1200.0
	await hour(17.8)
	await move(beacon + Vector3(-15, 0, 6))
	await until(func(): return f.down.size() >= 1, 14.0)
	await seconds(0.4)
	await shot("n1_rafaga")
	await until(func(): return f.gusts.is_empty(), 14.0)
	await seconds(2.5)
	await shot("n2_hielo")
	var s: Node = sky.fronts[1]
	await move(beacon + Vector3(0, 0, 40))
	await hour(20.0)
	await until(func(): return not s.slabs.is_empty(), 10.0)
	if not s.slabs.is_empty():
		await move(s.slabs[0].pos)
		await seconds(0.3)
		await move(s.slabs[1].pos)
		await seconds(0.3)
		await shot("n3_canta")
		while s.slabs.size() > s.step + 1:
			await move(s.slabs[s.step].pos)
			await seconds(0.25)
		await move(s.slabs[s.step].pos)
		await seconds(0.2)
		await shot("n4_almeja")

func _umbra() -> void:
	var f: Node = sky.fronts[0]
	Game.set_flag("planet_umbra")
	await hour(14.0)
	await build("pylon", beacon + Vector3(-15, 0, 0))
	var rod := await build("rod", beacon + Vector3(-15, 0, 7))
	await build("workshop", beacon + Vector3(-23, 0, 3))
	await build("battery", beacon + Vector3(-7, 0, 12))
	sky.tonight()["kind"] = "normal"
	await hour(15.0)
	await move(rod.global_position + Vector3(3, 0, 5))
	await seconds(1.5)
	await shot("u1_pararrayos")
	Game.power_stored = 300.0
	await hour(17.8)
	await until(func(): return f.aimed.size() >= 1, 14.0)
	await seconds(1.6)
	await shot("u2_aro")
	var n: int = sky.tonight().caught
	await until(func(): return sky.tonight().caught > n, 12.0)
	await frames(1)
	await shot("u3_rayo", 2)
	var spot := {}
	for key in w.chunks:
		for t in w.chunks[key].things:
			if t.k == "exotic" and (spot.is_empty() or t.p.distance_to(beacon) < spot.p.distance_to(beacon)):
				spot = t
	if not spot.is_empty():
		await move(spot.p + Vector3(3, 0, 4))
		f._charge(spot.p)
		await seconds(1.2)
		await shot("u4_cristales")

func _fronda() -> void:
	await hour(14.5)
	await build("workshop", beacon + Vector3(9, 0, 2))
	await build("pylon", beacon + Vector3(-15, 0, 0))
	var ref := await build("refinery", beacon + Vector3(-23, 0, 3))
	await build("harvester", beacon + Vector3(1, 0, 11))
	var bat := await build("battery", beacon + Vector3(5, 0, -9))
	await build("solar", beacon + Vector3(-6, 0, -8))
	var lamp := await build("lamp", bat.global_position + Vector3(4, 0, 1))
	var post := await build("lamp", ref.global_position + Vector3(4, 0, 7))
	give({"crystal": 4, "sap": 8})
	Game.set_flag("part_hull_panel")
	sky.tonight()["kind"] = "hard"
	sky.tonight()["side"] = 4
	sky.tonight()["side2"] = 7
	await hour(15.0)
	await move(beacon + Vector3(-13, 0, 4))
	await seconds(2.5)
	await shot("1_aviso")
	w.hud.press_action("map")
	await seconds(1.0)
	await shot("2_mapa")
	w.hud.close_window()
	Game.power_stored = 1200.0
	await hour(17.8)
	await until(func(): return sky.fronts[0].stuck.size() >= 2, 25.0)
	await seconds(1.5)
	await shot("3_pegadas")
	await move(ref.global_position + Vector3(3.5, 0, 3.0))
	await seconds(1.0)
	w.player.pulse()
	await seconds(0.25)
	await shot("4_pulso")
	post.set_mode("trap")
	await hour(19.1)
	await move(post.global_position + Vector3(-3, 0, 3))
	await until(func(): return sky.fronts[0].sparks().any(func(s): return s.global_position.distance_to(post.global_position) < 7.0), 25.0)
	await shot("5_trampa")
	await until(func(): return sky.tonight().caught > 0, 12.0)
	await seconds(0.15)
	await shot("6_caza")
	await hour(22.96)
	await until(func(): return Clock.phase == "blue", 8.0)
	await seconds(1.6)
	await shot("7_balance")
	await hour(7.2)
	await seconds(1.0)
	sky.happen._drop()
	sky.happen._close_bloom()
	sky.happen._drop_probe()
	await move(sky.happen._to + Vector3(-5, 0, 5))
	await seconds(4.4)
	await shot("8_cae")
	await seconds(1.6)
	await shot("9_sonda")
	sky.happen._drop()
	sky.happen._open_bloom()
	await seconds(3.0)
	await move(sky.happen.flowers[0].pos + Vector3(-2.2, 0, 3.4))
	await seconds(2.0)
	await shot("10_floracion")
	await hour(18.0)
	await move(beacon + Vector3(3, 0, 3))
	w.hud.open_station(w.colony.find_one("beacon"))
	await seconds(1.0)
	await shot("11_baliza")
