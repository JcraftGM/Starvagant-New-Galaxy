extends Node
## Luces, cielo y niebla según la hora: ALFA URIANA (azul) y OMEGA URIANA (rosa).
## Aunque el planeta domine con su color (verde en FRONDA), siempre quedan trazos
## azules y rosas en la luz, la niebla y el cielo que indican la hora.

const ALFA_COLOR := Color("c4d8ff")
const OMEGA_COLOR := Color("ffc0da")
# Luz de relleno de cada estrella: tiñe las sombras y deja claro qué hora es
const ALFA_FILL := Color("5f92e6")
const OMEGA_FILL := Color("d873b4")

var cfg: Dictionary
var look: Dictionary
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
	look = cfg.get("look", {})
	fog_base = Color(cfg.get("fog_color", "#3f7a52"))
	ambient_base = Color(cfg.get("ambient", "#2f5a44"))
	sky_tint = Color(cfg.get("sky_tint", "#64c38a"))

	alfa = _sun("AlfaUriana", ALFA_COLOR, 0.6)
	omega = _sun("OmegaUriana", OMEGA_COLOR, 0.9)

	starlight = DirectionalLight3D.new()
	starlight.name = "Starlight"
	starlight.light_color = Color("6aa0ee")
	starlight.rotation_degrees = Vector3(-52, 28, 0)
	_shadow_setup(starlight)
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
	# Ambiente: mitad color del planeta, mitad cielo (frío por arriba, rebote del suelo por abajo)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.45
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.35 * float(look.get("exposure", 1.0))
	env.tonemap_agx_contrast = 1.35
	env.glow_enabled = true
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.15
	env.glow_hdr_scale = 1.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.7)
	env.set_glow_level(2, 0.8)
	env.set_glow_level(3, 0.6)
	env.set_glow_level(4, 0.35)
	env.set_glow_level(5, 0.0)
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.0
	env.ssao_power = 1.4
	env.ssao_light_affect = 0.12
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.3
	env.fog_sky_affect = 0.0
	env.volumetric_fog_albedo = Color(0.9, 0.95, 1.0)
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_ambient_inject = 0.25
	env.volumetric_fog_detail_spread = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.25
	env.adjustment_contrast = 1.1
	apply_quality()
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	update_now()

func _sun(p_name: String, color: Color, blur: float) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.name = p_name
	l.light_color = color
	l.light_angular_distance = blur
	_shadow_setup(l)
	add_child(l)
	return l

func _shadow_setup(l: DirectionalLight3D) -> void:
	l.shadow_enabled = true
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	l.directional_shadow_blend_splits = true
	l.directional_shadow_fade_start = 0.92
	l.shadow_bias = 0.05
	l.shadow_normal_bias = 1.4
	l.shadow_blur = 1.0

## Efectos que dependen de la calidad elegida en Opciones.
func apply_quality() -> void:
	ssao_on = Loc.get_setting("video", "ssao", true)
	env.ssao_enabled = ssao_on and GfxQuality.get_value("ssao")
	env.ssil_enabled = GfxQuality.get_value("ssil")
	env.volumetric_fog_enabled = GfxQuality.get_value("volumetric")
	if is_inside_tree():
		GfxQuality.apply(get_viewport())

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
	alfa.light_energy = 2.0 * ka
	omega.light_energy = 1.85 * ko
	alfa.visible = ka > 0.001
	omega.visible = ko > 0.001
	# Sombra principal: la estrella más alta; en la mezcla, doble sombra.
	var mixed := Clock.phase == "mixed"
	if mixed:
		alfa.light_energy *= 0.72
		omega.light_energy *= 0.72
	alfa.shadow_enabled = ka > 0.05 and (ea >= eo or mixed)
	omega.shadow_enabled = ko > 0.05 and (eo > ea or mixed)
	var day := clampf(maxf(ka, ko), 0.0, 1.0)
	var night := 1.0 - day
	starlight.light_energy = 0.42 * night
	starlight.visible = night > 0.01
	starlight.shadow_enabled = night > 0.6
	# Las sombras se reparten justo donde está lo que se ve: la cámara isométrica nunca
	# mira nada más cerca que ~0,6 veces su distancia.
	for l: DirectionalLight3D in [alfa, omega, starlight]:
		l.directional_shadow_max_distance = cam_distance * 1.7 + 14.0
		l.directional_shadow_split_1 = cam_distance * 1.04 / l.directional_shadow_max_distance
	RenderingServer.global_shader_parameter_set("night_glow", night)
	RenderingServer.global_shader_parameter_set("cloud_amount", float(look.get("clouds", 0.42)) * day)

	# Tinte de la luz del día: mezcla azul/rosa según qué estrella domina
	var wa := ka / maxf(ka + ko, 0.001)
	var sun_col := ALFA_COLOR.lerp(OMEGA_COLOR, 1.0 - wa) if day > 0.0 else Color("4a8a8a")
	RenderingServer.global_shader_parameter_set("sun_tint", sun_col)

	# Ambiente: color del planeta + trazo de la estrella dominante
	var night_amb := Color(look.get("night_ambient", "#1a3a4c"))
	var fill := ALFA_FILL.lerp(OMEGA_FILL, 1.0 - wa)
	var amb := ambient_base.lerp(fill, 0.55).lerp(night_amb, night)
	env.ambient_light_color = amb
	env.ambient_light_energy = lerpf(0.75, 0.95, day) * float(look.get("ambient_energy", 1.0))
	env.ambient_light_sky_contribution = lerpf(0.15, 0.45, day)
	env.adjustment_saturation = lerpf(1.05, 1.25, day)
	env.volumetric_fog_albedo = Color(0.9, 0.95, 1.0).lerp(sun_col, 0.7)

	# Niebla: color del planeta con un velo azul o rosa; en la mezcla se nota más
	var fog := fog_base.lerp(fill, 0.42 if mixed else 0.30)
	fog = fog.lerp(Color(look.get("night_fog", "#0f2a36")), night * 0.88)
	env.fog_light_color = fog
	env.fog_light_energy = 0.55 + 0.45 * day
	env.fog_density = 0.8
	env.fog_depth_begin = cam_distance * 1.12 + 6.0
	env.fog_depth_end = cam_distance * 1.9 + 70.0
	env.volumetric_fog_length = cam_distance * 1.7 + 10.0
	env.volumetric_fog_density = float(look.get("mist", 0.0045)) * (1.0 + 0.5 * night)

	# Cielo: no se ve en la vista isométrica, pero ilumina y se refleja en agua, hielo y metal
	var top := sky_tint.lerp(sun_col, 0.55)
	var hor := sky_tint.lerp(sun_col, 0.3)
	sky_mat.set_shader_parameter("top_color", top.lerp(Color("16324e"), night))
	sky_mat.set_shader_parameter("horizon_color", hor.lerp(Color("12303a"), night))
	sky_mat.set_shader_parameter("ground_color", fog.darkened(0.35))
	sky_mat.set_shader_parameter("star_amount", night)
	sky_mat.set_shader_parameter("nebula_amount", 0.15 + 0.5 * night)
	env.glow_intensity = 0.35 + 0.45 * night
	# Un lugar cerrado pone su propia luz encima de la del día
	if Game.world != null and Game.world.interior != null and Game.world.interior.has_method("dress"):
		Game.world.interior.dress(self)

func _arc_t(h: float, rise: float, set_h: float) -> float:
	var x := h
	if x > Clock.day_hours - 1.0 and rise < 0.0:
		x -= Clock.day_hours
	return clampf((x - rise) / (set_h - rise), 0.0, 1.0)

func _place_sun(light: DirectionalLight3D, elev: float, t: float, max_elev_deg: float, azimuth_offset: float) -> void:
	# La estrella recorre el cielo de este a oeste; su elevación sigue el arco.
	# No baja de 20°: las sombras se alargan al amanecer sin cubrir todo el mapa.
	var el := deg_to_rad(lerpf(20.0, max_elev_deg, clampf(elev, 0.0, 1.0)))
	var az := deg_to_rad(lerpf(-80.0, 80.0, t) + azimuth_offset)
	var dir := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))   # hacia la estrella
	light.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
