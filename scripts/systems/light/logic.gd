extends RefCounted
## Las reglas de una sala de luz, sin nada que se vea: qué alumbra cada lámpara, qué casillas se
## pisan, hasta dónde llega la luz de RIKO y cuál es la solución más corta desde cualquier punto.
## Con esto juega la sala (room.gd), piensa SOLA sus pistas y la prueba demuestra que las doce
## salen y que en ninguna te puedes quedar encerrado. Cómo se dibuja un mapa: docs/mecanicas/light.md.
##
## Una sala entera, tal como está en un momento, cabe en un entero: tres bits por lámpara (qué
## luz tiene), cuatro para las raíces que han crecido, cuatro para los espejos girados y tres para
## el reloj. Las funciones no cambian nada: reciben un estado y devuelven otro.

const LIGHTS := ["", "blue", "pink", "mixed", "night"]
const BLUE := 1                # la luz i de LIGHTS es el bit i − 1
const PINK := 2
const MIXED := 4
const NIGHT := 8
const DIRS := {"^": Vector2i(0, -1), "v": Vector2i(0, 1), "<": Vector2i(-1, 0), ">": Vector2i(1, 0)}
const SIDES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
const ROOTS := 33
const TURNS := 37
const DIAL := 41
const REACH := 3.2             # casillas a las que llega la luz de RIKO

var def: Dictionary
var w := 0
var h := 0
var map := PackedStringArray()              # una letra por casilla
var lamps: Array[Dictionary] = []           # {id, at, has, wants, cage, beam, does: {grupo: efecto}}
var groups: Array[Dictionary] = []          # {id, kind, cells, by}: puentes, raíces, barreras, puertas y losas
var mirrors: Array[Dictionary] = []         # {id, at, face, fixed}
var prism := -1
var clock := {}                             # {cells: ["x", …], every, crank: lámpara o −1}
var entry := 0
var goal := 0
var reach := REACH
var _lamp_at := {}
var _mirror_at := {}
var _group_at := {}
var _spots := {}
var _areas := {}
var _settled := {}

func _init(p_def: Dictionary, p_reach: float = REACH) -> void:
	def = p_def
	reach = p_reach
	h = def.map.size()
	for row: String in def.map:
		w = maxi(w, row.length())
	map.resize(w * h)
	for i in map.size():
		var row: String = def.map[i / w]
		map[i] = row[i % w] if i % w < row.length() else " "
	_read_lamps()
	_read_groups()
	for m: String in def.get("mirrors", {}).keys() + def.get("fixed", {}).keys():
		var fixed: bool = def.get("fixed", {}).has(m)
		mirrors.append({"id": m, "at": map.find(m), "face": def.fixed[m] if fixed else def.mirrors[m], "fixed": fixed})
		_mirror_at[mirrors[-1].at] = mirrors.size() - 1
	if def.has("prism"):
		prism = map.find(def.prism)
	entry = map.find("@")
	goal = map.find("*")

func _read_lamps() -> void:
	for id: String in def.lamps:
		var q: Dictionary = def.lamps[id]
		var l := {"id": id, "at": map.find(id), "has": LIGHTS.find(q.get("has", "")), "wants": LIGHTS.find(q.get("wants", "")),
			"cage": q.get("cage", false), "beam": DIRS.get(q.get("beam", ""), Vector2i.ZERO), "does": {}}
		for k: String in q:
			if k.length() == 1:
				l.does[k] = q[k]
		_lamp_at[l.at] = lamps.size()
		lamps.append(l)

func _read_groups() -> void:
	clock = def.get("clock", {}).duplicate()
	if not clock.is_empty():
		clock["crank"] = lamp(clock.lamp) if clock.has("lamp") else -1
	for i in map.size():
		var c := map[i]
		if c == c.to_upper():      # las minúsculas son lo que se puede cambiar
			continue
		var g := group(c)
		if g < 0:
			g = groups.size()
			var by := []
			var kind := ""
			for k in lamps.size():
				if lamps[k].does.has(c):
					by.append(k)
					kind = lamps[k].does[c]
			if def.get("doors", {}).has(c):
				kind = "door"
				by = def.doors[c].map(lamp)
			elif c in clock.get("cells", []):
				kind = "clock"
			groups.append({"id": c, "kind": kind, "cells": [], "by": by})
		groups[g].cells.append(i)
		_group_at[i] = g

func lamp(id: String) -> int:
	return lamps.find_custom(func(l): return l.id == id)

func group(id: String) -> int:
	return groups.find_custom(func(g): return g.id == id)

func xy(i: int) -> Vector2i:
	return Vector2i(i % w, i / w)

## Casilla de unas coordenadas, o −1 si están fuera del mapa.
func cell(p: Vector2i) -> int:
	return p.y * w + p.x if p.x >= 0 and p.y >= 0 and p.x < w and p.y < h else -1

func group_at(i: int) -> int:
	return _group_at.get(i, -1)

# ------------------------------------------------------------------ el estado
func start() -> int:
	var s: int = int(clock.get("start", 0)) << DIAL
	for i in lamps.size():
		s |= int(lamps[i].has) << (3 * i)
	return settle(s)

func held(s: int, l: int) -> int:
	return (s >> (3 * l)) & 7

## Luz `c` en la lámpara (0 la vacía). Un reloj de manivela da un paso con cada luz que recibe.
func put(s: int, l: int, c: int) -> int:
	s = (s & ~(7 << (3 * l))) | (c << (3 * l))
	return settle(tick(s) if c > 0 and clock.get("crank", -1) == l else s)

func turn(s: int, m: int) -> int:
	return settle(s ^ (1 << (TURNS + m)))

## El reloj da un paso.
func tick(s: int) -> int:
	return (s & ~(7 << DIAL)) | ((dial(s) + 1) % clock.cells.size()) << DIAL

func dial(s: int) -> int:
	return (s >> DIAL) & 7

## Hacia dónde mira un espejo: «/» o «\».
func face(s: int, m: int) -> String:
	return mirrors[m].face if (s >> (TURNS + m)) & 1 == 0 else ("\\" if mirrors[m].face == "/" else "/")

## Las raíces crecen en cuanto les llega luz rosa y ya no se van.
func settle(s: int) -> int:
	if _settled.has(s):
		return _settled[s]
	var out := s
	var on := lit(s)
	for g in groups.size():
		if groups[g].kind == "root" and groups[g].by.any(func(l): return on[l] & PINK):
			out |= 1 << (ROOTS + _root(g))
	_settled[s] = out
	return out

func _root(g: int) -> int:
	var n := 0
	for k in g:
		if groups[k].kind == "root":
			n += 1
	return n

## Luces que recibe cada lámpara (bits): la suya y las que le llegan en haz. En `rays`, si se da,
## deja los tramos de cada haz: {from, to, color, hit}.
func lit(s: int, rays: Variant = null) -> PackedByteArray:
	var on := PackedByteArray()
	on.resize(lamps.size())
	var todo := []
	for i in lamps.size():
		var c := held(s, i)
		if c > 0:
			on[i] = 1 << (c - 1)
			if lamps[i].beam != Vector2i.ZERO:
				todo.append([lamps[i].at, lamps[i].beam, c])
	var seen := {}
	while not todo.is_empty():
		var r: Array = todo.pop_back()
		var d: Vector2i = r[1]
		var c: int = r[2]
		var key := Vector4i(r[0], d.x, d.y, c)
		if seen.has(key):
			continue
		seen[key] = true
		var p := xy(r[0])
		var hit := false
		while not hit:
			p += d
			var i := cell(p)
			if i < 0:
				break
			hit = true
			if _lamp_at.has(i):
				on[_lamp_at[i]] = on[_lamp_at[i]] | 1 << (c - 1)
			elif _mirror_at.has(i):
				todo.append([i, Vector2i(-d.y, -d.x) if face(s, _mirror_at[i]) == "/" else Vector2i(d.y, d.x), c])
			elif i == prism and c == 3:      # la mezcla se parte: azul a la izquierda, rosa a la derecha
				todo.append([i, Vector2i(d.y, -d.x), 1])
				todo.append([i, Vector2i(-d.y, d.x), 2])
			else:
				hit = map[i] == "#" or (_group_at.has(i) and groups[_group_at[i]].kind == "door")
		if rays != null:
			rays.append({"from": xy(r[0]), "to": p, "color": c, "hit": hit})
	return on

## Qué grupos se pueden pisar (un bit por grupo).
func open(s: int) -> int:
	var on := lit(s)
	var out := 0
	for g in groups.size():
		if _opens(groups[g], g, s, on):
			out |= 1 << g
	return out

func _opens(g: Dictionary, i: int, s: int, on: PackedByteArray) -> bool:
	match g.kind:
		"root": return (s >> (ROOTS + _root(i))) & 1 == 1
		"clock": return g.id in clock.cells[dial(s)]
		"bridge": return g.by.any(func(l): return on[l] & BLUE)
		"barrier": return g.by.any(func(l): return on[l] & NIGHT)
		"shade": return g.by.any(func(l): return on[l] & NIGHT == 0)
	# Una puerta pide la mezcla o los dos colores entre sus lámparas; la de `all`, a cada una la suya
	if def.get("all", "") == g.id:
		return g.by.all(func(l): return on[l] & (1 << (lamps[l].wants - 1)))
	var all := 0
	for l in g.by:
		all |= on[l]
	return all & MIXED != 0 or all & (BLUE | PINK) == BLUE | PINK

# ------------------------------------------------------------------ andar y alcanzar
func walkable(i: int, opened: int) -> bool:
	if i < 0:
		return false
	return map[i] == "." or map[i] == "@" or (_group_at.has(i) and (opened >> _group_at[i]) & 1 == 1)

## Zona a la que pertenece cada casilla: las que se alcanzan andando comparten número; −1 no se pisa.
func areas(opened: int) -> PackedInt32Array:
	if _areas.has(opened):
		return _areas[opened]
	var out := PackedInt32Array()
	out.resize(map.size())
	out.fill(-1)
	for i in map.size():
		if out[i] >= 0 or not walkable(i, opened):
			continue
		out[i] = i
		var todo := [i]
		while not todo.is_empty():
			var p := xy(todo.pop_back())
			for d in SIDES:
				var n := cell(p + d)
				if n >= 0 and out[n] < 0 and walkable(n, opened):
					out[n] = i
					todo.append(n)
	_areas[opened] = out
	return out

## Casillas desde las que la luz de RIKO llega a una lámpara.
func spots(opened: int, l: int) -> PackedInt32Array:
	var key := opened << 4 | l
	if not _spots.has(key):
		var out := PackedInt32Array()
		for i in map.size():
			if walkable(i, opened) and sees(i, lamps[l].at, opened):
				out.append(i)
		_spots[key] = out
	return _spots[key]

## ¿Llega la luz de una casilla a otra? Hasta `reach` casillas y sin nada que la tape: muros,
## puertas cerradas y barreras encendidas.
func sees(a: int, b: int, opened: int) -> bool:
	var from := Vector2(xy(a))
	var to := Vector2(xy(b))
	var dist := from.distance_to(to)
	if dist > reach:
		return false
	var n := ceili(dist * 4.0)
	for k in range(1, n):
		var i := cell(Vector2i(from.lerp(to, float(k) / n).round()))
		if i == a or i == b:
			continue
		if map[i] == "#" or (_group_at.has(i) and not walkable(i, opened) and groups[_group_at[i]].kind in ["door", "barrier", "shade"]):
			return false
	return true

## Camino andando desde una casilla hasta la primera que esté en `to`, o [] si no se llega.
func route(at: int, to: Array, opened: int) -> Array:
	var from := {at: -1}
	var todo := [at]
	while not todo.is_empty():
		var i: int = todo.pop_front()
		if i in to:
			var out := [i]
			while from[out[0]] >= 0:
				out.push_front(from[out[0]])
			return out
		for d in SIDES:
			var n := cell(xy(i) + d)
			if n >= 0 and not from.has(n) and walkable(n, opened):
				from[n] = i
				todo.append(n)
	return []

## De unas casillas, las de suelo firme si hay alguna (las losas de un reloj se hunden).
func firm(cells: Array) -> Array:
	var out := cells.filter(func(i): return not _group_at.has(i) or groups[_group_at[i]].kind != "clock")
	return out if not out.is_empty() else cells

## ¿Está al lado, aunque sea en diagonal?
func beside(a: int, b: int) -> bool:
	var d := (xy(a) - xy(b)).abs()
	return maxi(d.x, d.y) <= 1

## ¿Se llega desde esa zona a coger el premio?
func wins(area: PackedInt32Array, zone: int) -> bool:
	return SIDES.any(func(d):
		var n := cell(xy(goal) + d)
		return n >= 0 and area[n] == zone)

# ------------------------------------------------------------------ la solución
## Camino más corto hasta el premio desde el estado `s` con RIKO en la casilla `at` y `flasks`
## frascos: {path: [{do, what, light, cells}], states, done}, con path vacío si no hay camino. `do`
## es take, put, turn o wait, y `cells`, las casillas desde las que hay que hacerlo para quedar al
## lado bueno de lo que cambie. Las luces no se gastan: las que no están en una lámpara están en los
## frascos.
## Con `all` recorre todo lo que puede pasar y añade `lost`, los estados de los que ya no se sale.
func solve(s: int, at: int, flasks: int, all: bool = false) -> Dictionary:
	var total := [0, 0, 0, 0, 0]
	for l in lamps:
		total[l.has] += 1
	var first := areas(open(s))[at]
	if first < 0:
		return {"path": [], "states": 0, "done": false}
	var keys := PackedInt64Array([s << 9 | first])
	var from := PackedInt32Array([-1])
	var acts := PackedInt32Array([0])
	var seen := {keys[0]: 0}
	var goals := PackedInt32Array()
	var edges := []                # con `all`: de qué estados se llega a cada uno
	if all:
		edges.append(PackedInt32Array())
	var i := -1
	while i + 1 < keys.size():
		i += 1
		var st := keys[i] >> 9
		var zone := keys[i] & 511
		var opened := open(st)
		var area := areas(opened)
		if wins(area, zone):
			goals.append(i)
			if not all:
				break
			continue
		for t in _tries(st, opened, area, zone, flasks, total):
			var next: int = t[1]
			var then := areas(open(next))
			var zones := {}
			for c: int in t[2]:
				if then[c] >= 0:
					zones[then[c]] = true
			for z: int in zones:
				var key := next << 9 | z
				if not seen.has(key):
					seen[key] = keys.size()
					keys.append(key)
					from.append(i)
					acts.append(t[0])
					if all:
						edges.append(PackedInt32Array())
				if all:
					edges[seen[key]].append(i)
	var out := {"path": [], "states": keys.size(), "done": not goals.is_empty()}
	if not goals.is_empty():
		var k := goals[0]
		while from[k] >= 0:
			var a := acts[k]
			var step := {"do": ["take", "put", "turn", "wait"][a >> 8], "what": (a >> 4) & 15, "light": LIGHTS[a & 15], "cells": []}
			var st := keys[from[k]] >> 9
			var then := areas(open(keys[k] >> 9))
			for t in _tries(st, open(st), areas(open(st)), keys[from[k]] & 511, flasks, total):
				if t[0] == a:
					step.cells = Array(t[2]).filter(func(c): return then[c] == keys[k] & 511)
			out.path.push_front(step)
			k = from[k]
	if all:
		var good := {}
		var todo := Array(goals)
		while not todo.is_empty():
			var k: int = todo.pop_back()
			if not good.has(k):
				good[k] = true
				todo.append_array(edges[k])
		out["lost"] = keys.size() - good.size()
	return out

## Todo lo que se puede hacer desde una zona: [acción, estado, casillas desde las que se hace].
func _tries(s: int, opened: int, area: PackedInt32Array, zone: int, flasks: int, total: Array) -> Array:
	var out := []
	var mine: Array = total.duplicate()
	for l in lamps.size():
		mine[held(s, l)] -= 1
	var full: int = mine[1] + mine[2] + mine[3] + mine[4]
	for l in lamps.size():
		var here := _inside(spots(opened, l), area, zone)
		if here.is_empty():
			continue
		var c := held(s, l)
		if c > 0 and full < flasks:
			out.append([l << 4 | c, put(s, l, 0), here])
		for n in range(1, 5):
			if mine[n] > 0 and n != c and (n == 4 or not lamps[l].cage):
				out.append([1 << 8 | l << 4 | n, put(s, l, n), here])
	for m in mirrors.size():
		if not mirrors[m].fixed:
			var here := PackedInt32Array()
			for c in map.size():
				if area[c] == zone and beside(c, mirrors[m].at):
					here.append(c)
			if not here.is_empty():
				out.append([2 << 8 | m << 4, turn(s, m), here])
	if clock.has("every"):
		var here := PackedInt32Array()
		for c in map.size():
			if area[c] == zone:
				here.append(c)
		out.append([3 << 8, settle(tick(s)), here])
	return out

static func _inside(cells: PackedInt32Array, area: PackedInt32Array, zone: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for c in cells:
		if area[c] == zone:
			out.append(c)
	return out
