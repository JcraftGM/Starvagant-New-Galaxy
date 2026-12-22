extends WindowBase
## Hablar con un robot: lo que tiene que decir, lo que pide, cómo se lleva con los demás y qué
## sabe hacer fuera. De aquí sale «Ven conmigo».

var rid := ""
var crew: GameSystem
var _line := []

func build() -> void:
	live = true
	custom_minimum_size = Vector2(620, 340)
	var info: Dictionary = Data.robots[rid]
	title_label.text = info.name
	title_label.add_theme_color_override("font_color", UiTheme.readable(Color(info.color)))
	icon_tex = UiTheme.icon("robot_" + rid)
	set_subtitle(tr("rob_%s_trait" % rid))
	_line = crew.talk.line(rid)
	crew.talk.hear(rid)
	crew.talk.met(rid)
	Sfx.play("robot_voice_%d" % info.voice, -6.0)
	_fill()

func refresh() -> void:
	_fill()

func _fill() -> void:
	clear_body()
	var req: Dictionary = crew.talk.request(rid)
	body.add_child(UiTheme.wrap("«%s»" % (crew.talk.ask_text(rid) if not req.is_empty() else tr(_line[0]).format(_line[1])), 19, UiTheme.TEXT, 580))
	if not req.is_empty():
		var p := PanelContainer.new()
		p.theme_type_variation = "SoftPanel"
		body.add_child(p)
		var h := HBoxContainer.new()
		p.add_child(h)
		h.add_child(UiTheme.tex_rect(UiTheme.glyph("heart"), 18, UiTheme.PINK))
		var i: Dictionary = crew.talk.info_of(rid)
		if i.t == "bring":
			var cr := UiTheme.cost_row(i.items, 16)
			cr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(cr)
			var b := button(tr("crew_give"), func():
				if crew.talk.deliver(rid):
					hud.close_window(), not crew.talk.can_deliver(rid))
			b.theme_type_variation = "PrimaryButton"
			h.add_child(b)
		else:
			h.add_child(UiTheme.wrap(crew.talk.progress(rid), 15, UiTheme.GOLD, 520))
		body.add_child(UiTheme.label(tr("crew_no_rush"), 13, UiTheme.DIM))
	body.add_child(HSeparator.new())
	body.add_child(UiTheme.wrap("★ " + tr("rob_%s_field" % rid), 15, UiTheme.GREEN, 580))
	for t in crew.ties(rid):
		if crew.talk.knows(rid, t[0]):
			body.add_child(tie_label(crew, t, 14))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(fill)
	body.add_child(buttons(crew, rid, hud))

## «Se entiende con MUSGO: rinden un 15 % más juntos.»
static func tie_label(system: GameSystem, t: Array, size: int) -> Label:
	var pct := int(round(absf((system.cfg.pair_bonus if t[1] else system.cfg.clash_bonus) - 1.0) * 100.0))
	var key := "crew_tie_good" if t[1] else "crew_tie_bad"
	return UiTheme.wrap(TranslationServer.translate(key).format({"n": Data.robots[t[0]].name, "p": pct}), size, UiTheme.GREEN if t[1] else Color("ff9a7a"), 330)

## Llevárselo, cambiarlo por el que va o mandarlo a casa.
static func buttons(system: GameSystem, who: String, p_hud: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var duty := Game.duty(who)
	if duty == "follow":
		b.text = TranslationServer.translate("crew_o_home")
		b.pressed.connect(func():
			system.order(who, "home")
			p_hud.close_window())
	elif duty != "":
		b.text = TranslationServer.translate("crew_busy")
		b.disabled = true
	else:
		var full: bool = system.party().size() >= system.slots()
		b.text = TranslationServer.translate("crew_come_swap").format({"n": Data.robots[system.party()[0]].name}) if full else TranslationServer.translate("crew_come")
		b.theme_type_variation = "PrimaryButton"
		b.pressed.connect(func():
			system.join(who, true)
			p_hud.close_window())
	row.add_child(b)
	return row
