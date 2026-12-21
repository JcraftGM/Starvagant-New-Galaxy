extends Node
## Capturas de los gráficos del mundo, siempre desde los mismos sitios y horas, sin interfaz.
## Uso: godot --path . -- --planet=fronda --gfxshots=/tmp/gfx/f [--spots=landing,water,...] [--hours=3,8,13,20] [--zoom=52] [--quality=0..3]
## Sitios: landing (aterrizaje), water (orilla) y el nombre de cualquier bioma del planeta.

var base := "/tmp/gfx"
var spots := PackedStringArray()
var hours := PackedStringArray(["3"])
var zoom := 52.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gfxshots="):
			base = a.substr(11)
		elif a.begins_with("--spots="):
			spots = a.substr(8).split(",")
		elif a.begins_with("--hours="):
			hours = a.substr(8).split(",")
		elif a.begins_with("--zoom="):
			zoom = float(a.substr(7))
		elif a.begins_with("--quality="):
			Loc.settings.set_value("video", "quality", int(a.substr(10)))      # solo en memoria
	_run()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _find(w: Node, name: String) -> Vector2:
	var gen = w.gen
	if name == "landing":
		return gen.landing + Vector2(4, 6)
	var best: Vector2 = gen.landing
	for ring in range(4, 46):
		for k in 24:
			var a := k * TAU / 24.0 + ring * 0.13
			var p: Vector2 = gen.landing + Vector2(cos(a), sin(a)) * ring * 9.0
			if absf(p.x) > gen.half - 80.0 or absf(p.y) > gen.half - 80.0:
				continue
			var h: float = gen.height(p.x, p.y)
			if name == "water":
				if h > gen.water + 0.3 and h < gen.water + 2.5:
					var wet := 0
					for q in 12:
						if gen.height(p.x + cos(q * TAU / 12.0) * 14.0, p.y + sin(q * TAU / 12.0) * 14.0) < gen.water - 0.2:
							wet += 1
					if wet >= 4:
						return p
			elif h > gen.water + 0.8 and gen.biome(p.x, p.y, h) == name:
				var same := 0
				for q in 12:
					var x: float = p.x + cos(q * TAU / 12.0) * 16.0
					var z: float = p.y + sin(q * TAU / 12.0) * 16.0
					if gen.biome(x, z) == name:
						same += 1
				if same >= 10:
					return p
	return best

func _run() -> void:
	await _frames(3)
	var w: Node = Game.world
	Clock.paused = true
	w.hud.visible = false
	w.camera_rig.distance_target = zoom
	w.camera_rig.distance = zoom
	if spots.is_empty():
		spots = PackedStringArray(["landing", "water"])
		for b in w.gen.biome_names:
			if b != w.gen.landing_biome:
				spots.append(b)
	for s in spots:
		var p := _find(w, s)
		var pos: Vector3 = w.resolve_collision(Vector3(p.x, 0, p.y), 0.6)
		pos.y = w.gen.height(pos.x, pos.z)
		w.player.global_position = pos
		w.camera_rig.snap()
		# Espera a que estén los 25 chunks de alrededor (sin dibujar 3D, para ir rápido)
		get_viewport().disable_3d = true
		var tries := 0
		while tries < 400:
			await get_tree().process_frame
			tries += 1
			if w.pending.is_empty() and w.chunks.size() >= 20:
				break
		get_viewport().disable_3d = false
		for h in hours:
			Clock.hour = float(h)
			Clock.phase = Clock.phase_at(Clock.hour)
			w.camera_rig.snap()
			await _frames(5)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s_%s_%s.jpg" % [base, s, h], 0.9)
			print("[gfx] %s %s h=%s dibujos=%d primitivas=%d cpu=%.1f ms" % [w.planet_id, s, h,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	# Leer el viewport deja colgado el cierre normal con el renderizador por software.
	OS.kill(OS.get_process_id())
