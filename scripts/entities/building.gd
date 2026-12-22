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
var _t := 0.0
var _beam_t := 0.0
var _spin_axis := Vector3.UP
var _spin_v := 0.0
var _note := ""                # lo que dice de él alguna mecánica
var _note_t := randf() * 0.25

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
		"queue": queue, "progress": progress, "repeat": repeat_recipe, "extra": extra}

func is_interactive() -> bool:
	return def.has("station") or def.has("auto") or def.has("produce") or def.has("modes") or id == "beacon"

# ------------------------------------------------------------------ mejoras A o B
## Mejora elegida («modes» en data/buildings.json) o "".
func mode() -> String:
	return extra.get("mode", "")

## Lo que cambia la mejora elegida: light y speed (alcance de la luz y ritmo) y use (consumo)
## ya se aplican solos; los demás campos los lee quien los necesite.
func mode_value(field: String, default_value: float = 1.0) -> float:
	return def.get("modes", {}).get(mode(), {}).get(field, default_value)

func set_mode(m: String) -> bool:
	var d: Dictionary = def.get("modes", {}).get(m, {})
	if d.is_empty() or m == mode() or not Game.take_items(d.get("cost", {})):
		return false
	extra["mode"] = m
	if light:
		light.omni_range = light_range()
	Sfx.play("unlock", -6.0)
	Events.tutorial_event.emit("mode:%s:%s" % [id, m])
	return true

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
		p += def.solar * maxf(Clock.solar_factor(), Game.world.systems.add("sun", self)) * Game.world.systems.mult("solar", self)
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
	return true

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
	if _note_t <= 0.0:
		_note_t = 0.25
		_note = Game.world.systems.building_status(self)
	var s := ""
	if not connected and needs_grid():
		s = "⚡?"
	elif def.get("power", 0.0) < 0.0 and efficiency < 0.5:
		s = "⚡"
	elif _note != "":
		s = _note
	elif queue.size() > 0:
		s = "%d%%" % int(progress * 100.0 / maxf(_recipe_time(queue[0]), 0.01))
	status.text = s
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
				var r := recipe(rid)
				if Game.take_items(r.get("in", {})):
					queue.append(rid)
	# Recolector automático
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
			for k in def.produce:
				Game.add_item(k, int(def.produce[k]), global_position + Vector3.UP * 3.0)

## Los cultivos crecen el doble con la luz de OMEGA.
func crop_factor() -> float:
	if id != "greenhouse":
		return 1.0
	return (2.0 if Clock.phase == "pink" else 1.0) * Game.world.systems.mult("crop", self)

func _auto_harvest() -> void:
	var col: Node = Game.world.colony
	var target: Dictionary = col.find_resource(global_position, def.auto.kinds, def.auto.range)
	if target.is_empty():
		return
	var t: Dictionary = target.thing
	if def.auto.get("infinite", false):
		var y: Dictionary = Kinds.get_kind(t.k).get("yield", {})
		for k in y:
			Game.add_item(k, maxi(1, int(y[k]) / 2), global_position + Vector3.UP * 3.0)
	else:
		Game.world.harvest(target, 1.0, false)
	var fx := preload("res://scripts/entities/fx.gd").beam(global_position + Vector3.UP * 2.0, t.p + Vector3.UP * 1.0, Color(0.5, 1.0, 0.7))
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
		Game.add_item(k, int(r.out[k]), global_position + Vector3.UP * 3.0)
	if r.has("upgrade"):
		Game.world.on_upgrade(r.upgrade, self)
	Quests.on_event("craft", rid, 1)
	Sfx.play("done", -6.0)
