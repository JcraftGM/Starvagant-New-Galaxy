class_name SongEnding
extends Node
## El final con música. Si la colonia ha tocado alguna vez con las ocho voces, esa misma mezcla
## acompaña la escena del nodo (dos voces más en cada vuelta) y la canción entera, «ocho_voces»,
## acompaña el mensaje a Saily, a la tripulación y a los ecos. Sin esa mezcla el final es el de
## siempre. Lo usa cinematic.gd.

const Song := preload("res://scripts/systems/song.gd")
const WHOLE := "res://assets/audio/song/ocho_voces.ogg"
const BAR := 240.0 / 76.0          # un compás de la canción entera (tools/audio/song.py)
const CREW_BAR := 10               # entra la banda
const ECHO_BAR := 18               # los ecos, en la luz
const LAST_BAR := 26               # la despedida
const TURNS := 5                   # vueltas de la mezcla del jugador en la escena

var cine: Node                     # cinematic.gd
var mix: Array
var player: SongPlayer
var ray := []                      # de dónde sale y hacia dónde va el rayo
var _plan: Array
var _phrases := {}
var _whole: Array = []             # dos altavoces para la canción entera, para saltar sin cortes
var _from := 0.0                   # segundo de la canción en que empezó el que suena
var _t := 0.0                      # segundos desde entonces
var _strip: HBoxContainer
var _faces := {}                   # voz -> retrato
var _last := {}

## La mezcla con las ocho voces, si la hay y se puede tocar.
static func make(p_cine: Node) -> SongEnding:
	var m: Array = Game.systems.get("song", {}).get("final", [])
	var all := {}
	for p in Data.system("song").phrases:
		all[p.id] = p
	if m.size() != 4 or not m.all(func(s): return all.has(s.p)):
		return null
	var e := SongEnding.new()
	e.cine = p_cine
	e.mix = m
	e._phrases = all
	p_cine.add_child(e)
	return e

func _ready() -> void:
	name = "SongEnding"
	Sfx.hush(true, 1.0)
	create_tween().tween_callback(Sfx.still).set_delay(1.1)
	player = SongPlayer.new()
	add_child(player)
	_plan = SongStage.plan_for(mix, true).slice(0, TURNS)
	_plan.append({"bed": 5, "parts": []})
	for i in 2:
		var a := AudioStreamPlayer.new()
		a.bus = "Music"
		add_child(a)
		_whole.append(a)
	if ResourceLoader.exists(WHOLE):
		_whole[0].stream = load(WHOLE)
		_whole[1].stream = _whole[0].stream
	_build_strip()
	player.play(_plan)

func _exit_tree() -> void:
	Sfx.hush(false, 2.0)

# ------------------------------------------------------------------ la escena del nodo
## Segundos que faltan para que empiece la vuelta n de la mezcla.
func until(n: int) -> float:
	return maxf(0.0, n * player.spin - player.elapsed()) if player.playing else 0.0

func _build_strip() -> void:
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override("separation", 10)
	_strip.alignment = BoxContainer.ALIGNMENT_CENTER
	_strip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_strip.offset_top = -28
	_strip.offset_bottom = -28
	cine.space.canvas.add_child(_strip)
	cine.space.subtitle.position.y -= 78
	for s in mix:
		for v in s.v:
			_face(v)
	_face("riko")

func _face(v: String) -> void:
	var t := UiTheme.tex_rect(SongStage.portrait(v), 58)
	t.modulate = Color(1, 1, 1, 0.0)
	t.pivot_offset = Vector2(29, 44)
	_strip.add_child(t)
	_faces[v] = t

func _process(delta: float) -> void:
	_t += delta
	if not player.playing or player.elapsed() < 0.0:
		return
	var turn := mini(int(player.elapsed() / player.spin), _plan.size() - 1)
	var beat := player.beat()
	for p in _plan[turn].parts:
		var ph: Dictionary = _phrases[p[1]]
		var i := -1
		for k in ph.notes.size():
			if beat >= ph.notes[k][0]:
				i = k
		var key := "%d:%d" % [turn, i]
		if i < 0 or _last.get(p[0], "") == key:
			continue
		_last[p[0]] = key
		_sing(p[0], Song.TINT[ph.color], int(ph.notes[i][1]))

## Una nota: el retrato de quien la toca da un respingo y la nota se va por el rayo.
func _sing(v: String, tint: Color, deg: int) -> void:
	if _faces.has(v):
		var f: Control = _faces[v]
		f.modulate = Color(tint.lightened(0.6), 1.0)
		f.scale = Vector2.ONE * 1.16
		var tw := f.create_tween().set_parallel(true)
		tw.tween_property(f, "scale", Vector2.ONE, 0.35).set_ease(Tween.EASE_OUT)
		tw.tween_property(f, "modulate", Color.WHITE, 0.5)
	if ray.is_empty():
		return
	var s := Sprite3D.new()
	s.texture = UiTheme.glyph("note")
	s.pixel_size = 0.046
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.modulate = Color(tint.lightened(0.15), 0.0)
	cine.space.add_child(s)
	var a: Vector3 = ray[0] + Vector3(0, (deg - 3) * 1.1, 1.5)
	s.position = a
	var tw2 := s.create_tween().set_parallel(true)
	tw2.tween_property(s, "position", a + (ray[1] - ray[0]), 4.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw2.tween_property(s, "modulate:a", 1.0, 0.25)
	tw2.tween_property(s, "modulate:a", 0.0, 1.2).set_delay(3.0)
	tw2.chain().tween_callback(s.queue_free)

# ------------------------------------------------------------------ la canción entera
## Deja la mezcla y empieza la canción entera, con el mensaje en pantalla.
func whole() -> void:
	player.stop(1.6)
	ray = []
	var tw := _strip.create_tween()
	tw.tween_property(_strip, "modulate:a", 0.0, 0.6)
	tw.tween_callback(_strip.queue_free)
	_seek(0.0)

## Segundos hasta el compás `bar` de la canción.
func left(bar: float) -> float:
	return maxf(0.0, bar * BAR - _from - _t)

## Lleva la canción al compás `bar`. Si ya llega ahí por su pie, no se nota.
func go(bar: float) -> void:
	if left(bar) > 0.6:
		_seek(bar * BAR)

func _seek(at: float) -> void:
	_whole.reverse()
	var on: AudioStreamPlayer = _whole[0]
	var off: AudioStreamPlayer = _whole[1]
	if off.playing:
		var tw := off.create_tween()
		tw.tween_property(off, "volume_db", -50.0, 0.7)
		tw.tween_callback(off.stop)
	_from = at
	_t = 0.0
	if on.stream == null:
		return
	on.volume_db = 0.0
	on.play(at)

## La banda, uno a uno, y después las cuatro frases con lo que contaba cada eco. Quien pulse
## algo pasa a los créditos.
func encore() -> void:
	go(CREW_BAR)
	if await _crew():
		await _echoes()
	cine._skip = false
	go(LAST_BAR)

func _crew() -> bool:
	var box := _center(26)
	box.add_child(_mid(UiTheme.title(tr("song_title"), 38, UiTheme.GOLD)))
	var names := []
	for s in mix:
		for v in s.v:
			names.append(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var cols := []
	for v in ["riko"] + names:
		var c := VBoxContainer.new()
		c.custom_minimum_size.x = 146
		c.add_theme_constant_override("separation", 4)
		var f := UiTheme.tex_rect(SongStage.portrait(v), 96)
		f.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.add_child(f)
		c.add_child(_mid(UiTheme.title(Data.game.protagonist_name if v == "riko" else Song.robot_name(v), 19, UiTheme.TEXT)))
		var ins := _mid(UiTheme.label(tr("song_inst_" + v), 15, UiTheme.CYAN))
		ins.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.add_child(ins)
		c.modulate = Color(1, 1, 1, 0.16)
		row.add_child(c)
		cols.append(c)
	_show(box)
	var go_on := true
	for i in cols.size():
		if not await cine._wait(left(CREW_BAR + 0.5 + i * 0.75)):
			go_on = false
			break
		cols[i].create_tween().tween_property(cols[i], "modulate:a", 1.0, 0.6)
	if go_on:
		go_on = await cine._wait(left(ECHO_BAR - 0.2))
	_hide(box)
	return go_on

func _echoes() -> bool:
	for i in mix.size():
		var ph: Dictionary = _phrases[mix[i].p]
		var tint: Color = Song.TINT[ph.color]
		var box := _center(14)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		for v in mix[i].v:
			row.add_child(UiTheme.tex_rect(SongStage.portrait(v), 84))
		box.add_child(row)
		box.add_child(_mid(UiTheme.title(tr("song_" + ph.id), 26, tint.lightened(0.25))))
		var sc := SongScore.new(ph, tint, Vector2(420, 52))
		sc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(sc)
		box.add_child(_mid(UiTheme.wrap(tr("echo_" + ph.id), 27, Color.WHITE, 980)))
		_show(box)
		var end := ECHO_BAR + 2.0 * (i + 1) - 0.15
		var go_on := true
		while go_on and left(end) > 0.0:
			# El cursor pasa por la frase al ritmo de la canción: ocho pulsos, dos compases.
			sc.at(8.0 - (left(end + 0.15)) / BAR * 4.0)
			go_on = await cine._wait(0.03)
		_hide(box)
		if not go_on:
			return false
	return true

## Baja la canción si detrás viene otra.
func bow_out(secs: float) -> void:
	for a in _whole:
		if a.playing:
			a.create_tween().tween_property(a, "volume_db", -60.0, secs)

## Lo que le queda a la canción, con un respiro al final.
func rest() -> float:
	return (_whole[0].stream.get_length() if _whole[0].stream != null else 0.0) - _from - _t + 1.5

# ------------------------------------------------------------------ rótulos
func _center(gap: int) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.theme = UiTheme.theme()
	b.add_theme_constant_override("separation", gap)
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	b.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	b.grow_horizontal = Control.GROW_DIRECTION_BOTH
	b.grow_vertical = Control.GROW_DIRECTION_BOTH
	cine.space.canvas.add_child(b)
	return b

func _mid(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _show(c: Control) -> void:
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.7)

func _hide(c: Control) -> void:
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 0.0, 0.4)
	tw.tween_callback(c.queue_free)
