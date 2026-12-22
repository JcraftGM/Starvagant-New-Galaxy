extends Node3D
## Cartel de la grieta: vive en un punto del mundo y se dibuja en la pantalla, con la letra y los
## paneles del resto del juego, para que se lea igual delante de un puente o de la nebulosa.

var title := ""
var text := ""
var color := Color.WHITE
var charge := false                    # la primera línea lleva delante el icono de la batería
var reach := 24.0                      # más lejos de RIKO, no se ve
var _box: PanelContainer
var _a := 0.0

static func make(t: String, sub: String, c: Color, r: float = 24.0, battery: bool = false) -> Node3D:
	var s := new()
	s.title = t
	s.text = sub
	s.color = c
	s.reach = r
	s.charge = battery
	return s

func _ready() -> void:
	_box = PanelContainer.new()
	var sb := UiTheme.panel_style(Color(0.03, 0.04, 0.09, 0.82), Color(color, 0.55), 8)
	sb.content_margin_top = 4
	sb.content_margin_bottom = 5
	_box.add_theme_stylebox_override("panel", sb)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.modulate.a = 0.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	_box.add_child(v)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 5)
	v.add_child(h)
	if charge:
		h.add_child(UiTheme.tex_rect(UiTheme.glyph("battery"), 20, color))
	h.add_child(UiTheme.title(title, 20 if text == "" else 17, color.lerp(Color.WHITE, 0.25)))
	if text != "":
		var l := UiTheme.label(text, 15, UiTheme.TEXT)
		if l.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x > 290.0:
			l = UiTheme.wrap(text, 15, UiTheme.TEXT, 270.0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var root: Control = Game.world.hud.root
	root.add_child(_box)
	root.move_child(_box, 0)           # detrás de los paneles de siempre

func _exit_tree() -> void:
	if is_instance_valid(_box):
		_box.queue_free()

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or Game.world == null:
		return
	var d := global_position.distance_to(Game.world.player.global_position)
	var on := is_visible_in_tree() and d < reach and not cam.is_position_behind(global_position)
	_a = move_toward(_a, 1.0 if on else 0.0, delta * 4.0)
	_box.visible = _a > 0.0
	if not _box.visible:
		return
	_box.modulate.a = _a
	var p := cam.unproject_position(global_position) - _box.size * Vector2(0.5, 1.0)
	if p.y < 8.0 and p.y > -160.0:     # lo que señala se ve, pero el cartel se saldría por arriba
		p.y = 8.0
	_box.position = p.round()
