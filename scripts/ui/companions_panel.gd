extends WindowBase
## Robots compañeros (C): tarea asignada, ánimo, gustos y misiones personales.

func build() -> void:
	title_label.text = tr("ui_companions")
	custom_minimum_size = Vector2(900, 540)
	var list := scroll(460)
	for c in Game.companions:
		var info: Dictionary = Data.robots.get(c.id, {})
		var p := PanelContainer.new()
		list.add_child(p)
		var h := HBoxContainer.new()
		p.add_child(h)
		h.add_child(UiTheme.swatch(Color(info.get("color", "#ffffff")), 28))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(UiTheme.label(info.get("name", c.id) + "  —  " + tr("rob_%s_trait" % c.id), 18, Color(info.get("color", "#ffffff"))))
		var likes := tr("ui_likes") % [tr("task_" + info.get("likes", "")), tr("task_" + info.get("dislikes", "")), tr("phase_" + info.get("fav_phase", ""))]
		v.add_child(UiTheme.label(likes, 13, UiTheme.DIM))
		var mh := HBoxContainer.new()
		v.add_child(mh)
		mh.add_child(UiTheme.label(tr("ui_mood"), 13, UiTheme.DIM))
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(160, 10)
		bar.max_value = 100
		bar.value = c.get("mood", 70)
		bar.show_percentage = false
		mh.add_child(bar)
		var list_q: Array = Data.quests.get("robots", {}).get(c.id, [])
		mh.add_child(UiTheme.label(tr("ui_robot_missions") % [int(c.get("missions", 0)), list_q.size()], 13, UiTheme.DIM))
		var perks: Array = c.get("perks", [])
		if perks.size() > 0:
			var pn := []
			for pk in perks:
				pn.append(tr("perk_" + pk))
			v.add_child(UiTheme.label(", ".join(pn), 13, UiTheme.GREEN))
		var ob := OptionButton.new()
		ob.custom_minimum_size = Vector2(200, 0)
		var tasks: Array = preload("res://scripts/entities/companion.gd").TASKS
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
		h.add_child(ob)
