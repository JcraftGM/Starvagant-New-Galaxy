extends Node
## Estado de la partida: inventario, desbloqueos, mejoras, energía, colonias por planeta,
## misiones, compañeros y lo aprendido en la guía. Se guarda en user://save_<slot>.json.

const SAVE_PATH := "user://save_%d.json"

var seed_value: int = 0
var planet_id: String = "fronda"
var inventory: Dictionary = {}
var flags: Dictionary = {"start": true}
var upgrades: Dictionary = {}
var parts_found: Array = []
var battery: float = 100.0
var battery_max: float = 100.0
var planets_state: Dictionary = {}
var quest_state: Dictionary = {"active": [], "done": [], "progress": {}}
var companions: Array = []
var echoes: Array = []
var stats: Dictionary = {"harvested": 0, "built": 0, "distance": 0.0}
var player_message: String = ""
var slot: int = 0
var new_game_pending: bool = false
var intro_seen: bool = false
## Guía y lecciones: modo elegido, primeros pasos hechos, lecciones vistas y acciones hechas.
## La escribe scripts/ui/tutorial.gd (ver docs/TUTORIALES.md).
var guide_state: Dictionary = {}
## Lo que guarda cada mecánica de scripts/systems, por su nombre (docs/MECANICAS.md).
var systems: Dictionary = {}
## Lo último que ha pasado, de más viejo a más nuevo: [{what, at, planet, ...}].
var facts: Array = []
## Segundos desde que se guardó la partida cargada (-1 si no se sabe o es nueva).
var away_seconds: float = -1.0

## Tope de cada recurso; 0 es sin tope. Lo pone scripts/systems/economy.gd.
var storage: int = 0

# Red eléctrica (se recalcula cada segundo en la colonia activa)
var power_produced: float = 0.0
var power_consumed: float = 0.0
var power_stored: float = 0.0
var power_capacity: float = 0.0

var world: Node = null   # referencia al mundo activo

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()

# ------------------------------------------------------------------ entrada
func _setup_input() -> void:
	var keys := {
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"interact": [KEY_E], "sprint": [KEY_SHIFT], "rotate_left": [KEY_Q], "rotate_right": [KEY_R],
		"build": [KEY_B], "inventory": [KEY_TAB, KEY_I], "map": [KEY_M], "quests": [KEY_J],
		"pulse": [KEY_SPACE], "scan": [KEY_F], "vehicle": [KEY_V], "pause": [KEY_ESCAPE],
		"companions": [KEY_C], "cancel": [KEY_X], "help": [KEY_F1, KEY_H], "guide": [KEY_G],
		"light_use": [KEY_T], "light_store": [KEY_Z], "routes": [KEY_N],
	}
	for i in 5:
		keys["flask_%d" % (i + 1)] = [KEY_1 + i]
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("click"):
		InputMap.add_action("click")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("click", mb)
	if not InputMap.has_action("rclick"):
		InputMap.add_action("rclick")
		var mb2 := InputEventMouseButton.new()
		mb2.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("rclick", mb2)

# ------------------------------------------------------------------ nueva partida
func new_game(p_seed: int = -1) -> void:
	seed_value = p_seed if p_seed >= 0 else randi() % 1000000
	planet_id = "fronda"
	inventory = {}
	flags = {"start": true}
	upgrades = {}
	parts_found = []
	battery_max = Data.game.get("robot_battery", 100.0)
	battery = battery_max
	planets_state = {}
	quest_state = {"active": [], "done": [], "progress": {}}
	companions = []
	echoes = []
	stats = {"harvested": 0, "built": 0, "distance": 0.0}
	player_message = ""
	intro_seen = false
	guide_state = {}
	systems = {}
	facts = []
	storage = 0
	away_seconds = -1.0
	Clock.day = 1
	Clock.hour = Data.game.get("start_hour", 1.0)
	new_game_pending = true

func planet_state(pid: String = planet_id) -> Dictionary:
	if not planets_state.has(pid):
		planets_state[pid] = {"buildings": [], "harvested": {}, "visited": false, "player": null, "landing": null, "pois_seen": []}
	return planets_state[pid]

func abs_hours() -> float:
	return Clock.day * Clock.day_hours + Clock.hour

const MAX_FACTS := 24

## Apunta algo que ha pasado, para que después se pueda hablar de ello.
func note(what: String, data: Dictionary = {}) -> void:
	facts.append(data.merged({"what": what, "at": abs_hours(), "planet": planet_id}, true))
	if facts.size() > MAX_FACTS:
		facts.pop_front()
	Events.happened.emit(what, data)

## Lo último que pasó de ese tipo, o {}.
func last_fact(what: String) -> Dictionary:
	for i in range(facts.size() - 1, -1, -1):
		if facts[i].what == what:
			return facts[i]
	return {}

# ------------------------------------------------------------------ robots compañeros
func companion(cid: String) -> Dictionary:
	for c in companions:
		if c.id == cid:
			return c
	return {}

## Encargo que saca a un robot de la colonia: «follow» (va con RIKO), «pilot» (lleva una nave)
## o "" (trabaja en su tarea). Mientras tiene uno, no trabaja ni opera máquinas.
func duty(cid: String) -> String:
	return companion(cid).get("duty", "")

func set_duty(cid: String, d: String) -> void:
	var c := companion(cid)
	if c.is_empty() or c.get("duty", "") == d:
		return
	c["duty"] = d
	Events.companions_changed.emit()

# ------------------------------------------------------------------ inventario
func count(id: String) -> int:
	return int(inventory.get(id, 0))

## Cuánto cabe todavía de un recurso. Los que llevan «free» en data/items.json no ocupan sitio.
func room(id: String) -> int:
	if storage <= 0 or Data.items.get(id, {}).get("free", false):
		return 1 << 30
	return maxi(0, storage - count(id))

## Suma (o resta) unidades y devuelve cuántas entraron. Lo que no cabe en los almacenes se
## pierde, salvo con `always`: premios, recetas, compras y cargamentos entran siempre.
func add_item(id: String, amount: int = 1, world_pos: Variant = null, always: bool = false) -> int:
	if amount == 0:
		return 0
	var put := amount if always else mini(amount, room(id))
	if put != 0:
		inventory[id] = count(id) + put
		if inventory[id] <= 0:
			inventory.erase(id)
		Events.inventory_changed.emit()
	if amount > 0:
		if put > 0:
			Events.item_gained.emit(id, put, world_pos if world_pos != null else Vector3.INF)
		if put < amount:
			Events.item_lost.emit(id, amount - put)
		Quests.on_event("collect", id, amount)
	return put

func has_items(cost: Dictionary) -> bool:
	for id in cost:
		if count(id) < int(cost[id]):
			return false
	return true

func take_items(cost: Dictionary) -> bool:
	if not has_items(cost):
		return false
	for id in cost:
		inventory[id] = count(id) - int(cost[id])
		if inventory[id] <= 0:
			inventory.erase(id)
	Events.inventory_changed.emit()
	return true

# ------------------------------------------------------------------ desbloqueos
func has_flag(f: String) -> bool:
	return f == "" or f == "start" or flags.get(f, false)

func set_flag(f: String) -> void:
	if flags.get(f, false):
		return
	flags[f] = true
	Events.unlocked.emit(f)

func has_upgrade(u: String) -> bool:
	return upgrades.get(u, false)

func apply_upgrade(u: String) -> void:
	upgrades[u] = true
	match u:
		"battery":
			battery_max += 50.0
			battery = battery_max
		"battery2":
			battery_max += 100.0
			battery = battery_max
	Events.unlocked.emit("upgrade_" + u)

func part_found(part: String) -> void:
	if part in parts_found:
		return
	parts_found.append(part)
	set_flag("part_" + part)
	if part == "reactor":
		battery_max += 20.0
	Events.part_found.emit(part)

# ------------------------------------------------------------------ energía de RIKO
func use_energy(amount: float) -> bool:
	if battery <= 0.0:
		return false
	battery = maxf(0.0, battery - amount)
	Events.energy_changed.emit(battery, battery_max)
	return true

func charge(amount: float) -> void:
	if battery >= battery_max:
		return
	battery = minf(battery_max, battery + amount)
	Events.energy_changed.emit(battery, battery_max)

# ------------------------------------------------------------------ guardado
func save_game() -> void:
	if world and world.has_method("collect_save"):
		world.collect_save()
	var d := {
		"systems": systems, "facts": facts,
		"version": 1, "seed": seed_value, "planet": planet_id, "inventory": inventory, "flags": flags,
		"upgrades": upgrades, "parts": parts_found, "battery": battery, "battery_max": battery_max,
		"planets": planets_state, "quests": quest_state, "companions": companions, "echoes": echoes,
		"stats": stats, "day": Clock.day, "hour": Clock.hour, "intro_seen": intro_seen,
		"guide": guide_state, "saved_at": Time.get_unix_time_from_system(),
	}
	var f := FileAccess.open(SAVE_PATH % slot, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		Events.toast.emit(tr("ui_saved"), Color(0.6, 1, 0.8))

func has_save(s: int = 0) -> bool:
	return FileAccess.file_exists(SAVE_PATH % s)

func load_game(s: int = 0) -> bool:
	if not has_save(s):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH % s))
	if not d is Dictionary:
		return false
	slot = s
	seed_value = int(d.get("seed", 0))
	planet_id = d.get("planet", "fronda")
	inventory = _ints(d.get("inventory", {}))
	flags = d.get("flags", {"start": true})
	upgrades = d.get("upgrades", {})
	parts_found = d.get("parts", [])
	battery = d.get("battery", 100.0)
	battery_max = d.get("battery_max", 100.0)
	planets_state = d.get("planets", {})
	quest_state = d.get("quests", {"active": [], "done": [], "progress": {}})
	companions = d.get("companions", [])
	echoes = d.get("echoes", [])
	stats = d.get("stats", stats)
	intro_seen = d.get("intro_seen", true)
	guide_state = d.get("guide", {})
	systems = d.get("systems", {})
	facts = d.get("facts", [])
	storage = 0
	var at: float = d.get("saved_at", 0.0)
	away_seconds = maxf(0.0, Time.get_unix_time_from_system() - at) if at > 0.0 else -1.0
	Clock.day = int(d.get("day", 1))
	Clock.hour = d.get("hour", 1.0)
	_repair_save()
	new_game_pending = false
	return true

## Arregla partidas guardadas con versiones anteriores.
func _repair_save() -> void:
	# Hasta la 0.3.0 nada activaba el Dormitorio, aunque la Fábrica ya estuviera construida.
	if "c03" in quest_state.get("done", []):
		flags["robot_factory"] = true

func _ints(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = int(d[k])
	return out
