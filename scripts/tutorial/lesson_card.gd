extends PanelContainer
## Tarjeta de una lección: icono, título, una idea y, si toca, lo que hay que hacer con sus
## teclas. No bloquea nada: se va sola tras el tiempo de leerla o en cuanto se hace.

signal closed(by_player: bool)

const Lessons := preload("res://scripts/tutorial/lessons.gd")
const WIDTH := 330.0

var hud: Node
var _lesson := {}
var _life := 0.0
var _busy := false              # animación de salida o de «hecho»
var _icon_box: Control
var _topic: Label
var _title: Label
var _text: Label
var _do_row: HBoxContainer
var _do_mark: TextureRect
var _guide: Button              # «Guíame», si se puede practicar y no se está haciendo ya
var _tween: Tween

func _init() -> void:
	theme_type_variation = "TutorialPanel"
	custom_minimum_size = Vector2(WIDTH + 40.0, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

func _ready() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	_icon_box = Control.new()
	_icon_box.custom_minimum_size = Vector2(48, 48)
	_icon_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(_icon_box)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(tv)
	_topic = UiTheme.title("", 12, UiTheme.PINK)
	tv.add_child(_topic)
	_title = UiTheme.title("", 20, UiTheme.TEXT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(230, 0)
	tv.add_child(_title)
	var x := UiTheme.icon_button("close", "", func(): _leave(true), "FlatButton")
	x.add_theme_constant_override("icon_max_width", 14)
	x.focus_mode = Control.FOCUS_NONE
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	x.tooltip_text = tr("ui_close")
	h.add_child(x)
	_text = UiTheme.wrap("", 16, Color("d0e4e0"), WIDTH)
	v.add_child(_text)
	_do_row = HBoxContainer.new()
	_do_row.add_theme_constant_override("separation", 8)
	v.add_child(_do_row)
	_guide = UiTheme.icon_button("arrow", tr("gd_guide_me"), func():
		var l := _lesson
		_leave(true)
		hud.tutorial.guide_lesson(l))
	_guide.focus_mode = Control.FOCUS_NONE
	_guide.size_flags_horizontal = Control.SIZE_SHRINK_END
	_guide.add_theme_font_size_override("font_size", 15)
	v.add_child(_guide)

## Un texto con saltos de línea tarda un fotograma en saber lo que ocupa: si la tarjeta salió
## más alta de la cuenta, se encoge y se vuelve a centrar.
func _fit() -> void:
	if size.y > get_combined_minimum_size().y + 1.0:
		var x := position.x
		size = Vector2.ZERO
		hud.place(self, Control.PRESET_CENTER_LEFT, 16)
		position.x = x
	_dock()

## A media altura o, si la ficha de estado ha crecido hasta ahí (la noche, la tripulación, las
## rutas…), justo debajo. En un lugar cerrado, siempre debajo: lo de en medio es el puzle.
func _dock() -> void:
	var y: float = hud.part_rect("status").end.y + 12.0
	if not _lesson.get("inside", false):
		y = maxf((hud.root.size.y - size.y) * 0.5, y)
	if absf(position.y - y) > 0.5:
		position.y = y

func show_lesson(l: Dictionary) -> void:
	_lesson = l
	_busy = false
	for c in _icon_box.get_children():
		c.queue_free()
	var ic := lesson_icon(l, 48)
	_icon_box.add_child(ic)
	_topic.text = tr("help_tab_" + l.topic).to_upper()
	_title.text = Lessons.text(l.id, "title")
	_title.add_theme_color_override("font_color", UiTheme.TEXT)
	_text.text = Lessons.text(l.id, "text")
	for c in _do_row.get_children():
		c.queue_free()
	# Si se está practicando, qué hacer ya lo dice la guía: la tarjeta cuenta solo la idea.
	var act: String = Lessons.text(l.id, "do") if not hud.tutorial.practices.covers(l.id) else ""
	var has_do := act != ""
	_guide.visible = hud.tutorial.can_guide(l)
	_do_row.visible = has_do
	if has_do:
		_do_mark = UiTheme.tex_rect(UiTheme.glyph("checkbox_off"), 18, UiTheme.PINK)
		_do_row.add_child(_do_mark)
		for k in String(l.get("keys", "")).split("+", false):
			_do_row.add_child(UiTheme.keycap(UiTheme.key_text(k), 15))
		var dl := UiTheme.title(act, 16, UiTheme.TEXT)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_do_row.add_child(dl)
	_life = read_time(_text.text) * (1.0 if not has_do else 2.4)
	visible = true
	size = Vector2.ZERO
	Sfx.play("ui_open", -10.0)
	if _tween:
		_tween.kill()
	modulate.a = 0.0
	hud.place(self, Control.PRESET_CENTER_LEFT, 16)
	_dock()
	var x0 := position.x
	position.x = x0 - 60.0
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 1.0, 0.25)
	_tween.tween_property(self, "position:x", x0, 0.35)

## Segundos para leer un texto con calma (en chino, japonés y coreano cuentan los caracteres).
static func read_time(text: String) -> float:
	var words := text.split(" ", false).size()
	return 6.0 + maxf(words * 0.42, text.length() * (0.09 if TranslationServer.get_locale().substr(0, 2) in ["zh", "ja", "ko"] else 0.0))

static func lesson_icon(l: Dictionary, size: float) -> Control:
	var ic: String = l.get("icon", "glyph:star")
	if ic.begins_with("glyph:"):
		return UiTheme.tex_rect(UiTheme.glyph(ic.substr(6)), size, UiTheme.CYAN)
	return UiTheme.tex_rect(UiTheme.icon(ic), size)

func _process(delta: float) -> void:
	if not visible:
		return
	_fit()
	if _busy:
		return
	# Con una ventana abierta o un diálogo en marcha el tiempo de lectura no corre.
	var hidden: bool = hud.window != null
	modulate.a = move_toward(modulate.a, 0.0 if hidden else 1.0, delta * 5.0)
	if _guide.visible and hud.tutorial.practices.covers(_lesson.id):      # ha empezado su práctica: ya guía ella
		_guide.visible = false
		_do_row.visible = false
	if hidden or hud.dialog.visible:
		return
	_life -= delta
	if _life <= 0.0:
		_leave(false)

## Lo ha hecho: marca verde y fuera.
func complete() -> void:
	if not visible or _busy:
		return
	_busy = true
	Sfx.play("done", -8.0)
	_title.add_theme_color_override("font_color", UiTheme.GREEN)
	if _do_row.visible and is_instance_valid(_do_mark):
		_do_mark.texture = UiTheme.glyph("checkbox_on")
		_do_mark.modulate = UiTheme.GREEN
	modulate.a = 1.0
	_out(1.1, false)

func leave() -> void:
	_leave(false)

func _leave(by_player: bool) -> void:
	if _busy:
		return
	_busy = true
	_out(0.0, by_player)

func _out(wait: float, by_player: bool) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(maxf(wait, 0.01))
	_tween.tween_property(self, "modulate:a", 0.0, 0.25)
	_tween.tween_callback(func():
		visible = false
		_busy = false
		closed.emit(by_player))

## Fuera sin animación (al reiniciar las lecciones).
func dismiss() -> void:
	if _tween:
		_tween.kill()
	_busy = false
	if visible:
		visible = false
		closed.emit(true)

## Parte de la interfaz que hay que iluminar mientras se lee.
func spot() -> String:
	return _lesson.get("spot", "") if visible and modulate.a > 0.5 else ""
