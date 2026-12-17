extends WindowBase
## Ayuda (F1): cómo se juega, por temas. Cada tema es una lista de entradas con icono.

const PAGES := {
	"controls": [],
	"survive": [["glyph:battery", "help_battery"], ["glyph:sun", "help_cycle"], ["glyph:moon", "help_night"]],
	"colony": [["bld_workshop", "help_build"], ["bld_solar", "help_power"], ["bld_refinery", "help_stations"], ["bld_lamp", "help_light"]],
	"explore": [["glyph:scan", "help_scan"], ["part_reactor", "help_parts"], ["bld_radar", "help_radar"], ["rover", "help_rover"], ["item_echo", "help_echoes"]],
	"robots": [["item_robot_core", "help_cores"], ["bld_robot_factory", "help_factory"], ["robot", "help_tasks"]],
	"travel": [["bld_drydock", "help_ship"], ["ship_errante", "help_planets"], ["bld_transmitter", "help_ending"]],
}
const CONTROLS := [
	["W+A+S+D", "help_k_move"], ["Shift", "help_k_sprint"], ["E", "help_k_use"], ["Space", "help_k_pulse"],
	["F", "help_k_scan"], ["Q+R", "help_k_rotate"], ["Wheel", "help_k_zoom"], ["B", "help_k_build"],
	["Tab", "help_k_inventory"], ["M", "help_k_map"], ["J", "help_k_journal"], ["C", "help_k_robots"],
	["V", "help_k_vehicle"], ["Enter", "help_k_dialog"], ["F1", "help_k_help"], ["Esc", "help_k_menu"],
]

var page_box: VBoxContainer

func build() -> void:
	title_label.text = tr("ui_help")
	glyph_name = "help"
	set_subtitle(tr("help_subtitle"))
	custom_minimum_size = Vector2(900, 600)
	var names := []
	for k in PAGES:
		names.append(tr("help_tab_" + k))
	body.add_child(tabs(names, _show_page))
	page_box = scroll(460)
	var again := UiTheme.icon_button("star", tr("help_replay_tutorial"), func():
		for k in Game.flags.keys():
			if String(k).begins_with("tut_"):
				Game.flags.erase(k)
		Game.flags.erase("tutorial_done")
		var t: Node = hud.tutorial
		hud.close_window()
		t._step = -1
		t._next())
	again.size_flags_horizontal = Control.SIZE_SHRINK_END
	body.add_child(again)
	_show_page(0)

func _show_page(i: int) -> void:
	for c in page_box.get_children():
		c.queue_free()
	var key: String = PAGES.keys()[i]
	if key == "controls":
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 40)
		g.add_theme_constant_override("v_separation", 10)
		page_box.add_child(g)
		for c in CONTROLS:
			var h := HBoxContainer.new()
			h.custom_minimum_size = Vector2(400, 0)
			var kb := HBoxContainer.new()
			kb.custom_minimum_size = Vector2(140, 0)
			kb.add_theme_constant_override("separation", 4)
			for k in String(c[0]).split("+"):
				kb.add_child(UiTheme.keycap(tr("key_wheel") if k == "Wheel" else k, 15))
			h.add_child(kb)
			h.add_child(UiTheme.label(tr(c[1]), 16))
			g.add_child(h)
		return
	for e in PAGES[key]:
		var card := PanelContainer.new()
		card.theme_type_variation = "Card"
		page_box.add_child(card)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		card.add_child(h)
		var ic: String = e[0]
		if ic.begins_with("glyph:"):
			h.add_child(UiTheme.tex_rect(UiTheme.glyph(ic.substr(6)), 48, UiTheme.CYAN))
		else:
			h.add_child(UiTheme.tex_rect(UiTheme.icon(ic), 64))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		h.add_child(v)
		v.add_child(UiTheme.title(tr(e[1] + "_title"), 18, UiTheme.TEXT))
		v.add_child(UiTheme.wrap(tr(e[1] + "_text"), 15, Color("c8dcd8"), 740))
