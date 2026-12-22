extends Node3D
## Una sala de luz por dentro: columnas urianas que salen de la niebla, lámparas que guardan la
## luz que les des y lo que esa luz cambia. Es un «lugar cerrado» (world.interior): el suelo, los
## choques y las teclas E, Z y T son suyos. Las reglas están en logic.gd; los mapas, en
## data/systems/light_rooms.json; las puertas y los premios, en rooms.gd.
##
## Una casilla del mapa mide CELL metros. Las filas de arriba quedan arriba en la pantalla.

const Logic := preload("res://scripts/systems/light/logic.gd")
const Glow := preload("res://scripts/systems/light/glow.gd")
const Decor := preload("res://scripts/systems/light/decor.gd")
const Fx := preload("res://scripts/entities/fx.gd")
const ORIGIN := Vector3(2400, 60, -600)
const CELL := 2.0
const LOW := 0.72              # los muros se rebajan para que no tapen a RIKO
const BALL := 1.5              # altura de la esfera de una lámpara
const VOID := 0.15             # margen con el vacío, en casillas
const WALL := 0.18             # y con un muro
const FALL := 0.85             # segundos que dura una caída

var rooms: Node3D
var world: Node
var cfg: Dictionary
var def: Dictionary
var logic: RefCounted
var now := 0                   # cómo está la sala (ver logic.gd)
var opened := 0                # qué grupos se pisan
var solved := false            # el premio ya está cogido
var eye := Node3D.new()        # lo que mira la cámara
var eye_z := 0.0               # y cuánto se adelanta para que la barra de abajo no tape la sala
var radar_range := 30.0        # metros que caben en el radar
var moves := 0                 # cambios que ha hecho RIKO
var falls := 0
var mid := Vector2.ZERO        # centro del mapa, en casillas
var area := Rect2()            # y lo que ocupa
var look: Dictionary           # colores del planeta

var _lamps: Array[Dictionary] = []      # lo que se ve de cada lámpara: {root, ball, rings, threads}
var _parts: Array[Dictionary] = []      # lo que se ve de cada grupo
var _faces: Array[Node3D] = []          # los espejos
var _rays: Array[MeshInstance3D] = []
var _hand: Node3D
var _prize: Node3D
var _shaft: Node3D
var _mark: MeshInstance3D
var _veiled: MeshInstance3D             # el velo del arco, que se aparta si RIKO está al lado
var _safe := Vector3.ZERO               # último suelo firme que pisó RIKO
var _fall := 0.0
var _tick := 0.0
var _idle := 0.0
var _t := 0.0
var _kept := {}                         # luz del día, para devolverla al salir
var _hint := {}                         # {key, step}: lo siguiente que habría que hacer
var _task := -1
var _apart := 0.0                       # para mirar cada medio segundo si un robot se ha quedado atrás

# ------------------------------------------------------------------ montaje
func build(p_rooms: Node3D, p_def: Dictionary) -> void:
	rooms = p_rooms
	world = rooms.world
	cfg = rooms.cfg
	def = p_def
	look = Decor.LOOKS[Game.planet_id]
	logic = Logic.new(def, Logic.REACH + (float(cfg.ally_reach) if _company() else 0.0))
	now = logic.start()
	opened = logic.open(now)
	position = ORIGIN
	rotation_degrees.y = world.camera_rig.yaw_target
	area = _used()
	mid = area.get_center() - Vector2(0.5, 0.5)
	radar_range = maxf(area.size.x, area.size.y) * CELL * 0.72
	add_child(eye)
	_ground()
	for g in logic.groups.size():
		_parts.append(_part(g))
	for l in logic.lamps.size():
		_lamps.append(_lamp(l))
	for m in logic.mirrors.size():
		_faces.append(_mirror(m))
	if logic.prism >= 0:
		_put("lr_prism", spot(logic.prism))
	_clock()
	_goal()
	_exit()
	_mark = _flat_ring(1.02, 1.12, Color.WHITE)
	_mark.visible = false
	add_child(Decor.build(self))
	_safe = to_global(spot(logic.entry))
	_show(true)

## ¿Ha entrado algún robot con RIKO? Entonces su luz llega una casilla más lejos.
func _company() -> bool:
	return Game.companions.any(func(c): return c.get("duty", "") == "follow")

func _used() -> Rect2:
	var out := Rect2()
	for i in logic.map.size():
		if logic.map[i] != " ":
			var r := Rect2(logic.xy(i), Vector2.ONE)
			out = r if out.size == Vector2.ZERO else out.merge(r)
	return out

## Centro de una casilla, en metros de la sala.
func spot(i: int, y: float = 0.0) -> Vector3:
	return at(Vector2(logic.xy(i)), y)

func at(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3((p.x - mid.x) * CELL, y, (p.y - mid.y) * CELL)

## Un punto del mundo, en casillas.
func plane(p: Vector3) -> Vector2:
	var l := to_local(p)
	return Vector2(l.x, l.z) / CELL + mid

## Casilla en la que está un punto. En la raya entre dos cuenta la que se pisa: a RIKO, pegado a una
## lámpara, el centro le queda justo ahí.
func cell_of(p: Vector3) -> int:
	var q := plane(p)
	var i: int = logic.cell(Vector2i(q.round()))
	if not logic.walkable(i, opened):
		for d in Logic.SIDES:
			var n: int = logic.cell(Vector2i((q + Vector2(d) * 0.05).round()))
			if logic.walkable(n, opened):
				return n
	return i

func entrance() -> Vector3:
	return to_global(spot(logic.entry))

func _put(model: String, pos: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Models.mesh(model, look.stone)
	m.position = pos
	parent.add_child(m)
	return m

## ¿Hay aquí suelo de piedra que no se mueve?
func _paved(i: int) -> bool:
	if i < 0:
		return false
	var g: int = logic.group_at(i)
	return logic.map[i] in [".", "@", "*"] or (g >= 0 and logic.groups[g].kind in ["door", "barrier", "shade"])

func _touches(i: int) -> bool:
	return Logic.SIDES.any(func(d): return _paved(logic.cell(logic.xy(i) + d)))

## Las losas, los muros y los pilares sueltos, cada modelo en una sola tanda.
func _ground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(def.id)
	var lots := {}
	for i in logic.map.size():
		var c: String = logic.map[i]
		var model := ""
		if c == "#":
			model = "lr_wall"
		elif c == "@":
			model = "lr_tile_2"
		elif _paved(i):
			model = "lr_tile_%d" % (1 if rng.randf() < 0.34 else 0)
		elif c != " " and logic.group_at(i) < 0:      # una lámpara o un espejo
			model = "lr_tile_0" if _touches(i) else "lr_pier"
		if model != "":
			var b := Basis(Vector3.UP, rng.randi() % 4 * PI * 0.5)
			lots.get_or_add(model, []).append(Transform3D(b.scaled(Vector3(1, LOW, 1)) if c == "#" else b, spot(i)))
	lots.lr_tile_2.append(Transform3D(Basis(), at(Vector2(logic.xy(logic.entry)) + Vector2(0, 1))))      # la del arco
	for model: String in lots:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Models.mesh(model, look.stone)
		mm.instance_count = lots[model].size()
		for k in mm.instance_count:
			mm.set_instance_transform(k, lots[model][k])
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		add_child(n)

# ------------------------------------------------------------------ lo que la luz cambia
## Rectángulos sueltos que forma un grupo de casillas.
func _blocks(cells: Array) -> Array[Rect2i]:
	var left := cells.duplicate()
	var out: Array[Rect2i] = []
	while not left.is_empty():
		var todo := [left.pop_back()]
		var r := Rect2i(logic.xy(todo[0]), Vector2i.ONE)
		while not todo.is_empty():
			var p: Vector2i = logic.xy(todo.pop_back())
			r = r.merge(Rect2i(p, Vector2i.ONE))
			for d in Logic.SIDES:
				var n: int = logic.cell(p + d)
				if n in left:
					left.erase(n)
					todo.append(n)
		out.append(r)
	return out

## ¿Se cruza de lado a lado (true) o de arriba abajo?
func _across(r: Rect2i) -> bool:
	var side := func(cells: Array) -> int:
		return cells.filter(func(p): var i: int = logic.cell(p); return i >= 0 and not logic.map[i] in [" ", "#"]).size()
	var rows := range(r.size.y).map(func(k): return r.position.y + k)
	var cols := range(r.size.x).map(func(k): return r.position.x + k)
	var x := mini(side.call(rows.map(func(y): return Vector2i(r.position.x - 1, y))), side.call(rows.map(func(y): return Vector2i(r.end.x, y))))
	var y := mini(side.call(cols.map(func(c): return Vector2i(c, r.position.y - 1))), side.call(cols.map(func(c): return Vector2i(c, r.end.y))))
	return x > y or (x == y and r.size.x > r.size.y)

func _part(g: int) -> Dictionary:
	var q: Dictionary = logic.groups[g]
	var out := {"kind": q.kind, "on": 0.0, "want": 0.0, "nodes": [], "blocks": _blocks(q.cells), "color": need(q.kind)}
	for r: Rect2i in out.blocks:
		var c := at(Vector2(r.position) + Vector2(r.size - Vector2i.ONE) * 0.5)
		var across := _across(r)
		match q.kind:
			"bridge":
				out.nodes.append(_plate(r, c, out.color, _source(q, c)))
			"root":
				out.nodes.append(_plate(r, c, out.color, _source(q, c)))
				_roots(out, r, across, _source(q, c))
			"clock":
				var p := _plate(r, c, Color("e8dcff"), Vector2.ZERO)
				p.material_override.set_shader_parameter("hint", 0.8)
				out.nodes.append(p)
			"barrier", "shade":
				_curtains(out, r, across)
			"door":
				_leaves(out, r, across)
	if q.kind == "clock":
		for i: int in q.cells:
			var t := _put("lr_tile_1", spot(i, -7.0))
			t.set_meta("slab", true)
			out.nodes.append(t)
	return out

## Color de la luz que necesita cada cosa.
func need(kind: String) -> Color:
	var c: Dictionary = rooms.light.COLORS
	return {"bridge": c.blue, "root": c.pink, "door": c.mixed, "clock": Color("e8dcff")}.get(kind, c.night)

## De dónde le llega la luz a un bloque: su lámpara más cercana, en metros desde su centro.
func _source(q: Dictionary, c: Vector3) -> Vector2:
	var best := Vector2(0, 9999)
	for l: int in q.by:
		var p := spot(logic.lamps[l].at) - c
		if Vector2(p.x, p.z).length() < best.length():
			best = Vector2(p.x, p.z)
	return best

func _plate(r: Rect2i, c: Vector3, color: Color, from: Vector2) -> MeshInstance3D:
	var size := Vector2(r.size) * CELL
	var box := BoxMesh.new()
	box.size = Vector3(size.x - 0.06, 0.2, size.y - 0.06)
	var m := MeshInstance3D.new()
	m.mesh = box
	m.position = c + Vector3(0, -0.1, 0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/light_plate.gdshader")
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("half_size", Vector2(box.size.x, box.size.z) * 0.5)
	mat.set_shader_parameter("from", from)
	mat.set_shader_parameter("far", maxf(1.0, maxf((from + size * 0.5).length(), maxf((from - size * 0.5).length(), maxf((from + size * Vector2(0.5, -0.5)).length(), (from + size * Vector2(-0.5, 0.5)).length())))))
	m.material_override = mat
	add_child(m)
	return m

func _roots(out: Dictionary, r: Rect2i, across: bool, from: Vector2) -> void:
	for y in r.size.y:
		for x in r.size.x:
			var p := r.position + Vector2i(x, y)
			var m := _put("lr_root_%d" % ((x + y) % 2), at(p))
			var back := from.x > 0.0 if across else from.y > 0.0      # crecen desde el lado de su lámpara
			var turn := (PI if back else 0.0) if across else (-PI * 0.5 if not back else PI * 0.5)
			m.rotation.y = turn
			var step := (x if across else y)
			var n := (r.size.x if across else r.size.y)
			m.set_meta("root", float(n - 1 - step if back else step) / n)
			m.visible = false
			out.nodes.append(m)

func _curtains(out: Dictionary, r: Rect2i, across: bool) -> void:
	for y in r.size.y:
		for x in r.size.x:
			var c := at(Vector2(r.position + Vector2i(x, y)))
			var side := Vector3(0, 0, 0.94) if across else Vector3(0.94, 0, 0)
			for s in [-1, 1]:
				var post := _put("lr_post", c + side * s)
				post.scale.y = 0.86
				post.rotation.y = (PI * 0.5 * s if across else (0.0 if s < 0 else PI))
			var q := QuadMesh.new()
			q.size = Vector2(1.76, 1.72)
			var m := MeshInstance3D.new()
			m.mesh = q
			m.position = c + Vector3(0, 0.9, 0)
			m.rotation.y = PI * 0.5 if across else 0.0
			m.material_override = _veil(Color("ffe2a4") if out.kind == "barrier" else out.color, out.kind == "shade")
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			m.set_meta("veil", true)
			out.nodes.append(m)

static func _veil(color: Color, shade: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/light_veil.gdshader")
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("shade", 1.0 if shade else 0.0)
	return mat

func _leaves(out: Dictionary, r: Rect2i, across: bool) -> void:
	for y in r.size.y:
		for x in r.size.x:
			var root := Node3D.new()
			root.position = at(Vector2(r.position + Vector2i(x, y)))
			root.rotation.y = PI * 0.5 if across else 0.0
			add_child(root)
			for k in 2:
				_put("lr_gate_%d" % k, Vector3.ZERO, root).scale.y = LOW + 0.06
			root.set_meta("leaf", true)
			out.nodes.append(root)

# ------------------------------------------------------------------ lámparas, espejos y reloj
## Las luces que hacen algo en una lámpara: [luz (índice de LIGHTS), grupo o −1].
func _wants(l: int) -> Array:
	var q: Dictionary = logic.lamps[l]
	var out := []
	for g: String in q.does:
		out.append([{"bridge": 1, "root": 2}.get(q.does[g], 4), logic.group(g)])
	for g in logic.groups.size():
		if logic.groups[g].kind == "door" and l in logic.groups[g].by:
			if q.wants > 0:
				out.append([q.wants, g])
			else:
				out.append([1, g])
				out.append([2, g])
	return out

func color_of(c: int) -> Color:
	return rooms.light.COLORS[Logic.LIGHTS[c]]

func _lamp(l: int) -> Dictionary:
	var q: Dictionary = logic.lamps[l]
	var root := Node3D.new()
	root.position = spot(q.at)
	add_child(root)
	_put("lr_cage" if q.cage else "lr_lamp", Vector3.ZERO, root)
	var out := {"root": root, "ball": null, "color": -1, "rings": [], "threads": [], "y": 1.05 if q.cage else BALL}
	# Un aro en el suelo dice qué luces sirven aquí, y una hilera de puntos, a qué llegan
	var wants := _wants(l)
	var colors := []
	for v in wants:
		if not v[0] in colors:
			colors.append(v[0])
	for k in colors.size():
		var ring := _flat_ring(0.8, 0.92, color_of(colors[k]), k / float(colors.size()), (k + 1) / float(colors.size()))
		ring.position = Vector3(0, 0.05, 0)
		ring.reparent(root, false)
		out.rings.append({"c": colors[k], "node": ring})
	var done := []
	for v in wants:
		if v[1] in done:
			continue
		done.append(v[1])
		var two: bool = logic.groups[v[1]].kind == "door" and q.wants == 0
		for r: Rect2i in _parts[v[1]].blocks:
			var to := at(Vector2(r.position) + Vector2(r.size - Vector2i.ONE) * 0.5)
			var t := _thread(root.position, to, 1.0, 0.9, color_of(3 if two else v[0]))
			if t != null:
				out.threads.append({"c": 0 if two else v[0], "node": t})
	if q.beam != Vector2i.ZERO:      # hacia dónde dispara
		var d := Vector3(q.beam.x, 0, q.beam.y)
		var t := _thread(root.position, root.position + d * 5.0, 0.9, 0.0, Color("fff4d8"))
		out.threads.append({"c": 0, "node": t})
		var lens := _put("lr_lens", Vector3(0, BALL, 0), root)
		lens.rotation.y = atan2(-d.z, d.x)
	return out

## Aro plano en el suelo, o un trozo de él (de 0 a 1).
func _flat_ring(r0: float, r1: float, color: Color, from: float = 0.0, to: float = 1.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gap := 0.0 if to - from >= 1.0 else 0.02
	var n := int(ceil(40.0 * (to - from)))
	for k in n:
		var a := (from + gap + (to - from - gap * 2.0) * k / n) * TAU
		var b := (from + gap + (to - from - gap * 2.0) * (k + 1) / n) * TAU
		var p := [Vector3(cos(a), 0, sin(a)) * r0, Vector3(cos(a), 0, sin(a)) * r1, Vector3(cos(b), 0, sin(b)) * r1, Vector3(cos(b), 0, sin(b)) * r0]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p[i])
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	var mat: StandardMaterial3D = Fx._mat(Color(color, 0.55))
	mat.emission_enabled = false
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

## Hilera de puntos por el suelo, dejando `skip` metros al salir y `short` antes de llegar.
func _thread(a: Vector3, b: Vector3, skip: float, short: float, color: Color) -> MeshInstance3D:
	var d := b - a
	d.y = 0.0
	var long := d.length() - skip - short
	if long < 0.7:
		return null
	var m := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(long, 0.36)
	m.mesh = q
	m.position = a + d.normalized() * (skip + long * 0.5) + Vector3(0, 0.07, 0)
	m.rotation.y = atan2(-d.z, d.x)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/light_thread.gdshader")
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("len", long)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

func _mirror(m: int) -> Node3D:
	var q: Dictionary = logic.mirrors[m]
	if not q.fixed:
		_put("lr_mirror_foot", spot(q.at))
	else:
		_put("lr_mirror_foot", spot(q.at)).scale = Vector3(0.62, 1.0, 0.62)
	var n := _put("lr_mirror", spot(q.at, 0.68))
	n.rotation.y = _face_angle(m)
	return n

func _face_angle(m: int) -> float:
	return PI * 0.25 if logic.face(now, m) == "/" else -PI * 0.25

func _clock() -> void:
	if logic.clock.is_empty():
		return
	var p: Vector3 = spot(logic.lamps[logic.clock.crank].at) if logic.clock.crank >= 0 else at(Vector2(logic.clock.at[0], logic.clock.at[1]))
	if logic.clock.crank < 0:
		_put("lr_pier", p)
	_put("lr_clock", p)
	_hand = Node3D.new()
	_hand.position = p + Vector3(0, 0.36, 0)
	add_child(_hand)
	_put("lr_hand", Vector3.ZERO, _hand).scale = Vector3.ONE * 1.15
	_hand.rotation.y = _hand_angle()

## La aguja señala las losas que están arriba.
func _hand_angle() -> float:
	var g: Dictionary = _parts[logic.group(logic.clock.cells[logic.dial(now)])]
	var c := Vector3.ZERO
	for r: Rect2i in g.blocks:
		c += at(Vector2(r.position) + Vector2(r.size - Vector2i.ONE) * 0.5) / g.blocks.size()
	c -= _hand.position
	return atan2(-c.z, c.x)

func _goal() -> void:
	var p := spot(logic.goal)
	_put("lr_pedestal", p)
	_prize = Node3D.new()
	_prize.position = p + Vector3(0, 1.5, 0)
	add_child(_prize)
	_put("lr_prize", Vector3.ZERO, _prize)
	_shaft = Glow.shaft(Color("ffd890"), 11.0, 0.8)
	add_child(_shaft)
	_shaft.position = p + Vector3(0, 0.9, 0)
	if rooms.is_solved(def.id):
		_prize.visible = false
		_shaft.level = 0.25

func _exit() -> void:
	var p := at(Vector2(logic.xy(logic.entry)) + Vector2(0, 0.9))
	_put("lr_arch", p)
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 2.7)
	var m := MeshInstance3D.new()
	m.mesh = q
	m.position = p + Vector3(0, 1.4, 0)
	m.material_override = _veil(Color("a8c8ff"), false)
	m.material_override.set_shader_parameter("soft", 1.0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	_veiled = m

# ------------------------------------------------------------------ cambios
## Lleva la sala a otro estado y enseña lo que cambia.
func _go(next: int) -> void:
	var was := opened
	now = next
	opened = logic.open(now)
	_idle = 0.0
	_show(false)
	for g in _parts.size():
		if (was ^ opened) >> g & 1:
			_heard(_parts[g].kind, opened >> g & 1 == 1)
	var me := cell_of(world.player.global_position)
	if not logic.walkable(me, opened) and _fall <= 0.0:
		_start_fall()

func _heard(kind: String, on: bool) -> void:
	match kind:
		"bridge": Sfx.play("bridge", -4.0, 1.0 if on else 0.7)
		"root": Sfx.play("roots", -3.0)
		"barrier", "shade": Sfx.play("lamp_off" if on == (kind == "barrier") else "lamp_on", -4.0, 0.8)
		"door": Sfx.play("gate", -3.0, 1.0 if on else 0.85)
		"clock": Sfx.play("slab", -11.0, 1.0 if on else 0.82)

func _show(first: bool) -> void:
	var rays := []
	var on: PackedByteArray = logic.lit(now, rays)
	for l in _lamps.size():
		_show_lamp(l, on[l], first)
	for g in _parts.size():
		_parts[g].want = 1.0 if opened >> g & 1 else 0.0
		if first:
			_parts[g].on = _parts[g].want
			_pose(_parts[g])
	for m in _faces.size():
		var a := _face_angle(m)
		if first:
			_faces[m].rotation.y = a
		elif absf(angle_difference(_faces[m].rotation.y, a)) > 0.01:
			_faces[m].create_tween().tween_property(_faces[m], "rotation:y", _faces[m].rotation.y + PI * 0.5, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _hand != null:
		var to := _hand.rotation.y + angle_difference(_hand.rotation.y, _hand_angle())
		if first:
			_hand.rotation.y = to
		elif absf(to - _hand.rotation.y) > 0.01:
			_hand.create_tween().tween_property(_hand, "rotation:y", to, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_show_rays(rays)

func _show_lamp(l: int, on: int, first: bool) -> void:
	var q: Dictionary = _lamps[l]
	var own: int = logic.held(now, l)
	var c := own
	for k in range(1, 5):      # si no tiene luz propia, se ve la que le llega en haz
		if c == 0 and on & (1 << (k - 1)):
			c = k
	if c != q.color:
		q.color = c
		if q.ball != null:
			q.ball.fade(0.25)
			q.ball = null
		if c > 0:
			q.ball = Glow.orb(color_of(c), 0.4 if own > 0 else 0.38, 7.0)
			q.ball.solid()
			q.root.add_child(q.ball)
			q.ball.position.y = q.y
			q.ball.level = 1.0 if own > 0 else 0.45
			if not first and own > 0:
				q.ball.rise(0.3)
			if logic.lamps[l].cage and own > 0:      # la chispa que duerme en la jaula
				var m := MeshInstance3D.new()
				m.mesh = Models.mesh("creature_chispa", color_of(c))
				m.scale = Vector3.ONE * 0.6
				q.ball.add_child(m)
	for r in q.rings:
		r.node.material_override.albedo_color.a = 1.0 if on & (1 << (r.c - 1)) else 0.42
	for t in q.threads:
		var lit: bool = on != 0 if t.c == 0 else on & (1 << (int(t.c) - 1)) != 0
		t.node.material_override.set_shader_parameter("on", 1.0 if lit else 0.0)

func _show_rays(rays: Array) -> void:
	for n in _rays:
		n.queue_free()
	_rays.clear()
	for r in rays:
		var a := at(Vector2(r.from), BALL)
		var b := at(Vector2(r.to), BALL)
		var i: int = logic.cell(r.to)
		if r.hit and (logic.map[i] == "#" or logic.group_at(i) >= 0):
			b -= (b - a).normalized() * 0.9
		elif not r.hit:
			b += (b - a).normalized() * 14.0
		var d := b - a
		var cy := CylinderMesh.new()
		cy.top_radius = 0.2
		cy.bottom_radius = 0.2
		cy.height = d.length()
		cy.radial_segments = 12
		cy.rings = 0
		cy.cap_top = false
		cy.cap_bottom = false
		var m := MeshInstance3D.new()
		m.mesh = cy
		m.position = (a + b) * 0.5
		m.basis = Basis(Quaternion(Vector3.UP, d.normalized()))
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/light_ray.gdshader")
		mat.set_shader_parameter("color", color_of(r.color))
		mat.set_shader_parameter("len", d.length())
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_rays.append(m)
		if r.hit:      # un destello donde da
			var glint := Glow.orb(color_of(r.color), 0.11, 3.0)
			m.add_child(glint)
			glint.position = Vector3(0, d.length() * 0.5, 0)

## Coloca lo que se ve de un grupo según lo abierto que esté (`on`, de 0 a 1).
func _pose(p: Dictionary) -> void:
	var v: float = p.on
	for n: Node3D in p.nodes:
		if n.has_meta("root"):
			var k := clampf(v * 2.2 - float(n.get_meta("root")) * 1.2, 0.0, 1.0)
			n.visible = k > 0.0
			var e := 1.0 - pow(1.0 - k, 3.0)
			n.scale = Vector3(maxf(e, 0.01), lerpf(0.4, 1.0, e), lerpf(0.5, 1.0, e))
			if not n.has_meta("home"):
				n.set_meta("home", n.position)
			n.position = n.get_meta("home") - n.basis.x.normalized() * (1.0 - e)
		elif n.has_meta("veil"):
			n.material_override.set_shader_parameter("on", 1.0 - v)
			n.visible = v < 1.0
		elif n.has_meta("leaf"):
			n.position.y = -1.86 * v
		elif n.has_meta("slab"):
			n.position.y = -7.0 * pow(1.0 - v, 2.0)
			n.visible = v > 0.0
		elif p.kind == "bridge":
			n.material_override.set_shader_parameter("on", v)
		else:      # el contorno de unas raíces o de una losa, que se apaga cuando están
			n.material_override.set_shader_parameter("hint", (0.8 if p.kind == "clock" else 1.0) * (1.0 - v))

# ------------------------------------------------------------------ cada fotograma
func tick(delta: float) -> void:
	_t += delta
	_idle += delta
	var pl: Node3D = world.player
	eye.global_position = to_global(Vector3(0, 0, eye_z)).lerp(Vector3(pl.global_position.x, ORIGIN.y, pl.global_position.z), 0.08)
	for p in _parts:
		if p.on != p.want:
			p.on = move_toward(p.on, p.want, delta * {"bridge": 1.7, "root": 1.1, "door": 1.3, "clock": 2.6}.get(p.kind, 2.2))
			_pose(p)
	_veiled.material_override.set_shader_parameter("fade", smoothstep(2.2, 5.0, _flat(_veiled.global_position, pl.global_position)))
	_prize.rotation.y += delta * 0.9
	_prize.position.y = 1.5 + 0.07 * sin(_t * 1.8)
	_tick_clock(delta)
	_tick_fall(delta)
	_tick_friends(delta)
	var me := cell_of(pl.global_position)
	if _fall <= 0.0 and me >= 0 and logic.map[me] in [".", "@"]:
		_safe = to_global(spot(me))
	if Game.battery < Game.battery_max * 0.5:
		Game.charge(delta * float(cfg.inside_charge))
	_aim_mark()

## Un reloj con `every` va solo; el último segundo, las losas que se van a hundir tiemblan.
func _tick_clock(delta: float) -> void:
	if not logic.clock.has("every") or _fall > 0.0:
		return
	var every := float(logic.clock.every)
	var was := _tick
	_tick += delta
	for n: Node3D in _parts[logic.group(logic.clock.cells[logic.dial(now)])].nodes:
		if n.has_meta("slab") and _tick > every - 1.0:
			n.position.y = 0.035 * sin(_t * 46.0) - 0.03
	if int(_tick * 2.0) != int(was * 2.0) and _tick > every - 1.6:
		Sfx.play("click", -16.0, 1.5)
	if _tick >= every:
		_tick -= every
		var stay := _idle
		_go(logic.settle(logic.tick(now)))
		_idle = stay

## El aro que marca la lámpara a la que RIKO daría su luz, o de la que la cogería.
func _aim_mark() -> void:
	var g: Dictionary = rooms.light.goal
	var s: Dictionary = rooms.light.at_hand
	var l: int = g.lamp if g.has("lamp") else s.get("lamp", -1)
	_mark.visible = l >= 0 and _fall <= 0.0
	if l < 0:
		return
	var c: Color = color_of(int(g.light)) if g.has("lamp") else color_of(maxi(1, logic.held(now, l)))
	_mark.position = spot(logic.lamps[l].at, 0.06)
	_mark.scale = Vector3.ONE * (1.0 + 0.05 * sin(_t * 6.0))
	_mark.material_override.albedo_color = Color(c.lerp(Color.WHITE, 0.4), 0.75 + 0.25 * sin(_t * 6.0))

# ------------------------------------------------------------------ caerse
## Lo que RIKO pisaba ya no está: cae a la niebla y vuelve al último suelo firme, sin perder nada.
func _start_fall() -> void:
	_fall = 0.001
	falls += 1
	world.player.input_locked = true
	world.player.acting = {}
	world.player.velocity = Vector3.ZERO
	world.player.model.actuar("salto_caida", false, FALL + 0.2)
	Sfx.play("light_out", -4.0, 0.55)

func _tick_fall(delta: float) -> void:
	if _fall <= 0.0:
		return
	_fall += delta
	if _fall < FALL:
		return
	_fall = 0.0
	var pl: Node3D = world.player
	pl.global_position = _safe
	pl.velocity = Vector3.ZERO
	pl.input_locked = false
	world.add_child(Fx.ring(_safe + Vector3.UP * 0.5, Color("a8c8ff"), 3.0))
	pl.model.destello(Color("a8c8ff"), 0.8, 0.5)
	if falls == 1:
		Events.toast.emit(tr("lr_fell"), Color(0.75, 0.85, 1.0))

# ------------------------------------------------------------------ el suelo (world.interior)
func height_at(x: float, z: float) -> float:
	var me: Vector3 = world.player.global_position
	var falling := _fall > 0.0 and Vector2(me.x - x, me.z - z).length() < 0.5      # solo cae RIKO
	return ORIGIN.y - (22.0 * _fall * _fall if falling else 0.0)

func is_liquid_at(_x: float, _z: float) -> bool:
	return false

func nearest_thing(_pos: Vector3, _forward: Vector3, _d: float) -> Dictionary:
	return {}

## Nadie sale de lo que se pisa. A las lámparas y los espejos, que ocupan una casilla entera en el
## mapa, deja acercarse un poco más.
func resolve_collision(pos: Vector3, _radius: float) -> Vector3:
	if _fall > 0.0:
		return pos
	var p := plane(pos)
	var c := Vector2i(p.round())
	if not logic.walkable(logic.cell(c), opened):
		c = _closest(p)
	var q := (p - Vector2(c)).clamp(Vector2.ONE * -0.5, Vector2.ONE * 0.5)
	for d in Logic.SIDES:
		var side: float = q.dot(Vector2(d))
		var room_left := 0.5 - _keep(c + d)
		if side > room_left:
			q += Vector2(d) * (room_left - side)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var n := c + Vector2i(sx, sy)
			var m := _keep(n)
			if m <= 0.0 or _keep(c + Vector2i(sx, 0)) > 0.0 or _keep(c + Vector2i(0, sy)) > 0.0:
				continue
			var away := q - Vector2(sx, sy) * 0.5
			if away.length() < m:
				q = Vector2(sx, sy) * 0.5 + (away.normalized() if away.length() > 0.001 else -Vector2(sx, sy).normalized()) * m
	var out := to_global(at(Vector2(c) + q))
	return Vector3(out.x, pos.y, out.z)

## Lo que hay que apartarse del borde con una casilla (negativo: se puede entrar un poco en ella).
func _keep(c: Vector2i) -> float:
	var i: int = logic.cell(c)
	if logic.walkable(i, opened):
		return -1.0
	if i < 0 or logic.map[i] == " ":
		return VOID
	var g: int = logic.group_at(i)
	if logic.map[i] == "#" or (g >= 0 and logic.groups[g].kind in ["door", "barrier", "shade"]):
		return WALL
	return VOID if g >= 0 else (-0.02 if _touches(i) else VOID)

func _closest(p: Vector2) -> Vector2i:
	var best := Vector2i(logic.xy(logic.entry))
	var least := INF
	for i in logic.map.size():
		if logic.walkable(i, opened):
			var c := Vector2(logic.xy(i))
			var d := (p - (p.clamp(c - Vector2.ONE * 0.5, c + Vector2.ONE * 0.5))).length_squared()
			if d < least:
				least = d
				best = Vector2i(c)
	return best

# ------------------------------------------------------------------ coger luz (Z) y darla (T)
## Lámparas a las que llega la luz de RIKO, de la que mejor le queda a la que peor. Con `c`, las
## que harán algo con esa luz van antes que las que solo la guardarían.
func _reached(pos: Vector3, c: int = 0) -> Array:
	var me := cell_of(pos)
	var out := []
	for l in logic.lamps.size():
		if me in logic.spots(opened, l):
			var to := to_global(spot(logic.lamps[l].at)) - pos
			to.y = 0.0
			var idle := 2.0 if c > 0 and _does(l, c) == "keep" else 0.0
			out.append([l, to.length() * 0.2 + 4.0 * (1.0 - to.normalized().dot(world.player.facing)) + idle])
	out.sort_custom(func(a, b): return a[1] < b[1])
	return out.map(func(e): return e[0])

## ¿Se quedaría RIKO sin suelo si la sala pasara a este estado?
func _drops(next: int) -> bool:
	return not logic.walkable(cell_of(world.player.global_position), logic.open(next))

func light_source(pos: Vector3) -> Dictionary:
	if solved or _fall > 0.0:
		return {"no": tr("lr_no_lamp")}
	for l: int in _reached(pos):
		var c: int = logic.held(now, l)
		if c == 0:
			continue
		if _drops(logic.put(now, l, 0)):
			return {"no": tr("lr_holds")}
		return {"color": Logic.LIGHTS[c], "pos": to_global(spot(logic.lamps[l].at)), "hold": float(cfg.take), "lamp": l, "take": _take.bind(l)}
	return {"no": tr("lr_no_lamp")}

func _take(l: int) -> void:
	moves += 1
	Sfx.play("lamp_off", -5.0)
	_go(logic.put(now, l, 0))
	Events.tutorial_event.emit("light_room:take")

## Lo que haría la luz `c` aquí: la lámpara que RIKO tiene delante, {"no": por qué no} o {}.
func light_goal(c: String) -> Dictionary:
	if solved or _fall > 0.0:
		return {}
	var n := Logic.LIGHTS.find(c)
	for l: int in _reached(world.player.global_position, n):
		var had: int = logic.held(now, l)
		if had == n or (logic.lamps[l].cage and n != 4):
			continue
		if _drops(logic.put(now, l, n)):
			return {"no": tr("lr_holds")}
		var pos := to_global(spot(logic.lamps[l].at))
		return {"what": "lamp", "lamp": l, "light": n, "pos": pos, "up": _lamps[l].y, "dist": 0.0, "text": tr("lr_do_" + _does(l, n)), "back": Logic.LIGHTS[had], "give": _give.bind(l, n)}
	return {}

## Qué hará una lámpara con esa luz (el final de una clave lr_do_*).
func _does(l: int, c: int) -> String:
	for v in _wants(l):
		if v[0] == c:
			return logic.groups[v[1]].kind
	if logic.lamps[l].beam != Vector2i.ZERO:
		return "beam"
	if logic.clock.get("crank", -1) == l:
		return "clock"
	for g in logic.groups:
		if g.kind == "door" and l in g.by and logic.lamps[l].wants == 0 and c == 3:
			return "door"
	return "keep"

func _give(l: int, c: int) -> bool:
	if logic.held(now, l) == c:
		return false
	moves += 1
	Sfx.play("lamp_on", -4.0)
	_go(logic.put(now, l, c))
	Events.tutorial_event.emit("light_room:give")
	return true

# ------------------------------------------------------------------ tecla E
func interaction(pos: Vector3, _facing: Vector3) -> Dictionary:
	if _fall > 0.0:
		return {}
	var me := cell_of(pos)
	if me < 0:
		return {}
	var best := {}
	for m in logic.mirrors.size():
		var q: Dictionary = logic.mirrors[m]
		var p := to_global(spot(q.at))
		if q.fixed or not logic.beside(me, q.at) or solved:
			continue
		var a := {"dist": maxf(0.0, _flat(p, pos) - 0.9), "text": tr("lr_turn"), "pos": p, "hold": float(cfg.turn), "act": _turn.bind(m), "anim": "usar_objeto"}
		if _drops(logic.turn(now, m)):
			a = {"dist": a.dist, "text": a.text, "pos": p, "no": tr("lr_holds")}
		if best.is_empty() or a.dist < best.dist:
			best = a
	var goal := to_global(spot(logic.goal))
	if logic.wins(logic.areas(opened), logic.areas(opened)[me]) and _flat(goal, pos) < 3.0:
		if solved or rooms.is_solved(def.id):
			best = {"dist": 0.0, "text": tr("lr_up"), "pos": goal, "hold": float(cfg.exit), "act": rooms.leave}
		else:
			best = {"dist": 0.0, "text": tr("lr_prize"), "pos": goal, "hold": float(cfg.prize), "act": win, "anim": "usar_objeto"}
	var out := to_global(at(Vector2(logic.xy(logic.entry)) + Vector2(0, 0.7)))
	if best.is_empty() and _flat(out, pos) < 2.6:
		best = {"dist": 0.3, "text": tr("lr_exit"), "pos": out, "hold": float(cfg.exit), "act": rooms.leave}
	return best

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _turn(m: int) -> void:
	moves += 1
	Sfx.play("mirror", -4.0)
	_go(logic.turn(now, m))
	Events.tutorial_event.emit("light_room:turn")

## RIKO coge el premio: la sala queda resuelta y el pedestal lleva de vuelta arriba.
func win() -> void:
	if solved:
		return
	solved = true
	_shaft.fade(1.2)
	var tw := _prize.create_tween().set_parallel(true)
	tw.tween_property(_prize, "global_position", world.player.global_position + Vector3.UP * 1.2, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(_prize, "scale", Vector3.ONE * 0.05, 0.35).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func(): _prize.visible = false)
	world.add_child(Fx.burst(_prize.global_position, Color("ffd890"), 50))
	world.add_child(Fx.ring(_prize.global_position, Color("ffd890"), 8.0))
	rooms.won(self)

# ------------------------------------------------------------------ guía
## Al principio la guía solo dice adónde hay que llegar y enseña la inscripción; si pasa un rato sin
## cambiar nada, señala lo siguiente que hay que hacer.
func guide_step(guide: RefCounted) -> Dictionary:
	var goal := to_global(spot(logic.goal))
	if solved or rooms.is_solved(def.id):      # se sube por el pedestal o por el arco: lo que quede más cerca
		var at: Vector3 = world.player.global_position
		var areas: PackedInt32Array = logic.areas(opened)
		var by_goal: bool = _flat(goal, at) < _flat(entrance(), at) and logic.walkable(cell_of(at), opened) and logic.wins(areas, areas[cell_of(at)])
		return guide._step("room_out", "gd_room_out", {}, {"keys": "E", "pos": goal if by_goal else entrance()})
	var go: Dictionary = guide._step("room_" + def.id, "gd_room", {}, {"pos": goal, "name": tr("lr_goal"), "note": tr("lr_verse_" + def.id), "ring": false, "tall": 1.6})
	if _idle < float(cfg.hint):
		return go
	var a := next_move()
	if a.is_empty():
		return go
	var sig := "room_%s_%d" % [def.id, moves]
	var me := cell_of(world.player.global_position)
	var here: bool = me in a.cells      # desde otra casilla no llega, o se quedaría al otro lado
	if a.do == "wait":
		return guide._step(sig, "gd_room_wait") if here else _stand(guide, sig, a.cells, me, go)
	if a.do == "turn":
		var at: int = logic.mirrors[a.what].at
		return guide._step(sig, "gd_room_turn", {}, {"keys": "E", "pos": to_global(spot(at)), "tall": 1.8}) if here else _stand(guide, sig, a.cells, at, go)
	# Una lámpara: el frasco de esa luz en la mano, RIKO en su sitio y mirando hacia ella, y la tecla
	var light: Node = rooms.light
	var at: int = logic.lamps[a.what].at
	var lamp := {"pos": to_global(spot(at)), "tall": 1.9, "hint": tr("gd_h_room_aim")}
	var i: int = light.flasks().find(a.light)
	if a.do == "put" and light.color() != a.light and i >= 0:
		return guide._step("key:flask_%d" % (i + 1), "gd_light_pick", {"n": i + 1}, {"keys": str(i + 1), "pos": lamp.pos, "tall": 1.9})
	if here and (light.at_hand if a.do == "take" else light.goal).get("lamp", -1) == a.what:
		return guide._step(sig, "gd_room_%s_%s" % [a.do, a.light], {}, lamp.merged({"keys": "Z" if a.do == "take" else "T"}))
	return _stand(guide, sig, a.cells, at, guide._step(sig + "f", "gd_room_face", {}, lamp) if here else go)

## Dónde ponerse para tocar lo que hay en `thing`: de las casillas que valen, la más cercana, porque
## desde ella ya se tiene delante. Si RIKO está ahí, o no hay por dónde ir, `then`.
func _stand(guide: RefCounted, sig: String, cells: Array, thing: int, then: Dictionary) -> Dictionary:
	var me := cell_of(world.player.global_position)
	var areas: PackedInt32Array = logic.areas(opened)
	var best := -1
	var least := INF
	for i: int in logic.firm(cells):
		var far := Vector2(logic.xy(i)).distance_to(logic.xy(thing)) + 0.1 * Vector2(logic.xy(i)).distance_to(logic.xy(me))
		if areas[i] == areas[me] and far < least:
			least = far
			best = i
	return guide._step(sig + "s", "gd_room_stand", {}, {"pos": to_global(spot(best)), "tall": 0.4}) if best >= 0 and best != me else then

## Primer paso de la solución más corta desde aquí, o {} mientras se piensa. Se calcula en un hilo:
## en la sala más grande tarda alrededor de un segundo.
func next_move() -> Dictionary:
	var me := cell_of(world.player.global_position)
	if me < 0 or not logic.walkable(me, opened):
		return {}
	var key := "%d/%d" % [now, logic.areas(opened)[me]]
	if _hint.get("key", "") == key:
		return _hint.step
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return {}
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _hint.get("key", "") == key:
			return _hint.step
	var brain: RefCounted = Logic.new(def, logic.reach)
	var from := now
	var cap: int = rooms.light.count()
	_task = WorkerThreadPool.add_task(func():
		var path: Array = brain.solve(from, me, cap).path
		_hint = {"key": key, "step": path[0] if not path.is_empty() else {}})
	return {}

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)

func audio() -> Array:
	return ["light_room", "light_room"]

# ------------------------------------------------------------------ radar y luz
func draw_radar(hud: Node, to: Callable) -> void:
	var side: float = CELL / radar_range * (hud.radar.size.x * 0.5 - 2.0)
	for i in logic.map.size():
		if _paved(i) or logic.walkable(i, opened):
			var g: int = logic.group_at(i)
			var c := Color(0.7, 0.68, 0.95, 0.4)
			if g >= 0:
				c = Color(_parts[g].color, 0.75) if logic.walkable(i, opened) else Color(_parts[g].color, 0.28)
			hud.radar.draw_rect(Rect2(to.call(to_global(spot(i))) - Vector2.ONE * side * 0.46, Vector2.ONE * side * 0.92), c)
	for l in _lamps.size():
		var c: int = logic.held(now, l)
		var p: Vector2 = to.call(to_global(spot(logic.lamps[l].at)))
		hud.radar.draw_circle(p, side * 0.42, color_of(c) if c > 0 else Color(0.35, 0.38, 0.5))
		hud.radar.draw_arc(p, side * 0.42, 0, TAU, 16, Color(1, 1, 1, 0.6), 1.0, true)
	hud.radar.draw_circle(to.call(to_global(spot(logic.goal))), side * 0.5, UiTheme.GOLD)

## Un robot que se queda al otro lado de un hueco salta con RIKO.
func _tick_friends(delta: float) -> void:
	_apart -= delta
	if _apart > 0.0 or logic.reach <= Logic.REACH or _fall > 0.0:
		return
	_apart = 0.5
	var area := logic.areas(opened) as PackedInt32Array
	var pl: Node3D = world.player
	var me := cell_of(pl.global_position)
	for c in Game.companions:
		var n: Node3D = world.companion_node(c.id) if c.get("duty", "") == "follow" else null
		if n == null or me < 0:
			continue
		var i := cell_of(n.global_position)
		var far: int = int(n.get_meta("apart", 0)) + 1 if i < 0 or area[i] != area[me] else 0
		if far >= 3:
			far = 0
			world.add_child(Fx.ring(n.global_position + Vector3.UP * 0.4, Color("a8c8ff"), 2.0))
			n.place(pl.global_position - pl.facing * 1.1, world)
			world.add_child(Fx.ring(n.global_position + Vector3.UP * 0.4, Color("a8c8ff"), 2.0))
		n.set_meta("apart", far)

## Lo llama day_cycle.gd después de poner la luz del día.
func dress(day: Node) -> void:
	if _kept.is_empty():
		_kept = {"alfa": day.alfa.light_color, "star": day.starlight.light_color, "star_at": day.starlight.transform, "high": day.env.fog_height_density}
	day.omega.visible = false
	day.alfa.visible = true
	day.alfa.light_color = look.sun
	day.alfa.light_energy = 1.35
	day.alfa.shadow_enabled = true
	var turn := Basis(Vector3.UP, rotation.y)
	day.alfa.look_at_from_position(Vector3.ZERO, turn * Vector3(0.55, -1.25, -0.6), Vector3.UP)
	day.starlight.visible = true
	day.starlight.shadow_enabled = false
	day.starlight.light_color = look.rim
	day.starlight.light_energy = 0.6
	day.starlight.look_at_from_position(Vector3.ZERO, turn * Vector3(-0.8, -0.4, 0.55), Vector3.UP)
	day.env.ambient_light_color = look.ambient
	day.env.ambient_light_energy = 0.62
	day.env.ambient_light_sky_contribution = 0.0
	day.env.fog_density = 0.0
	day.env.fog_height = ORIGIN.y - 1.6
	day.env.fog_height_density = 0.30
	day.env.fog_light_color = look.fog
	day.env.fog_light_energy = 1.0
	day.env.volumetric_fog_density = 0.0
	day.env.glow_intensity = 0.7
	RenderingServer.global_shader_parameter_set("night_glow", 0.7)
	RenderingServer.global_shader_parameter_set("cloud_amount", 0.0)

func undress(day: Node) -> void:
	if _kept.is_empty():
		return
	day.alfa.light_color = _kept.alfa
	day.starlight.light_color = _kept.star
	day.starlight.transform = _kept.star_at
	day.env.fog_height_density = _kept.high
	_kept = {}
