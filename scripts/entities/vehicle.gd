extends Node3D
## El rover: un deslizador abierto del Starvagant original que flota. Se fabrica en el garaje. V para subir/bajar. Rápido, no gasta la batería de
## RIKO (usa la suya, que se recarga al sol), y con el turbo del ala va aún más rápido.

var model: Node3D
var cuerpo: Node3D            # lo que flota y se inclina: nave y piloto
var asiento := Vector3(0.05, 1.2, 0)
var speed := 0.0
var heading := 0.0
var _t := 0.0
var _alabeo := 0.0
var _cabeceo := 0.0
var _polvo: CPUParticles3D
var lights: Array = []
var engine: AudioStreamPlayer3D

func _ready() -> void:
	cuerpo = Node3D.new()
	add_child(cuerpo)
	model = Models.scene("rover")
	cuerpo.add_child(model)
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/objetos_original.json"))
	var a: Array = datos.vehiculos.rover.asientos[0]
	# El asiento es donde van las caderas; el origen del robot sentado queda entre sus pies
	var piernas: Vector3 = Game.world.player.model.piernas()
	asiento = Vector3(a[0] + piernas.x, a[1] - piernas.y, a[2])
	_polvo = CPUParticles3D.new()
	_polvo.amount = 28
	_polvo.lifetime = 0.9
	_polvo.local_coords = false
	_polvo.position = Vector3(-1.0, 0.15, 0)
	_polvo.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_polvo.emission_box_extents = Vector3(0.9, 0.05, 0.6)
	_polvo.direction = Vector3.UP
	_polvo.spread = 80.0
	_polvo.initial_velocity_min = 0.6
	_polvo.initial_velocity_max = 1.8
	_polvo.gravity = Vector3(0, -0.8, 0)
	_polvo.scale_amount_min = 0.12
	_polvo.scale_amount_max = 0.34
	var bola := SphereMesh.new()
	bola.radius = 0.5
	bola.height = 1.0
	bola.radial_segments = 6
	bola.rings = 3
	_polvo.mesh = bola
	var mp := StandardMaterial3D.new()
	mp.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mp.albedo_color = Color(0.85, 0.88, 0.8, 0.22)
	mp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_polvo.material_override = mp
	_polvo.emitting = false
	add_child(_polvo)
	for s in [-1, 1]:
		var l := SpotLight3D.new()
		l.position = Vector3(1.4, 0.9, s * 0.6)
		l.rotation_degrees = Vector3(0, -90, 0)
		l.rotate_object_local(Vector3.RIGHT, deg_to_rad(-12))
		l.spot_range = 22.0
		l.spot_angle = 32.0
		l.light_color = Color("fff1c8")
		l.light_energy = 0.0
		cuerpo.add_child(l)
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
	if w == null:   # viajando a otro planeta
		return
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
	var giro := 0.0
	var antes := speed
	if dir.length() > 0.1:
		var want := atan2(-dir.z, dir.x)
		giro = angle_difference(heading, want)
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
	# Flota, se tumba en las curvas y levanta el morro al acelerar
	_t += delta
	var k := 1.0 - exp(-delta * 5.0)
	_alabeo = lerpf(_alabeo, clampf(-giro, -1.0, 1.0) * 0.4 * clampf(absf(speed) / 12.0, 0.0, 1.0), k)
	_cabeceo = lerpf(_cabeceo, clampf((speed - antes) / maxf(delta, 0.001) * 0.006, -0.14, 0.14), k)
	cuerpo.position.y = sin(_t * 2.1) * 0.05 + (0.08 if driving else 0.0)
	cuerpo.rotation = Vector3(_alabeo + sin(_t * 1.3) * 0.012, 0, _cabeceo)
	_polvo.emitting = absf(speed) > 4.0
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
		p.global_transform = cuerpo.global_transform * Transform3D(Basis.IDENTITY, asiento)
		Game.stats.distance = float(Game.stats.get("distance", 0.0)) + speed * delta
