extends RefCounted
## Sección de la Fábrica de robots: tres núcleos, una frase de cada uno y a quién despertar.

static func build(panel: Control, crew: GameSystem) -> void:
	var offer: Array = crew.offer()
	panel.section(panel.tr("crew_offer"), panel.body)
	panel.body.add_child(UiTheme.wrap(panel.tr("crew_offer_text"), 14, UiTheme.DIM, 820))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.body.add_child(row)
	for rid in offer:
		var info: Dictionary = Data.robots[rid]
		var on: bool = crew.state.pick == rid
		var col := UiTheme.readable(Color(info.color))
		var p := PanelContainer.new()
		p.theme_type_variation = "Card"
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(268, 0)
		row.add_child(p)
		if on:
			UiTheme.glow(p, col)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		p.add_child(v)
		var h := HBoxContainer.new()
		v.add_child(h)
		var pi := UiTheme.tex_rect(UiTheme.icon("robot_" + rid), 64)
		if not on:
			pi.modulate = Color(0.62, 0.72, 0.78)
		h.add_child(pi)
		var nv := VBoxContainer.new()
		nv.add_theme_constant_override("separation", 0)
		h.add_child(nv)
		nv.add_child(UiTheme.title(info.name, 19, col))
		nv.add_child(UiTheme.wrap(panel.tr("rob_%s_trait" % rid), 13, UiTheme.DIM, 170))
		var said := UiTheme.wrap("«%s»" % panel.tr("rob_%s_core" % rid), 14, UiTheme.TEXT, 244)
		said.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(said)
		v.add_child(UiTheme.wrap("★ " + panel.tr("rob_%s_field" % rid), 13, UiTheme.GREEN, 244))
		var b := Button.new()
		b.text = ("✓ " + panel.tr("crew_picked")) if on else panel.tr("crew_wake")
		b.disabled = on
		b.pressed.connect(func():
			crew.pick(rid)
			Sfx.play("robot_voice_%d" % info.voice, -4.0)
			panel._rebuild())
		v.add_child(b)
