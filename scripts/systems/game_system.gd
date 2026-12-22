class_name GameSystem
extends Node3D
## Base de cada mecánica (la noche, la luz capturada, las rutas…). Una mecánica es un archivo
## scripts/systems/<id>.gd que hereda de esta clase y rellena solo lo que necesita: el mundo,
## la colonia, RIKO y la interfaz le preguntan aquí, así que no hace falta tocarlos.
## El contrato completo, con ejemplos: docs/MECANICAS.md.

var id := ""
var world: Node
var cfg: Dictionary            # números de data/systems/<id>.json
var state: Dictionary          # se guarda con la partida
var here: Dictionary           # se guarda con la partida, uno por planeta

# ------------------------------------------------------------------ vida
## Multiplicadores y sumas que esta mecánica cambia (los nombres, en docs/MECANICAS.md).
func provides() -> Array:
	return []

## El mundo ya está montado: colonia, RIKO, cámara e interfaz existen.
func setup() -> void:
	pass

## Cada fotograma, con el mundo en marcha (no se llama en pausa).
func tick(_delta: float) -> void:
	pass

## Justo antes de guardar la partida: pasar a `state` o `here` lo que falte.
func save() -> void:
	pass

# ------------------------------------------------------------------ reglas que cambia
## Multiplicador de `what`. `who` es de quién se pregunta (un edificio, un robot, una cosecha…).
func mult(_what: String, _who: Variant) -> float:
	return 1.0

func add(_what: String, _who: Variant) -> float:
	return 0.0

## ¿Tiene parado este edificio (una chispa pegada, hielo…)? No gasta ni trabaja hasta que se vaya.
func stops(_b: Node) -> bool:
	return false

## ¿Hay aquí una luz que mantiene lejos a las chispas, además de las farolas?
func lights(_pos: Vector3) -> bool:
	return false

## Acontecimientos que puede traer una Convergencia (sky.gd elige uno al día):
## [{id, weight, begin: Callable, end: Callable}]
func convergence_events() -> Array:
	return []

## Un robot con `duty` (acompañar, pilotar…) no trabaja en la colonia: lo mueve quien se lo
## encargó. Devuelve true si es cosa de esta mecánica.
func companion_tick(_robot: Node, _delta: float) -> bool:
	return false

## RIKO ha lanzado un pulso desde aquí.
func on_pulse(_from: Vector3) -> void:
	pass

## Otras redes a las que se puede enganchar un poste, además de la de la baliza:
## [{pos, range}]. Al colocar un poste se ven con el mismo círculo azul.
func grid_sources() -> Array:
	return []

## Este poste ya está enganchado a una de esas redes: no se le pide llegar a la de la baliza.
func own_grid(_b: Node) -> bool:
	return false

# ------------------------------------------------------------------ sitios del mundo
## Sitios propios de este planeta, antes de generar el terreno: [{id, pos: Vector2, r, flat}].
## Alrededor de cada uno se despeja la vegetación en un radio `r` y, con `flat`, se allana.
## `taken` son los sitios ya ocupados. Lo normal es devolver lo que da place().
func sites(_taken: Array) -> Array:
	return []

## Elige un sitio libre para `sites()` y lo recuerda con la partida, para que no se mueva aunque
## el jugador construya después. rule: min y max (metros a la baliza), biome, sep (metros a otros
## sitios), flat, bare (radio de suelo desnudo).
func place(key: String, r: float, rule: Dictionary, taken: Array) -> Dictionary:
	var known: Dictionary = here.get_or_add("sites", {})
	if not known.has(key):
		var g := rng(hash(key))
		var sep: float = rule.get("sep", 45.0)
		var houses: Array = Game.planet_state().buildings.map(func(b): return Vector2(b.x, b.z))
		var best := Vector2.ZERO
		var worst := 9
		for attempt in 16:
			var p: Vector2 = world.gen.find_spot(g, rule.get("min", 80.0), rule.get("max", 200.0), rule.get("biome", ""), false, 80)
			var bad := 0 if world.gen.on_foot(p) else 4      # a un islote sin paso no se llega
			if not houses.all(func(q): return p.distance_to(q) > r + 14.0):
				bad += 2
			if not taken.all(func(q): return p.distance_to(q) > sep):
				bad += 1
			if bad < worst:
				worst = bad
				best = p
			if bad == 0:
				break
		known[key] = [best.x, best.y]
	return {"id": key, "pos": Vector2(known[key][0], known[key][1]), "r": r, "flat": rule.get("flat", true), "bare": rule.get("bare", r * 0.8)}

## Altura del suelo en un punto del mapa, como Vector3.
func ground(p: Vector2, up: float = 0.0) -> Vector3:
	return Vector3(p.x, world.height_at(p.x, p.y) + up, p.y)

## Azar propio y repetible de esta mecánica en este planeta.
func rng(extra: int = 0) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([world.gen.seed_value, id, extra])
	return r

# ------------------------------------------------------------------ tecla E
## Lo que se puede hacer aquí con la tecla E, o {}:
##   dist   metros hasta su borde          text   qué hace, ya traducido
##   act    Callable al completarse        hold   segundos que hay que esperar (0 = al momento)
##   pos    dónde está                     extra  aclaración dorada detrás del texto
##   no     por qué no se puede ahora (si está, E solo enseña este aviso)
##   during Callable(delta, 0..1) mientras se mantiene     anim   gesto de RIKO
func interaction(_pos: Vector3, _facing: Vector3) -> Dictionary:
	return {}

# ------------------------------------------------------------------ interfaz
## Dibujar encima del mapa: map.overlay y map._to_map(Vector2).
func draw_map(_map: Control) -> void:
	pass

## Entradas de la leyenda del mapa: [[Color, "clave_de_texto"]].
func map_legend() -> Array:
	return []

## Dibujar en el radar: at.call(Vector3) da el punto y hud.radar es el lienzo.
func draw_radar(_hud: Node, _at: Callable) -> void:
	pass

## Añadir una sección al panel de un edificio (la baliza, la Fábrica…): panel.body.
func station_section(_panel: Control, _b: Node) -> void:
	pass

## Texto corto encima de un edificio (como «⚡»), o "".
func building_status(_b: Node) -> String:
	return ""

## Consejo al colocar un edificio en un sitio que vale: {text, color}, o {}.
func place_hint(_building: String, _pos: Vector3) -> Dictionary:
	return {}

# ------------------------------------------------------------------ misiones, guía y pruebas
## Misiones que pone esta mecánica y se siguen como las demás (panel del objetivo, diario y
## guía): [{id, def, owner, name, color}]. `def` lleva obj, title y desc ya traducidos y
## "sys": el nombre de la mecánica. Cuando sus objetivos se cumplen se llama a quest_done().
func quests() -> Array:
	return []

func quest_done(_quest: Dictionary) -> void:
	pass

## Por qué no se puede viajar a otro planeta ahora: {text, secs: segundos que faltan}, o {}.
func travel_block() -> Dictionary:
	return {}

## Cuánto se lleva de un objetivo de un tipo que solo conoce esta mecánica; -1 si no es suyo.
func objective_value(_o: Dictionary) -> int:
	return -1

func objective_label(_o: Dictionary) -> String:
	return ""

## Siguiente paso de la guía para un objetivo de esta mecánica (ver scripts/tutorial/guide.gd).
func guide_objective(_o: Dictionary, _left: int, _guide: RefCounted) -> Dictionary:
	return {}

## Un edificio con red está parado por culpa de esta mecánica (una chispa pegada, hielo…): qué
## tiene que hacer el jugador para que vuelva a funcionar.
func guide_blocked(_b: Node, _guide: RefCounted) -> Dictionary:
	return {}

## Siguiente paso de una práctica guiada de esta mecánica (data/practices.json): la primera vez
## que se puede hacer algo, la guía lleva hasta hacerlo una vez. {} si ahora no se puede.
func guide_practice(_what: String, _guide: RefCounted) -> Dictionary:
	return {}

## Cómo se llega a algo escondido (pieza, eco, núcleo…), si no basta con seguir la señal.
func guide_spot(_f: Dictionary, _guide: RefCounted) -> Dictionary:
	return {}

## El jugador automático no sabe hacer este paso de la guía: enseñárselo. true si es suyo.
func bot_step(_step: Dictionary, _bot: Node) -> bool:
	return false

## Condición de una lección con forma «sys:<id>:<cond>».
func check(_cond: String) -> bool:
	return false
