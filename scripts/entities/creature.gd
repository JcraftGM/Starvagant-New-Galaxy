extends Node3D
## Fauna: "plumbo" (herbívoro pacífico que pasta) y "chispa" (fauna nocturna que roba
## energía y huye de la luz y del pulso). Las chispas del enjambre (`front`) no van a por RIKO,
## sino a por las máquinas: las manda scripts/systems/sky/swarm.gd.

var kind := "plumbo"
var home := Vector3.ZERO
var model: MeshInstance3D
var vel := Vector3.ZERO
var goal := Vector3.ZERO
var t := 0.0
var think := 0.0
var fleeing := 0.0
var hp := 1
var light: OmniLight3D
# Enjambre
var front: Node = null         # quien la mandó
var prey: Node = null          # máquina a la que va
var stuck: Node = null         # máquina a la que se ha pegado
var act := "go"                # go (de camino), stuck (bebiendo) o leave (se va)
var drunk := 0.0
var _hold := Vector3.ZERO      # punto de la máquina en el que se agarra
var _spd := 5.5
var _look := 0.0               # segundos hasta volver a mirar a dónde va
var _wait := 0.0
var _gone := 0.0

func _ready() -> void:
	model = MeshInstance3D.new()
	var mname := "creature_" + kind
	var tint := Color.WHITE
	if kind == "chispa" and Game.world and Game.world.cfg.has("hazard_tint"):
		tint = Color(Game.world.cfg.hazard_tint)
	model.mesh = Models.mesh(mname, tint)
	add_child(model)
	goal = home
	t = randf() * 10.0
	if kind == "chispa":
		light = OmniLight3D.new()
		light.light_color = Color(Game.world.cfg.get("hazard_tint", "#7af7ff")) if Game.world else Color("7af7ff")
		light.omni_range = 4.0
		light.light_energy = 1.2
		add_child(light)
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(delta: float) -> void:
	var w: Node = Game.world
	if w == null:
		return
	t += delta
	think -= delta
	match kind:
		"plumbo": _plumbo(delta, w)
		"chispa":
			if front != null:
				_swarm(delta, w)
			else:
				_chispa(delta, w)
		_: _plumbo(delta, w)

func _plumbo(delta: float, w: Node) -> void:
	if think <= 0.0:
		think = randf_range(2.0, 6.0)
		goal = home + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
	var p: Vector3 = w.player.global_position
	var away := global_position - p
	away.y = 0
	var spd := 1.4
	var to := goal - global_position
	to.y = 0
	if away.length() < 4.0:
		to = away
		spd = 4.0
	var target_v := to.normalized() * spd if to.length() > 0.5 else Vector3.ZERO
	vel = vel.lerp(target_v, 1.0 - exp(-delta * 3.0))
	var np := global_position + vel * delta
	if w.is_liquid_at(np.x, np.z):
		np = global_position
		think = 0.0
	np.y = w.height_at(np.x, np.z) + absf(sin(t * 8.0)) * 0.12 * clampf(vel.length(), 0.0, 1.0)
	global_position = np
	if vel.length() > 0.2:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-vel.z, vel.x), 1.0 - exp(-delta * 6.0))

func _chispa(delta: float, w: Node) -> void:
	var p: Vector3 = w.player.global_position + Vector3.UP * 1.2
	var to := p - global_position
	var day := Clock.phase != "night"
	fleeing = maxf(0.0, fleeing - delta)
	var lit: bool = w.colony.lit(global_position) or w.colony.lit(w.player.global_position)
	var spd := 5.5
	var sky: Node = w.systems.get_system("sky")
	if sky != null and not day:
		if not sky.zone_at("slow", global_position).is_empty():
			spd *= 0.25
		var bait: Dictionary = sky.zone_at("lure", global_position)
		if not bait.is_empty():
			_fly(bait.pos + Vector3(cos(t * 1.3), 0.6, sin(t * 1.3)) * 1.6 - global_position, spd, delta, w)
			return
		if sky.zone_at("hide", w.player.global_position).size() > 0:
			_fly(Vector3(cos(t * 0.4), 0, sin(t * 0.5)), spd * 0.4, delta, w)
			return
	var dir: Vector3
	if day or fleeing > 0.0 or lit or to.length() > 30.0:
		dir = -to.normalized() + Vector3(0, 0.3, 0)
		spd = 7.0
		if day and to.length() > 25.0:
			queue_free()
			return
	else:
		dir = to.normalized() + Vector3(sin(t * 3.0), cos(t * 2.3) * 0.3, cos(t * 2.7)) * 0.6
	_fly(dir, spd, delta, w)
	if to.length() < 1.2 and fleeing <= 0.0 and not w.player.driving:
		Game.use_energy(8.0)
		Sfx.play("zap", -4.0)
		Events.toast.emit(tr("toast_chispa_drain"), Color(0.5, 0.9, 1.0))
		fleeing = 4.0

func _fly(dir: Vector3, spd: float, delta: float, w: Node, top: float = 4.0) -> void:
	vel = vel.lerp(dir.normalized() * spd, 1.0 - exp(-delta * 2.5))
	var np := global_position + vel * delta
	var gh: float = w.height_at(np.x, np.z)
	np.y = clampf(np.y, gh + 0.8, gh + top)
	global_position = np
	model.rotation.y = atan2(-vel.z, vel.x)
	model.position.y = sin(t * 20.0) * 0.05
	if light:
		light.light_energy = 1.0 + sin(t * 30.0) * 0.4

# ------------------------------------------------------------------ enjambre
func _swarm(delta: float, w: Node) -> void:
	match act:
		"stuck":
			drunk += front.cfg.drink * delta
			global_position = _hold + Vector3(sin(t * 31.0), sin(t * 23.0), cos(t * 27.0)) * 0.05
			model.rotation.y += delta * 5.0
			light.light_energy = 2.2 + sin(t * 24.0) * 0.9
			if drunk >= front.cfg.fill:
				leave()
		"leave":
			_gone += delta
			_fly(global_position - front.center() + Vector3(0, 14, 0), 9.0, delta, w, 40.0)
			model.scale = Vector3.ONE * maxf(0.01, 1.0 - _gone / 4.0)
			if _gone > 4.0:
				queue_free()
		_:
			_look -= delta
			if _look <= 0.0:
				_look = randf_range(0.35, 0.6)
				_spd = front.speed_at(global_position)
				var next: Node = front.pick(self)
				if next != prey or prey == null:
					prey = next
					_aim(w)
			var sky: Node = front.sky
			var bait: Dictionary = sky.zone_at("lure", global_position)
			if not bait.is_empty():
				_fly(bait.pos + Vector3(cos(t * 1.3), 0.6, sin(t * 1.3)) * 1.6 - global_position, _spd, delta, w)
				return
			if prey == null or not is_instance_valid(prey):
				# Todo ocupado: da vueltas alrededor de la colonia hasta que se cansa.
				_wait += delta
				var c: Vector3 = front.center()
				var a := atan2(global_position.z - c.z, global_position.x - c.x) + 0.5
				_fly(c + Vector3(cos(a), 0.2, sin(a)) * (front.reach() + 6.0) - global_position, _spd * 0.8, delta, w)
				if _wait > front.cfg.patience:
					leave()
				return
			var to := _hold - global_position
			if to.length() < 0.7:
				front.grip(self, prey)
				return
			var sway := Vector3(sin(t * 3.0 + home.x), cos(t * 2.3) * 0.3, cos(t * 2.7 + home.z)) * clampf(to.length() / 12.0, 0.0, 0.6)
			_fly(to.normalized() + sway, _spd * clampf(to.length() / 2.0, 0.45, 1.0), delta, w, 8.0)

## Punto de la máquina en el que se agarrará: arriba y del lado de la cámara, para que se vea.
func _aim(w: Node) -> void:
	if prey == null:
		return
	var f: Vector3 = -w.camera_rig.forward_flat()
	var a := atan2(f.z, f.x) + randf_range(-0.8, 0.8)
	var y := clampf(prey._top() * 0.7, 1.0, 4.2)
	_hold = prey.global_position + Vector3(cos(a), 0, sin(a)) * prey.radius * 0.75 + Vector3.UP * y

func hold(b: Node) -> void:
	act = "stuck"
	stuck = b
	drunk = 0.0
	if not b.tree_exiting.is_connected(leave):
		b.tree_exiting.connect(leave)

func leave() -> void:
	if act == "leave":
		return
	if stuck != null:
		if stuck.tree_exiting.is_connected(leave):
			stuck.tree_exiting.disconnect(leave)
		front.let_go(self)
	prey = null
	act = "leave"

func on_pulse(from: Vector3) -> void:
	if kind == "chispa":
		if front != null:
			if act == "leave":
				return
			front.freed(self)
		Game.add_item("sap", 1, global_position)
		Quests.on_event("chispa", "", 1)
		var fx = preload("res://scripts/entities/fx.gd").burst(global_position, Color(0.5, 1.0, 1.0), 16)
		Game.world.add_child(fx)
		queue_free()
	else:
		think = 0.0
		goal = global_position + (global_position - from).normalized() * 8.0
