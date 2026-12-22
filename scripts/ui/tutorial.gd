extends Node
## Coordina todo lo que enseña a jugar. Cada pieza tiene un solo trabajo:
##   scripts/tutorial/guide.gd         calcula el siguiente paso del objetivo (qué y cómo)
##   scripts/tutorial/guide_marker.gd  lo señala en el mundo (dónde)
##   scripts/tutorial/practices.gd     trae la guía de vuelta la primera vez de cada mecánica
##   scripts/tutorial/lessons.gd       explica una idea la primera vez que hace falta
##   scripts/ui/help_panel.gd          la ayuda (F1): los controles y las lecciones, para releerlas
## En los primeros pasos la guía va siempre a la vista y la interfaz aparece poco a poco.
## Después se esconde y se pide con G; vuelve sola, un rato, cuando hay algo nuevo que probar.
## Cómo ampliarlo: docs/TUTORIALES.md.

const Guide := preload("res://scripts/tutorial/guide.gd")
const Practices := preload("res://scripts/tutorial/practices.gd")
const Lessons := preload("res://scripts/tutorial/lessons.gd")
const Marker := preload("res://scripts/tutorial/guide_marker.gd")
const Summary := preload("res://scripts/tutorial/summary_card.gd")

## full = guía, prácticas y lecciones · tips = solo lecciones · off = nada que salga por su cuenta
const MODES := ["full", "tips", "off"]
const TICK := 0.4
const STUCK := 35.0                   # segundos en el mismo paso antes de enseñar la pista
const STUCK_WAIT := 6.0               # lo mismo cuando el paso es esperar
const LOST := 240.0                   # sin avanzar en la historia ni hacer nada (IDLE)…
const IDLE := 90.0
const LOST_BUSY := 600.0              # …o sin avanzar aunque se esté ocupado: se ofrece la guía
const RECAP_AFTER := 6.0 * 3600.0     # segundos fuera del juego para recordar dónde se quedó
## Partes de la interfaz que aparecen durante los primeros pasos.
const PARTS := ["radar", "power", "action:build", "action:inventory", "action:map", "action:quests", "action:scan", "action:pulse"]

var hud: Node
var guide: RefCounted
var practices: RefCounted
var lessons: Node
var marker: Control
var summary: Control
var step := {}
var _since := 0.0
var _plan_in := 0.0
var _sig := ""                        # paso actual
var _shown := false                   # ¿estaba la guía a la vista?
var _stuck := 0.0
var _ask_hint := false
var _look := ""                       # lo que hay dibujado en la caja de la guía
var _text: Label
var _dist: Label
var _lit := ""                        # botón de la barra resaltado
var _goal := ""
var _lost := 0.0
var _idle := 0.0
var _offer := 0.0

# ------------------------------------------------------------------ modos
static func default_mode() -> String:
	if Loc.settings.has_section_key("general", "guide"):
		return Loc.get_setting("general", "guide")
	return "full" if Loc.get_setting("general", "tutorial", true) else "off"

func mode() -> String:
	return Game.guide_state.get("mode", default_mode())

func set_mode(m: String) -> void:
	Loc.set_setting("general", "guide", m)
	Game.guide_state["mode"] = m
	if m == "off":
		lessons.card.dismiss()
	Events.quest_updated.emit()

## ¿Estamos en los primeros pasos guiados?
func act1_on() -> bool:
	return mode() == "full" and not Game.guide_state.get("act1", false)

func guide_visible() -> bool:
	return act1_on() or Practices.on() != "" or Game.guide_state.get("asked", "") != ""

## ¿Está guiando hacia algo que ha elegido el jugador? Entonces no se le cambia de tema.
func busy() -> bool:
	return Game.guide_state.get("asked", "") in ["pin", "track"]

func summary_open() -> bool:
	return is_instance_valid(summary) and not summary.is_queued_for_deletion()

## La lección de esta fase ya la va a explicar: el aviso corto sobra.
func covers_phase(p: String) -> bool:
	return mode() != "off" and lessons.state(p) in ["", "new"] and Lessons.all().any(func(l): return l.id == p)

# ------------------------------------------------------------------ arranque
func start() -> void:
	var veteran := _init_state()
	guide = Guide.new()
	guide.hud = hud
	practices = Practices.new()
	practices.hud = hud
	lessons = Lessons.new()
	lessons.hud = hud
	lessons.skip_known = veteran
	add_child(lessons)
	marker = Marker.new()
	marker.hud = hud
	hud.root.add_child(marker)
	hud.root.move_child(marker, hud.markers.get_index() + 1)
	Events.quest_updated.connect(_on_quest)
	Events.inventory_changed.connect(_touch)
	Events.building_placed.connect(_touch.unbind(2))
	Events.window_opened.connect(_touch.unbind(1))
	Events.tutorial_event.connect(_touch.unbind(1))
	Events.request_travel.connect(_on_travel)
	for p in PARTS:
		hud.reveal(p, _revealed(p))
	if Game.away_seconds > RECAP_AFTER and mode() != "off":
		hud.after_talk(_recap)
	Game.away_seconds = -1.0

## Prepara el estado la primera vez. Devuelve true si es una partida de antes de la guía.
func _init_state() -> bool:
	var g: Dictionary = Game.guide_state
	if g.has("lessons"):
		return false
	var p := Quests.act1_progress()
	g.merge({"mode": default_mode(), "act1": p[0] >= p[1], "asked": "", "track": "", "lessons": {}, "did": {}, "offered": {}, "t": 0.0})
	# Banderas del tutorial antiguo
	for k in Game.flags.keys():
		if String(k).begins_with("tut_") or String(k).begins_with("tip_") or k == "tutorial_done":
			Game.flags.erase(k)
	return p[0] > 0

# ------------------------------------------------------------------ bucle
func _touch() -> void:
	_since = TICK
	_idle = 0.0

func _process(delta: float) -> void:
	var w: Node = Game.world
	if w == null or not w._boot_done:
		return
	if not Game.guide_state.has("lessons"):
		_init_state()
	Game.guide_state.t = float(Game.guide_state.t) + delta
	_since += delta
	_plan_in -= delta
	_stuck += delta
	_lost += delta
	_idle += delta
	_offer -= delta
	if is_instance_valid(step.get("node")):      # lo marcado se mueve: el marcador, con ello
		step.pos = step.node.global_position
	if _since < TICK:
		return
	var dt := _since
	_since = 0.0
	_check_asked()
	practices.tick(dt)
	lessons.tick(dt)
	var on := guide_visible()
	if on != _shown:
		_shown = on
		hud._quest_dirty = true
	if on or _plan_in <= 0.0:
		_plan_in = 2.0
		step = _plan()
	Quests.guide_feature = step.get("scan", "")
	_offer_help()
	for p in PARTS:
		if _revealed(p):
			hud.reveal(p, true)
	hud.help_badge(lessons.unread() > 0)
	on = on and practices.won == ""      # un momento para celebrarlo
	_light(step.get("action", "") if on else "")
	marker.show_step(step if on else {})
	marker.show_spot(lessons.card.spot())
	_draw_box(on and not step.is_empty())

func _plan() -> Dictionary:
	var inside: Node = Game.world.interior
	if inside != null:      # dentro de una grieta solo cuenta salir de ella
		return inside.guide_step(guide)
	if Practices.on() != "":
		return practices.step()
	var s: Dictionary = guide.next_step(tracked())
	# Lo primero de todo es saber andar.
	if s.get("keys", "") == "E" and s.pos != null and float(Game.stats.get("distance", 0.0)) < 3.0:
		s.sig = "move"
		s.keys = "W+A+S+D"
		s.text = tr("gd_move").format({"x": s.get("walk", s.name)})
	return s

## Misión que sigue la guía: la meta que se ha puesto el jugador, la que ha elegido en el
## diario o la historia principal.
func tracked() -> Dictionary:
	var list := Quests.active()
	var out := {}
	for a in list:
		if a.owner == "pin":
			return a.def
		if a.id == Game.guide_state.get("track", "") or (out.is_empty() and a.owner == "main"):
			out = a.def
	return out if not out.is_empty() or list.is_empty() else list[0].def

## Lo que se pidió guiar ya está hecho: la guía vuelve a esconderse sola.
func _check_asked() -> void:
	var g: Dictionary = Game.guide_state
	var ids := Quests.active().map(func(a): return a.id)
	if g.get("track", "") != "" and not g.track in ids:
		g.track = ""
		if g.asked == "track":
			g.asked = ""
	if g.get("asked", "") == "pin" and g.get("pin", {}).is_empty():
		g.asked = ""

## Al salir hacia otro planeta: qué se iba a buscar y para cuál. Al volver, se olvida.
func _on_travel(to: String) -> void:
	var q := Quests.current_main()
	var home: String = q.obj[0].v if q.get("virtual", false) else Game.planet_id
	var e: Dictionary = Game.guide_state.get("errand", {})
	if to == home:
		e = {}
	elif step.has("errand") and guide_visible():
		if e.get("home", "") != home:
			e = {"home": home, "items": {}}
		e.items.merge(step.errand, true)
	Game.guide_state["errand"] = e

# ------------------------------------------------------------------ pedir y quitar ayuda
## Tecla G: en los primeros pasos enseña la pista; después muestra u oculta la guía.
func toggle_guide() -> void:
	lessons.did("guide")
	Sfx.play("click", -8.0)
	if Practices.on() != "":
		practices.put_off()
		Game.guide_state.asked = ""
	elif act1_on():
		_ask_hint = not _ask_hint
	elif guide_visible():
		Game.guide_state.asked = ""
	else:
		ask()
	_touch()

func ask() -> void:
	Game.guide_state.asked = "track" if Game.guide_state.get("track", "") != "" else "main"
	_touch()

func skip() -> void:
	set_mode("tips")
	hud.toast(tr("gd_skipped"), UiTheme.PINK)

## Meta propia: «guíame para construir o fabricar esto».
func pin(type: String, value: String) -> void:
	Quests.pin(type, value)
	Game.guide_state.asked = "pin"
	_touch()

func unpin() -> void:
	Quests.unpin()
	_touch()

## Botón «Guíame» del diario.
func track(qid: String) -> void:
	Quests.unpin()
	Game.guide_state.track = "" if Quests.current_main().get("id", "") == qid else qid
	ask()

## ¿Se puede guiar ahora lo que cuenta una lección? Su campo «guide» es el nombre de una práctica o
## una meta, «pin:build:warehouse».
func can_guide(l: Dictionary) -> bool:
	var g: String = l.get("guide", "")
	if g.begins_with("pin:build:"):
		var id := g.get_slice(":", 2)
		return not act1_on() and Game.has_flag(Data.building(id).get("unlock", "start")) and Game.guide_state.get("pin", {}).get("id", "") != "pin_" + id
	return g != "" and practices.can(g)

## Botón «Guíame» de una lección.
func guide_lesson(l: Dictionary) -> void:
	var g: String = l.guide
	if g.begins_with("pin:"):
		pin(g.get_slice(":", 1), g.get_slice(":", 2))
	else:
		practices.begin(g, true)
	_touch()

## Lo que hay que resaltar en la ventana abierta: «building», «recipe» o «button».
func focus(kind: String) -> String:
	return step.get("focus", {}).get(kind, "") if guide_visible() else ""

## Todo lo que hay que resaltar, para saber si ha cambiado con la ventana abierta.
func asks() -> Array:
	return [focus("building"), focus("recipe"), focus("button")]

## Si la historia no avanza en mucho rato, ofrece la guía una vez por misión.
func _offer_help() -> void:
	var q := Quests.current_main()
	var goal := str(q.get("id", ""))
	var objs: Array = q.get("obj", [])
	for i in objs.size():
		goal += "/%d" % Quests.objective_value(q.id, i, objs[i])
	if goal != _goal:
		_goal = goal
		_lost = 0.0
	if q.is_empty() or guide_visible() or mode() == "off" or hud.window != null or hud.talking():
		return
	if _lost > LOST_BUSY or (_lost > LOST and _idle > IDLE):
		var offered: Dictionary = Game.guide_state.get_or_add("offered", {})
		if not offered.has(q.id):
			offered[q.id] = true
			_offer = 25.0
			Sfx.play("ui_open", -10.0)
			hud.toast(tr("gd_offer"), UiTheme.GOLD)

# ------------------------------------------------------------------ primeros pasos
func _revealed(part: String) -> bool:
	if not act1_on():
		return true
	var done: int = Quests.act1_progress()[0]
	match part:
		"radar", "action:quests": return done >= 1
		"power", "action:build": return done >= 2
		"action:inventory": return not Game.inventory.is_empty()
		"action:pulse": return done >= 5 or Clock.day > 1 or Clock.hour >= 14.5
		"action:scan", "action:map": return done >= 5
	return true

func _on_quest() -> void:
	_touch()
	var g: Dictionary = Game.guide_state
	if not g.has("act1") or g.act1:
		return
	var p := Quests.act1_progress()
	if p[0] < p[1]:
		return
	g.act1 = true
	if mode() == "full":
		hud.after_talk(_graduate)

func _open_summary() -> void:
	if summary_open():
		summary.free()
	lessons.card.dismiss()
	summary = Summary.new()
	summary.hud = hud
	hud.root.add_child(summary)

func _graduate() -> void:
	_open_summary()
	summary.graduation()
	summary.open()
	lessons.mark("guide_key", "seen")
	Sfx.play("part_found", -2.0)

func _recap() -> void:
	_open_summary()
	summary.recap(Quests.title_of(tracked()), _plan().get("text", ""))
	summary.open()

# ------------------------------------------------------------------ dibujo
func _light(action: String) -> void:
	if action == _lit:
		return
	if _lit != "":
		hud.highlight_action(_lit, false)
	_lit = action
	if action != "":
		hud.highlight_action(action, true)

## Caja bajo el objetivo: el siguiente paso con sus teclas, para qué sirve y, si hace falta,
## una pista. Se rehace solo cuando cambia algo; el texto y la distancia, siempre.
func _draw_box(on: bool) -> void:
	var fresh: bool = on and step.sig != _sig
	if fresh:
		_sig = step.sig
		_stuck = 0.0
		_ask_hint = false
	var hint: bool = on and step.hint != "" and (_ask_hint or _stuck > (STUCK_WAIT if step.wait else STUCK))
	var look := ""
	if practices.won != "":
		look = "won:" + practices.won
	elif on:
		var have := []
		for id in step.get("cost", {}):
			have.append(Game.count(id))
		look = str([_sig, step.keys, step.note, step.get("for", ""), have, hint, act1_on(), Practices.on()])
	elif mode() != "off" and not Quests.active().is_empty():
		look = "ask" if _offer <= 0.0 else "offer"
	if look != _look:
		_look = look
		_rebuild_box(on, hint)
		if fresh:
			hud.guide_box.modulate = Color(1.5, 1.4, 1.1, 0.4)
			hud.guide_box.create_tween().tween_property(hud.guide_box, "modulate", Color.WHITE, 0.35)
	if on:
		_text.text = step.text
		var d := -1.0
		if step.pos != null:
			var me: Vector3 = Game.world.player.global_position
			d = Vector2(step.pos.x - me.x, step.pos.z - me.z).length()
		_dist.text = "%d m" % int(round(d)) if d > 5.0 else ""

func _rebuild_box(on: bool, hint: bool) -> void:
	var box: VBoxContainer = hud.guide_box
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	if _look == "":
		return
	box.add_child(HSeparator.new())
	if practices.won != "":
		_cheer(box)
		return
	if not on:
		var row := UiTheme.key_hint("G", tr("gd_ask"), 14, UiTheme.GOLD if _look == "offer" else UiTheme.DIM)
		box.add_child(row)
		if _look == "offer":
			UiTheme.glow(row, UiTheme.GOLD, 9.0)
		return
	# Una práctica se distingue de la misión: rosa y con el nombre de lo que se aprende.
	var practice: String = Practices.get_def(Practices.on()).get("lesson", "")
	var tint := UiTheme.CYAN if step.wait else (UiTheme.PINK if practice != "" else UiTheme.GOLD)
	var v := _frame(box, tint)
	var head := HBoxContainer.new()
	v.add_child(head)
	var hl := UiTheme.title(tr("gd_title").to_upper() if practice == "" else "%s · %s" % [tr("pr_title").to_upper(), Lessons.text(practice, "title")], 12, tint)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.clip_text = true
	hl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(hl)
	_dist = UiTheme.title("", 13, UiTheme.GOLD)
	head.add_child(_dist)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	v.add_child(row)
	if step.keys != "":
		var caps := HBoxContainer.new()
		caps.add_theme_constant_override("separation", 4)
		caps.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(caps)
		for k in String(step.keys).split("+", false):
			caps.add_child(UiTheme.keycap(k, 15))
	_text = UiTheme.title(step.text, 17, UiTheme.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.custom_minimum_size = Vector2(150, 0)
	row.add_child(_text)
	if step.has("cost"):
		var cr := HBoxContainer.new()
		cr.add_theme_constant_override("separation", 8)
		v.add_child(cr)
		if step.get("for", "") != "":
			cr.add_child(UiTheme.label(tr("gd_for").format({"x": step["for"]}), 13, UiTheme.DIM))
		var chips := UiTheme.cost_row(step.cost, 13)
		chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cr.add_child(chips)
	if step.note != "":
		v.add_child(UiTheme.wrap(step.note, 14, Color("c8dcd8"), 300))
	if hint:
		var hr := HBoxContainer.new()
		hr.add_theme_constant_override("separation", 6)
		v.add_child(hr)
		var star := UiTheme.tex_rect(UiTheme.glyph("star"), 14, UiTheme.PINK)
		star.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hr.add_child(star)
		hr.add_child(UiTheme.wrap(step.hint, 14, Color("ffc4f0"), 280))
	var foot := HBoxContainer.new()
	box.add_child(foot)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if practice != "":
		foot.add_child(gap)
		foot.add_child(UiTheme.key_hint("G", tr("pr_later"), 12, UiTheme.DIM))
	elif act1_on():
		if step.hint != "" and not hint:
			foot.add_child(UiTheme.key_hint("G", tr("gd_hint"), 12, UiTheme.DIM))
		foot.add_child(gap)
		var sk := Button.new()
		sk.text = tr("gd_skip")
		sk.theme_type_variation = "FlatButton"
		sk.focus_mode = Control.FOCUS_NONE
		sk.add_theme_font_size_override("font_size", 12)
		sk.add_theme_color_override("font_color", UiTheme.DIM)
		sk.pressed.connect(skip)
		foot.add_child(sk)
	else:
		foot.add_child(gap)
		foot.add_child(UiTheme.key_hint("G", tr("gd_hide"), 12, UiTheme.DIM))

## Recuadro con una raya de color a la izquierda, dentro de la ficha del objetivo.
func _frame(box: Control, tint: Color) -> VBoxContainer:
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(tint, 0.08)
	sb.border_color = tint
	sb.border_width_left = 3
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 12
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 8
	frame.add_theme_stylebox_override("panel", sb)
	box.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	frame.add_child(v)
	return v

## Práctica aprendida: visto bueno y el nombre de lo que ya se sabe hacer.
func _cheer(box: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_frame(box, UiTheme.GREEN).add_child(row)
	row.add_child(UiTheme.tex_rect(UiTheme.glyph("check"), 26, UiTheme.GREEN))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	v.add_child(UiTheme.title(tr("pr_done"), 17, UiTheme.GREEN))
	v.add_child(UiTheme.label(Lessons.text(practices.won, "title"), 14, UiTheme.TEXT))
	box.modulate = Color(1.6, 1.8, 1.4, 0.3)
	box.create_tween().tween_property(box, "modulate", Color.WHITE, 0.4)
