extends PanelContainer
## Indicador de arriba, en el centro: el termómetro del rastro (frío, tibio, caliente) y, en los
## retos, cuánto falta para que algo quede bien (la señal de la Antena).

var _name: Label
var _word: Label
var _bar: Control
var _value := 0.0            # 0..1, suavizado
var _want := 0.0
const HEAT := [Color("6fa8ff"), Color("ffd36a"), Color("ff7a3c")]
var _colors: Array = HEAT
var _cuts := [0.33, 0.66]
var _trend := 0              # 1 acercándose, -1 alejándose
var _off := 0.0
var _task := 0.0             # mientras un reto lo usa, el termómetro espera

func _init() -> void:
	theme_type_variation = "SoftPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	_name = UiTheme.label("", 14, UiTheme.DIM)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_name)
	_word = UiTheme.title("", 16)
	h.add_child(_word)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(270, 16)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	v.add_child(_bar)
	visible = false

## `cuts`: dónde cambia de color. `trend`: flecha de si se va a mejor o a peor. Sin `colors` es el
## termómetro del rastro, que cede el sitio a los retos.
func show_value(name: String, word: String, value: float, cuts: Array, trend: int, colors: Array = []) -> void:
	if colors.is_empty() and _task > 0.0:
		return
	_task = 0.0 if colors.is_empty() else 0.3
	_name.text = name
	_word.text = word
	if not visible:
		_value = value
	_want = value
	_cuts = cuts
	_trend = trend
	_colors = HEAT if colors.is_empty() else colors
	_off = 0.4
	visible = true
	_word.add_theme_color_override("font_color", color_at(value))

func color_at(v: float) -> Color:
	return _colors[0] if v < _cuts[0] else (_colors[1] if v < _cuts[1] else _colors[2])

func _process(delta: float) -> void:
	if not visible:
		return
	_off -= delta
	_task -= delta
	if _off <= 0.0:
		visible = false
		return
	_value = lerpf(_value, _want, 1.0 - exp(-delta * 6.0))
	_bar.queue_redraw()

func _draw_bar() -> void:
	var w := _bar.size.x
	var edges: Array = [0.0] + _cuts + [1.0]
	for i in 3:
		var on: bool = _value >= edges[i]
		var r := Rect2(edges[i] * w + 1.0, 5.0, (edges[i + 1] - edges[i]) * w - 2.0, 6.0)
		_bar.draw_rect(r, Color(_colors[i], 0.28))
		if on:
			r.size.x = minf(r.size.x, (_value - edges[i]) * w)
			_bar.draw_rect(r, _colors[i])
	var x := clampf(_value, 0.0, 1.0) * w
	var c := color_at(_value)
	_bar.draw_circle(Vector2(x, 8), 7.0, Color(0, 0, 0, 0.6))
	_bar.draw_circle(Vector2(x, 8), 5.5, c)
	if _trend != 0:
		var tip := Vector2(x + _trend * 17.0, 8)
		_bar.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-_trend * 7.0, -5), tip + Vector2(-_trend * 7.0, 5)]), Color(c, 0.9))
