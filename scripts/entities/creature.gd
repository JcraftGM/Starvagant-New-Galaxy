extends Node3D
## Fauna: "plumbo" (herbívoro pacífico que pasta) y "chispa" (fauna nocturna que roba
## energía y huye de la luz y del pulso).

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
var stuck: Node = null         # edificio al que se ha pegado (ver scripts/systems/sky.gd)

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
		"chispa": _chispa(delta, w)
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
	var dir: Vector3
	if day or fleeing > 0.0 or lit or to.length() > 30.0:
		dir = -to.normalized() + Vector3(0, 0.3, 0)
		spd = 7.0
		if day and to.length() > 25.0:
			queue_free()
			return
	else:
		dir = to.normalized() + Vector3(sin(t * 3.0), cos(t * 2.3) * 0.3, cos(t * 2.7)) * 0.6
	vel = vel.lerp(dir.normalized() * spd, 1.0 - exp(-delta * 2.5))
	var np := global_position + vel * delta
	var gh: float = w.height_at(np.x, np.z)
	np.y = clampf(np.y, gh + 0.8, gh + 4.0)
	global_position = np
	model.rotation.y = atan2(-vel.z, vel.x)
	model.position.y = sin(t * 20.0) * 0.05
	if light:
		light.light_energy = 1.0 + sin(t * 30.0) * 0.4
	if to.length() < 1.2 and fleeing <= 0.0 and not w.player.driving:
		Game.use_energy(8.0)
		Sfx.play("zap", -4.0)
		Events.toast.emit(tr("toast_chispa_drain"), Color(0.5, 0.9, 1.0))
		fleeing = 4.0

func on_pulse(from: Vector3) -> void:
	if kind == "chispa":
		Game.add_item("sap", 1, global_position)
		Quests.on_event("chispa", "", 1)
		var fx = preload("res://scripts/entities/fx.gd").burst(global_position, Color(0.5, 1.0, 1.0), 16)
		Game.world.add_child(fx)
		queue_free()
	else:
		think = 0.0
		goal = global_position + (global_position - from).normalized() * 8.0
