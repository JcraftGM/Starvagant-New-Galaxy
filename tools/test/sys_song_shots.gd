extends "res://tools/test/sys_test.gd"
## Capturas de la canción (no comprueba nada): la pantalla de composición, el cuaderno, la escena
## con uno, tres y ocho músicos, y el final. Necesita pantalla (o xvfb y lavapipe):
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --fixed-fps 12 -- --sistema=song_shots --out=/tmp/x --only=panel,stage8

var out := "/tmp/song"
var only := []
var s: Node
var _usec := 0

func _process(delta: float) -> void:
	_usec += int(delta * 1e6)

## Adelanta la música sin dibujar los fotogramas de en medio.
func jump(secs: float) -> void:
	_usec += int(secs * 1e6)

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
		if a.begins_with("--lang="):
			Loc.set_lang(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().disable_3d = true
	s = w.systems.get_system("song")
	s.player.clock = func(): return _usec
	Game.guide_state["act1"] = false
	Game.guide_state["mode"] = "off"
	w.hud.tutorial.set_process(false)
	for p in s.cfg.phrases:
		if p.id.begins_with("fronda"):
			Game.echoes.append("echo_" + p.id)
	await hour(19.0)
	await seconds(1.0)
	await move(s._spot + Vector3(1.4, 0, 1.2))
	await seconds(0.6)
	if want("prompt"):
		await shot("prompt")
	if want("panel1"):
		s.open()
		await seconds(0.4)
		s.world.hud.window._pick_phrase("fronda_1")
		s.world.hud.window._pick_phrase("fronda_4")
		await seconds(2.0)
		await shot("panel1")
		w.hud.close_window()
	if want("stage1"):
		s.state.erase("sung")
		s.sing(_mix(["fronda_1", "fronda_3", "fronda_6", "fronda_7"], [[], [], [], []]))
		await seconds(1.6)
		jump(17.0)
		await seconds(2.5)
		await shot("stage1")
		await done()
	for i in 8:
		w._create_robot()
	await frames(5)
	for p in s.cfg.phrases:
		if not "echo_" + p.id in Game.echoes:
			Game.echoes.append("echo_" + p.id)
	w.hud._dialog_queue.clear()
	w.hud.dialog.visible = false
	if want("stage3"):
		s.sing(_mix(["fronda_1", "fronda_3", "ceniza_3", "fronda_7"], [["brisa"], ["kobalt"], ["pixel"], []]))
		await seconds(1.6)
		jump(20.0)
		await seconds(2.5)
		await shot("stage3")
		await done()
	if want("panel"):
		Clock.day += 1
		s.open()
		var p: Node = w.hud.window
		p.mix = _mix(["ceniza_1", "nacar_2", "umbra_5", ""], [["brisa", "musgo"], ["kobalt"], [], []])
		p.slot = 3
		p._changed()
		await seconds(3.0)
		await shot("panel")
		p._pick_phrase("fronda_9")
		await seconds(1.0)
		await shot("panel_full")
		w.hud.close_window()
	if want("stage8"):
		s.state.erase("sung")
		s.sing(_mix(["fronda_1", "ceniza_4", "nacar_2", "umbra_6"], [["brisa", "musgo"], ["kobalt", "orbita"], ["chatarra", "lira"], ["pixel", "vigia"]]))
		await seconds(1.6)
		jump(6.0)
		await seconds(2.5)
		await shot("stage8_a")
		jump(17.0)
		await seconds(2.5)
		await shot("stage8_b")
		if want("close"):
			for r in s.stage.cast:
				await close(r)
		if want("hands"):
			for r in s.stage.cast:
				await hands(r)
		await done()
		await seconds(1.0)
		await shot("after")
	if want("book"):
		for m in ["planet:fronda", "color:blue", "pair:brisa+musgo"]:
			s.state.get_or_add("found", {})[m] = s.last_mix()
		s.open(1)
		await seconds(0.6)
		await shot("book")
		w.hud.close_window()
	if want("beacon"):
		w.hud.open_station(w.colony.find_one("beacon"))
		await seconds(0.6)
		await shot("beacon")
	if only.any(func(k): return k.begins_with("end")):
		await ending()
	OS.kill(OS.get_process_id())

## El final con la canción: la escena del nodo, el mensaje, la banda, los ecos y los créditos.
func ending() -> void:
	s.state["final"] = _mix(["fronda_1", "ceniza_4", "nacar_2", "umbra_6"], [["brisa", "musgo"], ["kobalt", "orbita"], ["chatarra", "lira"], ["pixel", "vigia"]])
	Events.request_travel.emit("__ending__")
	await seconds(3.0)
	var cine: Node = get_parent().current
	var e: SongEnding = cine._song
	if want("end1"):
		await shot("end1_a")
	await until(func(): return e.until(4) <= 0.0, 60.0)
	await seconds(3.0)
	if want("end1"):
		await shot("end1_b")
	cine._skip = true
	await seconds(3.0)
	if want("end2"):
		await shot("end2_mensaje")
	cine._skip = true
	await seconds(12.0)
	if want("end3"):
		await shot("end3_banda")
	await until(func(): return e.left(SongEnding.ECHO_BAR) <= 0.0, 60.0)
	await seconds(4.0)
	if want("end4"):
		await shot("end4_ecos")
	cine._skip = true
	await seconds(2.0)
	if want("end5"):
		await shot("end5_creditos")

func want(k: String) -> bool:
	return only.is_empty() or k in only

func done() -> void:
	s.stage._close()
	await until(func(): return s.stage == null, 5.0)
	await seconds(0.8)

func close(r: String) -> void:
	var c: Dictionary = s.stage.cast[r]
	var cam: Node = w.camera_rig
	var eye := Node3D.new()
	w.add_child(eye)
	eye.global_position = c.node.global_position + Vector3.UP * 1.05
	var t: Node = cam.target
	cam.target = eye
	cam.distance = 8.0
	cam.distance_target = 8.0
	cam.pitch = -14.0
	cam._pitch_extra = 0.0
	cam.snap()
	await seconds(0.3)
	await shot("close_" + r)
	cam.target = t

## De frente y de lado, para comprobar que las manos llegan al instrumento.
func hands(r: String) -> void:
	var rig: Node3D = s.stage.cast[r].rig
	var cam := Camera3D.new()
	cam.fov = 30.0
	w.add_child(cam)
	cam.make_current()
	for v in [["front", Vector3(0, 0.25, -1.0)], ["side", Vector3(0.95, 0.15, -0.3)]]:
		var eye: Vector3 = rig.global_position + Vector3.UP * 0.85
		cam.global_position = eye + rig.global_basis.orthonormalized() * v[1].normalized() * 4.6
		cam.look_at(eye)
		await shot("hands_%s_%s" % [r, v[0]])
	cam.queue_free()
	w.camera_rig.snap()

func _mix(p: Array, v: Array) -> Array:
	var o := []
	for i in 4:
		o.append({"p": p[i], "v": v[i]})
	return o

## El mundo solo se dibuja en los fotogramas que se guardan: por software cada uno tarda segundos.
func shot(n: String) -> void:
	get_viewport().disable_3d = false
	await frames(2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, n], 0.9)
	get_viewport().disable_3d = true
	print("foto ", n)
