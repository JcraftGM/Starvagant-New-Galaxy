extends Node3D
## RIKO, el robot protagonista. Movimiento relativo a la cámara, recolección, batería,
## pulso contra la fauna nocturna y escáner de piezas. El cuerpo es un RobotRig (creador de
## personajes del Starvagant original).

const RADIUS := 0.45
const REACH := 2.4
const PULSE := 8.5             # metros que alcanza el pulso

var speed := 6.5
var sprint_speed := 10.0
var velocity := Vector3.ZERO
var facing := Vector3.FORWARD
var model: RobotRig
var faena: RobotFaena
var lantern: OmniLight3D
var aura: OmniLight3D
var target := {}             # cosa a la vista
var target_building: Node = null
var target_act := {}         # acción de una mecánica a mano (GameSystem.interaction)
var acting := {}             # la que se está haciendo, si hay que esperar
var act_t := 0.0
var harvesting := {}         # objetivo en curso
var harvest_t := 0.0
var harvest_time := 1.0
var driving := false
var input_locked := false
var _scan_cd := 0.0
var _pulse_cd := 0.0
var _query_t := 0.0
var _step_sfx := 0.0
var _low_warned := false

signal harvested(result: Dictionary)

func _ready() -> void:
	model = RobotRig.crear("riko")
	add_child(model)
	faena = RobotFaena.crear(model)
	add_child(faena)
	lantern = OmniLight3D.new()
	lantern.position = Vector3(0.6, 1.7, 0)
	lantern.light_color = Color("d8fff6")
	lantern.omni_range = 9.0
	lantern.light_energy = 0.0
	lantern.shadow_enabled = false
	add_child(lantern)
	aura = OmniLight3D.new()
	aura.position = Vector3(0, 2.5, 0)
	aura.light_color = Color("9ad8ff")
	aura.omni_range = 5.0
	aura.light_energy = 0.0
	add_child(aura)

func _physics_process(delta: float) -> void:
	if driving:
		return
	var w: Node = Game.world
	if w == null:
		return
	var input := Vector2.ZERO
	if not input_locked and not get_tree().paused:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var cam: Node = w.camera_rig
	var dir: Vector3 = (cam.right_flat() * input.x - cam.forward_flat() * input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var boost: float = (1.15 if Game.has_upgrade("speed") else 1.0) * w.systems.mult("move_speed")
	var spd := speed * boost
	var sprinting: bool = Input.is_action_pressed("sprint") and dir.length() > 0.1 and Game.battery > 0.0
	if sprinting:
		spd = sprint_speed * boost
		Game.use_energy(1.2 * delta)
	if Game.battery <= 0.0:
		spd = 3.0
	var target_v: Vector3 = dir * spd
	velocity = velocity.lerp(target_v, 1.0 - exp(-delta * 12.0))
	var old := global_position
	var np := global_position + velocity * delta
	# No entrar en líquido profundo (salvo hielo)
	if w.cfg.get("liquid", "water") != "ice" and w.is_liquid_at(np.x, np.z):
		np = global_position
		velocity *= 0.2
	np = w.resolve_collision(np, RADIUS)
	np.y = w.height_at(np.x, np.z)
	if w.cfg.get("liquid", "water") == "ice" and w.interior == null:
		np.y = maxf(np.y, w.gen.water)
	global_position = np
	var moved := Vector2(np.x - old.x, np.z - old.z).length()
	Game.stats.distance = float(Game.stats.get("distance", 0.0)) + moved
	if velocity.length() > 0.3:
		_girar(velocity, delta)
	model.rotation.y = atan2(-facing.z, facing.x)  # el modelo mira a +X
	_animate(moved / maxf(delta, 0.0001))
	if moved > 0.05:
		_step_sfx -= moved
		if _step_sfx <= 0.0:
			_step_sfx = 2.2
			Sfx.play("step", -18.0, randf_range(0.9, 1.1))

func _process(delta: float) -> void:
	var w: Node = Game.world
	if w == null or driving:
		return
	_scan_cd = maxf(0.0, _scan_cd - delta)
	_pulse_cd = maxf(0.0, _pulse_cd - delta)
	# Carga solar
	var sf := Clock.solar_factor() if w.interior == null else 0.0
	if sf > 0.0:
		Game.charge(delta * 1.6 * sf * (0.35 if _in_dark() else 1.0))
	if w.colony.near_charger(global_position):
		Game.charge(delta * 12.0)
	if Game.battery < Game.battery_max * 0.15 and not _low_warned and w.interior == null:
		_low_warned = true
		Events.say.emit(Data.game.ai_name, tr("say_low_battery"))
	elif Game.battery > Game.battery_max * 0.4:
		_low_warned = false
	# Linterna
	var night := 1.0 - clampf((maxf(Clock.alfa_elevation(), 0) + maxf(Clock.omega_elevation(), 0)) * 4.0, 0.0, 1.0)
	var dark := maxf(night, 0.6 if _in_dark() else 0.0)
	var lr := 16.0 if Game.has_upgrade("lantern") else 9.0
	lantern.omni_range = lr
	lantern.light_energy = lerpf(lantern.light_energy, dark * (2.2 if Game.has_upgrade("lantern") else 1.2), 1.0 - exp(-delta * 3.0))
	lantern.visible = lantern.light_energy > 0.02
	aura.light_energy = maxf(0.0, aura.light_energy - delta * 3.0)
	aura.visible = aura.light_energy > 0.01
	# Buscar objetivo
	_query_t -= delta
	if _query_t <= 0.0:
		_query_t = 0.1
		target = w.nearest_thing(global_position, facing, REACH)
		target_building = w.colony.nearest_building(global_position, 3.2)
		if not target.is_empty() and target_building != null:
			var dt: float = (target.thing.p - global_position).length()
			var db: float = (target_building.global_position - global_position).length() - target_building.radius
			if db < dt:
				target = {}
			else:
				target_building = null
		_offer(w)
	_tick_act(delta)
	# Cosecha en curso
	if not harvesting.is_empty():
		var t: Dictionary = harvesting.thing
		if not t.alive or Vector2(t.p.x - global_position.x, t.p.z - global_position.z).length() > REACH + 1.5 + Kinds.collide_radius(t.k) * t.s:
			harvesting = {}
		else:
			var to: Vector3 = t.p - global_position
			to.y = 0
			if to.length() > 0.1:
				_girar(to, delta)
			# Las matas no chocan: se aparta un paso para que la hoz tenga sitio
			var sitio: float = 1.35 * float(t.s)
			if RobotFaena.modo_para(t.k) == "segar" and to.length() < sitio and velocity.length() < 0.6:
				var atras := (-to if to.length() > 0.05 else -facing).normalized()
				var q: Vector3 = w.resolve_collision(global_position + atras * delta * 2.5, RADIUS)
				if not w.is_liquid_at(q.x, q.z):
					q.y = w.height_at(q.x, q.z)
					global_position = q
			harvest_t += delta
			if harvest_t >= harvest_time:
				var res: Dictionary = w.harvest(harvesting)
				harvesting = {}
				Sfx.play("pop", -6.0)
				harvested.emit(res)
				if res.has("part"):
					faena.parar()
					model.actuar("recoger")
				if res.has("lore") and res.lore != "":
					Events.say.emit(_lore_speaker(res.kind), tr(res.lore))
				if res.has("part"):
					Events.say.emit(Data.game.ai_name, tr("say_part_" + res.part))
	if input_locked or get_tree().paused or w.hud.build_ctrl.active:
		return
	if Input.is_action_just_pressed("interact") or (Input.is_action_just_pressed("click") and not _ui_hovered()):
		interact()
	if Input.is_action_just_pressed("pulse"):
		pulse()
	if Input.is_action_just_pressed("scan"):
		scan()

func _ui_hovered() -> bool:
	var c := get_viewport().gui_get_hovered_control()
	return c != null and c.mouse_filter != Control.MOUSE_FILTER_IGNORE

func _lore_speaker(kind: String) -> String:
	match kind:
		"probe": return tr("speaker_probe")
		"echo", "altar": return tr("speaker_echo")
	return Data.game.ai_name

## Lo que ofrecen las mecánicas aquí. Gana lo que esté más cerca.
func _offer(w: Node) -> void:
	target_act = w.systems.interaction(global_position, facing)
	if target_act.is_empty():
		return
	var d := INF
	if target_building != null:
		d = _flat(target_building.global_position) - target_building.radius
	elif not target.is_empty():
		d = _flat(target.thing.p) - Kinds.collide_radius(target.thing.k) * target.thing.s
	if target_act.dist <= d:
		target = {}
		target_building = null
	else:
		target_act = {}

func _flat(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

## Acción que pide mantenerse un rato en el sitio. Alejarse la corta.
func _tick_act(delta: float) -> void:
	if acting.is_empty():
		return
	if _flat(acting.from) > 1.6 or input_locked:
		acting = {}
		return
	if velocity.length() < 0.6 and _flat(acting.pos) > 0.3:
		_girar(acting.pos - global_position, delta)
	act_t += delta
	var k := clampf(act_t / acting.hold, 0.0, 1.0)
	if acting.has("during"):
		acting.during.call(delta, k)
	if k >= 1.0 and not acting.is_empty():
		var done: Callable = acting.act
		acting = {}
		done.call()

func _do_act() -> void:
	start_act(target_act)

## Hace una acción con la forma de GameSystem.interaction (también la llaman las mecánicas que
## tienen su propia tecla).
func start_act(a: Dictionary) -> void:
	if a.get("no", "") != "":
		Events.toast.emit(a.no, Color(1, 0.8, 0.5))
		Sfx.play("deny", -6.0)
		return
	var hacia: Vector3 = a.pos - global_position
	if Vector2(hacia.x, hacia.z).length() > 0.2:
		facing = Vector3(hacia.x, 0, hacia.z).normalized()
	if a.get("anim", "interactuar") != "":
		model.actuar(a.get("anim", "interactuar"))
	if a.get("hold", 0.0) <= 0.0:
		a.act.call()
		return
	acting = a.merged({"from": global_position})
	act_t = 0.0

func _in_dark() -> bool:
	var w: Node = Game.world
	if w.interior != null:
		return true
	var b: String = w.gen.biome(global_position.x, global_position.z, global_position.y)
	return w.cfg.biomes.get(b, {}).get("dark", 0.0) > 0.3

func interact() -> void:
	if target_building != null:
		var hacia: Vector3 = target_building.global_position - global_position
		facing = Vector3(hacia.x, 0, hacia.z).normalized() if hacia.length() > 0.1 else facing
		model.actuar("interactuar")
		Events.open_station.emit(target_building)
		Sfx.play("click", -8.0)
		return
	if not target_act.is_empty():
		if acting.is_empty():
			_do_act()
		return
	if target.is_empty():
		return
	var t: Dictionary = target.thing
	var kd := Kinds.get_kind(t.k)
	if not Kinds.opens(t.k, Clock.phase) and kd.get("alt", {}).is_empty():
		Events.toast.emit(tr("toast_need_phase_" + kd.need[0]), Color(1, 0.8, 0.5))
		return
	var cost: float = kd.get("energy", 1.0)
	if Game.battery < cost and cost > 0.0:
		Events.toast.emit(tr("toast_no_energy"), Color(1, 0.5, 0.4))
		Sfx.play("deny", -6.0)
		return
	Game.use_energy(cost)
	harvesting = target
	harvest_t = 0.0
	var mult := 1.5 if Game.has_upgrade("harvest") else 1.0
	harvest_time = kd.get("time", 1.0) / mult
	Sfx.play("harvest_" + _verb_sound(t.k), -8.0)

func _verb_sound(k: String) -> String:
	match k:
		"tree", "log", "glowtree", "giant", "ashtree", "frost", "stormtree": return "wood"
		"rock", "ore_iron", "ore_copper", "crystal", "sulfur", "obsidian", "titanium", "ice", "coral", "exotic": return "stone"
	return "soft"

func harvest_progress() -> float:
	if not acting.is_empty():
		return clampf(act_t / acting.hold, 0.0, 1.0)
	if harvesting.is_empty():
		return -1.0
	return clampf(harvest_t / harvest_time, 0.0, 1.0)

func pulse() -> void:
	if _pulse_cd > 0.0:
		return
	var inside: Node = Game.world.interior
	if inside != null and inside.has_method("pulse_blocked") and inside.pulse_blocked():
		Events.toast.emit(tr("toast_no_pulse"), Color(1, 0.8, 0.5))
		return
	if not Game.use_energy(4.0):
		Events.toast.emit(tr("toast_no_energy"), Color(1, 0.5, 0.4))
		return
	_pulse_cd = 1.2
	model.gesto("guantes_martillo", 1.3)
	model.destello(Color("7fe8ff"), 0.7, 0.5)
	aura.light_energy = 6.0
	aura.visible = true
	Sfx.play("pulse", -4.0)
	var fx := preload("res://scripts/entities/fx.gd").ring(global_position + Vector3.UP * 0.6, Color(0.5, 0.9, 1.0), 8.0)
	Game.world.add_child(fx)
	for c in Game.world.creatures.get_children():
		if c.has_method("on_pulse") and c.global_position.distance_to(global_position) < PULSE:
			c.on_pulse(global_position)
	Game.world.systems.on_pulse(global_position)

func scan() -> void:
	if _scan_cd > 0.0:
		return
	if Game.world.interior != null:
		Events.toast.emit(tr("toast_not_inside"), Color(1, 0.8, 0.5))
		return
	if not Game.use_energy(2.0):
		return
	_scan_cd = 3.0
	model.gesto("gesto_reloj", 1.4)
	Sfx.play("scan", -6.0)
	var w: Node = Game.world
	var best := {}
	var best_d := INF
	var want := Quests.scan_target_kind()
	for f in w.features:
		if Game.planet_state().harvested.has(f.id):
			continue
		if want != "" and f.kind != want:
			continue
		if f.kind == "part" and not Game.has_upgrade("scanner") and not Quests.is_next_part(f.part):
			continue
		var d: float = f.pos.distance_to(Vector2(global_position.x, global_position.z))
		if d < best_d:
			best_d = d
			best = f
	if best.is_empty():
		Events.toast.emit(tr("toast_scan_nothing"), Color(0.7, 0.9, 1))
		return
	w.hud.show_scan(best, best_d)

## Gira hacia una dirección por el camino corto (también si está justo a la espalda).
func _girar(hacia: Vector3, delta: float) -> void:
	var a := lerp_angle(atan2(-facing.z, facing.x), atan2(-hacia.z, hacia.x), 1.0 - exp(-delta * 10.0))
	facing = Vector3(cos(a), 0, -sin(a))

func _animate(spd: float) -> void:
	model.mover(spd)
	if not harvesting.is_empty() and spd < 0.6:
		faena.trabajar(harvesting.thing, harvest_time)
		return
	faena.parar()
	# Al echar a andar se corta lo que estuviera haciendo
	if spd > 0.6 and model.accion() != "":
		model.soltar()

## Subir al deslizador o bajar: sentado a los mandos, colocado por el vehículo.
func set_driving(v: bool) -> void:
	driving = v
	harvesting = {}
	acting = {}
	velocity = Vector3.ZERO
	faena.parar()
	model.mover(0.0)
	model.mirar(null)
	rotation = Vector3.ZERO
	model.gestos = not v
	lantern.visible = false
	if v:
		model.rotation.y = 0.0
		model.actuar("pose_sentado", true)
	else:
		model.soltar()
