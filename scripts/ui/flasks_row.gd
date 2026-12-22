extends Control
## Los frascos de luz, bajo la batería de RIKO: cuáles están llenos, de qué, y cuál está elegido.
## Aparecen con la Linterna de cristal.

const W := 26.0
const STEP := 38.0

var light: Node                # scripts/systems/light.gd
var _shown := {}               # nivel que se ve en cada frasco, para que suba y baje suave
var _t := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 42)

func _process(delta: float) -> void:
	_t += delta
	var list: Array = light.flasks()
	for i in list.size():
		var want: float = 1.0 if list[i] != "" else (light.filling() if i == light.filling_slot() else 0.0)
		_shown[i] = move_toward(_shown.get(i, want), want, delta * 3.0)
	queue_redraw()

func _draw() -> void:
	var list: Array = light.flasks()
	var font := UiTheme.bold()
	for i in list.size():
		var x := 1.0 + i * STEP
		var on: bool = i == int(light.state.sel)
		var c: Color = light.COLORS.get(list[i] if list[i] != "" else light.filling_color(), UiTheme.DIM)
		var body := Rect2(x, 11.0, W, 26.0)
		var line := (c.lerp(Color.WHITE, 0.45) if list[i] != "" else UiTheme.CYAN) if on else Color(0.56, 0.7, 0.72, 0.75)
		draw_rect(Rect2(x + W * 0.5 - 4.0, 5.0, 8.0, 7.0), Color(line, 0.85))                 # cuello
		draw_rect(Rect2(x + W * 0.5 - 6.0, 2.0, 12.0, 4.0), Color("c98a4a") if on else Color("8a6a4a"))      # tapón
		if on:
			draw_style_box(_box(Color(line, 0.16), Color(line, 0.0), 11.0), body.grow(3.0))
		draw_style_box(_box(Color(0.03, 0.1, 0.13, 0.9), line, 8.0, 2 if on else 1), body)
		var k: float = _shown.get(i, 0.0)
		if k > 0.02:
			var h := (body.size.y - 6.0) * k
			var fill := Rect2(x + 3.0, body.end.y - 3.0 - h, W - 6.0, h)
			draw_style_box(_box(c, Color(c, 0.0), minf(5.0, h * 0.5)), fill)
			draw_rect(Rect2(fill.position.x + 3.0, fill.position.y + 2.0, 3.0, maxf(0.0, h - 6.0)), Color(1, 1, 1, 0.35))
			var bob := sin(_t * 2.2 + i) * 2.0
			draw_circle(Vector2(x + W * 0.62, fill.position.y + h * 0.5 + bob), 1.8, Color(1, 1, 1, 0.6 * k))
		var num := str(i + 1)
		draw_string_outline(font, Vector2(x + W - 2.0, 41.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 5, Color(0.02, 0.05, 0.07))
		draw_string(font, Vector2(x + W - 2.0, 41.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, line)
	var tip: String = light.tip()
	if tip != "":
		var left := list.size() * STEP + 10.0
		var fs := 14                # las frases largas encogen un poco antes que salirse
		while fs > 10 and UiTheme.font().get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - left:
			fs -= 1
		draw_string(UiTheme.font(), Vector2(left, 29.0), tip, HORIZONTAL_ALIGNMENT_LEFT, size.x - left, fs, light.tip_color())

static func _box(bg: Color, border: Color, radius: float, width: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(int(radius))
	return sb
