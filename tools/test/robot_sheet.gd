extends Node
## Hoja de robots: los nueve en fila haciendo una animación. Para revisar aspectos y clips.
##   godot --path . -- --robots=/tmp/hoja:quieto,correr,saludo[:riko,kobalt]
## (main.gd la carga con --robots=)

func correr(arg: String) -> void:
	var p := arg.split(":")
	var ids: PackedStringArray = p[2].split(",") if p.size() > 2 else PackedStringArray(["riko", "brisa", "kobalt", "pixel", "orbita", "musgo", "chatarra", "vigia", "lira"])
	var raiz := Node3D.new()
	add_child(raiz)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("5d7a5a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("b8c8d8")
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true
	raiz.add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-45, 150, 0)
	sol.light_energy = 1.3
	sol.shadow_enabled = true
	raiz.add_child(sol)
	var suelo := MeshInstance3D.new()
	suelo.mesh = PlaneMesh.new()
	suelo.mesh.size = Vector2(60, 20)
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color("6f8a5c")
	suelo.material_override = ms
	raiz.add_child(suelo)
	var rigs: Array[RobotRig] = []
	var faenas: Array[RobotFaena] = []
	var ancho := 2.1
	for i in ids.size():
		var r := RobotRig.crear(ids[i])
		r.position = Vector3((i - (ids.size() - 1) / 2.0) * ancho, 0, 0)
		r.rotation.y = -PI / 2.0 + 0.45   # hacia la cámara, algo de lado
		raiz.add_child(r)
		r.gestos = false
		rigs.append(r)
		var f := RobotFaena.crear(r)
		r.add_child(f)
		faenas.append(f)
	var cam := Camera3D.new()
	cam.fov = 28.0
	raiz.add_child(cam)
	var d := maxf(ids.size() * ancho * 0.62, 4.0) / tan(deg_to_rad(14.0)) * 9.0 / 16.0
	cam.look_at_from_position(Vector3(0, 1.1 + d * 0.22, d), Vector3(0, 1.05, 0))
	cam.current = true
	for clip in p[1].split(","):
		for i in rigs.size():
			var r := rigs[i]
			faenas[i].parar()
			r.soltar()
			if clip in ["picar", "segar"]:   # con la herramienta en la mano y algo delante
				var p_cosa := r.global_position + r.global_transform.basis.x * 1.7
				faenas[i].trabajar({"k": "rock" if clip == "picar" else "bush", "p": p_cosa, "s": 1.0}, 2.0)
				continue
			r.mover(0.0)
			if clip in ["andar", "trotar", "correr"]:
				r.mover(r.medidas.velocidad.get(clip, 2.0))
			elif clip in RobotRig.BUCLES:
				r.actuar(clip, true) if clip != "quieto" else null
			else:
				r.actuar(clip)
		await get_tree().create_timer(0.9).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [p[0], clip], 0.92)
		print("foto ", clip)
	OS.kill(OS.get_process_id())
