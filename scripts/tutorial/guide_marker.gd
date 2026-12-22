extends Control
## Lo que la guía dibuja sobre la pantalla: el marcador dorado del siguiente paso (con flecha
## en el borde si queda fuera de cuadro), un aro en el suelo alrededor del objetivo y el foco
## que ilumina la parte de la interfaz de la que habla una lección.

const EDGE := Rect2(70, 90, 140, 250)      # margen libre: izquierda, arriba, y total en x e y
const HEAD := 2.6                          # altura del marcador sobre lo que señala

var hud: Node
var _step := {}
var _spot := ""
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _over: Control                         # el foco va por encima de los paneles

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.no_depth_test = true
	_ring_mat.albedo_color = Color(UiTheme.GOLD, 0.8)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.93
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.mesh = tm
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	Game.world.add_child(_ring)
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.z_index = 1
	_over.draw.connect(func():
		if _spot != "" and hud.window == null:
			_draw_spot(hud.part_rect(_spot)))
	add_child(_over)

func show_step(step: Dictionary) -> void:
	_step = step

func show_spot(part: String) -> void:
	_spot = part

func _process(_delta: float) -> void:
	if Game.world == null:        # de viaje entre planetas
		return
	# Las piezas de la nave ya traen su propio aro.
	var on: bool = _step.get("pos") != null and hud.window == null and _step.get("ring", true)
	_ring.visible = on
	if on:
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0)
		var r: float = _step.get("size", 1.0) + 0.55 + 0.18 * beat
		_ring.global_position = _step.pos + Vector3.UP * 0.25
		_ring.scale = Vector3(r, 1.0, r)
		_ring_mat.albedo_color.a = 0.45 + 0.4 * beat
	queue_redraw()
	_over.queue_redraw()

func _draw() -> void:
	if _step.get("pos") != null and hud.window == null and Game.world != null:
		_draw_marker(_step.pos)

# ------------------------------------------------------------------ marcador
func _draw_marker(target: Vector3) -> void:
	var w: Node = Game.world
	var cam: Camera3D = w.camera_rig.camera
	var from: Vector3 = w.player.global_position
	var dist := Vector2(target.x - from.x, target.z - from.z).length()
	var text := "%d m" % int(round(dist)) if dist > 5.0 else ""
	# Encima de lo que se señala; si por ahí arriba no se ve, a la altura de los ojos o al pie.
	var seen := Rect2(Vector2.ZERO, size).grow_individual(-24, -64, -24, -8)
	var behind := false
	var p := Vector2.ZERO
	for h: float in [maxf(_step.get("tall", 0.0) + 0.8, HEAD), HEAD, 0.4]:
		var head := target + Vector3.UP * h
		behind = cam.is_position_behind(head)
		p = cam.unproject_position(head)
		if not behind and seen.has_point(p) and not _covered(p):
			var tip := p + Vector2(0, absf(sin(Time.get_ticks_msec() / 333.0)) * -9.0)
			_chevron(tip, PI * 0.5, 1.0)
			_text(tip + Vector2(0, -34), text)
			return
	# Está en cuadro, pero debajo de un panel: flecha al lado del panel, apuntando hacia allí.
	if not behind and Rect2(Vector2.ZERO, size).has_point(p):
		var side := dodge(p)
		if side.distance_to(p) > 1.0:
			_arrow(side, (p - side).normalized(), text)
			return
	# Fuera de cuadro: flecha en el borde, apuntando hacia allí.
	var free := Rect2(EDGE.position, size - EDGE.size)
	var c := size * 0.5
	var dir := (p - c) * (-1.0 if behind else 1.0)
	if dir.length() < 1.0:
		dir = Vector2.UP
	dir = dir.normalized()
	var half := free.size * 0.5
	var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	_arrow(dodge(free.get_center() + dir * k), dir, text)

## Flecha que late hacia `dir`, con la distancia detrás.
func _arrow(at: Vector2, dir: Vector2, text: String) -> void:
	_chevron(at + dir * (4.0 + 5.0 * sin(Time.get_ticks_msec() / 166.0)), dir.angle(), 1.25)
	# Cuanto más ancho es el texto en esa dirección, más se separa: así nunca pisa la flecha.
	var wd := UiTheme.bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_text(at - dir * (32.0 + absf(dir.x) * wd * 0.5 + absf(dir.y) * 8.0) + Vector2(0, 6), text)

func _panels() -> Array:
	var out := [hud.part_rect("objective").grow_individual(48, 14, 14, 44), hud.part_rect("radar").grow(10), hud.part_rect("clock").grow_individual(20, 60, 40, 90), hud.part_rect("bar").grow(6), hud.part_rect("resources").grow(10)]
	for c in [hud.tutorial.lessons.card, hud.tutorial.summary, hud.dialog, hud.prompt, hud._also]:
		if is_instance_valid(c) and c.is_visible_in_tree():
			out.append(c.get_global_rect().grow(26))
	return out

func _covered(p: Vector2) -> bool:
	return _panels().any(func(r): return r.has_area() and r.has_point(p))

## Si un punto cae sobre un panel, lo desliza hasta su borde más cercano hacia el centro.
func dodge(p: Vector2) -> Vector2:
	for r in _panels():
		if not r.has_area() or not r.has_point(p):
			continue
		var left: float = p.x - r.position.x if r.get_center().x > size.x * 0.5 else r.end.x - p.x
		var down: float = r.end.y - p.y if r.get_center().y < size.y * 0.5 else p.y - r.position.y
		if left < down:
			p.x += -left if r.get_center().x > size.x * 0.5 else left
		else:
			p.y += down if r.get_center().y < size.y * 0.5 else -down
	return p

func _chevron(tip: Vector2, angle: float, k: float) -> void:
	var pts := PackedVector2Array()
	for v in [Vector2(0, 0), Vector2(-20, -13), Vector2(-13, 0), Vector2(-20, 13)]:
		pts.append(tip + (v * k).rotated(angle))
	var closed := pts + PackedVector2Array([pts[0]])
	draw_polyline(closed, Color(0, 0, 0, 0.65), 6.0, true)
	draw_colored_polygon(pts, UiTheme.GOLD)
	draw_polyline(closed, Color(1, 1, 1, 0.55), 1.2, true)

func _text(at: Vector2, text: String) -> void:
	if text == "":
		return
	var f := UiTheme.bold()
	var wd := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var p := at - Vector2(wd * 0.5, 0)
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, Color(0, 0, 0, 0.75))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.GOLD)

# ------------------------------------------------------------------ foco de la interfaz
func _draw_spot(r: Rect2) -> void:
	if not r.has_area():
		return
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 240.0)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(9)
	sb.anti_aliasing = true
	for i in 3:
		sb.border_color = Color(UiTheme.PINK, (0.95 - i * 0.32) * (0.55 + 0.45 * beat))
		sb.set_border_width_all(3 - i)
		_over.draw_style_box(sb, r.grow(5.0 + i * (3.0 + 2.0 * beat)))
