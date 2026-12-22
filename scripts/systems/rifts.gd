extends GameSystem
## Grietas de la Convergencia: cuando coinciden los dos soles, el cielo se rasga sobre una de las
## cicatrices que los urianos dejaron en el planeta. Aquí está lo de fuera (dónde, cuándo y el
## premio); lo de dentro, en scripts/rifts/. Los números, en data/systems/rifts.json; las salas,
## en data/systems/rift_rooms.json. Cómo funciona y cómo cambiarlo: docs/mecanicas/rifts.md.

const Art := preload("res://scripts/rifts/rift_art.gd")
const Place := preload("res://scripts/rifts/rift_place.gd")
const RiftHud := preload("res://scripts/rifts/rift_hud.gd")
const MAP_COLOR := Color("ff8ae0")
const LATELY := 8                      # salas recientes que no se repiten

var inside: Node3D = null               # la grieta por dentro, mientras RIKO está en ella
var spot := Vector2.INF                # dónde está abierta, o INF
var _tear: Node3D = null
var _tear_open := 0.0
var _scars := {}                       # clave -> nodo con las piedras
var _stones: Array[Vector3] = []       # piedras de la cicatriz más cercana (x, z, radio)
var _closing := false                  # se acabó la Convergencia con RIKO dentro
var _hud: Control
var _look := 0.0
var _filling := false                  # la guía manda a cargar antes de entrar

func provides() -> Array:
	return ["move_speed"]

func setup() -> void:
	_hud = RiftHud.new()
	_hud.sys = self
	world.hud.status_box.add_child(_hud)
	# Si se cerró el juego dentro de una grieta, lo que tocaba espera aquí
	var due: Dictionary = here.get("due", {})
	here.erase("due")
	if not due.is_empty():
		_pay(due)
		Events.toast.emit(tr("rift_due"), Art.GOLD)

# ------------------------------------------------------------------ sitios
## Las cicatrices: una por cada cuadro del planeta, en suelo seco y llano, para que siempre haya
## alguna a menos de `near` metros. Se eligen una vez y se guardan con la partida.
func sites(taken: Array) -> Array:
	var o: Dictionary = cfg.open
	var known: Dictionary = here.get_or_add("sites", {})
	if known.is_empty():
		var g := rng(1)
		var houses: Array = Game.planet_state().buildings.map(func(b): return Vector2(b.x, b.z))
		var edge: float = world.gen.half - float(o.edge)
		var n := maxi(1, ceili(edge * 2.0 / float(o.cell)))
		var side := edge * 2.0 / n
		for j in n:
			for i in n:
				var c := Vector2(-edge + (i + 0.5) * side, -edge + (j + 0.5) * side)
				var best := Vector2.INF
				var score := INF
				for k in 14:
					var p := c + Vector2(g.randf_range(-1, 1), g.randf_range(-1, 1)) * float(o.jitter)
					var s := _rough(p) + p.distance_to(c) * 0.01
					if s < score and taken.all(func(q): return p.distance_to(q) > 26.0) and houses.all(func(q): return p.distance_to(q) > float(o.clear) + 14.0):
						score = s
						best = p
				if best != Vector2.INF and score < 20.0:
					known["%d_%d" % [i, j]] = [best.x, best.y]
	var out := []
	for key in known:
		out.append({"id": key, "pos": Vector2(known[key][0], known[key][1]), "r": float(o.clear), "flat": false, "bare": float(o.clear) * 0.8})
	return out

## Lo mal que está un sitio: desnivel en metros, y mucho más si hay agua o lava.
func _rough(p: Vector2) -> float:
	var h: float = world.gen.height(p.x, p.y)
	var s := 0.0 if h > world.gen.water + 0.8 else 50.0
	for i in 6:
		var q := p + Vector2.from_angle(i * TAU / 6.0) * 5.0
		var e: float = world.gen.height(q.x, q.y)
		s += absf(e - h) * 0.6 + (0.0 if e > world.gen.water + 0.4 else 8.0)
	return s

func _mine() -> Array:
	return world.sites.filter(func(e): return e.sys == id)

func _me() -> Vector2:
	var f: Node3D = world.vehicle if world.vehicle != null and world.player.driving else world.player
	return Vector2(f.global_position.x, f.global_position.z)

# ------------------------------------------------------------------ cuándo se abre
## ¿Ya sabe el jugador lo básico? La primera grieta espera a que acaben los primeros pasos.
func unlocked() -> bool:
	if cfg.open.after != "act1" or Game.guide_state.get("act1", false):
		return true
	var p := Quests.act1_progress()
	return p[0] >= p[1]

func convergence_events() -> Array:
	if not unlocked() or int(here.get("day", -1)) == Clock.day or _mine().is_empty():
		return []
	# La primera es segura; después entra en el sorteo del día con lo que ofrecen las demás
	var weight := float(cfg.open.weight if int(state.get("runs", 0)) > 0 else cfg.open.first_weight)
	return [{"id": "rift", "weight": weight, "begin": begin, "end": end}]

func is_open() -> bool:
	return spot != Vector2.INF

## Se abre la grieta de hoy. Llamarla dos veces no hace nada.
func begin() -> void:
	if is_open() or inside != null or int(here.get("day", -1)) == Clock.day or not unlocked():
		return
	var me := _me() if world.interior == null else Vector2(world._outside.x, world._outside.z)
	var all := _mine()
	if all.is_empty():
		return
	all.sort_custom(func(a, b): return a.pos.distance_to(me) < b.pos.distance_to(me))
	var near := all.filter(func(e): return e.pos.distance_to(me) < float(cfg.open.near) and e.id != here.get("last", ""))
	var pick: Dictionary = near[rng(Clock.day * 31 + 7).randi() % near.size()] if not near.is_empty() else all[0]
	here["last"] = pick.id
	spot = pick.pos
	_closing = false
	_tear = Node3D.new()
	_tear.position = ground(spot)
	add_child(_tear)
	var t := Art.tear(8.5)
	t.position.y = 4.9
	_tear.add_child(t)
	_tear.set_meta("tear", t)
	for c in [[Art.BLUE, -2.6], [Art.PINK, 2.6]]:
		var l := OmniLight3D.new()
		l.light_color = c[0]
		l.position = Vector3(c[1] * 0.7, 3.2, -c[1] * 0.7)
		l.omni_range = 13.0
		l.light_energy = 3.0
		_tear.add_child(l)
	_tear_open = 0.0
	Sfx.play("rift_open", 0.0)
	world.camera_rig.shake = 0.8
	Events.say.emit(Data.game.ai_name, tr("say_rift_first" if int(state.get("runs", 0)) == 0 else "say_rift_open"))
	Events.toast.emit(tr("rift_open").format({"m": _dist()}), MAP_COLOR)
	Events.tutorial_event.emit("rift:open")

## Se separan los soles: la grieta se cierra, salvo que RIKO esté dentro.
func end() -> void:
	if inside != null:
		_closing = true
	elif is_open():
		Events.toast.emit(tr("rift_gone"), Color(0.75, 0.75, 0.9))
		_close()

func _close() -> void:
	spot = Vector2.INF
	if _tear == null:
		return
	var t := _tear
	_tear = null
	var m: ShaderMaterial = t.get_meta("tear").material_override
	var tw := t.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("open", v), 1.0, 0.0, 0.8)
	tw.tween_callback(t.queue_free)

func _dist() -> int:
	return roundi(_me().distance_to(spot))

## Segundos que faltan para que se cierre.
func left() -> float:
	return Clock.to_seconds(Clock.hours_left(["mixed"]))

# ------------------------------------------------------------------ cada instante
func tick(delta: float) -> void:
	# Sin «El cielo manda», la grieta se abre sola en cada Convergencia
	if world.systems.get_system("sky") == null:
		if Clock.phase == "mixed":
			begin()
		elif is_open() and not _closing:
			end()
	if _tear != null and _tear_open < 1.0:
		_tear_open = minf(1.0, _tear_open + delta * 0.7)
		_tear.get_meta("tear").material_override.set_shader_parameter("open", ease(_tear_open, 0.35))
	if inside != null:
		inside.tick(delta)
		return
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		_dress_scars()
	_bump()

## Pone las piedras de las cicatrices cercanas y quita las que quedan lejos.
func _dress_scars() -> void:
	var me := _me()
	_stones.clear()
	for e in _mine():
		var d: float = e.pos.distance_to(me)
		if d < 170.0 and not _scars.has(e.id):
			_scars[e.id] = _scar(e)
		elif d > 210.0 and _scars.has(e.id):
			_scars[e.id].queue_free()
			_scars.erase(e.id)
		if d < 16.0:
			for n in _scars[e.id].get_children():
				_stones.append(Vector3(n.global_position.x, n.global_position.z, 0.95 * n.scale.x))

func _scar(e: Dictionary) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var g := rng(hash(e.id))
	var turn := g.randf() * TAU
	for i in 7:
		var a := turn + i * TAU / 7.0
		var m := Art.model("rift_scar_%d" % (i % 3))
		m.scale = Vector3.ONE * g.randf_range(0.85, 1.25)
		var p: Vector2 = e.pos + Vector2(cos(a), sin(a)) * 5.4
		m.position = ground(p, -0.15)
		m.rotation.y = -a - PI * 0.5
		root.add_child(m)
	return root

## RIKO no atraviesa las piedras.
func _bump() -> void:
	if world.player.driving:
		return
	var pl: Node3D = world.player
	for s in _stones:
		var d := Vector2(pl.global_position.x - s.x, pl.global_position.z - s.y)
		var r: float = s.z + pl.RADIUS
		if d.length_squared() < r * r and d.length_squared() > 0.0001:
			d = d.normalized() * r
			pl.global_position = Vector3(s.x + d.x, world.height_at(s.x + d.x, s.y + d.y), s.y + d.y)

func mult(_what: String, _who: Variant) -> float:
	# Pies de plomo: correr no sirve de nada
	if inside != null and inside.pact == "lead" and Input.is_action_pressed("sprint"):
		return world.player.speed / world.player.sprint_speed
	return 1.0

# ------------------------------------------------------------------ entrar y salir
func enter() -> void:
	if inside != null or not is_open():
		return
	Sfx.play("rift_open", -4.0, 1.2)
	inside = Place.new()
	add_child(inside)
	inside.build(self, hash([world.gen.seed_value, Clock.day, Game.planet_id, int(state.get("runs", 0))]))
	state["runs"] = int(state.get("runs", 0)) + 1
	here["day"] = Clock.day
	world.enter_interior(inside, inside.entrance())
	world.ambient_fx.visible = false
	_hud.veil()
	Events.toast.emit(tr("rift_in"), Art.DEPTH[0])
	Events.tutorial_event.emit("rift:enter")

## RIKO vuelve afuera: por su pie, con todo; si cae, con la parte que diga `fall.keep`.
func come_back(fell: bool) -> void:
	var p := inside
	var got: Dictionary = p.bag(p.keep_share() if fell else 1.0)
	inside = null
	p.undress(world.day_cycle)
	if not p.carried.is_empty():
		p.carried.node.queue_free()
	world.leave_interior()
	world.ambient_fx.visible = true
	_hud.veil()
	p.queue_free()
	if fell:
		Game.battery = maxf(Game.battery, float(cfg.fall.battery))
		Events.energy_changed.emit(Game.battery, Game.battery_max)
		world.player.model.actuar("caer")
		Sfx.play("rift_fall", -1.0)
		world.camera_rig.shake = 1.5
	_pay(got)
	state["best"] = maxi(int(state.get("best", 0)), p.opened)
	Game.note("rift", {"depth": p.stage, "rooms": p.opened, "loot": got, "fell": fell, "pact": p.pact, "bottom": p.heard})
	var line := "say_rift_out"
	if fell:
		line = "say_rift_fell" if not got.is_empty() else "say_rift_fell_empty"
	elif p.opened == 0:
		line = "say_rift_back"
	elif p.heard:
		line = "say_rift_bottom"
	Events.say.emit(Data.game.ai_name, tr(line))
	if fell:
		Events.tutorial_event.emit("rift:fall")
	else:
		Events.tutorial_event.emit("rift:leave")
	if p.opened == 0 and not fell and not _closing:
		here.erase("day")      # se ha asomado y ha vuelto: mientras siga abierta, puede entrar otra vez
	else:
		_close()

func _pay(got: Dictionary) -> void:
	for k in got:
		Game.add_item(k, int(got[k]), world.player.global_position + Vector3.UP * 2.0, true)

## Al guardar dentro se apunta lo que tocaría si RIKO saliera ahora: todo en un Remanso y, a
## medio tramo, lo mismo que si cayera.
func save() -> void:
	if inside == null:
		return
	here["due"] = inside.bag(1.0 if inside.at_stop else inside.keep_share())

# ------------------------------------------------------------------ lo que pasa dentro
func on_stop(i: int) -> void:
	Sfx.play("done", -6.0, 0.9)
	if i == 4:
		Events.toast.emit(tr("rift_at_bottom"), Art.GOLD)
	else:
		Events.toast.emit(tr("rift_rest").format({"n": i}), Art.DEPTH[i])
		if i == int(cfg.pacts.at):
			Events.say.emit(Data.game.ai_name, tr("say_rift_pact"))
	Events.tutorial_event.emit("rift:rest:%d" % i)

func on_room(q: Node3D) -> void:
	Events.tutorial_event.emit("rift:room:%s" % q.def.kind)

func on_loot(_got: Dictionary) -> void:
	_hud.pulse()

func on_pact(pid: String) -> void:
	Events.toast.emit(tr("rift_pact_done").format({"x": tr("pact_" + pid)}), Art.GOLD)
	Events.tutorial_event.emit("rift:pact:%s" % pid)

## Al fondo: un recuerdo de la travesía uriana, el siguiente que falte por oír.
func on_bottom() -> void:
	var n := int(state.get("memories", 0))
	var i := mini(n, int(cfg.memories) - 1)
	if n < int(cfg.memories):
		state["memories"] = n + 1
	else:
		i = randi() % int(cfg.memories)
	Events.say.emit(tr("speaker_echo"), tr("rift_mem_%d" % (i + 1)))
	Events.tutorial_event.emit("rift:bottom")

## Salas vistas hace poco, para no repetirlas de una grieta a la siguiente.
func seen_lately(rid: String) -> bool:
	return rid in state.get("lately", [])

func saw_room(rid: String) -> void:
	var l: Array = state.get_or_add("lately", [])
	l.append(rid)
	while l.size() > LATELY:
		l.pop_front()

# ------------------------------------------------------------------ tecla E, mapa y radar
func interaction(pos: Vector3, facing: Vector3) -> Dictionary:
	if inside != null:
		return inside.interaction(pos, facing)
	if not is_open():
		return {}
	var d := Vector2(pos.x, pos.z).distance_to(spot)
	if d > 4.0:
		return {}
	return {"dist": maxf(0.0, d - 1.2), "text": tr("rift_enter"), "act": enter, "hold": cfg.hold.enter, "pos": ground(spot),
		"extra": tr("rift_enter_note").format({"n": int(Game.battery)})}

func draw_map(map: Control) -> void:
	if not is_open():
		return
	var p: Vector2 = map._to_map(spot)
	var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
	map.overlay.draw_arc(p, 9.0 + 3.0 * k, 0.0, TAU, 28, Color(MAP_COLOR, 0.9 - 0.5 * k), 2.0, true)
	map.overlay.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -9), p + Vector2(3.5, 0), p + Vector2(0, 9), p + Vector2(-3.5, 0)]), MAP_COLOR)
	map.overlay.draw_string(UiTheme.font(), p + Vector2(14, 5), tr("rift_name"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MAP_COLOR)

func map_legend() -> Array:
	return [[MAP_COLOR, "rift_name"]] if is_open() else []

func draw_radar(hud: Node, at: Callable) -> void:
	var c := MAP_COLOR
	var p := Vector2.ZERO
	if inside != null:
		var to: Dictionary = inside._stops[mini(inside.stage + 1, 4)] if not inside.at_stop else inside._stops[inside.stage]
		p = at.call(inside.world_pt(to.at, to.y))
		c = Art.DEPTH[inside.stage]
	elif is_open():
		p = at.call(ground(spot))
	else:
		return
	var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)
	hud.radar.draw_circle(p, 4.0 + 2.0 * k, Color(c, 0.55 + 0.45 * k))

## La baliza guarda los recuerdos oídos, para volver a leerlos.
func station_section(panel: Control, b: Node) -> void:
	var n := int(state.get("memories", 0))
	if b.id != "beacon" or n == 0:
		return
	panel.body.add_child(UiTheme.title("%s  %d/%d" % [tr("rift_memories"), n, int(cfg.memories)], 18, Art.GOLD))
	for i in n:
		panel.body.add_child(UiTheme.wrap("%d. %s" % [i + 1, tr("rift_mem_%d" % (i + 1))], 14, UiTheme.TEXT, 560.0))

# ------------------------------------------------------------------ lecciones y guía
## Práctica «rift»: llegar a la primera grieta y, dentro, hasta el primer Remanso. Dentro se gasta
## batería a cada paso, así que con poca y con tiempo de sobra se carga antes.
func guide_practice(_what: String, guide: RefCounted) -> Dictionary:
	if inside != null:
		return inside.guide_step(guide)
	if not is_open():
		return {}
	_filling = Game.battery < Game.battery_max * (0.95 if _filling else 0.6) and left() > 75.0
	if _filling:
		var s: Dictionary = guide.recharge()
		if not s.is_empty():
			s["note"] = tr("gd_note_rift")
			return s
	return guide._step("act:rift", "gd_rift_go", {}, {"pos": ground(spot), "keys": "E", "name": tr("rift_name"), "size": 2.4, "tall": 9.0, "hint": tr("gd_h_rift")})

func check(cond: String) -> bool:
	match cond.get_slice(":", 0):
		"open": return is_open() and inside == null
		"near": return is_open() and inside == null and _dist() < 30
		"inside": return inside != null
		"room": return inside != null and inside.room != null and not inside.at_stop
		"rest": return inside != null and inside.at_stop and inside.stage > 0
		"altar": return inside != null and inside.at_stop and inside.stage == int(cfg.pacts.at) and inside.pact == ""
	return false
