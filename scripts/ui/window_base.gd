class_name WindowBase
extends PanelContainer
## Ventana modal centrada: cabecera con icono, título y subtítulo, botón de cerrar y
## cuerpo. Las ventanas concretas rellenan `body` en build().

var hud: Node
var title_label: Label
var subtitle_label: Label
var header_icon: TextureRect
var header_extra: HBoxContainer
var body: VBoxContainer
var pause_game := false
var glyph_name := ""
var icon_tex: Texture2D = null
var live := false              # enseña costes: se pone al día cuando cambia el inventario
var _late: Timer
var _asked := []               # lo que pedía la guía la última vez que se dibujó

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(760, 460)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	header_icon = UiTheme.tex_rect(null, 34, UiTheme.CYAN)
	h.add_child(header_icon)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	title_label = UiTheme.title("", 26)
	tv.add_child(title_label)
	subtitle_label = UiTheme.label("", 14, UiTheme.DIM)
	subtitle_label.visible = false
	tv.add_child(subtitle_label)
	header_extra = HBoxContainer.new()
	h.add_child(header_extra)
	var close := Button.new()
	close.icon = UiTheme.glyph("close")
	close.theme_type_variation = "FlatButton"
	close.custom_minimum_size = Vector2(40, 40)
	close.expand_icon = true
	close.tooltip_text = tr("ui_close") + "  (Esc)"
	close.pressed.connect(func(): hud.close_window())
	h.add_child(close)
	var sep := HSeparator.new()
	v.add_child(sep)
	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	v.add_child(body)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if pause_game:
		get_tree().paused = true
	build()
	if live:
		_late = Timer.new()
		_late.one_shot = true
		_late.timeout.connect(_on_late)
		add_child(_late)
		_asked = hud.tutorial.asks()
		Events.inventory_changed.connect(_on_inventory)
	if icon_tex != null:
		header_icon.texture = icon_tex
		header_icon.modulate = Color.WHITE
		header_icon.custom_minimum_size = Vector2(56, 56)
	elif glyph_name != "":
		header_icon.texture = UiTheme.glyph(glyph_name)
	else:
		header_icon.visible = false
	# Aparición suave
	modulate.a = 0.0
	scale = Vector2(0.97, 0.97)
	await get_tree().process_frame
	_make_room()
	pivot_offset = size * 0.5
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.14)
	tw.tween_property(self, "scale", Vector2.ONE, 0.16)

func build() -> void:
	pass

## Vuelve a dibujar lo que depende del inventario o de la guía (solo si `live`).
func refresh() -> void:
	pass

func _process(_delta: float) -> void:
	if live and _asked != hud.tutorial.asks():
		_asked = hud.tutorial.asks()
		_on_inventory()

## Con la guía a la vista, la ventana se aparta lo justo para no taparla.
func _make_room() -> void:
	if pause_game or not hud.tutorial.guide_visible():
		return
	var over: float = position.x + size.x + 12.0 - hud.part_rect("objective").position.x
	if over > 0.0:
		var dx := minf(over, position.x - 12.0)
		offset_left -= dx
		offset_right -= dx

func _on_inventory() -> void:
	if _late.is_stopped():
		_late.start(0.2)

func _on_late() -> void:
	# Con el ratón pulsado se espera: rehacer un botón a mitad de clic se lo come.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_late.start(0.05)
	else:
		refresh()

func set_subtitle(t: String) -> void:
	subtitle_label.text = t
	subtitle_label.visible = t != ""

func clear_body() -> void:
	for c in body.get_children():
		c.queue_free()

func scroll(min_h: float = 360.0, parent: Control = null) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, min_h)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	(parent if parent else body).add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	sc.add_child(v)
	return v

func button(text: String, cb: Callable, disabled: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.pressed.connect(cb)
	return b

## Fila de pestañas; llama a cb(índice) al cambiar. Devuelve la fila.
func tabs(names: Array, cb: Callable, selected: int = 0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "TabButton"
		b.button_pressed = i == selected
		b.pressed.connect(func(): cb.call(i))
		h.add_child(b)
	return h

## Etiqueta de sección con línea.
func section(text: String, parent: Control) -> void:
	var h := HBoxContainer.new()
	var l := UiTheme.title(text.to_upper(), 14, UiTheme.CYAN)
	h.add_child(l)
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(line)
	parent.add_child(h)

## Le pone a un botón el nombre por el que lo pide la guía (`focus.button`) y lo resalta si le toca.
## Un nombre acabado en «:» pide a todos los que empiecen así, para que elija el jugador.
func _mark(c: Control, id: String) -> void:
	c.set_meta("guide", id)
	var want: String = hud.tutorial.focus("button")
	if want == id or (want.ends_with(":") and id.begins_with(want)):
		UiTheme.glow(c)
