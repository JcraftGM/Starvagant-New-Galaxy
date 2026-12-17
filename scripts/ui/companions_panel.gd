extends WindowBase
## Robots compañeros (C): tarea asignada, ánimo, gustos y misiones personales.

func build() -> void:
	title_label.text = tr("ui_companions")
	glyph_name = "robots"
	set_subtitle(tr("ui_companions_sub") % [Game.companions.size(), int(Data.game.get("max_companions", 8))])
	custom_minimum_size = Vector2(980, 620)
	var list := scroll(520)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	list.add_child(grid)
	var tasks: Array = preload("res://scripts/entities/companion.gd").TASKS
	for c in Game.companions:
		var info: Dictionary = Data.robots.get(c.id, {})
		var col := Color(info.get("color", "#ffffff"))
		var p := PanelContainer.new()
		p.theme_type_variation = "Card"
		p.custom_minimum_size = Vector2(460, 0)
		grid.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		p.add_child(h)
		var port := PanelContainer.new()
		port.theme_type_variation = "Slot"
		port.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var pi := UiTheme.tex_rect(UiTheme.icon("robot"), 80)
		pi.modulate = col.lerp(Color.WHITE, 0.4)
		port.add_child(pi)
		h.add_child(port)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 4)
		h.add_child(v)
		v.add_child(UiTheme.title(info.get("name", c.id), 20, col))
		v.add_child(UiTheme.wrap(tr("rob_%s_trait" % c.id), 13, UiTheme.DIM, 330))
		var mh := HBoxContainer.new()
		v.add_child(mh)
		mh.add_child(UiTheme.tex_rect(UiTheme.glyph("heart"), 14, UiTheme.PINK))
		var mood: float = c.get("mood", 70)
		var bar := UiTheme.bar(UiTheme.GREEN if mood > 60 else (UiTheme.GOLD if mood > 30 else UiTheme.RED), 8)
		bar.custom_minimum_size = Vector2(140, 8)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = 100
		bar.value = mood
		mh.add_child(bar)
		var list_q: Array = Data.quests.get("robots", {}).get(c.id, [])
		mh.add_child(UiTheme.tex_rect(UiTheme.glyph("star"), 14, UiTheme.GOLD))
		mh.add_child(UiTheme.label("%d/%d" % [int(c.get("missions", 0)), list_q.size()], 13, UiTheme.GOLD))
		var likes := tr("ui_likes") % [tr("task_" + info.get("likes", "")), tr("task_" + info.get("dislikes", "")), tr("phase_" + info.get("fav_phase", ""))]
		v.add_child(UiTheme.wrap(likes, 12, UiTheme.DIM, 330))
		var perks: Array = c.get("perks", [])
		if perks.size() > 0:
			var pn := []
			for pk in perks:
				pn.append(tr("perk_" + pk))
			v.add_child(UiTheme.wrap("★ " + ", ".join(pn), 12, UiTheme.GREEN, 330))
		var th := HBoxContainer.new()
		v.add_child(th)
		th.add_child(UiTheme.label(tr("ui_task"), 14, UiTheme.DIM))
		var ob := OptionButton.new()
		ob.custom_minimum_size = Vector2(200, 0)
		ob.focus_mode = Control.FOCUS_NONE
		for i in tasks.size():
			ob.add_item(tr("task_" + tasks[i]), i)
			if tasks[i] == c.get("task", "rest"):
				ob.select(i)
		ob.item_selected.connect(func(i):
			c["task"] = tasks[i]
			Game.set_flag("assigned_task")
			var n: Node = Game.world.companion_node(c.id)
			if n:
				n.mode = "idle"
				n.target = {}
				n._say("assign"))
		th.add_child(ob)
