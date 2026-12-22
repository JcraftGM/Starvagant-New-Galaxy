class_name UiTheme
extends RefCounted
## Tema visual de la interfaz: cristal oscuro azul verdoso con escuadras cian (consolas
## de la nave), acentos rosa de OMEGA URIANA. Fuente Exo 2 con respaldo Noto Sans
## (chino, japonés, coreano). Texturas en assets/ui/skin (tools/icons/ui_skin.py),
## glifos en assets/ui/glyphs (tools/icons/ui_glyphs.py) e iconos 3D en assets/icons
## (tools/icons/render_icons.gd).

const CYAN := Color("5cf3ff")
const PINK := Color("ff7ae0")
const BLUE := Color("6fa8ff")
const GREEN := Color("8dff9a")
const GOLD := Color("ffd36a")
const RED := Color("ff6a6a")
const TEXT := Color("e8f4f0")
const DIM := Color("8fa8a4")
const PANEL := Color(0.03, 0.07, 0.08, 0.82)

static var _theme: Theme
static var _font: FontVariation
static var _font_bold: FontVariation
static var _tex_cache: Dictionary = {}

# ------------------------------------------------------------------ fuentes
static func font() -> Font:
	if _font == null:
		_font = _weight("Exo2", 450)
		_update_fallbacks()
	return _font

static func bold() -> Font:
	if _font_bold == null:
		_font_bold = _weight("Exo2", 600)
		_update_fallbacks()
	return _font_bold

## Un grosor de una fuente variable. El eje va por su etiqueta numérica: con «wght» a secas
## Godot no hace nada.
static func _weight(file: String, wght: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load("res://assets/fonts/%s.ttf" % file)
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): wght}
	return f

## Chino, japonés y coreano. Las Noto, si no se les dice el grosor, salen en el más fino, que
## apenas se lee.
static func _update_fallbacks() -> void:
	var order := ["NotoSansSC", "NotoSansJP", "NotoSansKR"]
	match TranslationServer.get_locale().substr(0, 2):
		"ja": order = ["NotoSansJP", "NotoSansSC", "NotoSansKR"]
		"ko": order = ["NotoSansKR", "NotoSansSC", "NotoSansJP"]
	for own in [[_font, 450], [_font_bold, 650]]:
		if own[0] == null:
			continue
		var list: Array[Font] = []
		for file in order:
			list.append(_weight(file, own[1]))
		own[0].fallbacks = list

static func on_language_changed() -> void:
	_update_fallbacks()

## Un color para escribir con él: si es oscuro se aclara, que los paneles son casi negros.
static func readable(c: Color) -> Color:
	return c.lerp(Color.WHITE, 0.35) if c.get_luminance() < 0.45 else c

# ------------------------------------------------------------------ texturas
static func tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t

static func glyph(name: String) -> Texture2D:
	return tex("res://assets/ui/glyphs/%s.png" % name)

## Icono 3D: "item_wood", "bld_workshop", "part_reactor", "robot", "ship_faro"...
static func icon(name: String) -> Texture2D:
	return tex("res://assets/icons/%s.png" % name)

static func skin(name: String, margin: int = 14, content: Vector4 = Vector4(14, 10, 14, 10)) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex("res://assets/ui/skin/%s.png" % name)
	sb.set_texture_margin_all(margin)
	sb.content_margin_left = content.x
	sb.content_margin_top = content.y
	sb.content_margin_right = content.z
	sb.content_margin_bottom = content.w
	return sb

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
	return sb

# ------------------------------------------------------------------ tema
static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.75))
	t.set_constant("outline_size", "Label", 4)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("bold_font", "RichTextLabel", bold())
	t.set_stylebox("panel", "PanelContainer", skin("panel", 18, Vector4(18, 14, 18, 14)))
	t.set_stylebox("panel", "Panel", skin("panel", 18))
	# Botones
	var pad := Vector4(16, 8, 16, 8)
	t.set_stylebox("normal", "Button", skin("button", 12, pad))
	t.set_stylebox("hover", "Button", skin("button_hover", 12, pad))
	t.set_stylebox("pressed", "Button", skin("button_pressed", 12, pad))
	t.set_stylebox("disabled", "Button", skin("button_disabled", 12, pad))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.56, 0.66, 0.64, 0.7))
	t.set_color("icon_normal_color", "Button", TEXT)
	t.set_color("icon_hover_color", "Button", Color.WHITE)
	t.set_color("icon_disabled_color", "Button", Color(0.56, 0.66, 0.64, 0.5))
	t.set_constant("h_separation", "Button", 8)
	t.set_font("font", "Button", bold())
	t.set_font_size("font_size", "Button", 17)
	# Botón principal (variación)
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", skin("button_primary", 12, pad))
	t.set_stylebox("hover", "PrimaryButton", skin("button_primary_hover", 12, pad))
	t.set_stylebox("pressed", "PrimaryButton", skin("button_pressed", 12, pad))
	t.set_color("font_color", "PrimaryButton", Color("06222a"))
	t.set_color("font_hover_color", "PrimaryButton", Color("031418"))
	t.set_color("icon_normal_color", "PrimaryButton", Color("06222a"))
	# Pestañas (botones conmutables)
	t.set_type_variation("TabButton", "Button")
	t.set_stylebox("normal", "TabButton", skin("tab", 12, Vector4(14, 6, 14, 6)))
	t.set_stylebox("hover", "TabButton", skin("button_hover", 12, Vector4(14, 6, 14, 6)))
	t.set_stylebox("pressed", "TabButton", skin("tab_active", 12, Vector4(14, 6, 14, 6)))
	t.set_stylebox("hover_pressed", "TabButton", skin("tab_active", 12, Vector4(14, 6, 14, 6)))
	t.set_color("font_pressed_color", "TabButton", CYAN)
	t.set_color("font_hover_pressed_color", "TabButton", CYAN)
	# Botón plano (iconos de la barra)
	t.set_type_variation("FlatButton", "Button")
	t.set_stylebox("normal", "FlatButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "FlatButton", skin("button_hover", 12, Vector4(6, 6, 6, 6)))
	t.set_stylebox("pressed", "FlatButton", skin("button_pressed", 12, Vector4(6, 6, 6, 6)))
	t.set_stylebox("disabled", "FlatButton", StyleBoxEmpty.new())
	# Tarjetas
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", skin("card", 12, Vector4(12, 10, 12, 10)))
	t.set_type_variation("CardLocked", "PanelContainer")
	t.set_stylebox("panel", "CardLocked", skin("card_locked", 12, Vector4(12, 10, 12, 10)))
	t.set_type_variation("Slot", "PanelContainer")
	t.set_stylebox("panel", "Slot", skin("slot", 10, Vector4(6, 6, 6, 6)))
	t.set_type_variation("SoftPanel", "PanelContainer")
	t.set_stylebox("panel", "SoftPanel", skin("panel_soft", 12, Vector4(14, 10, 14, 10)))
	t.set_type_variation("TutorialPanel", "PanelContainer")
	t.set_stylebox("panel", "TutorialPanel", skin("tutorial", 18, Vector4(20, 16, 20, 16)))
	# Barras
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0, 0, 0, 0.55)
	pb_bg.border_color = Color(1, 1, 1, 0.12)
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(5)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = CYAN
	pb_fill.set_corner_radius_all(5)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 8)
	# Separadores
	var sep := StyleBoxLine.new()
	sep.color = Color(0.36, 0.95, 1.0, 0.18)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 10)
	# Campos de texto
	var le := StyleBoxFlat.new()
	le.bg_color = Color(0, 0.03, 0.05, 0.7)
	le.border_color = Color(0.36, 0.95, 1.0, 0.5)
	le.set_border_width_all(1)
	le.set_corner_radius_all(6)
	le.content_margin_left = 10
	le.content_margin_right = 10
	le.content_margin_top = 6
	le.content_margin_bottom = 6
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("normal", "TextEdit", le)
	var lef := le.duplicate()
	lef.border_color = CYAN
	t.set_stylebox("focus", "LineEdit", lef)
	t.set_stylebox("focus", "TextEdit", lef)
	t.set_stylebox("normal", "OptionButton", skin("button", 12, pad))
	t.set_stylebox("hover", "OptionButton", skin("button_hover", 12, pad))
	t.set_stylebox("pressed", "OptionButton", skin("button_pressed", 12, pad))
	t.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PopupMenu", skin("tooltip", 10, Vector4(6, 6, 6, 6)))
	t.set_stylebox("hover", "PopupMenu", skin("button_hover", 12, Vector4(8, 4, 8, 4)))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("normal", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())
	t.set_icon("checked", "CheckBox", glyph("checkbox_on"))
	t.set_icon("unchecked", "CheckBox", glyph("checkbox_off"))
	t.set_icon("checked_disabled", "CheckBox", glyph("checkbox_on"))
	t.set_icon("unchecked_disabled", "CheckBox", glyph("checkbox_off"))
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_color("font_pressed_color", "CheckBox", CYAN)
	# Tooltip
	t.set_stylebox("panel", "TooltipPanel", skin("tooltip", 8, Vector4(10, 8, 10, 8)))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 15)
	# Barras de desplazamiento finas
	var sg := StyleBoxFlat.new()
	sg.bg_color = Color(0.36, 0.95, 1.0, 0.35)
	sg.set_corner_radius_all(4)
	sg.content_margin_left = 3
	sg.content_margin_right = 3
	var sgh := sg.duplicate()
	sgh.bg_color = CYAN
	var sbg := StyleBoxFlat.new()
	sbg.bg_color = Color(0, 0, 0, 0.25)
	sbg.set_corner_radius_all(4)
	sbg.content_margin_left = 3
	sbg.content_margin_right = 3
	t.set_stylebox("grabber", "VScrollBar", sg)
	t.set_stylebox("grabber_highlight", "VScrollBar", sgh)
	t.set_stylebox("grabber_pressed", "VScrollBar", sgh)
	t.set_stylebox("scroll", "VScrollBar", sbg)
	# Deslizadores
	var sl := StyleBoxFlat.new()
	sl.bg_color = Color(0, 0, 0, 0.5)
	sl.set_corner_radius_all(3)
	sl.content_margin_top = 3
	sl.content_margin_bottom = 3
	var slf := sl.duplicate()
	slf.bg_color = CYAN
	t.set_stylebox("slider", "HSlider", sl)
	t.set_stylebox("grabber_area", "HSlider", slf)
	t.set_stylebox("grabber_area_highlight", "HSlider", slf)
	_theme = t
	return t

# ------------------------------------------------------------------ piezas reutilizables
static func label(text: String, size: int = 18, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func title(text: String, size: int = 22, color: Color = CYAN) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", bold())
	return l

static func wrap(text: String, size: int, color: Color, width: float) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l

static func tex_rect(t: Texture2D, size: float, color: Color = Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.modulate = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r

## Icono de un objeto del inventario; si no hay imagen, un círculo de su color.
static func item_icon(id: String, size: float = 32.0) -> Control:
	var t := icon("item_" + id)
	if t:
		return tex_rect(t, size)
	return swatch(Data.item_color(id), int(size * 0.6))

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

## Nombre de una tecla de las lecciones: las del ratón se traducen.
static func key_text(k: String) -> String:
	var mouse := {"Wheel": "key_wheel", "Lmb": "key_lmb", "Rmb": "key_rmb"}
	return TranslationServer.translate(mouse[k]) if mouse.has(k) else k

## Tecla dibujada como tecla física (para tutoriales y avisos).
static func keycap(key: String, size: int = 15) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", skin("keycap", 8, Vector4(7, 1, 7, 2)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := label(key, size, Color("0b1c22"))
	l.add_theme_font_override("font", bold())
	l.add_theme_constant_override("outline_size", 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.custom_minimum_size = Vector2(size + 12, 0)
	return p

## Fila «[tecla] texto».
static func key_hint(key: String, text: String, size: int = 16, color: Color = TEXT) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in key.split("+"):
		h.add_child(keycap(k, size - 2))
	h.add_child(label(text, size, color))
	return h

## Etiqueta de coste: icono + cantidad (roja si falta).
static func cost_chip(id: String, need: int, size: int = 15) -> Control:
	var have := Game.count(id)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.tooltip_text = TranslationServer.translate("item_" + id)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(item_icon(id, size + 10))
	h.add_child(label("%d/%d" % [mini(have, need), need], size, GREEN if have >= need else RED))
	return h

static func cost_row(cost: Dictionary, size: int = 15) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 10)
	f.mouse_filter = Control.MOUSE_FILTER_PASS
	for k in cost:
		f.add_child(cost_chip(k, int(cost[k]), size))
	return f

static func cost_text(cost: Dictionary) -> String:
	var parts := []
	for k in cost:
		var have := Game.count(k)
		var mark := "" if have >= int(cost[k]) else " !"
		parts.append("%s %d/%d%s" % [TranslationServer.translate("item_" + k), mini(have, int(cost[k])), int(cost[k]), mark])
	return ", ".join(parts)

## Barra de progreso de un color.
static func bar(color: Color, h: float = 8.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	var f := StyleBoxFlat.new()
	f.bg_color = color
	f.set_corner_radius_all(int(h / 2))
	b.add_theme_stylebox_override("fill", f)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

## Borde que late por dentro de un control: «esto es lo que pide la guía».
static func glow(c: Control, color: Color = GOLD, out: float = 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(9)
	c.draw.connect(func():
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 230.0)
		for i in 3:
			sb.border_color = Color(color, (0.95 - i * 0.32) * (0.45 + 0.55 * beat))
			sb.set_border_width_all(3 - i)
			c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size).grow(out - 1.0 - i * 3.0)))
	var pulse := func(): c.create_tween().set_loops().tween_callback(c.queue_redraw).set_delay(0.04)
	if c.is_node_ready():
		pulse.call()
	else:
		c.ready.connect(pulse, CONNECT_ONE_SHOT)

## Botón con glifo y texto.
static func icon_button(glyph_name: String, text: String, cb: Callable, variation: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.icon = glyph(glyph_name)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 22)
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	return b
