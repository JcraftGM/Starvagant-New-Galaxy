extends RefCounted
## Prácticas guiadas: la primera vez que se puede usar una mecánica, la guía vuelve sola y lleva
## de la mano hasta hacerlo una vez. La lección cuenta la idea; la práctica enseña a hacerlo.
##
## Viven en data/practices.json. Los pasos los da la mecánica con guide_practice(), que es quien
## sabe dónde se hace y qué botón se pulsa. Campos:
##   sys      mecánica que da los pasos; sin él, son los de la misión principal
##   lesson   lección que la presenta: le da nombre y su tarjeta sale a la vez
##   more     otras lecciones del mismo tema, que pueden salir mientras dura
##   when     condiciones para empezar (todas; las de lessons.gd)
##   hold     condiciones para seguir, si no son las mismas: cuando fallan, su momento ha pasado
##   done     con cualquiera de estas señales («did:…») queda aprendida
##   auto     false = no empieza sola, solo al pedirla con «Guíame»
##   later    mientras se cumpla alguna es mal momento: no empieza sola (con «Guíame», sí)
##   early    true = su lección no la espera: también vale cuando aún no se puede practicar
##   now      dura poco: se cuela aunque se esté guiando otra cosa
##   act1     puede salir durante los primeros pasos
##
## Nunca hay dos a la vez ni una detrás de otra. Con G se aparta y no vuelve sola; si pasa su
## momento, tiene otra oportunidad. Estado en Game.guide_state.practice: on (la que se está
## guiando), back (la que se interrumpió), st {id: done | off}, n {id: veces que salió sola},
## at {id: cuándo se dejó a medias}.

const Lessons := preload("res://scripts/tutorial/lessons.gd")
const FIRST := 6.0             # segundos de respiro antes de la primera
const GAP := 90.0              # juego libre entre dos que empiezan solas
const TRIES := 3               # veces que sale sola si su momento pasa sin hacerla
const PATIENCE := 240.0        # segundos sin avanzar hasta que se aparta sola…
const REST := 600.0            # …y hasta que vuelve a intentarlo
const CHEER := 3.5             # segundos que dura la celebración

static var _list: Array = []

var hud: Node
var won := ""                  # lección de la práctica recién aprendida, mientras se celebra
var _won_t := 0.0
var _gap := FIRST
var _sig := ""
var _dt := 0.0
var _still := 0.0              # segundos en el mismo paso
var _lost := 0.0               # segundos sin saber qué paso dar

static func all() -> Array:
	if _list.is_empty():
		_list = JSON.parse_string(FileAccess.get_file_as_string("res://data/practices.json")).practices
	return _list

static func get_def(id: String) -> Dictionary:
	for p in all():
		if p.id == id:
			return p
	return {}

func _book() -> Dictionary:
	return Game.guide_state.get_or_add("practice", {"on": "", "back": "", "asked": false, "st": {}, "n": {}, "at": {}})

## La que se está guiando ahora, o "".
static func on() -> String:
	return Game.guide_state.get("practice", {}).get("on", "")

func state(id: String) -> String:
	return _book().st.get(id, "")

# ------------------------------------------------------------------ lecciones que van con ellas
## ¿Es de lo que se está practicando? Entonces su tarjeta sale la primera.
func covers(lesson: String) -> bool:
	var p := get_def(on())
	return not p.is_empty() and (p.lesson == lesson or lesson in p.get("more", []))

## Lección que espera a su práctica: las dos empiezan a la vez.
func leads(lesson: String) -> bool:
	return hud.tutorial.mode() == "full" and all().any(func(p):
		return p.lesson == lesson and p.get("auto", true) and not p.get("early", false) and p.id != on() and state(p.id) == "" and int(_book().n.get(p.id, 0)) < TRIES)

# ------------------------------------------------------------------ empezar y acabar
## ¿Se puede practicar ahora mismo? (botón «Guíame»)
func can(id: String) -> bool:
	var p := get_def(id)
	return not p.is_empty() and on() != id and _all(p.when) and not _step_of(p).is_empty()

## Empieza una práctica. `asked`: la ha pedido el jugador con «Guíame».
func begin(id: String, asked: bool = false) -> void:
	var b := _book()
	var p := get_def(id)
	b.back = on() if not asked and on() != id else ""
	b.on = id
	b.asked = asked
	if asked:
		b.st.erase(id)
		for c in p.done:      # repetirla cuenta desde ahora
			Game.guide_state.did.erase(c.trim_prefix("did:"))
	else:
		b.n[id] = int(b.n.get(id, 0)) + 1
	_sig = ""
	_still = 0.0
	_lost = 0.0
	if not covers(hud.tutorial.lessons.current.get("id", p.lesson)):
		hud.tutorial.lessons.make_room()
	Sfx.play("ui_open", -6.0)

func _end(id: String) -> void:
	var b := _book()
	b.on = b.back if b.back != id else ""
	b.back = ""
	_gap = GAP
	_still = 0.0
	_lost = 0.0

## Lo ha hecho: se celebra y la guía vuelve a lo que estaba.
func _learn(p: Dictionary) -> void:
	_book().st[p.id] = "done"
	won = p.lesson
	_won_t = CHEER
	if hud.tutorial.lessons.current.get("id", "") != p.lesson:      # si está su tarjeta, ya suena ella
		Sfx.play("done", -6.0)
	_end(p.id)

## Tecla G: ahora no. No vuelve sola, pero queda en la ayuda.
func put_off() -> void:
	_book().st[on()] = "off"
	hud.toast(tr("pr_off"), UiTheme.PINK)
	_end(on())

## Se acabó su momento, o el jugador anda en otra cosa: ya volverá.
func _pause(p: Dictionary) -> void:
	_book().at[p.id] = float(Game.guide_state.t)
	_end(p.id)

func restart() -> void:
	Game.guide_state.erase("practice")
	won = ""
	_gap = FIRST

# ------------------------------------------------------------------ bucle
func tick(delta: float) -> void:
	_dt = delta
	_won_t -= delta
	if _won_t <= 0.0:
		won = ""
	_gap = maxf(FIRST if hud.tutorial.summary_open() else 0.0, _gap - delta)      # al cerrar el resumen, un respiro
	var p := get_def(on())
	if not p.is_empty():
		if _any(p.done):
			_learn(p)
		elif not _all(p.get("hold", p.when)) or _lost > 4.0 or _still > PATIENCE or not (_book().asked or (hud.tutorial.mode() == "full" and not _any(p.get("later", [])))):
			_pause(p)
	elif on() != "":      # una práctica que ya no existe en esta versión
		_end(on())
	for q in all():
		if state(q.id) == "" and q.id != on() and _any(q.done):
			_book().st[q.id] = "done"      # lo ha aprendido por su cuenta
	_next()

func _next() -> void:
	var t: Node = hud.tutorial
	if t.mode() != "full" or won != "" or hud.window != null or hud.build_ctrl.active or hud.talking() or t.summary_open():
		return
	var now: bool = get_def(on()).get("now", false)
	for p in all():
		var quick: bool = p.get("now", false)
		if state(p.id) != "" or not p.get("auto", true) or (t.act1_on() and not p.get("act1", false)):
			continue
		# Lo que dura poco interrumpe a lo demás; el resto espera a que no se esté guiando ni leyendo otra cosa.
		if now or (not quick and (on() != "" or _gap > 0.0 or t.busy() or t.lessons.current.get("id", p.lesson) != p.lesson)):
			continue
		if int(_book().n.get(p.id, 0)) >= TRIES or float(Game.guide_state.t) - float(_book().at.get(p.id, -REST)) < (20.0 if quick else REST):
			continue
		if p.id != on() and _all(p.when) and not _any(p.get("later", [])) and not _step_of(p).is_empty():
			begin(p.id)
			return

## Paso que toca de la práctica en marcha.
func step() -> Dictionary:
	var s := _step_of(get_def(on()))
	var sig: String = s.get("sig", "")
	_lost = _lost + _dt if s.is_empty() else 0.0
	_still = _still + _dt if sig == _sig and not s.get("wait", false) else 0.0
	_sig = sig
	return s

func _step_of(p: Dictionary) -> Dictionary:
	var guide: RefCounted = hud.tutorial.guide
	if not p.has("sys"):
		return guide.next_step(Quests.current_main())
	var sys: GameSystem = Game.world.systems.get_system(p.sys)
	return guide.practice_step(sys, p.id) if sys != null else {}

func _all(list: Array) -> bool:
	return list.all(hud.tutorial.lessons.check)

func _any(list: Array) -> bool:
	return list.any(hud.tutorial.lessons.check)
