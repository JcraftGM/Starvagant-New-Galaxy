class_name SongPlayer
extends Node
## Motor de audio de «La canción de las ocho voces». Toca las 28 frases con las voces de RIKO
## y los ocho robots, todas a la vez y a tiempo: cada voz es un archivo con 28 casillas de
## `slot` segundos (tools/audio/song.py) y aquí se salta a la casilla que toca.
##
## Todas las frases duran una vuelta (dos compases). Al empezar cada vuelta se lanzan juntas
## las voces que tocan; como cada casilla tiene `preroll` segundos de margen, un fotograma que
## llega tarde no se come la primera nota: se entra un poco más adelante en el archivo.

signal cycle(n: int)           # empieza a oírse la vuelta n
signal finished                # terminó un plan (play)

const DIR := "res://assets/audio/song/%s.ogg"
const BUS := "Song"
const FADE := 0.07
const LEAD := 0.35             # aire antes de la primera nota
const EXTRA_DB := 2.4          # cuánto baja cada voz cuando suenan ocho en vez de cuatro
const PER_FRAME := 2           # voces que entran por fotograma: colocar cada una cuesta 1 o 2 ms

static var _streams := {}

var cfg: Dictionary
var spin: float                # segundos de una vuelta
var playing := false
var _index := {}               # id de frase -> casilla
var _plan: Array = []          # vueltas de un plan: [{bed, parts: [[voz, frase]]}]
var _live: Array = []          # lo que suena en bucle mientras se compone
var _looping := false
var _t0 := 0                   # microsegundos de la primera nota de la vuelta 0
var _next := 0                 # vuelta que falta por lanzar
var _heard := -1               # última vuelta anunciada con `cycle`
var _voices := {}              # voz -> [AudioStreamPlayer, AudioStreamPlayer, cuál toca ahora]
var _on := {}                  # AudioStreamPlayer -> {key, until, fade}
var _queue := []               # voces que aún no han entrado en su vuelta
var _paused_at := 0
## De dónde sale la hora. Es la del reloj de verdad, que es el del altavoz; las pruebas aceleradas
## ponen la suya.
static var clock := Callable()

func _init() -> void:
	cfg = Data.system("song")
	spin = float(cfg.beats) * 60.0 / float(cfg.bpm)
	for i in cfg.phrases.size():
		_index[cfg.phrases[i].id] = i
	_make_bus()

static func _make_bus() -> void:
	if AudioServer.get_bus_index(BUS) != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Music")
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(i, lim)

# ------------------------------------------------------------------ lo que se puede pedir
## Toca un plan de principio a fin: [{bed: 0..5 (o -1), parts: [["riko", "fronda_1"], …]}].
func play(plan: Array) -> void:
	stop(0.2)
	_plan = plan
	_looping = false
	_begin()

## Bucle para componer: suena `parts` y se puede cambiar en marcha (ver `change`).
func loop(parts: Array) -> void:
	if playing and _looping:
		change(parts)
		return
	stop(0.2)
	_live = parts.duplicate(true)
	_looping = true
	_begin()

## Cambia el bucle sin esperar: lo que se quita se apaga y lo nuevo entra ya, en su sitio.
func change(parts: Array) -> void:
	_enter_all()
	var keep := {}
	for p in parts:
		keep[_key(p)] = true
	for pl: AudioStreamPlayer in _on.keys():
		if _on[pl].key != "bed" and not keep.has(_on[pl].key) and not _on[pl].has("solo"):
			_fade(pl)
	var now := {}
	for pl in _on:
		if _on[pl].get("turn", -1) == _next - 1:
			now[_on[pl].key] = true
	var add := parts.filter(func(p): return not now.has(_key(p)))
	_live = parts.duplicate(true)
	if playing and _next > 0 and not add.is_empty():
		_launch(add, -2, _next - 1, true)

## Una frase suelta con una voz (al oír un eco, al elegir una frase con el bucle parado).
func solo(voice: String, phrase: String, db: float = 0.0) -> void:
	for pl: AudioStreamPlayer in _on.keys():
		if _on[pl].has("solo"):
			_fade(pl)
	var pl := _start(voice, float(_index.get(phrase, 0)) * float(cfg.slot) + float(cfg.preroll) * 0.5, db, false)
	if pl != null:
		_on[pl] = {"key": voice + ":" + phrase, "until": _now() + int((float(cfg.slot) - 0.25) * 1e6), "solo": true, "turn": -1}

func stop(fade: float = 0.5) -> void:
	playing = false
	_looping = false
	_plan = []
	_live = []
	_queue = []
	_heard = -1
	_next = 0
	for pl: AudioStreamPlayer in _on.keys():
		_fade(pl, fade)

## Segundos desde la primera nota (negativo si aún no ha empezado), tal como se oyen.
func elapsed() -> float:
	if not playing:
		return -1.0
	var t := _paused_at if _paused_at > 0 else _now()
	return (t - _t0) / 1e6 - AudioServer.get_output_latency()

## Pulso dentro de la vuelta que se oye ahora (0..8).
func beat() -> float:
	return fposmod(elapsed(), spin) / spin * float(cfg.beats)

func length() -> float:
	return _plan.size() * spin

## Lo que hay que tocar de una mezcla (ver song.gd): [[voz, frase], …]. Sin robots, silba RIKO.
static func parts_of(mix: Array) -> Array:
	var out := []
	for s in mix:
		if s.get("p", "") == "":
			continue
		for v in (s.v if not s.v.is_empty() else ["riko"]):
			out.append([v, s.p])
	return out

# ------------------------------------------------------------------ por dentro
func _now() -> int:
	return clock.call() if clock.is_valid() else Time.get_ticks_usec()

func _begin() -> void:
	var names := {"bed": true}
	for c in (_plan if not _looping else [{"parts": _live}]):
		for p in c.parts:
			names[p[0]] = true
	for v in names:
		_stream(v)                      # se carga ahora, no a mitad de la canción
	_t0 = _now() + int(LEAD * 1e6)
	_next = 0
	_heard = -1
	playing = true

func _key(p: Array) -> String:
	return p[0] + ":" + p[1]

static func _stream(voice: String) -> AudioStream:
	if not _streams.has(voice):
		var path := DIR % voice
		_streams[voice] = load(path) if ResourceLoader.exists(path) else null
	return _streams[voice]

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_paused_at = _now()
	elif what == NOTIFICATION_UNPAUSED and _paused_at > 0:
		var lost := _now() - _paused_at
		_paused_at = 0
		_t0 += lost
		for pl in _on:
			_on[pl].until += lost
		for e in _queue:
			e.at += lost

func _process(_delta: float) -> void:
	var now := _now()
	for pl: AudioStreamPlayer in _on.keys():
		if now >= _on[pl].until:
			pl.stop()
			_on.erase(pl)
	if not playing:
		return
	var at := _t0 + int(_next * spin * 1e6)
	if now >= at - int(float(cfg.preroll) * 1e6) and (_looping or _next < _plan.size()):
		var c: Dictionary = {"bed": _next % 4, "parts": _live} if _looping else _plan[_next]
		_next += 1
		_launch(c.parts, int(c.get("bed", -1)), _next - 1, false)
	# De dos en dos mientras dura el margen; si el fotograma llega tarde, todas las que falten.
	if not _queue.is_empty():
		for i in (PER_FRAME if now < int(_queue[0].at) - 30000 else _queue.size()):
			_enter()
	var e := elapsed()
	var n := int(floor(e / spin)) if e >= 0.0 else -1
	if n > _heard and (_looping or n < _plan.size()):
		_heard = n
		cycle.emit(n)
	if not _looping and e >= length():
		playing = false
		finished.emit()

## Pone en cola las voces de una vuelta. Las que se añaden a mitad (`late`) entran ya.
func _launch(parts: Array, bed: int, turn: int, late: bool) -> void:
	var at := _t0 + int(turn * spin * 1e6)
	var pre: float = cfg.preroll
	var db := -EXTRA_DB * clampf((parts.size() - 4) / 4.0, 0.0, 1.0)
	var list: Array = parts.map(func(p): return [p[0], int(_index.get(p[1], 0)), _key(p), db])
	if bed >= 0:
		list.append(["bed", bed, "bed", 0.0])
	for e in list:
		_queue.append({"voice": e[0], "slot": e[1], "key": e[2], "db": e[3], "at": at, "turn": turn, "late": late})
	if late:
		_enter_all()

func _enter_all() -> void:
	while not _queue.is_empty():
		_enter()

## Entra la primera voz de la cola, en el punto exacto de su casilla. El candado, que dura lo que
## una sola voz, impide que el hilo de audio pase de bloque entre que se mira la hora y se lanza.
func _enter() -> void:
	if _queue.is_empty():
		return
	var e: Dictionary = _queue.pop_front()
	var pre: float = cfg.preroll
	AudioServer.lock()
	var off: float = (_now() - int(e.at)) / 1e6 + AudioServer.get_time_to_next_mix() + pre
	if off < float(cfg.slot) - 0.5:
		var pl := _start(e.voice, float(cfg.slot) * e.slot + maxf(off, 0.0), e.db, e.late)
		if pl != null:
			_on[pl] = {"key": e.key, "until": e.at + int((float(cfg.slot) - pre - 0.06) * 1e6), "turn": e.turn}
	AudioServer.unlock()

func _start(voice: String, from: float, db: float, soft: bool) -> AudioStreamPlayer:
	var s := _stream(voice)
	if s == null:
		return null
	if not _voices.has(voice):
		_voices[voice] = []
	var pl: AudioStreamPlayer = null
	for q in _voices[voice]:
		if not _on.has(q):
			pl = q
			break
	if pl == null:
		pl = AudioStreamPlayer.new()
		pl.bus = BUS
		add_child(pl)
		_voices[voice].append(pl)
	pl.stream = s
	pl.volume_db = -30.0 if soft else db
	pl.play(from)
	if soft:
		create_tween().tween_property(pl, "volume_db", db, FADE)
	return pl

func _fade(pl: AudioStreamPlayer, secs: float = FADE) -> void:
	if not _on.has(pl) or _on[pl].has("fade"):
		return
	_on[pl].fade = true
	_on[pl].until = _now() + int(secs * 1e6) + 20000
	create_tween().tween_property(pl, "volume_db", -60.0, secs)
