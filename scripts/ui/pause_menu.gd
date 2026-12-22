extends WindowBase
## Menú de pausa: continuar, guardar, ayuda, opciones, menú principal, salir.

func _init() -> void:
	super._init()
	pause_game = true

func build() -> void:
	title_label.text = tr("ui_paused")
	glyph_name = "gear"
	custom_minimum_size = Vector2(860, 520)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	body.add_child(h)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(260, 0)
	left.add_theme_constant_override("separation", 8)
	h.add_child(left)
	var r := UiTheme.icon_button("arrow", tr("ui_resume"), func(): hud.close_window(), "PrimaryButton")
	left.add_child(r)
	left.add_child(UiTheme.icon_button("check", tr("ui_save"), func():
		Game.save_game()
		hud.toast(tr("toast_saved"), UiTheme.GREEN)))
	left.add_child(UiTheme.icon_button("help", tr("ui_help"), func():
		var hh: Node = hud
		hh.close_window()
		hh.open_window(preload("res://scripts/ui/help_panel.gd").new())))
	left.add_child(UiTheme.icon_button("map", tr("ui_main_menu"), func():
		Game.save_game()
		get_tree().paused = false
		Events.request_travel.emit("__menu__")))
	left.add_child(UiTheme.icon_button("close", tr("ui_quit"), func():
		Game.save_game()
		get_tree().quit()))
	for b in left.get_children():
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 44)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(right)
	section(tr("menu_options"), right)
	right.add_child(preload("res://scripts/ui/options_box.gd").new())
