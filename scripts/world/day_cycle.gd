extends Node
## Luces, cielo y niebla según la hora: ALFA URIANA (azul) y OMEGA URIANA (rosa).
## Aunque el planeta domine con su color (verde en FRONDA), siempre quedan trazos
## azules y rosas en la luz, la niebla y el cielo que indican la hora.

const ALFA_COLOR := Color("b4cdff")
const OMEGA_COLOR := Color("ffb4dc")
const NIGHT_AMBIENT := Color("0f2a2e")

var cfg: Dictionary
var alfa: DirectionalLight3D
var omega: DirectionalLight3D
var starlight: DirectionalLight3D
var env: Environment
var world_env: WorldEnvironment
var sky_mat: ShaderMaterial
var fog_base: Color
var ambient_base: Color
var sky_tint: Color
var _wind_t := 0.0
var ssao_on := true
var cam_distance := 55.0

func setup(p_cfg: Dictionary) -> void:
	cfg = p_cfg
	fog_base = Color(cfg.get("fog_color", "#3f7a52"))
	ambient_base = Color(cfg.get("ambient", "#2f5a44"))
	sky_tint = Color(cfg.get("sky_tint", "#64c38a"))

	alfa = DirectionalLight3D.new()
	alfa.name = "AlfaUriana"
	alfa.light_color = ALFA_COLOR
	alfa.shadow_enabled = true
	alfa.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	alfa.directional_shadow_max_distance = 140.0
	alfa.shadow_blur = 1.2
	alfa.light_angular_distance = 0.8
	add_child(alfa)

	omega = DirectionalLight3D.new()
	omega.name = "OmegaUriana"
	omega.light_color = OMEGA_COLOR
	omega.shadow_enabled = true
	omega.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	omega.directional_shadow_max_distance = 140.0
	omega.shadow_blur = 1.5
	omega.light_angular_distance = 1.2
	add_child(omega)

	starlight = DirectionalLight3D.new()
	starlight.name = "Starlight"
	starlight.light_color = Color("6aa7c8")
	starlight.shadow_enabled = false
	starlight.rotation_degrees = Vector3(-60, 30, 0)
	starlight.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(starlight)

	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 256
	noise.height = 256
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	noise.noise = fn
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("nebula_noise", noise)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(1, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(5, 0.6)
	ssao_on = Loc.get_setting("video", "ssao", true)
	env.ssao_enabled = ssao_on
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.4
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	update_now()

func _process(delta: float) -> void:
	_wind_t += delta
	RenderingServer.global_shader_parameter_set("wind_time", _wind_t)
	update_now()

func update_now() -> void:
	var h := Clock.hour
	var ea := Clock.alfa_elevation(h)
	var eo := Clock.omega_elevation(h)
	_place_sun(alfa, ea, _arc_t(h, -0.6, 10.6), 75.0, 20.0)
	_place_sun(omega, eo, _arc_t(h, 6.4, 17.6), 62.0, -35.0)
	var ka := smoothstep(-0.02, 0.18, ea)
	var ko := smoothstep(-0.02, 0.18, eo)
	alfa.light_energy = 1.35 * ka
	omega.light_energy = 1.15 * ko
	alfa.visible = ka > 0.001
	omega.visible = ko > 0.001
	# Sombra principal: la estrella más alta; en la mezcla, doble sombra.
	var mixed := Clock.phase == "mixed"
	alfa.shadow_enabled = ka > 0.05 and (ea >= eo or mixed)
	omega.shadow_enabled = ko > 0.05 and (eo > ea or mixed)
	alfa.shadow_opacity = 0.85 if not mixed else 0.6
	omega.shadow_opacity = 0.85 if not mixed else 0.6
	var day := clampf(maxf(ka, ko), 0.0, 1.0)
	var night := 1.0 - day
	starlight.light_energy = 0.22 * night
	starlight.visible = night > 0.01
	RenderingServer.global_shader_parameter_set("night_glow", night)

	# Tinte de la luz del día: mezcla azul/rosa según qué estrella domina
	var wa := ka / maxf(ka + ko, 0.001)
	var sun_col := ALFA_COLOR.lerp(OMEGA_COLOR, 1.0 - wa) if day > 0.0 else Color("4a8a8a")
	RenderingServer.global_shader_parameter_set("sun_tint", sun_col)

	# Ambiente: color del planeta + trazo de la estrella dominante
	var amb := ambient_base.lerp(sun_col, 0.22) * (0.55 + 0.45 * day)
	amb = amb.lerp(NIGHT_AMBIENT, night * 0.75)
	env.ambient_light_color = amb
	env.ambient_light_energy = 0.9 + 0.5 * night

	# Niebla: verde del planeta con un velo azul o rosa
	var fog := fog_base.lerp(sun_col, 0.18 + 0.1 * (1.0 if mixed else 0.0))
	fog = fog.lerp(Color("0b1f24"), night * 0.8)
	env.fog_light_color = fog
	env.fog_light_energy = 0.8 + 0.4 * day
	env.fog_density = 0.85
	env.fog_depth_begin = cam_distance + 12.0
	env.fog_depth_end = cam_distance + 150.0

	# Cielo
	var top := sky_tint.darkened(0.55).lerp(sun_col.darkened(0.4), 0.35)
	var hor := sky_tint.lerp(sun_col, 0.3)
	sky_mat.set_shader_parameter("top_color", top.lerp(Color("040a14"), night))
	sky_mat.set_shader_parameter("horizon_color", hor.lerp(Color("0e2a2c"), night))
	sky_mat.set_shader_parameter("ground_color", fog.darkened(0.3))
	sky_mat.set_shader_parameter("star_amount", night)
	sky_mat.set_shader_parameter("nebula_amount", 0.25 + 0.6 * night)
	env.glow_intensity = 0.6 + 0.5 * night

func _arc_t(h: float, rise: float, set_h: float) -> float:
	var x := h
	if x > Clock.day_hours - 1.0 and rise < 0.0:
		x -= Clock.day_hours
	return clampf((x - rise) / (set_h - rise), 0.0, 1.0)

func _place_sun(light: DirectionalLight3D, elev: float, t: float, max_elev_deg: float, azimuth_offset: float) -> void:
	# La estrella recorre el cielo de este a oeste; su elevación sigue el arco.
	var el := deg_to_rad(clampf(elev, 0.02, 1.0) * max_elev_deg)
	var az := deg_to_rad(lerpf(-80.0, 80.0, t) + azimuth_offset)
	var dir := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))   # hacia la estrella
	light.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
