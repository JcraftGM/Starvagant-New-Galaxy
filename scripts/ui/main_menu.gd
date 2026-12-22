extends CanvasLayer
## Menú principal.

const Tutorial := preload("res://scripts/ui/tutorial.gd")

signal new_game(seed_v: int)
signal continue_game

var root: Control
var box: VBoxContainer
var panel_extra: Control = null

func _ready() -> void:
	layer = 8
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.theme()
	add_child(root)
	# Degradado oscuro a la izquierda para leer bien el menú sobre el espacio
	var g := Gradient.new()
	g.set_color(0, Color(0.01, 0.03, 0.05, 0.92))
	g.set_color(1, Color(0.01, 0.03, 0.05, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(1, 0)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.custom_minimum_size = Vector2(760, 0)
	shade.size = Vector2(760, 900)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var accent := ColorRect.new()
	accent.color = UiTheme.CYAN
	accent.position = Vector2(70, 100)
	accent.size = Vector2(4, 170)
	root.add_child(accent)
	var title := UiTheme.title("STARVAGANT", 80, Color.WHITE)
	title.add_theme_constant_override("outline_size", 12)
	title.add_theme_color_override("font_outline_color", Color("0b2a40"))
	title.position = Vector2(92, 86)
	root.add_child(title)
	var sub := UiTheme.title("NEW GALAXY", 42, UiTheme.PINK)
	sub.position = Vector2(96, 184)
	sub.add_theme_constant_override("outline_size", 8)
	root.add_child(sub)
	var tag := UiTheme.label(tr("menu_tagline"), 18, UiTheme.CYAN)
	tag.position = Vector2(98, 240)
	root.add_child(tag)
	box = VBoxContainer.new()
	box.position = Vector2(92, 320)
	box.custom_minimum_size = Vector2(340, 0)
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)
	_buttons()
	var ver := UiTheme.label("v" + str(ProjectSettings.get_setting("application/config/version")) + " · AxisJS Software", 13, UiTheme.DIM)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position = Vector2(24, -34)
	root.add_child(ver)
	var hint := UiTheme.key_hint("F1", tr("menu_help_hint"), 13, UiTheme.DIM)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.position = Vector2(-260, -40)
	root.add_child(hint)

func _buttons() -> void:
	for c in box.get_children():
		c.queue_free()
	if Game.has_save(0):
		_btn("arrow", tr("menu_continue"), func(): continue_game.emit(), true)
	_btn("star", tr("menu_new"), _new_dialog, not Game.has_save(0))
	_btn("gear", tr("menu_options"), _options)
	_btn("help", tr("menu_controls"), _controls)
	_btn("journal", tr("menu_credits"), _credits)
	_btn("close", tr("menu_quit"), func(): get_tree().quit())

func _btn(glyph: String, text: String, cb: Callable, primary: bool = false) -> void:
	var b := UiTheme.icon_button(glyph, text, func():
		Sfx.play("click", -6.0)
		cb.call(), "PrimaryButton" if primary else "")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(340, 50)
	b.add_theme_font_size_override("font_size", 21)
	b.add_theme_constant_override("icon_max_width", 26)
	box.add_child(b)

func _side_panel(title: String) -> VBoxContainer:
	if panel_extra:
		panel_extra.queue_free()
	var p := PanelContainer.new()
	p.position = Vector2(480, 300)
	p.custom_minimum_size = Vector2(660, 420)
	root.add_child(p)
	panel_extra = p
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UiTheme.title(title, 26, UiTheme.CYAN))
	v.add_child(HSeparator.new())
	p.modulate.a = 0.0
	p.create_tween().tween_property(p, "modulate:a", 1.0, 0.18)
	return v

func _new_dialog() -> void:
	var v := _side_panel(tr("menu_new"))
	if Game.has_save(0):
		v.add_child(UiTheme.label(tr("menu_overwrite"), 15, UiTheme.PINK))
	var h := HBoxContainer.new()
	v.add_child(h)
	h.add_child(UiTheme.label(tr("menu_seed"), 16))
	var le := LineEdit.new()
	le.placeholder_text = tr("menu_seed_random")
	le.custom_minimum_size = Vector2(240, 0)
	h.add_child(le)
	v.add_child(UiTheme.wrap(tr("menu_new_text"), 15, UiTheme.DIM, 600))
	v.add_child(UiTheme.title(tr("opt_guide"), 17, UiTheme.CYAN))
	v.add_child(_guide_choice())
	var b := Button.new()
	b.text = tr("menu_start")
	b.theme_type_variation = "PrimaryButton"
	b.custom_minimum_size = Vector2(0, 48)
	b.pressed.connect(func():
		var s := -1
		if le.text.strip_edges() != "":
			s = absi(le.text.strip_edges().hash()) % 1000000 if not le.text.is_valid_int() else absi(int(le.text))
		new_game.emit(s))
	v.add_child(b)

## Cuánta ayuda quiere quien empieza: guía completa, solo consejos o nada.
func _guide_choice() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	var inner := []
	for m in Tutorial.MODES:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "TabButton"
		b.custom_minimum_size = Vector2(205, 0)
		b.button_pressed = Tutorial.default_mode() == m
		b.pressed.connect(func():
			Sfx.play("click", -8.0)
			Loc.set_setting("general", "guide", m))
		var mg := MarginContainer.new()
		mg.set_anchors_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "right", "top", "bottom"]:
			mg.add_theme_constant_override("margin_" + side, 10)
		mg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(mg)
		var t := VBoxContainer.new()
		t.add_theme_constant_override("separation", 3)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mg.add_child(t)
		var tl := UiTheme.title(tr("gd_mode_" + m), 17, UiTheme.TEXT)
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.add_child(tl)
		var dl := UiTheme.wrap(tr("gd_mode_%s_desc" % m), 13, Color("b8ccc8"), 180)
		dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.add_child(dl)
		h.add_child(b)
		inner.append(mg)
	# Un botón no mide lo que lleva dentro: todas toman la altura del texto más largo del idioma.
	var fit := func():
		var tall: float = inner.map(func(c): return c.get_combined_minimum_size().y).max()
		for c in inner:
			c.get_parent().custom_minimum_size.y = tall
	for c in inner:
		c.minimum_size_changed.connect(fit)
	h.ready.connect(fit)
	return h

func _options() -> void:
	var v := _side_panel(tr("menu_options"))
	var o := preload("res://scripts/ui/options_box.gd").new()
	v.add_child(o)
	var b := Button.new()
	b.text = tr("ui_apply")
	b.theme_type_variation = "PrimaryButton"
	b.pressed.connect(func():
		get_tree().reload_current_scene())
	v.add_child(b)

func _controls() -> void:
	var v := _side_panel(tr("menu_controls"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	for c in preload("res://scripts/ui/help_panel.gd").CONTROLS.filter(func(e): return e.size() == 2):
		var h := HBoxContainer.new()
		var kb := HBoxContainer.new()
		kb.custom_minimum_size = Vector2(120, 0)
		kb.add_theme_constant_override("separation", 3)
		for k in String(c[0]).split("+"):
			kb.add_child(UiTheme.keycap(tr("key_wheel") if k == "Wheel" else k, 14))
		h.add_child(kb)
		h.add_child(UiTheme.label(tr(c[1]), 15))
		g.add_child(h)

func _credits() -> void:
	var v := _side_panel(tr("menu_credits"))
	var l := UiTheme.label(tr("credits"), 16)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(580, 0)
	v.add_child(l)
