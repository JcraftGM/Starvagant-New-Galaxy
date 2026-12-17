extends WindowBase
## Inventario completo, mejoras, piezas, núcleos y ecos.

func build() -> void:
	title_label.text = tr("ui_inventory")
	custom_minimum_size = Vector2(820, 520)
	var list := scroll(440)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	list.add_child(grid)
	var ids: Array = Game.inventory.keys()
	ids.sort_custom(func(a, b): return Data.items.get(a, {}).get("tier", 9) < Data.items.get(b, {}).get("tier", 9))
	for id in ids:
		var h := HBoxContainer.new()
		h.custom_minimum_size = Vector2(240, 0)
		h.add_child(UiTheme.swatch(Data.item_color(id), 16))
		h.add_child(UiTheme.label("%s  ×%d" % [tr("item_" + id), Game.count(id)], 17))
		h.tooltip_text = tr("item_%s_desc" % id)
		h.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(h)
	if ids.is_empty():
		list.add_child(UiTheme.label(tr("ui_empty"), 16, UiTheme.DIM))
	list.add_child(HSeparator.new())
	list.add_child(UiTheme.label(tr("ui_upgrades"), 18, UiTheme.CYAN))
	var ups := []
	for u in Game.upgrades:
		ups.append(tr("up_" + u))
	list.add_child(UiTheme.label(", ".join(ups) if ups.size() > 0 else "—", 15))
	list.add_child(UiTheme.label(tr("ui_parts") + "  %d/8" % Game.parts_found.size(), 18, UiTheme.CYAN))
	var ps := []
	for p in Game.parts_found:
		ps.append(tr("part_" + p))
	list.add_child(UiTheme.label(", ".join(ps) if ps.size() > 0 else "—", 15))
	list.add_child(UiTheme.label(tr("ui_echoes") + "  %d" % Game.echoes.size(), 18, UiTheme.CYAN))
	for e in Game.echoes:
		var l := UiTheme.label("◆ " + tr(e), 14, UiTheme.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(760, 0)
		list.add_child(l)
