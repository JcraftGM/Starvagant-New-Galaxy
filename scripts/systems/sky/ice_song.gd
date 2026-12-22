extends SkyFront
## NÁCAR: el hielo que canta. Cada noche, después de la primera ráfaga, unas losas de hielo se
## encienden en fila cerca de RIKO. Cada una da una nota al pisarla (es el tema de los dos soles)
## y hay que llegar a la siguiente antes de que se apague. Al final espera una almeja gigante.

const Fx := preload("res://scripts/entities/fx.gd")
const ICE := Color("7fe6ff")
const NOTES := [7, 8, 7, 3, 2, 0, 3, 7]      # semitonos sobre re: las ocho primeras notas del tema

var slabs: Array = []          # {node, pos, mat, normal}
var step := 0                  # losa que toca
var left := 0.0                # segundos para pisarla
var goal := Vector3.ZERO
var clam: MeshInstance3D
var _post: MeshInstance3D      # haz de luz sobre la losa que toca, para verla entre los cristales
var _tries := 0
var _seek := 0                 # intentos que quedan de encontrar sitio, uno por fotograma
var _done_day := -1            # día en que ya se siguió
var _day := -1
var _rng := RandomNumberGenerator.new()

func setup() -> void:
	_rng.randomize()
	_done_day = int(sky.here.get("ice_day", -1))

func tick(delta: float) -> void:
	if Clock.phase != "night":
		if not slabs.is_empty():
			_melt(false)
		return
	if _day != Clock.day:
		_day = Clock.day
		_tries = 0
	if not slabs.is_empty():
		_play(delta)
	elif _seek > 0:
		_seek -= 1
		if world.interior == null and not world.player.driving and _lay():
			_seek = 0
	elif _done_day != Clock.day and _tries < int(cfg.tries) and Clock.hour > float(cfg.hour) + _tries * float(cfg.gap):
		_tries += 1
		_seek = 120

## «path»: hay un camino tendido.
func check(cond: String) -> bool:
	return cond == "path" and not slabs.is_empty()

# ------------------------------------------------------------------ el camino
## Tiende el camino si cabe alrededor de RIKO.
func _lay() -> bool:
	var way := _way()
	if way.size() <= NOTES.size():
		return false
	goal = way.pop_back()
	for i in way.size():
		slabs.append(_slab(way[i], i))
	step = 0
	left = float(cfg.first)
	clam = MeshInstance3D.new()
	clam.mesh = Models.mesh("pearl_clam")
	clam.scale = Vector3.ONE * 0.01
	add_child(clam)
	clam.global_position = goal
	clam.rotation.y = _rng.randf() * TAU
	clam.create_tween().tween_property(clam, "scale", Vector3.ONE * 2.4, 1.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_post = MeshInstance3D.new()
	_post.mesh = _post_mesh()
	_post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_post)
	_post.global_position = slabs[0].pos
	_note(0, -10.0)
	if not sky.state.has("ice_seen"):
		sky.state["ice_seen"] = true
		Events.say.emit(Data.game.ai_name, tr("sky_song_first").format({"d": sky.dir_to(slabs[0].pos)}))
	Events.tutorial_event.emit("ice_path")
	return true

## Puntos de una curva por suelo despejado, rodeando lo que haya, o menos de los pedidos si no cabe.
func _way() -> Array:
	var a := _rng.randf() * TAU
	var p: Vector3 = world.player.global_position + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(cfg.near[0], cfg.near[1])
	if not _clear(p, 1.3):
		return []
	var out := [_floor(p)]
	var bend := _rng.randf_range(-0.5, 0.5)
	for i in range(1, NOTES.size() + 1):
		var last := i == NOTES.size()      # la almeja, un poco más allá
		var want := a + bend
		var found := false
		for k in 13:      # el rumbo que toca y, si está ocupado, abriéndose a un lado y a otro
			var b := want + ceilf(k / 2.0) * 0.24 * (1.0 if k % 2 == 0 else -1.0)
			var q := p + Vector3(cos(b), 0, sin(b)) * (float(cfg.gap_m) + (1.6 if last else 0.0))
			if _clear(q, 2.2 if last else 1.3) and out.all(func(o): return flat(o, q) > float(cfg.gap_m) - 0.6):
				a = b
				p = q
				found = true
				break
		if not found:
			return out
		out.append(_floor(p))
		if i % 3 == 0:
			bend = -bend
	return out

func _floor(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(world.height_at(p.x, p.z), world.gen.water), p.z)

func _clear(p: Vector3, r: float) -> bool:
	if absf(p.x) > world.gen.half - 40.0 or absf(p.z) > world.gen.half - 40.0 or not world.chunks.has(world.chunk_of(p)):
		return false
	var h := _floor(p).y
	for k in 6:
		var q := p + Vector3(cos(k * TAU / 6.0), 0, sin(k * TAU / 6.0)) * r
		if absf(_floor(q).y - h) > 0.7:
			return false
	return world.resolve_collision(p, r).distance_to(p) < 0.05 and world.site_at(p, 2.0).is_empty()

func _slab(p: Vector3, i: int) -> Dictionary:
	var cm := CylinderMesh.new()
	cm.top_radius = 1.12
	cm.bottom_radius = 1.3
	cm.height = 0.34
	cm.radial_segments = 6
	cm.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.88, 1.0)
	m.roughness = 0.12
	m.metallic_specular = 0.8
	m.emission_enabled = true
	m.emission = ICE
	m.emission_energy_multiplier = 0.25
	var n := MeshInstance3D.new()
	n.mesh = cm
	n.material_override = m
	add_child(n)
	n.global_position = p + Vector3.UP * 0.02
	n.rotation.y = _rng.randf() * TAU
	n.scale = Vector3(0.01, 1.0, 0.01)
	n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.5).set_delay(i * 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return {"node": n, "pos": p, "mat": m}

func _post_mesh() -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.9
	cm.height = 9.0
	cm.radial_segments = 14
	cm.cap_top = false
	cm.cap_bottom = false
	var gt := GradientTexture2D.new()      # se deshace hacia arriba
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color(1, 1, 1, 0.0))
	gt.gradient.set_color(1, Color(1, 1, 1, 0.6))
	var m: StandardMaterial3D = Fx._mat(Color(ICE, 0.55))
	m.albedo_texture = gt
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cm.material = m
	return cm

func _note(i: int, db: float) -> void:
	Sfx.play("ice_note", db, pow(2.0, NOTES[i] / 12.0))

# ------------------------------------------------------------------ seguirlo
func _play(delta: float) -> void:
	left -= delta
	var me: Vector3 = world.player.global_position
	for i in slabs.size():
		var s: Dictionary = slabs[i]
		var e := 0.12
		if i < step:
			e = 1.6
		elif i == step:
			e = 1.6 + 1.5 * sin(Time.get_ticks_msec() / 130.0)
		elif i == step + 1:
			e = 0.55
		s.mat.emission_energy_multiplier = lerpf(s.mat.emission_energy_multiplier, e, 1.0 - exp(-delta * 8.0))
	if step < slabs.size() and flat(slabs[step].pos, me) < 1.45:
		_note(step, -3.0)
		var s: Dictionary = slabs[step]
		world.add_child(Fx.ring(s.pos + Vector3.UP * 0.4, ICE, 3.2))
		s.node.create_tween().tween_property(s.node, "position:y", s.node.position.y - 0.1, 0.15)
		step += 1
		left = float(cfg.beat)
		Events.tutorial_event.emit("ice_step")
		if step == slabs.size():
			_open()
			return
	_post.global_position = _post.global_position.lerp(slabs[mini(step, slabs.size() - 1)].pos + Vector3.UP * 4.5, 1.0 - exp(-delta * 14.0))
	if left <= 0.0:
		Sfx.play("deny", -10.0, 0.8)
		if step > 0:
			Events.toast.emit(tr("sky_song_lost"), UiTheme.DIM)
		_melt(false)

func _open() -> void:
	_done_day = Clock.day
	sky.here["ice_day"] = Clock.day
	for k in cfg.prize:
		Game.add_item(k, int(cfg.prize[k]), goal + Vector3.UP * 2.4, true)
	for i in 3:
		world.add_child(Fx.burst(goal + Vector3.UP * (0.8 + i * 0.7), ICE if i % 2 == 0 else Color.WHITE, 30))
	Sfx.play("part_found", -4.0, 1.2)
	Events.toast.emit(tr("sky_song_won"), ICE)
	Game.note("ice_song")
	Events.tutorial_event.emit("ice_song")
	_melt(true)

func _melt(won: bool) -> void:
	for s in slabs:
		var tw: Tween = s.node.create_tween()
		tw.tween_interval(1.6 if won else 0.0)
		tw.tween_property(s.node, "scale", Vector3(0.01, 1.0, 0.01), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(s.node.queue_free)
	slabs.clear()
	if _post != null:
		_post.queue_free()
		_post = null
	if clam != null:
		var tw := clam.create_tween()
		tw.tween_interval(3.0 if won else 0.0)
		tw.tween_property(clam, "scale", Vector3.ONE * 0.01, 0.7)
		tw.tween_callback(clam.queue_free)
		clam = null

func row() -> Dictionary:
	if slabs.is_empty():
		return {}
	var p: Vector3 = slabs[mini(step, slabs.size() - 1)].pos
	return {"glyph": "star", "color": ICE, "text": tr("sky_song_row").format({"i": step, "n": slabs.size(), "d": sky.dir_to(p), "s": int(ceil(left))})}

func draw_radar(hud: Node, at: Callable) -> void:
	for i in range(step, slabs.size()):
		hud.radar.draw_circle(at.call(slabs[i].pos), 3.6 if i == step else 1.8, ICE)
	if clam != null:
		hud.radar.draw_circle(at.call(goal), 3.4, Color.WHITE)
