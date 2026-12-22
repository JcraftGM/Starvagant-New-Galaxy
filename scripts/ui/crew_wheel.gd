extends Control
## Rueda de órdenes de la tripulación: sale con el botón derecho mantenido, se elige moviendo el
## ratón hacia una de las cuatro y se da al soltar. Soltar en el centro no manda nada.

const R := 104.0
const DEAD := 34.0
const SPOTS := {"follow": Vector2.UP, "work": Vector2.RIGHT, "home": Vector2.DOWN, "wait": Vector2.LEFT}

var crew: GameSystem
var open := false
var team: Array = []
var where: Variant = null      # punto del suelo que había debajo
var picked := ""
var _at := Vector2.ZERO
var _k := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func show_at(at: Vector2, who: Array, ground: Variant) -> void:
	var vp := get_viewport_rect().size
	_at = Vector2(clampf(at.x, R + 80, vp.x - R - 80), clampf(at.y, R + 50, vp.y - R - 60))
	team = who
	where = ground
	picked = ""
	open = true
	visible = true
	_k = 0.0
	if _at != at and DisplayServer.get_name() != "headless":
		get_viewport().warp_mouse(_at)
	Sfx.play("ui_open", -12.0, 1.3)
	Events.tutorial_event.emit("crew_wheel")

func close() -> void:
	open = false
	visible = false

## Soltar el botón: la orden señalada, para todos los del centro.
func choose() -> void:
	var what := picked
	close()
	if what != "":
		give(what)

func give(what: String) -> void:
	var many := team.size() > 1
	for i in team.size():
		var at := Vector3.INF
		if what in ["work", "wait"] and where != null:
			at = where + (Vector3(1.4 * (1 if i == 0 else -1), 0, 0) if many else Vector3.ZERO)
		crew.order(team[i], what, at)
	if what in ["work", "wait"] and where != null:
		crew._mark(where, team[0])

func can(what: String) -> bool:
	return what == "follow" or team.any(func(r): return Game.duty(r) == "follow")

func _process(delta: float) -> void:
	if not open:
		return
	_k = minf(1.0, _k + delta * 7.0)
	var d := get_viewport().get_mouse_position() - _at
	var now := ""
	if d.length() > DEAD:
		var best := 0.0
		for o in SPOTS:
			if can(o) and d.normalized().dot(SPOTS[o]) > best:
				best = d.normalized().dot(SPOTS[o])
				now = o
	if now != picked:
		picked = now
		if now != "":
			Sfx.play("click", -16.0, 1.2)
	queue_redraw()

func _draw() -> void:
	var r := R * ease(_k, 0.4)
	var font := UiTheme.bold()
	draw_circle(_at, r, Color(0.02, 0.07, 0.09, 0.82 * _k))
	draw_arc(_at, r, 0, TAU, 64, Color(UiTheme.CYAN, 0.55 * _k), 2.0, true)
	for k in 4:
		var a := PI * 0.25 + k * PI * 0.5
		draw_line(_at + Vector2.from_angle(a) * DEAD, _at + Vector2.from_angle(a) * r, Color(UiTheme.CYAN, 0.25 * _k), 1.5, true)
	for o in SPOTS:
		var dir: Vector2 = SPOTS[o]
		var on: bool = o == picked
		var ok := can(o)
		if on:
			var a0 := dir.angle() - PI * 0.25
			var pts := PackedVector2Array()
			for i in 13:
				pts.append(_at + Vector2.from_angle(a0 + i * PI * 0.5 / 12.0) * (r - 2.0))
			for i in range(12, -1, -1):
				pts.append(_at + Vector2.from_angle(a0 + i * PI * 0.5 / 12.0) * DEAD)
			draw_colored_polygon(pts, Color(UiTheme.CYAN, 0.28))
		var c := Color(UiTheme.TEXT if ok else UiTheme.DIM, _k * (1.0 if ok else 0.4))
		var mid := _at + dir * (r * 0.66)
		symbol(self, o, mid, UiTheme.GOLD if on else c, 1.25 if on else 1.0)
		var t := tr("crew_o_" + o)
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var p := _at + dir * (r + 16.0)
		match o:
			"follow": p += Vector2(-w * 0.5, 2)
			"home": p += Vector2(-w * 0.5, 12)
			"work": p += Vector2(0, 6)
			"wait": p += Vector2(-w, 6)
		draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Color(0, 0.03, 0.05, 0.9 * _k))
		draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiTheme.GOLD if on else c)
	draw_circle(_at, DEAD - 2.0, Color(0.05, 0.13, 0.16, 0.95 * _k))
	for i in team.size():
		var tex := UiTheme.icon("robot_" + team[i])
		var s := 44.0 if team.size() == 1 else 32.0
		var off := Vector2.ZERO if team.size() == 1 else Vector2(-15 + 30 * i, 0)
		if tex != null:
			draw_texture_rect(tex, Rect2(_at + off - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, _k))

## Dibujo de cada orden: huella que sigue, herramienta, pausa y casa.
static func symbol(c: CanvasItem, what: String, at: Vector2, col: Color, k: float = 1.0) -> void:
	match what:
		"follow", "go", "fetch", "spot":
			for i in 2:
				var p := at + Vector2(0, 5 - i * 9) * k
				c.draw_polyline(PackedVector2Array([p + Vector2(-9, 4) * k, p + Vector2(0, -5) * k, p + Vector2(9, 4) * k]), col, 3.0 * k, true)
		"work":
			c.draw_line(at + Vector2(-8, 9) * k, at + Vector2(4, -4) * k, col, 3.5 * k, true)
			c.draw_arc(at + Vector2(0, 2) * k, 13.0 * k, -PI * 0.62, 0.12 * PI - 0.35, 12, col, 3.5 * k, true)
		"wait":
			c.draw_rect(Rect2(at + Vector2(-8, -9) * k, Vector2(5.5, 18) * k), col)
			c.draw_rect(Rect2(at + Vector2(2.5, -9) * k, Vector2(5.5, 18) * k), col)
		"home":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-11, 0) * k, at + Vector2(0, -11) * k, at + Vector2(11, 0) * k]), col)
			c.draw_rect(Rect2(at + Vector2(-7, 0) * k, Vector2(14, 9) * k), col)
