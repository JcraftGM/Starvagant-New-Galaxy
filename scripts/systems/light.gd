extends GameSystem
## Luz capturada (docs/mecanicas/light.md). Con la Linterna de cristal, RIKO guarda la luz del
## cielo en frascos y la suelta sobre lo que tiene delante: un cristal se abre fuera de hora, un
## panel trabaja de noche, una chispa se distrae… Cada luz hace una cosa distinta con cada cosa.
## Aquí están los frascos y lo que hacen; las salas de luz, en scripts/systems/light/.

const COLORS := {"blue": Color("6fb0ff"), "pink": Color("ff86d6"), "mixed": Color("c79bff"), "night": Color("5fe0c4")}
const Row := preload("res://scripts/ui/flasks_row.gd")
const Glow := preload("res://scripts/systems/light/glow.gd")
const Rooms := preload("res://scripts/systems/light/rooms.gd")
const Fx := preload("res://scripts/entities/fx.gd")

var goal := {}                 # lo que haría ahora la luz elegida: {what, pos, dist, text, …}
var lit := {}                  # id de instancia de un edificio -> {b, what, left, glow}
var ally: Node3D = null        # la chispa que acompaña a RIKO
var rooms: Node3D              # las salas de luz de este planeta
var _ally_left := 0.0
var _pools: Array = []         # luces en el suelo: {glow, zone, left, follow}
var _asked: Array = []         # cierres que han preguntado hace poco: {pos, colors, t}
var _log: Array = []           # luces soltadas hace poco: {color, pos, t}
var at_hand := {}              # de dónde se puede llenar un frasco ahora
var _filling := {}             # {slot, color, k} mientras se llena
var _shaft: Node3D = null
var _prey: Node = null         # chispa a la que se le está quitando la luz
var _twice := false            # esta cosecha la dobla la luz mezclada
var _look := 0.0
var _stream := 0.0
var _now := 0.0
var _row: Control

func provides() -> Array:
	return ["sun", "crop", "machine", "harvest"]

func setup() -> void:
	flasks()
	_row = Row.new()
	_row.light = self
	_row.visible = has()
	world.hud.status_box.add_child(_row)
	world.hud.status_box.move_child(_row, world.hud.power_row.get_index())
	world.hud.parts["flasks"] = _row
	world.hud.add_action("light_use", "flask", "T", "ui_light", has)
	rooms = Rooms.new()
	add_child(rooms)
	rooms.setup(self)

func sites(taken: Array) -> Array:
	return Rooms.places(self, taken)

## Cómo se consigue lo que abren las salas (los dos frascos de más).
func guide_objective(o: Dictionary, _left: int, guide: RefCounted) -> Dictionary:
	return rooms.guide_step(guide) if o.t == "unlock" and o.v == "light_rooms" else {}

# ------------------------------------------------------------------ los frascos
func has() -> bool:
	return Game.has_upgrade("lantern")

## Cuántos frascos lleva RIKO.
func count() -> int:
	return int(cfg.flasks_more if Game.has_upgrade("flasks") else cfg.flasks)

## Lo que hay en cada frasco: «blue», «pink», «mixed», «night» o "".
func flasks() -> Array:
	var list: Array = state.get_or_add("flasks", [])
	while list.size() < count():
		list.append("")
	state["sel"] = clampi(int(state.get("sel", 0)), 0, list.size() - 1)
	return list

## Luz del frasco elegido.
func color() -> String:
	return flasks()[int(state.sel)]

func select(i: int) -> void:
	if i >= flasks().size() or i == int(state.sel):
		return
	state["sel"] = i
	_look = 0.0
	Sfx.play("click", -14.0, 1.3)

## Frasco en el que entraría esta luz: el elegido, el primero vacío o, con el cielo encima, el
## elegido aunque esté lleno (se cambia una luz por otra). −1 si no cabe.
func slot_for(c: String, swap: bool) -> int:
	var list := flasks()
	if list[int(state.sel)] == "":
		return int(state.sel)
	var i := list.find("")
	if i >= 0:
		return i
	return int(state.sel) if swap and color() != c else -1

## Mete una luz sin más (la que vuelve de una sala). false si no cabe.
func put(c: String) -> bool:
	var i := slot_for(c, false)
	if i < 0:
		return false
	flasks()[i] = c
	_look = 0.0
	return true

func filling() -> float:
	return _filling.get("k", 0.0)

func filling_slot() -> int:
	return _filling.get("slot", -1)

func filling_color() -> String:
	return _filling.get("color", "")

## Aclaración junto a los frascos: qué se puede guardar aquí.
func tip() -> String:
	if at_hand.is_empty() or at_hand.has("no") or world.interior != null or not _filling.is_empty() or slot_for(at_hand.color, false) < 0:
		return ""
	return "Z · " + tr("li_take_" + at_hand.color)

func tip_color() -> Color:
	return COLORS.get(at_hand.get("color", ""), UiTheme.DIM).lerp(Color.WHITE, 0.25)

# ------------------------------------------------------------------ cada fotograma
func tick(delta: float) -> void:
	_now += delta
	_tick_lit(delta)
	_tick_pools(delta)
	_tick_ally(delta)
	rooms.tick(delta)
	var on := has()
	if on != _row.visible:
		_row.visible = on
		world.hud._refresh_action_bar()
	if not on:
		return
	_look -= delta
	if _look <= 0.0:
		_look = 0.1
		goal = aim(color()) if color() != "" else {}
		at_hand = source()
	_tick_fill()
	if _busy():
		return
	if world.player.acting.is_empty():
		if goal.has("text"):
			world.hud.also("T", goal.text, COLORS[color()])
		if world.interior != null and at_hand.has("color") and slot_for(at_hand.color, false) >= 0:
			var t := tr("li_take_" + at_hand.color)
			world.hud.also("Z", t.left(1).to_upper() + t.substr(1), COLORS[at_hand.color])
	for i in flasks().size():
		if Input.is_action_just_pressed("flask_%d" % (i + 1)):
			select(i)
	if Input.is_action_just_pressed("light_store"):
		store()
	elif Input.is_action_just_pressed("light_use"):
		use()

func _busy() -> bool:
	return world.player.input_locked or world.player.driving or world.hud.window != null or world.hud.build_ctrl.active

func _deny(text: String) -> void:
	Events.toast.emit(text, Color(1, 0.8, 0.5))
	Sfx.play("deny", -6.0)

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# ------------------------------------------------------------------ guardar (Z)
## De dónde sale la luz aquí: {color, pos, hold, swap, take} o {no: por qué no}.
func source() -> Dictionary:
	var p: Node = world.player
	var at: Vector3 = p.global_position
	if world.interior != null:
		return world.interior.light_source(at) if world.interior.has_method("light_source") else {"no": tr("li_no_sky")}
	var near: Node = null
	for s in _sparks(float(cfg.spark_reach)):
		if near == null or flat(s.global_position, at) < flat(near.global_position, at):
			near = s
	if near != null:
		return {"color": "night", "pos": near.global_position, "hold": float(cfg.spark_fill), "spark": near}
	if Clock.phase == "night":
		return {"no": tr("li_no_night")}
	if p._in_dark():
		return {"no": tr("li_no_sky")}
	return {"color": Clock.phase, "pos": at, "hold": float(cfg.fill), "swap": true}

func store() -> void:
	if not has() or not world.player.acting.is_empty():
		return
	var s := source()
	if s.has("no"):
		_deny(s.no)
		return
	var i := slot_for(s.color, s.get("swap", false))
	if i < 0:
		_deny(tr("li_full"))
		return
	_filling = {"slot": i, "color": s.color, "k": 0.0}
	_prey = s.get("spark")
	if _prey != null:
		_prey.set_process(false)
	elif s.get("swap", false):
		_shaft = Glow.shaft(COLORS[s.color]).rise()
		world.add_child(_shaft)
		_shaft.global_position = world.player.global_position
	Sfx.play("light_in", -6.0, 1.0 if s.hold > 1.0 else 1.5)
	world.player.start_act({"pos": s.pos, "hold": s.hold, "during": _pour_in.bind(s), "act": _keep.bind(s, i), "anim": "" if _prey == null else "usar_objeto"})
	if _prey == null:
		world.player.model.gesto("gesto_estirar", 1.0)

func _pour_in(delta: float, k: float, s: Dictionary) -> void:
	if _filling.is_empty():
		return
	_filling.k = k
	var hand: Vector3 = _hand()
	if _prey != null and is_instance_valid(_prey):
		_prey.global_position = _prey.global_position.lerp(hand + Vector3.UP * 0.4, 1.0 - exp(-delta * 5.0 * k * 2.0))
		_prey.model.scale = Vector3.ONE * (1.0 - 0.75 * k)
		_stream_to(delta, _prey.global_position, hand, COLORS[s.color])
	elif s.has("lamp"):
		_stream_to(delta, s.pos + Vector3.UP * 1.5, hand, COLORS[s.color])

func _keep(s: Dictionary, i: int) -> void:
	_filling = {}
	flasks()[i] = s.color
	_look = 0.0
	if _prey != null and is_instance_valid(_prey):
		if _prey.front != null:
			_prey.front.freed(_prey)
		Quests.on_event("chispa", "", 1)
		_prey.queue_free()
	_prey = null
	if s.has("take"):
		s.take.call()
	_end_shaft()
	world.add_child(Fx.burst(_hand(), COLORS[s.color], 18))
	world.player.model.destello(COLORS[s.color], 0.6, 0.4)
	Sfx.play("light_full", -5.0)
	Events.tutorial_event.emit("light_fill:" + s.color)
	Events.tutorial_event.emit("light_fill")

## Si RIKO se mueve antes de tiempo, la luz se queda donde estaba.
func _tick_fill() -> void:
	if _filling.is_empty() or not world.player.acting.is_empty():
		return
	_filling = {}
	if _prey != null and is_instance_valid(_prey):
		_prey.set_process(true)
		_prey.model.scale = Vector3.ONE
	_prey = null
	_end_shaft()

func _end_shaft() -> void:
	if _shaft != null:
		_shaft.fade(0.5)
		_shaft = null

func _hand() -> Vector3:
	return world.player.model.hueso_global("mano_d")

## Un hilo de luz de un sitio a otro mientras dura la acción.
func _stream_to(delta: float, from: Vector3, to: Vector3, c: Color) -> void:
	_stream -= delta
	if _stream <= 0.0:
		_stream = 0.07
		world.add_child(Fx.beam(from, to, Color(c.lerp(Color.WHITE, 0.35), 0.75)))

## Chispas a menos de `r` metros de RIKO que aún se pueden coger, también las pegadas.
func _sparks(r: float) -> Array:
	var at: Vector3 = world.player.global_position
	return world.creatures.get_children().filter(func(c): return c.get("kind") == "chispa" and not c.is_queued_for_deletion() \
		and c.act != "leave" and c.is_processing() and flat(c.global_position, at) < r)

# ------------------------------------------------------------------ soltar (T)
func use() -> void:
	if not has() or not world.player.acting.is_empty():
		return
	if color() == "":
		var i := _next_full()
		if i < 0:
			_deny(tr("lr_empty" if rooms.inside != null else "li_empty"))
			return
		select(i)
	var c := color()
	var g := aim(c)
	if g.has("no"):
		_deny(g.no)
		return
	if g.is_empty():
		_deny(tr("lr_no_reach") if rooms.inside != null else (tr("toast_not_inside") if world.interior != null else tr("li_none_" + c)))
		return
	world.player.start_act({"pos": g.pos, "hold": float(cfg.release), "during": _pour_out.bind(g, c), "act": _release.bind(g, c), "anim": "usar_objeto"})

func _next_full() -> int:
	var list := flasks()
	for k in list.size():
		var i := (int(state.sel) + k) % list.size()
		if list[i] != "":
			return i
	return -1

func _pour_out(delta: float, _k: float, g: Dictionary, c: String) -> void:
	if g.what in ["slow", "lure", "hide", "ally"]:
		return
	_stream_to(delta, _hand(), g.pos + Vector3.UP * g.get("up", 1.0), COLORS[c])

func _release(g: Dictionary, c: String) -> void:
	if g.has("give") and not g.give.call():
		return      # ya no hacía falta: la luz se queda en el frasco
	flasks()[int(state.sel)] = g.get("back", "")      # una lámpara encendida cambia su luz por esta
	var i := _next_full()
	if i >= 0:
		state["sel"] = i
	_look = 0.0
	_log.append({"color": c, "pos": world.player.global_position, "t": _now})
	if _log.size() > 12:
		_log.pop_front()
	Sfx.play("light_out", -4.0, _rng_pitch())
	match g.what:
		"open", "ripe", "tap", "double": _light_thing(g, c)
		"solar", "crop", "machine": _light_building(g, c)
		"charge": _charge(g, c)
		"slow", "lure", "hide": _light_ground(g, c)
		"ally": _call_ally(c)
	if not g.what in ["lamp", "gem"]:
		Game.note("light", {"color": c, "what": g.what})
	Events.tutorial_event.emit("light_use:" + g.what)
	Events.tutorial_event.emit("light_use")
	state["used"] = int(state.get("used", 0)) + 1

func _rng_pitch() -> float:
	return randf_range(0.95, 1.06)

# ------------------------------------------------------------------ a qué se le puede dar
## Lo que haría la luz `c` con lo que RIKO tiene delante, o {}. Gana lo que esté más cerca; si
## no hay nada, queda el efecto sobre las chispas.
func aim(c: String) -> Dictionary:
	if world.interior != null:
		return world.interior.light_goal(c) if world.interior.has_method("light_goal") else {}
	var best := {}
	for g in [rooms.aim(c), _aim_lock(c), _aim_thing(c), _aim_building(c)]:
		if not g.is_empty() and (best.is_empty() or g.dist < best.dist):
			best = g
	return best if not best.is_empty() else _aim_sparks(c)

func _goal(what: String, pos: Vector3, dist: float, x: String = "", more: Dictionary = {}) -> Dictionary:
	var g := {"what": what, "pos": pos, "dist": dist, "text": tr("li_go_" + what).format({"x": x, "n": int(cfg.charge), "s": int(cfg.burn)})}
	g.merge(more)
	return g

## ¿Está delante? Lo que RIKO toca vale aunque lo tenga a un lado.
func _ahead(p: Vector3) -> bool:
	var to: Vector3 = p - world.player.global_position
	to.y = 0.0
	return to.length() < 1.8 or to.normalized().dot(world.player.facing) > 0.1

## Primero, lo que RIKO cogería con E; si a eso no le hace nada, lo más cercano que sí.
func _aim_thing(c: String) -> Dictionary:
	var at: Vector3 = world.player.global_position
	var mine: Dictionary = world.player.target
	if not mine.is_empty() and mine.thing.alive and thing_effect(mine.thing.k, c) != "":
		return _thing_goal(mine, c, 0.0)
	var key: Vector2i = world.chunk_of(at)
	var best := {}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var ch: Chunk = world.chunks.get(key + Vector2i(dx, dz))
			if ch == null:
				continue
			for i in ch.things.size():
				var t: Dictionary = ch.things[i]
				if not t.alive or t.has("gone") or absf(t.p.x - at.x) > 8.0 or absf(t.p.z - at.z) > 8.0:
					continue
				if thing_effect(t.k, c) == "":
					continue
				var d: float = flat(t.p, at) - Kinds.collide_radius(t.k) * t.s
				if d < float(cfg.reach) and _ahead(t.p) and (best.is_empty() or d < best.dist):
					best = _thing_goal({"chunk": ch, "index": i, "thing": t}, c, d)
	return best

func _thing_goal(target: Dictionary, c: String, d: float) -> Dictionary:
	var t: Dictionary = target.thing
	return _goal(thing_effect(t.k, c), t.p, d, tr("thing_" + t.k), {"target": target})

## Qué le hace una luz a un tipo de cosa ahora mismo, o "".
func thing_effect(k: String, c: String) -> String:
	var kd := Kinds.get_kind(k)
	if c == "mixed":
		if float(kd.get("respawn", -1.0)) <= 0.0 or (Clock.phase == "mixed" and kd.get("double", "") == "mixed"):
			return ""
		return "double"
	if Kinds.opens(k, Clock.phase) or not Kinds.opens(k, c):
		return ""
	return {"blue": "open", "pink": "ripe", "night": "tap"}[c]

func _aim_building(c: String) -> Dictionary:
	var at: Vector3 = world.player.global_position
	var best := {}
	for b in world.colony.buildings:
		var d: float = flat(b.global_position, at) - b.radius
		if d > float(cfg.reach) or not _ahead(b.global_position) or (not best.is_empty() and d >= best.dist):
			continue
		var what := building_effect(b, c)
		if what != "" and lit.get(b.get_instance_id(), {}).get("what", "") != what:
			best = _goal(what, b.global_position, d, tr("bld_" + b.id), {"b": b, "up": b._top() * 0.8})
	return best

## Qué le hace una luz a un edificio, o "".
func building_effect(b: Node, c: String) -> String:
	match c:
		"blue": return "solar" if b.def.has("solar") and b.connected else ""
		"pink": return "crop" if b.id == "greenhouse" and Clock.phase != "pink" else ""
		"mixed": return "machine" if b.connected and float(b.def.get("power", 0.0)) < 0.0 and (b.def.has("station") or b.def.has("auto") or b.def.has("produce")) else ""
		"night": return "charge" if (b.id == "beacon" or (b.def.has("store") and b.connected)) and Game.power_stored < Game.power_capacity - 1.0 else ""
	return ""

func _aim_lock(c: String) -> Dictionary:
	_asked = _asked.filter(func(a): return _now - a.t < 1.5)
	var at: Vector3 = world.player.global_position
	for a in _asked:
		if c in a.colors and flat(a.pos, at) < float(cfg.lock_range) - 0.5 and not _given(a.pos, c):
			return _goal("lock", a.pos, flat(a.pos, at) - 4.0)
	return {}

func _aim_sparks(c: String) -> Dictionary:
	var at: Vector3 = world.player.global_position
	var ahead: Vector3 = at + world.player.facing * (6.0 if c == "pink" else 2.0)
	if c == "mixed":
		return _goal("ally", at, 90.0) if Clock.phase == "night" and ally == null else {}
	if _sparks(float(cfg.sparks_near)).is_empty():
		return {}
	return _goal({"blue": "slow", "pink": "lure", "night": "hide"}[c], ground(Vector2(ahead.x, ahead.z)), 90.0)

# ------------------------------------------------------------------ cierres de luz de otras mecánicas
## ¿Se han soltado aquí todas estas luces hace poco? Para que lo pregunte quien tenga un cierre
## (preguntarlo cada medio segundo mientras RIKO está cerca basta para que T lo ofrezca).
func open_lock(pos: Vector3, colors: Array) -> bool:
	_asked = _asked.filter(func(a): return a.pos.distance_to(pos) > 0.5)
	_asked.append({"pos": pos, "colors": colors, "t": _now})
	return colors.all(func(c): return _given(pos, c))

func _given(pos: Vector3, c: String) -> bool:
	return _log.any(func(l): return l.color == c and _now - l.t < float(cfg.lock_time) and flat(l.pos, pos) < float(cfg.lock_range))

# ------------------------------------------------------------------ qué hace cada una
func _light_thing(g: Dictionary, c: String) -> void:
	var t: Dictionary = g.target.thing
	if not t.alive:
		return
	var glow: Node3D = Glow.orb(COLORS[c], 0.5, 9.0)
	world.add_child(glow)
	glow.global_position = t.p + Vector3.UP * 1.2
	glow.fade(0.9)
	world.add_child(Fx.burst(t.p + Vector3.UP, COLORS[c], 30))
	world.add_child(Fx.ring(t.p + Vector3.UP * 0.4, COLORS[c], 4.0))
	_twice = g.what == "double" and Kinds.get_kind(t.k).get("double", "") != "mixed"
	world.harvest(g.target, 1.0, true, c)
	_twice = false

func _light_building(g: Dictionary, c: String) -> void:
	var b: Node = g.b
	if not is_instance_valid(b):
		return
	var id := b.get_instance_id()
	if lit.has(id):
		lit[id].glow.fade()
	var glow: Node3D = Glow.orb(COLORS[c], 0.26, 9.0).rise()
	b.add_child(glow)
	glow.position.y = b._top() + 0.9
	lit[id] = {"b": b, "what": g.what, "left": float(cfg.burn), "glow": glow, "color": c}
	world.add_child(Fx.ring(b.global_position + Vector3.UP * 0.5, COLORS[c], b.radius + 4.0))

func _charge(g: Dictionary, c: String) -> void:
	Game.power_stored = minf(Game.power_capacity, Game.power_stored + float(cfg.charge))
	if is_instance_valid(g.b):
		var top: Vector3 = g.b.global_position + Vector3.UP * (g.b._top() + 0.5)
		world.add_child(Fx.burst(top, COLORS[c], 26))
		var sky: Node = world.systems.get_system("sky")
		if sky != null:
			sky.float_text(top + Vector3.UP * 0.6, "+%d ⚡" % int(cfg.charge), COLORS[c])

func _light_ground(g: Dictionary, c: String) -> void:
	var r := float(cfg.zone)
	var time := float(cfg[g.what])
	var glow: Node3D = Glow.pool(COLORS[c], r if g.what != "hide" else 5.0).rise()
	world.add_child(glow)
	var at: Vector3 = g.pos if g.what != "hide" else world.player.global_position
	glow.global_position = at
	var sky: Node = world.systems.get_system("sky")
	var zone: Dictionary = sky.zone(g.what, at, r, time) if sky != null else {}
	_pools.append({"glow": glow, "zone": zone, "left": time, "follow": g.what == "hide"})
	world.add_child(Fx.ring(at + Vector3.UP * 0.5, COLORS[c], r))

func _call_ally(c: String) -> void:
	ally = Glow.orb(COLORS[c], 0.16, 13.0).rise(0.8)
	var m := MeshInstance3D.new()
	m.mesh = Models.mesh("creature_chispa", COLORS[c])
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ally.add_child(m)
	world.add_child(ally)
	ally.global_position = world.player.global_position + Vector3(0, 6, 0)
	_ally_left = float(cfg.ally)
	Sfx.play("chispa", -8.0, 1.4)

# ------------------------------------------------------------------ mientras duran
func _tick_lit(delta: float) -> void:
	for id in lit.keys():
		var l: Dictionary = lit[id]
		l.left -= delta
		if not is_instance_valid(l.b):
			lit.erase(id)
		elif l.left <= 0.0:
			l.glow.fade()
			lit.erase(id)
		else:
			l.glow.position.y = l.b._top() + 0.9 + sin(_now * 1.7) * 0.12

func _tick_pools(delta: float) -> void:
	for i in range(_pools.size() - 1, -1, -1):
		var p: Dictionary = _pools[i]
		p.left -= delta
		if p.follow:
			p.glow.global_position = world.player.global_position
			if not p.zone.is_empty():
				p.zone.pos = p.glow.global_position
		if p.left <= 0.0:
			p.glow.fade()
			_pools.remove_at(i)

func _tick_ally(delta: float) -> void:
	if ally == null:
		return
	_ally_left -= delta
	var me: Vector3 = world.player.global_position
	var a := _now * 1.5
	var want := me + Vector3(cos(a) * 1.5, 2.5 + sin(_now * 2.3) * 0.25, sin(a) * 1.5)
	var was := ally.global_position
	ally.global_position = was.lerp(want, 1.0 - exp(-delta * 4.0))
	var d := ally.global_position - was
	if Vector2(d.x, d.z).length() > 0.005:
		ally.get_child(-1).rotation.y = atan2(-d.z, d.x)
	if _ally_left <= 0.0 or Clock.phase == "blue":
		ally.fade(1.2)
		ally = null

# ------------------------------------------------------------------ respuestas al juego
## La chispa que acompaña a RIKO mantiene lejos a las demás, y las puertas de las salas resueltas.
func lights(pos: Vector3) -> bool:
	return (ally != null and flat(ally.global_position, pos) < float(cfg.ally_range)) or (rooms != null and rooms.lights(pos))

func interaction(pos: Vector3, facing: Vector3) -> Dictionary:
	return rooms.interaction(pos, facing)

func draw_map(map: Control) -> void:
	rooms.draw_map(map)

func map_legend() -> Array:
	return [[Color("b8a8ff"), "lr_room"]] if not rooms.known().is_empty() else []

func draw_radar(hud: Node, at: Callable) -> void:
	rooms.draw_radar(hud, at)

func add(what: String, who: Variant) -> float:
	return 1.0 if what == "sun" and _is_lit(who, "solar") else 0.0

func mult(what: String, who: Variant) -> float:
	match what:
		"crop": return float(cfg.crop) if Clock.phase != "pink" and _is_lit(who, "crop") else 1.0
		"machine": return float(cfg.machine) if _is_lit(who, "machine") else 1.0
		"harvest": return 2.0 if _twice and who.by_player else 1.0
	return 1.0

func _is_lit(b: Variant, what: String) -> bool:
	return b is Node and lit.get(b.get_instance_id(), {}).get("what", "") == what

func building_status(b: Node) -> String:
	return "%d s" % int(ceil(lit[b.get_instance_id()].left)) if lit.has(b.get_instance_id()) else ""

# ------------------------------------------------------------------ guía y lecciones
## Prácticas: «flask» (llenar el primer frasco), «release» (soltar una luz sobre algo a lo que le
## haga falta ahora) y «door» (abrir una puerta de luz, entrar y dar luz a una lámpara).
func guide_practice(what: String, guide: RefCounted) -> Dictionary:
	if what == "door":
		return rooms.guide_practice(guide)
	if what == "flask":
		if at_hand.has("no"):
			return guide._step("wait:sky", "", {}, {"text": at_hand.no, "wait": true})
		return guide._step("key:light_store", "gd_light_store", {}, {"keys": "Z", "hint": tr("gd_h_light_store")})
	var t := useful()
	if t.is_empty():
		return {}
	if color() != t.color:
		var i := flasks().find(t.color)
		return guide._step("key:flask_%d" % (i + 1), "gd_light_pick", {"n": i + 1}, {"keys": str(i + 1)})
	var mark := {"pos": t.pos, "name": t.name, "size": t.size, "hint": tr("gd_h_light_use")}
	if goal.get("what", "") != t.what:
		return guide._step("light:go", "gd_light_go", {"x": t.x}, mark)
	return guide._step("key:light_use", "gd_light_use", {"x": t.x}, mark.merged({"keys": "T", "action": "light_use"}))

## Lo más cercano a lo que hoy le serviría alguna luz de los frascos, a menos de `guide_near`
## metros: {color, what, pos, x: nombre con artículo, name, size}, o {}. Un panel solo cuenta si
## el sol no le llega ya.
func useful() -> Dictionary:
	if not has() or world.interior != null:
		return {}
	var guide: RefCounted = world.hud.tutorial.guide
	var me: Vector3 = world.player.global_position
	var best := {}
	var bd: float = cfg.guide_near
	var tried := {}
	for c: String in flasks():
		if c == "" or tried.has(c):
			continue
		tried[c] = true
		var kinds: Array = guide.natives(world.planet_id).filter(func(k): return thing_effect(k, c) != "")
		var t: Dictionary = guide._nearest(kinds) if not kinds.is_empty() else {}
		if not t.is_empty() and flat(t.p, me) < bd:
			bd = flat(t.p, me)
			best = {"color": c, "what": thing_effect(t.k, c), "pos": t.p, "x": guide._a("thing_" + t.k), "name": tr("thing_" + t.k), "size": maxf(Kinds.collide_radius(t.k) * t.s, 0.6)}
		for b in world.colony.buildings:
			var what := building_effect(b, c)
			if what == "" or lit.has(b.get_instance_id()) or flat(b.global_position, me) >= bd or (what == "solar" and Clock.solar_factor() > 0.4):
				continue
			bd = flat(b.global_position, me)
			best = {"color": c, "what": what, "pos": b.global_position, "x": guide._a("bld_" + b.id), "name": tr("bld_" + b.id), "size": b.radius}
	return best

func bot_step(step: Dictionary, bot: Node) -> bool:
	if step.sig == "light:go":
		bot._go(step.pos, step.size + 0.8)
		return true
	return rooms.bot_step(step, bot)

func check(cond: String) -> bool:
	match cond:
		"useful": return not useful().is_empty()
		"has": return has()
		"full": return has() and flasks().any(func(c): return c != "")
		"used": return int(state.get("used", 0)) > 0
		"goal": return has() and goal.has("text")
		"source": return has() and not at_hand.is_empty() and not at_hand.has("no")
		"spark": return has() and at_hand.has("spark")
	return rooms.check(cond)
