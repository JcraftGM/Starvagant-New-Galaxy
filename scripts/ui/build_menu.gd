extends WindowBase
## Menú de construcción (B): edificios desbloqueados, coste y descripción.

func build() -> void:
	title_label.text = tr("ui_build")
	custom_minimum_size = Vector2(860, 520)
	var list := scroll(440)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	list.add_child(grid)
	var w: Node = Game.world
	for id in Data.buildings:
		var d: Dictionary = Data.buildings[id]
		if d.get("unlock", "") == "never":
			continue
		var unlocked := Game.has_flag(d.get("unlock", "start"))
		var planet_ok: bool = not String(d.get("unlock", "")).begins_with("planet_") or d.unlock == "planet_" + w.planet_id or Game.has_flag(d.unlock)
		if not unlocked and not _show_locked(d):
			continue
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(400, 0)
		grid.add_child(p)
		var v := VBoxContainer.new()
		p.add_child(v)
		var h := HBoxContainer.new()
		v.add_child(h)
		var name_l := UiTheme.label(tr("bld_" + id), 19, UiTheme.TEXT if unlocked else UiTheme.DIM)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name_l)
		var pw: float = d.get("power", 0.0) + d.get("solar", 0.0)
		if pw != 0.0:
			h.add_child(UiTheme.label(("+" if pw > 0 else "") + str(pw) + " W", 14, UiTheme.GREEN if pw > 0 else UiTheme.GOLD))
		var desc := UiTheme.label(tr("bld_%s_desc" % id), 14, UiTheme.DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(380, 0)
		v.add_child(desc)
		if not unlocked:
			v.add_child(UiTheme.label(tr("ui_locked_by") + " " + _unlock_text(d.unlock), 14, UiTheme.PINK))
			continue
		var cost := UiTheme.label(UiTheme.cost_text(d.get("cost", {})), 14)
		cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cost.custom_minimum_size = Vector2(380, 0)
		v.add_child(cost)
		var can := Game.has_items(d.get("cost", {}))
		var b := button(tr("ui_place"), func(): _choose(id), not can)
		v.add_child(b)

func _show_locked(d: Dictionary) -> bool:
	var u: String = d.get("unlock", "")
	return u.begins_with("part_") and Game.planet_id == "fronda"

func _unlock_text(u: String) -> String:
	if u.begins_with("part_"):
		return tr(u)
	return tr("unlock_" + u)

func _choose(id: String) -> void:
	var h: Node = hud
	h.close_window()
	h.build_ctrl.start(id)
