extends Node3D
## RIKO, el robot protagonista. Movimiento relativo a la cámara, recolección, batería,
## pulso contra la fauna nocturna, escáner de piezas y animación procedural.

const RADIUS := 0.45
const REACH := 2.4

var speed := 6.5
var sprint_speed := 10.0
var velocity := Vector3.ZERO
var facing := Vector3.FORWARD
var model: Node3D
var parts := {}
var lantern: OmniLight3D
var aura: OmniLight3D
var target := {}             # cosa a la vista
var target_building: Node = null
var harvesting := {}         # objetivo en curso
var harvest_t := 0.0
var harvest_time := 1.0
var driving := false
var input_locked := false
var _anim_t := 0.0
var _wheel_angle := 0.0
var _scan_cd := 0.0
var _pulse_cd := 0.0
var _query_t := 0.0
var _blink := 0.0
var _step_sfx := 0.0
var _low_warned := false

signal harvested(result: Dictionary)

func _ready() -> void:
	model = Models.scene("robot")
	add_child(model)
	for n in ["Body", "Head", "Eye", "Wheel", "ArmL", "ArmR", "Antenna"]:
		var node := model.find_child(n, true, false)
		if node:
			parts[n] = node
			parts[n + "_rest"] = node.transform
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
	var spd := speed * (1.15 if Game.has_upgrade("speed") else 1.0)
	var sprinting: bool = Input.is_action_pressed("sprint") and dir.length() > 0.1 and Game.battery > 0.0
	if sprinting:
		spd = sprint_speed * (1.15 if Game.has_upgrade("speed") else 1.0)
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
	if w.cfg.get("liquid", "water") == "ice":
		np.y = maxf(np.y, w.gen.water)
	global_position = np
	var moved := Vector2(np.x - old.x, np.z - old.z).length()
	Game.stats.distance = float(Game.stats.get("distance", 0.0)) + moved
	if velocity.length() > 0.3:
		facing = facing.slerp(Vector3(velocity.x, 0, velocity.z).normalized(), 1.0 - exp(-delta * 10.0)).normalized()
	model.rotation.y = atan2(-facing.z, facing.x)  # el modelo mira a +X
	_animate(delta, moved / maxf(delta, 0.0001))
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
	var sf := Clock.solar_factor()
	if sf > 0.0:
		Game.charge(delta * 1.6 * sf * (0.35 if _in_dark() else 1.0))
	if w.colony.near_charger(global_position):
		Game.charge(delta * 12.0)
	if Game.battery < Game.battery_max * 0.15 and not _low_warned:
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
	# Cosecha en curso
	if not harvesting.is_empty():
		var t: Dictionary = harvesting.thing
		if not t.alive or Vector2(t.p.x - global_position.x, t.p.z - global_position.z).length() > REACH + 1.5 + Kinds.collide_radius(t.k) * t.s:
			harvesting = {}
		else:
			var to: Vector3 = t.p - global_position
			to.y = 0
			if to.length() > 0.1:
				facing = facing.slerp(to.normalized(), 1.0 - exp(-delta * 10.0)).normalized()
			harvest_t += delta
			if harvest_t >= harvest_time:
				var res: Dictionary = w.harvest(harvesting)
				harvesting = {}
				Sfx.play("pop", -6.0)
				harvested.emit(res)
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

func _in_dark() -> bool:
	var w: Node = Game.world
	var b: String = w.gen.biome(global_position.x, global_position.z, global_position.y)
	return w.cfg.biomes.get(b, {}).get("dark", 0.0) > 0.3

func interact() -> void:
	if target_building != null:
		Events.open_station.emit(target_building)
		Sfx.play("click", -8.0)
		return
	if target.is_empty():
		return
	var t: Dictionary = target.thing
	var kd := Kinds.get_kind(t.k)
	if kd.has("need") and not Clock.phase in kd.need and kd.get("alt", {}).is_empty():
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
	if harvesting.is_empty():
		return -1.0
	return clampf(harvest_t / harvest_time, 0.0, 1.0)

func pulse() -> void:
	if _pulse_cd > 0.0:
		return
	if not Game.use_energy(4.0):
		Events.toast.emit(tr("toast_no_energy"), Color(1, 0.5, 0.4))
		return
	_pulse_cd = 1.2
	aura.light_energy = 6.0
	aura.visible = true
	Sfx.play("pulse", -4.0)
	var fx := preload("res://scripts/entities/fx.gd").ring(global_position + Vector3.UP * 0.6, Color(0.5, 0.9, 1.0), 8.0)
	Game.world.add_child(fx)
	for c in Game.world.creatures.get_children():
		if c.has_method("on_pulse") and c.global_position.distance_to(global_position) < 8.5:
			c.on_pulse(global_position)

func scan() -> void:
	if _scan_cd > 0.0:
		return
	if not Game.use_energy(2.0):
		return
	_scan_cd = 3.0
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

func _animate(delta: float, spd: float) -> void:
	_anim_t += delta
	var moving := clampf(spd / 6.5, 0.0, 1.6)
	_wheel_angle -= spd * delta / 0.32
	if parts.has("Wheel"):
		var r: Transform3D = parts["Wheel_rest"]
		parts.Wheel.transform = Transform3D(Basis(Vector3(0, 0, 1), _wheel_angle) * r.basis, r.origin)
	var bob := sin(_anim_t * 2.0) * 0.03 + sin(_anim_t * 14.0) * 0.012 * moving
	var lean := -0.18 * moving
	if parts.has("Body"):
		var rb: Transform3D = parts["Body_rest"]
		parts.Body.transform = Transform3D(Basis(Vector3(0, 0, 1), lean) * rb.basis, rb.origin + Vector3(0, bob, 0))
	var hp := harvest_progress()
	if parts.has("Head"):
		var rh: Transform3D = parts["Head_rest"]
		var tilt := sin(_anim_t * 0.7) * 0.08
		if hp >= 0.0:
			tilt = -0.25
		parts.Head.transform = Transform3D(Basis(Vector3(1, 0, 0), sin(_anim_t * 0.5) * 0.06) * Basis(Vector3(0, 0, 1), tilt + lean * 0.5) * rh.basis, rh.origin + Vector3(lean * 0.4, bob, 0))
	if parts.has("Eye"):
		var re: Transform3D = parts["Eye_rest"]
		_blink -= delta
		var sy := 1.0
		if _blink < 0.12:
			sy = 0.15
		if _blink < 0.0:
			_blink = randf_range(2.0, 5.0)
		var rot := Basis(Vector3(0, 0, 1), lean * 0.5)
		parts.Eye.transform = Transform3D(rot * re.basis.scaled(Vector3(1, sy, 1)), rot * (re.origin - Vector3(0, 0.75, 0)) + Vector3(0, 0.75 + bob, 0))
	for side in ["ArmL", "ArmR"]:
		if not parts.has(side):
			continue
		var ra: Transform3D = parts[side + "_rest"]
		var s := 1.0 if side == "ArmL" else -1.0
		var swing := sin(_anim_t * 9.0 + (0.0 if s > 0 else PI)) * 0.5 * moving
		if hp >= 0.0:
			swing = -1.3 + sin(_anim_t * 18.0 + (0.0 if s > 0 else 1.2)) * 0.6
		parts[side].transform = Transform3D(Basis(Vector3(0, 0, 1), swing) * Basis(Vector3(1, 0, 0), s * 0.15) * ra.basis, ra.origin + Vector3(0, bob, 0))
	if parts.has("Antenna"):
		var rn: Transform3D = parts["Antenna_rest"]
		parts.Antenna.transform = Transform3D(Basis(Vector3(1, 0, 0), sin(_anim_t * 5.0) * 0.12 * (0.3 + moving)) * Basis(Vector3(0, 0, 1), -lean * 1.5) * rn.basis, rn.origin + Vector3(0, bob, 0))
