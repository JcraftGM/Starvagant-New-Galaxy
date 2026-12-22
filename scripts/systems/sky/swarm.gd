extends SkyFront
## El enjambre: chispas que vienen en grupo a por la red eléctrica. Cada una se pega a una
## máquina, bebe su energía y la apaga hasta que se llena o un pulso la suelta. Van primero a lo
## que está a oscuras; si todo tiene luz, apagan las farolas. Una farola en modo trampa las atrae
## y las convierte en energía, pero necesita un respiro entre una y otra. Nada se rompe nunca.

const Creature := preload("res://scripts/entities/creature.gd")
const Fx := preload("res://scripts/entities/fx.gd")
const TRAP_COLOR := Color("d9a6ff")

var stuck := {}                # id de instancia de un edificio -> chispa pegada
var _rest := {}                # id de una farola trampa -> segundos hasta que vuelva a cazar
var _rings := {}               # id de una farola trampa -> aro que enseña si está lista
var _warned := 0.0

func targets() -> Array:
	return machines()

func sparks() -> Array:
	return world.creatures.get_children().filter(func(c): return c.get("front") == self and not c.is_queued_for_deletion())

## Las que se han ido con otro (LIRA las calma) o se marchan ya no cuentan.
func active() -> int:
	return sparks().filter(func(c): return c.act != "leave" and c.is_processing()).size()

func center() -> Vector3:
	return around(targets()).c

## Metros desde el centro hasta la máquina más alejada.
func reach() -> float:
	return around(targets()).r

# ------------------------------------------------------------------ oleadas
func wave(n: int, side: float) -> void:
	n = mini(n, targets().size() + 1)
	var c := center()
	var r := reach()
	for i in n:
		var a := side + randf_range(-0.3, 0.3)
		var p := c + Vector3(cos(a), 0, sin(a)) * (r + randf_range(cfg.far[0], cfg.far[1]))
		p.y = world.height_at(p.x, p.z) + randf_range(1.5, 3.5)
		var s := Creature.new()
		s.kind = "chispa"
		s.front = self
		s.home = p
		world.creatures.add_child(s)
		s.global_position = p
	Sfx.play("chispa", -3.0)

## Durmiendo: las trampas cazan lo suyo y el resto bebe de la batería.
func sleep(waves: int, n: int) -> void:
	var list := targets()
	var traps := list.filter(is_trap).size()
	for i in waves:
		var come := mini(n, list.size() + 1)
		var got := mini(come, traps * int(cfg.sleep_caught))
		sky.tonight().caught += got
		_gain(got * trap_energy(null))
		_lose((come - got) * float(cfg.sleep_drink))
		var dark := list.filter(func(b): return not is_trap(b) and not lit(b))
		dark.shuffle()
		for j in mini(come - got, dark.size()):
			sky.hit(dark[j])

func dawn() -> void:
	for s in sparks():
		s.leave()

# ------------------------------------------------------------------ a por qué máquina va cada una
## ¿Le da luz algo que no sea él mismo?
func lit(b: Node) -> bool:
	return world.colony.lit(b.global_position, b)

func is_trap(b: Node) -> bool:
	return b.mode_value("trap", 0.0) > 0.0

func trap_ready(b: Node) -> bool:
	return is_trap(b) and b.connected and _rest.get(b.get_instance_id(), 0.0) <= 0.0

func trap_energy(b: Node) -> float:
	return b.mode_value("trap", 40.0) if b != null else float(Data.building("lamp").modes.trap.trap)

## La máquina que más le conviene a una chispa, o null si ya están todas cogidas.
func pick(s: Node) -> Node:
	var best: Node = null
	var top := INF
	var taken := {}
	for o in sparks():
		if o != s and o.prey != null and o.act != "leave" and is_instance_valid(o.prey):
			taken[o.prey] = taken.get(o.prey, 0) + 1
	for b in targets():
		var n: int = taken.get(b, 0)
		if n >= (3 if is_trap(b) else 1):
			continue
		var d := Vector2(b.global_position.x - s.global_position.x, b.global_position.z - s.global_position.z).length()
		var score := d + n * 8.0
		if trap_ready(b) and d < float(cfg.trap_reach) + reach():
			score -= float(cfg.trap_pull)
		elif lit(b):
			score += float(cfg.avoid_light)
		if score < top:
			top = score
			best = b
	return best

func speed_at(p: Vector3) -> float:
	var v := 1.0
	if world.colony.lit(p):
		v *= float(cfg.lit)
	if not sky.zone_at("slow", p).is_empty():
		v *= 0.25
	return v * float(cfg.speed)

# ------------------------------------------------------------------ pegarse y soltarse
func grip(s: Node, b: Node) -> void:
	if trap_ready(b):
		_catch(s, b)
		return
	stuck[b.get_instance_id()] = s
	s.hold(b)
	b.powered = false
	sky.hit(b)
	Sfx.play("chispa", -8.0, 1.2)
	if _warned <= 0.0:
		_warned = 12.0
		Events.toast.emit(tr("sky_stuck").format({"x": tr("bld_" + b.id)}), sky.tint())
	Events.tutorial_event.emit("stuck")

func let_go(s: Node) -> void:
	if s.stuck == null:
		return
	var b: Node = s.stuck
	stuck.erase(b.get_instance_id())
	s.stuck = null
	if is_instance_valid(b) and b.is_inside_tree():
		b.powered = b.connected and world.colony.efficiency > 0.05

## El pulso la ha soltado.
func freed(s: Node) -> void:
	sky.tonight().freed += 1
	if s.stuck != null:
		Events.tutorial_event.emit("unstuck")
	let_go(s)

func _catch(s: Node, b: Node) -> void:
	_rest[b.get_instance_id()] = float(cfg.trap_rest)
	sky.tonight().caught += 1
	var e := trap_energy(b)
	_gain(e)
	var top: Vector3 = b.global_position + Vector3.UP * 3.4
	world.add_child(Fx.beam(s.global_position, top, TRAP_COLOR))
	world.add_child(Fx.burst(top, TRAP_COLOR, 20))
	sky.float_text(top + Vector3.UP * 0.8, "+%d ⚡" % int(e), TRAP_COLOR)
	Sfx.play("unlock", -10.0, 1.3)
	Events.tutorial_event.emit("trapped")
	s.queue_free()

func _gain(e: float) -> void:
	Game.power_stored = minf(Game.power_capacity, Game.power_stored + e)
	sky.tonight().won += e

func _lose(e: float) -> void:
	var had := Game.power_stored
	Game.power_stored = maxf(0.0, had - e)
	sky.tonight().drunk += had - Game.power_stored

# ------------------------------------------------------------------ cada fotograma
func tick(delta: float) -> void:
	_warned -= delta
	for id in stuck.keys():
		if not is_instance_valid(stuck[id]) or stuck[id].stuck == null:
			stuck.erase(id)      # se la han llevado sin soltarla
	if not stuck.is_empty():
		sky.tonight().drunk += stuck.size() * float(cfg.drink) * delta
	for b in world.colony.buildings:
		if b.def.has("modes") and b.def.modes.has("trap"):
			_dress(b, delta)

## Una farola trampa se distingue: luz violeta y un aro que se apaga mientras descansa.
func _dress(b: Node, delta: float) -> void:
	var id := b.get_instance_id()
	if not is_trap(b):
		if _rings.has(id):
			_rings[id].queue_free()
			_rings.erase(id)
			b.light.light_color = Color("ffd98a")
		return
	_rest[id] = maxf(0.0, _rest.get(id, 0.0) - delta)
	if not _rings.has(id):
		var tm := TorusMesh.new()
		tm.inner_radius = 0.52
		tm.outer_radius = 0.6
		tm.rings = 24
		tm.ring_segments = 6
		var ring := MeshInstance3D.new()
		ring.mesh = tm
		ring.material_override = Fx._mat(TRAP_COLOR)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position.y = 3.05
		b.add_child(ring)
		_rings[id] = ring
		b.light.light_color = TRAP_COLOR
	var ready: float = 1.0 - _rest[id] / float(cfg.trap_rest)
	var on: bool = b.powered and ready >= 1.0
	_rings[id].rotation.y += delta * (2.0 if on else 0.4)
	_rings[id].scale = Vector3.ONE * (1.0 if on else 0.55 + 0.35 * ready)
	_rings[id].material_override.albedo_color.a = 0.9 if on else 0.25

# ------------------------------------------------------------------ respuestas
func stops(b: Node) -> bool:
	return stuck.has(b.get_instance_id())

func add(what: String, _who: Variant) -> float:
	return stuck.size() * float(cfg.drink) if what == "drain" else 0.0

func status(b: Node) -> String:
	return "−%d ⚡" % int(cfg.drink) if stops(b) else ""

func blocked(b: Node, guide: RefCounted) -> Dictionary:
	if not stops(b):
		return {}
	return guide._step("free:" + b.id, "gd_free", {"x": guide._a("bld_" + b.id)}, {"keys": "Space", "action": "pulse", "pos": b.global_position,
		"name": tr("bld_" + b.id), "size": b.radius, "hint": tr("gd_h_free")})

func draw_radar(hud: Node, at: Callable) -> void:
	var blink := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 110.0)
	for s in sparks():
		if s.stuck != null:
			hud.radar.draw_circle(at.call(s.global_position), 5.5, Color(UiTheme.RED, 0.45 + 0.55 * blink))
		elif s.act != "leave":
			hud.radar.draw_circle(at.call(s.global_position), 2.8, sky.tint())

func draw_map(map: Control) -> void:
	for s in sparks():
		if s.act != "leave":
			map.overlay.draw_circle(map._to_map(Vector2(s.global_position.x, s.global_position.z)), 5.0 if s.stuck != null else 3.0, UiTheme.RED if s.stuck != null else sky.tint())
