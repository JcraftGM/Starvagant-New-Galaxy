extends SceneTree
## Coloca edificios en el planeta, con energía, y los fotografía con el robot al lado como escala.
## Uso (vale xvfb):  godot --path . -s tools/test/building_shots.gd -- --autostart --out=/tmp/edif
##   [--planet=ceniza] [--ids=beacon,solar] [--at=13,1] [--dist=30] [--group] [--gap=1.5]
## Con --group hace una sola foto de todos juntos por cada hora; si no, una por edificio.

var out := "/tmp/edif"
var ids := PackedStringArray()
var hours := [13.0]
var dist := 30.0
var gap := 1.5
var group := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--ids="):
			ids = a.substr(6).split(",")
		elif a.begins_with("--at="):
			hours = Array(a.substr(5).split(",")).map(func(s: String) -> float: return float(s))
		elif a.begins_with("--dist="):
			dist = float(a.substr(7))
		elif a.begins_with("--gap="):
			gap = float(a.substr(6))
		elif a == "--group":
			group = true
	_run.call_deferred()

func _run() -> void:
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(1.0).timeout
	var game: Node = root.get_node("Game")
	var clock: Node = root.get_node("Clock")
	var w: Node = game.world
	clock.paused = true
	clock.hour = hours[0]
	w.hud.visible = false
	var col: Node = w.colony
	if ids.is_empty():
		ids = PackedStringArray(root.get_node("Data").buildings.keys())
	var home := Vector3(w.gen.landing.x, 0, w.gen.landing.y)
	var placed := {}
	for b in col.buildings:
		b.def = b.def.duplicate()
		b.def["grid_range"] = 500.0
		placed[b.id] = b
	for id in ids:
		if placed.has(id):
			continue
		var r: float = root.get_node("Data").building(id).radius
		var best := home
		var found := false
		# Espiral alrededor del aterrizaje hasta dar con un sitio llano y libre
		for i in range(1, 1600):
			var ang := i * 0.35
			var rad := 3.0 + i * 0.07
			var p := home + Vector3(cos(ang), 0, sin(ang)) * rad
			var ok := true
			for b in col.buildings:
				ok = ok and Vector2(b.global_position.x - p.x, b.global_position.z - p.z).length() > b.radius + r + gap
			if not ok:
				continue
			for f in w.features:      # lejos de piezas, ruinas y otros hallazgos
				ok = ok and Vector2(f.pos.x - p.x, f.pos.y - p.z).length() > r + 11.0
			if not ok:
				continue
			var h0: float = w.height_at(p.x, p.z)
			for k in 8:
				var h: float = w.height_at(p.x + cos(k * TAU / 8) * r, p.z + sin(k * TAU / 8) * r)
				ok = ok and absf(h - h0) < maxf(0.8, r * 0.4) and h > w.gen.water + 0.1
			if ok:
				best = p
				found = true
				break
		if not found:
			print("sin sitio para ", id)
			continue
		placed[id] = col.place(id, best, 0.0, true)
	game.power_stored = 1.0e6
	if group:
		# El robot, delante de todos para no tapar ninguno
		var front := 0.0
		for b in col.buildings:
			var d: Vector3 = b.global_position - home
			front = maxf(front, (d.x + d.z) * 0.5 + b.radius * 0.7)
		w.player.global_position = home + Vector3(front + 0.6, 0, front + 0.6)
		await _wait_chunks(w)
		for h in hours:
			clock.hour = h
			await _shot(w, "%s_%d" % [out, int(h)])
	else:
		for id in ids:
			if not placed.has(id):
				continue
			var b: Node = placed[id]
			var p: Vector3 = b.global_position + Vector3(1, 0, 1) * (b.radius * 0.72 + 0.9)
			p.y = w.height_at(p.x, p.z)
			w.player.global_position = p
			await _wait_chunks(w)
			for h in hours:
				clock.hour = h
				await _shot(w, "%s_%s_%d" % [out, id, int(h)])
	OS.kill(OS.get_process_id())

func _wait_chunks(w: Node) -> void:
	var key: Vector2i = w.chunk_of(w.player.global_position)
	var ready := false
	while not ready:
		await process_frame
		ready = true
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				ready = ready and w.chunks.has(key + Vector2i(dx, dz))
	# Lo que creció después de colocar los edificios
	for b in w.colony.buildings:
		w.clear_area(b.global_position, b.radius + 0.6)

func _shot(w: Node, path: String) -> void:
	w.camera_rig.distance_target = dist
	w.camera_rig.distance = dist
	w.camera_rig.snap()
	await create_timer(1.2).timeout
	if group:       # centra la foto en la colonia, no en el robot
		var mid := Vector3.ZERO
		for b in w.colony.buildings:
			mid += b.global_position / w.colony.buildings.size()
		w.camera_rig.process_mode = Node.PROCESS_MODE_DISABLED
		var cam: Camera3D = root.get_viewport().get_camera_3d()
		RenderingServer.global_shader_parameter_set("canopy_fade", 0.0001)   # sin recorte
		cam.global_position += mid + Vector3.UP * 2.5 - w.player.global_position
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(path + ".jpg", 0.9)
	w.camera_rig.process_mode = Node.PROCESS_MODE_INHERIT
	print("captura ", path)
