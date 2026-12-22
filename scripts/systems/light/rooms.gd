extends Node3D
## Las salas de luz vistas desde fuera: tres puertas urianas por planeta, las luces que piden para
## abrirse, entrar y salir, los premios y sus marcas en el mapa. Por dentro: room.gd. Los mapas y
## los números, en data/systems/light_rooms.json.

const Room := preload("res://scripts/systems/light/room.gd")
const Glow := preload("res://scripts/systems/light/glow.gd")
const Fx := preload("res://scripts/entities/fx.gd")
const GOLD := Color("ffd890")

var light: GameSystem
var world: Node
var cfg: Dictionary
var doors: Array[Dictionary] = []      # {id, n, def, pos, node, slab, gems: {luz: nodo}, open, fires}
var inside: Node3D                     # la sala en la que está RIKO, o null
var _look := 0.0
var _veil: ColorRect
var _dist := 0.0                       # distancia de la cámara fuera
var _saw := false                      # ya se marcó una puerta en esta visita

# ------------------------------------------------------------------ montaje
static func mine(all: Dictionary, planet: String) -> Array:
	return all.rooms.filter(func(r): return r.planet == planet)

## Los tres sitios de este planeta (los pide light.gd antes de generar el terreno).
static func places(p_light: GameSystem, taken: Array) -> Array:
	var all := Data.system("light_rooms")
	var out := []
	var busy := taken.duplicate()
	for def in mine(all, p_light.world.planet_id):
		var rule: Dictionary = all.doors[out.size()]
		var e := p_light.place("room_" + def.id, 7.0, {"min": rule.min, "max": rule.max, "sep": rule.sep, "bare": 5.2}, busy)
		busy.append(e.pos)
		out.append(e)
	return out

func setup(p_light: GameSystem) -> void:
	light = p_light
	world = light.world
	cfg = Data.system("light_rooms")
	for def in mine(cfg, world.planet_id):
		for e in world.sites:
			if e.sys == light.id and e.id == "room_" + def.id:
				doors.append(_door(def, e.pos))
	# Si se guardó dentro de una sala, los frascos con los que entró siguen esperando
	if light.state.has("kept"):
		light.state.flasks = light.state.kept
		light.state.erase("kept")

func _door(def: Dictionary, at: Vector2) -> Dictionary:
	var root := Node3D.new()
	root.position = light.ground(at)
	root.rotation_degrees.y = 45.0         # de frente a la cámara de siempre
	add_child(root)
	for part in ["light_door", "light_door_slab"]:
		var m := MeshInstance3D.new()
		m.mesh = Models.mesh(part)
		root.add_child(m)
	var d := {"id": def.id, "n": doors.size() + 1, "def": def, "pos": root.position, "node": root, "slab": root.get_child(1), "gems": {}, "open": false, "fires": []}
	for y in [[4.3, 0.12], [3.7, 0.36]]:      # se pisa el rellano
		world.decks.append({"a": root.position + Vector3.UP * y[1], "b": root.position + Vector3.UP * y[1], "w": y[0] * 2.0, "arc": 0.0})
	for s in [[-3.45, 1.1, 0.55], [-2.35, -0.2, 0.95], [-0.95, -0.2, 0.55], [0.0, -0.2, 0.55], [0.95, -0.2, 0.55], [2.35, -0.2, 0.95], [3.45, 1.1, 0.55]]:
		var p := root.to_global(Vector3(s[0], 0, s[1]))
		world.solids.append(Vector3(p.x, p.z, s[2]))
	var q := QuadMesh.new()
	q.size = Vector2(3.3, 4.6)
	var v := MeshInstance3D.new()
	v.mesh = q
	v.position = Vector3(0, 2.7, -0.2)
	v.material_override = Room._veil(Color("a8c8ff"), false)
	v.material_override.set_shader_parameter("soft", 1.0)
	v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.visible = false
	root.add_child(v)
	d["veil"] = v
	for i in def.gate.size():      # el cuenco de cada luz que pide lleva un aro de su color
		var ring := TorusMesh.new()
		ring.inner_radius = 0.2
		ring.outer_radius = 0.27
		ring.rings = 24
		ring.ring_segments = 5
		var m := MeshInstance3D.new()
		m.mesh = ring
		m.material_override = Fx._mat(light.COLORS[def.gate[i]])
		m.material_override.emission_energy_multiplier = 1.2
		m.position = Vector3(_socket(def.gate.size(), i), 5.55, 0.68)
		m.rotation.x = PI * 0.5
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
		if def.gate[i] in _fed(def.id):
			_gem(d, def.gate[i])
	d.open = is_open(def)
	if d.open:
		d.slab.visible = false
		v.visible = true
	if is_solved(def.id):
		_burn(d)
	return d

# ------------------------------------------------------------------ estado (se guarda)
func _fed(id: String) -> Array:
	return light.here.get_or_add("gems", {}).get_or_add(id, [])

func is_open(def: Dictionary) -> bool:
	return def.gate.all(func(c): return c in _fed(def.id))

func is_solved(id: String) -> bool:
	return light.state.get("rooms", {}).has(id)

func solved() -> int:
	return light.state.get("rooms", {}).size()

## Puertas que el jugador conoce: las que ha visto y la que ha marcado SOLA.
func known() -> Array:
	var seen: Dictionary = light.here.get_or_add("seen", {})
	return doors.filter(func(d): return seen.has(d.id))

func door_near(pos: Vector3, range_m: float) -> Dictionary:
	for d in doors:
		if _flat(d.pos, pos) < range_m:
			return d
	return {}

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# ------------------------------------------------------------------ cada fotograma
func tick(delta: float) -> void:
	if inside != null:
		inside.tick(delta)
		return
	_look -= delta
	if _look > 0.0:
		return
	_look = 0.5
	var me: Vector3 = world.player.global_position
	for d in doors:
		if _flat(d.pos, me) < 34.0:
			light.here.get_or_add("seen", {})[d.id] = true
	if light.has() and not _saw:
		_saw = true
		_mark_next()
	var home := door_near(me, 5.5)
	if not home.is_empty() and is_solved(home.id) and Game.battery < Game.battery_max:
		Game.charge(float(cfg.charge) * 0.5)

## SOLA marca la siguiente puerta sin resolver de este planeta. La primera vez cuenta qué son.
func _mark_next() -> void:
	for d in doors:
		if is_solved(d.id):
			continue
		var seen: Dictionary = light.here.get_or_add("seen", {})
		if not light.state.has("told"):
			light.state["told"] = true
			Events.say.emit(Data.game.ai_name, tr("say_room_first").format({"m": roundi(_flat(d.pos, world.player.global_position))}))
		elif not seen.has(d.id):
			Events.toast.emit(tr("lr_marked"), Color("b8a8ff"))
		seen[d.id] = true
		return

## Una puerta resuelta es un refugio: las chispas no se acercan.
func lights(pos: Vector3) -> bool:
	return doors.any(func(d): return is_solved(d.id) and _flat(d.pos, pos) < float(cfg.refuge))

# ------------------------------------------------------------------ abrir una puerta
## La gema que encendería la luz `c`, o {}.
func aim(c: String) -> Dictionary:
	var d := door_near(world.player.global_position, float(cfg.gem))
	if d.is_empty() or not c in d.def.gate or c in _fed(d.id):
		return {}
	return {"what": "gem", "pos": d.pos, "up": 5.4, "dist": 0.5, "text": tr("lr_gem"), "give": _feed.bind(d, c)}

func _feed(d: Dictionary, c: String) -> bool:
	if c in _fed(d.id):
		return false
	_fed(d.id).append(c)
	_gem(d, c).rise(0.4)
	Sfx.play("lamp_on", -3.0)
	Events.tutorial_event.emit("light_door:gem")
	if is_open(d.def):
		_open(d)
	return true

func _gem(d: Dictionary, c: String) -> Node3D:
	var i: int = d.def.gate.find(c)
	var g := Glow.orb(light.COLORS[c], 0.24, 5.0)
	d.node.add_child(g)
	g.position = Vector3(_socket(d.def.gate.size(), i), 5.55, 0.66)
	d.gems[c] = g
	return g

## Cuenco del dintel para la luz `i` de `n`: los de en medio si pide pocas.
static func _socket(n: int, i: int) -> float:
	var use: Array = {1: [1], 2: [1, 2], 3: [0, 1, 2]}.get(n, [0, 1, 2, 3])
	return -1.65 + use[i] * 1.1

func _open(d: Dictionary) -> void:
	d.open = true
	Sfx.play("gate", 0.0, 0.7)
	world.camera_rig.shake = 0.5
	d.veil.visible = true
	d.veil.material_override.set_shader_parameter("on", 0.0)
	var tw: Tween = d.slab.create_tween()
	tw.tween_property(d.slab, "position:y", -5.0, 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): d.slab.visible = false)
	d.veil.create_tween().tween_property(d.veil.material_override, "shader_parameter/on", 1.0, 1.4).set_delay(0.8)
	for x in [-1.4, 0.0, 1.4]:
		world.add_child(Fx.burst(d.node.to_global(Vector3(x, 0.6, 0.6)), Color("b8a8d8"), 18))
	Events.tutorial_event.emit("light_door:open")

## Los pebeteros de una puerta resuelta arden para siempre.
func _burn(d: Dictionary) -> void:
	for s in [-1, 1]:
		var g := Glow.orb(GOLD, 0.3, 9.0)
		d.node.add_child(g)
		g.position = Vector3(s * 3.45, 1.85, 1.1)
		d.fires.append(g)

func interaction(pos: Vector3, facing: Vector3) -> Dictionary:
	if inside != null:
		return inside.interaction(pos, facing)
	var d := door_near(pos, 5.2)
	if d.is_empty():
		return {}
	var front: Vector3 = d.node.to_global(Vector3(0, 0, 0.9))
	if _flat(front, pos) > 3.6:
		return {}
	var a := {"dist": maxf(0.0, _flat(front, pos) - 1.4), "pos": front, "text": tr("lr_enter"), "extra": tr("lr_which").format({"n": d.n, "of": doors.size()})}
	if not d.open:
		a.text = tr("lr_shut")
		a.extra = lacks(d)
		a["no"] = tr("lr_need_lantern") if not light.has() else tr("lr_need").format({"x": lacks(d)})
		return a
	if not light.has():
		a["no"] = tr("lr_need_lantern")
		return a
	if is_solved(d.id):
		a.extra = tr("lr_done")
	return a.merged({"hold": float(cfg.enter), "act": enter.bind(d)})

## Luces que le faltan a una puerta, dichas en orden.
func lacks(d: Dictionary) -> String:
	return " + ".join(_wants(d).map(func(c): return tr("lr_c_" + c)))

# ------------------------------------------------------------------ entrar y salir
func enter(d: Dictionary) -> void:
	if inside != null:
		return
	_dim()
	Sfx.play("light_in", -6.0, 0.8)
	inside = Room.new()
	add_child(inside)
	inside.build(self, d.def)
	light.state["kept"] = light.flasks().duplicate()
	light.state.flasks = []
	light.goal = {}
	world.enter_interior(inside, inside.entrance())
	world.ambient_fx.visible = false
	world.player.facing = -inside.global_basis.z
	var cam: Node = world.camera_rig
	_dist = cam.distance_target
	cam.focus = inside.eye
	_frame(cam)
	cam.distance = cam.distance_target
	inside.tick(0.0)
	cam.snap()
	Events.toast.emit(tr("lr_verse_" + d.id), Color("d8ccff"))
	if inside.logic.reach > Room.Logic.REACH:
		Events.toast.emit(tr("lr_ally"), Color(0.7, 1.0, 0.85))
	Events.tutorial_event.emit("light_room:enter")

## Aleja la cámara hasta que la sala cabe entera por encima de la barra de abajo. Lo de cerca se ve
## más grande que lo de lejos, así que se prueba con la perspectiva de verdad.
func _frame(cam: Node) -> void:
	var view := get_viewport().get_visible_rect().size
	var p := deg_to_rad(-cam.pitch)
	var wide: float = view.x / view.y
	var lens := tan(deg_to_rad(cam.camera.fov) * 0.5)
	var half: Vector2 = inside.area.size * Room.CELL * 0.5
	var far := 34.0
	var ahead := 0.0
	while far < 82.0:
		far += 1.0
		# lo que hay que adelantar la vista para que el borde de abajo quede justo encima de la barra
		var t := lens * 0.6
		ahead = (half.y + 1.2) - far * t / (sin(p) + t * cos(p))
		var top := -half.y - ahead - 0.8
		var high := (-top * sin(p) + 2.4 * cos(p)) / ((far - top * cos(p) - 2.4 * sin(p)) * lens)
		var side := (half.x + 1.5) / ((far - (half.y - ahead) * cos(p)) * lens * wide)
		if high < 0.9 and side < 0.92:
			break
	inside.eye_z = ahead
	cam.distance_target = far

func leave() -> void:
	if inside == null:
		return
	_dim()
	var room := inside
	inside = null
	room.undress(world.day_cycle)
	var cam: Node = world.camera_rig
	cam.focus = null
	cam.distance_target = _dist
	cam.distance = _dist
	world.leave_interior()
	world.ambient_fx.visible = true
	light.state.flasks = light.state.get("kept", [])
	light.state.erase("kept")
	light.goal = {}
	room.queue_free()
	Sfx.play("light_out", -6.0, 0.8)
	Events.tutorial_event.emit("light_room:leave")
	if room.solved:
		_mark_next()

## Fundido corto para cambiar de sitio.
func _dim() -> void:
	if _veil == null:
		_veil = ColorRect.new()
		_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		world.hud.root.add_child(_veil)
	_veil.move_to_front()
	_veil.color = Color(0.05, 0.03, 0.12, 1.0)
	_veil.create_tween().tween_property(_veil, "color:a", 0.0, 0.8).set_delay(0.12)

# ------------------------------------------------------------------ premios
func won(room: Node3D) -> void:
	var def: Dictionary = room.def
	var first := not is_solved(def.id)
	Sfx.play("room_won", -1.0)
	if not first:
		return
	light.state.get_or_add("rooms", {})[def.id] = true
	var at: Vector3 = world.player.global_position + Vector3.UP * 2.0
	Game.add_item("titanium_coin", int(def.coins), at)
	for id in def.prize:
		Game.add_item(id, int(def.prize[id]), at + Vector3(0.9, 0.3, 0))
	for d in doors:
		if d.id == def.id:
			_burn(d)
	var here := doors.filter(func(d): return is_solved(d.id)).size()
	Game.note("room", {"room": def.id, "planet": world.planet_id, "moves": room.moves, "done": here})
	Events.tutorial_event.emit("light_room:won")
	if here == doors.size():
		Events.say.emit(Data.game.ai_name, tr("say_rooms_" + world.planet_id))
	if solved() >= int(cfg.more_flasks):
		Game.set_flag("light_rooms")

## La guía, cuando hace falta resolver salas: la puerta sin resolver más cercana de las que se pueden
## abrir ya; si no hay ninguna, la más cercana y la luz que le falta.
func guide_step(guide: RefCounted) -> Dictionary:
	if not light.has():
		return guide._objective({"t": "upgrade", "v": "lantern"}, 1)
	var left := doors.filter(func(d): return not is_solved(d.id))
	if left.is_empty():
		for def in cfg.rooms:
			if not is_solved(def.id) and Game.has_flag("planet_" + def.planet):
				return guide._planet(def.planet)
		return guide._story()
	var now := left.filter(_can_open)
	return _to_door(_nearest(now if not now.is_empty() else left), guide, {"note": tr("gd_note_rooms").format({"n": solved(), "m": int(cfg.more_flasks)})})

func _nearest(list: Array) -> Dictionary:
	var me: Vector3 = world.player.global_position
	return list.reduce(func(a, b): return a if _flat(a.pos, me) <= _flat(b.pos, me) else b) if not list.is_empty() else {}

## Lo que toca para entrar por una puerta: guardar una luz de las que le faltan, traerla, elegir su
## frasco, soltarla y pasar.
func _to_door(d: Dictionary, guide: RefCounted, more: Dictionary = {}) -> Dictionary:
	var step := {"pos": d.pos, "name": tr("lr_room"), "tall": 6.4, "size": 2.4}.merged(more)
	if d.open:
		return guide._step("room_in_" + d.id, "gd_room_in", {}, step.merged({"keys": "E"}))
	var want := _wants(d)
	var have: Array = light.flasks().filter(func(c): return c in want)
	if have.is_empty():
		if light.at_hand.get("color", "") in want and not light.at_hand.has("no"):
			return guide._step("key:light_store", "gd_light_store", {}, more.merged({"keys": "Z", "hint": tr("gd_h_light_store")}))
		var next: String = want.reduce(func(a, b): return a if Clock.hours_until([a]) <= Clock.hours_until([b]) else b)
		var soon := Clock.hours_until([next])
		if soon <= 0.0:      # es su hora, pero aquí no llega el cielo o no hay chispa cerca
			return guide._step("wait:sky", "", {}, more.merged({"text": light.at_hand.get("no", tr("li_no_sky")), "wait": true}))
		return guide._step("wait:light", "gd_room_need", {"x": tr("lr_c_" + next), "t": guide.clock(Clock.to_seconds(soon))}, more.merged({"wait": true, "hint": tr("gd_h_wait")}))
	var c: String = light.color() if light.color() in have else have[0]
	if c != light.color() and _flat(d.pos, world.player.global_position) < float(cfg.gem) - 0.5:
		var i: int = light.flasks().find(c)
		return guide._step("key:flask_%d" % (i + 1), "gd_light_pick", {"n": i + 1}, step.merged({"keys": str(i + 1)}))
	return guide._step("room_door_" + d.id, "gd_room_door", {"x": tr("lr_c_" + c)}, step.merged({"keys": "T"}))

func _wants(d: Dictionary) -> Array:
	return d.def.gate.filter(func(c): return not c in _fed(d.id))

## Práctica «door»: la primera puerta, con la luz que ya se lleva o que hay ahora mismo en el cielo.
## Dentro, los pasos los da la sala (room.gd).
func guide_practice(guide: RefCounted) -> Dictionary:
	var d := _ready_door()
	return _to_door(d, guide) if not d.is_empty() else {}

## La puerta sin resolver más cercana, si está a la vista y se puede abrir ya, o {}.
func _ready_door() -> Dictionary:
	var me: Vector3 = world.player.global_position
	return _nearest(known().filter(func(d): return not is_solved(d.id) and _flat(d.pos, me) < float(cfg.guide_near) and _can_open(d)))

## ¿Está abierta, o le sirve alguna luz de los frascos o la que hay ahora mismo en el cielo?
func _can_open(d: Dictionary) -> bool:
	var now: String = "" if light.at_hand.has("no") else light.at_hand.get("color", "")
	return d.open or _wants(d).any(func(c): return c == now or c in light.flasks())

## Cómo hace el jugador automático de las pruebas lo que dice la guía en una puerta y en su sala.
func bot_step(step: Dictionary, bot: Node) -> bool:
	if not step.sig.begins_with("room_"):
		return false
	var action: String = {"Z": "light_store", "T": "light_use", "E": "interact"}.get(step.keys, "")
	if inside == null:
		if bot._go(step.pos, 2.6):
			bot._key(action, 1.2)
	elif action != "" and step.sig != "room_out":      # la tecla solo se dice donde ya vale
		bot._key(action, 1.2)
	elif step.sig.ends_with("f"):
		bot._stick(step.pos - world.player.global_position)
	elif step.pos != null:
		var goal: int = inside.cell_of(step.pos)
		var by: bool = step.sig in ["room_out", "room_" + inside.def.id]      # basta con ponerse al lado
		var at := range(inside.logic.map.size()).filter(func(i): return i == goal or (by and Vector2(inside.logic.xy(i)).distance_to(inside.logic.xy(goal)) < 1.1))
		var way: Array = inside.logic.route(inside.cell_of(world.player.global_position), at, inside.opened)      # sin camino al pedestal, se queda pensando
		if way.size() > 1:
			bot._go(inside.to_global(inside.spot(way[1])), 0.3)
		elif way.size() == 1 and not world.player.target_act.is_empty():
			bot._key("interact", 1.2)
	return true

# ------------------------------------------------------------------ mapa y radar
func draw_map(map: Control) -> void:
	for d in known():
		var p: Vector2 = map._to_map(Vector2(d.pos.x, d.pos.z))
		_icon(map.overlay, p, 9.0, d)
		map.overlay.draw_string(UiTheme.font(), p + Vector2(13, 5), tr("lr_room"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("d8ccff"))

func draw_radar(hud: Node, at: Callable) -> void:
	if inside != null:
		inside.draw_radar(hud, at)
		return
	for d in known():
		_icon(hud.radar, at.call(d.pos), 5.5, d)

## Los dos soles entrelazados; dorados cuando la sala está resuelta.
func _icon(on: Control, p: Vector2, r: float, d: Dictionary) -> void:
	var done := is_solved(d.id)
	on.draw_circle(p, r * 1.25, Color(0.1, 0.07, 0.22, 0.85))
	on.draw_arc(p - Vector2(r * 0.34, 0), r * 0.62, 0, TAU, 20, GOLD if done else light.COLORS.blue, maxf(1.5, r * 0.2), true)
	on.draw_arc(p + Vector2(r * 0.34, 0), r * 0.62, 0, TAU, 20, GOLD if done else light.COLORS.pink, maxf(1.5, r * 0.2), true)

func check(cond: String) -> bool:
	match cond:
		"door": return inside == null and not door_near(world.player.global_position, 12.0).is_empty()
		"room": return inside != null
		"ready": return inside == null and light.has() and not _ready_door().is_empty()
	return false
