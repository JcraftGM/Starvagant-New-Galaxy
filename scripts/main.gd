extends Node
## Flujo del juego: menú → intro → planeta → viajes → final.

var current: Node = null
var menu_layer: CanvasLayer

func _ready() -> void:
	get_tree().root.theme = UiTheme.theme()
	GfxQuality.apply(get_viewport())
	if Loc.get_setting("video", "fullscreen", false):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	Events.request_travel.connect(_on_travel)
	var args := OS.get_cmdline_user_args()
	_debug_args(args)
	if "--smoke" in args and ResourceLoader.exists("res://tools/test/smoke.gd"):
		add_child(load("res://tools/test/smoke.gd").new())
	var auto := "--autostart" in args or "--smoke" in args
	var semilla := 1234
	for a in args:
		if a.begins_with("--modelos=") and ResourceLoader.exists("res://tools/test/model_sheet.gd"):
			var hoja_m: Node = load("res://tools/test/model_sheet.gd").new()
			add_child(hoja_m)
			hoja_m.correr(a.trim_prefix("--modelos="))
			return
		if a.begins_with("--robots=") and ResourceLoader.exists("res://tools/test/robot_sheet.gd"):
			var hoja: Node = load("res://tools/test/robot_sheet.gd").new()
			add_child(hoja)
			hoja.correr(a.trim_prefix("--robots="))
			return
		if a.begins_with("--uishots=") and ResourceLoader.exists("res://tools/test/ui_shots.gd"):
			add_child(load("res://tools/test/ui_shots.gd").new())
			auto = true
		if a.begins_with("--gfxshots=") and ResourceLoader.exists("res://tools/test/gfx_shots.gd"):
			add_child(load("res://tools/test/gfx_shots.gd").new())
			auto = true
		if a.begins_with("--acciones=") and ResourceLoader.exists("res://tools/test/action_shots.gd"):
			add_child(load("res://tools/test/action_shots.gd").new())
			auto = true
		if a.begins_with("--tutoshots=") and ResourceLoader.exists("res://tools/test/tutorial_shots.gd"):
			add_child(load("res://tools/test/tutorial_shots.gd").new())
			auto = true
		if a == "--tutocheck" and ResourceLoader.exists("res://tools/test/tutorial_check.gd"):
			add_child(load("res://tools/test/tutorial_check.gd").new())
			auto = true
		if a.begins_with("--jugador=") and ResourceLoader.exists("res://tools/test/tutorial_bot.gd"):
			add_child(load("res://tools/test/tutorial_bot.gd").new())
			auto = true
		if a.begins_with("--sistema="):      # prueba de una mecánica: tools/test/sys_<id>.gd
			add_child(load("res://tools/test/sys_%s.gd" % a.trim_prefix("--sistema=")).new())
			auto = true
		if a.begins_with("--seed="):
			semilla = int(a.trim_prefix("--seed="))
	if auto:
		var pl := Game.planet_id
		Game.new_game(semilla)
		Game.planet_id = pl
		Game.intro_seen = true
		start_world()
		return
	show_menu()

func _clear() -> void:
	get_tree().paused = false
	if current:
		current.process_mode = Node.PROCESS_MODE_DISABLED      # lo que queda de fotograma ya no hay Game.world
		current.queue_free()
		current = null
	if menu_layer:
		menu_layer.queue_free()
		menu_layer = null
	Game.world = null

func show_menu() -> void:
	_clear()
	Clock.paused = true
	var bg := preload("res://scripts/cinematics/space_scene.gd").new()
	current = bg
	add_child(bg)
	Sfx.music("menu")
	Sfx.ambience("")
	menu_layer = preload("res://scripts/ui/main_menu.gd").new()
	add_child(menu_layer)
	menu_layer.new_game.connect(_on_new_game)
	menu_layer.continue_game.connect(_on_continue)

func _process(delta: float) -> void:
	# Cámara del menú: órbita lenta alrededor de FRONDA
	if menu_layer and current and current.get("camera"):
		var t := Time.get_ticks_msec() / 1000.0
		var f: Node3D = current.planets["fronda"]
		var cam: Camera3D = current.camera
		cam.position = f.position + Vector3(cos(t * 0.05) * 60.0, 12.0, sin(t * 0.05) * 60.0)
		cam.look_at(f.position + Vector3(-20, 0, 0))
		var ship: Node3D = current.ship
		ship.position = f.position + Vector3(cos(t * 0.2) * 24.0, 6.0 + sin(t * 0.5), sin(t * 0.2) * 24.0)
		ship.rotation.y = -t * 0.2

func _on_new_game(seed_v: int) -> void:
	Game.new_game(seed_v)
	_play_cinematic("intro", "", func():
		Game.intro_seen = true
		start_world())

func _on_continue() -> void:
	if Game.load_game(0):
		start_world()

func start_world() -> void:
	_clear()
	Clock.paused = false
	var w := preload("res://scripts/world/world.gd").new()
	w.name = "World"
	current = w
	add_child(w)

func _play_cinematic(kind: String, dest: String, done: Callable) -> void:
	_clear()
	Clock.paused = true
	var c := preload("res://scripts/cinematics/cinematic.gd").new()
	c.kind = kind
	c.dest = dest
	current = c
	add_child(c)
	c.finished.connect(done, CONNECT_ONE_SHOT)

func _on_travel(pid: String) -> void:
	match pid:
		"__menu__":
			show_menu()
		"__ending__":
			Game.save_game()
			_play_cinematic("ending", "", func():
				Game.set_flag("game_completed")
				Game.save_game()
				show_menu())
		_:
			Game.save_game()
			var from := Game.planet_id
			_play_cinematic("travel", pid, func():
				Game.planet_id = pid
				Game.save_game()
				start_world())


# ------------------------------------------------------------------ depuración (capturas automáticas)
func _debug_args(args: PackedStringArray) -> void:
	for a in args:
		if a.begins_with("--hour="):
			Clock.hour = float(a.substr(7))
		elif a.begins_with("--planet="):
			Game.planet_id = a.substr(9)
		elif a.begins_with("--shots="):
			# --shots=ruta_base:seg1,seg2,...[:hora1,hora2,...]
			var spec := a.substr(8).split(":")
			_shots(spec[0], spec[1].split(","), spec[2].split(",") if spec.size() > 2 else PackedStringArray())

func _shots(base: String, times: PackedStringArray, hours: PackedStringArray) -> void:
	var i := 0
	var elapsed := 0.0
	for t in times:
		var wait := float(t) - elapsed
		if i < hours.size():
			Clock.hour = float(hours[i])
		await get_tree().create_timer(maxf(wait, 0.01), true, false, true).timeout
		elapsed = float(t)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%d.jpg" % [base, i], 0.85)
		i += 1
	# Solo herramienta de depuración: tras leer la imagen del viewport el cierre
	# normal se queda esperando al renderizador por software, así que se corta aquí.
	OS.kill(OS.get_process_id())
