extends Node3D
## La colonia del planeta actual: edificios, red eléctrica, colisiones y luz de farolas.

const BuildingScript := preload("res://scripts/entities/building.gd")

var buildings: Array = []
var colliders: Array = []
var _power_t := 0.0
var efficiency := 1.0

func _process(delta: float) -> void:
	_power_t -= delta
	if _power_t <= 0.0:
		_power_t = 1.0
		_tick_power(1.0)

# ------------------------------------------------------------------ estado
func load_from_state() -> void:
	for e in Game.planet_state().buildings:
		_spawn(e.id, Vector3(e.x, 0, e.z), e.get("rot", 0.0), e)

func save_to_state() -> void:
	var list := []
	for b in buildings:
		list.append(b.to_dict())
	Game.planet_state().buildings = list

func blocked_circles() -> Array:
	var out := []
	for e in Game.planet_state().buildings:
		var d := Data.building(e.id)
		out.append(Vector3(e.x, e.z, d.get("radius", 2.0) + 1.0))
	for b in buildings:
		out.append(Vector3(b.global_position.x, b.global_position.z, b.radius + 1.0))
	return out

func place_initial() -> void:
	var w: Node = Game.world
	place("beacon", Vector3(w.gen.landing.x, 0, w.gen.landing.y), 0.0, true)

# ------------------------------------------------------------------ construcción
func check_place(id: String, pos: Vector3) -> String:
	var d := Data.building(id)
	if d.is_empty():
		return "err"
	var w: Node = Game.world
	if not Game.has_flag(d.get("unlock", "start")):
		return "toast_locked"
	if d.get("unique", false):
		for b in buildings:
			if b.id == id:
				return "toast_unique"
	if not Game.has_items(d.get("cost", {})):
		return "toast_no_items"
	var r: float = d.get("radius", 2.0)
	# Suelo: seco y no muy inclinado
	var h0: float = w.height_at(pos.x, pos.z)
	for k in 8:
		var a := k * TAU / 8.0
		var q := pos + Vector3(cos(a), 0, sin(a)) * r
		var h: float = w.height_at(q.x, q.z)
		if h < w.gen.water + 0.1 and w.cfg.get("liquid", "water") != "ice":
			return "toast_bad_ground"
		if absf(h - h0) > maxf(1.2, r * 0.45):
			return "toast_bad_ground"
	for b in buildings:
		if Vector2(b.global_position.x - pos.x, b.global_position.z - pos.z).length() < b.radius + r + 0.3:
			return "toast_overlap"
	if not w.site_at(pos, r).is_empty():
		return "toast_overlap"
	# Rocas grandes, árboles gigantes y ruinas no se pueden quitar
	var key: Vector2i = w.chunk_of(pos)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = w.chunks.get(key + Vector2i(dx, dz))
			if c == null:
				continue
			for t in c.things:
				if t.alive and (Kinds.get_kind(t.k).get("solid", false) or t.has("fid")):
					if Vector2(t.p.x - pos.x, t.p.z - pos.z).length() < r + Kinds.collide_radius(t.k) * t.s:
						return "toast_overlap"
	if d.has("auto") and d.auto.get("infinite", false):
		if find_resource(pos, BuildingScript.reach_kinds(d), d.auto.range).is_empty():
			return "toast_needs_ore"
	if d.has("needs") and find_resource(pos, [d.needs], 6.0).is_empty():
		return "toast_needs_" + d.needs
	return ""

## Altura a la que se asienta un edificio: la del punto más alto que pisa, para que la ladera no
## asome por encima de la plataforma. Por el otro lado, el cimiento del modelo tapa el hueco.
func seat_height(pos: Vector3, r: float) -> float:
	var w: Node = Game.world
	var y: float = w.height_at(pos.x, pos.z)
	for k in 8:
		var a := k * TAU / 8.0
		y = maxf(y, w.height_at(pos.x + cos(a) * r, pos.z + sin(a) * r) - 0.3)
	return y

func place(id: String, pos: Vector3, rot: float, free: bool = false) -> Node:
	var d := Data.building(id)
	if not free and not Game.take_items(d.get("cost", {})):
		return null
	var b := _spawn(id, pos, rot, {})
	# La red se reparte cada segundo: el recién puesto ya sabe si le llega la energía.
	b.connected = in_grid(b.global_position, b.radius)
	b.powered = b.connected and efficiency > 0.05
	b.efficiency = efficiency if b.connected else 0.0
	Game.world.clear_area(b.global_position, b.radius + 0.6)
	Game.stats.built = int(Game.stats.get("built", 0)) + 1
	save_to_state()
	Events.building_placed.emit(id, b)
	Quests.on_event("build", id, 1)
	if not free:
		Sfx.play("build", -3.0)
		var fx := preload("res://scripts/entities/fx.gd").ring(b.global_position + Vector3.UP * 0.3, Color(1.0, 0.85, 0.4), b.radius + 3.0)
		Game.world.add_child(fx)
	return b

func _spawn(id: String, pos: Vector3, rot: float, saved: Dictionary) -> Node:
	var b := BuildingScript.new()
	b.setup(id, saved)
	add_child(b)
	pos.y = seat_height(pos, b.radius)
	b.global_position = pos
	b.rotation.y = rot
	buildings.append(b)
	_rebuild_colliders()
	return b

func remove(b: Node) -> void:
	var d := Data.building(b.id)
	# Devuelve la mitad del coste
	var cost: Dictionary = d.get("cost", {})
	for k in cost:
		Game.add_item(k, int(ceil(cost[k] * 0.5)), null, true)
	buildings.erase(b)
	b.queue_free()
	_rebuild_colliders()
	save_to_state()

func _rebuild_colliders() -> void:
	colliders.clear()
	for b in buildings:
		colliders.append(Vector3(b.global_position.x, b.global_position.z, b.radius))

func nearest_building(pos: Vector3, reach: float) -> Node:
	var best: Node = null
	var bd := INF
	for b in buildings:
		var d: float = Vector2(b.global_position.x - pos.x, b.global_position.z - pos.z).length() - b.radius
		if d < reach and d < bd and b.is_interactive():
			bd = d
			best = b
	return best

func near_charger(pos: Vector3) -> bool:
	for b in buildings:
		if (b.id == "beacon" or b.def.get("charger", false)) and b.powered:
			if Vector2(b.global_position.x - pos.x, b.global_position.z - pos.z).length() < b.radius + 3.0:
				return true
	return false

## ¿Está iluminado por una farola (o la baliza)? `except` no cuenta: una farola no se protege sola.
func lit(pos: Vector3, except: Node = null) -> bool:
	for b in buildings:
		if not b.powered or b.light == null or b == except:
			continue
		if Vector2(b.global_position.x - pos.x, b.global_position.z - pos.z).length() < b.light_range():
			return true
	return Game.world.systems.lights(pos)

func find_resource(pos: Vector3, kinds: Array, rng_m: float) -> Dictionary:
	var w: Node = Game.world
	var best := {}
	var bd := INF
	var key: Vector2i = w.chunk_of(pos)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = w.chunks.get(key + Vector2i(dx, dz))
			if c == null:
				continue
			for i in c.things.size():
				var t: Dictionary = c.things[i]
				if not t.alive:
					continue
				var match_kind := false
				for k in kinds:
					if t.k == k or t.k.begins_with(k + "_"):
						match_kind = true
						break
				if not match_kind:
					continue
				var d := Vector2(t.p.x - pos.x, t.p.z - pos.z).length()
				if d < rng_m and d < bd:
					bd = d
					best = {"chunk": c, "index": i, "thing": t}
	return best

## Lo que hay a mano de estos tipos: {tipo: {n: cuántas cosas, near: la más cercana}}.
func survey(pos: Vector3, kinds: Array, rng_m: float) -> Dictionary:
	var w: Node = Game.world
	var out := {}
	var key: Vector2i = w.chunk_of(pos)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = w.chunks.get(key + Vector2i(dx, dz))
			if c == null:
				continue
			for i in c.things.size():
				var t: Dictionary = c.things[i]
				var d := Vector2(t.p.x - pos.x, t.p.z - pos.z).length()
				if d >= rng_m or not t.alive or not kinds.any(func(k): return t.k == k or t.k.begins_with(k + "_")):
					continue
				var e: Dictionary = out.get_or_add(t.k, {"n": 0, "d": INF})
				e.n += 1
				if d < e.d:
					e.d = d
					e["near"] = {"chunk": c, "index": i, "thing": t}
	return out

## ¿Está cargado todo el terreno que rodea este punto?
func loaded_around(pos: Vector3) -> bool:
	var w: Node = Game.world
	var key: Vector2i = w.chunk_of(pos)
	var lim := int(w.gen.half / ChunkBuilder.SIZE)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var k := key + Vector2i(dx, dz)
			if mini(k.x, k.y) >= -lim and maxi(k.x, k.y) < lim and not w.chunks.has(k):
				return false
	return true

func count(id: String) -> int:
	var n := 0
	for b in buildings:
		if b.id == id:
			n += 1
	return n

func find_one(id: String) -> Node:
	for b in buildings:
		if b.id == id:
			return b
	return null

## ¿Está esta receta en la cola de alguna estación?
func is_queued(rid: String) -> bool:
	return queued(rid) > 0

func queued(rid: String) -> int:
	var n := 0
	for b in buildings:
		n += b.queue.count(rid)
	return n

# ------------------------------------------------------------------ red eléctrica
## Edificios que reparten energía: la baliza y los postes conectados a ella.
func grid_nodes() -> Array:
	return buildings.filter(func(b): return b.def.get("grid_range", 0.0) > 0.0 and (b.connected or b.id == "beacon"))

## ¿Tendría energía un edificio de este radio colocado aquí?
func in_grid(pos: Vector3, radius: float) -> bool:
	for n in grid_nodes():
		if n.global_position.distance_to(pos) <= n.def.grid_range + radius:
			return true
	return false

func _tick_power(dt: float) -> void:
	# Conectividad: baliza y postes forman la red; un edificio está conectado si cae dentro
	# del alcance de un nodo de la red.
	var nodes := []
	for b in buildings:
		b.connected = false
	var frontier := []
	for b in buildings:
		if b.id == "beacon":
			b.connected = true
			frontier.append(b)
	while frontier.size() > 0:
		var n: Node = frontier.pop_back()
		nodes.append(n)
		var rr: float = n.def.get("grid_range", 0.0)
		for b in buildings:
			if b.connected:
				continue
			if n.global_position.distance_to(b.global_position) <= rr + b.radius:
				b.connected = true
				if b.def.get("grid_range", 0.0) > 0.0:
					frontier.append(b)
	var produced := 0.0
	var consumed := 0.0
	var capacity := 20.0
	for b in buildings:
		if not b.connected:
			continue
		produced += b.output()
		if b.is_working() and not Game.world.systems.stops(b):
			consumed += b.consumption()
		capacity += b.def.get("store", 0.0)
	consumed += Game.world.systems.add("drain")
	Game.power_capacity = capacity
	var net := produced - consumed
	if net >= 0.0:
		Game.power_stored = minf(capacity, Game.power_stored + net * dt)
		efficiency = 1.0
	else:
		var need := -net * dt
		if Game.power_stored >= need:
			Game.power_stored -= need
			efficiency = 1.0
		else:
			var avail := Game.power_stored + produced * dt
			Game.power_stored = 0.0
			efficiency = clampf(avail / maxf(consumed * dt, 0.001), 0.0, 1.0)
	Game.power_produced = produced
	Game.power_consumed = consumed
	for b in buildings:
		b.powered = b.connected and (efficiency > 0.05 or b.def.get("power", 0.0) >= 0.0) and not Game.world.systems.stops(b)
		b.efficiency = efficiency if b.connected else 0.0
	Events.power_changed.emit(produced, consumed, Game.power_stored, capacity)
