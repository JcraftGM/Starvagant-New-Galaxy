extends WindowBase
## Diario de misiones (J): misiones activas con descripción y las completadas.

func build() -> void:
	title_label.text = tr("ui_journal")
	custom_minimum_size = Vector2(820, 520)
	var list := scroll(440)
	for a in Quests.active():
		var q: Dictionary = a.def
		var who: String = tr("ui_main_story") if a.owner == "main" else Data.robots.get(a.owner, {}).get("name", "")
		list.add_child(UiTheme.label(who, 14, UiTheme.DIM))
		var title := tr("q_%s_title" % q.id) if not q.get("virtual", false) else tr("q_travel_title")
		list.add_child(UiTheme.label(title, 20, UiTheme.GOLD))
		var d := UiTheme.label(tr("q_%s_desc" % q.id) if not q.get("virtual", false) else tr("q_travel_desc"), 15)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(760, 0)
		list.add_child(d)
		for line in Quests.text_for(q):
			var done: bool = line[1] >= line[2]
			list.add_child(UiTheme.label(("● " if done else "○ ") + line[0] + ("  %d/%d" % [line[1], line[2]] if line[2] > 1 else ""), 15, UiTheme.GREEN if done else UiTheme.TEXT))
		list.add_child(HSeparator.new())
	list.add_child(UiTheme.label(tr("ui_completed") + ": %d" % Game.quest_state.done.size(), 15, UiTheme.DIM))
