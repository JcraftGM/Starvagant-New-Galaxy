extends Node3D
## Escena espacial reutilizable (menú, intro, viajes y final): fondo estrellado con
## nebulosas, ALFA y OMEGA, planetas del sistema y la nave.

var camera: Camera3D
var env: Environment
var noise: NoiseTexture2D
var alfa_star: MeshInstance3D
var omega_star: MeshInstance3D
var planets := {}
var ship: Node3D
var flash: ColorRect
var canvas: CanvasLayer
var subtitle: Label
var title: Label

const PLANET_LOOK := {
	"fronda": ["4f9a4a", "2a6a3a", "1c5a5a", "8affb0", 0.45, 0.0],
	"ceniza": ["5a4038", "2a1e1c", "ff5a1a", "ff9a5a", 0.35, 2.0],
	"nacar": ["e8f4ff", "9ac8e8", "3a7aa8", "bff0ff", 0.5, 0.0],
	"umbra": ["5a4a7a", "2a2440", "c25aff", "d59aff", 0.4, 0.8],
}

func _ready() -> void:
	noise = NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 512
	noise.height = 256
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	fn.fractal_octaves = 5
	noise.noise = fn
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("nebula_noise", noise)
	sky_mat.set_shader_parameter("top_color", Color("02040a"))
	sky_mat.set_shader_parameter("horizon_color", Color("060a18"))
	sky_mat.set_shader_parameter("ground_color", Color("02040a"))
	sky_mat.set_shader_parameter("star_amount", 1.2)
	sky_mat.set_shader_parameter("nebula_amount", 0.9)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("1a2030")
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	alfa_star = _star(Color("3f7bff"), Vector3(-260, 40, -500), 60.0)
	omega_star = _star(Color("ff4fc8"), Vector3(300, -20, -620), 48.0)
	_light(Color("8fb8ff"), Vector3(-260, 40, -500), 1.4)
	_light(Color("ff9fd6"), Vector3(300, -20, -620), 1.2)
	var i := 0
	for pid in PLANET_LOOK:
		var pos := Vector3(-60 + i * 50, -10 + (i % 2) * 14, -160 - i * 40)
		planets[pid] = _planet(pid, pos, 14.0 + i * 3.0)
		i += 1
	ship = Models.scene("ship_errante")
	add_child(ship)
	camera = Camera3D.new()
	camera.fov = 50
	camera.far = 3000
	add_child(camera)
	camera.current = true
	canvas = CanvasLayer.new()
	canvas.layer = 5
	add_child(canvas)
	flash = ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(flash)
	subtitle = UiTheme.label("", 26, Color.WHITE)
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle.position.y = -90
	subtitle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.custom_minimum_size = Vector2(1100, 0)
	subtitle.add_theme_constant_override("outline_size", 8)
	canvas.add_child(subtitle)
	title = UiTheme.label("", 64, Color.WHITE)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.grow_vertical = Control.GROW_DIRECTION_BOTH
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 12)
	title.modulate.a = 0.0
	canvas.add_child(title)

func _star(c: Color, pos: Vector3, r: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	m.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/star.gdshader")
	mat.set_shader_parameter("color", c)
	mat.set_shader_parameter("noise_tex", noise)
	m.material_override = mat
	m.position = pos
	add_child(m)
	return m

func _light(c: Color, from: Vector3, e: float) -> void:
	var l := DirectionalLight3D.new()
	l.light_color = c
	l.light_energy = e
	add_child(l)
	l.look_at_from_position(from, Vector3.ZERO, Vector3.UP)

func _planet(pid: String, pos: Vector3, r: float) -> MeshInstance3D:
	var look: Array = PLANET_LOOK[pid]
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 64
	sm.rings = 32
	m.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/planet.gdshader")
	mat.set_shader_parameter("col_a", Color(look[0]))
	mat.set_shader_parameter("col_b", Color(look[1]))
	mat.set_shader_parameter("col_sea", Color(look[2]))
	mat.set_shader_parameter("atmo", Color(look[3]))
	mat.set_shader_parameter("sea_level", look[4])
	mat.set_shader_parameter("emission_sea", look[5])
	mat.set_shader_parameter("noise_tex", noise)
	m.material_override = mat
	m.position = pos
	add_child(m)
	return m

func say(text: String, t: float = 4.0) -> void:
	subtitle.text = text
	subtitle.modulate.a = 1.0

func do_flash(dur: float = 0.8) -> void:
	flash.color.a = 1.0
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.0, dur)
	Sfx.play("jump", -2.0)
