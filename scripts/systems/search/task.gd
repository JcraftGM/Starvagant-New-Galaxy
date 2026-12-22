extends Node3D
## Reto que guarda una pieza del Errante. Cada pieza tiene el suyo en esta carpeta y rellena
## lo que necesita; search.gd le pasa las preguntas del mundo, de RIKO y de la guía. Lo que hay
## que recordar va en `data` (se guarda con la partida); lo que se ve se monta al acercarse
## (`build`) y se quita al alejarse.

const Ground := preload("res://scripts/systems/search/ground.gd")
const FX := preload("res://scripts/entities/fx.gd")
const WAKE := 105.0
const SLEEP := 135.0

var sys: GameSystem
var world: Node
var f: Dictionary              # la pieza (world.features)
var part := ""
var cfg: Dictionary
var data: Dictionary
var stage: Node3D              # lo que se ve; null si está lejos
var me := Vector2.ZERO
var near := INF                # metros de RIKO a la pieza
var solids: Array = []         # lo que choca, como Vector3(x, z, radio); avisar con sys.solids_changed()
var _hush := 0.0
var _thing := {}

func create(p_sys: GameSystem, p_f: Dictionary) -> void:
	sys = p_sys
	world = sys.world
	f = p_f
	part = f.part
	name = part.to_pascal_case()
	cfg = sys.cfg[{"landing_gear": "gear", "heat_shield": "shield", "jump_engine": "engine"}.get(part, part)]
	data = sys.here.get_or_add("task", {}).get_or_add(part, {})

# ------------------------------------------------------------------ lo que rellena cada reto
## Sitios que hay que despejar. Usar `site()` para que se recuerden con la partida.
func sites(_taken: Array) -> Array:
	return []

func setup() -> void:
	pass

## Montar lo que se ve, colgado de `stage`.
func build() -> void:
	pass

## Cada fotograma, con RIKO cerca.
func tick(_delta: float) -> void:
	pass

## Lo que se ofrece con la tecla E mientras el reto no está resuelto.
func offer(_facing: Vector3) -> Dictionary:
	return {}

## Por qué no se puede recuperar todavía la pieza.
func locked() -> String:
	return tr("search_lock_" + part)

func guide(_guide: RefCounted) -> Dictionary:
	return {}

func bot(_step: Dictionary, _bot: Node) -> bool:
	return false

func mult(_what: String, _who: Variant) -> float:
	return 1.0

func lights(_p: Vector2) -> bool:
	return false

func on_pulse(_from: Vector2) -> void:
	pass

func on_phase(_phase: String) -> void:
	pass

func grid_sources() -> Array:
	return []

func own_grid(_b: Node) -> bool:
	return false

func building_status(_b: Node) -> String:
	return ""

func draw_map(_map: Control) -> void:
	pass

func draw_radar(_hud: Node, _at: Callable) -> void:
	pass

func distance(p: Vector2) -> float:
	return f.pos.distance_to(p)

## Dónde está ahora mismo la pieza (el Motor de salto se mueve).
func aim() -> Vector2:
	return f.pos

func glow() -> float:
	return 1.0

# ------------------------------------------------------------------ común
func done() -> bool:
	return data.get("done", false)

func awake() -> bool:
	return stage != null

func run(delta: float, p: Vector2) -> void:
	me = p
	near = distance(p)
	_hush -= delta
	if stage == null:
		if near < WAKE and world.interior == null and not thing().is_empty():
			stage = Node3D.new()
			add_child(stage)
			build()
			sys.solids_changed()
	elif near > SLEEP:
		_strike()
	if stage != null and world.interior == null:
		tick(delta)

func _strike() -> void:
	stage.queue_free()
	stage = null
	solids = []
	sys.solids_changed()

## La pieza ya se ha recogido: lo del reto se desmonta.
func finish() -> void:
	solids = []
	sys.solids_changed()
	queue_free()

## La primera vez que se ve la pieza: SOLA explica qué pasa aquí.
func on_seen() -> void:
	if not done() and not data.get("met", false):
		data["met"] = true
		say("say_task_" + part)

func say(key: String) -> void:
	Events.say.emit(Data.game.ai_name, tr(key))

## Aviso que no se repite más que cada `gap` segundos.
func warn(key: String, gap: float = 5.0) -> void:
	if _hush <= 0.0:
		_hush = gap
		Events.toast.emit(tr(key), Color(1, 0.8, 0.5))

## Resuelto: la pieza se puede recuperar.
func open() -> void:
	if done():
		return
	data["done"] = true
	Game.note("search", {"part": part})
	Events.tutorial_event.emit("search:task:" + part)
	Sfx.play("unlock", -3.0)
	say("say_done_" + part)
	if stage != null:
		stage.add_child(FX.ring(at(f.pos, 0.8), UiTheme.GOLD, 10.0))
	Events.quest_updated.emit()

func interaction(p: Vector2, facing: Vector3) -> Dictionary:
	if done():
		return {}
	me = p
	var a := offer(facing)
	var lock := piece_lock()
	if a.is_empty() or (not lock.is_empty() and lock.dist < a.dist):
		return lock
	return a

## Tapa la pieza con el motivo por el que aún no se puede recuperar.
func piece_lock() -> Dictionary:
	var d: float = f.pos.distance_to(me) - Kinds.collide_radius("part")
	if d > 3.0:
		return {}
	return {"dist": d - 0.05, "text": "%s %s" % [tr("act_recover"), tr(f.id)], "extra": "(%s)" % tr("search_locked"), "no": locked(), "pos": at(f.pos), "act": func(): pass}

func at(p: Vector2, up: float = 0.0) -> Vector3:
	return Vector3(p.x, world.height_at(p.x, p.y) + up, p.y)

func cam_dir() -> Vector2:
	var v: Vector3 = world.camera_rig.forward_flat()
	return Vector2(v.x, v.z)

## La pieza dentro de su trozo del mundo: {chunk, index, thing}, o {} si no está cargado.
func thing() -> Dictionary:
	var c: Chunk = world.chunks.get(world.chunk_of(Vector3(f.pos.x, 0, f.pos.y)))
	if c == null:
		return {}
	if _thing.is_empty() or not is_same(_thing.chunk, c):
		_thing = {}
		for i in c.things.size():
			if c.things[i].get("fid", "") == f.id:
				_thing = {"chunk": c, "index": i, "thing": c.things[i]}
	return _thing

## Vuelve a dibujar la pieza después de moverla o girarla (thing().thing.p y .r).
func redraw() -> void:
	var o := thing()
	if not o.is_empty() and o.thing.alive:
		o.thing.mm.set_instance_transform(o.thing.mi, o.chunk._xf(o.thing))

## Un sitio recordado con la partida, como GameSystem.place, pero elegido aquí: `choose` devuelve
## el punto la primera vez.
func site(key: String, r: float, bare: float, flat: bool, choose: Callable) -> Dictionary:
	var known: Dictionary = sys.here.get_or_add("sites", {})
	if not known.has(key):
		var p: Vector2 = choose.call()
		known[key] = [p.x, p.y]
	return {"id": key, "pos": Vector2(known[key][0], known[key][1]), "r": r, "flat": flat, "bare": bare}

func site_pos(key: String) -> Vector2:
	var p: Array = sys.here.sites[key]
	return Vector2(p[0], p[1])

func dry(p: Vector2, margin: float = 0.4) -> bool:
	return world.gen.height(p.x, p.y) > world.gen.water + margin

## Para no poner un sitio encima de algo que ya había construido el jugador.
func houses(p: Vector2, r: float) -> bool:
	return Game.planet_state().buildings.any(func(b): return Vector2(b.x, b.z).distance_to(p) < r + 6.0)

func a_part(g: RefCounted) -> String:
	return g._a(f.id)
