extends Node
## Foto de modelos sueltos en fila: --modelos=/tmp/hoja:ship_errante,rover,echo_stone
func correr(arg: String) -> void:
	var p := arg.split(":")
	var raiz := Node3D.new()
	add_child(raiz)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("4a5a66")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("b8c8d8")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true
	raiz.add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-45, 150, 0)
	sol.light_energy = 1.3
	raiz.add_child(sol)
	RenderingServer.global_shader_parameter_set("player_view_pos", Vector3(0, 0, -500))
	RenderingServer.global_shader_parameter_set("canopy_fade", 0.0)
	var x := 0.0
	var alto := 0.0
	for n in p[1].split(","):
		var a := Models.aabb(n)
		var mi := MeshInstance3D.new()
		mi.mesh = Models.mesh(n)
		mi.rotation.y = -0.6
		x += a.size.x * 0.5 + 0.6
		mi.position = Vector3(x, 0, 0)
		x += a.size.x * 0.5 + 0.6
		alto = maxf(alto, a.end.y)
		raiz.add_child(mi)
	var cam := Camera3D.new()
	cam.fov = 28.0
	raiz.add_child(cam)
	var d := maxf(x * 0.55 / (tan(deg_to_rad(14.0)) * 16.0 / 9.0), alto * 2.6)
	cam.look_at_from_position(Vector3(x * 0.5, alto * 0.5 + d * 0.4, d * 0.95), Vector3(x * 0.5, alto * 0.4, 0))
	cam.current = true
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(p[0] + ".jpg", 0.92)
	OS.kill(OS.get_process_id())
