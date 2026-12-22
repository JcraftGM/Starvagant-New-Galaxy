extends VBoxContainer
## Opciones: idioma, volúmenes, calidad gráfica, densidad de vegetación, oclusión ambiental, pantalla
## completa, cuánta ayuda da el juego y cómo busca el escáner.

const Tutorial := preload("res://scripts/ui/tutorial.gd")

func _ready() -> void:
	add_theme_constant_override("separation", 4)
	var lang := OptionButton.new()
	for i in Loc.LANGS.size():
		lang.add_item(Loc.LANG_NAMES[Loc.LANGS[i]], i)
		if Loc.LANGS[i] == Loc.lang():
			lang.select(i)
	lang.item_selected.connect(func(i):
		Loc.set_lang(Loc.LANGS[i])
		UiTheme.on_language_changed())
	_row(tr("opt_language"), lang)
	for bus in ["Master", "Music", "SFX", "Amb"]:
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.custom_minimum_size = Vector2(200, 0)
		s.value = Loc.get_setting("audio", bus, 0.8 if bus != "Music" else 0.6)
		s.value_changed.connect(func(v):
			Loc.set_setting("audio", bus, v)
			Sfx.apply_volumes())
		_row(tr("opt_vol_" + bus.to_lower()), s)
	var qual := OptionButton.new()
	for i in 4:
		qual.add_item(tr(["opt_low", "opt_medium", "opt_high", "opt_ultra"][i]), i)
	qual.select(GfxQuality.level())
	qual.item_selected.connect(func(i):
		Loc.set_setting("video", "quality", i)
		GfxQuality.apply(get_viewport())
		if Game.world:
			Game.world.day_cycle.apply_quality())
	_row(tr("opt_quality"), qual)
	var dens := OptionButton.new()
	var vals := [0.5, 1.0, 1.6]
	for i in 3:
		dens.add_item(tr(["opt_low", "opt_medium", "opt_high"][i]), i)
		if absf(float(Loc.get_setting("video", "density", 1.0)) - vals[i]) < 0.01:
			dens.select(i)
	dens.item_selected.connect(func(i): Loc.set_setting("video", "density", vals[i]))
	_row(tr("opt_density"), dens)
	var ssao := CheckBox.new()
	ssao.button_pressed = Loc.get_setting("video", "ssao", true)
	ssao.toggled.connect(func(on):
		Loc.set_setting("video", "ssao", on)
		if Game.world:
			Game.world.day_cycle.apply_quality())
	_row(tr("opt_ssao"), ssao)
	var fs := CheckBox.new()
	fs.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	fs.toggled.connect(func(on):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
		Loc.set_setting("video", "fullscreen", on))
	_row(tr("opt_fullscreen"), fs)
	var tut := OptionButton.new()
	var now: String = Game.world.hud.tutorial.mode() if Game.world else Tutorial.default_mode()
	for i in Tutorial.MODES.size():
		tut.add_item(tr("gd_mode_" + Tutorial.MODES[i]), i)
		tut.set_item_tooltip(i, tr("gd_mode_%s_desc" % Tutorial.MODES[i]))
	tut.select(maxi(0, Tutorial.MODES.find(now)))
	tut.item_selected.connect(func(i):
		if Game.world:
			Game.world.hud.tutorial.set_mode(Tutorial.MODES[i])
		else:
			Loc.set_setting("general", "guide", Tutorial.MODES[i]))
	_row(tr("opt_guide"), tut)
	var search := OptionButton.new()
	var ways := ["cones", "guided"]
	for i in ways.size():
		search.add_item(tr("opt_search_" + ways[i]), i)
		search.set_item_tooltip(i, tr("opt_search_%s_desc" % ways[i]))
	search.select(maxi(0, ways.find(Loc.get_setting("general", "search", "cones"))))
	search.item_selected.connect(func(i): Loc.set_setting("general", "search", ways[i]))
	_row(tr("opt_search"), search)

func _row(text: String, ctrl: Control) -> void:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, 36)
	var l := UiTheme.label(text, 16)
	l.custom_minimum_size = Vector2(230, 0)
	h.add_child(l)
	ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ctrl)
	add_child(h)
