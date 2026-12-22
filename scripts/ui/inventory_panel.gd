extends WindowBase
## Inventario (Tab): objetos, piezas de la nave y mejoras, y ecos encontrados.

var page: VBoxContainer
var detail: Label

func build() -> void:
	title_label.text = tr("ui_inventory")
	glyph_name = "inventory"
	set_subtitle(tr("ui_inventory_sub"))
	custom_minimum_size = Vector2(940, 600)
	body.add_child(tabs([tr("ui_items"), tr("ui_ship_upgrades"), tr("ui_echoes") + " (%d)" % Game.echoes.size()], _show))
	page = scroll(440)
	detail = UiTheme.label("", 15, UiTheme.DIM)
	body.add_child(detail)
	_show(0)

func _show(i: int) -> void:
	for c in page.get_children():
		c.queue_free()
	detail.text = ""
	match i:
		0: _items()
		1: _ship()
		2: _echoes()

func _items() -> void:
	var ids: Array = Game.inventory.keys().filter(func(k): return Game.count(k) > 0)
	ids.sort_custom(func(a, b): return Data.items.get(a, {}).get("tier", 9) < Data.items.get(b, {}).get("tier", 9))
	if ids.is_empty():
		page.add_child(UiTheme.label(tr("ui_empty"), 16, UiTheme.DIM))
		return
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	page.add_child(grid)
	for id in ids:
		var slot := PanelContainer.new()
		slot.theme_type_variation = "Slot"
		slot.custom_minimum_size = Vector2(116, 122)
		slot.tooltip_text = tr("item_%s_desc" % id)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.mouse_entered.connect(func(): detail.text = tr("item_" + id) + " — " + tr("item_%s_desc" % id))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		slot.add_child(v)
		var ic := UiTheme.item_icon(id, 64)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(ic)
		var capped: bool = Game.has_flag("depot") and not Data.items.get(id, {}).get("free", false)
		var over: bool = capped and Game.room(id) <= 0
		var n := UiTheme.title("%d/%d" % [Game.count(id), Game.storage] if capped else "×%d" % Game.count(id), 16, UiTheme.RED if over else UiTheme.CYAN)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
		if capped:
			var bar := UiTheme.bar(UiTheme.RED if over else UiTheme.CYAN, 4)
			bar.max_value = Game.storage
			bar.value = Game.count(id)
			v.add_child(bar)
		var nm := UiTheme.label(tr("item_" + id), 12, UiTheme.DIM)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		nm.custom_minimum_size = Vector2(100, 0)
		v.add_child(nm)
		grid.add_child(slot)

func _ship() -> void:
	section(tr("ui_parts") + "  %d/8" % Game.parts_found.size(), page)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 6)
	page.add_child(grid)
	for part in Data.planet("fronda").parts:
		var have: bool = part in Game.parts_found
		var slot := PanelContainer.new()
		slot.theme_type_variation = "Slot"
		slot.tooltip_text = tr("part_" + part) + ("" if have else "  (" + tr("ui_missing") + ")")
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		var ic := UiTheme.tex_rect(UiTheme.icon("part_" + part), 84)
		if not have:
			ic.modulate = Color(0.18, 0.22, 0.25, 0.9)
		slot.add_child(ic)
		grid.add_child(slot)
	section(tr("ui_upgrades"), page)
	if Game.upgrades.is_empty():
		page.add_child(UiTheme.label("—", 15, UiTheme.DIM))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	page.add_child(flow)
	for u in Game.upgrades:
		var p := PanelContainer.new()
		p.theme_type_variation = "Card"
		var h := HBoxContainer.new()
		p.add_child(h)
		var t: Texture2D = UiTheme.icon(u) if UiTheme.icon(u) else UiTheme.glyph("star")
		h.add_child(UiTheme.tex_rect(t, 40, Color.WHITE if UiTheme.icon(u) else UiTheme.GOLD))
		h.add_child(UiTheme.label(tr("up_" + u), 15))
		flow.add_child(p)
	section(tr("ui_robot_cores"), page)
	var ch := HBoxContainer.new()
	ch.add_child(UiTheme.item_icon("robot_core", 40))
	ch.add_child(UiTheme.label(tr("ui_cores_status") % [Game.count("robot_core"), Game.companions.size()], 15))
	page.add_child(ch)

func _echoes() -> void:
	if Game.echoes.is_empty():
		page.add_child(UiTheme.wrap(tr("ui_no_echoes"), 15, UiTheme.DIM, 840))
	for e in Game.echoes:
		var p := PanelContainer.new()
		p.theme_type_variation = "Card"
		page.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		p.add_child(h)
		h.add_child(UiTheme.item_icon("echo", 44))
		h.add_child(UiTheme.wrap(tr(e), 15, Color("d8c8f0"), 780))
