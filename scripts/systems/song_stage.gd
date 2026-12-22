class_name SongStage
extends Node3D
## La escena de la canción: la tripulación deja lo que hacía, se sienta en corro junto a la baliza
## con sus instrumentos y las frases van entrando una detrás de otra. Dura unos 40 segundos, se
## puede saltar, y al terminar cada uno vuelve a lo suyo. Las reglas están en song.gd.

signal done

const WIDE := Vector2(4.9, 2.9)      # medio ancho y medio fondo del corro con la banda entera
const SMALL := Vector2(2.9, 2.3)     # y con pocos
const FADE := 0.4
const BUSY := 6                # notas flotando a la vez, por voz

## Cómo sostiene cada uno su instrumento. `on`: «torso» lo cuelga del pecho; «floor» lo apoya
## delante. Las manos las mueve _hands().
const HOLD := {
	"brisa": {"on": "torso", "at": Vector3.ZERO},
	"kobalt": {"on": "floor", "at": Vector3(0, 0, 0.06)},
	"pixel": {"on": "torso", "at": Vector3(0, 0.06, 0.06)},
	"orbita": {"on": "floor", "at": Vector3(0, 0.02, 0.02)},
	"musgo": {"on": "floor", "at": Vector3(0.02, 0, 0.06)},
	"chatarra": {"on": "torso", "at": Vector3(0.02, 0.08, 0.05)},
	"vigia": {"on": "torso", "at": Vector3(0, 0.02, 0.02)},
	"lira": {"on": "floor", "at": Vector3(0, 0, 0.02)},
}

const WIND := ["brisa", "vigia"]

var song: Node                 # song.gd
var mix: Array
var eight := false
var w: Node
var player: SongPlayer
var cast := {}                 # id -> lo que hace cada uno en la escena
var plan := []
var centre: Vector3
var _ring := SMALL
var _side := Vector3.RIGHT
var _light: OmniLight3D
var _tint := Color("9ad8ff")
var _rig: Node3D               # la cámara
var _was := {}                 # cómo estaba todo antes
var _veil: CanvasLayer
var _black: ColorRect
var _cards := []
var _hint: Label
var _asked := 0.0              # tiempo que queda para confirmar que se salta
var _closing := false
var _pulse := 0.0
var _last_beat := -1

func setup(p_song: Node, p_mix: Array, p_eight: bool) -> void:
	name = "SongStage"
	song = p_song
	mix = p_mix.duplicate(true)
	eight = p_eight
	player = song.player
	w = song.world

func _ready() -> void:
	plan = plan_for(mix, eight)
	_build_veil()
	w.player.input_locked = true
	Sfx.hush(true, FADE)
	player.stop(FADE)
	await _dark(true)
	if not is_inside_tree():
		return
	_gather()
	await get_tree().create_timer(0.25, false).timeout
	_dark(false, 0.9)
	player.play(plan)
	player.finished.connect(_close, CONNECT_ONE_SHOT)

## Vueltas de la canción: las frases entran de una en una, luego todas juntas, y al final se queda
## el fondo solo. Con las ocho voces RIKO también silba en el tutti y dura una vuelta más.
static func plan_for(p_mix: Array, p_eight: bool) -> Array:
	var out := []
	for i in p_mix.size():
		out.append({"bed": i, "parts": SongPlayer.parts_of(p_mix.slice(0, i + 1))})
	var all := SongPlayer.parts_of(p_mix)
	for i in (2 if p_eight else 1):
		var parts := all.duplicate()
		if p_eight:
			parts.append(["riko", p_mix[3 - i * 3].p])
		out.append({"bed": 4 if i == 0 else 1, "parts": parts})
	out.append({"bed": 5, "parts": []})
	return out

# ------------------------------------------------------------------ montar y desmontar
func _gather() -> void:
	_rig = w.camera_rig
	_was = {"target": _rig.target, "dist": _rig.distance_target, "pitch": _rig.pitch, "rot": _rig.locked_rotation,
		"pos": w.player.global_position, "facing": w.player.facing, "stone": song.stone.global_transform, "hud": w.hud.visible}
	w.hud.visible = false
	if w.player.driving:
		w.toggle_vehicle()
	var out: Vector3 = _rig.forward_flat()
	var side: Vector3 = _rig.right_flat()
	var here: Vector3 = song.stone.global_position
	var crew: int = song.band().size()
	_ring = SMALL.lerp(WIDE, clampf((crew - 2) / 6.0, 0.0, 1.0))
	# El corro queda a un lado de RIKO, visto desde la cámara: del que haya más sitio, y un poco
	# más hacia la cámara si la baliza u otro edificio estorban.
	var best := INF
	for turn in [1.0, -1.0]:
		for step in 21:
			var near: int = step % 7
			var far: int = step / 7
			var p: Vector3 = here + side * turn * (_ring.x * 0.94 + far * 2.0) + out * (_ring.y * 0.30 - near * 0.9)
			var bad: float = near * 0.3 + far * 0.5 + (0.0 if turn > 0.0 else 0.2) + _crowded(p)
			if bad < best:
				best = bad
				centre = p
				_side = side * turn
	side = _side
	centre.y = w.height_at(centre.x, centre.z)
	_seat_riko(out, side)
	_seat_band(out, side)
	_light = OmniLight3D.new()
	_light.omni_range = 11.0
	_light.light_color = _tint
	_light.light_energy = 1.6
	_light.position = centre + Vector3.UP * 3.0
	_light.shadow_enabled = false
	add_child(_light)
	global_position = Vector3.ZERO
	var eye := Node3D.new()
	add_child(eye)
	eye.global_position = centre + Vector3.UP * 0.4
	if crew == 0:
		eye.global_position = w.player.global_position + side * 1.3 + Vector3.UP * 0.7
	_rig.target = eye
	_rig.locked_rotation = true
	_rig.distance_target = lerpf(12.0, 18.0, clampf(crew / 7.0, 0.0, 1.0))
	_rig.pitch = -27.0
	_rig.distance = _rig.distance_target + 5.0
	_rig.snap()

## Cuánto estorba lo construido (y el agua, y las cuestas) a un corro con el centro aquí.
func _crowded(p: Vector3) -> float:
	var bad := 0.0
	for o in song.in_the_way():
		bad += maxf(0.0, o.z + _ring.x + 0.6 - Vector2(o.x - p.x, o.y - p.z).length()) * 2.0
	for i in 8:
		var q := p + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * _ring.x
		bad += absf(w.height_at(q.x, q.z) - w.height_at(p.x, p.z)) * 0.8
		if w.is_liquid_at(q.x, q.z):
			bad += 3.0
	return bad

func _seat_riko(out: Vector3, side: Vector3) -> void:
	var p: Node = w.player
	var seat := centre - side * _ring.x * 0.95 - out * _ring.y * 0.31
	seat.y = w.height_at(seat.x, seat.z)
	song.stone.global_position = seat
	var to := centre - seat
	to.y = 0.0
	to = to.normalized()
	song.stone.rotation.y = atan2(-to.z, to.x)
	p.harvesting = {}
	p.acting = {}
	p.velocity = Vector3.ZERO
	p.facing = to
	p.global_position = seat
	var legs: Vector3 = p.model.piernas()
	# Las caderas, en el borde de la piedra; el origen del robot sentado queda entre sus pies.
	p.model.position = Vector3(to.x, 0, to.z) * (legs.x * 0.55) + Vector3.UP * maxf(0.42 - legs.y, 0.0)
	p.model.gestos = false
	p.model.actuar("pose_sentado", true)
	cast["riko"] = {"node": p, "rig": p.model, "yaw": atan2(-to.z, to.x), "base": p.model.position, "t": 9.0, "n": 0, "deg": 3}

## Los que tocan y los que escuchan, en arco del otro lado del corro.
func _seat_band(out: Vector3, side: Vector3) -> void:
	var play: Array = song.singers(mix)
	var all: Array = song.band()
	# Los de una misma frase, juntos; quien no toca, en los extremos.
	var order: Array = play.duplicate()
	for v in all:
		if not v in order:
			if order.size() % 2 == 0:
				order.append(v)
			else:
				order.push_front(v)
	var n := order.size()
	for i in n:
		var rid: String = order[i]
		var node: Node = w.companion_node(rid)
		if node == null:
			continue
		# De izquierda a derecha, por el fondo y con el mismo hueco entre todos: nadie da la espalda
		# a quien mira ni tapa al de al lado.
		var x := lerpf(-0.72, 0.98, (i + 0.5) / n if n < 7 else float(i) / (n - 1))
		var spot := centre + side * x * _ring.x + out * sqrt(1.0 - x * x * 0.96) * (_ring.y + (0.6 if n > 5 and i % 2 else 0.0))
		spot = w.resolve_collision(spot, 0.5)
		spot.y = w.height_at(spot.x, spot.z)
		var c := {"node": node, "rig": node.model, "duty": node.duty(), "away": node.visible, "from": node.global_position,
			"spot": spot, "t": 9.0, "n": 0, "deg": 3, "plays": rid in play, "base": Vector3.ZERO}
		# Cara al centro, abierto un poco hacia quien mira.
		var to := (centre - spot).normalized() * 0.75 - out * 0.45
		c.yaw = atan2(-to.z, to.x)
		cast[rid] = c
		Game.set_duty(rid, "song")
		node.visible = true
		node.label.visible = false
		node.global_position = spot
		node._vel = Vector3.ZERO
		node.mode = "idle"
		node.model.rotation.y = c.yaw
		node.model.gestos = false
		node.model.soltar()
		if c.plays:
			_give(rid, c)

func _give(rid: String, c: Dictionary) -> void:
	var h: Dictionary = HOLD[rid]
	var inst := MeshInstance3D.new()
	inst.mesh = Models.mesh("inst_" + rid)
	inst.position = h.at
	c.inst = inst
	c.gear = [inst]
	if h.on == "torso":
		c.gear = [c.rig.colgar(inst, "torso")]
	else:
		c.rig.esqueleto.add_child(inst)
	if rid == "kobalt":
		for m in ["mano_d", "mano_i"]:
			var stick := MeshInstance3D.new()
			stick.mesh = Models.mesh("inst_kobalt_hand")
			c.gear.append(c.rig.colgar(stick, m))
	var arms := SongArms.new()
	arms.space = inst
	arms.attach(c.rig)
	arms.weight = 1.0
	arms.goal = 1.0
	c.arms = arms
	c.gear.append(arms)
	_hands(rid, c, 9.0)

func _close() -> void:
	if _closing:
		return
	_closing = true
	player.stop(0.8)
	await _dark(true)
	_restore()
	await get_tree().create_timer(0.15, false).timeout
	Sfx.hush(false, 3.0)
	done.emit()
	await _dark(false, 0.6)
	queue_free()

func _restore() -> void:
	for rid in cast:
		var c: Dictionary = cast[rid]
		if not is_instance_valid(c.node):
			continue
		c.rig.gestos = true
		c.rig.position = Vector3.ZERO
		c.rig.rotation.z = 0.0
		c.rig.soltar()
		c.rig.mirar(null)
		for g in c.get("gear", []):
			g.queue_free()
		if rid == "riko":
			continue
		c.node.label.visible = true
		c.node.visible = c.away
		c.node.think = 0.0
		Game.set_duty(rid, c.duty)
	cast = {}
	if _was.is_empty():
		return
	w.player.global_position = _was.pos
	w.player.facing = _was.facing
	w.player.input_locked = false
	song.stone.global_transform = _was.stone
	w.hud.visible = _was.hud
	_rig.target = _was.target
	_rig.distance_target = _was.dist
	_rig.pitch = _was.pitch
	_rig.locked_rotation = _was.rot
	_rig.snap()
	_was = {}

func _exit_tree() -> void:
	# Si el mundo se cierra a mitad (salir al menú), nadie se queda con el encargo.
	for rid in cast:
		if rid != "riko":
			Game.set_duty(rid, cast[rid].duty)
	Sfx.hush(false, 0.3)

# ------------------------------------------------------------------ mientras suena
## Lo llama cada robot en vez de su tarea (GameSystem.companion_tick).
func move(robot: Node, _delta: float) -> bool:
	var c: Dictionary = cast.get(robot.rid, {})
	if c.is_empty():
		return false
	robot.global_position = c.spot
	robot._vel = Vector3.ZERO
	robot._saludo = 9.0
	robot.model.rotation.y = c.yaw
	return true

func _process(delta: float) -> void:
	_asked = maxf(0.0, _asked - delta)
	if _hint != null:
		_hint.text = tr("song_skip_sure" if _asked > 0.0 else "song_skip")
		_hint.modulate.a = 1.0 if _asked > 0.0 else 0.6
	if cast.is_empty() or not player.playing:
		return
	var e := player.elapsed()
	if e < 0.0:
		return
	var turn := mini(int(e / player.spin), plan.size() - 1)
	var beat := player.beat()
	var parts: Array = plan[turn].parts
	for rid in cast:
		var c: Dictionary = cast[rid]
		c.t += delta
		c["busy"] = false
	for p in parts:
		if cast.has(p[0]):
			_play_part(p[0], cast[p[0]], song.phrase(p[1]), beat, turn)
	for rid in cast:
		_sway(rid, cast[rid], e, delta)
	_glow(beat, turn, parts, delta)
	for i in _cards.size():
		var on: bool = i <= turn and turn < plan.size() - 1
		_cards[i].score.at(beat if on else -1.0)
		_cards[i].box.modulate.a = lerpf(_cards[i].box.modulate.a, 1.0 if on else 0.32, 1.0 - exp(-delta * 5.0))

## Avisa de cada nota nueva de una frase: chispa de luz, nota que sube y mano que se mueve.
func _play_part(rid: String, c: Dictionary, ph: Dictionary, beat: float, turn: int) -> void:
	var i := -1
	for k in ph.notes.size():
		if beat >= ph.notes[k][0]:
			i = k
	if i < 0:
		return
	var n: Array = ph.notes[i]
	c.busy = c.busy or beat < n[0] + n[2]
	var key := "%d:%s:%d" % [turn, ph.id, i]
	if c.get("key_" + ph.id, "") == key:
		return
	c["key_" + ph.id] = key
	c.t = 0.0
	c.n += 1
	c.deg = int(n[1])
	c.len = float(n[2])
	var tint: Color = song.TINT[ph.color]
	c.rig.destello(tint, 0.22, 0.3)
	_note(c, tint, int(n[1]))

func _sway(rid: String, c: Dictionary, e: float, delta: float) -> void:
	var rig: Node3D = c.rig
	var b := e / 60.0 * float(song.cfg.bpm)
	var amount := 1.0 if c.busy else 0.55
	rig.rotation.z = sin(b * PI * 0.5 + (0.6 if rid == "riko" else 0.0)) * 0.045 * amount
	rig.position.y = c.base.y + absf(sin(b * PI * 0.5)) * 0.035 * amount * (0.4 if rid == "riko" else 1.0)
	if c.has("arms"):
		_hands(rid, c, c.t)
	# Quien canta mira al corro; los demás, a quien canta.
	var look: Vector3 = centre + Vector3.UP * 1.5
	for o in cast:
		if o != rid and cast[o].busy and cast[o].t < 0.8:
			look = cast[o].node.global_position + Vector3.UP * 1.6
			break
	# Los de viento no apartan la boca del instrumento.
	if rid in WIND and c.get("busy", false):
		look = c.node.global_position + Vector3(cos(c.yaw), 0, -sin(c.yaw)) * 2.5 + Vector3.UP * 1.0
	c.look = c.get("look", look).lerp(look, 1.0 - exp(-delta * 2.0))
	rig.mirar(c.look)

## Dónde va cada mano, en los ejes del instrumento (X derecha, Y arriba, -Z delante). `t` son los
## segundos desde la última nota y `c.deg` su altura.
func _hands(rid: String, c: Dictionary, t: float) -> void:
	var hit := exp(-t * 9.0)
	var k := clampf((float(c.deg) + 1.0) / 9.0, 0.0, 1.0)
	var odd: bool = int(c.n) % 2 == 0
	var a: SongArms = c.arms
	match rid:
		"brisa":
			var d := Vector3(0, -0.907, -0.421)
			var top := Vector3(0, 0.74, -0.37)
			a.left = top + d * (0.25 + 0.012 * hit) + Vector3(-0.05, 0.0, 0.035)
			a.right = top + d * (0.45 + 0.05 * (1.0 - k)) + Vector3(0.05, 0.0, 0.035)
		"kobalt":
			var up := Vector3(0.27, 1.10, -0.40)
			var down := Vector3(0.20, 0.90, -0.48)
			var r := up.lerp(down, hit if odd else 0.0)
			var l := up.lerp(down, 0.0 if odd else hit)
			a.right = r
			a.left = Vector3(-l.x, l.y, l.z)
		"pixel":
			a.right = Vector3(0.05 + 0.13 * k, 0.25 - 0.045 * (hit if odd else 0.0), -0.40)
			a.left = Vector3(-0.16 + 0.05 * k, 0.25 - 0.045 * (0.0 if odd else hit), -0.40)
		"orbita":
			c.reach = lerpf(c.get("reach", 0.4), 1.0 - k, 0.12)
			a.right = Vector3(0.24 + 0.24 * c.reach, 1.26 + 0.012 * sin(t * 37.0), -0.50)
			a.left = Vector3(-0.36, 1.03 + (0.05 if c.get("busy", false) else 0.0), -0.50)
		"musgo":
			c.reach = lerpf(c.get("reach", 0.5), k, 0.2)
			a.left = Vector3(-0.05, 1.62 - 0.34 * c.reach, -0.50)
			a.right = Vector3(0.05 + 0.10 * hit, 0.98, -0.32 + 0.03 * hit)
		"chatarra":
			c.reach = lerpf(c.get("reach", 0.5), k, 0.3)
			a.right = Vector3(0.20, 0.14 + (0.09 if odd else -0.09) * (1.0 - 2.0 * hit), -0.47)
			a.left = Vector3(-0.40 + 0.22 * c.reach, 0.36 - 0.10 * c.reach, -0.42)
		"vigia":
			a.left = Vector3(-0.02, 0.50 - 0.015 * hit, -0.50)
			a.right = Vector3(0.26, 0.10, -0.46)
		"lira":
			var z := -0.50 - 0.34 * (1.0 - k)
			a.right = Vector3(0.05 + 0.10 * hit, 1.24 + 0.10 * k, z)
			a.left = Vector3(-0.05 - (0.08 * hit if not odd else 0.0), 1.10, -0.52 - 0.1 * sin(float(c.n)))

func _glow(beat: float, turn: int, parts: Array, delta: float) -> void:
	var ib := int(beat)
	if ib != _last_beat:
		_last_beat = ib
		if ib % 4 == 0 and not parts.is_empty():
			_pulse = 1.0
			if turn >= mix.size() - 1:
				_wave(turn - mix.size() + 1)
	_pulse = maxf(0.0, _pulse - delta * 1.4)
	# La luz del corro mezcla los colores de las frases que suenan.
	var want := Color(0.6, 0.8, 1.0)
	if not parts.is_empty():
		want = Color(0, 0, 0)
		var seen := mini(turn + 1, mix.size())
		for i in seen:
			want += song.TINT[song.phrase(mix[i].p).color] / float(seen)
	_tint = _tint.lerp(want, 1.0 - exp(-delta * 2.0))
	_light.light_color = _tint
	_light.light_energy = 1.4 + 1.2 * _pulse + 0.25 * minf(turn, 4)

## Onda de luz que se abre por el suelo al empezar el compás, cuando ya tocan todos.
func _wave(k: int) -> void:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.975
	t.outer_radius = 1.0
	t.rings = 72
	t.ring_segments = 5
	m.mesh = t
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(_tint, 0.55)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.global_position = (centre if cast.size() > 1 else w.player.global_position) + Vector3.UP * 0.35
	m.scale = Vector3.ONE * 0.6
	var tw := m.create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var r := _ring.x + 2.0 + 0.8 * k
	tw.tween_property(m, "scale", Vector3(r, 1.0, r), 2.2)
	tw.tween_property(mat, "albedo_color:a", 0.0, 2.2)
	tw.chain().tween_callback(m.queue_free)

## Nota de luz que sube desde quien toca.
func _note(c: Dictionary, tint: Color, deg: int) -> void:
	if c.get("fly", 0) >= BUSY:
		return
	c.fly = c.get("fly", 0) + 1
	var s := Sprite3D.new()
	s.texture = UiTheme.glyph("note")
	s.pixel_size = 0.0062
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.modulate = Color(tint.lightened(0.12), 0.0)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s)
	var from: Vector3 = c.node.global_position + Vector3(randf_range(-0.3, 0.3), c.rig.altura() * 0.82 + 0.07 * deg, randf_range(-0.3, 0.3))
	s.global_position = from
	var tw := s.create_tween().set_parallel(true)
	tw.tween_property(s, "global_position", from + Vector3(randf_range(-0.5, 0.5), 1.7, randf_range(-0.5, 0.5)), 2.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(s, "modulate:a", 0.95, 0.12)
	tw.tween_property(s, "modulate:a", 0.0, 1.1).set_delay(0.9)
	tw.chain().tween_callback(func():
		c.fly -= 1
		s.queue_free())

# ------------------------------------------------------------------ encima de la escena
func _build_veil() -> void:
	_veil = CanvasLayer.new()
	_veil.layer = 40
	add_child(_veil)
	var root := Control.new()
	root.theme = UiTheme.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_veil.add_child(root)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 14)
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	strip.offset_bottom = -26
	strip.offset_top = -26
	root.add_child(strip)
	for s in mix:
		strip.add_child(_card(s))
	_hint = UiTheme.label(tr("song_skip"), 15, UiTheme.TEXT)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.offset_right = -24
	_hint.offset_left = -24
	_hint.offset_top = 20
	root.add_child(_hint)
	_black = ColorRect.new()
	_black.color = Color(0.01, 0.015, 0.03, 0.0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_black)

func _card(s: Dictionary) -> Control:
	var ph: Dictionary = song.phrase(s.p)
	var tint: Color = song.TINT[ph.color]
	var p := PanelContainer.new()
	p.theme_type_variation = "SoftPanel"
	p.modulate.a = 0.0
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	for v in (s.v if not s.v.is_empty() else ["riko"]):
		h.add_child(UiTheme.tex_rect(portrait(v), 46))
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 3)
	h.add_child(v2)
	v2.add_child(UiTheme.title(song.phrase_name(s.p), 15, tint.lightened(0.2)))
	var sc := SongScore.new(ph, tint, Vector2(190, 34))
	v2.add_child(sc)
	_cards.append({"box": p, "score": sc})
	return p

static func portrait(rid: String) -> Texture2D:
	return UiTheme.icon("robot" if rid == "riko" else "robot_" + rid)

func _dark(on: bool, secs: float = FADE) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 1.0 if on else 0.0, secs)
	await tw.finished

## Nada de lo que se pulse llega al juego. Dos veces la misma intención, y se salta.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or _closing:
		return
	get_viewport().set_input_as_handled()
	var press: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventKey:
		press = event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE, KEY_E]
	if not press or _was.is_empty() or player.elapsed() < 0.8:
		return
	if _asked > 0.0:
		_close()
	else:
		_asked = 2.5
