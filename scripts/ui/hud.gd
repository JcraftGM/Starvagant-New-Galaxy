extends CanvasLayer
## HUD principal: reloj y fase, batería, energía de la colonia, misiones, avisos,
## diálogos, números flotantes, indicador del escáner y ventanas (construir, estación,
## robots, mapa, inventario, pausa).

const PHASE_COLORS := {"blue": Color("6fa8ff"), "mixed": Color("c08cff"), "pink": Color("ff8ad0"), "night": Color("4fd8c8")}

var root: Control
var clock_label: Label
var phase_label: Label
var phase_bar: ProgressBar
var day_label: Label
var battery_bar: ProgressBar
var battery_label: Label
var power_label: Label
var quest_box: VBoxContainer
var prompt: PanelContainer
var prompt_label: Label
var harvest_bar: ProgressBar
var toast_box: VBoxContainer
var dialog: PanelContainer
var dialog_name: Label
var dialog_text: RichTextLabel
var res_box: HFlowContainer
var floaters: Control
var scan_arrow: Control
var scan_label: Label
var scan_target := Vector3.INF
var scan_t := 0.0
var markers: Control
var window: Control = null
var build_ctrl: Node
var _dialog_queue: Array = []
var _dialog_t := 0.0
var _dialog_chars := 0.0
var _hint_label: Label

func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	_build_status()
	_build_quests()
	_build_prompt()
	_build_toasts()
	_build_dialog()
	_build_resources()
	floaters = Control.new()
	floaters.set_anchors_preset(Control.PRESET_FULL_RECT)
	floaters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(floaters)
	markers = Control.new()
	markers.set_anchors_preset(Control.PRESET_FULL_RECT)
	markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(markers)
	_build_scan()
	_hint_label = UiTheme.label(tr("hint_controls"), 14, UiTheme.DIM)
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hint_label.position = Vector2(16, -30)
	_hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_hint_label)
	build_ctrl = preload("res://scripts/ui/build_controller.gd").new()
	add_child(build_ctrl)
	Events.toast.connect(toast)
	Events.say.connect(say)
	Events.item_gained.connect(_on_item)
	Events.quest_updated.connect(_refresh_quests)
	Events.inventory_changed.connect(_refresh_resources)
	Events.open_station.connect(open_station)
	Events.part_found.connect(func(p): Sfx.play("part_found"); toast(tr("toast_part_found") + " " + tr("part_" + p), UiTheme.GOLD))
	Events.unlocked.connect(_on_unlocked)
	Events.phase_changed.connect(_on_phase)
	_refresh_quests()
	_refresh_resources()

# ------------------------------------------------------------------ construcción del HUD
func _panel(anchor: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(anchor)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	return p

func _build_status() -> void:
	var p := _panel(Control.PRESET_TOP_LEFT)
	p.position = Vector2(14, 14)
	p.custom_minimum_size = Vector2(300, 0)
	var v := VBoxContainer.new()
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	clock_label = UiTheme.label("00:00", 30)
	h.add_child(clock_label)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 0)
	h.add_child(v2)
	phase_label = UiTheme.label("", 16)
	v2.add_child(phase_label)
	day_label = UiTheme.label("", 13, UiTheme.DIM)
	v2.add_child(day_label)
	phase_bar = ProgressBar.new()
	phase_bar.custom_minimum_size = Vector2(0, 5)
	phase_bar.show_percentage = false
	phase_bar.max_value = 1.0
	v.add_child(phase_bar)
	var hb := HBoxContainer.new()
	v.add_child(hb)
	hb.add_child(UiTheme.label(tr("ui_battery"), 14, UiTheme.DIM))
	battery_bar = ProgressBar.new()
	battery_bar.custom_minimum_size = Vector2(150, 14)
	battery_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battery_bar.show_percentage = false
	hb.add_child(battery_bar)
	battery_label = UiTheme.label("", 14)
	hb.add_child(battery_label)
	power_label = UiTheme.label("", 13, UiTheme.DIM)
	v.add_child(power_label)

func _build_quests() -> void:
	var p := _panel(Control.PRESET_TOP_RIGHT)
	p.position = Vector2(-14, 14)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.custom_minimum_size = Vector2(340, 0)
	quest_box = VBoxContainer.new()
	p.add_child(quest_box)

func _build_prompt() -> void:
	prompt = _panel(Control.PRESET_CENTER_BOTTOM)
	prompt.position.y = -190
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	prompt.add_child(v)
	prompt_label = UiTheme.label("", 18)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(prompt_label)
	harvest_bar = ProgressBar.new()
	harvest_bar.custom_minimum_size = Vector2(220, 8)
	harvest_bar.max_value = 1.0
	harvest_bar.show_percentage = false
	v.add_child(harvest_bar)
	prompt.visible = false

func _build_toasts() -> void:
	toast_box = VBoxContainer.new()
	toast_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	toast_box.position = Vector2(-20, 40)
	toast_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	toast_box.alignment = BoxContainer.ALIGNMENT_END
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_box)

func _build_dialog() -> void:
	dialog = _panel(Control.PRESET_CENTER_BOTTOM)
	dialog.position.y = -24
	dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dialog.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dialog.custom_minimum_size = Vector2(760, 0)
	var v := VBoxContainer.new()
	dialog.add_child(v)
	dialog_name = UiTheme.label("", 16, UiTheme.CYAN)
	v.add_child(dialog_name)
	dialog_text = RichTextLabel.new()
	dialog_text.fit_content = true
	dialog_text.bbcode_enabled = true
	dialog_text.custom_minimum_size = Vector2(740, 0)
	dialog_text.add_theme_font_size_override("normal_font_size", 19)
	dialog_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(dialog_text)
	dialog.visible = false

func _build_resources() -> void:
	var p := _panel(Control.PRESET_BOTTOM_LEFT)
	p.position = Vector2(14, -50)
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.custom_minimum_size = Vector2(300, 0)
	res_box = HFlowContainer.new()
	res_box.custom_minimum_size = Vector2(380, 0)
	res_box.add_theme_constant_override("h_separation", 12)
	p.add_child(res_box)

func _build_scan() -> void:
	scan_arrow = Control.new()
	scan_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scan_arrow.custom_minimum_size = Vector2(40, 40)
	scan_arrow.draw.connect(func():
		var pts := PackedVector2Array([Vector2(20, 0), Vector2(-12, -12), Vector2(-4, 0), Vector2(-12, 12)])
		scan_arrow.draw_colored_polygon(pts, UiTheme.GOLD)
		scan_arrow.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.6), 2.0))
	root.add_child(scan_arrow)
	scan_label = UiTheme.label("", 16, UiTheme.GOLD)
	root.add_child(scan_label)
	scan_arrow.visible = false
	scan_label.visible = false

# ------------------------------------------------------------------ actualización
func _process(delta: float) -> void:
	var w: Node = Game.world
	if w == null:
		return
	clock_label.text = Clock.clock_text()
	phase_label.text = tr("phase_" + Clock.phase) + ("  ◆" if Clock.phase == "mixed" else "")
	phase_label.add_theme_color_override("font_color", PHASE_COLORS.get(Clock.phase, Color.WHITE))
	day_label.text = "%s · %s %d" % [tr("planet_" + w.planet_id), tr("ui_day"), Clock.day]
	phase_bar.value = Clock.phase_progress()
	battery_bar.max_value = Game.battery_max
	battery_bar.value = Game.battery
	battery_label.text = "%d" % int(Game.battery)
	power_label.text = tr("ui_power") % [Game.power_produced, Game.power_consumed, Game.power_stored, Game.power_capacity]
	_update_prompt(w)
	_update_dialog(delta)
	_update_scan(delta, w)
	_update_markers(w)

func _update_prompt(w: Node) -> void:
	var p: Node = w.player
	if window != null or build_ctrl.active or p.driving:
		prompt.visible = p.driving and w.vehicle != null
		if prompt.visible:
			prompt_label.text = tr("prompt_exit_vehicle")
			harvest_bar.visible = false
		return
	var hp: float = p.harvest_progress()
	if hp >= 0.0:
		prompt.visible = true
		harvest_bar.visible = true
		harvest_bar.value = hp
		return
	harvest_bar.visible = false
	if p.target_building != null:
		prompt.visible = true
		prompt_label.text = "[E] " + tr("bld_" + p.target_building.id)
		return
	if not p.target.is_empty():
		var t: Dictionary = p.target.thing
		var kd := Kinds.get_kind(t.k)
		var txt := "[E] %s %s" % [tr(kd.get("verb", "act_take")), tr("thing_" + t.k)]
		if kd.has("need") and not Clock.phase in kd.need:
			txt += "  (" + tr("need_" + kd.need[0]) + ")"
		prompt_label.text = txt
		prompt.visible = true
		return
	if w.vehicle != null and p.global_position.distance_to(w.vehicle.global_position) < 4.0:
		prompt.visible = true
		prompt_label.text = tr("prompt_enter_vehicle")
		return
	prompt.visible = false

func _update_dialog(delta: float) -> void:
	if not dialog.visible:
		if _dialog_queue.size() > 0:
			var d: Array = _dialog_queue.pop_front()
			dialog_name.text = d[0]
			dialog_text.text = d[1]
			dialog_text.visible_characters = 0
			_dialog_chars = 0.0
			_dialog_t = 3.0 + d[1].length() * 0.045
			dialog.visible = true
		return
	var total := dialog_text.get_total_character_count()
	if dialog_text.visible_characters < total:
		_dialog_chars += delta * 55.0
		var prev := dialog_text.visible_characters
		dialog_text.visible_characters = int(_dialog_chars)
		if dialog_text.visible_characters / 3 != prev / 3:
			Sfx.play("typewriter", -16.0, randf_range(0.9, 1.2))
		return
	_dialog_t -= delta
	if _dialog_t <= 0.0:
		dialog.visible = false

func _input(event: InputEvent) -> void:
	if dialog.visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ENTER:
		if dialog_text.visible_characters < dialog_text.get_total_character_count():
			dialog_text.visible_characters = -1
			_dialog_chars = 9999.0
		else:
			_dialog_t = 0.0
		get_viewport().set_input_as_handled()

func say(speaker: String, text: String) -> void:
	if text == "" or text.begins_with("q_") or text.begins_with("rob_"):
		return
	_dialog_queue.append([speaker, text])

func toast(text: String, color: Color = Color.WHITE) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiTheme.label(text, 16, color)
	p.add_child(l)
	toast_box.add_child(p)
	while toast_box.get_child_count() > 6:
		toast_box.get_child(0).free()
	var tw := p.create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

func _on_item(id: String, amount: int, pos: Vector3) -> void:
	if pos == Vector3.INF or Game.world == null:
		return
	var cam: Camera3D = Game.world.camera_rig.camera
	if cam.is_position_behind(pos):
		return
	var sp := cam.unproject_position(pos)
	var l := UiTheme.label("+%d %s" % [amount, tr("item_" + id)], 18, Data.item_color(id).lightened(0.3))
	l.position = sp - Vector2(40, 0)
	floaters.add_child(l)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", sp.y - 60.0, 1.4).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 1.4).set_delay(0.6)
	tw.chain().tween_callback(l.queue_free)

func _on_unlocked(f: String) -> void:
	if f.begins_with("part_") or f.begins_with("upgrade_") or f.begins_with("planet_"):
		return
	if tr("unlock_" + f) != "unlock_" + f:
		toast(tr("unlock_" + f), UiTheme.GREEN)

func _on_phase(p: String) -> void:
	toast(tr("phase_start_" + p), PHASE_COLORS.get(p, Color.WHITE))

func _refresh_quests() -> void:
	for c in quest_box.get_children():
		c.queue_free()
	quest_box.add_child(UiTheme.label(tr("ui_missions"), 14, UiTheme.DIM))
	for a in Quests.active():
		var q: Dictionary = a.def
		var title := tr("q_%s_title" % q.id) if not q.get("virtual", false) else tr("q_travel_title")
		var col := UiTheme.GOLD if a.owner == "main" else Color(Data.robots.get(a.owner, {}).get("color", "#ffffff"))
		var who: String = "" if a.owner == "main" else Data.robots.get(a.owner, {}).get("name", "") + ": "
		quest_box.add_child(UiTheme.label(who + title, 17, col))
		for line in Quests.text_for(q):
			var done: bool = line[1] >= line[2]
			var txt: String = ("● " if done else "○ ") + line[0]
			if line[2] > 1:
				txt += "  %d/%d" % [line[1], line[2]]
			var l := UiTheme.label(txt, 15, UiTheme.GREEN if done else UiTheme.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(320, 0)
			quest_box.add_child(l)

func _refresh_resources() -> void:
	for c in res_box.get_children():
		c.queue_free()
	var ids: Array = Game.inventory.keys()
	ids.sort_custom(func(a, b): return Data.items.get(a, {}).get("tier", 9) < Data.items.get(b, {}).get("tier", 9))
	for id in ids:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		h.add_child(UiTheme.swatch(Data.item_color(id), 12))
		h.add_child(UiTheme.label("%s %d" % [tr("item_" + id), Game.count(id)], 14))
		res_box.add_child(h)
	_refresh_quests()

# ------------------------------------------------------------------ escáner y marcadores
func show_scan(f: Dictionary, dist: float) -> void:
	var w: Node = Game.world
	var p: Vector2 = f.pos
	scan_target = Vector3(p.x, w.height_at(p.x, p.y) + 1.0, p.y)
	scan_t = 7.0
	var approx := int(round(dist / 25.0) * 25.0)
	scan_label.text = tr("scan_signal") % [tr("thing_" + f.kind), maxi(approx, 10)]

func _update_scan(delta: float, w: Node) -> void:
	scan_t -= delta
	var show := scan_t > 0.0
	scan_arrow.visible = show
	scan_label.visible = show
	if not show:
		return
	var cam: Camera3D = w.camera_rig.camera
	var vp := root.get_viewport_rect().size
	var center := vp * 0.5
	var sp: Vector2
	var dir3: Vector3 = scan_target - w.player.global_position
	var behind := cam.is_position_behind(scan_target)
	sp = cam.unproject_position(scan_target)
	var dir := (sp - center)
	if behind:
		dir = -dir
	var margin := 60.0
	var inside := not behind and sp.x > margin and sp.y > margin and sp.x < vp.x - margin and sp.y < vp.y - margin
	var pos: Vector2
	if inside:
		pos = sp
	else:
		var d := dir.normalized()
		var tx := (vp.x * 0.5 - margin) / maxf(absf(d.x), 0.001)
		var ty := (vp.y * 0.5 - margin) / maxf(absf(d.y), 0.001)
		pos = center + d * minf(tx, ty)
	scan_arrow.position = pos - Vector2(20, 20)
	scan_arrow.pivot_offset = Vector2(20, 20)
	scan_arrow.rotation = dir.angle()
	scan_label.position = pos + Vector2(-60, 26)
	var dist := Vector2(dir3.x, dir3.z).length()
	if dist < 12.0:
		scan_t = 0.0

func _update_markers(w: Node) -> void:
	# Con el radar, las piezas restantes se marcan siempre en pantalla.
	for c in markers.get_children():
		c.queue_free()
	if not Game.has_flag("radar") or w.planet_id != "fronda":
		return
	var cam: Camera3D = w.camera_rig.camera
	var vp := root.get_viewport_rect().size
	for f in w.features:
		if f.kind != "part" or Game.planet_state().harvested.has(f.id):
			continue
		var p := Vector3(f.pos.x, w.height_at(f.pos.x, f.pos.y) + 2.0, f.pos.y)
		if cam.is_position_behind(p):
			continue
		var sp := cam.unproject_position(p)
		sp.x = clampf(sp.x, 30, vp.x - 30)
		sp.y = clampf(sp.y, 30, vp.y - 30)
		var d := int(Vector2(f.pos.x - w.player.global_position.x, f.pos.y - w.player.global_position.z).length())
		var l := UiTheme.label("◆ %s %dm" % [tr("part_" + f.part), d], 13, UiTheme.GOLD)
		l.position = sp
		markers.add_child(l)

# ------------------------------------------------------------------ ventanas
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if build_ctrl.active:
			build_ctrl.cancel()
		elif window != null:
			close_window()
		else:
			open_window(preload("res://scripts/ui/pause_menu.gd").new())
		get_viewport().set_input_as_handled()
		return
	if window != null or build_ctrl.active:
		return
	if event.is_action_pressed("build"):
		open_window(preload("res://scripts/ui/build_menu.gd").new())
	elif event.is_action_pressed("inventory"):
		open_window(preload("res://scripts/ui/inventory_panel.gd").new())
	elif event.is_action_pressed("map"):
		open_window(preload("res://scripts/ui/map_panel.gd").new())
	elif event.is_action_pressed("companions") and Game.companions.size() > 0:
		open_window(preload("res://scripts/ui/companions_panel.gd").new())
	elif event.is_action_pressed("quests"):
		open_window(preload("res://scripts/ui/journal_panel.gd").new())

func open_station(b: Node) -> void:
	if window != null:
		return
	var s := preload("res://scripts/ui/station_panel.gd").new()
	s.building = b
	open_window(s)

func open_window(w: Control) -> void:
	if window != null:
		close_window()
	window = w
	w.hud = self
	root.add_child(w)
	Sfx.play("ui_open", -8.0)
	if Game.world:
		Game.world.player.input_locked = true

func close_window() -> void:
	if window == null:
		return
	window.queue_free()
	window = null
	get_tree().paused = false
	Sfx.play("ui_close", -8.0)
	if Game.world:
		Game.world.player.input_locked = false
