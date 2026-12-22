extends "res://scripts/entities/creature.gd"
## Chispa de sombra: vive bajo los árboles que no dejan pasar la luz, también de día. Quiere la
## luz que lleva RIKO, no entra donde hay luz y el pulso la espanta. No da savia.

var task: Node                 # shield.gd

func _ready() -> void:
	kind = "chispa"
	super()
	kind = "shade"
	model.mesh = Models.mesh("creature_chispa", Color("9a6bff"))
	light.light_color = Color("8a5cff")
	light.omni_range = 3.0

func _process(delta: float) -> void:
	var w: Node = Game.world
	if w == null or task == null:
		return
	t += delta
	think -= delta
	fleeing = maxf(0.0, fleeing - delta)
	var p: Vector3 = w.player.global_position
	var to := p - global_position
	to.y = 0.0
	var here := Vector2(global_position.x, global_position.z)
	var spd := 2.2
	if think <= 0.0:
		think = randf_range(1.5, 4.0)
		goal = home + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
	var dir := goal - global_position
	if fleeing > 0.0:
		dir = -to
		spd = 7.5
	elif to.length() < 15.0 and not task.lit_at(Vector2(p.x, p.z)):
		dir = to + Vector3(sin(t * 2.6), 0, cos(t * 2.1)) * 2.0
		spd = 4.4
	dir.y = 0.0
	# La luz las echa hacia fuera
	var away: Vector2 = task.push_out(here)
	if away != Vector2.ZERO:
		dir = Vector3(away.x, 0, away.y)
		spd = 6.0
	vel = vel.lerp(dir.normalized() * spd if dir.length() > 0.4 else Vector3.ZERO, 1.0 - exp(-delta * 3.0))
	var np := global_position + vel * delta
	np.y = w.height_at(np.x, np.z) + 1.3 + sin(t * 2.3) * 0.35
	global_position = np
	if vel.length() > 0.2:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-vel.z, vel.x), 1.0 - exp(-delta * 8.0))
	light.light_energy = 0.7 + sin(t * 26.0) * 0.3
	if to.length() < 1.2 and fleeing <= 0.0 and not w.player.driving:
		fleeing = 3.5
		task.steal()

func on_pulse(_from: Vector3) -> void:
	fleeing = 4.0
	Game.world.add_child(preload("res://scripts/entities/fx.gd").burst(global_position, Color("9a6bff"), 10))
