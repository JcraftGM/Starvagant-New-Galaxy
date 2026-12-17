class_name WindowBase
extends PanelContainer
## Ventana modal centrada con título y botón de cerrar.

var hud: Node
var title_label: Label
var body: VBoxContainer
var pause_game := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(720, 420)
	var v := VBoxContainer.new()
	add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	title_label = UiTheme.label("", 24, UiTheme.CYAN)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(title_label)
	var close := Button.new()
	close.text = "  X  "
	close.pressed.connect(func(): hud.close_window())
	h.add_child(close)
	var sep := HSeparator.new()
	v.add_child(sep)
	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if pause_game:
		get_tree().paused = true
	build()

func build() -> void:
	pass

func clear_body() -> void:
	for c in body.get_children():
		c.queue_free()

func scroll(min_h: float = 360.0) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, min_h)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v

func button(text: String, cb: Callable, disabled: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.pressed.connect(cb)
	return b
