extends PanelContainer
## Balance de la noche: qué máquinas aguantaron, qué pasó con la energía y el premio. Sale al
## amanecer arriba en el centro, no detiene el juego y se va sola.

const SHOW := 11.0             # segundos en pantalla
const MAX_ICONS := 12

func show_night(t: Dictionary, list: Array, gift: Dictionary) -> void:
	theme_type_variation = "SoftPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var kept := list.filter(func(b): return not b.extra.has("dark")).size()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(UiTheme.tex_rect(UiTheme.glyph("moon"), 22, UiTheme.GOLD))
	var title := UiTheme.title(tr("sky_card_title"), 19, UiTheme.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiTheme.title("%d/%d" % [kept, list.size()], 22, UiTheme.GREEN if kept == list.size() else UiTheme.TEXT))
	# Máquinas: encendidas las que aguantaron, apagadas las demás
	var icons := HBoxContainer.new()
	icons.add_theme_constant_override("separation", 4)
	v.add_child(icons)
	for b in list.slice(0, MAX_ICONS):
		var ic := UiTheme.tex_rect(UiTheme.icon("bld_" + b.id), 34)
		if b.extra.has("dark"):
			ic.modulate = Color(0.62, 0.42, 0.52, 0.8)
		icons.add_child(ic)
	if list.size() > MAX_ICONS:
		icons.add_child(UiTheme.label("+%d" % (list.size() - MAX_ICONS), 15, UiTheme.DIM))
	var facts := HBoxContainer.new()
	facts.add_theme_constant_override("separation", 16)
	v.add_child(facts)
	for f in [["pulse", t.freed, "sky_card_freed", UiTheme.CYAN], ["target", t.caught, "sky_card_caught", UiTheme.PINK], ["bolt", int(round(float(t.won) - float(t.drunk))), "sky_card_energy", UiTheme.GOLD]]:
		if f[2] == "sky_card_caught" and int(f[1]) == 0:
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		h.add_child(UiTheme.tex_rect(UiTheme.glyph(f[0]), 16, f[3]))
		h.add_child(UiTheme.label("%s %s" % [tr(f[2]), (("%+d" if f[2] == "sky_card_energy" else "%d") % int(f[1])).replace("-", "−")], 14, UiTheme.TEXT))
		facts.add_child(h)
	if not gift.is_empty():
		v.add_child(HSeparator.new())
		var g := HBoxContainer.new()
		g.add_theme_constant_override("separation", 12)
		v.add_child(g)
		g.add_child(UiTheme.label(tr("sky_card_gift"), 14, UiTheme.DIM))
		for id in gift:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 3)
			h.add_child(UiTheme.item_icon(id, 26))
			h.add_child(UiTheme.title("+%d" % gift[id], 16, UiTheme.GREEN))
			g.add_child(h)
	preload("res://scripts/ui/hud.gd").place(self, Control.PRESET_CENTER_TOP, 16)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.5)
	tw.tween_interval(SHOW)
	tw.tween_property(self, "modulate:a", 0.0, 0.8)
	tw.tween_callback(queue_free)
