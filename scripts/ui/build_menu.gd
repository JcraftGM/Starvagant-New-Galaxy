extends WindowBase
## Menú de construcción (B): edificios por categoría, con icono, coste y energía. El que pide
## la guía va primero; en los que aún no se pueden hacer, «Guíame» los marca como meta.

const CATS := {
	"all": [],
	"power": ["solar", "battery", "pylon", "geothermal"],
	"production": ["workshop", "refinery", "foundry", "exotic_lab", "garage", "drydock", "robot_factory", "shipyard"],
	"gather": ["warehouse", "harvester", "extractor", "greenhouse", "cryo_drill", "plasma_condenser"],
	"utility": ["lamp", "charger", "radar", "dorm", "node_station", "transmitter"],
}
static var _last_cat := 0
var grid: GridContainer
var _wanted := ""              # lo que pide la guía ahora mismo

func build() -> void:
	live = true
	title_label.text = tr("ui_build")
	glyph_name = "build"
	set_subtitle(tr("ui_build_sub"))
	custom_minimum_size = Vector2(980, 620)
	var names := []
	for k in CATS:
		names.append(tr("cat_" + k))
	_wanted = hud.tutorial.focus("building")
	if _wanted != "" and _last_cat > 0 and not _wanted in CATS.values()[_last_cat]:
		_last_cat = 0
	body.add_child(tabs(names, _fill, _last_cat))
	var list := scroll(480)
	grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	list.add_child(grid)
	_fill(_last_cat)

func refresh() -> void:
	_fill(_last_cat)

func _fill(ci: int) -> void:
	_last_cat = ci
	_wanted = hud.tutorial.focus("building")
	for c in grid.get_children():
		c.queue_free()
	var cat: String = CATS.keys()[ci]
	var ids: Array = []
	for id in Data.buildings:
		if cat == "all" or id in CATS[cat]:
			ids.append(id)
	# Primero lo que se puede construir, luego lo bloqueado
	var avail := []
	var locked := []
	for id in ids:
		var d: Dictionary = Data.buildings[id]
		if d.get("unlock", "") == "never":
			continue
		if Game.has_flag(d.get("unlock", "start")):
			avail.append(id)
		elif _show_locked(d):
			locked.append(id)
	if _wanted in avail:
		avail.erase(_wanted)
		avail.push_front(_wanted)
	for id in avail + locked:
		grid.add_child(_card(id, id in avail))

func _card(id: String, unlocked: bool) -> Control:
	var d: Dictionary = Data.buildings[id]
	var can := unlocked and Game.has_items(d.get("cost", {}))
	var p := Button.new()
	p.custom_minimum_size = Vector2(300, 150)
	p.disabled = not can
	p.focus_mode = Control.FOCUS_NONE
	p.add_theme_stylebox_override("normal", UiTheme.skin("card" if unlocked else "card_locked", 12))
	p.add_theme_stylebox_override("hover", UiTheme.skin("card_hover", 12))
	p.add_theme_stylebox_override("pressed", UiTheme.skin("card_hover", 12))
	p.add_theme_stylebox_override("disabled", UiTheme.skin("card" if unlocked else "card_locked", 12))
	p.tooltip_text = tr("bld_%s_desc" % id)
	p.pressed.connect(func(): _choose(id))
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 10)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	var ic := UiTheme.tex_rect(UiTheme.icon("bld_" + id), 84)
	if not unlocked:
		ic.modulate = Color(0.25, 0.3, 0.33, 0.9)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var nl := UiTheme.title(tr("bld_" + id), 17, UiTheme.TEXT if unlocked else UiTheme.DIM)
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nl.custom_minimum_size = Vector2(180, 0)
	v.add_child(nl)
	var pw: float = d.get("power", 0.0) + d.get("solar", 0.0)
	if pw != 0.0:
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 3)
		ph.add_child(UiTheme.tex_rect(UiTheme.glyph("bolt"), 14, UiTheme.GREEN if pw > 0 else UiTheme.GOLD))
		ph.add_child(UiTheme.label(("+" if pw > 0 else "") + str(pw) + " W" + (" ☀" if d.has("solar") else ""), 13, UiTheme.GREEN if pw > 0 else UiTheme.GOLD))
		v.add_child(ph)
	if not unlocked:
		var lh := HBoxContainer.new()
		lh.add_child(UiTheme.tex_rect(UiTheme.glyph("lock"), 14, UiTheme.PINK))
		var ll := UiTheme.wrap(_unlock_text(d.unlock), 13, UiTheme.PINK, 170)
		lh.add_child(ll)
		v.add_child(lh)
	else:
		var cr := UiTheme.cost_row(d.get("cost", {}), 13)
		cr.custom_minimum_size = Vector2(180, 0)
		v.add_child(cr)
		var built: int = Game.world.colony.count(id) if Game.world else 0
		if built > 0:
			v.add_child(UiTheme.label(tr("ui_built_n") % built, 12, UiTheme.DIM))
	_mouse_ignore(m)
	if id == _wanted:
		UiTheme.glow(p)
	elif not can and not hud.tutorial.act1_on():
		var g := UiTheme.icon_button("target", tr("gd_guide_me"), func():
			var h2: Node = hud
			h2.tutorial.pin("build", id)
			h2.close_window(), "FlatButton")
		g.focus_mode = Control.FOCUS_NONE
		g.add_theme_font_size_override("font_size", 13)
		g.add_theme_constant_override("icon_max_width", 14)
		g.add_theme_color_override("font_color", UiTheme.GOLD)
		g.add_theme_color_override("icon_normal_color", UiTheme.GOLD)
		p.add_child(g)
		g.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		g.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		g.grow_vertical = Control.GROW_DIRECTION_BEGIN
		g.offset_left = -6
		g.offset_right = -6
		g.offset_top = -6
		g.offset_bottom = -6
	return p

func _mouse_ignore(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mouse_ignore(c)

func _show_locked(d: Dictionary) -> bool:
	var u: String = d.get("unlock", "")
	return u.begins_with("part_") and Game.planet_id == "fronda"

func _unlock_text(u: String) -> String:
	if u.begins_with("part_"):
		return tr("ui_locked_by") + " " + tr(u)
	return tr("unlock_" + u)

func _choose(id: String) -> void:
	var h: Node = hud
	h.close_window()
	h.build_ctrl.start(id)
