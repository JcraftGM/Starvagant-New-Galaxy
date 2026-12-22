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
	talk_t = randf_range(60.0, 140.0)

func task() -> String:
	return state.get("task", "rest")

func mood() -> float:
	return float(state.get("mood", 70.0))

## Encargo que lo saca de la colonia («follow», «pilot»…); ver Game.set_duty().
func duty() -> String:
	return state.get("duty", "")

func efficiency() -> float:
	var t := task()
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

func _process(delta: float) -> void:
	var w: Node = Game.world
	if w == null:
		return
	_puesto = null
	_update_mood(delta)
	talk_t -= delta
	if talk_t <= 0.0:
		talk_t = randf_range(90.0, 200.0)
		if global_position.distance_to(w.player.global_position) < 25.0:
			_say("idle_%d" % (1 + randi() % 4))
	if duty() != "" and w.systems.companion_tick(self, delta):
		_animate(delta)
		return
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
			_gather(delta, w, t)
	_animate(delta)

func _update_mood(delta: float) -> void:
	var m := mood()
	var t := task()
	var rate := 0.0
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

func _home() -> Vector3:
	var b: Node = Game.world.colony.find_one("dorm")
	if b == null:
		b = Game.world.colony.find_one("beacon")
	return b.global_position if b else Vector3.ZERO

func _move_to(p: Vector3, delta: float, w: Node, stop: float = 1.0) -> bool:
	var to := p - global_position
	to.y = 0
	if to.length() < stop:
		_vel = _vel.lerp(Vector3.ZERO, 1.0 - exp(-delta * 8.0))
		return true
	var spd: float = 5.0 * info.get("speed", 1.0)
	_vel = _vel.lerp(to.normalized() * spd, 1.0 - exp(-delta * 6.0))
	var np := global_position + _vel * delta
	if w.is_liquid_at(np.x, np.z) and w.cfg.get("liquid", "water") != "ice":
		np = global_position + Vector3(_vel.z, 0, -_vel.x) * delta
	np = w.resolve_collision(np, 0.4)
	np.y = w.height_at(np.x, np.z)
	global_position = np
	if _vel.length() > 0.3:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-_vel.z, _vel.x), 1.0 - exp(-delta * 8.0))
	return false

func _go_home(delta: float, w: Node, radius: float) -> void:
	think -= delta
	if think <= 0.0:
		think = randf_range(4.0, 9.0)
		target_pos = _home() + Vector3(randf_range(-radius, radius), 0, randf_range(-radius, radius))
	_move_to(target_pos, delta, w)

func _gather(delta: float, w: Node, t: String) -> void:
	match mode:
		"working":
			if target.is_empty() or not target.thing.alive:
				mode = "idle"
				return
			work_t += delta * efficiency()
			if work_t >= work_time:
				w.harvest(target, 1.0, false)
				mode = "idle"
				think = 1.0
		"walking":
			if target.is_empty() or not target.thing.alive:
				mode = "idle"
				return
			var tp: Vector3 = target.thing.p
			if _move_to(tp, delta, w, 1.2 + maxf(Kinds.collide_radius(target.thing.k), 0.2) * target.thing.s):
				mode = "working"
				work_t = 0.0
				work_time = Kinds.get_kind(target.thing.k).get("time", 2.0) * 1.6
		_:
			think -= delta
			if think > 0.0:
				_go_home(delta, w, 5.0)
				return
			think = 2.0
			var kinds: Array = TASK_KINDS.get(t, [])
			var home := _home()
			var found: Dictionary = w.colony.find_resource(home, kinds, 55.0)
			if found.is_empty():
				return
			# No usar recursos que necesitan otra fase (si no, daría la alternativa)
			if not Kinds.opens(found.thing.k, Clock.phase):
				return
			target = found
			mode = "walking"

func _operate(delta: float, w: Node, t: String) -> void:
	var b: Node = _operated_building(w, t)
	if b == null:
		_go_home(delta, w, 5.0)
		return
	var p: Vector3 = b.global_position + (global_position - b.global_position).normalized() * (b.radius + 1.0)
	if _move_to(p, delta, w, 0.6):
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
	_move_to(target_pos, delta, w, 1.0 if near == INF else 4.0)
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
	if _move_to(_home(), delta, w, 3.0):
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

func _animate(delta: float) -> void:
	var spd := _vel.length()
	model.mover(spd)
	if mode == "working" and spd < 0.6 and not target.is_empty():
		_encarar(target.thing.p, delta)
		faena.trabajar(target.thing, work_time / maxf(efficiency(), 0.1))
		return
	faena.parar()
	if _puesto != null and spd < 0.4:
		_encarar(_puesto.global_position, delta)
		var pose := "pose_agachado" if task() == "farm" and model.duracion("pose_agachado") > 0.0 else "pose_trabajando"
		model.actuar(pose, true)
		return
	if model.accion().begins_with("pose_") or spd > 0.6:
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
