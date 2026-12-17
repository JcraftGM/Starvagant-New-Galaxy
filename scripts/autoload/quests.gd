extends Node
## Misiones: historia principal por planeta y cadenas personales de cada robot.
## Los objetivos son de "estado" (se comprueban solos: tener ítems, edificios, piezas…)
## o de "evento" (cosechar, fabricar, cazar chispas…).

const STATE_TYPES := ["have", "build", "part", "upgrade", "flag", "robots", "echoes", "planet", "parts_all", "cores"]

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
	return out

func current_main() -> Dictionary:
	var done: Array = _qs().done
	for pid in Data.planet_order:
		for q in Data.quests.get("main", {}).get(pid, []):
			if not q.id in done:
				if pid != Game.planet_id and not q.get("any_planet", false):
					return q if q.get("travel_hint", false) else _travel_quest(pid)
				return q
	return {}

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
	return mini(progress(qid, i), n)

func is_complete(q: Dictionary) -> bool:
	var objs: Array = q.get("obj", [])
	for i in objs.size():
		if objective_value(q.id, i, objs[i]) < int(objs[i].get("n", 1)):
			return false
	return true

func on_event(type: String, value: String, amount: int) -> void:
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
	if changed:
		Events.quest_updated.emit()

func _complete(q: Dictionary, owner: String) -> void:
	if q.get("virtual", false):
		return
	_qs().done.append(q.id)
	var rw: Dictionary = q.get("reward", {})
	for k in rw:
		Game.add_item(k, int(rw[k]))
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
	var q := current_main()
	for o in q.get("obj", []):
		if o.t == "part" and o.v == part:
			return true
	return false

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
	return o.t
