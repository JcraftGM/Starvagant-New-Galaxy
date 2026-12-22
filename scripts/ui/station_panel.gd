extends WindowBase
## Panel de un edificio: cola de recetas y secciones especiales (baliza, dique,
## fábrica de robots, astillero, nodo, transmisor). Lo que pide la guía se pone primero y
## se marca con un borde dorado.

const REPAIR_COST := {"iron_plate": 10, "circuit": 6, "solar_cell": 4}
const LAUNCH_FUEL := 4
const TRAVEL_FUEL := 2

var building: Node
var _queue_box: VBoxContainer
var _queue_label: Label
var _queue_bar: ProgressBar
var _list: VBoxContainer
var _first := ""               # receta que pedía la guía al abrir: va arriba
var _wanted := ""              # la que pide ahora
var _lit := false              # ¿tenía energía cuando se dibujó?

func build() -> void:
	live = true
	custom_minimum_size = Vector2(880, 560)
	title_label.text = tr("bld_" + building.id)
	icon_tex = UiTheme.icon("bld_" + building.id)
	set_subtitle(tr("bld_%s_desc" % building.id))
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.custom_minimum_size = Vector2(400, 0)
	_first = hud.tutorial.focus("recipe")
	_rebuild()

func refresh() -> void:
	_rebuild()

func _rebuild() -> void:
	clear_body()
	_queue_label = null
	_lit = building.powered
	for c in header_extra.get_children():
		c.queue_free()
	var needs_power: bool = building.def.get("power", 0.0) < 0.0
	if needs_power:
		var chip := HBoxContainer.new()
		chip.add_child(UiTheme.tex_rect(UiTheme.glyph("bolt"), 18, UiTheme.GREEN if building.powered else UiTheme.RED))
		chip.add_child(UiTheme.label(tr("ui_powered"), 14, UiTheme.GREEN) if building.powered else UiTheme.wrap(tr("ui_unpowered"), 14, UiTheme.RED, 270))
		header_extra.add_child(chip)
	var st: String = building.station()
	match building.id:
		"beacon": _beacon()
		"drydock": _drydock()
		"node_station": _node()
		"transmitter": _transmitter()
	Game.world.systems.station_section(self, building)
	if building.modes_open():
		_modes()
	if Data.recipes.has(st):
		_recipes(st)
	elif building.def.has("auto") or building.def.has("produce"):
		_auto_state()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(spacer)
	if building.id != "beacon":
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		body.add_child(row)
		var dem := UiTheme.icon_button("close", tr("ui_demolish"), func():
			Game.world.colony.remove(building)
			hud.close_window())
		dem.add_theme_color_override("font_color", UiTheme.RED)
		row.add_child(dem)

## Lo que hace ahora una máquina que trabaja sola, y qué le falta si está parada.
func _auto_state() -> void:
	var h := HBoxContainer.new()
	body.add_child(h)
	var stop := ""
	if building.full:
		stop = "eco_stop_full"
	elif building.drains_vein() and building.vein_kinds().is_empty():
		stop = "eco_stop_vein"
	elif building.crop_factor() <= 0.0:
		stop = "eco_stop_night"
	h.add_child(UiTheme.tex_rect(UiTheme.glyph("check" if stop == "" else "moon" if stop == "eco_stop_night" else "close"), 20, UiTheme.GREEN if stop == "" else UiTheme.GOLD))
	h.add_child(UiTheme.wrap(tr(stop if stop != "" else "ui_auto_working"), 16, UiTheme.GREEN if stop == "" else UiTheme.GOLD, 780))

func _recipes(st: String) -> void:
	_queue_box = VBoxContainer.new()
	var qp := PanelContainer.new()
	qp.theme_type_variation = "SoftPanel"
	qp.add_child(_queue_box)
	body.add_child(qp)
	_queue_label = UiTheme.label("", 15, UiTheme.CYAN)
	_queue_box.add_child(_queue_label)
	_queue_bar = UiTheme.bar(UiTheme.CYAN, 6)
	_queue_bar.max_value = 1.0
	_queue_box.add_child(_queue_bar)
	var before := (_list.get_parent() as ScrollContainer).scroll_vertical if is_instance_valid(_list) else 0
	_list = scroll(320)
	var asked := _wanted
	_wanted = hud.tutorial.focus("recipe")
	_settle(before, _wanted != asked)
	var list: Array = Data.recipes[st].filter(func(r): return r.id == _first) + Data.recipes[st].filter(func(r): return r.id != _first)
	for r in list:
		if r.has("unlock") and not Game.has_flag(r.unlock):
			continue
		if r.has("upgrade") and not r.get("repeatable", false) and Game.has_upgrade(r.upgrade):
			continue
		var can: bool = Game.has_items(r.get("in", {}))
		if r.id == "robot" and Game.companions.size() >= int(Data.game.get("max_companions", 8)):
			can = false
		var p := PanelContainer.new()
		p.theme_type_variation = "Card"
		_list.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		p.add_child(h)
		h.add_child(UiTheme.tex_rect(_out_icon(r), 58))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 4)
		h.add_child(v)
		var th := HBoxContainer.new()
		v.add_child(th)
		th.add_child(UiTheme.title(tr("rec_" + r.id), 18, UiTheme.TEXT if can else UiTheme.DIM))
		th.add_child(UiTheme.label("→ " + _out_text(r), 14, UiTheme.GREEN))
		var cr := HBoxContainer.new()
		cr.add_theme_constant_override("separation", 12)
		v.add_child(cr)
		cr.add_child(UiTheme.cost_row(r.get("in", {}), 14))
		var tl := HBoxContainer.new()
		tl.add_child(UiTheme.tex_rect(UiTheme.glyph("sun"), 12, UiTheme.DIM))
		tl.add_child(UiTheme.label("%d s" % int(r.time), 13, UiTheme.DIM))
		cr.add_child(tl)
		var bv := VBoxContainer.new()
		bv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bv)
		var mk := button(tr("ui_make"), func():
			if building.enqueue(r.id):
				Sfx.play("click", -6.0)
				_rebuild(), not can)
		mk.theme_type_variation = "PrimaryButton" if can else ""
		mk.custom_minimum_size = Vector2(130, 0)
		bv.add_child(mk)
		if r.id == _wanted:
			UiTheme.glow(p)
			p.set_meta("wanted", true)
		elif not can and not hud.tutorial.act1_on() and Game.companions.size() < int(Data.game.get("max_companions", 8)):
			var g := UiTheme.icon_button("target", tr("gd_guide_me"), func():
				var once: bool = r.has("upgrade") and not r.get("repeatable", false)
				var h2: Node = hud
				h2.tutorial.pin("upgrade" if once else "craft", r.upgrade if once else r.id)
				h2.close_window(), "FlatButton")
			g.add_theme_font_size_override("font_size", 13)
			g.add_theme_constant_override("icon_max_width", 14)
			g.add_theme_color_override("font_color", UiTheme.GOLD)
			g.add_theme_color_override("icon_normal_color", UiTheme.GOLD)
			g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			bv.add_child(g)
		if not r.has("upgrade"):
			var rep := CheckBox.new()
			rep.text = tr("ui_repeat")
			rep.add_theme_font_size_override("font_size", 13)
			rep.button_pressed = building.repeat_recipe == r.id
			rep.toggled.connect(func(on): building.repeat_recipe = r.id if on else "")
			bv.add_child(rep)

## Mejoras A o B: cada máquina elige una, y siempre pierde algo a cambio. Se puede cambiar
## pagando la otra.
func _modes() -> void:
	section(tr("ui_modes"), body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	for m in building.def.modes:
		var d: Dictionary = building.def.modes[m]
		var on: bool = building.mode() == m
		var open: bool = Game.has_flag(d.get("unlock", ""))
		var p := PanelContainer.new()
		p.theme_type_variation = "Card" if open else "CardLocked"
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(390, 0)
		row.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		p.add_child(v)
		v.add_child(UiTheme.title(tr("mode_%s_%s" % [building.id, m]), 18, UiTheme.GREEN if on else UiTheme.TEXT))
		v.add_child(UiTheme.wrap(tr("mode_%s_%s_desc" % [building.id, m]), 14, UiTheme.TEXT if open else UiTheme.DIM, 360))
		var foot := HBoxContainer.new()
		v.add_child(foot)
		if on:
			foot.add_child(UiTheme.label("✓ " + tr("ui_mode_on"), 15, UiTheme.GREEN))
		elif not open:
			foot.add_child(UiTheme.tex_rect(UiTheme.glyph("lock"), 14, UiTheme.PINK))
			foot.add_child(UiTheme.wrap(tr("ui_locked_by") + " " + tr(d.unlock), 13, UiTheme.PINK, 320))
		else:
			var cr := UiTheme.cost_row(d.get("cost", {}), 14)
			cr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			foot.add_child(cr)
			var b := button(tr("ui_mode_pick"), func():
				if building.set_mode(m):
					_rebuild(), not Game.has_items(d.get("cost", {})))
			b.theme_type_variation = "PrimaryButton"
			foot.add_child(b)
			_mark(b, "mode:" + m)

## Al rehacer la lista se queda donde estaba, salvo que la guía pida otra receta.
func _settle(at: int, show_wanted: bool) -> void:
	var sc := _list.get_parent() as ScrollContainer
	sc.draw.connect(func():
		sc.scroll_vertical = at
		for c in sc.get_child(0).get_children():
			if show_wanted and c.has_meta("wanted"):
				sc.ensure_control_visible(c), CONNECT_ONE_SHOT)

func _out_icon(r: Dictionary) -> Texture2D:
	if r.has("upgrade"):
		var u: String = r.upgrade
		for cand in [u, "item_" + u, "bld_" + u]:
			if UiTheme.icon(cand):
				return UiTheme.icon(cand)
		return UiTheme.icon("robot") if u == "robot" else UiTheme.glyph("star")
	for k in r.get("out", {}):
		return UiTheme.icon("item_" + k)
	return null

func _out_text(r: Dictionary) -> String:
	if r.has("upgrade"):
		return tr("up_" + r.upgrade)
	var parts := []
	for k in r.get("out", {}):
		parts.append("%d %s" % [int(r.out[k]), tr("item_" + k)])
	return ", ".join(parts)

func _process(delta: float) -> void:
	super(delta)
	if is_instance_valid(building) and building.powered != _lit:
		_lit = building.powered
		_on_inventory()
	if _queue_label and is_instance_valid(building):
		if building.queue.is_empty():
			_queue_label.text = tr("ui_queue_empty")
			_queue_bar.value = 0.0
		else:
			var names := []
			for q in building.queue:
				names.append(tr("rec_" + q))
			var t: float = building.recipe(building.queue[0]).get("time", 1.0)
			_queue_label.text = tr("ui_queue") + " " + ", ".join(names)
			_queue_bar.value = building.progress / t

# ------------------------------------------------------------------ baliza: guardar y viajar
func _beacon() -> void:
	var h := HBoxContainer.new()
	body.add_child(h)
	h.add_child(UiTheme.icon_button("check", tr("ui_save"), func():
		Game.save_game()
		hud.toast(tr("toast_saved"), UiTheme.GREEN)))
	if Game.has_flag("ship_repaired"):
		section(tr("ui_travel"), body)
		var stop: String = Game.world.systems.travel_block().get("text", "")
		body.add_child(UiTheme.label(stop if stop != "" else tr("ui_travel_cost"), 14, UiTheme.GOLD if stop != "" else UiTheme.DIM))
		var row := HBoxContainer.new()
		body.add_child(row)
		for pid in Data.planet_order:
			if pid == Game.planet_id:
				continue
			var ok: bool = Game.has_flag("unlock_" + pid) or Game.has_flag("planet_" + pid)
			if not ok:
				continue
			var b := button(tr("planet_" + pid), func(): _travel(pid), stop != "" or Game.count("fuel_cell") < TRAVEL_FUEL)
			b.theme_type_variation = "PrimaryButton"
			row.add_child(b)
			_mark(b, "travel:" + pid)
		# Sin combustible y lejos de FRONDA no habría forma de fabricarlo: regreso de emergencia.
		if Game.planet_id != "fronda" and Game.count("fuel_cell") < TRAVEL_FUEL:
			var er := HBoxContainer.new()
			body.add_child(er)
			var eb := button(tr("ui_emergency"), func():
				hud.close_window()
				Events.request_travel.emit("fronda"), stop != "")
			er.add_child(eb)
			er.add_child(UiTheme.wrap(tr("ui_emergency_text"), 14, UiTheme.DIM, 480))
			_mark(eb, "travel:fronda")

func _travel(pid: String) -> void:
	if not Game.take_items({"fuel_cell": TRAVEL_FUEL}):
		return
	hud.close_window()
	Events.request_travel.emit(pid)

# ------------------------------------------------------------------ dique: reparar la nave
func _drydock() -> void:
	var installed: Array = building.extra.get("installed", [])
	section(tr("ui_parts") + "  %d/8" % installed.size(), body)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	for part in Data.planet("fronda").parts:
		var have: bool = part in Game.parts_found
		var inst: bool = part in installed
		var p := PanelContainer.new()
		p.theme_type_variation = "Card" if have else "CardLocked"
		p.custom_minimum_size = Vector2(196, 0)
		grid.add_child(p)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		p.add_child(v)
		var ic := UiTheme.tex_rect(UiTheme.icon("part_" + part), 64)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if not have:
			ic.modulate = Color(0.2, 0.25, 0.28, 0.8)
		v.add_child(ic)
		var nl := UiTheme.label(tr("part_" + part), 14, UiTheme.GREEN if inst else (UiTheme.TEXT if have else UiTheme.DIM))
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nl)
		if inst:
			var ok := UiTheme.label("✓ " + tr("ui_installed"), 13, UiTheme.GREEN)
			ok.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(ok)
		elif have:
			var b := button(tr("ui_install"), func():
				installed.append(part)
				building.extra["installed"] = installed
				Sfx.play("build")
				Events.tutorial_event.emit("install:" + part)
				_rebuild())
			b.theme_type_variation = "PrimaryButton"
			v.add_child(b)
			_mark(b, "install")
		else:
			var m := UiTheme.label(tr("ui_missing"), 13, UiTheme.DIM)
			m.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(m)
	if installed.size() >= 8 and not Game.has_flag("ship_repaired"):
		var h := HBoxContainer.new()
		body.add_child(h)
		h.add_child(UiTheme.label(tr("ui_repair_hull"), 15))
		h.add_child(UiTheme.cost_row(REPAIR_COST))
		var b := button(tr("ui_repair"), func():
			if Game.take_items(REPAIR_COST):
				Game.set_flag("ship_repaired")
				Sfx.play("part_found")
				Events.say.emit(Data.game.ai_name, tr("say_ship_repaired"))
				_rebuild(), not Game.has_items(REPAIR_COST))
		b.theme_type_variation = "PrimaryButton"
		h.add_child(b)
		_mark(b, "repair")
	if Game.has_flag("ship_repaired"):
		body.add_child(UiTheme.label(tr("ui_ship_ready"), 16, UiTheme.GREEN))
		if not Game.has_flag("planet_ceniza"):
			var h2 := HBoxContainer.new()
			body.add_child(h2)
			var b2 := button(tr("ui_launch"), func():
				if Game.take_items({"fuel_cell": LAUNCH_FUEL}):
					hud.close_window()
					Events.request_travel.emit("ceniza"), Game.count("fuel_cell") < LAUNCH_FUEL)
			b2.theme_type_variation = "PrimaryButton"
			h2.add_child(b2)
			h2.add_child(UiTheme.cost_row({"fuel_cell": LAUNCH_FUEL}))
			_mark(b2, "launch")

# ------------------------------------------------------------------ final
func _node() -> void:
	if Game.has_flag("node_online"):
		body.add_child(UiTheme.title(tr("ui_node_online"), 20, UiTheme.PINK))
		return
	var ships := 0
	var grid := HBoxContainer.new()
	body.add_child(grid)
	for s in ["ship_semilla", "ship_grulla", "ship_faro", "ship_vagabundo"]:
		var ok := Game.has_upgrade(s)
		if ok:
			ships += 1
		var p := PanelContainer.new()
		p.theme_type_variation = "Card" if ok else "CardLocked"
		p.custom_minimum_size = Vector2(196, 0)
		grid.add_child(p)
		var v := VBoxContainer.new()
		p.add_child(v)
		var ic := UiTheme.tex_rect(UiTheme.icon(s), 72)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if not ok:
			ic.modulate = Color(0.25, 0.3, 0.35, 0.8)
		v.add_child(ic)
		var l := UiTheme.label(tr("up_" + s), 14, UiTheme.GREEN if ok else UiTheme.DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var b := button(tr("ui_node_activate"), func():
		Game.set_flag("node_online")
		Sfx.play("jump")
		Events.say.emit(Data.game.ai_name, tr("say_node_online"))
		_rebuild(), ships < 4 or not building.powered)
	b.theme_type_variation = "PrimaryButton"
	body.add_child(b)
	_mark(b, "node")

func _transmitter() -> void:
	if not Game.has_flag("node_online"):
		body.add_child(UiTheme.label(tr("ui_need_node"), 16, UiTheme.PINK))
		return
	body.add_child(UiTheme.label(tr("ui_message_prompt"), 16))
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(780, 150)
	te.placeholder_text = tr("ui_message_placeholder")
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body.add_child(te)
	var b := button(tr("ui_transmit"), func():
		Game.player_message = te.text.strip_edges().left(600)
		Game.set_flag("transmitted")
		hud.close_window()
		Events.request_travel.emit("__ending__"), not building.powered)
	b.theme_type_variation = "PrimaryButton"
	body.add_child(b)
	_mark(b, "transmit")
