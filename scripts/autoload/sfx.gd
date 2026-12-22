extends Node
## Audio: efectos, música por planeta y fase, y ambiente. Si falta un archivo en
## res://assets/audio, sintetiza un efecto sencillo para que nunca haya silencio.

const SFX_DIR := "res://assets/audio/sfx/%s.ogg"
const MUSIC_DIR := "res://assets/audio/music/%s.ogg"
const AMB_DIR := "res://assets/audio/amb/%s.ogg"

var _cache := {}
var _players: Array = []
var music_a: AudioStreamPlayer
var music_b: AudioStreamPlayer
var amb: AudioStreamPlayer
var _music_name := ""
var _amb_name := ""
var _active_a := true
var _hush: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX", "Amb"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	# La música de fondo pasa por su propio canal dentro de «Music»: así se puede callar
	# (hush) mientras suena la canción de la colonia, sin tocar el volumen que eligió el jugador.
	if AudioServer.get_bus_index("Score") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Score")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Music")
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	music_a = AudioStreamPlayer.new()
	music_a.bus = "Score"
	add_child(music_a)
	music_b = AudioStreamPlayer.new()
	music_b.bus = "Score"
	add_child(music_b)
	amb = AudioStreamPlayer.new()
	amb.bus = "Amb"
	add_child(amb)
	apply_volumes()

func apply_volumes() -> void:
	for bus in ["Master", "Music", "SFX", "Amb"]:
		var v: float = Loc.get_setting("audio", bus, 0.8 if bus != "Music" else 0.6)
		var idx := AudioServer.get_bus_index(bus)
		if idx >= 0:
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))

func play(name: String, db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _stream(name)
	if s == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = s
			p.volume_db = db
			p.pitch_scale = pitch
			p.play()
			return

func _stream(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var path := SFX_DIR % name
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
	else:
		s = _synth(name)
	_cache[name] = s
	return s

## Música con fundido cruzado.
func music(name: String) -> void:
	if name == _music_name:
		return
	_music_name = name
	var path := MUSIC_DIR % name
	if not ResourceLoader.exists(path):
		return
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		s.loop = true
	var from := music_a if _active_a else music_b
	var to := music_b if _active_a else music_a
	_active_a = not _active_a
	to.stream = s
	to.volume_db = -40.0
	to.play()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(to, "volume_db", 0.0, 3.0)
	tw.tween_property(from, "volume_db", -40.0, 3.0)
	tw.chain().tween_callback(from.stop)

## Para del todo la música de fondo: la próxima empezará de cero.
func still() -> void:
	_music_name = ""
	music_a.stop()
	music_b.stop()

## Calla la música de fondo (o la devuelve) sin pararla.
func hush(on: bool, secs: float = 1.2) -> void:
	var i := AudioServer.get_bus_index("Score")
	if _hush != null:
		_hush.kill()
	_hush = create_tween()
	var from := db_to_linear(AudioServer.get_bus_volume_db(i))
	_hush.tween_method(func(v): AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001))), from, 0.0 if on else 1.0, secs)

func ambience(name: String) -> void:
	if name == _amb_name:
		return
	_amb_name = name
	var path := AMB_DIR % name
	if not ResourceLoader.exists(path):
		amb.stop()
		return
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		s.loop = true
	amb.stream = s
	amb.volume_db = -6.0
	amb.play()

# ------------------------------------------------------------------ síntesis de reserva
func _synth(name: String) -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.15
	var f0 := 440.0
	var f1 := 440.0
	var noise := 0.0
	var vol := 0.5
	match name:
		"step": dur = 0.06; noise = 1.0; vol = 0.25
		"pop": dur = 0.12; f0 = 500.0; f1 = 900.0
		"harvest_wood": dur = 0.12; noise = 0.7; f0 = 180.0; f1 = 120.0
		"harvest_stone": dur = 0.1; noise = 0.9; f0 = 300.0; f1 = 200.0
		"harvest_soft": dur = 0.1; noise = 0.5; f0 = 600.0; f1 = 500.0
		"click": dur = 0.04; f0 = 1200.0; f1 = 1100.0; vol = 0.3
		"deny": dur = 0.2; f0 = 220.0; f1 = 160.0
		"pulse": dur = 0.5; f0 = 200.0; f1 = 900.0; noise = 0.2
		"scan": dur = 0.6; f0 = 900.0; f1 = 1500.0
		"build": dur = 0.4; f0 = 220.0; f1 = 440.0; noise = 0.3
		"done": dur = 0.25; f0 = 660.0; f1 = 990.0
		"part_found", "unlock", "quest_done": dur = 0.7; f0 = 520.0; f1 = 1040.0
		"zap", "chispa": dur = 0.25; f0 = 1800.0; f1 = 300.0; noise = 0.5
		"typewriter": dur = 0.025; f0 = 1500.0; f1 = 1500.0; vol = 0.15
		"ui_open": dur = 0.12; f0 = 600.0; f1 = 900.0; vol = 0.3
		"ui_close": dur = 0.12; f0 = 900.0; f1 = 600.0; vol = 0.3
		"ship_launch", "jump": dur = 2.5; f0 = 80.0; f1 = 600.0; noise = 0.6
		_:
			if name.begins_with("robot_voice"):
				dur = 0.4; f0 = 400.0 + name.hash() % 400; f1 = f0 * 1.5
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		var f := lerpf(f0, f1, t)
		if name.begins_with("robot_voice"):
			f *= 1.0 + 0.3 * sin(t * 40.0)
		phase += TAU * f / rate
		var env := minf(t * 30.0, 1.0) * pow(1.0 - t, 2.0)
		var s := sin(phase) * (1.0 - noise) + (randf() * 2.0 - 1.0) * noise
		var v := int(clampf(s * env * vol, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
