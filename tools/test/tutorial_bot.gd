extends Node
## Jugador automático que no sabe nada del juego: solo hace el paso que enseña la guía, con las
## mismas teclas y botones que una persona. Sirve para comprobar que la guía lleva de principio
## a fin sin callejones, y para medir cuánto se tarda y cuánto texto se lee.
##
## Uso (sin pantalla y tan rápido como dé el procesador):
##   godot --headless --fixed-fps 20 --path . -- --jugador=act1 --seed=7
##   act1    los primeros pasos, andando y recolectando de verdad
##   todo    la historia entera hasta el final, con atajos: se teletransporta, adelanta el reloj
##           y tras recoger algo una vez recibe un montón
##   piezas  de la misión del Reactor a la del Motor de salto: busca cada pieza y resuelve su reto
##           andando de verdad (el resto, con atajos) y dice cuánto se tarda en cada una
##   robots  las misiones personales de los ocho robots, con los mismos atajos
##   manos   nada por su cuenta: hace el paso que marque la guía. Lo usa sys_practicas.gd, que dice
##           si también dentro de un lugar cerrado (`indoors`)
##   metas   no juega: pide la guía para cada edificio, receta y mejora en varios momentos
## Con --planet=ceniza (o nacar, umbra) «todo» empieza ahí, con lo anterior dado por hecho, y
## acaba al viajar al planeta siguiente: así los cuatro tramos se prueban a la vez.
## Con --ritmo=1 lee cada paso, mira los menús y no corre. Con 2 o 3, el doble o el triple de
## despacio: más o menos lo que tarda alguien que juega por primera vez.
## Las prácticas que salen en «todo» se hacen, menos la grieta, que se aparta con G.
## Termina con «[jugador] BIEN» o «[jugador] MAL» y el código de salida 0 o 1.

const Guide := preload("res://scripts/tutorial/guide.gd")
const Practices := preload("res://scripts/tutorial/practices.gd")
const BuildingScript := preload("res://scripts/entities/building.gd")
const FILLER := ["tree", "bush", "rock", "log", "ore_copper", "ore_iron", "crystal", "flower", "scrap", "shroom", "glowtree"]
const LIMIT := {"act1": 150.0, "todo": 90.0, "robots": 90.0, "piezas": 200.0}    # segundos sin avanzar que se dan por atasco

var mode := "act1"
var indoors := false            # «manos»: también dentro de un lugar cerrado
var w: Node
var hud: Node
var step := {}
var _t := 0.0
var _sig := ""
var _sig_t := 0.0
var _act_cd := 0.0
var _dt := 0.05
var _detour := 0.0
var _detour_a := 0.0
var _check_t := 0.0
var _check_p := Vector3.ZERO
var _off := 0.0                 # segundos con el botón pedido apagado
var _orbit := 0.0
var _blocked := 0
var _wander := 0.0
var _wander_a := 0.0
var _seen := {}                 # frases ya contadas
var _words := {"diálogo": 0, "guía": 0, "lecciones": 0}
var _lessons := []
var _drill := ""                # práctica en marcha…
var _drills := {}               # las que ha habido: {t: segundos, end: cómo quedó}
var _quest := ""
var _quest_t := 0.0
var _times := []
var _problems := []
var _hist := []                 # últimos pasos, para ver si la guía duda
var _flicker := 0
var _doubts := {}
var _news := 0.0                # última vez que pasó algo que no había pasado
var _state := ""
var _gap := 0.0
var _end_t := 0.0
var _over := false
var _granted := {}
var _spot_cache := {}
var _robot_q := ""
var _stage := 0                 # momento de la partida que toca en «metas»
var _stage_t := 0.0
var _asked := 0
var _calm := false
var _pace := 0.0                # 0 = tan rápido como se pueda
var _leg := ""                  # planeta en el que empezó el tramo
var _cost := [0, 0, 0]          # planificar un paso: veces, microsegundos en total y el peor
var _read := 0.0                # leyendo un paso nuevo

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jugador="):
			mode = a.substr(10)
		if a.begins_with("--ritmo="):
			_pace = float(a.substr(8))
	_calm = _pace > 0.0
	# La canción sigue el reloj de verdad; aquí el juego corre más, así que se le da el suyo.
	preload("res://scripts/systems/song_player.gd").clock = func(): return Engine.get_physics_frames() * 1000000 / Engine.physics_ticks_per_second
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.request_travel.connect(_on_travel)
	Events.toast.connect(func(t, _c): _say("    aviso: " + str(t)))

func _on_travel(pid: String) -> void:
	_say("--> viaje a %s con %s; encargo: %s" % [pid, Game.inventory, Game.guide_state.get("errand", {})])

func _say(t: String) -> void:
	print("[jugador] %s  %s" % [_clock(_t), t])

static func _clock(s: float) -> String:
	return "%02d:%02d" % [int(s) / 60, int(s) % 60]

func _problem(t: String) -> void:
	_problems.append(t)
	_say("!!! " + t)

# ------------------------------------------------------------------ bucle
func _physics_process(delta: float) -> void:
	_dt = delta
	_release()
	if _over:
		return
	if Game.has_flag("game_completed"):
		_finish("final del juego")
		return
	w = Game.world
	if w == null or not is_instance_valid(w) or not w._boot_done:
		if get_parent().get("current") != null and get_parent().current.has_method("_finish") and mode != "act1":
			_skip_cinematic()
		return
	if hud != w.hud:
		hud = w.hud
		_spot_cache.clear()
	_t += delta
	_act_cd -= delta
	if _t < 1.5:
		return
	if mode == "manos":
		step = hud.tutorial.step if hud.tutorial.guide_visible() and (indoors or w.interior == null) else {}
		if not step.is_empty():
			_do(step)
		return
	if mode == "metas":
		_goals()
		return
	if mode == "robots":
		_robot_quests()
	if mode == "piezas" and _hunt():
		return
	if mode == "todo":
		if _leg == "":
			_leg = Game.planet_id
			_skip_to(_leg)
			return
		if Game.planet_id != _leg and "--planet=" + _leg in OS.get_cmdline_user_args() and Data.planet_order.find(Game.planet_id) > Data.planet_order.find(_leg):
			_finish("tramo de %s completado" % _leg)
			return
	_measure()
	_watch(delta)
	if _over:
		return
	step = hud.tutorial.step if hud.tutorial.guide_visible() else {}
	if hud.tutorial.summary_open():
		_end_t += delta
		if _end_t > 2.0:
			_end_t = 0.0
			if mode == "act1":
				_finish("primeros pasos completados")
			else:
				_press(_button(hud.tutorial.summary, [tr("gd_end_go"), tr("gd_recap_go")]))
		return
	if mode != "act1":
		if not hud.tutorial.guide_visible() or Practices.on() == "rift":
			hud.tutorial.toggle_guide()
			return
		_shortcuts()
	_fight()
	_read -= delta
	if not step.is_empty() and _read <= 0.0:
		_do(step)

## Apunta lo que va pasando y detecta atascos, dudas y huecos.
func _watch(delta: float) -> void:
	var s: Dictionary = hud.tutorial.step if hud.tutorial.guide_visible() else {}
	var sig: String = s.get("sig", "")
	if hud.dialog.visible:
		if _calm and not _seen.has(hud.dialog_text.text):
			_say("    «%s»" % hud.dialog_text.text)
		_count("diálogo", hud.dialog_text.text)
	var l: Dictionary = hud.tutorial.lessons.current
	if not l.is_empty() and not l.id in _lessons:
		_lessons.append(l.id)
		_count("lecciones", hud.tutorial.lessons.text(l.id, "text"))
		_say("    lección «%s»" % hud.tutorial.lessons.text(l.id, "title"))
	var p := Practices.on()
	if p != _drill:
		if _drill != "":
			_drills[_drill].end = hud.tutorial.practices.state(_drill)
			_say("    práctica «%s»: %s" % [_drill, _drills[_drill].end])
		if p != "":
			_say("    empieza la práctica «%s»" % p)
		_drill = p
	if p != "":
		_drills.get_or_add(p, {"t": 0.0, "end": "a medias"}).t += delta
	var q := Quests.current_main()
	if q.get("id", "") != _quest:
		if _quest != "":
			_times.append([_quest, _t - _quest_t])
		_quest = q.get("id", "")
		_quest_t = _t
		_say("=== %s: %s" % [_quest, Quests.title_of(q) if not q.is_empty() else "fin"])
	if sig == "" and not q.is_empty() and (mode != "act1" or not Game.guide_state.act1):
		_gap += delta
		if _gap > 6.0:
			_problem("la guía no sabe qué hacer en %s" % _quest)
			_finish("hueco")
		return
	_gap = 0.0
	var show := "%s|%s" % [sig, s.get("text", "")]
	if sig != _sig:
		_hist.append([sig, _t])
		if _hist.size() >= 3 and _hist[-3][0] == sig and _t - _hist[-3][1] < 3.0:
			_flicker += 1
			var pair := "%s <-> %s" % [_hist[-2][0], sig]
			_doubts[pair] = _doubts.get(pair, 0) + 1
		_sig = sig
		_sig_t = _t
		if _calm and not _seen.has(s.get("text", "")):
			_read = (1.5 + s.get("text", "").split(" ").size() * 0.4) * _pace
		_count("guía", s.get("text", ""))
		if sig != "" and (s.get("text", "").contains("{") or s.get("text", "").contains("gd_") or s.get("text", "") == ""):
			_problem("texto roto en %s: %s" % [sig, s.get("text", "")])
	if not _seen.has("s:" + show):
		_seen["s:" + show] = true
		_news = _t
		if not sig.begins_with("wait") and not sig.begins_with("busy"):
			_say("%s [%s] %s%s" % [_quest, sig, s.get("text", ""), "  (%s)" % s.note if s.get("note", "") != "" else ""])
	var limit: float = LIMIT.get(mode, 120.0) * (3.0 if s.get("wait", false) else 1.0)
	if sig.begins_with("search") or sig.begins_with("follow") or sig.begins_with("scan"):
		limit *= 2.0
	var st := "%s %s %s" % [q.get("id", ""), Game.inventory, w.colony.buildings.size()]
	if st != _state:
		_state = st
		_news = _t
	if _t - _news > limit * 1.5 and not s.get("wait", false):
		_problem("%d s dando vueltas en %s: %s, últimos pasos %s (%s)" % [int(_t - _news), sig, s.get("text", ""), _hist.slice(-6).map(func(h): return h[0]), _where()])
		_finish("vueltas")
	elif _t - _sig_t > limit:
		_problem("atascado %d s en %s: %s (%s)" % [int(_t - _sig_t), sig, s.get("text", ""), _where()])
		_finish("atasco")

## Dónde está y qué tiene delante, para entender un atasco.
func _where() -> String:
	var p: Node = w.player
	return "yo en %s, destino %s, ventana «%s», construyendo %s, bloqueado %s, pausa %s, conduciendo %s, delante %s / %s, recogiendo %s" % [
		p.global_position, step.get("pos"), hud.window_kind(), hud.build_ctrl.active, p.input_locked, get_tree().paused, p.driving,
		p.target.get("thing", {}).get("k", "nada"), p.target_building.id if p.target_building != null else "nada", not p.harvesting.is_empty()]

## Cuánto cuesta calcular un paso (una vez por segundo de juego).
func _measure() -> void:
	if int(_t) == int(_t - _dt) or not hud.tutorial.guide_visible():
		return
	var t0 := Time.get_ticks_usec()
	hud.tutorial.guide.next_step(hud.tutorial.tracked())
	var us := Time.get_ticks_usec() - t0
	_cost = [_cost[0] + 1, _cost[1] + us, maxi(_cost[2], us)]

func _count(kind: String, text: String) -> void:
	if text == "" or _seen.has(text):
		return
	_seen[text] = true
	_words[kind] += text.split(" ", false).size()

# ------------------------------------------------------------------ hacer un paso
func _do(s: Dictionary) -> void:
	var kind: String = s.sig.get_slice(":", 0)
	var win: String = hud.window_kind()
	# Cerrar lo que ya no hace falta
	var stay := {"build_menu": ["pick"], "station_panel": ["make", "install", "repair", "launch", "travel", "node", "transmit"], "companions_panel": ["assign"]}
	if win != "" and not kind in stay.get(win, []) and s.get("window", "") != win:
		_key("pause")
		return
	if hud.build_ctrl.active and kind != "place":
		_key("pause")
		return
	match kind:
		"move", "take", "grab", "enter", "charge", "site":
			_walk_and_use(s, kind)
		"search":
			_explore()
		"open":
			_key("build")
		"pick":
			_press(_find(hud.window, func(n): return n is Button and n.tooltip_text == tr("bld_%s_desc" % s.focus.building)))
		"place":
			_place(s.focus.building)
		"make":
			if win != "station_panel":
				return
			var card = _find(hud.window._list, func(n): return n is PanelContainer and _find(n, func(m): return m is Label and m.text == tr("rec_" + s.focus.recipe)) != null)
			var st: Node = hud.window.building
			if _press(_button(card, [tr("ui_make")]) if card != null else null) and mode != "act1":
				for i in int(s.focus.times) - 1:
					st.enqueue(s.focus.recipe)
		"scan":
			_key("scan", 3.2)
		"follow":
			_go(hud.scan_target, 3.0)
		"chispa":
			if s.sig == "chispa:dark":
				var b: Vector3 = w.colony.find_one("beacon").global_position
				var away: Vector3 = w.player.global_position - b
				_go(w.player.global_position + (away if away.length() > 1.0 else Vector3.RIGHT).normalized() * 10.0, 1.0)
		"assign":
			if win == "companions_panel":
				var ob = _find(hud.window, func(n): return n is OptionButton)
				if ob != null and _act_cd <= 0.0:
					_act_cd = 0.5
					ob.select(1)
					ob.item_selected.emit(1)
			else:
				_key("companions")
		"install", "repair", "launch", "travel", "node", "transmit":
			if win == "station_panel" and s.pos != null:
				_key("pause")      # es la ventana de otro edificio
				return
			if win != "station_panel":
				_walk_and_use(s, "enter")
				return
			var names := {"install": ["ui_install"], "repair": ["ui_repair"], "launch": ["ui_launch"], "node": ["ui_node_activate"], "transmit": ["ui_transmit"],
				"travel": ["planet_" + s.sig.get_slice(":", 1), "ui_emergency"]}
			_press(_button(hud.window, names[kind].map(func(k): return tr(k))))
		"wait", "busy", "machine":
			if mode == "act1":
				_fill_time()
		"act":      # lo que ofrece una mecánica con la tecla E
			if s.pos == null or not _go(s.pos, s.get("size", 0.6) + 1.2) or not w.player.acting.is_empty():
				return
			if w.player.target_act.is_empty():
				_go(s.pos, 0.3)      # hay otra cosa igual de cerca: arrimarse más
			else:
				_key("interact", 0.6)
		"press":    # un botón de la ventana abierta
			_press(_button(hud.window, [s.focus.button]))
		"key":      # «key:routes»: la tecla de una acción
			_key(s.sig.get_slice(":", 1), 1.0)
		_:
			if not w.systems.bot_step(s, self):
				_problem("el jugador automático no sabe hacer «%s»" % s.sig)
				_finish("paso desconocido")

func _walk_and_use(s: Dictionary, kind: String) -> void:
	if s.pos == null:
		return
	var p: Node = w.player
	var reach: float = s.get("size", 0.6) + (1.6 if kind != "site" else 12.0)
	if kind == "charge":
		_go(s.pos, 3.6)
		return
	if kind == "enter" and p.target_building != null and p.target_building.global_position.distance_to(s.pos) < 1.0:
		_key("interact", 0.8)
		return
	if not _go(s.pos, reach):
		return
	if kind == "site":
		return
	if not p.harvesting.is_empty():
		return
	if kind == "enter":
		# Hay otra cosa más cerca (un árbol, otro edificio): probar por otro lado.
		_orbit += _dt * 0.9
		_go(s.pos + Vector3(cos(_orbit), 0, sin(_orbit)) * (float(s.get("size", 2.0)) + 0.9), 0.4)
	elif not p.target.is_empty() and p.target.thing.p.distance_to(s.pos) < 1.0:
		_key("interact", 0.6)
	else:
		_go(s.pos, 0.3)

## Mientras no se puede hacer otra cosa: llenar el inventario, como aconseja la pista.
func _fill_time() -> void:
	var p: Node = w.player
	if not p.harvesting.is_empty():
		return
	var t: Dictionary = hud.tutorial.guide._nearest(FILLER)
	if t.is_empty() or Game.battery < 25.0:
		return
	if _go(t.p, Kinds.collide_radius(t.k) * t.s + 1.4) and not p.target.is_empty():
		_key("interact", 0.6)

## Buscar algo que no está a la vista: caminar en una dirección y cambiar de vez en cuando.
func _explore() -> void:
	_wander -= _dt
	if _wander <= 0.0:
		_wander = 9.0
		_wander_a = randf() * TAU
	if mode != "act1" and _act_cd <= 0.0:
		_act_cd = 1.0
		_jump(w.player.global_position + Vector3(cos(_wander_a), 0, sin(_wander_a)) * 40.0)
		return
	_go(w.player.global_position + Vector3(cos(_wander_a), 0, sin(_wander_a)) * 12.0, 1.0)

func _fight() -> void:
	if Clock.phase != "night" or Game.battery < 6.0 or hud.window != null:
		return
	for c in w.creatures.get_children():
		if c.kind == "chispa" and c.global_position.distance_to(w.player.global_position) < 7.0:
			_key("pulse", 1.3)
			return

# ------------------------------------------------------------------ construir
func _place(id: String) -> void:
	var bc: Node = hud.build_ctrl
	if not _spot_cache.has(id) or w.colony.check_place(id, _spot_cache[id]) != "":
		var c = _good_spot(id)
		if c == null:
			_go(w.colony.find_one("beacon").global_position, 5.0)
			return
		_spot_cache[id] = c
	var spot: Vector3 = _spot_cache[id]
	var cam: Camera3D = w.camera_rig.camera
	var sp := cam.unproject_position(spot)
	var vp: Vector2 = hud.root.get_viewport_rect().size
	if cam.is_position_behind(spot) or not Rect2(330, 60, vp.x - 660, vp.y - 260).has_point(sp):
		_go(spot, 4.0)
		return
	var ev := InputEventMouseMotion.new()
	ev.position = sp
	ev.global_position = sp
	get_viewport().push_input(ev)
	if DisplayServer.get_name() == "headless":
		# Sin pantalla el ratón no se mueve: se le dice al fantasma dónde está.
		bc.pos = spot
		bc.reason = w.colony.check_place(id, spot)
		bc.off_grid = false
	if bc.reason != "" or bc.pos.distance_to(spot) > 1.5 or _act_cd > 0.0:
		return
	_act_cd = maxf(0.6, _pace * 3.0)
	for down in [true, false]:
		var cl := InputEventMouseButton.new()
		cl.button_index = MOUSE_BUTTON_LEFT
		cl.pressed = down
		cl.position = sp
		cl.global_position = sp
		get_viewport().push_input(cl)
	_spot_cache.erase(id)

## Un sitio donde el edificio se vería verde, lo más cerca posible y con red si se puede.
func _good_spot(id: String) -> Variant:
	var spot = _scan_spot(id, BuildingScript.uses_grid(Data.building(id)))
	return spot if spot != null else _scan_spot(id, false)

func _scan_spot(id: String, grid: bool) -> Variant:
	var d := Data.building(id)
	var from: Vector3 = step.pos if step.get("pos") != null else w.player.global_position
	if step.get("pos") == null and not w.colony.in_grid(from, 0.0):
		from = w.colony.find_one("beacon").global_position
	for i in 700:
		var a := i * 2.399963
		var r := 1.4 * sqrt(float(i))
		var q := from + Vector3(cos(a), 0, sin(a)) * r
		q.y = w.height_at(q.x, q.z)
		if (not grid or w.colony.in_grid(q, d.get("radius", 2.0) - 0.4)) and w.colony.check_place(id, q) == "":
			return q
	return null

# ------------------------------------------------------------------ andar
func _go(to: Vector3, stop: float) -> bool:
	var p: Node = w.player
	var me: Vector3 = p.global_position
	var d := Vector2(to.x - me.x, to.z - me.z)
	if d.length() <= stop:
		_blocked = 0
		return true
	if mode != "act1" and not _on_foot() and d.length() > stop + 6.0 and hud.window == null and w.interior == null:
		_jump(to + Vector3(-d.x, 0, -d.y).normalized() * (stop + 1.0))
		return false
	_check_t += _dt
	if _check_t > 0.9:
		if me.distance_to(_check_p) < 0.7 and _detour <= 0.0:
			_detour = 1.3
			_detour_a = atan2(d.y, d.x) + (1.4 if randf() < 0.5 else -1.4)
			_blocked += 1
			if mode != "act1" and _blocked > (12 if _on_foot() else 4):
				if _on_foot():
					_say("    sin paso hacia %s desde %s: salta" % [to, me])
				_blocked = 0
				var ja := randf() * TAU
				_jump(to + Vector3(cos(ja), 0, sin(ja)) * maxf(stop, 1.5))
				return false
		_check_t = 0.0
		_check_p = me
	var a := atan2(d.y, d.x)
	if _detour > 0.0:
		_detour -= _dt
		a = _detour_a
	for o in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2]:
		if _free(me, a + o, d.length()):
			a += o
			break
	_stick(Vector3(cos(a), 0, sin(a)))
	if d.length() > 35.0 and Game.battery > Game.battery_max * 0.45 and not _calm:
		Input.action_press("sprint")
	return false

## Empuja las teclas de andar hacia una dirección del mundo.
func _stick(dir: Vector3) -> void:
	dir = Vector3(dir.x, 0, dir.z).normalized()
	var cam: Node = w.camera_rig
	var x: float = dir.dot(cam.right_flat())
	var y: float = -dir.dot(cam.forward_flat())
	Input.action_press("move_right" if x > 0.0 else "move_left", absf(x))
	Input.action_press("move_down" if y > 0.0 else "move_up", absf(y))

func _free(me: Vector3, a: float, far: float) -> bool:
	for r in [1.2, 2.4, 3.8]:
		if r > far:
			break
		var q: Vector3 = me + Vector3(cos(a), 0, sin(a)) * r
		if w.cfg.get("liquid", "water") != "ice" and w.is_liquid_at(q.x, q.z):
			return false
		if w.resolve_collision(q, 0.5).distance_to(q) > 0.35:
			return false
	return true

func _release() -> void:
	for k in ["move_left", "move_right", "move_up", "move_down", "sprint"]:
		if Input.is_action_pressed(k):
			Input.action_release(k)

func _jump(to: Vector3) -> void:
	var q: Vector3 = w.resolve_collision(to, 0.6)
	for i in 60:
		if not w.is_liquid_at(q.x, q.z):
			break
		q = w.resolve_collision(to + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (1.0 + i * 0.4), 0.6)
	q.y = w.height_at(q.x, q.z)
	w.player.global_position = q

# ------------------------------------------------------------------ teclas y botones
func _key(action: String, cd: float = 0.5) -> void:
	if _act_cd > 0.0:
		return
	# Quien va despacio también lleva el compás: los pulsos de una cerradura no esperan.
	_act_cd = cd * (1.0 if _sig.begins_with("lock:") else maxf(1.0, _pace * 2.0))
	hud.press_action(action)

## Un toque con el botón derecho donde se ve en la pantalla un punto del mundo.
func _right_click(at: Vector3) -> void:
	if _act_cd > 0.0:
		return
	var cam: Camera3D = w.camera_rig.camera
	var sp := cam.unproject_position(at)
	if cam.is_position_behind(at) or not hud.root.get_viewport_rect().grow(-60.0).has_point(sp):
		_go(at, 4.0)
		return
	_act_cd = maxf(1.0, _pace * 2.0)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = down
		ev.position = sp
		ev.global_position = sp
		get_viewport().push_input(ev, true)

func _press(b) -> bool:
	if b == null or _act_cd > 0.0:
		return false
	if b.disabled:
		# La ventana tarda un instante en enterarse de que ha llegado material.
		_off += _dt
		if _off > 1.5:
			_problem("el botón que pide la guía está apagado: %s" % step.get("text", ""))
			_finish("botón apagado")
		return false
	_off = 0.0
	_act_cd = maxf(0.6, _pace * 1.6)
	b.pressed.emit()
	return true

## Un botón por su texto o por el nombre que le puso la ventana (WindowBase._mark); un nombre
## acabado en «:» vale por todos los que empiezan así. Si hay varios, uno que se pueda pulsar.
func _button(root: Node, texts: Array) -> Button:
	var known := func(n): return n is Button and ((n.text != "" and n.text in texts) or texts.any(func(t): return n.get_meta("guide", "") == t or (t.ends_with(":") and n.get_meta("guide", "").begins_with(t))))
	var on := _find(root, func(n): return known.call(n) and not n.disabled)
	return on if on != null else _find(root, known)

func _find(n: Node, ok: Callable) -> Node:
	if n == null:
		return null
	if ok.call(n):
		return n
	for c in n.get_children():
		var r := _find(c, ok)
		if r != null:
			return r
	return null

# ------------------------------------------------------------------ atajos del recorrido largo
func _shortcuts() -> void:
	Game.battery = Game.battery_max
	if _on_foot():
		return
	for b in w.colony.buildings:
		b.progress += _dt * 9.0       # las estaciones van diez veces más deprisa
	var kind: String = step.get("sig", "").get_slice(":", 0)
	match kind:
		"take":
			# Recogido una vez, ya se sabe hacer: el resto llega solo.
			var id: String = step.sig.get_slice(":", 1)
			if Data.items.has(id) and _granted.get(id, 0) != Game.count(id) and _t - _sig_t > 3.0:
				Game.add_item(id, 40)
				_granted[id] = Game.count(id)
		"wait":
			# Una hora por segundo; a medianoche, el reloj pasa de día él solo. La ventana, antes, se cierra.
			if _act_cd <= 0.0 and hud.window == null:
				_act_cd = 1.0
				Clock.hour = floorf(Clock.hour) + 1.0
		"busy", "machine":
			for b in w.colony.buildings:
				b.progress += 1.0
				if b.def.has("produce"):
					b.auto_t += 1.0

func _skip_cinematic() -> void:
	var c: Node = get_parent().current
	if c.get("kind") != null and not c.has_meta("skipped"):
		c.set_meta("skipped", true)
		c._finish.call_deferred()

## Deja la partida como si se hubiera completado todo lo anterior a este planeta. Llega con lo
## que la guía aconseja llevar o, con --vacio, sin nada; sin colonia en los demás planetas.
func _skip_to(pid: String) -> void:
	var at := Data.planet_order.find(pid)
	if at <= 0:
		return
	for i in at:
		for q in Data.quests.main[Data.planet_order[i]]:
			Game.quest_state.done.append(q.id)
			for f in q.get("flags", []):
				Game.set_flag(f)
		Game.set_flag("planet_" + Data.planet_order[i])
	Game.set_flag("planet_" + pid)
	Game.set_flag("ship_repaired")
	for p in Data.planet("fronda").parts:
		Game.set_flag("part_" + p)
		Game.parts_found.append(p)
	for i in [0, 0, 3, 5][at]:
		w.on_upgrade("robot", null)
	if at == 3:
		for s in Guide.SHIPS:
			Game.upgrades[s] = true
	Game.guide_state.act1 = true
	if not "--vacio" in OS.get_cmdline_user_args():
		var pack: Dictionary = hud.tutorial.guide._pack(pid)
		pack["fuel_cell"] = pack.get("fuel_cell", 0) + 2
		if pid == "ceniza":
			pack["robot_core"] = 3
		for id in pack:
			Game.add_item(id, pack[id])
		_say("equipaje: %s" % pack)
	Events.quest_updated.emit()

# ------------------------------------------------------------------ buscar las piezas
var _hunted := {}               # pieza -> segundos buscando y resolviendo
var _walked := 0.0
var _last_p := Vector3.INF

## Un paso para buscar una pieza o de una práctica: se hace andando, sin saltos ni reloj adelantado.
func _on_foot() -> bool:
	return mode == "manos" or (mode == "piezas" and step.get("scan", "") == "part")

## Empieza con lo anterior al Reactor hecho y acaba con las ocho piezas. true si ha terminado.
func _hunt() -> bool:
	if not "hull_panel" in Game.parts_found:
		for q in Data.quests.main.fronda:
			if q.id == "f07":
				break
			Game.quest_state.done.append(q.id)
			for f in q.get("flags", []):
				Game.set_flag(f)
		for p in ["ai_core", "hull_panel"]:
			Game.parts_found.append(p)
			Game.set_flag("part_" + p)
			Game.planet_state().harvested["part_" + p] = -1.0
		for b in ["workshop", "refinery"]:
			for i in 400:
				var q: Vector3 = w.colony.find_one("beacon").global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (6.0 + sqrt(i))
				if w.colony.check_place(b, q) == "":
					w.colony.place(b, q, 0.0, true)
					break
		Game.guide_state.act1 = true
		Events.quest_updated.emit()
	var me: Vector3 = w.player.global_position
	if _on_foot():
		var p: String = Quests.next_part()
		_hunted[p] = _hunted.get(p, 0.0) + _dt
		_walked += me.distance_to(_last_p) if _last_p != Vector3.INF else 0.0
	_last_p = me
	if Game.parts_found.size() < 8:
		return false
	_say("piezas: %s; %d m andados" % [", ".join(_hunted.keys().map(func(p): return "%s %s" % [p, _clock(_hunted[p])])), _walked])
	_finish("piezas recuperadas")
	return true

# ------------------------------------------------------------------ misiones de los robots
func _robot_quests() -> void:
	if Game.companions.size() < 8:
		for f in ["unlock_ceniza", "planet_ceniza", "ship_repaired", "robot_factory", "unlock_nacar", "planet_nacar", "unlock_umbra", "planet_umbra"]:
			Game.set_flag(f)
		for p in Data.planet("fronda").parts:
			Game.set_flag("part_" + p)
			if not p in Game.parts_found:
				Game.parts_found.append(p)
		for i in 8:
			w.on_upgrade("robot", null)
		Game.add_item("fuel_cell", 60)
		Game.guide_state.act1 = true
		return
	var mine: Array = Quests.active().filter(func(a): return Data.robots.has(a.owner))
	if mine.is_empty():
		_finish("misiones de robots completadas")
		return
	if not mine.any(func(a): return a.id == _robot_q):
		_robot_q = mine[0].id
		hud.tutorial.track(_robot_q)
		_say("--- robot %s: %s — %s" % [mine[0].owner, _robot_q, tr("q_%s_desc" % _robot_q)])

# ------------------------------------------------------------------ metas: guía para todo
func _goals() -> void:
	# Tres momentos de la partida, con un par de segundos entre ellos para que las misiones se enteren.
	const STAGES := ["al empezar", "con todas las piezas", "con todos los planetas"]
	if _stage == STAGES.size():
		_say("metas probadas: %d, sin respuesta: %d" % [_asked, _problems.size()])
		_finish("metas")
		return
	if _t < _stage_t:
		return
	if _stage_t == 0.0:
		if _stage == 1:
			for p in Data.planet("fronda").parts:
				Game.set_flag("part_" + p)
				if not p in Game.parts_found:
					Game.parts_found.append(p)
		elif _stage == 2:
			for f in ["ship_repaired", "unlock_ceniza", "planet_ceniza", "robot_factory", "unlock_nacar", "planet_nacar", "unlock_umbra", "planet_umbra", "node_ready"]:
				Game.set_flag(f)
		Events.quest_updated.emit()
		_stage_t = _t + 2.0
		return
	var goals := []
	for b in Data.buildings:
		if b != "beacon":
			goals.append({"t": "build", "v": b, "n": 1})
	for st in Data.recipes:
		for r in Data.recipes[st]:
			goals.append({"t": "upgrade", "v": r.upgrade, "n": 1} if r.has("upgrade") and not r.get("repeatable", false) else {"t": "craft", "v": r.id, "n": 1})
	for o in goals:
		var s: Dictionary = hud.tutorial.guide.next_step({"id": "prueba", "obj": [o]})
		_asked += 1
		if s.is_empty() or s.text == "" or s.text.contains("{") or s.text.contains("gd_"):
			_problem("%s %s (%s) -> %s" % [o.t, o.v, STAGES[_stage], s.get("text", "nada")])
	_stage += 1
	_stage_t = 0.0

# ------------------------------------------------------------------ cierre
func _finish(why: String) -> void:
	if _over:
		return
	_over = true
	_release()
	if _quest != "":
		_times.append([_quest, _t - _quest_t])
	print("[jugador] ------------------------------------------------")
	print("[jugador] %s en %s (día %d, %s h)" % [why, _clock(_t), Clock.day, Clock.clock_text()])
	print("[jugador] por misión: ", ", ".join(_times.map(func(e): return "%s %s" % [e[0], _clock(e[1])])))
	print("[jugador] palabras: %s · lecciones (%d): %s" % [_words, _lessons.size(), ", ".join(_lessons)])
	if not _drills.is_empty():
		print("[jugador] prácticas: ", ", ".join(_drills.keys().map(func(p): return "%s %s %s" % [p, _clock(_drills[p].t), _drills[p].end])))
	print("[jugador] dudas de la guía: %d %s" % [_flicker, _doubts])
	if _cost[0] > 0:
		print("[jugador] calcular un paso: %.2f ms de media, %.2f ms el peor" % [_cost[1] / 1000.0 / _cost[0], _cost[2] / 1000.0])
	for p in _problems:
		print("[jugador] problema: ", p)
	print("[jugador] ", "BIEN" if _problems.is_empty() else "MAL")
	get_tree().quit(0 if _problems.is_empty() else 1)
