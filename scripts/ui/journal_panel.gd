extends WindowBase
## Diario de misiones (J): historia principal y misiones de cada robot.

func build() -> void:
	title_label.text = tr("ui_journal")
	glyph_name = "journal"
	set_subtitle(tr("ui_completed") + ": %d" % Game.quest_state.done.size())
	custom_minimum_size = Vector2(900, 600)
	var list := scroll(500)
	var main_done := false
	for a in Quests.active():
		var q: Dictionary = a.def
		var is_main: bool = a.owner == "main"
		if is_main:
			section(tr("ui_main_story"), list)
		elif not main_done:
			main_done = true
			section(tr("ui_robot_story"), list)
		var col := UiTheme.GOLD if is_main else Color(Data.robots.get(a.owner, {}).get("color", "#ffffff"))
		var p := PanelContainer.new()
		p.theme_type_variation = "Card"
		list.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		p.add_child(h)
		var ic: Texture2D = UiTheme.icon("part_ai_core") if is_main else UiTheme.icon("robot")
		var icr := UiTheme.tex_rect(ic, 60)
		icr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		if not is_main:
			icr.modulate = col.lerp(Color.WHITE, 0.4)
		h.add_child(icr)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		h.add_child(v)
		if not is_main:
			v.add_child(UiTheme.label(Data.robots.get(a.owner, {}).get("name", ""), 13, col))
		var title := tr("q_%s_title" % q.id) if not q.get("virtual", false) else tr("q_travel_title")
		v.add_child(UiTheme.title(title, 20, col if is_main else UiTheme.TEXT))
		v.add_child(UiTheme.wrap(tr("q_%s_desc" % q.id) if not q.get("virtual", false) else tr("q_travel_desc"), 15, Color("c8dcd8"), 740))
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
