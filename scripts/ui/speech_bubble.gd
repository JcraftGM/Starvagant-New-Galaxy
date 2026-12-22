extends PanelContainer
## Bocadillo de un robot: sigue su cabeza por la pantalla y se va solo. Uno por robot.

const TAIL := 9.0
const MAX_W := 300.0

var who: Node3D
var color := Color.WHITE
var _left := 3.0
var _t := 0.0

static func over(hud: Node, node: Node3D, text: String, tint: Color, secs: float = 0.0) -> void:
	if text == "":
		return
	for c in hud.floaters.get_children():
		if c.get("who") == node:
			c.queue_free()
	var b = load("res://scripts/ui/speech_bubble.gd").new()
	b.who = node
	b.color = UiTheme.readable(tint)
	b._left = secs if secs > 0.0 else 2.0 + text.length() * 0.05
	b._fill(node.info.name, text)
	hud.floaters.add_child(b)

func _fill(speaker: String, text: String) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiTheme.panel_style(Color(0.03, 0.08, 0.1, 0.9), Color(color, 0.75), 9))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	v.add_child(UiTheme.title(speaker, 12, color))
	var l := UiTheme.label(text, 15, UiTheme.TEXT)
	var w := UiTheme.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	if w > MAX_W:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = MAX_W
	v.add_child(l)
	modulate.a = 0.0

func _process(delta: float) -> void:
	_t += delta
	_left -= delta
	if _left <= 0.0 or not is_instance_valid(who) or Game.world == null:
		queue_free()
		return
	var cam: Camera3D = Game.world.camera_rig.camera
	var head: Vector3 = who.global_position + Vector3.UP * (who.model.altura() + 0.75)
	var out: bool = not who.visible or cam.is_position_behind(head)
	modulate.a = 0.0 if out else minf(minf(_t / 0.15, _left / 0.3), 1.0)
	size = Vector2.ZERO
	var p := cam.unproject_position(head)
	var vp := get_viewport_rect().size
	position = Vector2(clampf(p.x - size.x * 0.5, 12.0, vp.x - size.x - 12.0), clampf(p.y - size.y - TAIL - 4.0, 12.0, vp.y - size.y - 12.0))
	queue_redraw()

func _draw() -> void:
	var x := size.x * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(x - 7, size.y - 1), Vector2(x + 7, size.y - 1), Vector2(x, size.y + TAIL)]), Color(0.03, 0.08, 0.1, 0.9))
	draw_polyline(PackedVector2Array([Vector2(x - 7, size.y - 1), Vector2(x, size.y + TAIL), Vector2(x + 7, size.y - 1)]), Color(color, 0.75), 1.5, true)
