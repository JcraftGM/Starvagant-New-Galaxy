extends SkyFront
## Lo común a la helada y la tormenta: máquinas paradas un rato. Vuelven solas al cabo de un
## tiempo o en cuanto RIKO les lanza un pulso de cerca. Nada se rompe.

const Fx := preload("res://scripts/entities/fx.gd")

var down := {}                 # id de instancia de un edificio -> {b, left}
var _warned := 0.0

## Lo que cambia de un frente a otro.
func toast_key() -> String:
	return ""

func guide_keys() -> Array:      # texto del paso y de la pista
	return []

func freed_loot() -> Dictionary:
	return {}

func tint() -> Color:
	return sky.tint()

func targets() -> Array:
	return machines()

func active() -> int:
	return down.size()

func stops(b: Node) -> bool:
	return down.has(b.get_instance_id())

## Para una máquina durante unos segundos.
func halt(b: Node, seconds: float) -> void:
	var fresh := not stops(b)
	down[b.get_instance_id()] = {"b": b, "left": seconds}
	if not fresh:
		return
	b.powered = false
	sky.hit(b)
	if _warned <= 0.0:
		_warned = 12.0
		Events.toast.emit(tr(toast_key()).format({"x": tr("bld_" + b.id)}), tint())
	Events.tutorial_event.emit("stuck")

func free_it(b: Node) -> void:
	down.erase(b.get_instance_id())
	b.powered = b.connected and world.colony.efficiency > 0.05

func on_pulse(from: Vector3) -> void:
	for id in down.keys():
		var b: Node = down[id].b
		if is_instance_valid(b) and flat(b.global_position, from) < world.player.PULSE + b.radius:
			free_it(b)
			sky.tonight().freed += 1
			var top: Vector3 = b.global_position + Vector3.UP * b._top() * 0.6
			world.add_child(Fx.burst(top, tint(), 26))
			for k in freed_loot():
				Game.add_item(k, freed_loot()[k], top)
			Events.tutorial_event.emit("unstuck")

func tick(delta: float) -> void:
	_warned -= delta
	for id in down.keys():
		var d: Dictionary = down[id]
		if not is_instance_valid(d.b):
			down.erase(id)
			continue
		d.left -= delta
		if d.left <= 0.0:
			free_it(d.b)

func dawn() -> void:
	for id in down.keys():
		if is_instance_valid(down[id].b):
			free_it(down[id].b)

func blocked(b: Node, guide: RefCounted) -> Dictionary:
	if not stops(b):
		return {}
	var k := guide_keys()
	return guide._step("free:" + b.id, k[0], {"x": guide._a("bld_" + b.id)}, {"keys": "Space", "action": "pulse", "pos": b.global_position,
		"name": tr("bld_" + b.id), "size": b.radius, "hint": tr(k[1])})

func draw_radar(hud: Node, at: Callable) -> void:
	var blink := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 110.0)
	for id in down:
		if is_instance_valid(down[id].b):
			hud.radar.draw_circle(at.call(down[id].b.global_position), 5.5, Color(UiTheme.RED, 0.45 + 0.55 * blink))

func draw_map(map: Control) -> void:
	for id in down:
		if is_instance_valid(down[id].b):
			var p: Vector3 = down[id].b.global_position
			map.overlay.draw_circle(map._to_map(Vector2(p.x, p.z)), 5.0, UiTheme.RED)
