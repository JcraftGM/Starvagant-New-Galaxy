extends Node
## Base de las pruebas de una mecánica. Se lanza con
##   godot --headless --fixed-fps 20 --path . -- --sistema=<id> [--planet=ceniza] [--seed=7]
## y ejecuta tools/test/sys_<id>.gd, que hereda de este archivo y rellena run(). Termina con
## «[id] BIEN» o con la lista de fallos, y código de salida 0 o 1. Los errores del motor también
## cuentan como fallo. Con --fixed-fps el tiempo corre tan rápido como dé el procesador.
## Para capturas: un sys_<id>_fotos.gd que llame a shot(), lanzado sin --headless y con
## --fotos=<ruta base>.

class Ear extends Logger:
	var heard: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		heard.append("%s (%s:%d)" % [rationale if rationale != "" else code, file, line])

var w: Node                    # el mundo
var who := ""
var bad: Array[String] = []
var checks := 0
var photos := ""               # ruta base de las capturas
var ear := Ear.new()

func _ready() -> void:
	OS.add_logger(ear)
	process_mode = Node.PROCESS_MODE_ALWAYS
	who = get_script().resource_path.get_file().trim_prefix("sys_").get_basename()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fotos="):
			photos = a.trim_prefix("--fotos=")
	get_tree().root.disable_3d = photos != ""      # el mundo solo se dibuja en cada foto
	await _world()
	await run()
	for t in ear.heard:
		bad.append("aviso del motor: " + t)
	for b in bad:
		print("[%s] MAL %s" % [who, b])
	print("[%s] %s: %d comprobaciones" % [who, "BIEN" if bad.is_empty() else "%d fallos" % bad.size(), checks])
	if photos != "":
		OS.kill(OS.get_process_id())      # con el dibujado por software, el cierre normal se queda colgado
	get_tree().quit(1 if bad else 0)

## Lo que prueba cada mecánica.
func run() -> void:
	pass

func _world() -> void:
	while Game.world == null or not is_instance_valid(Game.world) or not Game.world._boot_done:
		await get_tree().process_frame
	w = Game.world
	await frames(3)

# ------------------------------------------------------------------ ayudas
func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		bad.append(what)

## Dos números iguales, con un margen.
func near(a: float, b: float, what: String, margin: float = 0.01) -> void:
	ok(absf(a - b) <= margin, "%s: %s en vez de %s" % [what, a, b])

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Deja pasar segundos de juego.
func seconds(s: float) -> void:
	var t := 0.0
	while t < s:
		await get_tree().process_frame
		t += get_process_delta_time()

## Avanza hasta que se cumpla algo. false si no llega en `limit` segundos.
func until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while t < limit:
		if cond.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return cond.call()

## Pone el reloj en una hora de hoy, sin pasar por las de en medio.
func hour(h: float) -> void:
	Clock.hour = h
	await frames(2)

func give(items: Dictionary) -> void:
	for id in items:
		Game.add_item(id, items[id])

## Construye gratis, lo más cerca posible de `at`.
func build(id: String, at: Vector3) -> Node:
	if photos != "":
		print("[t] %.1f s · construir %s" % [Time.get_ticks_msec() / 1000.0, id])
	var had: Dictionary = Game.inventory.duplicate()
	give(Data.building(id).get("cost", {}))
	for i in 600:
		var q := at + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * 0.7 * sqrt(float(i))
		if w.colony.check_place(id, q) in ["", "toast_locked"]:
			Game.inventory = had
			var b: Node = w.colony.place(id, q, 0.0, true)
			await frames(2)
			return b
	Game.inventory = had
	bad.append("no hay sitio para construir " + id)
	return null

func move(at: Vector3) -> void:
	w.player.global_position = Vector3(at.x, w.height_at(at.x, at.z), at.z)
	await frames(3)

## Guarda lo que se ve en <ruta base>_<name>.jpg. Dibuja unos fotogramas antes: la luz indirecta
## y la niebla necesitan varios para asentarse.
func shot(name: String, warm: int = 5) -> void:
	if photos == "":
		return
	var t := Time.get_ticks_msec()
	get_tree().root.disable_3d = false
	for i in warm:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [photos, name], 0.88)
	get_tree().root.disable_3d = true
	print("[t] %.1f s · foto %s en %.1f s" % [t / 1000.0, name, (Time.get_ticks_msec() - t) / 1000.0])

func press(action: String) -> void:
	w.hud.press_action(action)
	await frames(3)

## Guarda, vuelve a leer la partida y monta otra vez el mundo, como al salir y volver a entrar.
func reload() -> void:
	Game.save_game()
	ok(Game.load_game(0), "la partida no se vuelve a leer")
	get_parent().start_world()
	await _world()

## Viaja a otro planeta sin cinemática.
func travel(pid: String) -> void:
	Game.save_game()
	Game.planet_id = pid
	get_parent().start_world()
	await _world()
