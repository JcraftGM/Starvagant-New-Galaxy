extends HBoxContainer
## Fila de la tripulación bajo la energía: quién va con RIKO, qué hace, cómo está de ánimo y
## quién quiere hablar. Un clic abre el panel del robot.

var crew: GameSystem
var _sig := ""
var _t := 0.0

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	visible = false

func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	var team: Array = crew.party()
	var ask: Array = crew.talk.open().keys().filter(func(r): return crew.talk.wants(r))
	var sig := str([team, team.map(func(r): return [crew.job(r).o, int(float(Game.companion(r).get("mood", 70.0)) / 5.0)]), ask, crew.slots()])
	if sig == _sig:
		return
	_sig = sig
	for c in get_children():
		c.queue_free()
	visible = not team.is_empty() or not ask.is_empty()
	for rid in team:
		_chip(rid, crew.job(rid).o)
	for rid in ask:
		if not rid in team:
			_chip(rid, "")
	if team.size() == 1 and ask.is_empty():
		var h := UiTheme.key_hint(tr("key_rmb"), tr("crew_hint"), 12, UiTheme.DIM)
		h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(h)

func _chip(rid: String, order: String) -> void:
	var col := UiTheme.readable(Color(Data.robots[rid].color))
	var b := Button.new()
	b.theme_type_variation = "FlatButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(74 if order != "" else 48, 40)
	b.tooltip_text = "%s · %s" % [Data.robots[rid].name, tr("crew_o_" + _family(order)) if order != "" else tr("crew_wants")]
	b.pressed.connect(func():
		if crew.world.hud.window == null:
			crew.open_talk(rid))
	add_child(b)
	var pi := UiTheme.tex_rect(UiTheme.icon("robot_" + rid), 34)
	pi.position = Vector2(4, 1)
	b.add_child(pi)
	var over := Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mood := float(Game.companion(rid).get("mood", 70.0)) / 100.0
	var ask: bool = crew.talk.wants(rid)
	over.draw.connect(func():
		over.draw_rect(Rect2(5, 36, 32, 3), Color(0, 0, 0, 0.5))
		over.draw_rect(Rect2(5, 36, 32 * mood, 3), UiTheme.GREEN if mood > 0.6 else (UiTheme.GOLD if mood > 0.3 else UiTheme.RED))
		if order != "":
			preload("res://scripts/ui/crew_wheel.gd").symbol(over, order, Vector2(55, 19), col, 0.72)
		if ask:
			over.draw_circle(Vector2(38, 7), 7.5, UiTheme.GOLD)
			over.draw_string(UiTheme.bold(), Vector2(35.5, 12), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("0b1c22")))
	b.add_child(over)

static func _family(order: String) -> String:
	return order if order in ["work", "wait"] else "follow"
