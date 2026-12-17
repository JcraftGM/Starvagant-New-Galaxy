extends WindowBase
## Panel de un edificio: cola de recetas y secciones especiales (baliza, dique,
## fábrica de robots, astillero, nodo, transmisor).

var building: Node
var _queue_label: Label
var _list: VBoxContainer

func build() -> void:
	custom_minimum_size = Vector2(820, 520)
	title_label.text = tr("bld_" + building.id)
	_rebuild()

func _rebuild() -> void:
	clear_body()
	var desc := UiTheme.label(tr("bld_%s_desc" % building.id), 15, UiTheme.DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(desc)
	var st: String = building.station()
	if not building.powered and building.def.get("power", 0.0) < 0.0:
		body.add_child(UiTheme.label(tr("ui_unpowered"), 15, UiTheme.PINK))
	match building.id:
		"beacon": _beacon()
		"drydock": _drydock()
		"node_station": _node()
		"transmitter": _transmitter()
	if Data.recipes.has(st):
		_recipes(st)
	elif building.def.has("auto") or building.def.has("produce"):
		body.add_child(UiTheme.label(tr("ui_auto_working"), 16, UiTheme.GREEN))
	var row := HBoxContainer.new()
	body.add_child(row)
	if building.id != "beacon":
		row.add_child(button(tr("ui_demolish"), func():
			Game.world.colony.remove(building)
			hud.close_window()))

func _recipes(st: String) -> void:
	_queue_label = UiTheme.label("", 15, UiTheme.CYAN)
	body.add_child(_queue_label)
	_list = scroll(300)
	for r in Data.recipes[st]:
		if r.has("unlock") and not Game.has_flag(r.unlock):
			continue
		if r.has("upgrade") and not r.get("repeatable", false) and Game.has_upgrade(r.upgrade):
			continue
		var p := PanelContainer.new()
		_list.add_child(p)
		var h := HBoxContainer.new()
		p.add_child(h)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(UiTheme.label(tr("rec_" + r.id), 18))
		var info := UiTheme.label(UiTheme.cost_text(r.get("in", {})) + "  →  " + _out_text(r), 14, UiTheme.DIM)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size = Vector2(480, 0)
		v.add_child(info)
		v.add_child(UiTheme.label("%d s" % int(r.time), 13, UiTheme.DIM))
		var can: bool = Game.has_items(r.get("in", {}))
		if r.id == "robot" and Game.companions.size() >= int(Data.game.get("max_companions", 8)):
			can = false
		h.add_child(button(tr("ui_make"), func():
			if building.enqueue(r.id):
				_rebuild(), not can))
		if not r.has("upgrade"):
			var rep := CheckBox.new()
			rep.text = tr("ui_repeat")
			rep.button_pressed = building.repeat_recipe == r.id
			rep.toggled.connect(func(on): building.repeat_recipe = r.id if on else "")
			h.add_child(rep)

func _out_text(r: Dictionary) -> String:
	if r.has("upgrade"):
		return tr("up_" + r.upgrade)
	var parts := []
	for k in r.get("out", {}):
		parts.append("%d %s" % [int(r.out[k]), tr("item_" + k)])
	return ", ".join(parts)

func _process(_delta: float) -> void:
	if _queue_label and is_instance_valid(building):
		if building.queue.is_empty():
			_queue_label.text = tr("ui_queue_empty")
		else:
			var names := []
			for q in building.queue:
				names.append(tr("rec_" + q))
			var t: float = building.recipe(building.queue[0]).get("time", 1.0)
			_queue_label.text = tr("ui_queue") + " " + ", ".join(names) + "  (%d%%)" % int(building.progress / t * 100.0)

# ------------------------------------------------------------------ baliza: guardar y viajar
func _beacon() -> void:
	var h := HBoxContainer.new()
	body.add_child(h)
	h.add_child(button(tr("ui_save"), func(): Game.save_game()))
	if Game.has_flag("ship_repaired"):
		body.add_child(UiTheme.label(tr("ui_travel"), 18, UiTheme.CYAN))
		body.add_child(UiTheme.label(tr("ui_travel_cost"), 14, UiTheme.DIM))
		var row := HBoxContainer.new()
		body.add_child(row)
		for pid in Data.planet_order:
			if pid == Game.planet_id:
				continue
			var ok: bool = Game.has_flag("unlock_" + pid) or Game.has_flag("planet_" + pid)
			if not ok:
				continue
			row.add_child(button(tr("planet_" + pid), func(): _travel(pid), Game.count("fuel_cell") < 2))

func _travel(pid: String) -> void:
	if not Game.take_items({"fuel_cell": 2}):
		return
	hud.close_window()
	Events.request_travel.emit(pid)

# ------------------------------------------------------------------ dique: reparar la nave
func _drydock() -> void:
	var installed: Array = building.extra.get("installed", [])
	var grid := GridContainer.new()
	grid.columns = 4
	body.add_child(grid)
	for part in Data.planet("fronda").parts:
		var v := VBoxContainer.new()
		v.custom_minimum_size = Vector2(180, 0)
		grid.add_child(v)
		var have: bool = part in Game.parts_found
		var inst: bool = part in installed
		v.add_child(UiTheme.label(tr("part_" + part), 15, UiTheme.GREEN if inst else (UiTheme.TEXT if have else UiTheme.DIM)))
		if inst:
			v.add_child(UiTheme.label(tr("ui_installed"), 13, UiTheme.GREEN))
		elif have:
			v.add_child(button(tr("ui_install"), func():
				installed.append(part)
				building.extra["installed"] = installed
				Sfx.play("build")
				_rebuild()))
		else:
			v.add_child(UiTheme.label(tr("ui_missing"), 13, UiTheme.DIM))
	if installed.size() >= 8 and not Game.has_flag("ship_repaired"):
		var cost := {"iron_plate": 10, "circuit": 6, "solar_cell": 4}
		body.add_child(UiTheme.label(tr("ui_repair_hull") + ": " + UiTheme.cost_text(cost), 15))
		body.add_child(button(tr("ui_repair"), func():
			if Game.take_items(cost):
				Game.set_flag("ship_repaired")
				Sfx.play("part_found")
				Events.say.emit(Data.game.ai_name, tr("say_ship_repaired"))
				_rebuild(), not Game.has_items(cost)))
	if Game.has_flag("ship_repaired"):
		body.add_child(UiTheme.label(tr("ui_ship_ready"), 16, UiTheme.GREEN))
		if not Game.has_flag("planet_ceniza"):
			body.add_child(button(tr("ui_launch") + " (" + UiTheme.cost_text({"fuel_cell": 4}) + ")", func():
				if Game.take_items({"fuel_cell": 4}):
					hud.close_window()
					Events.request_travel.emit("ceniza"), Game.count("fuel_cell") < 4))

# ------------------------------------------------------------------ final
func _node() -> void:
	if Game.has_flag("node_online"):
		body.add_child(UiTheme.label(tr("ui_node_online"), 18, UiTheme.PINK))
		return
	var ships := 0
	for s in ["ship_semilla", "ship_grulla", "ship_faro", "ship_vagabundo"]:
		var ok := Game.has_upgrade(s)
		if ok:
			ships += 1
		body.add_child(UiTheme.label(("● " if ok else "○ ") + tr("up_" + s), 15, UiTheme.GREEN if ok else UiTheme.DIM))
	body.add_child(button(tr("ui_node_activate"), func():
		Game.set_flag("node_online")
		Sfx.play("jump")
		Events.say.emit(Data.game.ai_name, tr("say_node_online"))
		_rebuild(), ships < 4 or not building.powered))

func _transmitter() -> void:
	if not Game.has_flag("node_online"):
		body.add_child(UiTheme.label(tr("ui_need_node"), 16, UiTheme.PINK))
		return
	body.add_child(UiTheme.label(tr("ui_message_prompt"), 16))
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(760, 140)
	te.placeholder_text = tr("ui_message_placeholder")
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body.add_child(te)
	body.add_child(button(tr("ui_transmit"), func():
		Game.player_message = te.text.strip_edges().left(600)
		Game.set_flag("transmitted")
		hud.close_window()
		Events.request_travel.emit("__ending__"), not building.powered))
