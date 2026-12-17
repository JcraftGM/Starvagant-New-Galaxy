extends Node3D
## El rover: se fabrica en el garaje. V para subir/bajar. Rápido, no gasta la batería de
## RIKO (usa la suya, que se recarga al sol), y con el turbo del ala va aún más rápido.

var model: Node3D
var wheels: Array = []
var speed := 0.0
var heading := 0.0
var _wheel_a := 0.0
var lights: Array = []
var engine: AudioStreamPlayer3D

func _ready() -> void:
	model = Models.scene("rover")
	add_child(model)
	for i in 4:
		var w := model.find_child("Wheel%d" % i, true, false)
		if w:
			wheels.append([w, w.transform])
	for s in [-1, 1]:
		var l := SpotLight3D.new()
		l.position = Vector3(1.4, 0.9, s * 0.6)
		l.rotation_degrees = Vector3(0, -90, 0)
		l.rotate_object_local(Vector3.RIGHT, deg_to_rad(-12))
		l.spot_range = 22.0
		l.spot_angle = 32.0
		l.light_color = Color("fff1c8")
		l.light_energy = 0.0
		add_child(l)
		lights.append(l)
	engine = AudioStreamPlayer3D.new()
	engine.bus = "SFX"
	if ResourceLoader.exists("res://assets/audio/sfx/rover_loop.ogg"):
		var st: AudioStreamOggVorbis = load("res://assets/audio/sfx/rover_loop.ogg")
		st.loop = true
		engine.stream = st
	engine.volume_db = -10.0
	add_child(engine)

func _physics_process(delta: float) -> void:
	var w: Node = Game.world
	var p: Node = w.player
	var driving: bool = p.driving
	var input := Vector2.ZERO
	if driving and not get_tree().paused and not p.input_locked:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var cam: Node = w.camera_rig
	var dir: Vector3 = cam.right_flat() * input.x - cam.forward_flat() * input.y
	var max_s := 18.0
	if Game.has_upgrade("turbo") and Input.is_action_pressed("sprint"):
		max_s = 28.0
	if dir.length() > 0.1:
		var want := atan2(-dir.z, dir.x)
		heading = lerp_angle(heading, want, 1.0 - exp(-delta * 4.0))
		speed = lerpf(speed, max_s * minf(dir.length(), 1.0), 1.0 - exp(-delta * 2.0))
	else:
		speed = lerpf(speed, 0.0, 1.0 - exp(-delta * 3.0))
	var fwd := Vector3(cos(heading), 0, -sin(heading))
	var np := global_position + fwd * speed * delta
	if w.cfg.get("liquid", "water") != "ice" and w.is_liquid_at(np.x, np.z):
		np = global_position
		speed *= -0.3
	var r: Vector3 = w.resolve_collision(np, 1.2)
	if r.distance_to(np) > 0.05:
		speed *= 0.6
	np = r
	np.y = w.height_at(np.x, np.z)
	if w.cfg.get("liquid", "water") == "ice":
		np.y = maxf(np.y, w.gen.water)
	global_position = np
	# Inclinación según el terreno
	var hf: float = w.height_at(np.x + fwd.x * 1.2, np.z + fwd.z * 1.2)
	var hb: float = w.height_at(np.x - fwd.x * 1.2, np.z - fwd.z * 1.2)
	var pitch := atan2(hf - hb, 2.4)
	rotation = Vector3(0, heading, pitch)
	_wheel_a -= speed * delta / 0.42
	for e in wheels:
		e[0].transform = Transform3D(Basis(Vector3(0, 0, 1), _wheel_a) * e[1].basis, e[1].origin)
	var night := 1.0 - clampf((maxf(Clock.alfa_elevation(), 0) + maxf(Clock.omega_elevation(), 0)) * 4.0, 0.0, 1.0)
	for l in lights:
		l.light_energy = 3.0 * night if driving else 0.0
		l.visible = l.light_energy > 0.01
	if engine.stream:
		if driving and not engine.playing:
			engine.play()
		elif not driving and engine.playing:
			engine.stop()
		engine.pitch_scale = 0.7 + absf(speed) / 18.0 * 0.6
	if driving:
		p.global_position = global_position + Vector3.UP * 0.8
		Game.stats.distance = float(Game.stats.get("distance", 0.0)) + speed * delta
