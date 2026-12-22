extends "res://scripts/systems/search/task.gd"
## Escudo térmico: cayó donde los árboles no dejan pasar la luz, y la sombra lo cubre. Hay que
## llevarle luz de planta en planta: tocar una encendida deja a RIKO brillando unos segundos, y con
## esa luz se despierta la siguiente. Las chispas de sombra la roban por el camino; el pulso las
## espanta. Enseña que la luz es refugio, justo antes de la linterna.

const Shade := preload("res://scripts/systems/search/shade.gd")
const GLOW := Color("7dffd0")

var plants: Array[Vector2] = []
var carry := 0.0               # segundos de luz que le quedan a RIKO
var _lamps := {}
var _mote: Node3D
var _dark: MeshInstance3D
var _way: Node3D               # goterones de luz en el suelo, hacia la siguiente planta
var _shades := []
var _spawn_t := 0.0
var _look_t := 0.0
var _was := 0.0

func sites(_taken: Array) -> Array:
	var out := [site("heat_shield", 12.0, 7.0, false, func(): return f.pos)]
	if not sys.here.get("sites", {}).has("heat_shield_p0"):
		var way := _choose_way()
		for i in way.size():
			sys.here.sites["heat_shield_p%d" % i] = [way[i].x, way[i].y]
	for i in int(cfg.plants):
		out.append(site("heat_shield_p%d" % i, 3.4, 2.4, false, func(): return f.pos))
	return out

## Camino de plantas que sale del Escudo hacia la base, en zigzag y sin pisar agua. La 0 es la de
## fuera, la primera a la que se llega.
func _choose_way() -> Array:
	var home: float = (world.gen.landing - f.pos).angle()
	var rng := sys.rng(hash(part))
	var best := []
	var bs := -INF
	for i in 60:
		var a := home + rng.randf_range(-1.3, 1.3) * (0.4 + i / 60.0)
		var p: Vector2 = f.pos + Vector2.from_angle(a) * 6.9
		var way := [p]
		var s := cos(a - home)
		for k in int(cfg.plants) - 1:
			a += rng.randf_range(0.25, 0.6) * (1.0 if k % 2 == 0 else -1.0)
			p += Vector2.from_angle(a) * rng.randf_range(cfg.gap[0], cfg.gap[1])
			way.push_front(p)
			s -= 0.0 if dry(p, 0.5) and not houses(p, 3.0) else 3.0
			s += 0.25 if world.gen.biome(p.x, p.y) == "deep" else 0.0
		if s > bs:
			bs = s
			best = way
	return best

func setup() -> void:
	plants.clear()
	for i in int(cfg.plants):
		plants.append(site_pos("heat_shield_p%d" % i))

func awake_list() -> Array:
	return data.get_or_add("lit", [0])

func is_lit(i: int) -> bool:
	return awake_list().any(func(v): return int(v) == i)

func build() -> void:
	_lamps.clear()
	solids = []
	for i in plants.size():
		var p := plants[i]
		for k in 3:
			var q := p + Vector2.from_angle(k * 2.1 + i) * (0.0 if k == 0 else 0.85)
			stage.add_child(Ground.model("mushroom_glow", at(q), k * 1.9 + i, 2.3 if k == 0 else 1.25))
		if is_lit(i):
			_light(i)
	_mote = Node3D.new()
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.17
	sm.height = 0.34
	orb.mesh = sm
	orb.material_override = Ground.light_mat(GLOW, 2.5)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mote.add_child(orb)
	_mote.add_child(Ground.lamp(Vector3.ZERO, GLOW, 7.0, 2.4))
	_mote.visible = false
	stage.add_child(_mote)
	if done():
		return
	_point()
	# La sombra que cubre el Escudo
	_dark = MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 6.0
	dm.height = 10.5
	_dark.mesh = dm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.015, 0.01, 0.035, 0.62)
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 1.5
	_dark.material_override = m
	_dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dark.position = at(f.pos, 1.8)
	stage.add_child(_dark)

func _light(i: int) -> void:
	if _lamps.has(i):
		return
	var n := Node3D.new()
	n.add_child(Ground.lamp(at(plants[i], 2.3), GLOW, 9.5, 3.2))
	n.add_child(Ground.patch(plants[i], cfg.light, {"color_a": Color(GLOW, 0.10), "color_b": Color(GLOW, 0.24), "grain": 1.4, "glow": 0.7, "edge": 0.7}, 0.08))
	stage.add_child(n)
	_lamps[i] = n

## Marca en el suelo el camino de la última planta encendida a la siguiente.
func _point() -> void:
	if is_instance_valid(_way):
		_way.queue_free()
	_way = null
	for i in range(1, plants.size()):
		if is_lit(i) or not is_lit(i - 1):
			continue
		_way = Node3D.new()
		stage.add_child(_way)
		for k in 5:
			var p := plants[i - 1].lerp(plants[i], 0.24 + k * 0.13)
			_way.add_child(Ground.patch(p, 0.42 - k * 0.03, {"color_a": Color(GLOW, 0.9), "color_b": GLOW, "glow": 2.2, "edge": 0.5}, 0.09))
		_way.add_child(Ground.patch(plants[i], 2.0, {"color_a": Color(GLOW, 0.05), "color_b": Color(GLOW, 0.30), "grain": 2.6, "glow": 0.5, "edge": 0.6}, 0.08))
		return

func _strike() -> void:
	super()
	_clear_shades()

func finish() -> void:
	_clear_shades()
	super()

func _clear_shades() -> void:
	for s in _shades:
		if is_instance_valid(s):
			s.queue_free()
	_shades.clear()

func tick(delta: float) -> void:
	_mote.visible = carry > 0.0
	if carry > 0.0:
		var bob := sin(Time.get_ticks_msec() * 0.004) * 0.12
		_mote.position = world.player.global_position + Vector3(0, 2.6 + bob, 0)
		_mote.scale = Vector3.ONE * clampf(carry / cfg.carry + 0.25, 0.3, 1.0)
	if done():
		carry = 0.0
		return
	carry = maxf(0.0, carry - delta)
	for i in plants.size():
		if plants[i].distance_to(me) > cfg.reach:
			continue
		if is_lit(i):
			if carry < 0.5:
				Sfx.play("search_ping", -9.0, 1.3)
			carry = cfg.carry
		elif carry > 0.0:
			_wake(i)
	if _was > 0.0 and carry <= 0.0:
		warn("search_light_out", 12.0)
	_was = carry
	if carry > 0.0:
		sys.gauge.show_value(tr("search_carry"), "%.1f s" % carry, carry / cfg.carry, [0.25, 0.5], 0, [Color("ff6a5a"), Color("ffd36a"), GLOW])
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.5
		_other_lights()
		_keep_shades()

func _wake(i: int) -> void:
	awake_list().append(i)
	carry = cfg.carry
	_light(i)
	_point()
	stage.add_child(FX.ring(at(plants[i], 0.5), GLOW, 6.0))
	stage.add_child(FX.burst(at(plants[i], 1.5), GLOW, 26))
	Sfx.play("search_ping", -3.0, 0.9 + 0.1 * i)
	if i == plants.size() - 1:
		_clear_shades()
		var tw := _dark.create_tween()
		tw.tween_property(_dark.material_override, "albedo_color:a", 0.0, 1.4)
		tw.tween_callback(_dark.queue_free)
		open()

## Una farola, o la luz de otra mecánica, también despierta a una planta.
func _other_lights() -> void:
	for i in plants.size():
		if is_lit(i):
			continue
		var p := at(plants[i], 1.0)
		var lamp: bool = world.colony.buildings.any(func(b): return b.powered and b.light != null and Vector2(b.global_position.x, b.global_position.z).distance_to(plants[i]) < b.light_range())
		if lamp or world.systems.list.any(func(s): return s != sys and s.lights(p)):
			_wake(i)

func _keep_shades() -> void:
	_shades = _shades.filter(func(s): return is_instance_valid(s))
	_spawn_t -= 0.5
	if _shades.size() >= int(cfg.shades) or _spawn_t > 0.0 or near > 75.0:
		return
	# Salen en los tramos que siguen a oscuras
	var dark := range(plants.size()).filter(func(i): return not is_lit(i))
	if dark.is_empty():
		return
	_spawn_t = 1.0
	var i: int = dark[randi() % dark.size()]
	var p := plants[i] + Vector2.from_angle(randf() * TAU) * randf_range(4.0, 7.0)
	if lit_at(p) or p.distance_to(me) < 9.0:
		return
	var c := Shade.new()
	c.task = self
	c.home = at(p)
	world.creatures.add_child(c)
	c.global_position = at(p, 1.4)
	_shades.append(c)

## Una chispa de sombra se lleva la luz.
func steal() -> void:
	Game.use_energy(cfg.steal)
	Sfx.play("zap", -5.0, 0.8)
	if carry > 0.0:
		carry = 0.0
		_was = 0.0
		Events.toast.emit(tr("search_stolen"), Color("b79aff"))

func lit_at(p: Vector2) -> bool:
	for i in plants.size():
		if is_lit(i) and plants[i].distance_to(p) < cfg.light:
			return true
	return false

func push_out(p: Vector2) -> Vector2:
	for i in plants.size():
		if is_lit(i) and plants[i].distance_to(p) < cfg.light + 0.6:
			return (p - plants[i]).normalized()
	return Vector2.ZERO

func lights(p: Vector2) -> bool:
	return lit_at(p) or (carry > 0.0 and p.distance_to(me) < 4.0)

func glow() -> float:
	return 1.0 if done() else 0.2

func guide(g: RefCounted) -> Dictionary:
	if stage == null:
		return {}
	var i := 0
	while i < plants.size() - 1 and is_lit(i):
		i += 1
	if carry > 0.5:
		return g._step("carry:go:%d" % i, "gd_carry_go", {}, {"pos": at(plants[i]), "name": tr("search_plant"), "size": 1.4, "tall": 3.2, "hint": tr("gd_h_carry")})
	return g._step("carry:take:%d" % i, "gd_carry_take", {}, {"pos": at(plants[i - 1]), "name": tr("search_plant_lit"), "size": 1.4, "tall": 3.2, "hint": tr("gd_h_carry")})

func bot(step: Dictionary, b: Node) -> bool:
	if step.sig.get_slice(":", 0) != "carry":
		return false
	for s in _shades:
		if is_instance_valid(s) and s.fleeing <= 0.0 and s.global_position.distance_to(world.player.global_position) < 6.0 and Game.battery > 6.0:
			b._key("pulse", 1.3)
			break
	b._go(step.pos, 1.6)
	return true
