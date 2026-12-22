extends RefCounted
## Tablón de encargos de la colonia, dentro del panel de la baliza (economy.gd pone las reglas).

static func fill(panel: Control, eco: GameSystem) -> void:
	panel.section(TranslationServer.translate("ui_orders"), panel.body)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	panel.body.add_child(top)
	top.add_child(UiTheme.wrap(TranslationServer.translate("order_about"), 14, UiTheme.DIM, 520))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(fill)
	top.add_child(_streak(eco))
	var o: Dictionary = eco.order()
	if not o.is_empty():
		panel.body.add_child(_current(panel, eco, o))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.body.add_child(row)
	var offers: Array = eco.state.get("board", {}).get("offers", [])
	for f in offers:
		row.add_child(_offer(panel, eco, f, not o.is_empty()))
	if offers.is_empty():
		row.add_child(UiTheme.label(TranslationServer.translate("order_none"), 14, UiTheme.DIM))

## La racha: un punto por cada encargo seguido, y lo que suma.
static func _streak(eco: GameSystem) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.add_child(UiTheme.label(TranslationServer.translate("order_streak"), 14, UiTheme.DIM))
	var n: int = eco.streak()
	for i in int(eco.cfg.orders.streak_max):
		h.add_child(UiTheme.tex_rect(UiTheme.glyph("star"), 16, UiTheme.GOLD if i < n else Color(1, 1, 1, 0.18)))
	h.add_child(UiTheme.title("+%d %%" % roundi(n * eco.cfg.orders.streak * 100.0), 16, UiTheme.GOLD if n > 0 else UiTheme.DIM))
	return h

static func _icon(o: Dictionary, size: float) -> Control:
	match o.kind:
		"gather":
			var first: String = Kinds.get_kind(o.thing)["yield"].keys()[0]
			return UiTheme.item_icon(first, size)
		"chispa": return UiTheme.tex_rect(UiTheme.glyph("pulse"), size * 0.7, UiTheme.PINK)
	return UiTheme.item_icon(o.item, size)

static func _pay(eco: GameSystem, o: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.add_child(UiTheme.item_icon("titanium_coin", 24))
	h.add_child(UiTheme.title("+%d" % eco.reward(o), 18, UiTheme.GOLD))
	return h

static func _offer(panel: Control, eco: GameSystem, o: Dictionary, busy: bool) -> Control:
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	p.custom_minimum_size = Vector2(266, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	h.add_child(_icon(o, 40))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	h.add_child(tv)
	tv.add_child(UiTheme.label(eco.asker_name(o), 12, UiTheme.DIM))
	tv.add_child(UiTheme.wrap(eco.order_title(o), 15, UiTheme.TEXT, 186))
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(push)
	var foot := HBoxContainer.new()
	v.add_child(foot)
	var pay := _pay(eco, o)
	pay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(pay)
	var take: Button = panel.button(TranslationServer.translate("order_take"), func():
		if eco.take_order(o):
			panel.refresh(), busy)
	panel._mark(take, "order:take:" + o.kind)
	foot.add_child(take)
	return p

static func _current(panel: Control, eco: GameSystem, o: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.theme_type_variation = "SoftPanel"
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	h.add_child(_icon(o, 44))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UiTheme.title(eco.order_title(o), 17, UiTheme.TEXT))
	var have: int = mini(Game.count(o.item), int(o.n)) if o.has("item") else mini(Quests.objective_value(o.id, 0, o.obj[0]), int(o.n))
	v.add_child(UiTheme.label("%d/%d · %s" % [have, int(o.n), TranslationServer.translate("eco_hours_left").format({"n": ceili(eco.hours_left())})], 14, UiTheme.GREEN if have >= int(o.n) else UiTheme.DIM))
	h.add_child(_pay(eco, o))
	if o.has("item"):
		var give: Button = panel.button(TranslationServer.translate("order_give"), func():
			if eco.deliver():
				panel.refresh(), not eco.can_deliver())
		give.theme_type_variation = "PrimaryButton"
		give.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(give)
		panel._mark(give, "order:give")
	var drop: Button = UiTheme.icon_button("close", TranslationServer.translate("order_drop"), func():
		eco.drop_order()
		panel.refresh(), "FlatButton")
	drop.add_theme_font_size_override("font_size", 14)
	drop.add_theme_color_override("font_color", UiTheme.RED)
	drop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(drop)
	return p
