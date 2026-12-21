extends SceneTree
## Fotografía las 8 piezas de la nave dentro del planeta, con el robot al lado como escala.
## Uso (vale xvfb):  godot --path . -s tools/test/part_shots.gd -- --autostart --out=/tmp/piezas [--at=13] [--only=wing,reactor] [--dist=52] [--seed=1234]

var out := "/tmp/piezas"
var at := 13.0
var dist := 52.0
var only := PackedStringArray()

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			at = float(a.substr(5))
		elif a.begins_with("--dist="):
			dist = float(a.substr(7))
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	_run.call_deferred()

func _run() -> void:
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(1.0).timeout
	var game: Node = root.get_node("Game")
	var clock: Node = root.get_node("Clock")
	var w: Node = game.world
	clock.paused = true
	clock.hour = at
	w.hud.visible = false
	for f in w.features:
		if f.kind != "part" or (only.size() > 0 and not f.part in only):
			continue
		# El robot se queda a unos pasos, del lado de la cámara
		var side := Vector2(4.6, 4.6)
		var p := Vector3(f.pos.x + side.x, 0, f.pos.y + side.y)
		w.player.global_position = p
		var key: Vector2i = w.chunk_of(p)
		var ready := false
		while not ready:
			await process_frame
			ready = true
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					ready = ready and w.chunks.has(key + Vector2i(dx, dz))
		w.camera_rig.distance_target = dist
		w.camera_rig.distance = dist
		w.camera_rig.snap()
		await create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s_%s.jpg" % [out, f.part], 0.9)
		print("captura ", f.part)
	OS.kill(OS.get_process_id())
