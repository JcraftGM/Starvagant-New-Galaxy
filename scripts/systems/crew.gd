extends GameSystem
## Tripulación: un robot sale de la colonia con RIKO (dos a partir de NÁCAR), obedece a lo que se
## le señala y hace en el mundo algo que nadie más sabe hacer. Aquí están quién va, qué orden
## tiene, cómo se mueve y su talento de campo. Lo demás, en scripts/systems/crew/:
##   spots.gd   los sitios que abre cada talento (y RIKO a solas, más despacio o por menos)
##   talk.gd    qué dicen: hechos recientes, parejas y peticiones
## y la interfaz, en scripts/ui/crew_*.gd. Cómo se juega: docs/mecanicas/crew.md.

const Spots := preload("res://scripts/systems/crew/spots.gd")
const Talk := preload("res://scripts/systems/crew/talk.gd")
const Wheel := preload("res://scripts/ui/crew_wheel.gd")
const Row := preload("res://scripts/ui/crew_row.gd")
const Bubble := preload("res://scripts/ui/speech_bubble.gd")
const Fx := preload("res://scripts/entities/fx.gd")
const CompanionScript := preload("res://scripts/entities/companion.gd")
const ORDERS := ["follow", "work", "wait", "home"]      # las cuatro de la rueda
const SIGHT := 13.0           # metros a los que se puede señalar algo sin que se salga de la pantalla

var spots: Node3D
var talk: Node
var wheel: Control
var jobs := {}                 # robot -> lo que está haciendo ahora mismo (ver _job)
var calm := {}                 # chispa -> vuelta que le toca alrededor de LIRA
var _lamp: OmniLight3D         # la luz de VIGÍA
var _press := -1.0             # segundos con el botón derecho pulsado, o -1
var _press_at := Vector2.ZERO
var _press_robot := ""
var _look := 0.0
var _flag: Node3D              # marca del último sitio señalado
var _seats: Array = []
var _last_pos := {}            # robot -> cuándo salió y lo lejos que ha llegado
var _pair_of := {}

func provides() -> Array:
	return ["crew", "price_buy", "price_sell"]

func setup() -> void:
	for i in 2:
		for p in cfg["pairs" if i == 0 else "clashes"]:
			_pair_of.get_or_add(p[0], []).append([p[1], i == 0])
			_pair_of.get_or_add(p[1], []).append([p[0], i == 0])
	talk = Talk.new()
	talk.crew = self
	add_child(talk)
	spots.build()
	wheel = Wheel.new()
	wheel.crew = self
	world.hud.root.add_child(wheel)
	world.hud.root.move_child(wheel, world.hud.backdrop.get_index())
	var row := Row.new()
	row.crew = self
	world.hud.status_box.add_child(row)
	world.player.harvested.connect(_on_harvested)
	Events.part_found.connect(_on_part)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("ffe2c4")
	_lamp.omni_range = cfg.talents.vigia.light
	_lamp.omni_attenuation = 0.8
	_lamp.light_energy = 0.0
	add_child(_lamp)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/objetos_original.json"))
	_seats = data.vehiculos.rover.asientos
	# Los que iban con RIKO aparecen a su lado; los que se quedaron trabajando, donde estaban.
	var orders: Dictionary = state.get_or_add("orders", {})
	for rid in party():
		var o: Dictionary = orders.get(rid, {})
		var node := robot(rid)
		if o.get("planet", "") == world.planet_id and o.get("o", "") in ["wait", "work"]:
			jobs[rid] = {"o": o.o, "p": ground(Vector2(o.p[0], o.p[1]))}
			node.place(jobs[rid].p, world)
		else:
			_beside(node)

func save() -> void:
	var orders := {}
	for rid in party():
		var j := job(rid)
		if j.o in ["wait", "work"]:
			orders[rid] = {"o": j.o, "p": [j.p.x, j.p.z], "planet": world.planet_id}
	state["orders"] = orders
	spots.save()

func tick(delta: float) -> void:
	_enforce()
	_input_tick(delta)
	_calm_tick(delta)
	_lamp_tick(delta)
	spots.tick(delta)
	talk.tick(delta)
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		if with_riko("pixel"):
			_scout()

# ------------------------------------------------------------------ quién va
## Robots que van con RIKO, en el orden en que se apuntaron a la tripulación.
func party() -> Array:
	return Game.companions.filter(func(c): return c.get("duty", "") == "follow").map(func(c): return c.id)

func slots() -> int:
	var n := 1
	for s in cfg.slots:
		if Game.has_flag(s[0]):
			n = int(s[1])
	return n

func robot(rid: String) -> Node:
	return world.companion_node(rid)

## ¿Va con RIKO y está cerca para usar su talento?
func with_riko(rid: String, range_m: float = 40.0) -> bool:
	var n := robot(rid)
	return n != null and n.duty() == "follow" and flat(n.global_position, world.player.global_position) < range_m

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func can_join(rid: String) -> bool:
	return Game.duty(rid) == "" and not Game.companion(rid).is_empty() and party().size() < slots()

## «Ven conmigo». Si no queda sitio, el más antiguo le deja el suyo cuando `swap`.
func join(rid: String, swap: bool = false) -> bool:
	if swap and Game.duty(rid) == "" and party().size() >= slots():
		leave(party()[0])
	if not can_join(rid):
		return false
	jobs.erase(rid)
	Game.set_duty(rid, "follow")
	_last_pos[rid] = {"at": Game.abs_hours(), "secs": 0.0, "far": 0.0}
	var n := robot(rid)
	n.mode = "idle"
	n.target = {}
	n.visible = true
	n.away_t = 0.0
	say(rid, "rob_%s_come" % rid)
	Sfx.play("robot_voice_%d" % n.info.voice, -4.0)
	Events.tutorial_event.emit("crew_join:" + rid)
	return true

## «Vuelve»: se queda en la colonia con la tarea que tenía.
func leave(rid: String) -> void:
	if Game.duty(rid) != "follow":
		return
	var out: Dictionary = _last_pos.get(rid, {})
	jobs.erase(rid)
	var n := robot(rid)
	n.mode = "idle"
	n.target = {}
	if rid == "lira":
		_free_all()
	Game.set_duty(rid, "")
	if out.get("secs", 0.0) > cfg.follow.trip_secs and out.get("far", 0.0) > cfg.follow.trip_far:
		Game.note("trip", {"robot": rid, "far": int(out.far)})
	_last_pos.erase(rid)
	Events.tutorial_event.emit("crew_home:" + rid)

## Si hay más de los que caben (al recuperar un encargo tras la canción, por ejemplo), el último
## vuelve a la colonia.
func _enforce() -> void:
	var p := party()
	if p.size() > slots():
		leave(p[-1])

# ------------------------------------------------------------------ órdenes
## Lo que hace un robot ahora: {o, p, spot, thing…}. Sin nada, sigue a RIKO.
##   follow   va con él                 go      camina hasta p y espera allí
##   wait     espera en p               fetch   recoge `thing` y vuelve
##   work     recoge alrededor de p     spot    usa su talento en un sitio (spots.gd)
func job(rid: String) -> Dictionary:
	return jobs.get(rid, {"o": "follow"})

func _job(rid: String, j: Dictionary) -> void:
	var n := robot(rid)
	n.mode = "idle"
	n.target = {}
	n.think = 0.0
	j["left"] = flat(n.global_position, j.get("p", n.global_position)) / 4.0 + 6.0
	jobs[rid] = j

## Una de las cuatro órdenes de la rueda.
func order(rid: String, what: String, at: Vector3 = Vector3.INF) -> void:
	var n := robot(rid)
	if n == null:
		return
	if n.duty() == "":
		if what == "follow" and not join(rid):
			Events.toast.emit(tr("crew_full").format({"n": slots()}), Color(1, 0.8, 0.5))
			Sfx.play("deny", -6.0)
		return
	if n.duty() != "follow":
		return
	var p: Vector3 = at if at != Vector3.INF else n.global_position
	match what:
		"follow":
			jobs.erase(rid)
			say(rid, "rob_%s_come" % rid)
		"wait":
			_job(rid, {"o": "wait", "p": p})
			say(rid, "crew_ok_wait")
		"work":
			_job(rid, {"o": "work", "p": p})
			n._say_soft("assign")
		"home":
			say(rid, "crew_ok_home")
			leave(rid)
	Events.tutorial_event.emit("crew_order:" + what)
	Sfx.play("click", -6.0)

## Clic derecho sobre un punto: manda al robot más indicado a lo que haya ahí.
func point(at: Vector3) -> void:
	var team := party().filter(func(r): return flat(robot(r).global_position, at) < cfg.orders.reach)
	if team.is_empty():
		return
	var s: Node3D = spots.near(at, 2.5)
	if s != null and s.wants_robot():
		var fit: Array = team.filter(func(r): return s.fits(r))
		if not fit.is_empty():
			send_to_spot(fit[0], s)
			return
	var rid: String = _closest(team, at)
	var thing: Dictionary = world.nearest_thing(at, Vector3.FORWARD, 1.8) if s == null else {}
	if not thing.is_empty() and not thing.thing.k in ["part", "core", "echo", "shard"]:
		var t: String = CompanionScript.task_for(thing.thing.k)
		team.sort_custom(func(a, b): return _taste(a, t) > _taste(b, t))
		if _taste(team[0], t) > _taste(rid, t):
			rid = team[0]
		_job(rid, {"o": "fetch", "p": thing.thing.p, "thing": thing})
		_mark(thing.thing.p, rid)
		robot(rid)._say_soft("assign")
	else:
		_job(rid, {"o": "go", "p": at})
		_mark(at, rid)
		say(rid, "rob_%s_cant" % rid if s != null and s.wants_robot() else "crew_ok_go")
	Events.tutorial_event.emit("crew_send:" + rid)
	Sfx.play("click", -6.0)

func send_to_spot(rid: String, s: Node3D) -> void:
	_job(rid, {"o": "spot", "p": s.stand(rid), "spot": s.key, "k": 0.0})
	_mark(s.global_position, rid)
	var own: bool = rid in s.def.robots
	say(rid, ("rob_%s_talent" if own else "rob_%s_assign") % rid)
	Events.tutorial_event.emit("crew_send:" + rid)
	if own:
		Events.tutorial_event.emit("crew_talent:" + rid)
	Sfx.play("robot_voice_%d" % robot(rid).info.voice, -4.0)

func _closest(team: Array, at: Vector3) -> String:
	var best: String = team[0]
	for r in team:
		if flat(robot(r).global_position, at) < flat(robot(best).global_position, at):
			best = r
	return best

func _taste(rid: String, t: String) -> float:
	var info: Dictionary = Data.robots[rid]
	return 0.5 if t != "" and t == info.dislikes else info.affinity.get(t, 1.0)

## Anillo en el suelo del color del robot: «ahí voy».
func _mark(at: Vector3, rid: String) -> void:
	if is_instance_valid(_flag):
		_flag.queue_free()
	_flag = Fx.ring(at + Vector3.UP * 0.3, Color(Data.robots[rid].color), 2.2)
	world.add_child(_flag)

# ------------------------------------------------------------------ botón derecho y rueda
func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var hud: Node = world.hud
	if event.pressed:
		if hud.window != null or hud.build_ctrl.active or world.player.input_locked or Game.companions.is_empty():
			return
		_press = 0.0
		_press_at = event.position
		_press_robot = robot_at(event.position)
		get_viewport().set_input_as_handled()
	elif _press >= 0.0:
		var held := _press
		_press = -1.0
		if wheel.open:
			wheel.choose()
		elif held < cfg.orders.tap:
			click(event.position)
		get_viewport().set_input_as_handled()

func _input_tick(delta: float) -> void:
	if _press < 0.0:
		return
	if world.hud.window != null or world.hud.build_ctrl.active:
		_press = -1.0
		wheel.close()
		return
	_press += delta
	if _press >= cfg.orders.tap and not wheel.open:
		var team := [_press_robot] if _press_robot != "" else party()
		if team.is_empty():
			_press = -1.0
			_nobody()
			return
		wheel.show_at(_press_at, team, _under(_press_at))

## Toque del botón derecho en un punto de la pantalla.
func click(at: Vector2) -> void:
	var rid := robot_at(at)
	if rid != "" and Game.duty(rid) != "follow":
		if Game.duty(rid) == "":
			order(rid, "follow")
		return
	if party().is_empty():
		_nobody()
		return
	if rid != "":
		order(rid, "follow")
		return
	var p = _under(at)
	if p != null:
		point(p)

func _nobody() -> void:
	Events.toast.emit(tr("crew_nobody"), Color(0.8, 0.9, 1.0))

func _under(at: Vector2) -> Variant:
	var cam: Camera3D = world.camera_rig.camera
	return world.ray_terrain(cam.project_ray_origin(at), cam.project_ray_normal(at))

## Robot que se ve bajo un punto de la pantalla, o "".
func robot_at(at: Vector2) -> String:
	var cam: Camera3D = world.camera_rig.camera
	var best := ""
	var bd := 46.0
	for c in Game.companions:
		var n := robot(c.id)
		if n == null or not n.visible or cam.is_position_behind(n.global_position):
			continue
		var d := cam.unproject_position(n.global_position + Vector3.UP * 1.1).distance_to(at)
		if d < bd:
			bd = d
			best = c.id
	return best

# ------------------------------------------------------------------ movimiento
func companion_tick(n: Node, delta: float) -> bool:
	if n.duty() != "follow":
		return false
	var rid: String = n.rid
	var j := job(rid)
	n.flies = rid == "brisa"
	if j.o != "follow" and j.o != "spot":
		_seat(n, false)
	match j.o:
		"wait": _wait(n, j, delta)
		"go": _go(n, j, delta)
		"fetch": _fetch(n, j, delta)
		"work": _work(n, j, delta)
		"spot": _spot(n, j, delta)
		_: _follow(n, delta)
	var out: Dictionary = _last_pos.get_or_add(rid, {"at": Game.abs_hours(), "secs": 0.0, "far": 0.0})
	out.secs += delta
	out.far = maxf(out.far, flat(n.global_position, home()))
	return true

func home() -> Vector3:
	var b: Node = world.colony.find_one("beacon")
	return b.global_position if b != null else Vector3(world.gen.landing.x, 0, world.gen.landing.y)

func _beside(n: Node) -> void:
	var p: Node = world.player
	var side: Vector3 = Vector3(-p.facing.z, 0, p.facing.x) * _side(n.rid)
	var at: Vector3 = p.global_position + side * cfg.follow.side - p.facing * cfg.follow.back
	if not n.flies and world.cfg.get("liquid", "water") != "ice" and world.is_liquid_at(at.x, at.z):
		at = p.global_position
	n.place(at, world)

func _side(rid: String) -> float:
	return 1.0 if party().find(rid) <= 0 else -1.0

## A su lado y un paso por detrás, sin pisarle. Quieto mientras RIKO esté quieto y cerca.
func _follow(n: Node, delta: float) -> void:
	var f: Dictionary = cfg.follow
	var p: Node = world.player
	if p.driving:
		_seat(n, true)
		return
	_seat(n, false)
	var at: Vector3 = p.global_position
	var d := flat(n.global_position, at)
	if d > f.teleport:
		_beside(n)
		return
	var pace: float = p.velocity.length()
	if pace < 0.6 and d > f.near and d < f.far:
		n.stand(delta, world)
		return
	var side := Vector3(-p.facing.z, 0, p.facing.x) * _side(n.rid)
	var goal: Vector3 = at + side * f.side - p.facing * f.back
	if n.rid == "pixel" and pace > 2.0:
		goal = at + p.facing * f.ahead + side * f.side
	var gap := flat(n.global_position, goal)
	n.move_to(goal, delta, world, 0.4, clampf(maxf(gap * f.catch_up, pace if gap > 0.8 else 0.0), 1.6, f.max_speed))
	if d > f.lost and not n.get_meta("lost", false):
		n.set_meta("lost", true)
		say(n.rid, "crew_hey")
	elif d < f.far:
		n.set_meta("lost", false)

## En el rover va en el asiento de atrás. Si son dos, el otro va de pie en la cola.
func _seat(n: Node, on: bool) -> void:
	if not on:
		if n.get_meta("seated", false):
			n.set_meta("seated", false)
			n.model.soltar()
			n.model.gestos = true
			_beside(n)
		return
	n.set_meta("seated", true)
	n._vel = Vector3.ZERO
	n.model.gestos = false
	var first := _side(n.rid) > 0.0
	var a: Array = _seats[1]
	var legs: Vector3 = n.model.piernas()
	var at := Vector3(a[0] + legs.x, a[1] - legs.y, a[2]) if first else Vector3(-1.75, 0.95, 0.0)
	n.pose = "pose_sentado" if first else "pose_apoyado"
	n.model.rotation.y = 0.0
	n.global_transform = world.vehicle.cuerpo.global_transform * Transform3D(Basis.IDENTITY, at)

func _wait(n: Node, j: Dictionary, delta: float) -> void:
	n.move_to(j.p, delta, world, 1.2)
	if world.interior == null and flat(j.p, world.player.global_position) > cfg.orders.wait_leash:
		say(n.rid, "crew_hey")
		jobs.erase(n.rid)

func _go(n: Node, j: Dictionary, delta: float) -> void:
	if _arrive(n, j, j.p, 0.8, delta):
		j.o = "wait"
		j.p = n.global_position

## Camina hasta un sitio con prisa. Si algo se lo impide mucho rato, aparece allí.
func _arrive(n: Node, j: Dictionary, at: Vector3, stop: float, delta: float) -> bool:
	if n.move_to(at, delta, world, stop, 7.5):
		return true
	j.left -= delta
	if j.left < 0.0:
		if n.flies or world.cfg.get("liquid", "water") == "ice" or not world.is_liquid_at(at.x, at.z):
			n.place(at + (n.global_position - at).normalized() * stop * 0.8, world)
			return true
		jobs.erase(n.rid)          # al otro lado del agua no llega
		say(n.rid, "crew_no_way")
	return false

func _fetch(n: Node, j: Dictionary, delta: float) -> void:
	var t: Dictionary = j.thing.thing
	if not t.alive or not is_instance_valid(j.thing.chunk):
		jobs.erase(n.rid)
		n.mode = "idle"
		return
	if n.mode == "working":
		n.gather(delta, world, [], j.p, 0.0)
	elif _arrive(n, j, t.p, CompanionScript.reach(t), delta):
		n.begin(j.thing)

## Recoge lo que se le da mejor alrededor del punto. Cuando no queda nada, vuelve con RIKO.
func _work(n: Node, j: Dictionary, delta: float) -> void:
	if n.mode == "idle" and flat(n.global_position, j.p) > cfg.orders.work_radius + 4.0:
		n.move_to(j.p, delta, world, 2.0, 6.0)
		return
	if n.gather(delta, world, _kinds_for(n.rid, n.mode == "idle", j), j.p, cfg.orders.work_radius):
		j["empty"] = 0.0 if n.mode != "idle" else j.get("empty", 0.0)
		return
	j["empty"] = j.get("empty", 0.0) + 2.0
	if j.empty > cfg.orders.work_idle and flat(j.p, world.player.global_position) < cfg.orders.wait_leash:
		say(n.rid, "crew_done")
		jobs.erase(n.rid)

func _kinds_for(rid: String, look: bool, j: Dictionary) -> Array:
	if not look:
		return []
	var good := []
	var rest := []
	for t in CompanionScript.TASK_KINDS:
		var taste := _taste(rid, t)
		if taste > 1.0:
			good.append_array(CompanionScript.TASK_KINDS[t])
		elif taste == 1.0:
			rest.append_array(CompanionScript.TASK_KINDS[t])
	var n := robot(rid)
	return good if not n.find(world, good, j.p, cfg.orders.work_radius).is_empty() else good + rest

## Va al sitio, usa su talento y vuelve. BRISA trae ella lo que haya.
func _spot(n: Node, j: Dictionary, delta: float) -> void:
	var s: Node3D = spots.get_spot(j.spot)
	if s == null or not (s.wants_robot() or j.get("carry", false)):
		jobs.erase(n.rid)
		return
	_seat(n, false)
	if j.get("carry", false):
		if n.move_to(world.player.global_position, delta, world, 2.6, 9.0) or flat(n.global_position, world.player.global_position) > cfg.follow.teleport:
			s.give(1.0, n.global_position)
			jobs.erase(n.rid)
			say(n.rid, "rob_%s_back" % n.rid)
		return
	if j.k <= 0.0 and not _arrive(n, j, j.p, 0.9, delta):
		return
	n.stand(delta, world)
	n._encarar(s.global_position, delta)
	n.pose = s.pose(n.rid)
	if n.rid == "brisa":
		n.air = move_toward(n.air, s.height(), delta * 7.0)
		n.global_position.y = world.height_at(n.global_position.x, n.global_position.z) + n.air
	j.k += delta * skill(n) / s.def.time
	s.working(j.k, delta)
	if j.k >= 1.0:
		n.model.soltar()
		if s.done_by(n.rid):
			j["carry"] = true
		else:
			jobs.erase(n.rid)

## Soltura con la que hace su talento: su ánimo y su pareja.
func skill(n: Node) -> float:
	return (0.7 + 0.6 * n.mood() / 100.0) * mult("crew", n)

# ------------------------------------------------------------------ parejas y precios
## ¿Están juntos? Con RIKO los dos, o los dos trabajando en la colonia.
func together(a: String, b: String) -> bool:
	var ca := Game.companion(a)
	var cb := Game.companion(b)
	if ca.is_empty() or cb.is_empty() or ca.get("duty", "") != cb.get("duty", ""):
		return false
	match ca.get("duty", ""):
		"follow": return true
		"": return ca.get("task", "rest") != "rest" and cb.get("task", "rest") != "rest"
	return false

## [[otro, se llevan bien]] de un robot.
func ties(rid: String) -> Array:
	return _pair_of.get(rid, [])

func mult(what: String, who: Variant) -> float:
	match what:
		"crew":
			var m := 1.0
			for t in ties(who.rid):
				if together(who.rid, t[0]):
					m *= cfg.pair_bonus if t[1] else cfg.clash_bonus
			return m
		"price_buy", "price_sell":
			return cfg.talents.chatarra[what] if with_riko("chatarra") else 1.0
	return 1.0

# ------------------------------------------------------------------ talentos que siempre van con ellos
func lights(pos: Vector3) -> bool:
	if with_riko("vigia", INF) and flat(robot("vigia").global_position, pos) < cfg.talents.vigia.light:
		return true
	return spots.lights(pos)

func _lamp_tick(delta: float) -> void:
	var on := with_riko("vigia", INF)
	var night := 1.0 - clampf(Clock.solar_factor() * 3.0, 0.0, 1.0)
	_lamp.light_energy = lerpf(_lamp.light_energy, (0.35 + 2.4 * night) if on else 0.0, 1.0 - exp(-delta * 3.0))
	_lamp.visible = _lamp.light_energy > 0.02
	if on:
		_lamp.global_position = robot("vigia").global_position + Vector3.UP * 3.2

## LIRA canta: las chispas que se acercan dejan de picar, dan vueltas a su alrededor y alumbran.
func _calm_tick(delta: float) -> void:
	var on := with_riko("lira") and Clock.phase == "night" and world.interior == null
	if not on:
		_free_all()
		return
	var l: Node = robot("lira")
	for c in calm.keys():
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			calm.erase(c)
	for c in world.creatures.get_children():
		if calm.size() >= int(cfg.talents.lira.max):
			break
		if c.kind != "chispa" or calm.has(c) or flat(c.global_position, l.global_position) > cfg.talents.lira.range:
			continue
		calm[c] = randf() * TAU
		c.set_process(false)
		c.stuck = null
		c.fleeing = 0.0
		if c.light != null:
			c.light.omni_range = cfg.talents.lira.lamp
			c.light.light_color = Color("ffc2ea")
		world.add_child(Fx.ring(c.global_position, Color("ff8ad8"), 2.5))
		if not state.get("sang", false):
			state["sang"] = true
			say("lira", "rob_lira_talent")
	var i := 0
	for c in calm:
		calm[c] += delta * 0.8
		var a: float = calm[c]
		var r := 3.4 + 1.1 * (i % 3)
		var goal: Vector3 = (l.global_position + world.player.global_position) * 0.5 + Vector3(cos(a) * r, 0, sin(a) * r)
		goal.y = world.height_at(goal.x, goal.z) + 2.0 + 0.5 * sin(a * 2.3 + i)
		c.global_position = c.global_position.lerp(goal, 1.0 - exp(-delta * 2.2))
		c.model.rotation.y = -a - PI * 0.5
		if c.light != null:
			c.light.light_energy = 1.7 + 0.3 * sin(a * 5.0)
		i += 1

func _free_all() -> void:
	for c in calm:
		if is_instance_valid(c):
			c.set_process(true)
			c.fleeing = 6.0
			if c.light != null:
				c.light.omni_range = 4.0
				c.light.light_color = Color(world.cfg.get("hazard_tint", "#7af7ff"))
	calm.clear()

## PIXEL marca en el mapa y el radar los ecos, núcleos y sitios que tiene a mano.
func _scout() -> void:
	var at: Vector3 = robot("pixel").global_position
	for t in survey(at, cfg.talents.pixel.range):
		_spotted(t[0], t[1])

## Deja marcado lo que haya sin descubrir alrededor de un punto. Devuelve [[clave de su nombre, dónde]].
func survey(at: Vector3, range_m: float) -> Array:
	var out := []
	var seen: Dictionary = here.get_or_add("marks", {})
	for f in world.features:
		if f.kind in ["echo", "core", "shard"] and not seen.has(f.id) and not Game.planet_state().harvested.has(f.id) \
				and f.pos.distance_to(Vector2(at.x, at.z)) < range_m:
			seen[f.id] = true
			out.append(["thing_" + f.kind, ground(f.pos, 1.0)])
	for s in spots.list:
		if not s.seen() and flat(s.global_position, at) < range_m:
			s.see()
			out.append(["crew_kind_" + s.kind, s.global_position + Vector3.UP])
	return out

func _spotted(what: String, at: Vector3) -> void:
	say("pixel", "rob_pixel_talent")
	Events.toast.emit(tr("crew_spotted").format({"x": tr(what)}), Color(Data.robots.pixel.color))
	Events.tutorial_event.emit("crew_talent:pixel")
	world.add_child(Fx.ring(at, Color(Data.robots.pixel.color), 3.0))

## CHATARRA saca algo más de cada resto; ÓRBITA enciende las sondas que RIKO registra.
func _on_harvested(res: Dictionary) -> void:
	var k: String = res.get("kind", "")
	var extra: Dictionary = {}
	var who := ""
	if with_riko("chatarra") and cfg.talents.chatarra.extra.has(k):
		who = "chatarra"
		extra = cfg.talents.chatarra.extra[k]
	elif k == "probe" and with_riko("orbita"):
		who = "orbita"
		extra = cfg.talents.orbita.probe
		spots.reveal(res.pos)
	if who == "":
		return
	for id in extra:
		Game.add_item(id, int(extra[id]), robot(who).global_position + Vector3.UP * 2.0)
	Events.tutorial_event.emit("crew_talent:" + who)
	if talk.quiet():
		say(who, "rob_%s_talent" % who)

func _on_part(part: String) -> void:
	Game.note("part", {"part": part})

# ------------------------------------------------------------------ frases
## Bocadillo encima de un robot (o el cuadro de diálogo, si no se le ve).
func say(rid: String, key: String, args: Dictionary = {}, secs: float = 0.0) -> void:
	var n := robot(rid)
	if n == null:
		return
	talk.spoke()
	Bubble.over(world.hud, n, tr(key).format(args), Color(n.info.color), secs)

## Le toca hablar solo: dice algo y devuelve cuánto falta para la próxima.
func chatter(n: Node) -> float:
	return talk.chatter(n)

# ------------------------------------------------------------------ sitios y tecla E
func sites(taken: Array) -> Array:
	spots = Spots.new()
	spots.name = "Spots"
	spots.crew = self
	add_child(spots)
	return spots.sites(taken)

func interaction(pos: Vector3, facing: Vector3) -> Dictionary:
	var a: Dictionary = spots.action(pos)
	return a if not a.is_empty() else _greet(pos, facing)

## Hablar con un robot, solo si RIKO se para delante y no hay otra cosa que hacer.
func _greet(pos: Vector3, facing: Vector3) -> Dictionary:
	var p: Node = world.player
	if p.velocity.length() > 1.0 or p.target_building != null or not p.target.is_empty():
		return {}
	if world.vehicle != null and flat(world.vehicle.global_position, pos) < 4.0:
		return {}
	for c in Game.companions:
		var n := robot(c.id)
		if n == null or not n.visible or not n.duty() in ["", "follow"]:
			continue
		var to: Vector3 = n.global_position - pos
		to.y = 0.0
		if to.length() < 2.4 and to.normalized().dot(facing) > (0.55 if n.duty() == "follow" else 0.0):
			return {"dist": 3.0 + to.length(), "text": tr("crew_talk_to").format({"n": n.info.name}), "act": func(): open_talk(c.id),
				"pos": n.global_position, "extra": tr("crew_wants") if talk.wants(c.id) else "", "anim": "saludo"}
	return {}

func open_talk(rid: String) -> void:
	var panel := preload("res://scripts/ui/talk_panel.gd").new()
	panel.rid = rid
	panel.crew = self
	world.hud.open_window(panel)

# ------------------------------------------------------------------ la Fábrica: a quién despertar
## Tres núcleos entre los que elegir: los mismos hasta que uno despierte.
func offer() -> Array:
	var left: Array = Data.robots.keys().filter(func(r): return Game.companion(r).is_empty())
	var o: Array = state.get("offer", []).filter(func(r): return r in left)
	if o.size() < mini(int(cfg.offer), left.size()):
		var g := RandomNumberGenerator.new()
		g.seed = hash([Game.seed_value, "offer", left.size()])
		while o.size() < mini(int(cfg.offer), left.size()):
			var r: String = left[g.randi() % left.size()]
			if not r in o:
				o.append(r)
		state["offer"] = o
	if not state.get("pick", "") in o:
		state["pick"] = o[0] if not o.is_empty() else ""
	return o

func pick(rid: String) -> void:
	state["pick"] = rid
	Events.tutorial_event.emit("crew_pick:" + rid)

## El elegido despierta y salen otros tres.
func take_offer() -> String:
	offer()
	var r: String = state.pick
	state.erase("offer")
	state.erase("pick")
	return r

func station_section(panel: Control, b: Node) -> void:
	if b.id == "robot_factory" and not offer().is_empty():
		preload("res://scripts/ui/crew_offer.gd").build(panel, self)

# ------------------------------------------------------------------ mapa, radar, lecciones y guía
func draw_map(map: Control) -> void:
	spots.draw_map(map)
	for f in world.features:
		if here.get("marks", {}).has(f.id) and not Game.planet_state().harvested.has(f.id):
			map.overlay.draw_circle(map._to_map(f.pos), 4.0, Color(Data.robots.pixel.color))
			map.overlay.draw_arc(map._to_map(f.pos), 6.5, 0, TAU, 20, Color(Data.robots.pixel.color, 0.7), 1.5, true)
	for rid in party():
		var n := robot(rid)
		map.overlay.draw_circle(map._to_map(Vector2(n.global_position.x, n.global_position.z)), 4.0, Color(n.info.color))

func map_legend() -> Array:
	return [[Color("ffb066"), "crew_map_spots"]] if spots.list.any(func(s): return s.seen()) else []

func draw_radar(hud: Node, at: Callable) -> void:
	spots.draw_radar(hud, at)
	for f in world.features:
		if here.get("marks", {}).has(f.id) and not Game.planet_state().harvested.has(f.id):
			hud.radar.draw_arc(at.call(ground(f.pos)), 4.0, 0, TAU, 16, Color(Data.robots.pixel.color), 2.0, true)
	for rid in jobs:
		if jobs[rid].has("p") and jobs[rid].o != "wait":
			hud.radar.draw_arc(at.call(jobs[rid].p), 3.5, 0, TAU, 12, Color(Data.robots[rid].color, 0.9), 1.5, true)

func check(cond: String) -> bool:
	match cond:
		"party": return not party().is_empty()
		"can_invite": return party().is_empty() and Game.companions.any(func(c): return c.get("duty", "") == "")
		"offer": return Game.companions.size() < 8 and world.colony.count("robot_factory") > 0
		"wants": return Game.companions.any(func(c): return talk.wants(c.id))
		"spot": return spots.near(world.player.global_position, 16.0, true) != null
	return false

## Con la luz de VIGÍA encima no se acerca ninguna chispa: si la misión pide cazarlas, que espere.
func guide_objective(o: Dictionary, _left: int, guide: RefCounted) -> Dictionary:
	if o.t == "dark" and with_riko("vigia", cfg.talents.vigia.light) and job("vigia").o == "follow":
		return guide._step("crew:vigia", "gd_crew_vigia", {}, {"keys": tr("key_rmb"), "hint": tr("gd_h_crew_vigia")})
	return {}

## Práctica «crew»: llevarse al robot libre más cercano y mandarle a lo primero que haya a mano, un
## sitio de los suyos o algo que recoger.
func guide_practice(_what: String, guide: RefCounted) -> Dictionary:
	var me: Vector3 = world.player.global_position
	var team := party()
	if team.is_empty():
		var who: Node = null
		for c in Game.companions:
			var n := robot(c.id)
			if n != null and n.visible and n.duty() == "" and (who == null or flat(n.global_position, me) < flat(who.global_position, me)):
				who = n
		if who == null:
			return {}
		var it := {"node": who, "pos": who.global_position, "name": who.info.name, "size": 0.7}
		if flat(who.global_position, me) > SIGHT:
			return guide._step("crew:find", "gd_crew_find", {"n": who.info.name}, it)
		return guide._step("crew:join", "gd_crew_join", {"n": who.info.name}, it.merged({"keys": tr("key_rmb"), "hint": tr("gd_h_crew_join")}))
	var at := {}
	for s in spots.list:
		var d := flat(s.global_position, me)
		if s.wants_robot() and s.fits(team[0]) and d < 70.0 and d < at.get("d", INF):
			at = {"d": d, "pos": s.global_position, "x": guide._a("crew_kind_" + s.kind), "name": tr("crew_kind_" + s.kind), "size": 2.6}
	if at.is_empty():
		var kinds := []
		for t in CompanionScript.TASK_KINDS:
			if _taste(team[0], t) >= 1.0:
				kinds.append_array(CompanionScript.TASK_KINDS[t].filter(func(k): return Clock.phase in Kinds.get_kind(k).get("need", [Clock.phase])))
		var t: Dictionary = guide._nearest(kinds)
		if t.is_empty():
			return {}
		at = {"d": flat(t.p, me), "pos": t.p, "x": guide._a("thing_" + t.k), "name": tr("thing_" + t.k), "size": 1.2}
	var mark := {"pos": at.pos, "name": at.name, "size": at.size}
	if at.d > SIGHT:
		return guide._step("crew:go", "gd_go", {"x": at.x}, mark)
	return guide._step("crew:send", "gd_crew_send", {"x": at.x, "n": Data.robots[team[0]].name}, mark.merged({"keys": tr("key_rmb"), "hint": tr("gd_h_crew_send")}))

## El jugador automático usa el botón derecho de verdad: donde se ve en la pantalla lo que marca la guía.
func bot_step(step: Dictionary, bot: Node) -> bool:
	match step.sig:
		"crew:vigia": order("vigia", "home")
		"crew:find", "crew:go": bot._go(step.pos, SIGHT - 2.0)
		"crew:join", "crew:send": bot._right_click(step.pos + Vector3.UP * (1.1 if step.sig == "crew:join" else 0.0))
		_: return false
	return true
