extends Node3D
## Lo que puede pasar en una Convergencia: cae una sonda del cielo o se abre una floración gigante.
## sky.gd elige una cosa al día entre estas y las que ofrecen otras mecánicas (las grietas).

const Fx := preload("res://scripts/entities/fx.gd")

var sky: GameSystem
var world: Node
var cfg: Dictionary            # «events» de data/systems/sky.json
var mine: Dictionary           # lo de este planeta: qué trae la sonda y cómo es la flor
var probe: Node3D              # la sonda, cayendo o en el suelo
var flowers: Array = []        # flores abiertas: {node, pos}
var _fall := 0.0               # segundos que le quedan de caída
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _fire: CPUParticles3D
var _glow: OmniLight3D         # luz de la floración
var _rng := RandomNumberGenerator.new()

func setup(p_cfg: Dictionary, p_mine: Dictionary) -> void:
	cfg = p_cfg
	mine = p_mine
	_rng.randomize()
	var left: Dictionary = sky.here.get("probe", {})      # la dejó en el suelo al guardar
	if not left.is_empty():
		if int(left.day) == Clock.day and Clock.hour < float(cfg.probe.until):
			_land(sky.ground(Vector2(left.x, left.z)), false)
		else:
			sky.here.erase("probe")

func list() -> Array:
	return [
		{"id": "probe", "weight": cfg.probe.weight, "begin": _drop_probe, "end": func(): pass},
		{"id": "bloom", "weight": cfg.bloom.weight, "begin": _open_bloom, "end": _close_bloom},
	]

## Un sitio seco, llano y despejado cerca de RIKO, o null.
func _free_spot(near: float, far: float, r: float, around: Vector3) -> Variant:
	for i in 160:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(near, far)
		var p := around + Vector3(cos(a), 0, sin(a)) * d
		if absf(p.x) > world.gen.half - 60.0 or absf(p.z) > world.gen.half - 60.0:
			continue
		if _is_free(p, r):
			return sky.ground(Vector2(p.x, p.z))
	return null

func _is_free(p: Vector3, r: float) -> bool:
	var h: float = world.height_at(p.x, p.z)
	for k in 6:
		var q := p + Vector3(cos(k * TAU / 6.0), 0, sin(k * TAU / 6.0)) * r
		var hq: float = world.height_at(q.x, q.z)
		if hq < world.gen.water + 0.3 or absf(hq - h) > 0.5 + r * 0.3:
			return false
	if world.resolve_collision(p, r).distance_to(p) > 0.05 or not world.site_at(p, 6.0).is_empty():
		return false
	if world.colony.buildings.any(func(b): return b.global_position.distance_to(p) < b.radius + r + 5.0):
		return false
	return world.nearest_thing(p, Vector3.ZERO, r).is_empty()

# ------------------------------------------------------------------ la sonda
func _drop_probe() -> void:
	if probe != null:
		return      # la partida se guardó con la sonda ya en el suelo
	var spot = _free_spot(cfg.probe.near[0], cfg.probe.near[1], 2.2, world.player.global_position)
	if spot == null:
		return
	_to = spot
	_from = spot + Vector3(_rng.randf_range(-70, 70), 120.0, _rng.randf_range(-70, -30))
	_fall = float(cfg.probe.fall)
	_make_probe()
	_fire = _trail()
	probe.add_child(_fire)
	probe.global_position = _from
	Events.say.emit(Data.game.ai_name, tr("sky_probe_say").format({"d": sky.dir_to(spot)}))
	Sfx.play("ship_launch", -10.0, 1.5)

func _make_probe() -> void:
	probe = Node3D.new()
	add_child(probe)
	var m := MeshInstance3D.new()
	m.name = "Model"
	m.mesh = Models.mesh("probe_pod")
	probe.add_child(m)
	var l := OmniLight3D.new()
	l.name = "Light"
	l.light_color = Color("ffb45c")
	l.omni_range = 12.0
	l.light_energy = 3.0
	l.position.y = 1.6
	probe.add_child(l)

func _trail() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 110
	p.lifetime = 1.3
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 14.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 9.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.2
	var g := Gradient.new()      # fuego junto a la sonda, humo por detrás
	g.set_color(0, Color(1.0, 0.9, 0.6, 0.95))
	g.set_color(1, Color(0.35, 0.33, 0.36, 0.0))
	g.add_point(0.18, Color(1.0, 0.5, 0.14, 0.85))
	g.add_point(0.5, Color(0.42, 0.3, 0.28, 0.4))
	p.color_ramp = g
	p.mesh = QuadMesh.new()
	p.material_override = SkyFront.soft_mat()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func _land(at: Vector3, crash: bool) -> void:
	if probe == null:
		_make_probe()
	if _fire != null:
		_fire.emitting = false
		_fire = null
	_fall = 0.0
	probe.global_position = at + Vector3.DOWN * 0.15
	probe.rotation = Vector3(0.16, 0.7, -0.12)
	(probe.get_node("Light") as OmniLight3D).light_energy = 1.4
	probe.add_child(_smoke())
	sky.here["probe"] = {"x": at.x, "z": at.z, "day": Clock.day}
	if crash:
		world.add_child(Fx.ring(at + Vector3.UP * 0.4, Color("ffb45c"), 14.0))
		world.add_child(Fx.burst(at + Vector3.UP, Color("ffb45c"), 60))
		Sfx.play("build", 2.0, 0.6)

func _smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 4.0
	p.preprocess = 2.0
	p.position.y = 1.4
	p.direction = Vector3(0.2, 1, 0.1)
	p.spread = 12.0
	p.gravity = Vector3(0.12, 0.1, 0)
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 1.6
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.8
	p.material_override = SkyFront.soft_mat()
	p.mesh = QuadMesh.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.2, 0.18, 0.2, 0.55))
	g.set_color(1, Color(0.45, 0.45, 0.5, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func _open_probe() -> void:
	var at := probe.global_position
	for k in mine.probe:
		Game.add_item(k, int(mine.probe[k]), at + Vector3.UP * 2.0, true)
	world.add_child(Fx.burst(at + Vector3.UP, Color("ffd98a"), 40))
	Sfx.play("unlock", -2.0)
	_drop()
	Game.note("probe")
	Events.tutorial_event.emit("probe_open")

func _drop() -> void:
	sky.here.erase("probe")
	if probe != null:
		probe.queue_free()
		probe = null

# ------------------------------------------------------------------ la floración
func _open_bloom() -> void:
	var c = _free_spot(cfg.bloom.near[0], cfg.bloom.near[1], 3.0, world.player.global_position)
	if c == null:
		return
	var color := Color(mine.bloom.color)
	for i in 200:
		if flowers.size() >= int(cfg.bloom.count):
			break
		var a := _rng.randf() * TAU
		var p: Vector3 = c + Vector3(cos(a), 0, sin(a)) * sqrt(_rng.randf()) * float(cfg.bloom.spread)
		if not _is_free(p, 0.9) or flowers.any(func(f): return f.pos.distance_to(p) < 2.6):
			continue
		p = sky.ground(Vector2(p.x, p.z))
		var m := MeshInstance3D.new()
		m.mesh = Models.mesh(mine.bloom.model)
		m.rotation.y = _rng.randf() * TAU
		m.scale = Vector3.ONE * 0.01
		add_child(m)
		m.global_position = p
		m.create_tween().tween_property(m, "scale", Vector3.ONE * float(mine.bloom.size) * _rng.randf_range(0.85, 1.15), 1.6).set_delay(i * 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		flowers.append({"node": m, "pos": p})
	if flowers.is_empty():
		return
	_glow = OmniLight3D.new()
	_glow.light_color = color
	_glow.omni_range = float(cfg.bloom.spread) + 9.0
	_glow.light_energy = 0.0
	add_child(_glow)
	_glow.global_position = c + Vector3.UP * 4.0
	_glow.create_tween().tween_property(_glow, "light_energy", 2.6, 2.0)
	_glow.add_child(_petals(color))
	Events.say.emit(Data.game.ai_name, tr("sky_bloom_say").format({"d": sky.dir_to(c)}))
	Sfx.play("part_found", -8.0, 1.3)

func _petals(color: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 48
	p.lifetime = 5.0
	p.position.y = -3.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(cfg.bloom.spread, 0.2, cfg.bloom.spread)
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3(0.1, 0.25, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.1
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.13
	var sm := SphereMesh.new()
	sm.radial_segments = 6
	sm.rings = 3
	p.mesh = sm
	p.material_override = Fx._mat(Color(color.lightened(0.3), 0.8))
	return p

func _pick(f: Dictionary) -> void:
	for k in mine.bloom.yield:
		Game.add_item(k, int(mine.bloom.yield[k]), f.pos + Vector3.UP * 2.0)
	world.add_child(Fx.burst(f.pos + Vector3.UP * 1.2, Color(mine.bloom.color), 24))
	Sfx.play("harvest_soft", -2.0, 1.2)
	flowers.erase(f)
	_wilt(f.node)
	if flowers.is_empty():
		_close_bloom()
	Events.tutorial_event.emit("bloom_pick")

func _wilt(m: Node3D) -> void:
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector3.ONE * 0.01, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(m.queue_free)

func _close_bloom() -> void:
	for f in flowers:
		_wilt(f.node)
	flowers.clear()
	if _glow != null:
		var tw := _glow.create_tween()
		tw.tween_property(_glow, "light_energy", 0.0, 1.5)
		tw.tween_callback(_glow.queue_free)
		_glow = null

# ------------------------------------------------------------------ cada fotograma
func tick(delta: float) -> void:
	if probe == null:
		return
	if _fall > 0.0:
		_fall -= delta
		var k := clampf(1.0 - _fall / float(cfg.probe.fall), 0.0, 1.0)
		probe.global_position = _from.lerp(_to, k * k)
		probe.rotation += Vector3(3.1, 1.3, 2.2) * delta
		if _fall <= 0.0:
			_land(_to, true)
	elif Clock.hour >= float(cfg.probe.until) or int(sky.here.probe.day) != Clock.day:
		Events.toast.emit(tr("sky_probe_lost"), UiTheme.DIM)
		_drop()

func interaction(pos: Vector3) -> Dictionary:
	if probe != null and _fall <= 0.0:
		var d := Vector2(probe.global_position.x - pos.x, probe.global_position.z - pos.z).length() - 1.1
		if d < 1.7:
			return {"dist": d, "text": tr("sky_probe_open"), "act": _open_probe, "hold": float(cfg.probe.hold), "pos": probe.global_position}
	var best := {}
	for f in flowers:
		var d := Vector2(f.pos.x - pos.x, f.pos.z - pos.z).length() - 0.5
		if d < 1.6 and (best.is_empty() or d < best.dist):
			best = {"dist": d, "text": tr("sky_bloom_pick"), "act": _pick.bind(f), "hold": float(cfg.bloom.hold), "pos": f.pos}
	return best

# ------------------------------------------------------------------ interfaz
## Dónde está lo que pasa ahora, o null.
func place() -> Variant:
	if probe != null:
		return _to if _fall > 0.0 else probe.global_position
	return _glow.global_position if _glow != null else null

func _name() -> String:
	return tr("sky_probe") if probe != null else tr("sky_bloom")

func text() -> String:
	var p = place()
	if p == null:
		return ""
	return "%s · %d m · %s" % [_name(), int(Vector2(p.x - world.player.global_position.x, p.z - world.player.global_position.z).length()), sky.dir_to(p)]

func draw_radar(hud: Node, at: Callable) -> void:
	var p = place()
	if p != null:
		var c: Vector2 = at.call(p)
		var r := 5.0 + 1.5 * sin(Time.get_ticks_msec() / 200.0)
		hud.radar.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), UiTheme.PINK)

func draw_map(map: Control) -> void:
	var p = place()
	if p != null:
		var c: Vector2 = map._to_map(Vector2(p.x, p.z))
		map.overlay.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(8, 0), c + Vector2(0, 8), c + Vector2(-8, 0)]), UiTheme.PINK)
		map.overlay.draw_string(UiTheme.font(), c + Vector2(12, 5), _name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.PINK)
