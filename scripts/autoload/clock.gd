extends Node
## Reloj del sistema URIANAS. Un día tiene 4 fases: día azul (ALFA), mezcla (ALFA+OMEGA),
## día rosa (OMEGA) y noche. Las horas y la duración vienen de data/game.json; cada
## planeta multiplica la duración real (day_mult).

var hour: float = 1.0          # 0..day_hours
var day: int = 1
var day_hours: float = 23.0
var hour_seconds: float = 40.0
var day_mult: float = 1.0
var paused: bool = false
var speed: float = 1.0          # para depurar o dormir
var phases: Array = []
var phase: String = "blue"
var _last_hour: int = -1

func _ready() -> void:
	var g: Dictionary = Data.game
	day_hours = g.get("day_hours", 23.0)
	hour_seconds = g.get("hour_seconds", 40.0)
	phases = g.get("phases", [])
	hour = g.get("start_hour", 1.0)
	phase = phase_at(hour)

func _process(delta: float) -> void:
	if paused or get_tree().paused:
		return
	hour += delta * speed / (hour_seconds * day_mult)
	if hour >= day_hours:
		hour -= day_hours
		day += 1
		Events.day_changed.emit(day)
	var h := int(hour)
	if h != _last_hour:
		_last_hour = h
		Events.hour_changed.emit(h)
	var p := phase_at(hour)
	if p != phase:
		phase = p
		Events.phase_changed.emit(p)

func phase_at(h: float) -> String:
	for p in phases:
		if h >= p.start and h < p.end:
			return p.id
	return "night"

func is_night() -> bool:
	return phase == "night"

## Altura de cada estrella sobre el horizonte (0..1, negativo = bajo el horizonte).
## ALFA (azul) sale a las -0.6 y se pone a las 10.6: cubre día azul + mezcla.
## OMEGA (rosa) sale a las 6.4 y se pone a las 17.6: cubre mezcla + día rosa.
func alfa_elevation(h: float = hour) -> float:
	return _arc(h, -0.6, 10.6)

func omega_elevation(h: float = hour) -> float:
	return _arc(h, 6.4, 17.6)

func _arc(h: float, rise: float, set_h: float) -> float:
	var x := h
	if x > day_hours - 1.0 and rise < 0.0:
		x -= day_hours
	var t := (x - rise) / (set_h - rise)
	return sin(t * PI) if t >= 0.0 and t <= 1.0 else -0.2

## Progreso de la fase actual (0..1)
func phase_progress() -> float:
	for p in phases:
		if hour >= p.start and hour < p.end:
			return (hour - p.start) / (p.end - p.start)
	return 0.0

## Horas de juego que faltan para que empiece alguna de estas fases (0 si ya estamos en una).
func hours_until(list: Array) -> float:
	if phase in list:
		return 0.0
	var best := INF
	for p in phases:
		if p.id in list:
			best = minf(best, fposmod(p.start - hour, day_hours))
	return best

## Horas seguidas que quedan dentro de estas fases (0 si no estamos en ninguna).
func hours_left(list: Array) -> float:
	var h := hour
	var total := 0.0
	for n in phases.size():
		var inside := false
		for p in phases:
			if p.id in list and h >= p.start and h < p.end:
				total += p.end - h
				h = fposmod(p.end, day_hours)
				inside = true
				break
		if not inside:
			break
	return total

## Horas de juego a segundos reales.
func to_seconds(hours: float) -> float:
	return hours * hour_seconds * day_mult / maxf(speed, 0.001)

## Multiplicador de energía solar según la hora. `alfa` y `omega`: lo que aprovecha cada sol un
## panel con espejos (ver las mejoras del panel en data/buildings.json).
func solar_factor(alfa: float = 1.0, omega: float = 1.0, h: float = hour) -> float:
	var a := maxf(alfa_elevation(h), 0.0)
	var o := maxf(omega_elevation(h), 0.0)
	return clampf(a * 1.0 * alfa + o * 0.6 * omega, 0.0, 1.2)

func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	return "%02d:%02d" % [h, m]
