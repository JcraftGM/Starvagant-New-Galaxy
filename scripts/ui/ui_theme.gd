class_name UiTheme
extends RefCounted
## Tema visual de la interfaz: paneles oscuros translúcidos con acentos cian y rosa,
## fuente Exo 2 con respaldo Noto Sans (chino, japonés, coreano).

const CYAN := Color("5cf3ff")
const PINK := Color("ff7ae0")
const GREEN := Color("8dff9a")
const GOLD := Color("ffd36a")
const TEXT := Color("e8f4f0")
const DIM := Color("8fa8a4")
const PANEL := Color(0.03, 0.07, 0.08, 0.82)

static var _theme: Theme
static var _font: FontVariation

static func font() -> Font:
	if _font == null:
		_font = FontVariation.new()
		var base: FontFile = load("res://assets/fonts/Exo2.ttf")
		_font.base_font = base
		_font.variation_opentype = {"wght": 500}
		_update_fallbacks()
	return _font

static func _update_fallbacks() -> void:
	var sc: Font = load("res://assets/fonts/NotoSansSC.ttf")
	var jp: Font = load("res://assets/fonts/NotoSansJP.ttf")
	var kr: Font = load("res://assets/fonts/NotoSansKR.ttf")
	var order := [sc, jp, kr]
	match TranslationServer.get_locale().substr(0, 2):
		"ja": order = [jp, sc, kr]
		"ko": order = [kr, sc, jp]
	var base: FontFile = _font.base_font
	base.fallbacks = order

static func on_language_changed() -> void:
	if _font:
		_update_fallbacks()

static func panel_style(color: Color = PANEL, border: Color = Color(0.36, 0.95, 1.0, 0.35), radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	return sb

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.7))
	t.set_constant("outline_size", "Label", 3)
	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_stylebox("panel", "Panel", panel_style())
	var b := panel_style(Color(0.08, 0.18, 0.2, 0.9), Color(0.36, 0.95, 1.0, 0.5), 8)
	var bh := panel_style(Color(0.12, 0.3, 0.32, 0.95), CYAN, 8)
	var bp := panel_style(Color(0.2, 0.1, 0.22, 0.95), PINK, 8)
	var bd := panel_style(Color(0.06, 0.08, 0.09, 0.7), Color(0.4, 0.4, 0.4, 0.3), 8)
	for s in [b, bh, bp, bd]:
		s.shadow_size = 0
		s.content_margin_top = 6
		s.content_margin_bottom = 6
	t.set_stylebox("normal", "Button", b)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", bh)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", DIM)
	var pb_bg := panel_style(Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.15), 4)
	pb_bg.content_margin_top = 0
	pb_bg.content_margin_bottom = 0
	pb_bg.shadow_size = 0
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = CYAN
	pb_fill.set_corner_radius_all(4)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 8)
	var le := panel_style(Color(0, 0, 0, 0.5), CYAN, 6)
	le.shadow_size = 0
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("normal", "TextEdit", le)
	t.set_stylebox("normal", "OptionButton", b)
	t.set_stylebox("hover", "OptionButton", bh)
	t.set_stylebox("pressed", "OptionButton", bp)
	t.set_stylebox("normal", "CheckBox", StyleBoxEmpty.new())
	_theme = t
	return t

static func label(text: String, size: int = 18, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func swatch(color: Color, size: int = 14) -> Control:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(size / 2)
	sb.border_color = Color(1, 1, 1, 0.5)
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

static func cost_text(cost: Dictionary) -> String:
	var parts := []
	for k in cost:
		var have := Game.count(k)
		var mark := "" if have >= int(cost[k]) else " !"
		parts.append("%s %d/%d%s" % [TranslationServer.translate("item_" + k), mini(have, int(cost[k])), int(cost[k]), mark])
	return ", ".join(parts)
