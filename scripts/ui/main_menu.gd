extends CanvasLayer
## Menú principal.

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
	var title := UiTheme.label("STARVAGANT", 76, Color.WHITE)
	title.add_theme_constant_override("outline_size", 14)
	title.add_theme_color_override("font_outline_color", Color("0b2a40"))
	title.position = Vector2(80, 90)
	root.add_child(title)
	var sub := UiTheme.label("NEW GALAXY", 40, UiTheme.PINK)
	sub.position = Vector2(86, 182)
	sub.add_theme_constant_override("outline_size", 10)
	root.add_child(sub)
	var tag := UiTheme.label(tr("menu_tagline"), 18, UiTheme.CYAN)
	tag.position = Vector2(88, 240)
	root.add_child(tag)
	box = VBoxContainer.new()
	box.position = Vector2(88, 320)
	box.custom_minimum_size = Vector2(320, 0)
	root.add_child(box)
	_buttons()
	var ver := UiTheme.label("v" + str(ProjectSettings.get_setting("application/config/version")) + " · AxisJS Software", 13, UiTheme.DIM)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position = Vector2(20, -30)
	root.add_child(ver)

func _buttons() -> void:
	for c in box.get_children():
		c.queue_free()
	if Game.has_save(0):
		_btn(tr("menu_continue"), func(): continue_game.emit())
	_btn(tr("menu_new"), _new_dialog)
	_btn(tr("menu_options"), _options)
	_btn(tr("menu_controls"), _controls)
	_btn(tr("menu_credits"), _credits)
	_btn(tr("menu_quit"), func(): get_tree().quit())

func _btn(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 44)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(func():
		Sfx.play("click", -6.0)
		cb.call())
	box.add_child(b)

func _side_panel(title: String) -> VBoxContainer:
	if panel_extra:
		panel_extra.queue_free()
	var p := PanelContainer.new()
	p.position = Vector2(470, 300)
	p.custom_minimum_size = Vector2(620, 380)
	root.add_child(p)
	panel_extra = p
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UiTheme.label(title, 24, UiTheme.CYAN))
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
	var b := Button.new()
	b.text = tr("menu_start")
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func():
		var s := -1
		if le.text.strip_edges() != "":
			s = absi(le.text.strip_edges().hash()) % 1000000 if not le.text.is_valid_int() else absi(int(le.text))
		new_game.emit(s))
	v.add_child(b)

func _options() -> void:
	var v := _side_panel(tr("menu_options"))
	var o := preload("res://scripts/ui/options_box.gd").new()
	v.add_child(o)
	var b := Button.new()
	b.text = tr("ui_apply")
	b.pressed.connect(func():
		get_tree().reload_current_scene())
	v.add_child(b)

func _controls() -> void:
	var v := _side_panel(tr("menu_controls"))
	var l := UiTheme.label(tr("controls_text"), 16)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(580, 0)
	v.add_child(l)

func _credits() -> void:
	var v := _side_panel(tr("menu_credits"))
	var l := UiTheme.label(tr("credits"), 16)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(580, 0)
	v.add_child(l)
