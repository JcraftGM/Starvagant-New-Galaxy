extends WindowBase
## Diario de misiones (J): metas propias, historia principal y misiones de cada robot.
## «Guíame» hace que la guía siga esa misión paso a paso.

var _list: VBoxContainer

func build() -> void:
	title_label.text = tr("ui_journal")
	glyph_name = "journal"
	set_subtitle(tr("ui_completed") + ": %d" % Game.quest_state.done.size())
	custom_minimum_size = Vector2(900, 600)
	_list = scroll(500)
	_fill()

func _fill() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var last := ""
	for a in Quests.active():
		var head: String = {"main": "ui_main_story", "pin": "gd_pinned", "colony": "ui_orders"}.get(a.owner, "ui_robot_story")
		if head != last:
			last = head
			section(tr(head), _list)
		_quest(a)

func _quest(a: Dictionary) -> void:
	var q: Dictionary = a.def
	var robot: bool = Data.robots.has(a.owner)
	var col := UiTheme.readable(Color(Data.robots[a.owner].get("color", "#ffffff"))) if robot else UiTheme.GOLD
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	_list.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var ic: Texture2D = UiTheme.glyph("star") if a.owner == "pin" else UiTheme.icon("robot_" + a.owner if robot else "part_ai_core")
	var icr := UiTheme.tex_rect(ic, 60, UiTheme.GOLD if a.owner == "pin" else Color.WHITE)
	icr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(icr)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	if robot:
		v.add_child(UiTheme.label(Data.robots[a.owner].get("name", ""), 13, col))
	v.add_child(UiTheme.title(Quests.title_of(q), 20, UiTheme.TEXT if robot else col))
	if not q.get("pin", false):
		var about: String = q.desc if q.has("sys") else (tr("q_%s_desc" % q.id) if not q.get("virtual", false) else tr("q_travel_desc"))
		v.add_child(UiTheme.wrap(about, 15, Color("c8dcd8"), 590))
	for line in Quests.text_for(q):
		var done: bool = line[1] >= line[2]
		var row := HBoxContainer.new()
		row.add_child(UiTheme.tex_rect(UiTheme.glyph("check" if done else "target"), 16, UiTheme.GREEN if done else UiTheme.DIM))
		row.add_child(UiTheme.label(line[0], 15, UiTheme.GREEN if done else UiTheme.TEXT))
		if line[2] > 1:
			row.add_child(UiTheme.label("%d/%d" % [mini(line[1], line[2]), line[2]], 14, UiTheme.GOLD))
			var b := UiTheme.bar(UiTheme.GREEN if done else UiTheme.GOLD, 6)
			b.custom_minimum_size = Vector2(120, 6)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.max_value = line[2]
			b.value = line[1]
			row.add_child(b)
		v.add_child(row)
	var side := VBoxContainer.new()
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(side)
	if hud.tutorial.guide_visible() and hud.tutorial.tracked().get("id", "") == q.id:
		side.add_child(UiTheme.title("✓ " + tr("gd_tracking"), 14, UiTheme.GOLD))
	else:
		side.add_child(UiTheme.icon_button("arrow", tr("gd_guide_me"), func():
			if a.owner == "pin":
				hud.tutorial.pin(q.obj[0].t, q.obj[0].v)
			else:
				hud.tutorial.track(q.id)
			hud.close_window()))
	if a.owner == "pin":
		side.add_child(UiTheme.icon_button("close", tr("gd_unpin"), func():
			hud.tutorial.unpin()
			_fill(), "FlatButton"))
