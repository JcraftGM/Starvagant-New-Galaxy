class_name SongScore
extends Control
## Una frase dibujada como una partitura pequeña: cada nota es una barra, más alta cuanto más
## aguda y más larga cuanto más dura. Con `beat` >= 0 pasa el cursor y se encienden las que suenan.

const LOW := -1
const HIGH := 8

var phrase := {}               # {"id", "color", "notes": [[pulso, grado, duración], …]}
var color := Color.WHITE
var beat := -1.0
var dim := false

func _init(p: Dictionary = {}, tint: Color = Color.WHITE, min_size: Vector2 = Vector2(120, 34)) -> void:
	phrase = p
	color = tint
	custom_minimum_size = min_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func at(b: float) -> void:
	if absf(b - beat) > 0.02:
		beat = b
		queue_redraw()

func _draw() -> void:
	var h := size.y
	var w := size.x
	var bar := Color(1, 1, 1, 0.07)
	for i in 5:
		draw_line(Vector2(w * i / 4.0, 1), Vector2(w * i / 4.0, h - 1), bar, 1.0 if i % 2 else 2.0)
	if phrase.is_empty():
		return
	var th := clampf(h / 9.0, 3.0, 7.0)
	for n in phrase.notes:
		var x0: float = n[0] / 8.0 * w
		var x1: float = (n[0] + n[2]) / 8.0 * w - 2.0
		var y: float = lerpf(h - th - 1.0, 1.0, (float(n[1]) - LOW) / (HIGH - LOW))
		var on: bool = beat >= n[0] and beat < n[0] + n[2]
		var c := color.lerp(Color.WHITE, 0.55) if on else Color(color, 0.35 if dim else 0.85)
		var r := Rect2(x0, y, maxf(x1 - x0, th), th)
		if on:
			draw_style_box(_box(Color(color, 0.35), th), r.grow(3.0))
		draw_style_box(_box(c, th), r)
	if beat >= 0.0:
		var x := beat / 8.0 * w
		draw_line(Vector2(x, 0), Vector2(x, h), Color(1, 1, 1, 0.55), 1.5)

static var _boxes := {}

static func _box(c: Color, th: float) -> StyleBoxFlat:
	var key := "%s%d" % [c.to_html(), int(th)]
	if not _boxes.has(key):
		var b := StyleBoxFlat.new()
		b.bg_color = c
		b.set_corner_radius_all(int(th / 2.0 + 0.5))
		_boxes[key] = b
	return _boxes[key]
