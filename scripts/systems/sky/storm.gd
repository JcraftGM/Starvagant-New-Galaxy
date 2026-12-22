extends "res://scripts/systems/sky/halt.gd"
## UMBRA: la tormenta. Los rayos barren la colonia y avisan con un aro en el suelo antes de caer.
## Una máquina alcanzada se queda sin corriente hasta que se recupera o un pulso la reinicia. Un
## pararrayos se lleva los que iban a caer cerca y los convierte en energía, pero al tercero se
## satura y necesita un rato para descargar. Alguno cae en campo abierto, cerca de RIKO, y deja
## los cristales exóticos de alrededor llenos otra vez y cargados: esa noche dan el doble.

const VIOLET := Color("b98cff")
const WHITE_HOT := Color("efe4ff")

var coming: Array = []         # rayos por caer: {t, side}
var aimed: Array = []          # ya apuntados: {left, pos, b, rod, ring}
var load_of := {}              # id de un pararrayos -> rayos que lleva dentro
var charged := {}              # id de un cristal -> true (cargado esta noche)
var _sparks := {}              # id de una máquina parada -> partículas
var _hit_t := {}               # id de un cristal cargado -> luz
var _n := 0
var _rng := RandomNumberGenerator.new()

func setup() -> void:
	_rng.randomize()

func toast_key() -> String:
	return "sky_tripped"

func guide_keys() -> Array:
	return ["gd_reset", "gd_h_reset"]

func tint() -> Color:
	return VIOLET

func active() -> int:
	return down.size() + coming.size() + aimed.size()

# ------------------------------------------------------------------ pararrayos
func rods() -> Array:
	return world.colony.buildings.filter(func(b): return b.def.has("rod") and b.connected)

func rod_ready(b: Node) -> bool:
	return load_of.get(b.get_instance_id(), 0.0) <= float(cfg.rod_max) - 1.0

## Pararrayos libre que cubre un punto (el más cercano), o null.
func rod_for(p: Vector3) -> Node:
	var best: Node = null
	for r in rods():
		if rod_ready(r) and flat(r.global_position, p) < float(r.def.rod):
			if best == null or flat(r.global_position, p) < flat(best.global_position, p):
				best = r
	return best

# ------------------------------------------------------------------ la tormenta
func wave(n: int, side: float) -> void:
	for i in n:
		coming.append({"t": i * float(cfg.every) + _rng.randf() * 0.5, "side": side})
	Sfx.play("thunder", -14.0, 0.7)

func tick(delta: float) -> void:
	super(delta)
	for i in range(coming.size() - 1, -1, -1):
		coming[i].t -= delta
		if coming[i].t <= 0.0:
			coming.remove_at(i)
			_aim()
	for i in range(aimed.size() - 1, -1, -1):
		var a: Dictionary = aimed[i]
		a.left -= delta
		var k := clampf(a.left / float(cfg.warn), 0.0, 1.0)
		a.ring.scale = Vector3.ONE * lerpf(1.0, 2.8, k)
		a.ring.material_override.albedo_color.a = 0.9 - 0.5 * k
		if a.left <= 0.0:
			aimed.remove_at(i)
			a.ring.queue_free()
			_strike(a)
	for id in load_of.keys():
		load_of[id] = maxf(0.0, load_of[id] - delta / float(cfg.rod_rest))
		if load_of[id] <= 0.0:
			load_of.erase(id)
	for id in down:
		if is_instance_valid(down[id].b):
			coat(down[id].b, 0.45 + 0.3 * absf(sin(Time.get_ticks_msec() / 45.0)) * _rng.randf(), VIOLET, 1.0, 1.0)

## Elige dónde cae el siguiente: uno de cada cuatro, en campo abierto cerca de RIKO.
func _aim() -> void:
	_n += 1
	var list := targets().filter(func(b): return not stops(b) and not aimed.any(func(a): return a.b == b))
	var wild: bool = _n % int(cfg.wild_every) == 0 or list.is_empty()
	if wild and world.interior != null:
		return
	var a := {"left": float(cfg.warn), "b": null, "rod": null}
	if wild:
		a["pos"] = _wild_spot()
	else:
		var b: Node = list[_rng.randi() % list.size()]
		var rod := rod_for(b.global_position)
		if rod != null:
			a.rod = rod
			a["pos"] = rod.global_position
			load_of[rod.get_instance_id()] = load_of.get(rod.get_instance_id(), 0.0) + 1.0
		else:
			a.b = b
			a["pos"] = b.global_position
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 4
	var ring := MeshInstance3D.new()
	ring.mesh = tm
	ring.material_override = Fx._mat(VIOLET if a.b == null else UiTheme.RED)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = a.pos + Vector3.UP * 0.35
	ring.scale = Vector3.ONE * 2.8
	a["ring"] = ring
	aimed.append(a)

## Un cristal exótico cerca de RIKO o, si no hay, un sitio cualquiera alrededor.
func _wild_spot() -> Vector3:
	var me: Vector3 = world.player.global_position
	var near := []
	for t in _exotics(me, 34.0):
		if flat(t.p, me) > 5.0 and not charged.has(t.id):
			near.append(t.p)
	if not near.is_empty():
		return near[_rng.randi() % near.size()]
	var a := _rng.randf() * TAU
	var p := me + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(3.0, 16.0)
	return sky.ground(Vector2(p.x, p.z))

func _exotics(at: Vector3, r: float) -> Array:
	var out := []
	var key: Vector2i = world.chunk_of(at)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = world.chunks.get(key + Vector2i(dx, dz))
			if c == null:
				continue
			for i in c.things.size():
				var t: Dictionary = c.things[i]
				if t.k == "exotic" and not t.has("gone") and flat(t.p, at) < r:
					out.append({"id": t.id, "p": t.p, "chunk": c, "i": i, "alive": t.alive})
	return out

func _strike(a: Dictionary) -> void:
	var foot: Vector3 = a.pos
	if a.rod != null and is_instance_valid(a.rod):
		foot += Vector3.UP * a.rod._top()
	elif a.b != null and is_instance_valid(a.b):
		foot += Vector3.UP * a.b._top() * 0.8
	_bolt(foot)
	var me: Vector3 = world.player.global_position
	var d := flat(foot, me)
	Sfx.play("thunder", loud(foot, 12.0, 170.0, 0.0), _rng.randf_range(0.9, 1.15))
	if d < 60.0:
		world.camera_rig.shake = maxf(world.camera_rig.shake, 0.9 - d / 70.0)
	if a.rod != null:
		if is_instance_valid(a.rod):
			_store(a.rod)
	elif a.b != null:
		if is_instance_valid(a.b):
			halt(a.b, float(cfg.hold))
			_arc(a.b)
	else:
		_charge(foot)
		if d < float(cfg.burn) and not world.player.driving and world.interior == null:
			Game.use_energy(float(cfg.burn_drain))
			Events.toast.emit(tr("sky_bolt_hit"), UiTheme.RED)

func _store(rod: Node) -> void:
	var e := float(cfg.rod_energy)
	Game.power_stored = minf(Game.power_capacity, Game.power_stored + e)
	sky.tonight().won += e
	sky.tonight().caught += 1
	var top: Vector3 = rod.global_position + Vector3.UP * (rod._top() + 0.8)
	world.add_child(Fx.burst(top, VIOLET, 24))
	sky.float_text(top + Vector3.UP * 0.5, "+%d ⚡" % int(e), VIOLET)
	Events.tutorial_event.emit("trapped")

## El suelo queda cargado: los cristales exóticos gastados vuelven a salir y todos dan el doble.
func _charge(at: Vector3) -> void:
	var any := false
	for t in _exotics(at, float(cfg.charge_range)):
		any = true
		if not t.alive:
			Game.planet_state().harvested.erase(t.id)
			t.chunk.set_alive(t.i, true)
		if charged.has(t.id):
			continue
		charged[t.id] = true
		var l := OmniLight3D.new()
		l.light_color = VIOLET
		l.omni_range = 5.5
		l.light_energy = 2.4
		add_child(l)
		l.global_position = t.p + Vector3.UP * 1.6
		_hit_t[t.id] = l
		world.add_child(Fx.burst(t.p + Vector3.UP, VIOLET, 22))
	if any:
		Events.toast.emit(tr("sky_charged"), VIOLET)
		Events.tutorial_event.emit("charged")
	world.add_child(Fx.ring(at + Vector3.UP * 0.4, VIOLET, 7.0))

func _discharge() -> void:
	charged.clear()
	for id in _hit_t:
		_hit_t[id].queue_free()
	_hit_t.clear()

# ------------------------------------------------------------------ cómo se ve
## Un rayo: tramos quebrados desde las nubes, con un par de ramas y un fogonazo.
func _bolt(foot: Vector3) -> void:
	var p := foot
	var top := foot + Vector3(_rng.randf_range(-9, 9), 46.0, _rng.randf_range(-9, 9))
	const STEPS := 20
	for i in STEPS:
		var k := float(i + 1) / STEPS
		var q := foot.lerp(top, k) + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1, 1)) * 1.3
		_segment(p, q, 1.5, WHITE_HOT)
		_segment(p, q, 5.0, Color(VIOLET, 0.3))
		if i > 1 and _rng.randf() < 0.3:
			var r := q + Vector3(_rng.randf_range(-3.5, 3.5), -_rng.randf_range(1.0, 3.0), _rng.randf_range(-3.5, 3.5))
			_segment(q, r, 0.9, WHITE_HOT)
			_segment(r, r + Vector3(_rng.randf_range(-2, 2), -_rng.randf_range(1.0, 2.5), _rng.randf_range(-2, 2)), 0.6, WHITE_HOT)
		p = q
	var l := OmniLight3D.new()
	l.light_color = WHITE_HOT
	l.omni_range = 34.0
	l.light_energy = 14.0
	world.add_child(l)
	l.global_position = foot + Vector3.UP * 4.0
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 3.0, 0.06)
	tw.tween_property(l, "light_energy", 11.0, 0.05)
	tw.tween_property(l, "light_energy", 0.0, 0.4)
	tw.tween_callback(l.queue_free)

func _segment(a: Vector3, b: Vector3, wide: float, color: Color) -> void:
	var s: Node3D = Fx.beam(a, b, color)
	s.mesh_i.scale = Vector3(wide, 1.02, wide)
	s.life = 0.34
	world.add_child(s)

## Chispazos en una máquina sin corriente.
func _arc(b: Node) -> void:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 0.35
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = b.radius * 0.7
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, -8, 0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.14
	var sm := SphereMesh.new()
	sm.radial_segments = 5
	sm.rings = 3
	p.mesh = sm
	p.material_override = Fx._mat(WHITE_HOT)
	b.add_child(p)
	p.position.y = b._top() * 0.55
	_sparks[b.get_instance_id()] = p

func free_it(b: Node) -> void:
	super(b)
	coat(b, 0.0, VIOLET, 1.0, 1.0)
	var id := b.get_instance_id()
	if _sparks.has(id):
		if is_instance_valid(_sparks[id]):
			_sparks[id].queue_free()
		_sparks.erase(id)

# ------------------------------------------------------------------ dormir y amanecer
func sleep(waves: int, n: int) -> void:
	var list := targets()
	for i in waves:
		var room := 0
		for r in rods():
			room += int(cfg.rod_sleep)
		var got := mini(n, room)
		sky.tonight().caught += got
		var e := got * float(cfg.rod_energy)
		Game.power_stored = minf(Game.power_capacity, Game.power_stored + e)
		sky.tonight().won += e
		list.shuffle()
		var fall := n - got
		for b in list:
			if fall <= 0:
				break
			if not b.extra.has("dark"):
				sky.hit(b)
				fall -= 1

func dawn() -> void:
	super()
	coming.clear()
	for a in aimed:
		a.ring.queue_free()
	aimed.clear()
	_discharge()

# ------------------------------------------------------------------ respuestas
func mult(what: String, who: Variant) -> float:
	if what == "harvest" and who is Dictionary and charged.has(who.get("id", "")):
		var id: String = who.id
		charged.erase(id)
		if _hit_t.has(id):
			_hit_t[id].queue_free()
			_hit_t.erase(id)
		return float(cfg.charge_mult)
	return 1.0

func status(b: Node) -> String:
	if stops(b):
		return tr("sky_off")
	if b.def.has("rod"):
		var n := int(ceil(load_of.get(b.get_instance_id(), 0.0) - 0.01))
		return "" if n == 0 else "▮".repeat(n) + "▯".repeat(maxi(0, int(cfg.rod_max) - n))
	return ""

func draw_radar(hud: Node, at: Callable) -> void:
	super(hud, at)
	for a in aimed:
		hud.radar.draw_arc(at.call(a.pos), 4.5, 0, TAU, 14, UiTheme.RED if a.b != null else VIOLET, 1.8, true)
