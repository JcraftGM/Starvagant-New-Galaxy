extends Node
## Misiones: historia principal por planeta y cadenas personales de cada robot.
## Los objetivos son de "estado" (se comprueban solos: tener ítems, edificios, piezas…)
## o de "evento" (cosechar, fabricar, cazar chispas…).

const STATE_TYPES := ["have", "build", "part", "upgrade", "flag", "robots", "echoes", "planet", "parts_all", "cores"]

## Lo que pide la guía ahora mismo (núcleo, eco…): el escáner lo busca antes que la misión.
var guide_feature := ""

var _t := 0.0

func _process(delta: float) -> void:
	if Game.world == null:
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	_refresh()

func _qs() -> Dictionary:
	return Game.quest_state

## Misiones activas (principal + personales). Devuelve dicts {id, def, owner}.
func active() -> Array:
	var out := []
	var main := current_main()
	if not main.is_empty():
		out.append({"id": main.id, "def": main, "owner": "main"})
	for c in Game.companions:
		var list: Array = Data.quests.get("robots", {}).get(c.id, [])
		var done := int(c.get("missions", 0))
		if done < list.size():
			var q: Dictionary = list[done]
			if Game.has_flag(q.get("requires", "")):
				out.append({"id": q.id, "def": q, "owner": c.id})
	if Game.world:
		out.append_array(Game.world.systems.quests())
	var pin: Dictionary = Game.guide_state.get("pin", {})
	if not pin.is_empty():
		out.insert(1 if not main.is_empty() else 0, {"id": pin.id, "def": pin, "owner": "pin"})
	return out

## Meta que se pone el propio jugador («quiero construir esto»): se sigue como una misión.
func pin(type: String, value: String) -> void:
	var o := {"t": type, "v": value, "n": 1}
	if type == "build":
		o.n = Game.world.colony.count(value) + 1
	unpin()
	Game.guide_state["pin"] = {"id": "pin_" + value, "obj": [o], "virtual": true, "pin": true}
	Events.quest_updated.emit()

func unpin() -> void:
	var old: Dictionary = Game.guide_state.get("pin", {})
	if old.is_empty():
		return
	_qs().progress.erase("%s/0" % old.id)
	Game.guide_state.erase("pin")
	Events.quest_updated.emit()

func title_of(q: Dictionary) -> String:
	if q.has("sys"):
		return q.title
	if q.get("pin", false):
		var o: Dictionary = q.obj[0]
		return tr({"build": "bld_", "upgrade": "up_", "craft": "rec_"}[o.t] + o.v)
	return tr("q_%s_title" % q.id) if not q.get("virtual", false) else tr("q_travel_title")

func current_main() -> Dictionary:
	var done: Array = _qs().done
	for pid in Data.planet_order:
		var list: Array = Data.quests.get("main", {}).get(pid, [])
		for i in list.size():
			var q: Dictionary = list[i]
			if q.id in done or _outgrown(list, i, done):
				continue
			if pid != Game.planet_id and not q.get("any_planet", false):
				return q if q.get("travel_hint", false) else _travel_quest(pid)
			return q
	return {}

## Una misión de aprendizaje («early») se salta sola si ya hay otra posterior completada:
## así las partidas guardadas antes de que existiera no vuelven atrás.
func _outgrown(list: Array, i: int, done: Array) -> bool:
	if not list[i].get("early", false):
		return false
	for j in range(i + 1, list.size()):
		if list[j].id in done:
			return true
	return false

## Primeros pasos: [hechos, total] de las misiones marcadas con «act1».
func act1_progress() -> Array:
	var done: Array = _qs().done
	var list: Array = Data.quests.get("main", {}).get("fronda", [])
	var n := 0
	var total := 0
	for i in list.size():
		if list[i].get("act1", false):
			total += 1
			if list[i].id in done or _outgrown(list, i, done):
				n += 1
	return [n, total]

func is_done(qid: String) -> bool:
	return qid in _qs().done

func _travel_quest(pid: String) -> Dictionary:
	return {"id": "travel_" + pid, "obj": [{"t": "planet", "v": pid, "n": 1}], "virtual": true}

func progress(qid: String, i: int) -> int:
	return int(_qs().progress.get("%s/%d" % [qid, i], 0))

func objective_value(qid: String, i: int, o: Dictionary) -> int:
	var n := int(o.get("n", 1))
	match o.t:
		"have": return mini(Game.count(o.v), n)
		"build":
			if Game.world and Game.world.colony:
				return mini(Game.world.colony.count(o.v), n)
			return 0
		"part": return 1 if o.v in Game.parts_found else 0
		"parts_all": return mini(Game.parts_found.size(), n)
		"upgrade": return 1 if Game.has_upgrade(o.v) else 0
		"flag": return 1 if Game.has_flag(o.v) else 0
		"robots": return mini(Game.companions.size(), n)
		"echoes": return mini(Game.echoes.size(), n)
		"cores": return mini(Game.count("robot_core") + Game.companions.size(), n)
		"planet": return 1 if Game.planet_id == o.v else 0
	var own: int = Game.world.systems.objective_value(o) if Game.world else -1
	return mini(own if own >= 0 else progress(qid, i), n)

func is_complete(q: Dictionary) -> bool:
	var objs: Array = q.get("obj", [])
	for i in objs.size():
		if objective_value(q.id, i, objs[i]) < int(objs[i].get("n", 1)):
			return false
	return true

func on_event(type: String, value: String, amount: int) -> void:
	Events.tutorial_event.emit("%s:%s" % [type, value])
	for a in active():
		var q: Dictionary = a.def
		var objs: Array = q.get("obj", [])
		for i in objs.size():
			var o: Dictionary = objs[i]
			if o.t in STATE_TYPES or o.t != type:
				continue
			if o.has("v") and o.v != "" and o.v != value:
				continue
			if o.has("phase") and Clock.phase != o.phase:
				continue
			var key := "%s/%d" % [q.id, i]
			_qs().progress[key] = mini(progress(q.id, i) + amount, int(o.get("n", 1)))
	Events.quest_updated.emit()

func _refresh() -> void:
	var changed := false
	for a in active():
		var q: Dictionary = a.def
		if q.get("pin", false):
			if is_complete(q):
				unpin()
				Sfx.play("done", -4.0)
				Events.toast.emit(tr("toast_pin_done").format({"x": title_of(q)}), Color(1, 0.9, 0.5))
				changed = true
				break
			continue
		if q.has("sys"):      # la lleva y la cierra una mecánica
			if is_complete(q):
				Game.world.systems.quest_done(q)
				changed = true
				break
			continue
		if not _qs().get("started", []).has(q.id):
			if not _qs().has("started"):
				_qs()["started"] = []
			_qs().started.append(q.id)
			_say_lines(q.get("start", []), a.owner)
			changed = true
		if is_complete(q):
			_complete(q, a.owner)
			changed = true
			break
		_assist(q)
	if changed:
		Events.quest_updated.emit()

## Empujón de los primeros pasos: si el objetivo depende de una fase del día que aún queda
## lejos, SOLA regala el material una sola vez para que nadie se quede mirando el reloj.
func _assist(q: Dictionary) -> void:
	var a: Dictionary = q.get("assist", {})
	if a.is_empty() or Game.flags.has("assist_" + q.id):
		return
	var missing := int(a.n) - Game.count(a.item)
	if missing <= 0 or (a.has("recipe") and Game.world.colony.is_queued(a.recipe)):
		return
	var margin: float = a.get("margin_h", 2.0)
	if Clock.phase in a.phases:
		if Clock.hours_left(a.phases) > margin:
			return
	elif Clock.hours_until(a.phases) < margin:
		return
	Game.flags["assist_" + q.id] = true
	_say_lines(a.get("say", []), "main")
	Game.add_item(a.item, missing, Game.world.player.global_position + Vector3.UP * 2.0, true)

func _complete(q: Dictionary, owner: String) -> void:
	if q.get("virtual", false):
		return
	_qs().done.append(q.id)
	var rw: Dictionary = q.get("reward", {})
	for k in rw:
		Game.add_item(k, int(rw[k]), null, true)
	for f in q.get("flags", []):
		Game.set_flag(f)
	if q.has("take"):
		Game.take_items(q.take)
	if owner != "main":
		for c in Game.companions:
			if c.id == owner:
				c["missions"] = int(c.get("missions", 0)) + 1
				var perk: String = q.get("perk", "")
				if perk != "":
					c["perks"] = c.get("perks", []) + [perk]
	Sfx.play("quest_done", -2.0)
	Events.toast.emit(tr("toast_quest_done") + " " + tr("q_%s_title" % q.id), Color(1, 0.9, 0.5))
	# Si el jugador va más rápido que la charla, lo que presentaba esta misión ya sobra.
	Game.world.hud.unsay(q.get("start", []).map(func(l): return tr(l[1])))
	_say_lines(q.get("end", []), owner)

func _say_lines(lines: Array, owner: String) -> void:
	for l in lines:
		var who: String = l[0]
		var name := _speaker_name(who if who != "self" else owner)
		Events.say.emit(name, tr(l[1]))

func _speaker_name(who: String) -> String:
	match who:
		"ai": return Data.game.ai_name
		"riko": return Data.game.protagonist_name
		"main": return Data.game.ai_name
	var r: Dictionary = Data.robots.get(who, {})
	return r.get("name", who.to_upper())

## Para el escáner (F): qué buscar ahora mismo.
func scan_target_kind() -> String:
	if guide_feature != "":
		return guide_feature
	var q := current_main()
	for o in q.get("obj", []):
		if o.t == "part" or o.t == "parts_all":
			return "part"
		if o.t == "cores":
			return "core"
		if o.t == "shards" or (o.t == "have" and o.v == "node_shard"):
			return "shard"
	if Game.planet_id == "fronda" and Game.parts_found.size() < 8:
		return "part"
	return ""

func is_next_part(part: String) -> bool:
	return part == next_part()

## La siguiente pieza sin recuperar, en el orden de la historia. No depende de la misión
## actual: así el escáner siempre señala algo mientras queden piezas.
func next_part() -> String:
	for q in Data.quests.get("main", {}).get("fronda", []):
		for o in q.get("obj", []):
			if o.t == "part" and not o.v in Game.parts_found:
				return o.v
	return ""

func text_for(q: Dictionary) -> Array:
	var lines := []
	var objs: Array = q.get("obj", [])
	for i in objs.size():
		var o: Dictionary = objs[i]
		var v := objective_value(q.id, i, o)
		var n := int(o.get("n", 1))
		lines.append([objective_label(o), v, n])
	return lines

func objective_label(o: Dictionary) -> String:
	var v: String = o.get("v", "")
	match o.t:
		"have", "collect": return tr("obj_have") % tr("item_" + v)
		"build": return tr("obj_build") % tr("bld_" + v)
		"part": return tr("obj_part") % tr("part_" + v)
		"parts_all": return tr("obj_parts_all")
		"upgrade": return tr("obj_upgrade") % tr("up_" + v)
		"craft": return tr("obj_craft") % tr("rec_" + v)
		"harvest": return tr("obj_harvest_" + v) if v != "" else tr("obj_harvest")
		"chispa": return tr("obj_chispa")
		"robots": return tr("obj_robots")
		"echoes": return tr("obj_echoes")
		"cores": return tr("obj_cores")
		"planet": return tr("obj_planet") % tr("planet_" + v)
		"flag": return tr("obj_flag_" + v)
	var own: String = Game.world.systems.objective_label(o) if Game.world else ""
	return own if own != "" else tr("obj_" + o.t)
