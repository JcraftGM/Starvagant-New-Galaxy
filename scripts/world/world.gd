extends Node3D
## Mundo de un planeta: generación por chunks en hilos, consultas de altura y colisión,
## cosas interactivas, especiales globales (piezas, núcleos, ecos), colonia y criaturas.

const LOAD_RADIUS := 2
const UNLOAD_RADIUS := 3
## Giro (radianes) con el que cada pieza de la nave enseña su mejor lado a la cámara inicial.
const PART_YAW := {"ai_core": 0.2, "hull_panel": -2.3, "reactor": 0.0, "antenna": 0.2,
	"landing_gear": 0.0, "heat_shield": -0.6, "wing": -2.9, "jump_engine": 0.1}

var planet_id: String
var cfg: Dictionary
var gen: PlanetGen
var features: Array = []                 # {id, kind, model, pos: Vector2, clear}
var systems: Node3D                      # las mecánicas (scripts/systems/systems.gd)
var sites: Array = []                    # sitios que piden las mecánicas: {id, sys, pos: Vector2, r, flat}
## Lugar cerrado en el que está RIKO (una grieta…) o null. Se montan fuera del mapa, a partir
## de x = INSIDE_X: ahí el suelo, los choques y las cosas son los suyos (height_at, is_liquid_at,
## resolve_collision, nearest_thing) y la colonia sigue funcionando en su sitio.
var interior: Node = null
const INSIDE_X := 2000.0
## Lo que ponen las mecánicas en el terreno: obstáculos Vector3(x, z, radio) y pasarelas por las
## que se camina por encima del agua, {a, b: Vector3 a su altura, w: ancho, arc: lo que sube en medio}.
var solids: Array[Vector3] = []
var decks: Array[Dictionary] = []
var chunks := {}                         # Vector2i -> Chunk
var pending := {}                        # Vector2i -> true (en cola o construyéndose)
var ready_queue: Array = []
var mutex := Mutex.new()
var terrain_mat: ShaderMaterial
var liquid_mat: ShaderMaterial
var decor_range := 190.0
var quality := 1.0

var player: Node3D
var camera_rig: Node3D
var day_cycle: Node
var ambient_fx: Node3D
var colony: Node
var creatures: Node
var hud: CanvasLayer
var vehicle: Node3D = null
var _boot_done := false
var _creature_nodes := {}                # Vector2i -> Array[Node]

signal world_ready

func _ready() -> void:
	Game.world = self
	planet_id = Game.planet_id
	cfg = Data.planet(planet_id)
	quality = float(Loc.get_setting("video", "density", 1.0))
	Clock.day_mult = cfg.get("day_mult", 1.0)
	gen = PlanetGen.new(cfg, Game.seed_value)
	var ps := Game.planet_state()
	if ps.landing == null:
		ps.landing = _choose_landing()
	gen.landing = Vector2(ps.landing[0], ps.landing[1])
	systems = preload("res://scripts/systems/systems.gd").new()
	systems.name = "Systems"
	add_child(systems)
	systems.create(self)
	_make_materials()
	_compute_features()
	_preload_models()

	day_cycle = preload("res://scripts/world/day_cycle.gd").new()
	day_cycle.name = "DayCycle"
	add_child(day_cycle)
	day_cycle.setup(cfg)

	colony = preload("res://scripts/entities/colony.gd").new()
	colony.name = "Colony"
	add_child(colony)

	creatures = Node3D.new()
	creatures.name = "Creatures"
	add_child(creatures)

	player = preload("res://scripts/player/robot.gd").new()
	player.name = "Player"
	add_child(player)
	var start := Vector3(gen.landing.x + 4.0, 0, gen.landing.y + 6.0)
	if ps.player != null:
		start = Vector3(ps.player[0], 0, ps.player[1])
	start.y = gen.height(start.x, start.z)
	player.global_position = start

	camera_rig = preload("res://scripts/player/camera_rig.gd").new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.target = player
	camera_rig.snap()

	ambient_fx = preload("res://scripts/world/ambient_fx.gd").new()
	ambient_fx.name = "AmbientFx"
	add_child(ambient_fx)
	ambient_fx.setup(cfg, camera_rig)

	hud = preload("res://scenes/hud.tscn").instantiate()
	add_child(hud)

	colony.load_from_state()
	# Carga síncrona de los chunks cercanos antes de empezar
	var pc := chunk_of(player.global_position)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := pc + Vector2i(dx, dz)
			_add_chunk(_build_data(key))
	if not ps.visited:
		ps.visited = true
		colony.place_initial()
	_spawn_companions()
	Events.companions_changed.connect(_spawn_companions)
	if Game.has_upgrade("rover"):
		_spawn_vehicle(colony.find_one("garage"))
	Game.set_flag("planet_" + planet_id)
	systems.start()
	_boot_done = true
	Events.planet_ready.emit(planet_id)
	world_ready.emit()

func _choose_landing() -> Array:
	# Busca un sitio llano, seco y no demasiado alto cerca del centro
	var tmp := PlanetGen.new(cfg, Game.seed_value)
	var rng := RandomNumberGenerator.new()
	rng.seed = tmp.seed_value + 99
	var best := Vector2.ZERO
	var best_s := -INF
	for i in 200:
		var p := Vector2(rng.randf_range(-120, 120), rng.randf_range(-120, 120))
		tmp.landing = Vector2(9999, 9999)
		var h := tmp.height(p.x, p.y)
		if h < tmp.water + 1.0:
			continue
		var s := -absf(h - tmp.water - 3.0) - p.length() * 0.02
		var dry := 0
		for k in 12:
			var q := p + Vector2(cos(k * TAU / 12.0), sin(k * TAU / 12.0)) * 30.0
			if tmp.height(q.x, q.y) > tmp.water + 0.5:
				dry += 1
		s += dry
		if s > best_s:
			best_s = s
			best = p
	return [best.x, best.y]

const GROUND_LAYERS := ["grass", "litter", "dirt", "rock", "sand", "crust", "snow", "ice", "moss"]
static var _ground_array: Texture2DArray

## Todas las texturas de suelo en una sola textura por capas (se monta una vez).
static func ground_textures() -> Texture2DArray:
	if _ground_array == null:
		var imgs: Array[Image] = []
		for n in GROUND_LAYERS:
			var img: Image = load("res://assets/textures/world/ground_%s.png" % n).get_image()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			imgs.append(img)
		_ground_array = Texture2DArray.new()
		_ground_array.create_from_images(imgs)
	return _ground_array

func _make_materials() -> void:
	Models.use_planet(cfg)
	var look: Dictionary = cfg.get("look", {})
	var ids: Array = look.get("layers", ["grass", "litter", "dirt", "rock"])
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = preload("res://shaders/terrain.gdshader")
	terrain_mat.set_shader_parameter("ground_tex", ground_textures())
	terrain_mat.set_shader_parameter("layer_ids", Vector4(GROUND_LAYERS.find(ids[0]), GROUND_LAYERS.find(ids[1]), GROUND_LAYERS.find(ids[2]), GROUND_LAYERS.find(ids[3])))
	terrain_mat.set_shader_parameter("rock_id", GROUND_LAYERS.find(look.get("rock", "rock")))
	terrain_mat.set_shader_parameter("shore_id", GROUND_LAYERS.find(look.get("shore", "sand")))
	terrain_mat.set_shader_parameter("rock_color", Color(cfg.get("rock_color", "#6b6f66")))
	terrain_mat.set_shader_parameter("shore_color", Color(cfg.get("shore_color", "#6a6a48")))
	terrain_mat.set_shader_parameter("macro_tint", Color(look.get("macro_tint", "#fff0a0")))
	terrain_mat.set_shader_parameter("sparkle", look.get("sparkle", 0.0))
	terrain_mat.set_shader_parameter("vein_color", Color(look.get("vein", "#1ae8a6")))
	terrain_mat.set_shader_parameter("liquid_level", gen.water)
	liquid_mat = ShaderMaterial.new()
	match cfg.get("liquid", "water"):
		"lava":
			terrain_mat.set_shader_parameter("liquid_glow_color", Vector3(1.0, 0.30, 0.05))
			terrain_mat.set_shader_parameter("caustics", 0.0)
			liquid_mat.shader = preload("res://shaders/lava.gdshader")
			liquid_mat.set_shader_parameter("hot", Color(cfg.get("water_color", "#ff5a1a")))
		"ice":
			terrain_mat.set_shader_parameter("caustics", 0.0)
			liquid_mat.shader = preload("res://shaders/ice.gdshader")
			liquid_mat.set_shader_parameter("ice_tex", load("res://assets/textures/world/ground_ice.png"))
			liquid_mat.set_shader_parameter("shallow", Color(cfg.get("water_color", "#9ad8f0")))
			liquid_mat.set_shader_parameter("deep", Color(cfg.get("water_deep", "#5a9ac8")))
		_:
			liquid_mat.shader = preload("res://shaders/water.gdshader")
			liquid_mat.set_shader_parameter("normal_tex", load("res://assets/textures/world/water_normal.png"))
			liquid_mat.set_shader_parameter("shallow", Color(cfg.get("water_color", "#1c5a5a")))
			liquid_mat.set_shader_parameter("deep", Color(cfg.get("water_deep", "#0a2a33")))
			liquid_mat.set_shader_parameter("plankton", Color(look.get("plankton", "#26f2cc")))
			liquid_mat.set_shader_parameter("plankton_day", look.get("plankton_day", 0.0))

func _preload_models() -> void:
	var names := {}
	for bn in cfg.get("biomes", {}):
		var b: Dictionary = cfg.biomes[bn]
		for d in b.get("decor", []):
			names[d[0]] = true
		for t in b.get("things", []):
			names[t[0]] = true
	for f in features:
		names[f.model] = true
	var mm: Dictionary = cfg.get("model_map", {})
	for n in names:
		Models.mesh(mm.get(n, n))

# ------------------------------------------------------------------ especiales globales
func _compute_features() -> void:
	features.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value + 4242
	var taken: Array = [gen.landing]
	var rules: Dictionary = cfg.get("part_rules", {})
	for part in cfg.get("parts", []):
		var r: Dictionary = rules.get(part, {})
		var pos: Vector2
		if r.get("max", 0) == 0:
			pos = gen.landing + Vector2(9, -7)
		else:
			pos = _spot(rng, r.get("min", 80), r.get("max", 200), r.get("biome", ""), r.get("near_water", false), taken, 60.0)
		taken.append(pos)
		if r.get("max", 0) != 0:
			pos = _flattest(pos)
		features.append({"id": "part_" + part, "kind": "part", "model": "part_" + part, "pos": pos, "clear": 7.0, "part": part, "clearing": 12.0, "yaw": PART_YAW.get(part, 0.0)})
	var specials: Dictionary = cfg.get("specials", {})
	for sk in specials:
		var count: int = specials[sk]
		for i in count:
			var pos := _spot(rng, 50, gen.half - 90, "", false, taken, 45.0)
			taken.append(pos)
			var model: String = {"robot_core": "robot_core", "echo": "echo_stone", "node_shard": "node_monolith"}.get(sk, sk)
			var kind: String = {"robot_core": "core", "echo": "echo", "node_shard": "shard"}.get(sk, sk)
			features.append({"id": "%s_%s_%d" % [planet_id, sk, i], "kind": kind, "model": model, "pos": pos, "clear": 3.5, "index": i})
	_bring_ashore(taken)
	# Los sitios de las mecánicas van después y con su propio azar: así no mueven lo anterior,
	# que las partidas guardadas ya conocen.
	sites = systems.sites(taken)
	for e in sites:
		if e.get("flat", false):
			gen.flatten(e.pos, e.r)

## Lo que haya caído en un islote sin paso a pie se lleva a la tierra más cercana.
func _bring_ashore(taken: Array) -> void:
	var land := gen.walkable()
	if land.is_empty():
		return
	for i in features.size():
		var f: Dictionary = features[i]
		var c := Vector2i(((f.pos + Vector2(gen.half, gen.half)) / PlanetGen.WALK).floor())
		if range(-1, 2).any(func(x): return range(-1, 2).any(func(y): return land.has(c + Vector2i(x, y)))):
			continue
		var best: Vector2 = f.pos
		var best_d := INF
		for q in land:
			var p := gen.walk_pos(q)
			var d := p.distance_to(f.pos)
			if d < best_d and gen.height(p.x, p.y) >= gen.water + 0.4 and taken.all(func(o): return p.distance_to(o) > 24.0):
				best = p
				best_d = d
		taken[i + 1] = best            # taken[0] es el aterrizaje
		f.pos = _flattest(best) if f.kind == "part" else best

func _spot(rng: RandomNumberGenerator, mn: float, mx: float, biome: String, water: bool, taken: Array, sep: float) -> Vector2:
	for attempt in 12:
		var p := gen.find_spot(rng, mn, mx, biome, water, 120)
		var ok := true
		for q in taken:
			if p.distance_to(q) < sep:
				ok = false
				break
		if ok:
			return p
	return gen.find_spot(rng, mn, mx, biome, water, 60)

## Las piezas son grandes: busca el sitio más llano y seco a menos de 24 m del elegido.
func _flattest(origin: Vector2) -> Vector2:
	var best := origin
	var best_s := INF
	var biome := gen.biome(origin.x, origin.y, gen.height(origin.x, origin.y))
	for ring in 5:
		for k in (1 if ring == 0 else 10):
			var q := origin + Vector2.from_angle(k * TAU / 10.0 + ring * 0.3) * ring * 6.0
			var h := gen.height(q.x, q.y)
			var s := ring * 0.12          # a igualdad, más cerca del sitio original
			for i in 12:
				var e := q + Vector2.from_angle(i * TAU / 6.0) * (3.0 if i < 6 else 6.5)
				var he := gen.height(e.x, e.y)
				s += absf(he - h) * (0.5 if i < 6 else 0.25)
				if he < gen.water + 0.4:
					s += 2.0
			if gen.biome(q.x, q.y, h) != biome:
				s += 1.5
			if s < best_s:
				best_s = s
				best = q
	return best

func features_in_chunk(key: Vector2i) -> Array:
	var out := []
	var s := ChunkBuilder.SIZE
	for f in features:
		var p: Vector2 = f.pos
		if int(floor(p.x / s)) == key.x and int(floor(p.y / s)) == key.y:
			out.append(f)
	return out

## Claros de las piezas y de los sitios que tocan un chunk (aunque estén en el de al lado).
func clearings_near(key: Vector2i) -> Array:
	var out := []
	var rect := Rect2(Vector2(key) * ChunkBuilder.SIZE, Vector2.ONE * ChunkBuilder.SIZE)
	for f in features:
		if f.has("clearing") and rect.grow(f.clearing + 4.0).has_point(f.pos):
			out.append(Vector4(f.pos.x, f.pos.y, f.clearing, 6.5))
	for e in sites:
		if rect.grow(e.r + 4.0).has_point(e.pos):
			out.append(Vector4(e.pos.x, e.pos.y, e.r, e.get("bare", e.r * 0.8)))
	return out

## ¿Es la zona de un sitio (una sala, un puesto…)? Ahí no se construye.
func site_at(pos: Vector3, margin: float = 0.0) -> Dictionary:
	for e in sites:
		if e.pos.distance_to(Vector2(pos.x, pos.z)) < e.r + margin:
			return e
	return {}

func feature(fid: String) -> Dictionary:
	for f in features:
		if f.id == fid:
			return f
	return {}

# ------------------------------------------------------------------ streaming de chunks
func chunk_of(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / ChunkBuilder.SIZE)), int(floor(p.z / ChunkBuilder.SIZE)))

func _build_data(key: Vector2i) -> Dictionary:
	return ChunkBuilder.build(gen, key.x, key.y, features_in_chunk(key), colony.blocked_circles() if colony else [], quality, clearings_near(key))

# Hilos propios para generar chunks (se cierran limpiamente al salir).
var _cancel := false
var _jobs: Array = []
var _job_sem := Semaphore.new()
var _workers: Array[Thread] = []

func _start_workers() -> void:
	var n := clampi(OS.get_processor_count() - 2, 1, 3)
	for i in n:
		var t := Thread.new()
		t.start(_worker_loop, Thread.PRIORITY_LOW)
		_workers.append(t)

func _worker_loop() -> void:
	while true:
		_job_sem.wait()
		if _cancel:
			return
		mutex.lock()
		var job: Array = _jobs.pop_front() if _jobs.size() > 0 else []
		mutex.unlock()
		if job.is_empty():
			continue
		var data := ChunkBuilder.build(gen, job[0].x, job[0].y, job[1], job[2], quality, job[3])
		mutex.lock()
		ready_queue.append(data)
		mutex.unlock()

func _queue_build(key: Vector2i, feats: Array, blocked: Array) -> void:
	if _workers.is_empty():
		_start_workers()
	pending[key] = true
	mutex.lock()
	_jobs.append([key, feats, blocked, clearings_near(key)])
	mutex.unlock()
	_job_sem.post()

func _process(delta: float) -> void:
	if not _boot_done:
		return
	if interior != null:      # dentro no hay chispas de noche ni terreno que cargar
		_tick_audio()
		return
	_tick_hazards(delta)
	_tick_audio()
	var focus: Vector3 = player.global_position if vehicle == null or not player.driving else vehicle.global_position
	var pc := chunk_of(focus)
	var lim := int(gen.half / ChunkBuilder.SIZE)
	for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var key := pc + Vector2i(dx, dz)
			if key.x < -lim or key.y < -lim or key.x >= lim or key.y >= lim:
				continue
			if chunks.has(key) or pending.has(key):
				continue
			var feats := features_in_chunk(key)
			var blocked: Array = colony.blocked_circles()
			_queue_build(key, feats, blocked)
	# Integra chunks terminados (como mucho 1 por frame para no dar tirones)
	mutex.lock()
	var data: Dictionary = ready_queue.pop_front() if ready_queue.size() > 0 else {}
	mutex.unlock()
	if not data.is_empty():
		var key := Vector2i(data.cx, data.cz)
		pending.erase(key)
		if not chunks.has(key):
			_add_chunk(data)
	# Descarga lejanos
	for key in chunks.keys():
		if absi(key.x - pc.x) > UNLOAD_RADIUS or absi(key.y - pc.y) > UNLOAD_RADIUS:
			_remove_chunk(key)

func _add_chunk(data: Dictionary) -> void:
	var c := Chunk.new()
	c.setup(data, self, terrain_mat, liquid_mat, decor_range)
	add_child(c)
	var key := Vector2i(data.cx, data.cz)
	chunks[key] = c
	_spawn_creatures(key, c)

func _remove_chunk(key: Vector2i) -> void:
	var c: Chunk = chunks[key]
	chunks.erase(key)
	c.queue_free()
	if _creature_nodes.has(key):
		for n in _creature_nodes[key]:
			if is_instance_valid(n):
				n.queue_free()
		_creature_nodes.erase(key)

func _spawn_creatures(key: Vector2i, c: Chunk) -> void:
	var list := []
	for s in c.spawns:
		var cr := preload("res://scripts/entities/creature.gd").new()
		cr.kind = s.type
		cr.home = s.pos
		creatures.add_child(cr)
		cr.global_position = s.pos
		list.append(cr)
	_creature_nodes[key] = list

func _exit_tree() -> void:
	_cancel = true
	for t in _workers:
		_job_sem.post()
	for t in _workers:
		t.wait_to_finish()
	_workers.clear()
	pending.clear()

# ------------------------------------------------------------------ consultas
func height_at(x: float, z: float) -> float:
	if interior != null and x > INSIDE_X:
		return interior.height_at(x, z)
	var key := Vector2i(int(floor(x / ChunkBuilder.SIZE)), int(floor(z / ChunkBuilder.SIZE)))
	var c: Chunk = chunks.get(key)
	var h := c.height_local(x - c.position.x, z - c.position.z) if c else gen.height(x, z)
	return h if decks.is_empty() else maxf(h, _deck_at(Vector2(x, z)))

## Altura de la pasarela que pasa por este punto, o -INF.
func _deck_at(p: Vector2) -> float:
	var best := -INF
	for d in decks:
		var a := Vector2(d.a.x, d.a.z)
		var ab := Vector2(d.b.x, d.b.z) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
		if p.distance_to(a + ab * t) <= d.w * 0.5:
			best = maxf(best, lerpf(d.a.y, d.b.y, t) + d.arc * 4.0 * t * (1.0 - t))
	return best

func is_liquid_at(x: float, z: float) -> bool:
	if interior != null and x > INSIDE_X:
		return interior.is_liquid_at(x, z)
	return height_at(x, z) < gen.water - 0.35

## Empuja una posición fuera de los obstáculos cercanos (troncos, rocas, edificios).
func resolve_collision(pos: Vector3, radius: float) -> Vector3:
	if interior != null and pos.x > INSIDE_X:
		return interior.resolve_collision(pos, radius)
	var p := Vector2(pos.x, pos.z)
	var key := chunk_of(pos)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = chunks.get(key + Vector2i(dx, dz))
			if c == null:
				continue
			for col in c.colliders:
				p = _push(p, col, radius)
	for col in colony.colliders:
		p = _push(p, col, radius)
	for col in solids:
		p = _push(p, col, radius)
	# Límites del mundo
	var lim := gen.half - 12.0
	p.x = clampf(p.x, -lim, lim)
	p.y = clampf(p.y, -lim, lim)
	return Vector3(p.x, pos.y, p.y)

func _push(p: Vector2, col: Vector3, radius: float) -> Vector2:
	var d := p - Vector2(col.x, col.y)
	var rr := col.z + radius
	var l2 := d.length_squared()
	if l2 < rr * rr and l2 > 0.000001:
		var l := sqrt(l2)
		return Vector2(col.x, col.y) + d / l * rr
	return p

## Cosa interactiva más cercana (prioriza la que está delante).
func nearest_thing(pos: Vector3, forward: Vector3, max_dist: float) -> Dictionary:
	if interior != null and pos.x > INSIDE_X:
		return interior.nearest_thing(pos, forward, max_dist)
	var best := {}
	var best_score := INF
	var key := chunk_of(pos)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = chunks.get(key + Vector2i(dx, dz))
			if c == null:
				continue
			for i in c.things.size():
				var t: Dictionary = c.things[i]
				if not t.alive or not Kinds.interactive(t.k):
					continue
				var d: Vector3 = t.p - pos
				d.y = 0.0
				var reach: float = max_dist + Kinds.collide_radius(t.k) * t.s
				var l := d.length()
				if l > reach:
					continue
				var facing := 1.0
				if l > 0.01:
					facing = 1.4 - 0.4 * forward.dot(d / l)
				var score: float = (l - Kinds.collide_radius(t.k) * t.s) * facing
				if score < best_score:
					best_score = score
					best = {"chunk": c, "index": i, "thing": t}
	return best

## Cosecha una cosa: aplica el rendimiento según la fase del día y la marca para reaparecer.
## `light` es una luz que cambia la hora para esta cosecha (blue, mixed, pink o night).
func harvest(target: Dictionary, harvester_mult: float = 1.0, by_player: bool = true, light: String = "") -> Dictionary:
	# Un robot puede llegar cuando ese trozo del mundo ya se ha descargado.
	if not is_instance_valid(target.chunk):
		return {}
	var c: Chunk = target.chunk
	var i: int = target.index
	var t: Dictionary = c.things[i]
	if not t.alive:
		return {}
	var kd := Kinds.get_kind(t.k)
	var phase := light if light != "" else Clock.phase
	var gained := {}
	var y: Dictionary = kd.get("yield", {}) if Kinds.opens(t.k, phase) else kd.get("alt", {})
	for id in y:
		var amount := int(y[id])
		if kd.get("double", "") == phase:
			amount *= 2
		gained[id] = gained.get(id, 0) + amount
	if kd.has("bonus"):
		var b: Array = kd.bonus
		if randf() < b[1]:
			gained[b[0]] = gained.get(b[0], 0) + int(b[2])
	if kd.has("loot"):
		var loot: Array = kd.loot
		for k2 in 2:
			var e: Array = loot[randi() % loot.size()]
			gained[e[0]] = gained.get(e[0], 0) + int(e[1])
	var more: float = systems.mult("harvest", {"k": t.k, "id": t.id, "by_player": by_player, "phase": phase})
	if not is_equal_approx(more, 1.0):
		for id in gained:
			gained[id] = part_of(gained[id] * more)
	var result := {"gained": gained, "kind": t.k, "pos": t.p}
	for id in gained:
		Game.add_item(id, gained[id], t.p + Vector3.UP * 1.5)
	# Especiales
	if t.k == "part":
		var f := feature(t.id)
		Game.part_found(f.part)
		result["part"] = f.part
	elif t.k == "echo" or (kd.get("lore", "") != "" and by_player):
		result["lore"] = _lore_for(t)
	if t.k == "core":
		Quests.on_event("core", "", 1)
	var respawn: float = kd.get("respawn", 30.0)
	Game.planet_state().harvested[t.id] = -1.0 if respawn < 0.0 else Game.abs_hours() + respawn * (0.5 if Clock.phase == "pink" else 1.0)
	c.set_alive(i, false)
	Game.stats.harvested = int(Game.stats.get("harvested", 0)) + 1
	Quests.on_event("harvest", t.k, 1)
	return result

## Un número con decimales, en unidades enteras: los decimales son la probabilidad de una más.
static func part_of(n: float) -> int:
	return int(n) + (1 if randf() < n - floorf(n) else 0)

func _lore_for(t: Dictionary) -> String:
	if t.k == "echo":
		var f := feature(t.id)
		var key := "echo_%s_%d" % [planet_id, int(f.get("index", 0)) + 1]
		if not key in Game.echoes:
			Game.echoes.append(key)
			Quests.on_event("echo", "", 1)
		return key
	if t.k == "probe":
		return "probe_log_%d" % (1 + absi(hash(t.id)) % 6)
	if t.k == "altar":
		return "altar_%s" % planet_id
	return ""

## Oculta cosas y decoración bajo un edificio nuevo.
func clear_area(center: Vector3, radius: float) -> void:
	var key := chunk_of(center)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = chunks.get(key + Vector2i(dx, dz))
			if c == null:
				continue
			c.clear_decor(center, radius + 0.5)
			for i in c.things.size():
				var t: Dictionary = c.things[i]
				if t.alive and not t.has("fid") and Vector2(t.p.x - center.x, t.p.z - center.z).length() < radius + Kinds.collide_radius(t.k) * t.s:
					Game.planet_state().harvested[t.id] = -1.0
					c.set_alive(i, false)

## Raycast contra el terreno (marcha a lo largo del rayo).
func ray_terrain(from: Vector3, dir: Vector3, max_len: float = 400.0) -> Variant:
	var step := 1.0
	var prev := from
	var t := 0.0
	while t < max_len:
		t += step
		var p := from + dir * t
		var h := height_at(p.x, p.z)
		if p.y <= h:
			# refina con bisección
			var a := prev
			var b := p
			for k in 8:
				var m := (a + b) * 0.5
				if m.y <= height_at(m.x, m.z):
					b = m
				else:
					a = m
			return b
		prev = p
	return null

func collect_save() -> void:
	var ps := Game.planet_state()
	systems.save()
	if interior == null:      # si se guarda dentro, se vuelve a donde se entró
		ps.player = [player.global_position.x, player.global_position.z]
	colony.save_to_state()


# ------------------------------------------------------------------ compañeros, vehículo, peligros
var _companion_nodes := {}
var _hazard_t := 3.0

func _spawn_companions() -> void:
	for c in Game.companions:
		if _companion_nodes.has(c.id) and is_instance_valid(_companion_nodes[c.id]):
			continue
		var n := preload("res://scripts/entities/companion.gd").new()
		n.setup(c)
		add_child(n)
		var b: Node = colony.find_one("beacon")
		var base: Vector3 = b.global_position if b else player.global_position
		var p := base + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
		p = resolve_collision(p, 0.5)
		p.y = height_at(p.x, p.z)
		n.global_position = p
		_companion_nodes[c.id] = n

func companion_node(cid: String) -> Node:
	return _companion_nodes.get(cid)

func companion_bonus(b: Node) -> float:
	var m := 1.0
	for cid in _companion_nodes:
		var n: Node = _companion_nodes[cid]
		if is_instance_valid(n):
			m += n.bonus_for(b)
	return m

func on_upgrade(u: String, from_building: Node) -> void:
	if u == "robot":
		# En la Fábrica se elige a quién despertar (crew.gd); sin ella, van en su orden.
		var crew: Node = systems.get_system("crew")
		_create_robot(crew.take_offer() if crew != null and from_building != null else "")
		return
	Game.apply_upgrade(u)
	Events.toast.emit(tr("toast_upgrade") + " " + tr("up_" + u), Color(0.6, 1.0, 0.8))
	Sfx.play("unlock", -3.0)
	if u == "rover":
		_spawn_vehicle(from_building)
	elif u.begins_with("ship_"):
		Events.say.emit(Data.game.ai_name, tr("say_" + u))
		var ships := 0
		for s2 in ["ship_semilla", "ship_grulla", "ship_faro", "ship_vagabundo"]:
			if Game.has_upgrade(s2):
				ships += 1
		if ships >= 4:
			Game.set_flag("fleet_ready")

func _create_robot(chosen: String = "") -> void:
	var order := ["brisa", "kobalt", "pixel", "orbita", "musgo", "chatarra", "vigia", "lira"]
	if chosen != "":
		order.push_front(chosen)
	for rid in order:
		if Game.companion(rid).is_empty():
			Game.companions.append({"id": rid, "task": "rest", "mood": 70.0, "missions": 0, "perks": []})
			Events.companions_changed.emit()
			var info: Dictionary = Data.robots[rid]
			Events.toast.emit(tr("toast_robot_born") % info.name, Color(info.color))
			Sfx.play("robot_voice_%d" % info.voice, 0.0)
			Events.say.emit(info.name, tr("rob_%s_hello" % rid))
			Game.note("robot", {"robot": rid})
			Quests.on_event("robot", rid, 1)
			return
	Game.add_item("robot_core", 1)
	Events.toast.emit(tr("toast_max_robots"), Color(1, 0.7, 0.5))

func _spawn_vehicle(near: Node) -> void:
	if vehicle != null:
		return
	vehicle = preload("res://scripts/entities/vehicle.gd").new()
	vehicle.name = "Rover"
	add_child(vehicle)
	var base: Vector3 = near.global_position + Vector3(0, 0, near.radius + 3.0) if near else player.global_position + Vector3(4, 0, 0)
	base = resolve_collision(base, 1.3)
	base.y = height_at(base.x, base.z)
	vehicle.global_position = base

var _outside := Vector3.ZERO

## RIKO entra en un lugar cerrado (ver `interior`) y aparece en `at`.
func enter_interior(place: Node, at: Vector3) -> void:
	_outside = player.global_position
	Game.planet_state().player = [_outside.x, _outside.z]
	interior = place
	_move_player(at)

## Vuelve al punto por el que entró.
func leave_interior() -> void:
	if interior == null:
		return
	interior = null
	_move_player(_outside)

func _move_player(at: Vector3) -> void:
	player.harvesting = {}
	player.acting = {}
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(at.x, height_at(at.x, at.z), at.z)
	camera_rig.snap()

func toggle_vehicle() -> void:
	if vehicle == null or interior != null:
		return
	if player.driving:
		player.set_driving(false)
		var p: Vector3 = vehicle.global_position + vehicle.global_transform.basis.z * 2.2
		p = resolve_collision(p, 0.5)
		p.y = height_at(p.x, p.z)
		player.global_position = p
		camera_rig.target = player
		Sfx.play("click")
	elif player.global_position.distance_to(vehicle.global_position) < 4.0:
		player.set_driving(true)
		camera_rig.target = vehicle
		Sfx.play("build", -8.0)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("vehicle"):
		toggle_vehicle()

func _tick_hazards(delta: float) -> void:
	_hazard_t -= delta
	if _hazard_t > 0.0:
		return
	_hazard_t = 4.0
	if cfg.get("hazard", "") == "" or Clock.phase != "night" or systems.mult("wild") <= 0.0:
		return
	var n := 0
	for c in creatures.get_children():
		if c.kind == "chispa":
			n += 1
	var limit := 5 + Clock.day / 3
	if n >= mini(limit, 9) or colony.lit(player.global_position):
		return
	var a := randf() * TAU
	var p: Vector3 = player.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(20.0, 28.0)
	p.y = height_at(p.x, p.z) + 2.0
	var cr := preload("res://scripts/entities/creature.gd").new()
	cr.kind = cfg.get("hazard", "chispa")
	cr.home = p
	creatures.add_child(cr)
	cr.global_position = p

func _tick_audio() -> void:
	if Game.world != self:
		return               # ya se está cerrando: que no pise la música de la cinemática
	if interior != null and interior.has_method("audio"):      # [música, ambiente] del lugar cerrado
		var own: Array = interior.audio()
		Sfx.music(own[0])
		Sfx.ambience(own[1])
		return
	var m: String
	if planet_id == "fronda":
		m = "fronda_" + Clock.phase
	else:
		m = planet_id + ("_night" if Clock.phase == "night" else "_day")
	Sfx.music(m)
	var amb: String = cfg.get("ambience", "forest")
	if amb == "forest":
		amb = "forest_night" if Clock.phase == "night" else "forest_day"
	Sfx.ambience(amb)
