extends Node
## Tutorial guiado de los primeros pasos y consejos de contexto.
## Cada paso muestra una tarjeta con teclas y avanza solo cuando el jugador lo hace.
## Lo completado se guarda como banderas «tut_<paso>» en la partida.

var hud: Node
var card: PanelContainer
var _head: Label
var _title: Label
var _text: Label
var _keys: HBoxContainer
var _dots: HBoxContainer
var _skip: Button
var _ok: Button
var _step := -1
var _t := 0.0
var _start_pos := Vector3.INF
var _cam_yaw := 0.0
var _cam_dist := 0.0
var _done_flash := false
var _tip_queue: Array = []
var _tip_active := false

## [id, glifo de la barra a resaltar, teclas, segundos si es informativo (0 = espera acción)]
const STEPS := [
	["move", "", "W+A+S+D", 0],
	["camera", "", "Q+R", 0],
	["harvest", "", "E", 0],
	["battery", "", "", 9],
	["scan", "scan", "F", 0],
	["build_menu", "build", "B", 0],
	["place", "", "", 0],
	["station", "", "E", 0],
	["journal", "quests", "J", 0],
	["map", "map", "M", 0],
	["done", "help", "F1", 9],
]

func _ready() -> void:
	_build_card()
	Events.item_gained.connect(func(_i, _a, _p): _event("harvest"))
	Events.building_placed.connect(func(id, _n): if id != "beacon": _event("place"))
	Events.window_opened.connect(_on_window)
	Events.phase_changed.connect(func(p): if p == "night": tip("night"))
	Events.part_found.connect(func(_p): tip("part"))
	Events.companions_changed.connect(func(): if Game.companions.size() > 0: tip("robots"))
	Events.unlocked.connect(func(f):
		if f == "upgrade_rover" or f == "rover":
			tip("rover"))
	await get_tree().process_frame
	if Game.has_flag("tutorial_done") or not Loc.get_setting("general", "tutorial", true):
		Game.flags["tutorial_done"] = true
	else:
		_next()

# ------------------------------------------------------------------ tarjeta
func _build_card() -> void:
	card = PanelContainer.new()
	card.theme_type_variation = "TutorialPanel"
	card.custom_minimum_size = Vector2(360, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.root.add_child(card)
	hud.place(card, Control.PRESET_CENTER_LEFT, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	h.add_child(UiTheme.tex_rect(UiTheme.glyph("star"), 16, UiTheme.PINK))
	_head = UiTheme.title("", 13, UiTheme.PINK)
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_head)
	_skip = Button.new()
	_skip.text = tr("tut_skip")
	_skip.theme_type_variation = "FlatButton"
	_skip.add_theme_font_size_override("font_size", 13)
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.pressed.connect(skip)
	h.add_child(_skip)
	_title = UiTheme.title("", 21, UiTheme.TEXT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(320, 0)
	v.add_child(_title)
	_text = UiTheme.wrap("", 16, Color("d0e4e0"), 320)
	v.add_child(_text)
	_keys = HBoxContainer.new()
	_keys.add_theme_constant_override("separation", 6)
	v.add_child(_keys)
	var bottom := HBoxContainer.new()
	v.add_child(bottom)
	_dots = HBoxContainer.new()
	_dots.add_theme_constant_override("separation", 5)
	_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(_dots)
	_ok = Button.new()
	_ok.text = tr("tut_ok")
	_ok.theme_type_variation = "PrimaryButton"
	_ok.focus_mode = Control.FOCUS_NONE
	_ok.pressed.connect(_on_ok)
	bottom.add_child(_ok)
	card.visible = false

func _show(head: String, title_key: String, text_key: String, keys: String, show_ok: bool, dots: int, dot_i: int) -> void:
	_head.text = head
	_title.text = tr(title_key)
	_text.text = tr(text_key)
	for c in _keys.get_children():
		c.queue_free()
	if keys != "":
		for k in keys.split("+"):
			_keys.add_child(UiTheme.keycap(k, 17))
	_keys.visible = keys != ""
	for c in _dots.get_children():
		c.queue_free()
	for i in dots:
		var d := UiTheme.swatch(UiTheme.PINK if i <= dot_i else Color(1, 1, 1, 0.15), 8)
		_dots.add_child(d)
	_ok.visible = show_ok
	card.visible = true
	card.modulate.a = 0.0
	card.position.x = -40
	var tw := card.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, 0.25)
	tw.tween_property(card, "position:x", 16.0, 0.3)

# ------------------------------------------------------------------ pasos
func _next() -> void:
	if _step >= 0 and _step < STEPS.size():
		hud.highlight_action(STEPS[_step][1], false)
	_step += 1
	while _step < STEPS.size() and Game.has_flag("tut_" + STEPS[_step][0]):
		_step += 1
	if _step >= STEPS.size():
		Game.flags["tutorial_done"] = true
		card.visible = false
		_pump_tips()
		return
	var s: Array = STEPS[_step]
	_t = 0.0
	_done_flash = false
	var w: Node = Game.world
	if w:
		_start_pos = w.player.global_position
		_cam_yaw = w.camera_rig.yaw_target
		_cam_dist = w.camera_rig.distance_target
	_skip.visible = true
	_show(tr("tut_header") % [_step + 1, STEPS.size()], "tut_%s_title" % s[0], "tut_%s_text" % s[0], s[2], s[3] > 0, STEPS.size(), _step)
	if s[1] != "":
		hud.highlight_action(s[1], true)

func _complete() -> void:
	if _done_flash or _step < 0 or _step >= STEPS.size():
		return
	_done_flash = true
	Game.flags["tut_" + STEPS[_step][0]] = true
	Sfx.play("done", -8.0)
	_title.add_theme_color_override("font_color", UiTheme.GREEN)
	var tw := card.create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(card, "modulate:a", 0.0, 0.2)
	tw.tween_callback(func():
		_title.remove_theme_color_override("font_color")
		_title.add_theme_color_override("font_color", UiTheme.TEXT)
		_next())

func _event(kind: String) -> void:
	if _step >= 0 and _step < STEPS.size() and STEPS[_step][0] == kind:
		_complete()

func _on_window(kind: String) -> void:
	match kind:
		"build_menu": _event("build_menu")
		"station_panel": _event("station")
		"journal_panel": _event("journal")
		"map_panel": _event("map")

func _on_ok() -> void:
	if _tip_active:
		_close_tip()
	else:
		_complete()

func skip() -> void:
	if _step >= 0 and _step < STEPS.size():
		hud.highlight_action(STEPS[_step][1], false)
	_step = STEPS.size()
	Game.flags["tutorial_done"] = true
	card.visible = false
	hud.toast(tr("tut_skipped"), UiTheme.PINK)

func active() -> bool:
	return _step >= 0 and _step < STEPS.size()

func _process(delta: float) -> void:
	var w: Node = Game.world
	if w and Game.battery < Game.battery_max * 0.25 and Game.has_flag("tutorial_done"):
		tip("battery")
	if w == null or not active() or _done_flash:
		return
	_t += delta
	var s: Array = STEPS[_step]
	card.modulate.a = 0.25 if hud.window != null and s[0] != "place" else (1.0 if card.modulate.a > 0.2 else card.modulate.a)
	match s[0]:
		"move":
			if w.player.global_position.distance_to(_start_pos) > 10.0:
				_complete()
		"camera":
			if absf(w.camera_rig.yaw_target - _cam_yaw) > 1.0 or absf(w.camera_rig.distance_target - _cam_dist) > 3.0:
				_complete()
		"scan":
			if w.player._scan_cd > 0.0:
				_complete()
		"build_menu":
			if hud.build_ctrl.active:
				_complete()
		_:
			if s[3] > 0 and _t >= s[3]:
				_complete()

# ------------------------------------------------------------------ consejos de contexto
func tip(id: String) -> void:
	if Game.has_flag("tip_" + id) or not Loc.get_setting("general", "tutorial", true):
		return
	Game.flags["tip_" + id] = true
	_tip_queue.append(id)
	_pump_tips()

func _pump_tips() -> void:
	if active() or _tip_active or _tip_queue.is_empty():
		return
	var id: String = _tip_queue.pop_front()
	_tip_active = true
	_skip.visible = false
	_show(tr("tip_header"), "tip_%s_title" % id, "tip_%s_text" % id, "", true, 0, 0)
	var tw := card.create_tween()
	tw.tween_interval(14.0)
	tw.tween_callback(func(): if _tip_active: _close_tip())

func _close_tip() -> void:
	_tip_active = false
	card.visible = false
	_pump_tips()
