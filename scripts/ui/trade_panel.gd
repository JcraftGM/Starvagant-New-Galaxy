extends WindowBase
## Puesto de trueque: comprar materiales de los planetas conocidos, vender lo que sobra, y
## gastar titanios en pistas de ecos y pinturas. Los precios los pone economy.gd.

const COLUMNS := 4
static var _tab := 0

var eco: GameSystem
var _coins: Label
var _page: VBoxContainer

func build() -> void:
	live = true
	title_label.text = tr("eco_post")
	icon_tex = UiTheme.icon("eco_post")
	glyph_name = "target"
	set_subtitle(tr("eco_post_sub"))
	custom_minimum_size = Vector2(980, 600)
	header_extra.add_theme_constant_override("separation", 6)
	header_extra.add_child(UiTheme.item_icon("titanium_coin", 34))
	_coins = UiTheme.title("", 22, UiTheme.GOLD)
	header_extra.add_child(_coins)
	body.add_child(tabs([tr("eco_buy"), tr("eco_sell"), tr("eco_extras")], func(i):
		_tab = i
		_page.get_parent().scroll_vertical = 0
		refresh(), _tab))
	_page = scroll(430)
	body.add_child(UiTheme.wrap(tr("eco_price_note"), 13, UiTheme.DIM, 900))
	refresh()

func refresh() -> void:
	_coins.text = str(Game.count("titanium_coin"))
	for c in _page.get_children():
		c.queue_free()
	match _tab:
		0: _goods(eco.goods(), true)
		1: _goods(_mine(), false)
		2:
			_echo()
			_paints()

## Lo que se puede vender, primero lo que más hay.
func _mine() -> Array:
	var out := Data.items.keys().filter(func(i): return Data.items[i].has("value") and Game.count(i) > 0)
	out.sort_custom(func(a, b): return Game.count(a) > Game.count(b))
	return out

func _goods(ids: Array, buying: bool) -> void:
	if ids.is_empty():
		_page.add_child(UiTheme.label(tr("ui_empty"), 16, UiTheme.DIM))
		return
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_page.add_child(grid)
	for id in ids:
		grid.add_child(_card(id, buying))

func _card(id: String, buying: bool) -> Control:
	var lot := int(Data.items[id].lot)
	var price: int = eco.buy_price(id) if buying else eco.sell_price(id)
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	p.custom_minimum_size = Vector2(228, 0)
	p.tooltip_text = tr("item_%s_desc" % id)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	h.add_child(UiTheme.item_icon(id, 46))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	var nm := UiTheme.title(tr("item_" + id), 15, UiTheme.TEXT)
	nm.clip_text = true
	tv.add_child(nm)
	tv.add_child(UiTheme.label("%d/%d" % [Game.count(id), Game.storage], 13, UiTheme.DIM if Game.room(id) > 0 else UiTheme.RED))
	tv.add_child(_trend(id, buying))
	var b := button("×%d   " % lot + ("−%d" if buying else "+%d") % price, func():
		if eco.buy(id) if buying else eco.sell(id):
			refresh()
		else:
			Sfx.play("deny", -8.0), not eco.can_buy(id) if buying else price <= 0 or Game.count(id) < lot)
	b.icon = UiTheme.icon("item_titanium_coin")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_theme_constant_override("icon_max_width", 24)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)
	b.theme_type_variation = "PrimaryButton" if buying and not b.disabled else ""
	_mark(b, ("buy:" if buying else "sell:") + id)
	v.add_child(b)
	return p

## Cuánto se ha movido el precio con las últimas compras y ventas.
func _trend(id: String, buying: bool) -> Label:
	var pct := roundi((eco.index(id) - 1.0) * 100.0)
	if pct == 0:
		return UiTheme.label(tr("eco_price_usual"), 13, UiTheme.DIM)
	return UiTheme.label("%s %d %%" % ["+" if pct > 0 else "−", absi(pct)], 13, UiTheme.RED if (pct > 0) == buying else UiTheme.GREEN)

# ------------------------------------------------------------------ pistas y pinturas
func _echo() -> void:
	section(tr("eco_hint"), _page)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_page.add_child(h)
	h.add_child(UiTheme.item_icon("echo", 48))
	var left: int = eco.hidden_echoes().size()
	h.add_child(UiTheme.wrap(tr("eco_hint_desc") if left > 0 else tr("eco_hint_none"), 15, UiTheme.TEXT, 560))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(fill)
	var b := _price_button(tr("eco_hint_buy"), eco.buy_price("echo"), func():
		if eco.buy_hint():
			refresh())
	b.disabled = b.disabled or left == 0
	_mark(b, "buy:echo")
	h.add_child(b)

func _price_button(text: String, price: int, cb: Callable) -> Button:
	var b := button("%s   %d" % [text, price], cb, Game.count("titanium_coin") < price)
	b.icon = UiTheme.icon("item_titanium_coin")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_constant_override("icon_max_width", 24)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)
	return b

func _paints() -> void:
	section(tr("eco_paint"), _page)
	_page.add_child(UiTheme.wrap(tr("eco_paint_desc"), 15, UiTheme.TEXT, 900))
	for g in eco.cfg.paints.groups:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_page.add_child(row)
		var name := UiTheme.title(Data.game.protagonist_name if g == "riko" else tr("eco_paint_" + g), 16, UiTheme.TEXT)
		name.custom_minimum_size = Vector2(120, 0)
		row.add_child(name)
		row.add_child(_swatch(g, "", Color("e2662a"), true))
		for p in eco.cfg.paints.list:
			row.add_child(_swatch(g, p.id, Color(p.color), Game.has_flag(p.get("unlock", ""))))

func _swatch(group: String, id: String, color: Color, open: bool) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.custom_minimum_size = Vector2(104, 0)
	var on: bool = eco.painted(group) == id
	var mine: bool = eco.owns(group, id)
	var price := int(eco.cfg.paints.groups[group])
	var b := Button.new()
	b.custom_minimum_size = Vector2(104, 44)
	b.disabled = not open or (not mine and Game.count("titanium_coin") < price)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(7)
	sb.set_border_width_all(3 if on else 1)
	sb.border_color = UiTheme.GREEN if on else Color(1, 1, 1, 0.35)
	var hover := sb.duplicate()
	hover.border_color = Color.WHITE
	hover.set_border_width_all(2)
	var off := sb.duplicate()
	off.bg_color = Color(color.darkened(0.45), 0.7)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("disabled", off)
	b.tooltip_text = tr("paint_" + id) if id != "" else tr("paint_original")
	if not open:
		b.icon = UiTheme.glyph("lock")
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 18)
		b.tooltip_text += "\n%s %s" % [tr("ui_locked_by"), tr("planet_" + id)]
	b.pressed.connect(func():
		if eco.use_paint(group, id):
			refresh())
	v.add_child(b)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 3)
	v.add_child(foot)
	if on:
		foot.add_child(UiTheme.label(tr("eco_paint_on"), 12, UiTheme.GREEN))
	elif mine:
		foot.add_child(UiTheme.label(tr("eco_paint_mine"), 12, UiTheme.DIM))
	else:
		foot.add_child(UiTheme.item_icon("titanium_coin", 16))
		foot.add_child(UiTheme.label(str(price), 13, UiTheme.GOLD if not b.disabled else UiTheme.DIM))
	return v
