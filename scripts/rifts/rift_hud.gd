extends VBoxContainer
## Lo que las grietas añaden bajo la batería. Fuera, a cuántos metros está la grieta y cuánto le
## queda abierta. Dentro, por dónde va RIKO, qué pide el siguiente sello y qué botín lleva.

const Art := preload("res://scripts/rifts/rift_art.gd")

var sys: GameSystem
var _line: HBoxContainer
var _icon: TextureRect
var _text: Label
var _track: Control
var _need: Label
var _bag: HFlowContainer
var _sig := ""
var _flash := 0.0

func _ready() -> void:
	add_theme_constant_override("separation", 5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line = HBoxContainer.new()
	_line.add_theme_constant_override("separation", 8)
	add_child(_line)
	_icon = UiTheme.tex_rect(UiTheme.glyph("target"), 18, sys.MAP_COLOR)
	_line.add_child(_icon)
	_text = UiTheme.title("", 15, UiTheme.TEXT)
	_line.add_child(_text)
	_track = Control.new()
	_track.custom_minimum_size = Vector2(300, 34)
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.draw.connect(_draw_track)
	add_child(_track)
	_need = UiTheme.label("", 14, UiTheme.GOLD)
	add_child(_need)
	_bag = HFlowContainer.new()
	_bag.add_theme_constant_override("h_separation", 10)
	add_child(_bag)
	visible = false

func _process(delta: float) -> void:
	var inside: bool = sys.inside != null
	visible = inside or sys.is_open()
	if not visible:
		return
	_flash = maxf(0.0, _flash - delta)
	_track.visible = inside
	_need.visible = inside
	_bag.visible = inside
	if not inside:
		var s := int(sys.left())
		_text.text = tr("rift_row").format({"m": sys._dist(), "t": "%d:%02d" % [s / 60, s % 60]})
		return
	var p: Node3D = sys.inside
	_text.text = tr("rift_at_%s" % ["start", "rest", "rest", "rest", "bottom_row"][p.stage]).format({"n": p.stage}) if p.at_stop \
		else tr("rift_at_room")
	_need.text = _next(p)
	_need.add_theme_color_override("font_color", UiTheme.RED if _short(p) else UiTheme.GOLD)
	_track.queue_redraw()
	var b: Dictionary = p.bag()
	var sig := str(b)
	if sig != _sig:
		_sig = sig
		for c in _bag.get_children():
			c.queue_free()
		for id in b:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 3)
			h.add_child(UiTheme.item_icon(id, 22))
			h.add_child(UiTheme.title("%d" % b[id], 15, UiTheme.TEXT))
			_bag.add_child(h)
	_bag.modulate = Color.WHITE.lerp(Color(2.2, 1.8, 1.0), _flash)

func _short(p: Node3D) -> bool:
	return p.room != null and not p.at_stop and not p.room.solved and Game.battery <= p.room.cost

func _next(p: Node3D) -> String:
	var t := ""
	if p.room != null and not p.at_stop:
		if p.room.solved:
			t = tr("rift_next_open")
		else:
			t = tr("rift_next_short" if _short(p) else "rift_next").format({"n": roundi(p.room.cost)})
	elif p.stage == 4:
		t = tr("rift_next_out")
	else:
		t = tr("rift_next_pick")
	return t + ("" if p.pact == "" else "\n" + tr("rift_pact_on").format({"x": tr("pact_" + p.pact)}))

## El recorrido: un punto por sala, un rombo por parada, y lo hecho, encendido.
func _draw_track() -> void:
	var p: Node3D = sys.inside
	if p == null:
		return
	var w := _track.size.x - 16.0
	var y := 14.0
	# Paradas en 0, 3, 6, 9 y 11; salas entre medias
	var at := func(u: float) -> Vector2: return Vector2(8.0 + w * u / 11.0, y)
	var stops := [0.0, 3.0, 6.0, 9.0, 11.0]
	_track.draw_line(at.call(0.0), at.call(11.0), Color(1, 1, 1, 0.18), 2.0)
	_track.draw_line(at.call(0.0), at.call(stops[p.stage]), Color(Art.DEPTH[p.stage], 0.9), 2.5)
	for k in 7:
		var u: float = [1.0, 2.0, 4.0, 5.0, 7.0, 8.0, 10.0][k]
		var c: Color = Art.DEPTH[k / 2]
		var done: bool = k < p.opened
		_track.draw_circle(at.call(u), 3.6, Color(c, 1.0) if done else Color(0.05, 0.07, 0.12))
		_track.draw_arc(at.call(u), 3.6, 0.0, TAU, 16, Color(c, 1.0 if done else 0.5), 1.4, true)
	for i in 5:
		var c: Color = Art.DEPTH[i]
		var q: Vector2 = at.call(stops[i])
		var r := 7.0
		var dia := PackedVector2Array([q + Vector2(0, -r), q + Vector2(r, 0), q + Vector2(0, r), q + Vector2(-r, 0)])
		_track.draw_colored_polygon(dia, c if i <= p.stage else Color(0.05, 0.07, 0.12))
		dia.append(dia[0])
		_track.draw_polyline(dia, Color(c, 1.0 if i <= p.stage else 0.6), 1.6, true)
	var here: float = stops[p.stage]
	if not p.at_stop:
		here = [1.0, 2.0, 4.0, 5.0, 7.0, 8.0, 10.0][mini(p.opened - (1 if p.room != null and p.room.solved else 0), 6)]
	var m: Vector2 = at.call(here) + Vector2(0, 11.0)
	_track.draw_colored_polygon(PackedVector2Array([m, m + Vector2(5, 8), m + Vector2(-5, 8)]), UiTheme.PINK)

func pulse() -> void:
	_flash = 1.0

## Fundido a blanco violeta al cruzar el desgarrón.
func veil() -> void:
	var r := ColorRect.new()
	r.color = Color(0.86, 0.80, 1.0)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sys.world.hud.root.add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tw.tween_callback(r.queue_free)
