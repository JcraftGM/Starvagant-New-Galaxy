extends SceneTree
## Fotografía los modelos 3D para los iconos de la interfaz (assets/icons/*.png).
## Uso (necesita pantalla, vale xvfb):  godot --path . -s tools/icons/render_icons.gd

const SIZE := 160

func _initialize() -> void:
	_run.call_deferred()

func _jobs() -> Array:
	var jobs := []
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	for id in items:
		jobs.append(["item_" + id, "items/item_" + id, 1.0])
	var blds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings.json"))
	for id in blds:
		jobs.append(["bld_" + id, blds[id].model, 1.0])
	for p in ["ai_core", "hull_panel", "reactor", "antenna", "landing_gear", "heat_shield", "wing", "jump_engine"]:
		jobs.append(["part_" + p, "part_" + p, 1.0])
	for s in ["ship_errante", "ship_vagabundo", "ship_semilla", "ship_grulla", "ship_faro"]:
		jobs.append([s, s, 1.0])
	jobs.append(["eco_post", "post_open", 1.0])
	jobs.append(["robot", "original/robots/riko", 1.0])
	for r in ["riko", "brisa", "kobalt", "pixel", "orbita", "musgo", "chatarra", "vigia", "lira"]:
		jobs.append(["robot_" + r, "original/robots/" + r, 1.0])
	jobs.append(["rover", "rover", 1.0])
	# Solo algunos:  -- robot rover
	var solo := OS.get_cmdline_user_args()
	if not solo.is_empty():
		jobs = jobs.filter(func(j: Array) -> bool: return j[0] in solo or j[0].split("_")[0] in solo)
	return jobs

func _run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.7)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.4
	sun.light_color = Color("fff2e6")
	vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_energy = 0.7
	rim.light_color = Color("9ad8ff")
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var holder := Node3D.new()
	vp.add_child(holder)
	DirAccess.make_dir_recursive_absolute("res://assets/icons")
	# Sin corte de copas en las fotos
	RenderingServer.global_shader_parameter_set("player_view_pos", Vector3(0, 0, 1000))
	RenderingServer.global_shader_parameter_set("canopy_fade", 0.0)
	RenderingServer.global_shader_parameter_set("night_glow", 0.4)
	var blds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings.json"))
	for job in _jobs():
		for c in holder.get_children():
			c.free()
		var node: Node3D
		var path := "res://assets/models/%s.glb" % job[1]
		if not ResourceLoader.exists(path):
			print("falta ", path)
			continue
		var es_robot: bool = job[1].begins_with("original/robots/")
		if es_robot:
			var rig := RobotRig.crear(job[1].get_file())
			rig.gestos = false
			node = rig
		elif job[1] == "rover":
			node = Models.scene(job[1])
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = Models.building_afloat(job[1]) if job[1].begins_with("bld_") else Models.mesh(job[1])
			node = mi
			var spin: MeshInstance3D = Models.spin_part(blds.get(job[0].trim_prefix("bld_"), {}))
			if spin:
				mi.add_child(spin)
		holder.add_child(node)
		var aabb := _aabb(node)
		var center := aabb.get_center()
		var radius := aabb.size.length() * 0.5
		cam.size = radius * 2.0 * 0.92
		var dir := Vector3(1.0, 0.85, 1.25).normalized()
		cam.position = center + dir * (radius * 4.0)
		cam.look_at(center)
		cam.near = 0.05
		cam.far = radius * 10.0
		if es_robot:
			node.rotation.y = -0.45
			if job[0] != "robot":   # retrato: cabeza y hombros
				var cab: Vector3 = (node as RobotRig).hueso_global("cabeza")
				center = cab + Vector3(0, 0.02, 0)
				cam.size = 1.35
				dir = Vector3(1.0, 0.18, 0.75).normalized()
			else:
				dir = Vector3(1.0, 0.35, 0.95).normalized()
			cam.position = center + dir * 8.0
			cam.look_at(center)
			cam.far = 30.0
		for i in (30 if es_robot else 4):
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png("res://assets/icons/%s.png" % job[0])
		print("icono ", job[0])
	OS.kill(OS.get_process_id())

func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for c in [n] + n.find_children("*", "MeshInstance3D", true, false):
		if c is MeshInstance3D and c.mesh:
			var a: AABB = (c as MeshInstance3D).global_transform * c.mesh.get_aabb()
			if first:
				out = a
				first = false
			else:
				out = out.merge(a)
	return out
