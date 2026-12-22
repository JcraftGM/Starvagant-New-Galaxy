extends CanvasLayer
## HUD principal.
## Arriba a la izquierda: reloj, fase, franja del día, batería y energía.
## Arriba a la derecha: objetivo actual y la guía. Abajo: recursos, barra de acciones
## clicable y radar. Además: avisos, diálogos con retrato, números flotantes, escáner y
## ventanas (construir, estación, robots, mapa, inventario, diario, ayuda, pausa).
## Todo lo que enseña a jugar lo coordina tutorial.gd, que también decide qué partes de la
## interfaz se ven en los primeros pasos (reveal).

const PHASE_COLORS := {"blue": Color("6fa8ff"), "mixed": Color("c08cff"), "pink": Color("ff8ad0"), "night": Color("4fd8c8")}
const HUD_RES := ["wood", "fiber", "stone", "iron_ore", "copper_ore", "scrap", "crystal", "pollen", "sap"]
const PROMPT_MARGIN := 112       # del borde de abajo a la indicación de «E …»
const BAR_W := 76.0              # ancho de los botones de la barra, y lo mínimo que encogen
const BAR_MIN := 60.0
const RES_ROOM := 366.0          # lo que ocupan los recursos (o el radar) en su esquina, con margen

var root: Control
var clock_label: Label
var phase_label: Label
var phase_icon: TextureRect
var day_label: Label
var day_strip: Control
var battery_bar: ProgressBar
var battery_label: Label
var power_label: Label
var power_row: HBoxContainer
var status_box: VBoxContainer   # las mecánicas añaden aquí sus filas de estado
var quest_box: VBoxContainer
var guide_box: VBoxContainer
var prompt: PanelContainer
var prompt_row: HBoxContainer
var harvest_bar: ProgressBar
var toast_box: VBoxContainer
var dialog: PanelContainer
var dialog_name: Label
var dialog_portrait: TextureRect
var dialog_text: RichTextLabel
var dialog_next: Control
var res_grid: GridContainer
var floaters: Control
var scan_arrow: Control
var scan_label: Label
var scan_target := Vector3.INF
var scan_t := 0.0
var markers: Control
var radar: Control
var action_bar: HBoxContainer
var _help_dot: Control
var _action_buttons := {}
var _action_seps := {}          # botón -> separador que va detrás
var _shown_when := {}           # botón de una mecánica -> Callable que dice si se enseña
var _hidden := {}               # partes de la interfaz que la guía aún no ha mostrado
var window: Control = null
var backdrop: ColorRect
var build_ctrl: Node
var tutorial: Node
var _dialog_queue: Array = []
var _dialog_t := 0.0
var _dialog_chars := 0.0
var _last_counts := {}
var _quest_dirty := true

func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	floaters = _layer()
	markers = _layer()
	_build_status()
	_build_quests()
	_build_resources()
	_build_action_bar()
	_build_radar()
	_build_prompt()
	_build_toasts()
	_build_dialog()
	_build_scan()
	backdrop = ColorRect.new()
	backdrop.color = Color(0.0, 0.02, 0.04, 0.55)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.visible = false
	backdrop.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			close_window())
	root.add_child(backdrop)
	build_ctrl = preload("res://scripts/ui/build_controller.gd").new()
	add_child(build_ctrl)
	tutorial = preload("res://scripts/ui/tutorial.gd").new()
	tutorial.hud = self
	add_child(tutorial)
	Events.toast.connect(toast)
	Events.say.connect(say)
	Events.item_gained.connect(_on_item)
	Events.quest_updated.connect(func(): _quest_dirty = true)
	Events.inventory_changed.connect(_refresh_resources)
	Events.open_station.connect(open_station)
	Events.part_found.connect(func(p):
		Sfx.play("part_found")
		toast(tr("toast_part_found") + " " + tr("part_" + p), UiTheme.GOLD, "part_" + p))
	Events.unlocked.connect(_on_unlocked)
	Events.phase_changed.connect(_on_phase)
	Events.companions_changed.connect(_refresh_action_bar)
	_refresh_resources()
	root.resized.connect(_fit_bar)
	tutorial.start()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_retranslate.call_deferred()

## Cambio de idioma a media partida: lo que se escribió una sola vez se vuelve a escribir.
func _retranslate() -> void:
	for b: Button in _action_buttons.values():
		var texts: Array = b.get_meta("texts")
		b.tooltip_text = "%s  (%s)" % [tr(texts[0]), texts[2]]
		(b.find_child("Caption", true, false) as Label).text = tr(texts[1])
	_fit_bar()
	status_box.get_parent().tooltip_text = tr("tip_status")
	_refresh_resources()
	if window_kind() == "pause_menu":
		open_window(preload("res://scripts/ui/pause_menu.gd").new())

func _layer() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	return c

func _panel(anchor: int, variation: String = "", margin: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if variation != "":
		p.theme_type_variation = variation
	root.add_child(p)
	place(p, anchor, margin)
	return p

## Ancla un control a una esquina o borde con un margen; crece hacia dentro de la pantalla.
static func place(c: Control, anchor: int, margin: int = 16) -> void:
	c.set_anchors_and_offsets_preset(anchor, Control.PRESET_MODE_MINSIZE, margin)
	match anchor:
		Control.PRESET_TOP_RIGHT, Control.PRESET_CENTER_RIGHT:
			c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_BOTTOM_LEFT:
			c.grow_vertical = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_BOTTOM_RIGHT:
			c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			c.grow_vertical = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_CENTER_BOTTOM:
			c.grow_horizontal = Control.GROW_DIRECTION_BOTH
			c.grow_vertical = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_CENTER_LEFT:
			c.grow_vertical = Control.GROW_DIRECTION_BOTH

# ------------------------------------------------------------------ estado (arriba izquierda)
func _build_status() -> void:
	var p := _panel(Control.PRESET_TOP_LEFT)
	p.custom_minimum_size = Vector2(330, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	clock_label = UiTheme.title("00:00", 34, UiTheme.TEXT)
	h.add_child(clock_label)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", -2)
	v2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v2)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 5)
	v2.add_child(ph)
	phase_icon = UiTheme.tex_rect(UiTheme.glyph("sun"), 18)
	ph.add_child(phase_icon)
	phase_label = UiTheme.title("", 17)
	ph.add_child(phase_label)
	day_label = UiTheme.label("", 14, UiTheme.DIM)
	v2.add_child(day_label)
	# Franja del día: las 4 fases con la hora actual
	day_strip = Control.new()
	day_strip.custom_minimum_size = Vector2(0, 14)
	day_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	day_strip.draw.connect(_draw_day_strip)
	v.add_child(day_strip)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	v.add_child(hb)
	hb.add_child(UiTheme.tex_rect(UiTheme.glyph("battery"), 20, UiTheme.CYAN))
	battery_bar = UiTheme.bar(UiTheme.CYAN, 12)
	battery_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battery_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(battery_bar)
	battery_label = UiTheme.title("", 16, UiTheme.TEXT)
	battery_label.custom_minimum_size = Vector2(36, 0)
	battery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(battery_label)
	power_row = HBoxContainer.new()
	power_row.add_theme_constant_override("separation", 8)
	v.add_child(power_row)
	power_row.add_child(UiTheme.tex_rect(UiTheme.glyph("bolt"), 18, UiTheme.GOLD))
	power_label = UiTheme.label("", 14, UiTheme.DIM)
	power_row.add_child(power_label)
	status_box = v
	p.tooltip_text = tr("tip_status")
	p.mouse_filter = Control.MOUSE_FILTER_PASS

func _draw_day_strip() -> void:
	var s := day_strip.size
	var y := 4.0
	var hgt := s.y - 6.0
	for ph in Clock.phases:
		var x0: float = ph.start / Clock.day_hours * s.x
		var x1: float = ph.end / Clock.day_hours * s.x
		var c: Color = PHASE_COLORS.get(ph.id, Color.WHITE)
		c.a = 0.85 if ph.id == Clock.phase else 0.35
		day_strip.draw_rect(Rect2(x0 + 1, y, x1 - x0 - 2, hgt), c)
	var hx := Clock.hour / Clock.day_hours * s.x
	day_strip.draw_rect(Rect2(hx - 1.5, 0, 3, s.y), Color.WHITE)
	day_strip.draw_colored_polygon(PackedVector2Array([Vector2(hx - 5, 0), Vector2(hx + 5, 0), Vector2(hx, 5)]), Color.WHITE)

# ------------------------------------------------------------------ objetivo (arriba derecha)
func _build_quests() -> void:
	var p := _panel(Control.PRESET_TOP_RIGHT)
	p.custom_minimum_size = Vector2(370, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	quest_box = VBoxContainer.new()
	quest_box.add_theme_constant_override("separation", 4)
	v.add_child(quest_box)
	guide_box = VBoxContainer.new()
	guide_box.add_theme_constant_override("separation", 5)
	v.add_child(guide_box)

func _refresh_quests() -> void:
	_quest_dirty = false
	for c in quest_box.get_children():
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_child(UiTheme.tex_rect(UiTheme.glyph("target"), 16, UiTheme.GOLD))
	var act1: Array = Quests.act1_progress()
	var label_text := tr("ui_objective")
	if tutorial.act1_on():
		label_text = tr("gd_act1").format({"n": mini(act1[0] + 1, act1[1]), "m": act1[1]})
	head.add_child(UiTheme.title(label_text.to_upper(), 13, UiTheme.GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	if not _hidden.has("action:quests"):
		head.add_child(UiTheme.key_hint("J", tr("ui_journal"), 12, UiTheme.DIM))
	quest_box.add_child(head)
	# Con la guía a la vista, de las misiones de los robots solo se enseña la que se está guiando.
	var guided: String = tutorial.tracked().get("id", "") if tutorial.guide_visible() else ""
	var shown_side := 0
	for a in Quests.active():
		var q: Dictionary = a.def
		var main: bool = a.owner == "main"
		var pin: bool = a.owner == "pin"
		if not main and not pin and (shown_side >= 2 or guided not in ["", a.id]):
			continue
		var title := Quests.title_of(q)
		var col := UiTheme.TEXT if main else UiTheme.readable(Color(a.get("color", Data.robots.get(a.owner, {}).get("color", "#ffffff"))))
		if pin:
			quest_box.add_child(HSeparator.new())
			var ph := HBoxContainer.new()
			ph.add_child(UiTheme.tex_rect(UiTheme.glyph("star"), 12, UiTheme.GOLD))
			var pl := UiTheme.label(tr("gd_pinned"), 12, UiTheme.GOLD)
			pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ph.add_child(pl)
			var px := UiTheme.icon_button("close", "", tutorial.unpin, "FlatButton")
			px.add_theme_constant_override("icon_max_width", 12)
			px.focus_mode = Control.FOCUS_NONE
			px.tooltip_text = tr("gd_unpin")
			ph.add_child(px)
			quest_box.add_child(ph)
		elif not main:
			shown_side += 1
			var sep := HSeparator.new()
			quest_box.add_child(sep)
			var who := UiTheme.label(a.get("name", Data.robots.get(a.owner, {}).get("name", "")), 12, col)
			quest_box.add_child(who)
		if not pin:            # en una meta, el objetivo ya lo dice todo
			var tl := UiTheme.title(title, 19 if main else 16, col)
			tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tl.custom_minimum_size = Vector2(340, 0)
			quest_box.add_child(tl)
		for line in Quests.text_for(q):
			var done: bool = line[1] >= line[2]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var ic: Control
			if done:
				ic = UiTheme.tex_rect(UiTheme.glyph("check"), 14, UiTheme.GREEN)
			else:
				ic = UiTheme.swatch(Color(1, 1, 1, 0.0), 10)
				(ic.get_theme_stylebox("panel") as StyleBoxFlat).border_color = UiTheme.DIM
			row.add_child(ic)
			var l := UiTheme.label(line[0], 15, UiTheme.GREEN if done else UiTheme.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.custom_minimum_size = Vector2(240, 0)
			row.add_child(l)
			if line[2] > 1:
				row.add_child(UiTheme.label("%d/%d" % [mini(line[1], line[2]), line[2]], 14, UiTheme.GREEN if done else UiTheme.GOLD))
			quest_box.add_child(row)
			if line[2] > 1 and not done:
				var b := UiTheme.bar(UiTheme.GOLD, 4)
				b.max_value = line[2]
				b.value = line[1]
				quest_box.add_child(b)

# ------------------------------------------------------------------ recursos (abajo izquierda)
func _build_resources() -> void:
	var p := _panel(Control.PRESET_BOTTOM_LEFT, "SoftPanel")
	res_grid = GridContainer.new()
	res_grid.columns = 4
	res_grid.add_theme_constant_override("h_separation", 6)
	res_grid.add_theme_constant_override("v_separation", 6)
	p.add_child(res_grid)

func _refresh_resources() -> void:
	for c in res_grid.get_children():
		c.queue_free()
	var ids: Array = []
	for id in HUD_RES:
		if Game.count(id) > 0 and ids.size() < 8:
			ids.append(id)
	var extra: Array = Game.inventory.keys()
	extra.sort_custom(func(a, b): return Data.items.get(a, {}).get("tier", 9) < Data.items.get(b, {}).get("tier", 9))
	for id in extra:
		if ids.size() >= 8:
			break
		if not id in ids and Game.count(id) > 0:
			ids.append(id)
	for id in ids:
		var slot := PanelContainer.new()
		slot.theme_type_variation = "Slot"
		slot.tooltip_text = tr("item_" + id)
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 2)
		slot.add_child(h)
		h.add_child(UiTheme.item_icon(id, 30))
		var n := UiTheme.title(_short(Game.count(id)), 15, UiTheme.TEXT if Game.room(id) > 0 else UiTheme.RED)
		n.custom_minimum_size = Vector2(30, 0)
		h.add_child(n)
		res_grid.add_child(slot)
		var prev: int = _last_counts.get(id, Game.count(id))
		if Game.count(id) > prev:
			slot.modulate = Color(1.6, 1.6, 1.3)
			slot.create_tween().tween_property(slot, "modulate", Color.WHITE, 0.6)
		_last_counts[id] = Game.count(id)
	res_grid.get_parent().visible = ids.size() > 0
	_quest_dirty = true

func _short(n: int) -> String:
	if n >= 10000:
		return "%dk" % (n / 1000)
	return str(n)

# ------------------------------------------------------------------ barra de acciones (abajo centro)
func _build_action_bar() -> void:
	var p := _panel(Control.PRESET_CENTER_BOTTOM)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	action_bar = HBoxContainer.new()
	action_bar.add_theme_constant_override("separation", 4)
	p.add_child(action_bar)
	var defs := [
		["build", "build", "B", "ui_build"], ["inventory", "inventory", "Tab", "ui_inventory"],
		["map", "map", "M", "ui_map"], ["quests", "journal", "J", "ui_journal"],
		["companions", "robots", "C", "ui_companions"], ["scan", "scan", "F", "ui_scan"],
		["pulse", "pulse", "Space", "ui_pulse"], ["vehicle", "vehicle", "V", "ui_vehicle"],
		["help", "help", "F1", "ui_help"], ["pause", "gear", "Esc", "ui_menu"],
	]
	for d in defs:
		_action_button(d[0], d[1], d[2], d[3], "help_tab_robots" if d[0] == "companions" else d[3])
		if d[0] == "pulse" or d[0] == "vehicle":
			var s := VSeparator.new()
			s.add_theme_constant_override("separation", 6)
			action_bar.add_child(s)
			_action_seps[d[0]] = s
	_refresh_action_bar()

## `tip` y `caption` son claves de texto, para poder cambiar de idioma a media partida.
func _action_button(action: String, glyph: String, key: String, tip: String, caption: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "FlatButton"
	b.custom_minimum_size = Vector2(BAR_W, 66)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "%s  (%s)" % [tr(tip), key]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic := UiTheme.tex_rect(UiTheme.glyph(glyph), 28, UiTheme.TEXT)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var nm := UiTheme.label(tr(caption), 12, UiTheme.TEXT)
	nm.name = "Caption"
	nm.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.clip_text = true
	v.add_child(nm)
	var kc := UiTheme.keycap(key, 9)
	kc.name = "Key"
	kc.modulate.a = 0.75
	b.add_child(kc)
	b.pressed.connect(func(): press_action(action))
	b.set_meta("texts", [tip, caption, key])
	action_bar.add_child(b)
	_action_buttons[action] = b
	return b

## La barra va centrada y a su izquierda están los recursos: cuando se juntan muchos botones se
## estrechan para no pisarlos.
func _fit_bar() -> void:
	var seps: float = _action_seps.values().filter(func(x): return x.visible).size() * 10.0
	var n := _action_buttons.values().filter(func(x): return x.visible).size()
	var room := root.size.x - 2.0 * RES_ROOM - 36.0 - seps
	var w := clampf(floorf(room / maxf(1.0, n)) - 4.0, BAR_MIN, BAR_W)
	for b: Button in _action_buttons.values():
		b.custom_minimum_size.x = w
		var kc: Control = b.get_node("Key")
		kc.position = Vector2(w - (30.0 if b.get_meta("texts")[2].length() <= 2 else 40.0), 2)
		var nm: Label = b.find_child("Caption", true, false)
		var fs := 12
		while fs > 9 and nm.get_theme_font("font").get_string_size(nm.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - 2.0:
			fs -= 1
		nm.add_theme_font_size_override("font_size", fs)

## Botón de una mecánica en la barra, detrás de `after`. `caption` es una clave de texto y `shown`
## dice si ya toca enseñarlo.
func add_action(action: String, glyph: String, key: String, caption: String, shown: Callable, after: String = "pulse") -> void:
	var b := _action_button(action, glyph, key, caption, caption)
	action_bar.move_child(b, _action_buttons[after].get_index() + 1)
	_shown_when[action] = shown
	_refresh_action_bar()

## Los botones de robots y rover aparecen cuando hay robots y rover.
func _refresh_action_bar() -> void:
	if _action_buttons.is_empty():
		return
	for k in _action_buttons:
		var on := not _hidden.has("action:" + k)
		if k == "companions":
			on = on and not Game.companions.is_empty()
		elif k == "vehicle":
			on = on and Game.has_upgrade("rover")
		elif _shown_when.has(k):
			on = on and _shown_when[k].call()
		var b: Button = _action_buttons[k]
		if on and not b.visible and is_inside_tree() and Game.world and Game.world.get("_boot_done"):
			_pop(b)
		b.visible = on
	var mine: Array = ["build", "inventory", "map", "quests", "companions", "scan", "pulse"] + _shown_when.keys()
	_action_seps.pulse.visible = _any_action(mine) and _action_buttons.vehicle.visible
	_action_seps.vehicle.visible = _any_action(mine + ["vehicle"])
	_fit_bar()

func _any_action(list: Array) -> bool:
	return list.any(func(k): return _action_buttons[k].visible)

## Punto rosa sobre el botón de ayuda: hay lecciones que no se han leído.
func help_badge(on: bool) -> void:
	if _help_dot == null:
		if not on:
			return
		_help_dot = UiTheme.swatch(UiTheme.PINK, 11)
		_help_dot.position = Vector2(10, 6)
		_action_buttons.help.add_child(_help_dot)
	_help_dot.visible = on

## Enseña u oculta una parte de la interfaz: «radar», «power» o «action:<botón>».
## Las teclas funcionan siempre, estén o no los botones a la vista.
func reveal(part: String, on: bool) -> void:
	if on != _hidden.has(part):
		return
	if on:
		_hidden.erase(part)
	else:
		_hidden[part] = true
	match part:
		"radar":
			radar.get_parent().visible = on
			if on:
				_pop(radar.get_parent())
		"power":
			power_row.visible = on
		_:
			_refresh_action_bar()
	_quest_dirty = true

## Entrada con un pequeño salto para que se note lo nuevo.
func _pop(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.6, 0.6)
	c.modulate = Color(2.0, 1.9, 1.4, 0.0)
	var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, 0.45)
	tw.tween_property(c, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_CUBIC)
	c.set_meta("pulse_tw", tw)

var parts := {}                # partes de la interfaz que añaden las mecánicas: nombre -> Control

## Rectángulo en pantalla de una parte de la interfaz (para los focos de las lecciones).
func part_rect(part: String) -> Rect2:
	var c: Control = null
	match part:
		"status": c = status_box.get_parent()
		"clock": c = day_strip
		"battery": c = battery_bar.get_parent()
		"power": c = power_row
		"radar": c = radar.get_parent()
		"objective": c = quest_box.get_parent().get_parent()
		"resources": c = res_grid.get_parent()
		"bar": c = action_bar.get_parent()
		_:
			c = _action_buttons.get(part.substr(7)) if part.begins_with("action:") else parts.get(part)
	if c == null or not c.is_visible_in_tree():
		return Rect2()
	return c.get_global_rect()

## Simula la tecla de una acción (para los botones de la barra y el tutorial).
func press_action(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event.call_deferred(up)

func highlight_action(action: String, on: bool) -> void:
	var b: Button = _action_buttons.get(action)
	if b == null:
		return
	if b.has_meta("pulse_tw"):
		(b.get_meta("pulse_tw") as Tween).kill()
		b.remove_meta("pulse_tw")
	b.modulate = Color.WHITE
	b.scale = Vector2.ONE
	if on:
		var tw := b.create_tween().set_loops()
		tw.tween_property(b, "modulate", Color(1.8, 1.4, 2.0), 0.45)
		tw.tween_property(b, "modulate", Color.WHITE, 0.45)
		b.set_meta("pulse_tw", tw)

# ------------------------------------------------------------------ radar (abajo derecha)
func _build_radar() -> void:
	var p := _panel(Control.PRESET_BOTTOM_RIGHT, "SoftPanel")
	radar = Control.new()
	radar.custom_minimum_size = Vector2(176, 176)
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar.draw.connect(_draw_radar)
	p.add_child(radar)

const RADAR_RANGE := 90.0

func _radar_pt(w: Node, world: Vector3, c: Vector2, r: float) -> Vector2:
	var rel: Vector3 = world - w.player.global_position
	var fwd: Vector3 = w.camera_rig.forward_flat()
	var right: Vector3 = w.camera_rig.right_flat()
	var own: Variant = w.interior.get("radar_range") if w.interior != null else null      # un lugar cerrado puede tener su escala
	var far: float = own if own != null else RADAR_RANGE
	var v := Vector2(rel.dot(right), -rel.dot(fwd)) / far * r
	if v.length() > r - 4:
		v = v.normalized() * (r - 4)
	return c + v

func _draw_radar() -> void:
	var w: Node = Game.world
	if w == null:
		return
	var s := radar.size
	var c := s * 0.5
	var r := minf(s.x, s.y) * 0.5 - 2
	radar.draw_circle(c, r, Color(0.02, 0.08, 0.1, 0.75))
	for k in [0.33, 0.66, 1.0]:
		radar.draw_arc(c, r * k, 0, TAU, 48, Color(0.36, 0.95, 1.0, 0.18 if k < 1.0 else 0.5), 1.0, true)
	radar.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(0.36, 0.95, 1.0, 0.1))
	radar.draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(0.36, 0.95, 1.0, 0.1))
	# barrido
	var a := fmod(Time.get_ticks_msec() / 1000.0 * 1.4, TAU)
	for i in 12:
		var aa := a - i * 0.05
		radar.draw_line(c, c + Vector2(cos(aa), sin(aa)) * r, Color(0.36, 0.95, 1.0, 0.16 * (1.0 - i / 12.0)), 2.0)
	if w.interior != null:      # en un lugar cerrado solo se ve lo que hay en él
		w.systems.draw_radar(self, func(p: Vector3): return _radar_pt(w, p, c, r))
		radar.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(5, 5), c + Vector2(-5, 5)]), UiTheme.PINK)
		return
	for b in w.colony.buildings:
		var p := _radar_pt(w, b.global_position, c, r)
		radar.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), UiTheme.CYAN)
	for cd in Game.companions:
		var n: Node = w.companion_node(cd.id)
		if n and is_instance_valid(n):
			radar.draw_circle(_radar_pt(w, n.global_position, c, r), 3.5, Color(Data.robots.get(cd.id, {}).get("color", "#ffffff")))
	if w.vehicle:
		radar.draw_circle(_radar_pt(w, w.vehicle.global_position, c, r), 4.0, Color.WHITE)
	if w.planet_id == "fronda":
		for f in w.features:
			if f.kind == "part" and w.systems.get_system("search").pinned(f):
				var fp := _radar_pt(w, Vector3(f.pos.x, 0, f.pos.y) + Vector3(0, w.player.global_position.y, 0), c, r)
				radar.draw_circle(fp, 4.5, UiTheme.GOLD)
	w.systems.draw_radar(self, func(p: Vector3): return _radar_pt(w, p, c, r))
	if scan_t > 0.0:
		var sp := _radar_pt(w, scan_target, c, r)
		var blink := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
		radar.draw_circle(sp, 5.0, Color(UiTheme.GOLD, 0.5 + 0.5 * blink))
	# el robot, en el centro, mirando hacia donde se mueve
	radar.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(5, 5), c + Vector2(-5, 5)]), UiTheme.PINK)

# ------------------------------------------------------------------ aviso de interacción
func _build_prompt() -> void:
	prompt = _panel(Control.PRESET_CENTER_BOTTOM, "", PROMPT_MARGIN)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	prompt.add_child(v)
	prompt_row = HBoxContainer.new()
	prompt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(prompt_row)
	harvest_bar = UiTheme.bar(UiTheme.GREEN, 8)
	harvest_bar.custom_minimum_size = Vector2(240, 8)
	harvest_bar.max_value = 1.0
	v.add_child(harvest_bar)
	prompt.visible = false

var _prompt_key := ""

func _set_prompt(key: String, text: String, extra: String = "") -> void:
	var sig := key + "|" + text + "|" + extra
	prompt.visible = true
	if sig == _prompt_key:
		return
	_prompt_key = sig
	for c in prompt_row.get_children():
		c.queue_free()
	if key != "":
		prompt_row.add_child(UiTheme.keycap(key, 16))
	prompt_row.add_child(UiTheme.title(text, 18, UiTheme.TEXT))
	if extra != "":
		prompt_row.add_child(UiTheme.label(extra, 15, UiTheme.GOLD))

var _also: PanelContainer
var _also_now := {}            # tecla -> {text, color, t}
var _also_sig := ""

## Otras teclas que sirven aquí, encima de la indicación de E. Hay que repetirlas mientras valgan:
## al dejar de pedir una, se esconde sola.
func also(key: String, text: String, color: Color) -> void:
	_also_now[key] = {"text": text, "color": color, "t": 0.2}

func _tick_also(delta: float) -> void:
	var sig := ""
	for key in _also_now.keys():
		_also_now[key].t -= delta
		if _also_now[key].t <= 0.0:
			_also_now.erase(key)
		else:
			sig += key + "|" + _also_now[key].text + "|"
	if _also == null:
		if sig == "":
			return
		_also = _panel(Control.PRESET_CENTER_BOTTOM, "", PROMPT_MARGIN)
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		_also.add_child(h)
	if sig != _also_sig and sig != "":
		_also_sig = sig
		var h := _also.get_child(0)
		for c in h.get_children():
			h.remove_child(c)
			c.queue_free()
		for key in _also_now:
			if h.get_child_count() > 0:
				var gap := Control.new()
				gap.custom_minimum_size.x = 14
				h.add_child(gap)
			h.add_child(UiTheme.keycap(key, 16))
			h.add_child(UiTheme.title(_also_now[key].text, 17, _also_now[key].color.lerp(Color.WHITE, 0.3)))
		_also.reset_size()
	_also.visible = sig != "" and window == null and not build_ctrl.active
	var floor_y := prompt.offset_bottom - (prompt.size.y + 6.0 if prompt.visible else 0.0)
	_also.offset_bottom = floor_y
	_also.offset_top = floor_y

# ------------------------------------------------------------------ avisos
func _build_toasts() -> void:
	toast_box = VBoxContainer.new()
	root.add_child(toast_box)
	place(toast_box, Control.PRESET_CENTER_RIGHT, 16)
	toast_box.alignment = BoxContainer.ALIGNMENT_END
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.add_theme_constant_override("separation", 6)

## Los avisos salen a media altura o, si el panel del objetivo llega hasta ahí, justo debajo.
func _place_toasts() -> void:
	var box := toast_box.get_combined_minimum_size()
	toast_box.size = box
	toast_box.position = Vector2(root.size.x - 16.0 - box.x, maxf(root.size.y * 0.5, part_rect("objective").end.y + 10.0))

func toast(text: String, color: Color = Color.WHITE, icon_name: String = "") -> void:
	var p := PanelContainer.new()
	p.theme_type_variation = "SoftPanel"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var accent := ColorRect.new()
	accent.color = color
	accent.custom_minimum_size = Vector2(4, 0)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(accent)
	if icon_name != "" and UiTheme.icon(icon_name):
		h.add_child(UiTheme.tex_rect(UiTheme.icon(icon_name), 34))
	var l := UiTheme.wrap(text, 16, color.lerp(Color.WHITE, 0.35), 0)
	l.custom_minimum_size = Vector2(0, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(l)
	toast_box.add_child(p)
	while toast_box.get_child_count() > 5:
		toast_box.get_child(0).free()
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

# ------------------------------------------------------------------ diálogos
func _build_dialog() -> void:
	dialog = _panel(Control.PRESET_CENTER_BOTTOM, "", 108)
	dialog.custom_minimum_size = Vector2(820, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	dialog.add_child(h)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "Slot"
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(frame)
	dialog_portrait = UiTheme.tex_rect(null, 72)
	frame.add_child(dialog_portrait)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)
	dialog_name = UiTheme.title("", 17, UiTheme.CYAN)
	v.add_child(dialog_name)
	dialog_text = RichTextLabel.new()
	dialog_text.fit_content = true
	dialog_text.bbcode_enabled = true
	dialog_text.custom_minimum_size = Vector2(680, 0)
	dialog_text.add_theme_font_size_override("normal_font_size", 19)
	dialog_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(dialog_text)
	dialog_next = UiTheme.key_hint("Enter", "ui_continue", 12, UiTheme.DIM)
	dialog_next.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(dialog_next)
	dialog.visible = false

func _speaker_style(speaker: String) -> Array:
	if speaker == Data.game.get("ai_name", "SOLA"):
		return [UiTheme.icon("part_ai_core"), UiTheme.CYAN]
	if speaker == Data.game.get("protagonist_name", "RIKO"):
		return [UiTheme.icon("robot_riko"), UiTheme.PINK]
	for rid in Data.robots:
		if Data.robots[rid].get("name", "") == speaker:
			return [UiTheme.icon("robot_" + rid), UiTheme.readable(Color(Data.robots[rid].get("color", "#ffffff")))]
	return [UiTheme.glyph("robots"), UiTheme.TEXT]

func _update_dialog(delta: float) -> void:
	if not dialog.visible:
		if _dialog_queue.size() > 0 and not tutorial.summary_open():
			var d: Array = _dialog_queue.pop_front()
			if d[0] is Callable:
				d[0].call()
				return
			var st := _speaker_style(d[0])
			dialog_portrait.texture = st[0]
			dialog_name.text = d[0]
			dialog_name.add_theme_color_override("font_color", st[1])
			dialog_text.text = d[1]
			dialog_text.visible_characters = 0
			_dialog_chars = 0.0
			_dialog_t = 3.0 + d[1].length() * 0.045
			dialog.visible = true
		return
	var total := dialog_text.get_total_character_count()
	dialog_next.modulate.a = 0.4 if dialog_text.visible_characters < total else 0.6 + 0.4 * sin(Time.get_ticks_msec() / 200.0)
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

func say(speaker: String, text: String) -> void:
	if text == "" or text.begins_with("q_") or text.begins_with("rob_"):
		return
	_dialog_queue.append([speaker, text])

## Retira de la cola frases que ya no vienen a cuento.
func unsay(texts: Array) -> void:
	_dialog_queue = _dialog_queue.filter(func(d): return d.size() < 2 or not d[1] in texts)

## Hace algo cuando termine lo que ya se está diciendo (y antes de lo que se diga después).
func after_talk(cb: Callable) -> void:
	_dialog_queue.append([cb])

# ------------------------------------------------------------------ escáner
func _build_scan() -> void:
	scan_arrow = Control.new()
	scan_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scan_arrow.custom_minimum_size = Vector2(40, 40)
	scan_arrow.draw.connect(func():
		var pts := PackedVector2Array([Vector2(20, 0), Vector2(-12, -12), Vector2(-4, 0), Vector2(-12, 12)])
		scan_arrow.draw_colored_polygon(pts, UiTheme.GOLD)
		scan_arrow.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.6), 2.0))
	root.add_child(scan_arrow)
	scan_label = UiTheme.title("", 16, UiTheme.GOLD)
	root.add_child(scan_label)
	scan_arrow.visible = false
	scan_label.visible = false

func show_scan(f: Dictionary, dist: float) -> void:
	var w: Node = Game.world
	var p: Vector2 = f.pos
	scan_target = Vector3(p.x, w.height_at(p.x, p.y) + 1.0, p.y)
	# Con la guía a la vista la señal aguanta más, para poder seguirla sin repetir cada poco.
	scan_t = 25.0 if tutorial.guide_visible() else 7.0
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
	var dir3: Vector3 = scan_target - w.player.global_position
	var behind := cam.is_position_behind(scan_target)
	var sp := cam.unproject_position(scan_target)
	var dir := (sp - center)
	if behind:
		dir = -dir
	var margin := 90.0
	var inside := not behind and sp.x > margin and sp.y > margin and sp.x < vp.x - margin and sp.y < vp.y - margin
	var pos: Vector2
	if inside:
		pos = sp
	else:
		var d := dir.normalized()
		var tx := (vp.x * 0.5 - margin) / maxf(absf(d.x), 0.001)
		var ty := (vp.y * 0.5 - margin) / maxf(absf(d.y), 0.001)
		pos = center + d * minf(tx, ty)
	# Ni la flecha ni su texto pisan los paneles: el texto queda del lado del centro.
	pos = tutorial.marker.dodge(pos)
	scan_arrow.position = pos - Vector2(20, 20)
	scan_arrow.pivot_offset = Vector2(20, 20)
	scan_arrow.rotation = dir.angle()
	var side := Vector2.DOWN if inside else (center - pos).normalized()
	var half := scan_label.get_combined_minimum_size() * 0.5
	scan_label.position = pos + side * Vector2(half.x + 26.0, half.y + 26.0) - half
	var dist := Vector2(dir3.x, dir3.z).length()
	if dist < 12.0:
		scan_t = 0.0

func _update_markers(w: Node) -> void:
	# Con el radar, las piezas ya vistas (en modo guiado, todas) se marcan siempre en pantalla.
	for c in markers.get_children():
		c.queue_free()
	if not Game.has_flag("radar") or w.planet_id != "fronda":
		return
	var cam: Camera3D = w.camera_rig.camera
	var vp := root.get_viewport_rect().size
	for f in w.features:
		if f.kind != "part" or not w.systems.get_system("search").pinned(f):
			continue
		var p := Vector3(f.pos.x, w.height_at(f.pos.x, f.pos.y) + 2.0, f.pos.y)
		if cam.is_position_behind(p):
			continue
		var sp := cam.unproject_position(p)
		sp.x = clampf(sp.x, 40, vp.x - 40)
		sp.y = clampf(sp.y, 40, vp.y - 140)
		var d := int(Vector2(f.pos.x - w.player.global_position.x, f.pos.y - w.player.global_position.z).length())
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		h.add_child(UiTheme.tex_rect(UiTheme.icon("part_" + f.part), 26))
		h.add_child(UiTheme.label("%s  %dm" % [tr("part_" + f.part), d], 13, UiTheme.GOLD))
		h.position = sp
		markers.add_child(h)

# ------------------------------------------------------------------ actualización
func _process(delta: float) -> void:
	var w: Node = Game.world
	if w == null:
		return
	clock_label.text = Clock.clock_text()
	var pc: Color = PHASE_COLORS.get(Clock.phase, Color.WHITE)
	phase_label.text = tr("phase_" + Clock.phase)
	phase_label.add_theme_color_override("font_color", pc)
	phase_icon.texture = UiTheme.glyph("moon" if Clock.phase == "night" else "sun")
	phase_icon.modulate = pc
	day_label.text = "%s · %s" % [tr("planet_" + w.planet_id), tr("ui_day_n") % Clock.day]
	day_strip.queue_redraw()
	battery_bar.max_value = Game.battery_max
	battery_bar.value = Game.battery
	var frac: float = Game.battery / maxf(1.0, Game.battery_max)
	var bc := UiTheme.CYAN if frac > 0.5 else (UiTheme.GOLD if frac > 0.2 else UiTheme.RED)
	(battery_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = bc
	battery_label.text = "%d" % int(Game.battery)
	power_label.text = tr("ui_power") % [Game.power_produced, Game.power_consumed, Game.power_stored, Game.power_capacity]
	if _quest_dirty:
		_refresh_quests()
	_place_toasts()
	_update_prompt(w)
	_tick_also(delta)
	_update_dialog(delta)
	_update_scan(delta, w)
	_update_markers(w)
	radar.queue_redraw()
	# Con una ventana abierta se ocultan los paneles del juego que estorban.
	var busy := window != null
	action_bar.get_parent().modulate.a = 0.35 if busy or build_ctrl.active else 1.0

func _update_prompt(w: Node) -> void:
	var p: Node = w.player
	# Mientras alguien habla, la indicación se ve encima del cuadro de diálogo.
	var floor_y := -PROMPT_MARGIN - (dialog.size.y + 8.0 if dialog.visible else 0.0)
	if prompt.offset_bottom != floor_y:
		prompt.offset_bottom = floor_y
		prompt.offset_top = floor_y
	if window != null or build_ctrl.active or p.driving:
		prompt.visible = p.driving and w.vehicle != null and window == null
		if prompt.visible:
			_set_prompt("V", tr("prompt_exit_vehicle"))
			harvest_bar.visible = false
		return
	var hp: float = p.harvest_progress()
	if hp >= 0.0:
		prompt.visible = true
		harvest_bar.visible = true
		harvest_bar.value = hp
		return
	harvest_bar.visible = false
	if not p.target_act.is_empty():
		_set_prompt("E", p.target_act.text, p.target_act.get("extra", ""))
		return
	if p.target_building != null:
		_set_prompt("E", tr("bld_" + p.target_building.id))
		return
	if not p.target.is_empty():
		var t: Dictionary = p.target.thing
		var kd := Kinds.get_kind(t.k)
		var extra := ""
		if not Kinds.opens(t.k, Clock.phase):
			extra = "(" + tr("need_" + kd.need[0]) + ")"
		# Las piezas de la nave, por su nombre: es el que usan la misión y la guía.
		var what := tr(t.fid) if t.k == "part" else tr("thing_" + t.k)
		_set_prompt("E", "%s %s" % [tr(kd.get("verb", "act_take")), what], extra)
		return
	if w.vehicle != null and p.global_position.distance_to(w.vehicle.global_position) < 4.0:
		_set_prompt("V", tr("prompt_enter_vehicle"))
		return
	prompt.visible = false

func _input(event: InputEvent) -> void:
	if dialog.visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ENTER:
		if dialog_text.visible_characters < dialog_text.get_total_character_count():
			dialog_text.visible_characters = -1
			_dialog_chars = 9999.0
		else:
			_dialog_t = 0.0
		get_viewport().set_input_as_handled()

func _on_item(id: String, amount: int, pos: Vector3) -> void:
	if pos == Vector3.INF or Game.world == null:
		return
	var cam: Camera3D = Game.world.camera_rig.camera
	if cam.is_position_behind(pos):
		return
	var sp := cam.unproject_position(pos)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	h.add_child(UiTheme.item_icon(id, 28))
	h.add_child(UiTheme.title("+%d" % amount, 20, Data.item_color(id).lightened(0.45)))
	h.position = sp - Vector2(30, 10)
	floaters.add_child(h)
	var tw := h.create_tween().set_parallel(true)
	tw.tween_property(h, "position:y", sp.y - 70.0, 1.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(h, "modulate:a", 0.0, 1.0).set_delay(0.7)
	tw.chain().tween_callback(h.queue_free)

func _on_unlocked(f: String) -> void:
	if f.begins_with("part_") or f.begins_with("upgrade_") or f.begins_with("planet_"):
		_refresh_action_bar()
		return
	if tr("unlock_" + f) != "unlock_" + f:
		var bid := ""
		for id in Data.buildings:
			if Data.buildings[id].get("unlock", "") == f:
				bid = "bld_" + id
				break
		toast(tr("unlock_" + f), UiTheme.GREEN, bid)
	_refresh_action_bar()

func _on_phase(p: String) -> void:
	if tutorial.covers_phase(p):
		return
	toast(tr("phase_start_" + p), PHASE_COLORS.get(p, Color.WHITE))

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
	if window != null and event.is_action_pressed("help") and window.get_script() == preload("res://scripts/ui/help_panel.gd"):
		close_window()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("guide") and window == null:
		tutorial.toggle_guide()
		get_viewport().set_input_as_handled()
		return
	if window != null or build_ctrl.active:
		return
	if Game.world != null and Game.world.interior != null and (event.is_action_pressed("build") or event.is_action_pressed("map")):
		toast(tr("toast_not_inside"), Color(1, 0.8, 0.5))
		Sfx.play("deny", -6.0)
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
	elif event.is_action_pressed("help"):
		open_window(preload("res://scripts/ui/help_panel.gd").new())

func open_station(b: Node) -> void:
	if window != null:
		return
	var s := preload("res://scripts/ui/station_panel.gd").new()
	s.building = b
	open_window(s)

## Nombre de la ventana abierta («build_menu», «station_panel»…) o vacío.
func window_kind() -> String:
	return window.get_script().resource_path.get_file().get_basename() if window != null else ""

## ¿Hay alguien hablando o a punto de hablar?
func talking() -> bool:
	return dialog.visible or _dialog_queue.size() > 0

func open_window(w: Control) -> void:
	if window != null:
		close_window()
	window = w
	w.hud = self
	backdrop.visible = true
	# El objetivo, con el siguiente paso, sigue iluminado aunque haya una ventana abierta.
	_light_objective(tutorial.guide_visible() and not w.get("pause_game"))
	root.add_child(w)
	Sfx.play("ui_open", -8.0)
	Events.window_opened.emit(window_kind())
	if Game.world:
		Game.world.player.input_locked = true

func _light_objective(on: bool) -> void:
	quest_box.get_parent().get_parent().z_index = 1 if on else 0

func close_window() -> void:
	if window == null:
		return
	window.queue_free()
	window = null
	backdrop.visible = false
	_light_objective(false)
	get_tree().paused = false
	Sfx.play("ui_close", -10.0)
	if Game.world:
		Game.world.player.input_locked = false
