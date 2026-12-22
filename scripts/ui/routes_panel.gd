extends WindowBase
## Rutas entre mundos (N): el mapa del sistema con las zonas y las naves en vuelo, y a la derecha
## lo que se elige: nave, piloto, zona y horas. Las cuentas son de scripts/systems/routes.gd.

const MAP := Vector2(640, 420)
const SUNS := Vector2(56, 212)
## Planeta -> [radio de su órbita, ángulo, tamaño, color]
const WORLDS := {
	"fronda": [128.0, -48.0, 15.0, Color("4fae6a")], "ceniza": [198.0, 34.0, 13.0, Color("c8562c")],
	"nacar": [318.0, -26.0, 16.0, Color("9fd8ea")], "umbra": [452.0, 14.0, 17.0, Color("8a4fd8")],
}
const ZONE_AT := {"belt": Vector2(318, 226), "storm": Vector2(452, 172), "unknown": Vector2(574, 78)}
const ZONE_COLOR := {"orbit": Color("8dff9a"), "belt": Color("ffd36a"), "storm": Color("ff8ad0"), "unknown": Color("b48cff")}

static var _last := {}         # lo último que eligió el jugador

var routes: GameSystem
var ship := ""
var pilot := ""
var zone := ""
var hours := 0
var _map: Control
var _side: VBoxContainer
var _foot: VBoxContainer
var _live := []                # [vuelo, barra, texto] de las filas de abajo

func build() -> void:
	live = true
	title_label.text = tr("ui_routes")
	glyph_name = "ship"
	set_subtitle(tr("route_sub"))
	custom_minimum_size = Vector2(1200, 690)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	body.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	row.add_child(left)
	_map = Control.new()
	_map.custom_minimum_size = MAP
	_map.clip_contents = true
	_map.draw.connect(_draw_map)
	left.add_child(_map)
	_foot = VBoxContainer.new()
	_foot.add_theme_constant_override("separation", 5)
	left.add_child(_foot)
	_side = VBoxContainer.new()
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.add_theme_constant_override("separation", 6)
	row.add_child(_side)
	_default()
	refresh()

## Se abre con lo último que se eligió, si todavía vale. Si no, con cualquier nave antes que el
## Errante: es la que hace falta para viajar.
func _default() -> void:
	var free: Array = routes.ready_ships()
	free = free.filter(func(s): return s != "errante") + free
	ship = _last.get("ship", "") if _last.get("ship", "") in free else (free[0] if free.size() > 0 else "")
	var crew: Array = routes.idle_pilots()
	pilot = _last.get("pilot", "") if _last.get("pilot", "") in crew else (crew[0] if crew.size() > 0 else "")
	zone = _last.get("zone", "orbit")
	if not routes.zone_open(routes.zone(zone)) or (ship != "" and routes.refuses(ship, routes.zone(zone)) != ""):
		zone = "orbit"
	hours = _last.get("hours", int(routes.cfg.hours[0]))

func refresh() -> void:
	for c in _map.get_children() + _side.get_children() + _foot.get_children():
		c.queue_free()
	for z in routes.cfg.zones:
		_zone_button(z)
	_ships()
	_pilots()
	_hours()
	_summary()
	_flights()
	_colonies()

func _pick(what: String, value: Variant) -> void:
	set(what, value)
	_last[what] = value
	Sfx.play("click", -8.0)
	refresh()

func _process(delta: float) -> void:
	super(delta)
	_map.queue_redraw()
	for e in _live:
		if is_instance_valid(e[1]):
			e[1].value = routes.progress(e[0])
			e[2].text = clock_text(e[0])
	if _live.size() != routes.flights().size():
		refresh()

func clock_text(f: Dictionary) -> String:
	return tr("eco_hours_left").format({"n": ceili(routes.hours_left(f))})

# ------------------------------------------------------------------ mapa del sistema
func _world_at(pid: String) -> Vector2:
	var w: Array = WORLDS[pid]
	return SUNS + Vector2.from_angle(deg_to_rad(w[1])) * w[0]

func _zone_at(z: String) -> Vector2:
	return ZONE_AT.get(z, _world_at(Game.planet_id) + Vector2(0, 44 if Game.planet_id != "umbra" else 42))

func _zone_button(z: Dictionary) -> void:
	var open: bool = routes.zone_open(z)
	var b := button(tr("zone_" + z.id), func(): _pick("zone", z.id), not open)
	b.theme_type_variation = "TabButton"
	b.toggle_mode = true
	b.button_pressed = z.id == zone
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", ZONE_COLOR[z.id])
	b.tooltip_text = tr("zone_%s_desc" % z.id)
	if not open:
		b.icon = UiTheme.glyph("lock")
		b.add_theme_constant_override("icon_max_width", 13)
		b.tooltip_text += "\n%s %s" % [tr("ui_locked_by"), tr(z.unlock) if not Game.has_flag(z.get("unlock", "")) else tr("up_ship_" + z.ship)]
	_map.add_child(b)
	var s := b.get_combined_minimum_size()
	var at := _zone_at(z.id) - s * 0.5
	b.position = Vector2(clampf(at.x, 4.0, MAP.x - s.x - 4.0), clampf(at.y, 4.0, MAP.y - s.y - 4.0))
	_mark(b, "route:zone:" + z.id)

func _draw_map() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	_map.draw_rect(Rect2(Vector2.ZERO, MAP), Color(0.015, 0.025, 0.06, 0.96))
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 150:
		var p := Vector2(r.randf() * MAP.x, r.randf() * MAP.y)
		_map.draw_circle(p, r.randf_range(0.5, 1.4), Color(0.8, 0.9, 1.0, r.randf_range(0.15, 0.6)))
	# Lo desconocido: una niebla que se come el borde
	for i in 16:
		var c: Color = ZONE_COLOR.unknown
		_map.draw_circle(Vector2(MAP.x + 20 - r.randf() * 90.0, r.randf() * 190.0), r.randf_range(30, 70), Color(c, 0.035 + 0.01 * sin(t * 0.7 + i)))
	# Frente de tormenta: remolinos rosas
	for i in 7:
		var o := ZONE_AT.storm as Vector2 + Vector2(r.randf_range(-70, 70), r.randf_range(-48, 48))
		var a := t * 0.5 + i * 1.3
		_map.draw_arc(o, r.randf_range(12, 30), a, a + 3.6, 20, Color(ZONE_COLOR.storm, 0.3), 2.0, true)
	# Órbitas y Cinturón
	for pid in WORLDS:
		_map.draw_arc(SUNS, WORLDS[pid][0], -PI / 2, PI / 2, 90, Color(0.5, 0.8, 0.9, 0.16), 1.0, true)
	for i in 120:
		var a := deg_to_rad(r.randf_range(-62.0, 62.0)) + t * 0.004
		_map.draw_circle(SUNS + Vector2.from_angle(a) * (262.0 + r.randf_range(-15, 15)), r.randf_range(0.8, 2.6), Color(0.78, 0.66, 0.5, r.randf_range(0.35, 0.9)))
	# ALFA y OMEGA
	for s in [[SUNS + Vector2(-8, -22), 22.0, Color("6fa8ff")], [SUNS + Vector2(8, 24), 15.0, Color("ff7ac8")]]:
		for k in 5:
			_map.draw_circle(s[0], s[1] * (1.0 + (5 - k) * 0.32), Color(s[2], 0.06))
		_map.draw_circle(s[0], s[1], s[2].lerp(Color.WHITE, 0.45), true, -1.0, true)
	var font := UiTheme.bold()
	for pid in WORLDS:
		var known: bool = Game.has_flag("planet_" + pid)
		var p := _world_at(pid)
		var w: Array = WORLDS[pid]
		var c: Color = w[3] if known else Color(0.3, 0.34, 0.4)
		_map.draw_circle(p, w[2], c, true, -1.0, true)
		_map.draw_circle(p + Vector2(-0.3, -0.3) * w[2], w[2] * 0.55, c.lightened(0.25), true, -1.0, true)
		if pid == Game.planet_id:
			_map.draw_arc(p, w[2] + 6.0, 0, TAU, 40, Color(UiTheme.CYAN, 0.9), 2.0, true)
		var name := tr("planet_" + pid) if known else "?"
		var wide := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		_map.draw_string(font, p + Vector2(-wide * 0.5, -w[2] - (24.0 if pid == Game.planet_id else 10.0)), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.TEXT if known else UiTheme.DIM)
	# El camino elegido y las naves en vuelo
	if ship != "" and zone != "":
		_path(zone, Color(ZONE_COLOR[zone], 0.75), t)
	for f in routes.flights():
		_path(f.zone, Color(1, 1, 1, 0.22), 0.0)
		var k: float = routes.progress(f)
		var at := _curve(f.zone, 1.0 - absf(2.0 * k - 1.0))
		_map.draw_circle(at, 15.0, Color(0, 0, 0, 0.55))
		_map.draw_arc(at, 15.0, -PI / 2, -PI / 2 + TAU * k, 30, UiTheme.CYAN, 2.5, true)
		_map.draw_texture_rect(UiTheme.icon("ship_" + f.ship), Rect2(at - Vector2(13, 13), Vector2(26, 26)), false)

func _curve(z: String, k: float) -> Vector2:
	var a := _world_at(Game.planet_id)
	var b := _zone_at(z) + Vector2(0, -36)      # por encima de su nombre, para que la nave se vea
	if z == "orbit":
		return a + Vector2.from_angle(-PI / 2 + k * TAU) * 30.0
	var mid := (a + b) * 0.5 + (b - a).orthogonal().normalized() * 34.0
	return a.lerp(mid, k).lerp(mid.lerp(b, k), k)

func _path(z: String, c: Color, t: float) -> void:
	for i in 26:
		var k := (i + fmod(t * 1.5, 1.0)) / 26.0
		_map.draw_circle(_curve(z, k), 1.8, c)

# ------------------------------------------------------------------ lo que se elige
func _choice(icon: Texture2D, on: bool, off: bool, size: Vector2, cb: Callable) -> Button:
	var b := button("", cb, off)
	b.toggle_mode = true
	b.button_pressed = on
	b.theme_type_variation = "TabButton"
	b.custom_minimum_size = size
	var pic := UiTheme.tex_rect(icon, size.y - 12.0)
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	if off:
		pic.modulate = Color(0.4, 0.45, 0.5, 0.7)
	b.add_child(pic)
	return b

func _ships() -> void:
	section(tr("route_ship"), _side)
	var row := HBoxContainer.new()
	_side.add_child(row)
	for s in routes.ships():
		var broken: bool = routes.is_broken(s)
		var away: bool = not routes.flight_with(s).is_empty()
		var b := _choice(UiTheme.icon("ship_" + s), s == ship, away or broken, Vector2(92, 66), func():
			if routes.refuses(s, routes.zone(zone)) != "":
				zone = "orbit"
			_pick("ship", s))
		b.tooltip_text = "%s\n%s" % [routes.ship_name(s), tr("ship_%s_job" % s)]
		_mark(b, "route:ship:" + s)
		if broken or away:
			var l := UiTheme.label(tr("route_is_broken" if broken else "route_is_away"), 11, UiTheme.RED if broken else UiTheme.CYAN)
			l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 3)
			l.grow_vertical = Control.GROW_DIRECTION_BEGIN
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_child(l)
		row.add_child(b)
	if ship != "":
		var v := HBoxContainer.new()
		_side.add_child(v)
		v.add_child(UiTheme.title(routes.ship_name(ship), 15, UiTheme.TEXT))
		v.add_child(UiTheme.wrap(tr("ship_%s_job" % ship), 13, UiTheme.DIM, 360))
	for s in routes.ships().filter(routes.is_broken):
		var h := HBoxContainer.new()
		_side.add_child(h)
		var l := UiTheme.label(tr("route_fix").format({"x": routes.ship_name(s)}), 13, UiTheme.RED)
		h.add_child(l)
		h.add_child(UiTheme.cost_row(routes.cfg.repair, 13))
		h.get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := button(tr("ui_repair"), func():
			if routes.repair(s):
				_default()
				refresh(), not Game.has_items(routes.cfg.repair))
		b.theme_type_variation = "PrimaryButton"
		_mark(b, "route:repair:" + s)
		h.add_child(b)

func _pilots() -> void:
	section(tr("route_pilot"), _side)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_side.add_child(row)
	var free: Array = routes.idle_pilots()
	for c in Game.companions:
		var b := _choice(UiTheme.icon("robot_" + c.id), c.id == pilot, not c.id in free, Vector2(56, 56), func(): _pick("pilot", c.id))
		b.tooltip_text = "%s\n%s" % [Data.robots[c.id].name, _traits(c.id)]
		_mark(b, "route:pilot:" + c.id)
		row.add_child(b)
	if pilot != "":
		var h := HBoxContainer.new()
		_side.add_child(h)
		h.add_child(UiTheme.title(Data.robots[pilot].name, 15, UiTheme.readable(Color(Data.robots[pilot].color))))
		h.add_child(UiTheme.wrap(_traits(pilot), 13, UiTheme.DIM, 380))
	elif free.is_empty():
		_side.add_child(UiTheme.wrap(tr("route_no_pilot"), 13, UiTheme.GOLD, 480))

## Carga y riesgo de un piloto, en números.
func _traits(rid: String) -> String:
	var p: Dictionary = routes.cfg.pilots[rid]
	return tr("route_traits").format({"l": _signed(p.load), "r": _signed(p.risk)}) + (" · " + tr("route_coins") if p.has("coins") else "")

func _signed(k: float) -> String:
	var n := roundi((k - 1.0) * 100.0)
	return "%s%d %%" % ["+" if n > 0 else ("−" if n < 0 else "±"), absi(n)]

func _hours() -> void:
	section(tr("route_hours"), _side)
	var names := []
	for h in routes.cfg.hours:
		names.append(tr("route_hours_n").format({"n": int(h), "m": roundi(Clock.to_seconds(h) / 60.0)}))
	var at: int = routes.cfg.hours.map(func(h): return int(h)).find(hours)
	var row := tabs(names, func(i): _pick("hours", int(routes.cfg.hours[i])), at)
	_side.add_child(row)
	for i in row.get_child_count():
		_mark(row.get_child(i), "route:hours:%d" % int(routes.cfg.hours[i]))

## Lo que cabe esperar de la ruta elegida, y el botón de mandarla.
func _summary() -> void:
	var p := PanelContainer.new()
	p.theme_type_variation = "SoftPanel"
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	p.add_child(v)
	var z: Dictionary = routes.zone(zone)
	v.add_child(UiTheme.title(tr("zone_" + zone), 17, ZONE_COLOR[zone]))
	v.add_child(UiTheme.wrap(tr("zone_%s_desc" % zone), 13, UiTheme.DIM, 470))
	var ready := ship != "" and pilot != ""
	if ready:
		var ok: float = routes.chance(ship, pilot, z, hours)
		var c := UiTheme.GREEN if ok > 0.8 else (UiTheme.GOLD if ok > 0.55 else UiTheme.RED)
		var h := HBoxContainer.new()
		v.add_child(h)
		h.add_child(UiTheme.label(tr("route_chance"), 14))
		var bar := UiTheme.bar(c, 10)
		bar.max_value = 1.0
		bar.value = ok
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bar)
		h.add_child(UiTheme.title("%d %%" % roundi(ok * 100.0), 20, c))
		var g := HBoxContainer.new()
		g.add_theme_constant_override("separation", 5)
		v.add_child(g)
		g.add_child(UiTheme.label(tr("route_load"), 14))
		g.add_child(UiTheme.item_icon("titanium_coin", 22))
		g.add_child(UiTheme.title("≈ %d" % roundi(routes.hold(ship, pilot, z, hours)), 17, UiTheme.GOLD))
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(6, 0)
		g.add_child(gap)
		for id in routes.finds(ship, z):
			var ic := UiTheme.item_icon(id, 28)
			ic.tooltip_text = tr("item_" + id)
			ic.mouse_filter = Control.MOUSE_FILTER_PASS
			g.add_child(ic)
	var note := ""
	var full: bool = routes.flights().size() >= int(routes.cfg.max)
	if full:
		note = tr("route_full").format({"n": int(routes.cfg.max)})
	elif ready and routes.refuses(ship, z) != "":
		note = routes.refuses(ship, z)
	elif ship == "errante":
		note = tr("route_errante_note")
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(push)
	var foot := HBoxContainer.new()
	v.add_child(foot)
	var l := UiTheme.wrap(note, 13, UiTheme.GOLD, 300)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(l)
	var go := UiTheme.icon_button("ship", tr("route_send"), func():
		if routes.send(ship, pilot, zone, hours):
			_default()
			refresh(), "PrimaryButton")
	go.disabled = not ready or not routes.can_send(ship, pilot, zone)
	go.custom_minimum_size = Vector2(150, 46)
	go.size_flags_vertical = Control.SIZE_SHRINK_END
	_mark(go, "route:send")
	foot.add_child(go)

# ------------------------------------------------------------------ en vuelo y colonias
func _flights() -> void:
	_live.clear()
	section("%s  %d/%d" % [tr("route_live"), routes.flights().size(), int(routes.cfg.max)], _foot)
	if routes.flights().is_empty():
		_foot.add_child(UiTheme.label(tr("route_none"), 13, UiTheme.DIM))
	for f in routes.flights():
		var h := HBoxContainer.new()
		_foot.add_child(h)
		h.add_child(UiTheme.tex_rect(UiTheme.icon("ship_" + f.ship), 30))
		h.add_child(UiTheme.tex_rect(UiTheme.icon("robot_" + f.pilot), 26))
		var l := UiTheme.label(tr("zone_" + f.zone), 14, ZONE_COLOR[f.zone])
		l.custom_minimum_size = Vector2(170, 0)
		h.add_child(l)
		var bar := UiTheme.bar(UiTheme.CYAN, 8)
		bar.max_value = 1.0
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bar)
		var t := UiTheme.label("", 13, UiTheme.DIM)
		h.add_child(t)
		_live.append([f, bar, t])

func _colonies() -> void:
	var list: Array = routes.left_colonies()
	if list.is_empty():
		return
	section(tr("route_waiting"), _foot)
	for pid in list:
		var h := HFlowContainer.new()
		h.add_theme_constant_override("h_separation", 9)
		h.custom_minimum_size = Vector2(MAP.x, 0)
		_foot.add_child(h)
		h.add_child(UiTheme.title(tr("planet_" + pid), 14, UiTheme.TEXT))
		var kept: Dictionary = routes.stock(pid)
		if kept.is_empty():
			h.add_child(UiTheme.label(tr("route_stock_none"), 13, UiTheme.DIM))
		for id in kept:
			var one := HBoxContainer.new()
			one.add_theme_constant_override("separation", 2)
			one.tooltip_text = tr("item_" + id)
			one.mouse_filter = Control.MOUSE_FILTER_PASS
			one.add_child(UiTheme.item_icon(id, 22))
			one.add_child(UiTheme.label(str(kept[id]), 13, UiTheme.GOLD if kept[id] >= routes.stock_cap(pid) else UiTheme.TEXT))
			h.add_child(one)
