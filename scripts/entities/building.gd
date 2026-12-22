extends Node3D
## Un edificio de la colonia. Según su definición (data/buildings.json) puede ser:
## estación con cola de recetas, recolector automático, productor, radar, luz, cargador…

var id: String
var def: Dictionary
var radius := 2.0
var connected := false
var powered := false
var efficiency := 1.0
var queue: Array = []          # ids de receta
var progress := 0.0
var repeat_recipe := ""
var auto_t := 0.0
var extra: Dictionary = {}     # datos propios (piezas instaladas, etc.)
var mesh_inst: MeshInstance3D
var spin: MeshInstance3D       # parte que gira cuando hay energía
var light: OmniLight3D
var status: Label3D
var extra_mesh: MeshInstance3D # lo que añade a la vista la mejora elegida
var full := false              # no queda sitio para nada de lo que saca: espera sin gastar
var _t := 0.0
var _beam_t := 0.0
var _spin_axis := Vector3.UP
var _spin_v := 0.0
var _note := ""                # lo que dice de él alguna mecánica
var _note_t := randf() * 0.25
var _look_t := 0.0             # cada cuánto mira qué tiene a mano (solo las que sacan de una veta)
var _veins := {}               # tipo de veta a mano -> la más cercana
var _turn := 0                 # veta de la que toca sacar
var _held := false             # la repetición espera a que haya sitio

func setup(p_id: String, saved: Dictionary) -> void:
	id = p_id
	def = Data.building(id)
	radius = def.get("radius", 2.0)
	name = "B_" + id
	queue = saved.get("queue", [])
	progress = saved.get("progress", 0.0)
	repeat_recipe = saved.get("repeat", "")
	extra = saved.get("extra", {})

func _ready() -> void:
	mesh_inst = MeshInstance3D.new()
	mesh_inst.mesh = Models.mesh(def.model)
	add_child(mesh_inst)
	spin = Models.spin_part(def)
	if spin:
		var ax: Array = def.spin.get("axis", [0, 1, 0])
		_spin_axis = Vector3(ax[0], ax[1], ax[2]).normalized()
		add_child(spin)
	_show_mode()
	if def.has("light") or id == "beacon":
		light = OmniLight3D.new()
		light.position = Vector3(0, 3.4 if id == "lamp" else 7.3, 0)
		light.light_color = Color("ffd98a") if id == "lamp" else Color("9af0ff")
		light.omni_range = light_range()
		light.light_energy = 0.0
		light.shadow_enabled = false
		add_child(light)
	status = Label3D.new()
	status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status.position = Vector3(0, _top() + 0.8, 0)
	status.font_size = 64
	status.outline_size = 12
	status.pixel_size = 0.01
	status.no_depth_test = true
	status.modulate = Color(1, 0.85, 0.3)
	add_child(status)
	if def.get("radar", false):
		Game.set_flag("radar")

func _top() -> float:
	var top: float = mesh_inst.mesh.get_aabb().end.y if mesh_inst and mesh_inst.mesh else 3.0
	return maxf(top, spin.position.y + spin.mesh.get_aabb().end.y) if spin else top

func to_dict() -> Dictionary:
	return {"id": id, "x": global_position.x, "z": global_position.z, "rot": rotation.y,
		"queue": queue, "progress": progress, "repeat": repeat_recipe, "extra": extra, "connected": connected or not needs_grid()}

func is_interactive() -> bool:
	return def.has("station") or def.has("auto") or def.has("produce") or def.has("storage") or modes_open()

## ¿Hay ya alguna mejora abierta? Hasta entonces ni se enseñan.
func modes_open() -> bool:
	return def.get("modes", {}).values().any(func(m): return Game.has_flag(m.get("unlock", "")))

# ------------------------------------------------------------------ mejoras A o B
## Mejora elegida («modes» en data/buildings.json) o "".
func mode() -> String:
	return extra.get("mode", "")

func mode_def() -> Dictionary:
	return def.get("modes", {}).get(mode(), {})

## Lo que cambia la mejora elegida: light y speed (alcance de la luz y ritmo) y use (consumo)
## ya se aplican solos; los demás campos los lee quien los necesite.
func mode_value(field: String, default_value: float = 1.0) -> float:
	return mode_def().get(field, default_value)

func set_mode(m: String) -> bool:
	var d: Dictionary = def.get("modes", {}).get(m, {})
	if d.is_empty() or m == mode() or not Game.take_items(d.get("cost", {})):
		return false
	extra["mode"] = m
	_look_t = 0.0
	_show_mode()
	if light:
		light.omni_range = light_range()
	Sfx.play("unlock", -6.0)
	Events.tutorial_event.emit("mode:%s:%s" % [id, m])
	return true

## Las mejoras que se ven: el modelo mode_<edificio>_<mejora>, si existe, encima del suyo.
func _show_mode() -> void:
	if extra_mesh:
		extra_mesh.queue_free()
		extra_mesh = null
	var m := "mode_%s_%s" % [id, mode()]
	if mode() == "" or not Models.exists(m):
		return
	extra_mesh = MeshInstance3D.new()
	extra_mesh.mesh = Models.mesh(m)
	add_child(extra_mesh)

## Metros que ilumina (0 si no es una farola ni la baliza).
func light_range() -> float:
	var r: float = 12.0 if id == "beacon" else def.get("light", 0.0)
	return r * mode_value("light") * Game.world.systems.mult("light_range", self)

## Energía que gasta por segundo cuando trabaja.
func consumption() -> float:
	return maxf(0.0, -float(def.get("power", 0.0))) * mode_value("use") * Game.world.systems.mult("use", self)

## Energía que da por segundo: la suya fija y la de los soles.
func output() -> float:
	var p := maxf(0.0, def.get("power", 0.0))
	if def.has("solar"):
		var sun := maxf(Clock.solar_factor(mode_value("alfa"), mode_value("omega")), Game.world.systems.add("sun", self))
		p += def.solar * sun * Game.world.systems.mult("solar", self)
	return p

## Ritmo de trabajo: energía que llega, mejora, robots y lo que cambien las mecánicas.
func pace() -> float:
	return efficiency * mode_value("speed") * Game.world.companion_bonus(self) * Game.world.systems.mult("machine", self)

## ¿Le hace falta la red a un edificio así? (consume, produce, guarda o reparte energía)
static func uses_grid(d: Dictionary) -> bool:
	return d.get("power", 0.0) != 0.0 or d.has("solar") or d.has("store") or d.has("grid_range")

func needs_grid() -> bool:
	return id != "beacon" and uses_grid(def) and not Game.world.systems.own_grid(self)

func is_working() -> bool:
	if def.has("station"):
		return queue.size() > 0 or id == "beacon"
	return not full and crop_factor() > 0.0

func station() -> String:
	return def.get("station", "")

func _process(delta: float) -> void:
	_t += delta
	# Luz de farola / baliza: de noche
	if light:
		var night := 1.0 - clampf((maxf(Clock.alfa_elevation(), 0) + maxf(Clock.omega_elevation(), 0)) * 4.0, 0.0, 1.0)
		light.light_energy = (2.4 if id == "lamp" else 1.4) * maxf(night, 0.25) * (1.0 if powered else 0.0)
		light.visible = light.light_energy > 0.01
	# La parte giratoria arranca y se para poco a poco; parada de trabajo, gira despacio
	if spin:
		var want := 0.0
		if powered:
			want = float(def.spin.speed) * (1.0 if is_working() else 0.3) * maxf(efficiency, 0.3)
		_spin_v = move_toward(_spin_v, want, delta * float(def.spin.speed) * 0.5)
		if _spin_v > 0.0:
			spin.rotate(_spin_axis, _spin_v * delta)
	# Estado
	_note_t -= delta
	if _note_t <= 0.0 and Game.world != null:      # el mundo se cierra: ya no hay a quién preguntar
		_note_t = 0.25
		_note = Game.world.systems.building_status(self)
		_check_room()
	var s := ""
	if not connected and needs_grid():
		s = "⚡?"
	elif def.get("power", 0.0) < 0.0 and efficiency < 0.5:
		s = "⚡"
	elif _note != "":
		s = _note
	elif full:
		s = tr("st_full")
	elif queue.size() > 0:
		s = "%d%%" % int(progress * 100.0 / maxf(_recipe_time(queue[0]), 0.01))
	if status.text != s:
		status.text = s
		status.font = UiTheme.bold() if full else null      # la de siempre no trae chino, japonés ni coreano
	status.visible = s != ""
	if not powered:
		return
	# Estación con cola
	if queue.size() > 0:
		var rid: String = queue[0]
		var rtime := _recipe_time(rid)
		progress += delta * pace()
		if progress >= rtime:
			progress = 0.0
			queue.pop_front()
			_finish_recipe(rid)
			if repeat_recipe == rid and queue.is_empty():
				_held = true
	if _held and queue.is_empty():
		_again()
	# Recolector automático
	if full:
		return
	if def.has("auto"):
		auto_t += delta * pace()
		var period: float = def.auto.period
		if auto_t >= period:
			auto_t = 0.0
			_auto_harvest()
	# Productor
	if def.has("produce"):
		auto_t += delta * pace() * crop_factor()
		if auto_t >= def.get("period", 20.0):
			auto_t = 0.0
			var made := makes()
			for k in made:
				Game.add_item(k, int(made[k]), global_position + Vector3.UP * 3.0)

## Una receta que se repite vuelve a la cola sola, salvo que ya no quepa lo que da: entonces espera.
func _again() -> void:
	var r := recipe(repeat_recipe)
	if r.is_empty():
		_held = false
		return
	for k in r.get("out", {}):
		if Game.room(k) <= 0:
			return
	_held = false
	if Game.take_items(r.get("in", {})):
		queue.append(repeat_recipe)

## Los cultivos crecen el doble con la luz de OMEGA; las mejoras del invernadero lo cambian.
func crop_factor(phase: String = Clock.phase) -> float:
	var f := growth(id, mode_def(), phase)
	return f * Game.world.systems.mult("crop", self) if id == "greenhouse" else f

## Lo que da cada vez un productor. Con la mejora de savia, de noche cambia fibra por savia.
func makes(phase: String = Clock.phase) -> Dictionary:
	return crop(def, mode_def(), phase)

## Las mismas cuentas sin el edificio delante: sirven para una colonia en la que no está RIKO.
static func growth(bid: String, m: Dictionary, phase: String) -> float:
	if bid != "greenhouse":
		return 1.0
	match phase:
		"pink": return m.get("grow_pink", 2.0)
		"night": return m.get("grow_night", 1.0)
	return 1.0

static func crop(d: Dictionary, m: Dictionary, phase: String) -> Dictionary:
	var out: Dictionary = d.get("produce", {})
	var swap: Dictionary = m.get("night_swap", {}) if phase == "night" else {}
	if swap.is_empty():
		return out
	var changed := {}
	for k in out:
		changed[swap.get(k, k)] = out[k]
	return changed

# ------------------------------------------------------------------ lo que tiene a mano
## Tipos de cosa de los que puede sacar algo un edificio así, contando las mejoras ya abiertas.
static func reach_kinds(d: Dictionary) -> Array:
	var out: Array = d.auto.kinds.duplicate()
	for m in d.get("modes", {}).values():
		if m.has("kinds") and Game.has_flag(m.get("unlock", "")):
			out.append_array(m.kinds)
	return out

func auto_kinds() -> Array:
	return def.auto.kinds + mode_def().get("kinds", [])

func drains_vein() -> bool:
	return def.get("auto", {}).get("infinite", false)

## Tipos de veta a mano. Se recuerdan: aunque RIKO se aleje y ese trozo del mundo se descargue,
## la máquina sigue en su sitio (y así se sabe qué saca cuando él está en otro planeta).
func vein_kinds() -> Array:
	return _veins.keys() if not _veins.is_empty() else extra.get("near", {}).keys()

func _look_around() -> void:
	var col: Node = Game.world.colony
	if not col.loaded_around(global_position):
		return
	var found: Dictionary = col.survey(global_position, auto_kinds(), def.auto.range)
	_veins.clear()
	var near := {}
	for k in found:
		_veins[k] = found[k].near
		near[k] = found[k].n
	extra["near"] = near

static func _fits(kind: String) -> bool:
	return Kinds.get_kind(kind).get("yield", {}).keys().any(func(i): return Game.room(i) > 0)

## Los que sacan de una veta sin gastarla dan la mitad que picándola a mano.
static func vein_yield(kind: String) -> Dictionary:
	var out := {}
	var y: Dictionary = Kinds.get_kind(kind).get("yield", {})
	for k in y:
		out[k] = maxi(1, int(y[k]) / 2)
	return out

func _check_room() -> void:
	if def.has("auto"):
		_look_t -= 0.25
		if _look_t <= 0.0:
			_look_t = 4.0
			_look_around()
		var kinds := vein_kinds() if drains_vein() else auto_kinds()
		full = not kinds.is_empty() and not kinds.any(_fits)
	elif def.has("produce"):
		full = not makes().keys().any(func(k): return Game.room(k) > 0)

func _auto_harvest() -> void:
	var to: Vector3
	if drains_vein():
		# Con varias vetas a mano se turnan, y no se saca lo que ya no cabe.
		var kinds := vein_kinds().filter(_fits)
		if kinds.is_empty():
			return
		_turn += 1
		var k: String = kinds[_turn % kinds.size()]
		var y := vein_yield(k)
		for i in y:
			Game.add_item(i, y[i], global_position + Vector3.UP * 3.0)
		if not _veins.has(k):
			return
		to = _veins[k].thing.p
	else:
		var target: Dictionary = Game.world.colony.find_resource(global_position, auto_kinds().filter(_fits), def.auto.range)
		if target.is_empty():
			return
		to = target.thing.p
		Game.world.harvest(target, 1.0, false)
	var fx := preload("res://scripts/entities/fx.gd").beam(global_position + Vector3.UP * 2.0, to + Vector3.UP * 1.0, Color(0.5, 1.0, 0.7))
	Game.world.add_child(fx)

func recipe(rid: String) -> Dictionary:
	for r in Data.recipes.get(station(), []):
		if r.id == rid:
			return r
	return {}

func _recipe_time(rid: String) -> float:
	return recipe(rid).get("time", 5.0)

## Encola una receta (cobra la entrada al encolar).
func enqueue(rid: String) -> bool:
	var r := recipe(rid)
	if r.is_empty():
		return false
	if r.has("upgrade") and not r.get("repeatable", false) and (Game.has_upgrade(r.upgrade) or rid in queue):
		return false
	if not Game.take_items(r.get("in", {})):
		return false
	queue.append(rid)
	Sfx.play("click", -6.0)
	return true

func _finish_recipe(rid: String) -> void:
	var r := recipe(rid)
	for k in r.get("out", {}):
		Game.add_item(k, int(r.out[k]), global_position + Vector3.UP * 3.0, true)
	if r.has("upgrade"):
		Game.world.on_upgrade(r.upgrade, self)
	Quests.on_event("craft", rid, 1)
	Sfx.play("done", -6.0)
