extends Node3D
## Robot compañero fabricado en la Fábrica de robots. Tiene personalidad (data/robots.json),
## ánimo, una tarea asignada y una cadena de misiones personales.

const TASK_KINDS := {
	"wood": ["tree", "log", "ashtree", "frost", "stormtree"],
	"fiber": ["bush"],
	"stone": ["rock", "obsidian"],
	"ore": ["ore_iron", "ore_copper", "titanium", "sulfur"],
	"crystal": ["crystal", "coral"],
	"pollen": ["flower"],
	"sap": ["shroom", "glowtree"],
	"ice": ["ice", "pearl"],
	"exotic": ["exotic"],
}
const BLUE_DAY := 1.1         # con la luz de ALFA trabajan un 10 % más deprisa
const ECHO_CHANCE := 0.3      # veces que PIXEL vuelve con el rastro de un eco, con su mejora
const ECHO_TIME := 40.0       # y segundos que se queda señalado
const LOOT_BONUS := 1.5       # lo que trae de más CHATARRA de sus viajes, con su mejora
const TASKS := ["rest", "wood", "fiber", "stone", "ore", "crystal", "pollen", "sap", "ice", "exotic", "operate", "farm", "patrol", "explore"]

var rid: String
var info: Dictionary
var state: Dictionary          # referencia al dict en Game.companions
var model: RobotRig
var faena: RobotFaena
var label: Label3D
var mode := "idle"
var target := {}
var target_pos := Vector3.ZERO
var work_t := 0.0
var work_time := 2.0
var think := 0.0
var away_t := 0.0
var talk_t := 0.0
var _saludo := 0.0
var _puesto: Node = null      # edificio en el que está trabajando
var _vel := Vector3.ZERO
var flies := false            # BRISA planea: puede cruzar el agua (lo decide crew.gd)
var air := 0.0                # metros por encima del suelo mientras planea
var pose := ""                # postura que le pide quien lo mueve, en vez de la suya
var _slip := 0.0              # segundos rodeando algo que le corta el paso
var _slip_side := 1.0
var _stuck_t := 0.0
var _stuck_p := Vector3.INF   # dónde estaba hace un momento: si apenas se ha movido, está atascado

func setup(p_state: Dictionary) -> void:
	state = p_state
	rid = state.id
	info = Data.robots.get(rid, {})
	name = "Robot_" + rid

func _ready() -> void:
	model = RobotRig.crear(rid)
	add_child(model)
	faena = RobotFaena.crear(model)
	add_child(faena)
	label = Label3D.new()
	label.text = info.get("name", rid)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, model.altura() + 0.45, 0)
	label.font_size = 48
	label.outline_size = 10
	label.pixel_size = 0.01
	label.modulate = Color(info.get("color", "#ffffff"))
	add_child(label)
	talk_t = randf_range(40.0, 90.0)

func task() -> String:
	return state.get("task", "rest")

func mood() -> float:
	return float(state.get("mood", 70.0))

## Encargo que lo saca de la colonia («follow», «pilot»…); ver Game.set_duty().
func duty() -> String:
	return state.get("duty", "")

## Ritmo con el que hace una tarea (la suya, si no se dice cuál).
func efficiency(t: String = "") -> float:
	if t == "":
		t = task()
	var aff: Dictionary = info.get("affinity", {})
	var a: float = aff.get(t, 1.0)
	var e := a * (0.7 + 0.6 * mood() / 100.0)
	if Clock.phase == "blue":
		e *= BLUE_DAY
	e *= Game.world.systems.mult("crew", self)
	for c in Game.companions:
		if Data.robots.get(c.id, {}).has("morale_aura"):
			e *= 1.0 + Data.robots[c.id].morale_aura * (2.0 if "lira_song" in c.get("perks", []) else 1.0)
	for p in state.get("perks", []):
		if p == "kobalt_drill" and t in ["ore", "stone"]: e *= 1.5
		if p == "brisa_bloom" and t in ["pollen", "fiber"]: e *= 1.5
	return e

## Tarea a la que pertenece un tipo de cosa del mundo («wood» para un árbol), o "".
static func task_for(kind: String) -> String:
	for t in TASK_KINDS:
		if kind in TASK_KINDS[t]:
			return t
	return ""

func _process(delta: float) -> void:
	var w: Node = Game.world
	if w == null:
		return
	_puesto = null
	_update_mood(delta)
	talk_t -= delta
	if talk_t <= 0.0:
		talk_t = w.systems.get_system("crew").chatter(self)
	pose = ""
	if duty() != "":
		if w.systems.companion_tick(self, delta):
			_animate(delta)
			return
	else:
		# Al dejar a RIKO lejos de casa no vuelve andando medio planeta.
		if visible and _far(_home(), 70.0) and _far(w.player.global_position, 45.0):
			place(_home() + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5)), w)
		if air > 0.0 or flies:
			flies = false
			_float(delta, w)
	var t := task()
	match t:
		"rest":
			_go_home(delta, w, 6.0)
		"operate", "farm":
			_operate(delta, w, t)
		"patrol":
			_patrol(delta, w)
		"explore":
			_explore(delta, w)
		_:
			gather(delta, w, TASK_KINDS.get(t, []), _home(), 55.0)
	_animate(delta)

func _update_mood(delta: float) -> void:
	var m := mood()
	var t := task()
	var rate := 0.0
	if duty() == "follow":        # salir con RIKO le gusta a cualquiera, y no cuenta su tarea
		t = ""
		rate += Game.world.systems.get_system("crew").cfg.follow.mood
	if t == info.get("likes", ""):
		rate += 2.0
	if t == info.get("dislikes", ""):
		rate -= 2.5
	if Clock.phase == info.get("fav_phase", ""):
		rate += 1.0
	if Game.world.colony.count("dorm") > 0:
		rate += 1.0
	if t == "rest":
		rate += 3.0
	rate -= 0.3
	state["mood"] = clampf(m + rate * delta / 60.0, 0.0, 100.0)

func _far(p: Vector3, m: float) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() > m

func _home() -> Vector3:
	var b: Node = Game.world.colony.find_one("dorm")
	if b == null:
		b = Game.world.colony.find_one("beacon")
	return b.global_position if b else Vector3.ZERO

## Anda hacia un punto; true cuando llega. `spd`: a qué velocidad (la suya, si no se dice).
func move_to(p: Vector3, delta: float, w: Node, stop: float = 1.0, spd: float = 0.0) -> bool:
	var to := p - global_position
	to.y = 0
	var d := to.length()
	if d < stop:
		stand(delta, w)
		return true
	if spd <= 0.0:
		spd = 5.0 * info.get("speed", 1.0)
	var dir := to / d
	# Si no avanza (una roca, la orilla…), rodea por un lado y luego por el otro.
	_stuck_t += delta
	if _stuck_t > 0.7:
		if not _far(_stuck_p, spd * 0.2) and _slip <= 0.0:
			_slip = 1.1
			_slip_side = -_slip_side
		_stuck_t = 0.0
		_stuck_p = global_position
	if _slip > 0.0:
		_slip -= delta
		dir = dir.rotated(Vector3.UP, 1.25 * _slip_side)
	_vel = _vel.lerp(dir * spd, 1.0 - exp(-delta * 6.0))
	var np := global_position + _vel * delta
	if not _dry(np, w):
		np = global_position + Vector3(_vel.z, 0, -_vel.x) * delta * _slip_side
		if not _dry(np, w):
			np = global_position
	global_position = w.resolve_collision(np, 0.4)
	_float(delta, w)
	if _vel.length() > 0.3:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-_vel.z, _vel.x), 1.0 - exp(-delta * 8.0))
	return false

func _dry(p: Vector3, w: Node) -> bool:
	return flies or w.cfg.get("liquid", "water") == "ice" or not w.is_liquid_at(p.x, p.z)

## Quieto en el sitio.
func stand(delta: float, w: Node) -> void:
	_vel = _vel.lerp(Vector3.ZERO, 1.0 - exp(-delta * 8.0))
	_stuck_p = Vector3.INF
	_slip = 0.0
	_float(delta, w)

## Pone los pies en el suelo o, planeando, un par de metros por encima del agua.
func _float(delta: float, w: Node) -> void:
	var h: float = w.height_at(global_position.x, global_position.z)
	var over: bool = flies and w.interior == null and w.cfg.get("liquid", "water") != "ice" and h < w.gen.water
	if w.interior == null and (over or w.cfg.get("liquid", "water") == "ice"):
		h = maxf(h, w.gen.water)
	air = move_toward(air, 1.6 if over else 0.0, delta * 3.2)
	global_position.y = h + air

## Aparece en otro sitio sin andar hasta él.
func place(p: Vector3, w: Node) -> void:
	_vel = Vector3.ZERO
	_stuck_p = Vector3.INF
	global_transform = Transform3D(Basis.IDENTITY, w.resolve_collision(p, 0.4))
	_float(10.0, w)

func _go_home(delta: float, w: Node, radius: float) -> void:
	think -= delta
	if think <= 0.0:
		think = randf_range(4.0, 9.0)
		target_pos = _home() + Vector3(randf_range(-radius, radius), 0, randf_range(-radius, radius))
	move_to(target_pos, delta, w)

## Recoge cosas de esos tipos alrededor de un punto. false si no queda ninguna.
func gather(delta: float, w: Node, kinds: Array, center: Vector3, radius: float) -> bool:
	match mode:
		"working":
			if target.is_empty() or not target.thing.alive:
				mode = "idle"
				return true
			work_t += delta * efficiency(task_for(target.thing.k))
			if work_t >= work_time:
				w.harvest(target, 1.0, false)
				mode = "idle"
				think = 1.0
		"walking":
			if target.is_empty() or not target.thing.alive:
				mode = "idle"
				return true
			if move_to(target.thing.p, delta, w, reach(target.thing)):
				begin(target)
		_:
			think -= delta
			if think > 0.0:
				if radius > 40.0:
					_go_home(delta, w, 5.0)
				else:
					stand(delta, w)
				return true
			think = 2.0
			target = find(w, kinds, center, radius)
			if target.is_empty():
				return false
			mode = "walking"
	return true

## Se pone a recoger algo que ya tiene al lado.
func begin(what: Dictionary) -> void:
	target = what
	mode = "working"
	work_t = 0.0
	work_time = Kinds.get_kind(what.thing.k).get("time", 2.0) * 1.6

static func reach(thing: Dictionary) -> float:
	return 1.2 + maxf(Kinds.collide_radius(thing.k), 0.2) * thing.s

## Lo más cercano a un punto que se pueda recoger con la luz que hay ahora (con otra fase daría
## la alternativa).
func find(w: Node, kinds: Array, center: Vector3, radius: float) -> Dictionary:
	var open := kinds.filter(func(k): return Kinds.opens(k, Clock.phase))
	return w.colony.find_resource(center, open, radius) if not open.is_empty() else {}

func _operate(delta: float, w: Node, t: String) -> void:
	var b: Node = _operated_building(w, t)
	if b == null:
		_go_home(delta, w, 5.0)
		return
	var p: Vector3 = b.global_position + (global_position - b.global_position).normalized() * (b.radius + 1.0)
	if move_to(p, delta, w, 0.6):
		_puesto = b

func _operated_building(w: Node, t: String) -> Node:
	var best: Node = null
	var bd := INF
	for b in w.colony.buildings:
		var ok := false
		if t == "farm":
			ok = b.def.has("produce")
		else:
			ok = b.def.has("station") and b.id != "beacon" or b.def.has("auto")
		if not ok:
			continue
		var d: float = b.global_position.distance_to(_home())
		if d < bd:
			bd = d
			best = b
	return best

func bonus_for(b: Node) -> float:
	var t := task()
	if duty() != "" or t != "operate" and t != "farm":
		return 0.0
	if _operated_building(Game.world, t) != b:
		return 0.0
	var m := 0.5 * efficiency()
	if "orbita_lab" in state.get("perks", []):
		m += 0.25
	if "musgo_bloom" in state.get("perks", []) and t == "farm":
		m += 0.5
	return m

func _patrol(delta: float, w: Node) -> void:
	think -= delta
	if think <= 0.0:
		think = randf_range(5.0, 10.0)
		var r := 22.0 if "vigia_watch" in state.get("perks", []) else 15.0
		var a := randf() * TAU
		target_pos = _home() + Vector3(cos(a), 0, sin(a)) * randf_range(4.0, r)
	# Una chispa pegada a una máquina va antes que la ronda.
	var near := INF
	for c in w.creatures.get_children():
		if c.get("stuck") != null and c.global_position.distance_to(global_position) < near:
			near = c.global_position.distance_to(global_position)
			target_pos = c.stuck.global_position
	move_to(target_pos, delta, w, 1.0 if near == INF else 4.0)
	for c in w.creatures.get_children():
		if c.kind == "chispa" and c.global_position.distance_to(global_position) < 10.0 * efficiency():
			c.on_pulse(global_position)
			Sfx.play("zap", -10.0)

func _explore(delta: float, w: Node) -> void:
	if away_t > 0.0:
		away_t -= delta * efficiency()
		visible = false
		if away_t <= 0.0:
			visible = true
			global_position = _home() + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
			global_position.y = w.height_at(global_position.x, global_position.z)
			var loot := ["scrap", "crystal", "titanium_coin", "stone", "fiber", "sap"]
			var got := {}
			var more := LOOT_BONUS if "chatarra_deals" in state.get("perks", []) else 1.0
			for i in 3:
				var k: String = loot[randi() % loot.size()]
				got[k] = got.get(k, 0) + int(round(randi_range(2, 5) * more))
			for k in got:
				Game.add_item(k, got[k], global_position + Vector3.UP * 2.0)
			_say("back")
			if "pixel_radar" in state.get("perks", []) and randf() < ECHO_CHANCE:
				_echo_trail(w)
		return
	if move_to(_home(), delta, w, 3.0):
		away_t = 90.0
		_say("leave")

## PIXEL ha visto un eco: queda señalado como si lo hubiera encontrado el escáner.
func _echo_trail(w: Node) -> void:
	var best := {}
	var bd := INF
	for f in w.features:
		if f.kind == "echo" and not Game.planet_state().harvested.has(f.id):
			var d: float = f.pos.distance_to(Vector2(w.player.global_position.x, w.player.global_position.z))
			if d < bd:
				bd = d
				best = f
	if best.is_empty():
		return
	Events.toast.emit(tr("toast_echo_trail").format({"n": info.name}), Color(info.color))
	w.hud.show_scan(best, bd)
	w.hud.scan_t = ECHO_TIME

func _say(key: String) -> void:
	var k := "rob_%s_%s" % [rid, key]
	if tr(k) != k:
		Events.say.emit(info.get("name", rid), tr(k))
		Sfx.play("robot_voice_%d" % info.get("voice", 1), -8.0, randf_range(0.95, 1.05))

## Lo mismo, en un bocadillo encima de él: para lo que dice a cada paso.
func _say_soft(key: String) -> void:
	Game.world.systems.get_system("crew").say(rid, "rob_%s_%s" % [rid, key])
	Sfx.play("robot_voice_%d" % info.get("voice", 1), -10.0, randf_range(0.95, 1.05))

func _animate(delta: float) -> void:
	# Al lado de RIKO el nombre estorba: ya sale en su bocadillo y bajo la batería.
	label.visible = duty() != "follow" or _far(Game.world.player.global_position, 8.0)
	var spd := _vel.length()
	model.mover(spd if air < 0.4 else 0.0)
	if pose == "" and air > 0.6:
		pose = "salto_aire"
	if pose != "":
		faena.parar()
		model.actuar(pose, true)
		return
	if mode == "working" and spd < 0.6 and not target.is_empty():
		_encarar(target.thing.p, delta)
		faena.trabajar(target.thing, work_time / maxf(efficiency(), 0.1))
		return
	faena.parar()
	if _puesto != null and spd < 0.4:
		_encarar(_puesto.global_position, delta)
		var post := "pose_agachado" if task() == "farm" and model.duracion("pose_agachado") > 0.0 else "pose_trabajando"
		model.actuar(post, true)
		return
	if model.accion().begins_with("pose_") or model.accion() == "salto_aire" or spd > 0.6:
		model.soltar()
	# Saluda a RIKO cuando pasa cerca, y lo sigue con la mirada
	_saludo -= delta
	var riko: Node3D = Game.world.player
	var d := riko.global_position.distance_to(global_position)
	model.mirar(riko.global_position + Vector3.UP * 1.6 if d < 7.0 else null)
	if d < 5.0 and _saludo <= 0.0:
		_saludo = randf_range(35.0, 70.0)
		model.saludar()

func _encarar(p: Vector3, delta: float) -> void:
	var to := p - global_position
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-to.z, to.x), 1.0 - exp(-delta * 8.0))
