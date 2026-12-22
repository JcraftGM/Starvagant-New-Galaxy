extends "res://scripts/systems/search/task.gd"
## Antena: sigue viva, pero mira hacia cualquier parte. Al conectarse, el plato gira para mirar a
## RIKO: hay que rodearla hasta que la señal suene limpia, primero la de la baliza y después la de
## otra pieza que nadie sabe dónde está. Enseña a leer rumbos de oído antes de tener el Radar.

const FACE := 0.0              # hacia dónde mira el plato en el modelo (radianes)

var linked := false
var q := 0.0                   # 0 ruido, 1 limpia
var _hold := 0.0
var _cone: Node3D
var _cone_mat: ShaderMaterial
var _noise: AudioStreamPlayer
var _tone: AudioStreamPlayer
var _bot := {"a": INF, "dir": 1.0, "q": 0.0, "t": 0.0}

func sites(_taken: Array) -> Array:
	return [site("antenna", 13.0, 7.0, false, func(): return f.pos)]

func build() -> void:
	if data.has("yaw"):
		_turn(data.yaw)
	if done():
		return
	_cone = Node3D.new()
	_cone.position = at(f.pos, 0.5)
	stage.add_child(_cone)
	var m := _fan(24.0, deg_to_rad(7.0))
	_cone_mat = m.material_override
	_cone.add_child(m)
	_cone.visible = false
	_noise = _loop("search_static")
	_tone = _loop("search_tone")

func _loop(name: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.bus = "SFX"
	a.stream = Sfx._stream(name)
	if a.stream is AudioStreamOggVorbis:
		a.stream.loop = true
	stage.add_child(a)
	return a

## Abanico plano que sale del plato: hacia dónde escucha.
func _fan(r: float, half: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 13:
		var d := r * i / 12.0
		for k in 5:
			var a := lerpf(-half, half, k / 4.0)
			st.set_uv(Vector2(k / 4.0, d))
			st.add_vertex(Vector3(cos(a) * d, 0, sin(a) * d))
	for i in 12:
		for k in 4:
			var a := i * 5 + k
			for v in [a, a + 5, a + 1, a + 1, a + 5, a + 6]:
				st.add_index(v)
	var m := ShaderMaterial.new()
	m.shader = Ground.CONE
	m.set_shader_parameter("reach", r)
	m.set_shader_parameter("width", 2.0 * r * tan(half))
	return Ground._node(st.commit(), m)

## `a` es el rumbo (Vector2.angle) al que mira el plato.
func _turn(a: float) -> void:
	var o := thing()
	if not o.is_empty():
		o.thing.r = -a - FACE
		redraw()

func _yaw() -> float:
	var o := thing()
	return -o.thing.r - FACE if not o.is_empty() else 0.0

## Lo que hay que oír ahora: la baliza y luego otra pieza.
func goal() -> Dictionary:
	if int(data.get("stage", 0)) == 0:
		var b: Node = world.colony.find_one("beacon")
		return {"pos": Vector2(b.global_position.x, b.global_position.z) if b != null else world.gen.landing, "key": "search_sig_base"}
	for o in world.features:
		if o.kind == "part" and o.id != f.id and not sys.gone(o) and not sys.exact(o) and Quests.is_next_part(o.part):
			return {"pos": o.pos, "key": "search_sig_part", "f": o}
	for o in world.features:
		if o.kind == "part" and o.id != f.id and not sys.gone(o) and not o.part in sys.cfg.exact:
			return {"pos": o.pos, "key": "search_sig_part", "f": o}
	return {}

func tick(delta: float) -> void:
	if done() or not linked:
		return
	if near > cfg.range or world.player.driving:
		_unlink()
		warn("search_tune_lost")
		return
	var g := goal()
	if g.is_empty():
		_finish_tune()
		return
	var a := _yaw() + angle_difference(_yaw(), (me - f.pos).angle()) * (1.0 - exp(-delta * 5.0))
	_turn(a)
	_cone.rotation.y = -a
	var off := absf(rad_to_deg(angle_difference(a, (g.pos - f.pos).angle())))
	var clean: bool = off <= cfg.tolerance
	q = 1.0 if clean else clampf(1.0 - (off - cfg.tolerance) / 110.0, 0.0, 0.96)
	var c := Color("ff6a5a").lerp(Color("8dff9a"), pow(q, 3.0))
	_cone_mat.set_shader_parameter("color", c)
	_cone_mat.set_shader_parameter("strength", 0.7 + q * 0.6)
	_noise.volume_db = lerpf(-60.0, -14.0, clampf(1.0 - pow(q, 4.0), 0.0, 1.0)) if not clean else -60.0
	_tone.volume_db = lerpf(-40.0, -13.0, pow(q, 2.0))
	_tone.pitch_scale = lerpf(0.55, 1.0, pow(q, 2.0))
	sys.gauge.show_value(tr(g.key), tr("search_clean" if clean else ("search_almost" if q > 0.72 else "search_noise")), q, [0.45, 0.9], 0, [Color("ff6a5a"), Color("ffd36a"), Color("8dff9a")])
	_hold = _hold + delta if clean else 0.0
	if _hold >= cfg.hold:
		_hold = 0.0
		_heard(g)

func _heard(g: Dictionary) -> void:
	stage.add_child(FX.ring(at(f.pos, 5.0), Color("8dff9a"), 12.0))
	data["yaw"] = _yaw()
	data["stage"] = int(data.get("stage", 0)) + 1
	if g.has("f"):
		sys.read(g.f, f.pos, cfg.reading * 0.5, "antenna")
		_finish_tune()
		return
	Sfx.play("search_ping", -4.0, 1.5)
	if goal().is_empty():
		_finish_tune()
	else:
		say("say_antenna_second")

func _finish_tune() -> void:
	data["yaw"] = _yaw()
	_unlink()
	open()

func _unlink() -> void:
	linked = false
	_hold = 0.0
	_cone.visible = false
	_noise.stop()
	_tone.stop()

func _link() -> void:
	linked = true
	_cone.visible = true
	_noise.play()
	_tone.play()
	_bot.a = INF
	Sfx.play("scan", -8.0, 0.8)

func offer(_facing: Vector3) -> Dictionary:
	var d := near - Kinds.collide_radius("part")
	if linked or d > 3.0:
		return {}
	return {"dist": d - 0.1, "text": tr("search_act_tune"), "pos": at(f.pos), "act": _link}

func piece_lock() -> Dictionary:
	return super() if linked else {}

func finish() -> void:
	super()

func guide(g: RefCounted) -> Dictionary:
	if stage == null:
		return {}
	if not linked:
		return g._step("act:tune", "gd_tune", {"x": a_part(g)}, {"pos": at(f.pos), "keys": "E", "name": tr(f.id), "size": 3.2, "tall": 8.3, "ring": false})
	var n := int(data.get("stage", 0))
	return g._step("tune:%d" % n, "gd_tune_turn" if n == 0 else "gd_tune_other", {"x": a_part(g)}, {"hint": tr("gd_h_tune" if n == 0 else "gd_h_tune_other")})

## Da vueltas a la Antena y se da la vuelta si la señal empeora.
func bot(step: Dictionary, b: Node) -> bool:
	if step.sig.get_slice(":", 0) != "tune":
		return false
	if _bot.a == INF:
		_bot = {"a": (me - f.pos).angle(), "dir": 1.0, "q": q, "t": 0.0}
	_bot.t += b._dt
	if q >= 1.0:
		return true
	if _bot.t > 0.5:
		if q < _bot.q - 0.01:
			_bot.dir = -_bot.dir
		_bot.q = q
		_bot.t = 0.0
	_bot.a = (me - f.pos).angle() + _bot.dir * 0.35
	b._go(at(f.pos + Vector2.from_angle(_bot.a) * 6.5), 0.3)
	return true
