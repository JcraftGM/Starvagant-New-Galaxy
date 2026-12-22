extends WindowBase
## Ayuda (F1): los controles y todas las lecciones, por temas, para releerlas cuando se
## quiera. Las que aún no han salido se resumen en una línea para no adelantar nada, con un
## botón para verlas todas; las que se pueden practicar ahora mismo llevan «Guíame». Abajo se elige
## cuánta ayuda da el juego.

const Lessons := preload("res://scripts/tutorial/lessons.gd")
const Card := preload("res://scripts/tutorial/lesson_card.gd")
const Tutorial := preload("res://scripts/ui/tutorial.gd")
## Teclas, texto y, si todavía no sirven para nada, la condición para enseñarlas (las de lessons.gd).
const CONTROLS := [
	["W+A+S+D", "help_k_move"], ["Shift", "help_k_sprint"], ["E", "help_k_use"], ["Space", "help_k_pulse"],
	["F", "help_k_scan"], ["Q+R", "help_k_rotate"], ["Wheel", "help_k_zoom"], ["B", "help_k_build"],
	["Tab", "help_k_inventory"], ["M", "help_k_map"], ["J", "help_k_journal"], ["C", "help_k_robots"],
	["V", "help_k_vehicle"], ["G", "help_k_guide"], ["N", "help_k_routes", "sys:routes:open"], ["Enter", "help_k_dialog"], ["F1", "help_k_help"],
	["Esc", "help_k_menu"], ["Rmb", "help_k_crew", "robots:1"],
	["Z", "help_k_store", "sys:light:has"], ["T", "help_k_light", "sys:light:has"], ["1+2+3", "help_k_flask", "sys:light:has", "!upgrade:flasks"],
	["1+2+3+4+5", "help_k_flask", "upgrade:flasks"],
]
static var _last_page := 0
static var _show_all := false

var page_box: VBoxContainer
var _tabs: HBoxContainer

func build() -> void:
	title_label.text = tr("ui_help")
	glyph_name = "help"
	custom_minimum_size = Vector2(940, 640)
	# Se abre por el tema que tenga algo nuevo
	var page := _last_page
	for i in Lessons.TOPICS.size():
		if _fresh(Lessons.TOPICS[i]):
			page = i + 1
			break
	var names := [tr("help_tab_controls")]
	for t in Lessons.TOPICS:
		names.append(tr("help_tab_" + t))
	_tabs = tabs(names, _show_page, page)
	body.add_child(_tabs)
	for i in Lessons.TOPICS.size():
		if _fresh(Lessons.TOPICS[i]):
			var dot := UiTheme.swatch(UiTheme.PINK, 10)
			dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			dot.position = Vector2(-7, -3)
			_tabs.get_child(i + 1).add_child(dot)
	page_box = scroll(430)
	_foot()
	_show_page(page)

func _lessons(topic: String) -> Array:
	return Lessons.all().filter(func(l): return l.topic == topic)

func _state(l: Dictionary) -> String:
	return hud.tutorial.lessons.state(l.id)

func _fresh(topic: String) -> bool:
	return _lessons(topic).any(func(l): return _state(l) == "new")

# ------------------------------------------------------------------ páginas
func _show_page(i: int) -> void:
	_last_page = i
	for c in page_box.get_children():
		page_box.remove_child(c)
		c.queue_free()
	var known := Lessons.all().filter(func(l): return _state(l) != "").size()
	set_subtitle(tr("help_known").format({"n": known, "m": Lessons.all().size()}))
	if i == 0:
		_controls()
		return
	var hidden := 0
	for l in _lessons(Lessons.TOPICS[i - 1]):
		if _state(l) == "" and not _show_all:
			hidden += 1
			continue
		_lesson(l)
	if hidden > 0:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		page_box.add_child(h)
		h.add_child(UiTheme.tex_rect(UiTheme.glyph("lock"), 18, UiTheme.DIM))
		var t := UiTheme.label(tr("help_hidden").format({"n": hidden}), 15, UiTheme.DIM)
		h.add_child(t)
		var b := UiTheme.icon_button("arrow", tr("help_show_all"), func():
			_show_all = true
			_show_page(_last_page), "FlatButton")
		b.add_theme_font_size_override("font_size", 15)
		h.add_child(b)

func _controls() -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 40)
	g.add_theme_constant_override("v_separation", 10)
	page_box.add_child(g)
	for c in CONTROLS:
		if not c.slice(2).all(hud.tutorial.lessons.check):
			continue
		var h := HBoxContainer.new()
		h.custom_minimum_size = Vector2(410, 0)
		var kb := HBoxContainer.new()
		kb.custom_minimum_size = Vector2(140, 0)
		kb.add_theme_constant_override("separation", 4)
		for k in String(c[0]).split("+"):
			kb.add_child(UiTheme.keycap(UiTheme.key_text(k), 15))
		h.add_child(kb)
		h.add_child(UiTheme.wrap(tr(c[1]), 16, UiTheme.TEXT, 250))
		g.add_child(h)

func _lesson(l: Dictionary) -> void:
	var state := _state(l)
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	page_box.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)
	var ic := Card.lesson_icon(l, 56)
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var th := HBoxContainer.new()
	v.add_child(th)
	th.add_child(UiTheme.title(Lessons.text(l.id, "title"), 18, UiTheme.TEXT))
	if state == "new":
		th.add_child(UiTheme.swatch(UiTheme.PINK, 10))
		hud.tutorial.lessons.mark(l.id, "seen")
	elif state == "done":
		th.add_child(UiTheme.tex_rect(UiTheme.glyph("check"), 15, UiTheme.GREEN))
	if hud.tutorial.can_guide(l):
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		th.add_child(gap)
		var b := UiTheme.icon_button("arrow", tr("gd_guide_me"), func():
			hud.tutorial.guide_lesson(l)
			hud.close_window())
		b.add_theme_font_size_override("font_size", 14)
		th.add_child(b)
	v.add_child(UiTheme.wrap(Lessons.text(l.id, "text"), 15, Color("d8e8e4"), 780))
	var act := Lessons.text(l.id, "do")
	if act != "":
		var dr := HBoxContainer.new()
		dr.add_theme_constant_override("separation", 5)
		v.add_child(dr)
		for k in String(l.get("keys", "")).split("+", false):
			dr.add_child(UiTheme.keycap(UiTheme.key_text(k), 13))
		dr.add_child(UiTheme.label(act, 14, UiTheme.GOLD))
	var more := Lessons.text(l.id, "more")
	if more != "":
		v.add_child(UiTheme.wrap(more, 14, UiTheme.DIM, 780))

# ------------------------------------------------------------------ cuánta ayuda
func _foot() -> void:
	body.add_child(HSeparator.new())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	body.add_child(h)
	h.add_child(UiTheme.label(tr("opt_guide"), 15, UiTheme.DIM))
	var group := ButtonGroup.new()
	for m in Tutorial.MODES:
		var b := Button.new()
		b.text = tr("gd_mode_" + m)
		b.tooltip_text = tr("gd_mode_%s_desc" % m)
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "TabButton"
		b.add_theme_font_size_override("font_size", 14)
		b.button_pressed = hud.tutorial.mode() == m
		b.pressed.connect(func(): hud.tutorial.set_mode(m))
		h.add_child(b)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(gap)
	var again := UiTheme.icon_button("star", tr("help_repeat"), func():
		hud.tutorial.lessons.restart()
		hud.close_window(), "FlatButton")
	again.add_theme_font_size_override("font_size", 14)
	again.tooltip_text = tr("help_repeat_desc")
	h.add_child(again)
