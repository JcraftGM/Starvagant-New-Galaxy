extends Node3D
## Un sitio que abre el talento de un robot. Todos se abren también a solas, más despacio, con
## material o por menos premio (`solo`, en data/systems/crew.json).
##   buried    caja del Albor medio enterrada, cerca de la llegada: la saca cualquiera
##   rockfall  roca que tapa un alijo del Albor (KOBALT)
##   islet     alijo en un islote; desde la orilla se le lanza un cabo (BRISA)
##   nest      alijo en lo alto de un peñasco (BRISA)
##   roots     puente de raíz a un islote con un jardín que da cosecha cada día (MUSGO)
##   garden    el mismo jardín, dormido, donde no hay agua (MUSGO)
##   machine   máquina uriana: encendida, da luz, carga a RIKO y marca los sitios de alrededor (ÓRBITA)
##   tunnel    atajo con dos bocas tapadas (KOBALT)
##   sparks    nido de chispas sobre un alijo (VIGÍA o LIRA)
## Estado `st`: 0 cerrado, 1 abierto (y por recoger, si guarda un alijo), 2 vacío.

const Fx := preload("res://scripts/entities/fx.gd")
const NEST_H := 5.6           # altura del alijo sobre su peñasco
const SEG := 3.6              # largo de cada tramo del puente de raíz
const REACH := 2.0

var key := ""
var kind := ""
var mem: Dictionary           # lo que recuerda la partida (crew.here.spots[key])
var def: Dictionary           # sus números
var crew: GameSystem
var at := Vector2.ZERO
var shore := Vector2.INF      # la otra punta: orilla, u otra boca del túnel
var _parts := {}              # nombre -> nodo
var _light: OmniLight3D
var _orbs: Array = []
var _t := randf() * 10.0
var _sting := 0.0
var _hits := 0
var _pulse_was := 0.0
var _shake := 0.0

func _ready() -> void:
	name = "Spot_" + key.replace(":", "_").replace("/", "_")
	if mem.has("sx"):
		shore = Vector2(mem.sx, mem.sz)
	global_position = crew.ground(at)
	match kind:
		"buried":
			_put("cache", "crew_cache", _look(at))
			_put("rock", "crew_buried", _look(at))
			_solid(at, 1.3)
		"rockfall":
			_put("cache", "crew_cache", _look(at))
			_put("rock", "crew_boulder", _look(at) + 0.6)
			_put("rubble", "crew_rubble", _look(at))
			_solid(at, 2.3)
		"islet":
			_put("cache", "crew_cache", _look(at))
			_put("post", "crew_mooring", _face(shore, at), crew.ground(shore))
			_solid(at, 0.9)
			_solid(shore, 0.35)
		"nest":
			_put("perch", "crew_perch", _look(at))
			_put("cache", "crew_cache", _look(at), global_position + Vector3.UP * NEST_H)
			_solid(at, 2.0)
		"roots", "garden":
			_put("sleep", "crew_garden_sleep", _look(at))
			_put("awake", "crew_garden_awake", _look(at))
			_solid(at, 1.3)
			if kind == "roots":
				_put("stump", "crew_stump", _face(shore, at), crew.ground(shore))
				_bridge()
		"machine":
			_put("base", "crew_machine", _look(at))
			_put("glow", "crew_machine_glow", _look(at))
			_solid(at, 1.7)
			_light = OmniLight3D.new()
			_light.light_color = Color("9fe8ff")
			_light.omni_range = def.light
			_light.position.y = 4.4
			_light.light_energy = 0.0
			add_child(_light)
		"tunnel":
			for i in 2:
				var p := at if i == 0 else shore
				_put("mouth%d" % i, "crew_tunnel", _look(p), crew.ground(p))
				_put("plug%d" % i, "crew_boulder", _look(p) + 0.4, crew.ground(p) + _front(p) * 1.5)
				(_parts["plug%d" % i] as Node3D).scale = Vector3.ONE * 0.8
				_solid(p, 2.6)
		"sparks":
			_put("cache", "crew_cache", _look(at))
			_put("hive", "crew_hive", _look(at))
			_solid(at, 1.2)
			for i in int(def.swarm):
				var o := MeshInstance3D.new()
				o.mesh = Models.mesh("creature_chispa", Color(crew.world.cfg.get("hazard_tint", "#ffffff")))
				o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(o)
				_orbs.append(o)
			_light = OmniLight3D.new()
			_light.light_color = Color(crew.world.cfg.get("hazard_tint", "#7af7ff"))
			_light.omni_range = 7.0
			_light.position.y = 2.0
			add_child(_light)
	_dress(false)

## Los sitios miran a la cámara inicial, con un poco de azar.
func _look(p: Vector2) -> float:
	return -PI * 0.25 + (fmod(absf(p.x * 7.3 + p.y * 3.1), 1.0) - 0.5) * 0.7

func _front(p: Vector2) -> Vector3:
	return Vector3(1, 0, 0).rotated(Vector3.UP, _look(p))

func _face(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(-d.y, d.x)

func _put(part: String, model: String, yaw: float, where: Vector3 = Vector3.INF) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Models.mesh(model)
	m.visibility_range_end = 190.0
	add_child(m)
	m.global_position = where if where != Vector3.INF else global_position
	m.rotation.y = yaw
	_parts[part] = m

func _solid(p: Vector2, r: float) -> void:
	crew.world.solids.append(Vector3(p.x, p.y, r))

func _unsolid(p: Vector2) -> void:
	crew.world.solids = crew.world.solids.filter(func(s): return Vector2(s.x, s.y).distance_to(p) > 0.1)

# ------------------------------------------------------------------ el puente de raíz
var _segs: Array = []
var _ends: Array = []

func _bridge() -> void:
	var gen: PlanetGen = crew.world.gen
	var dir := (at - shore).normalized()
	# Del borde seco de la orilla al borde seco del islote.
	var a := shore
	var b := at
	var l := shore.distance_to(at)
	var t := 0.0
	while t < l and gen.height((shore + dir * t).x, (shore + dir * t).y) > gen.water + 0.35:
		t += 0.5
	a = shore + dir * maxf(t - 1.5, 0.0)
	t = l
	while t > 0.0 and gen.height((shore + dir * t).x, (shore + dir * t).y) > gen.water + 0.35:
		t -= 0.5
	b = shore + dir * minf(t + 1.5, l)
	_ends = [crew.ground(a, 0.1), crew.ground(b, 0.1)]
	var n := maxi(2, int(ceil(a.distance_to(b) / SEG)))
	for i in n:
		var m := MeshInstance3D.new()
		m.mesh = Models.mesh("crew_roots_seg")
		add_child(m)
		var p0 := _deck((i + 0.0) / n)
		var p1 := _deck((i + 1.0) / n)
		m.global_position = (p0 + p1) * 0.5
		var d := p1 - p0
		m.basis = Basis(Vector3.UP, atan2(-d.z, d.x)) * Basis(Vector3.BACK, asin(clampf(d.y / maxf(d.length(), 0.01), -1.0, 1.0)))
		m.basis = m.basis * Basis.from_scale(Vector3(d.length() / SEG * 1.06, 1.0, 1.0 if i % 2 == 0 else -1.0))
		_segs.append(m)

func _arc() -> float:
	return clampf(_ends[0].distance_to(_ends[1]) * 0.05, 0.5, 1.4)

func _deck(k: float) -> Vector3:
	return _ends[0].lerp(_ends[1], k) + Vector3.UP * _arc() * 4.0 * k * (1.0 - k)

# ------------------------------------------------------------------ estado
func seen() -> bool:
	return mem.get("seen", false)

func see() -> void:
	mem["seen"] = true

## ¿Queda algo que pueda hacer un robot aquí?
func wants_robot() -> bool:
	return int(mem.st) == 0

## ¿Queda algo por hacer? (en el mapa, con color)
func pending() -> bool:
	return int(mem.st) == 0 or int(mem.st) == 1 and (def.get("cache", false) or _ripe())

func fits(rid: String) -> bool:
	return rid in def.robots or "*" in def.robots

func points() -> Array:
	return [at] if shore == Vector2.INF else [at, shore]

func height() -> float:
	return NEST_H if kind == "nest" else 0.8

## Dónde se pone un robot para usar aquí su talento.
func stand(rid: String) -> Vector3:
	var from := robot_at(rid)
	var p := at
	var r := 2.9
	match kind:
		"islet": r = 1.7
		"roots":
			p = shore
			r = 1.6
			from = crew.ground(shore + (shore - at))
		"tunnel":
			if shore.distance_to(Vector2(from.x, from.z)) < at.distance_to(Vector2(from.x, from.z)):
				p = shore
			return crew.ground(p) + _front(p) * 4.0
		"sparks": r = 3.4
		"nest": r = 2.7
		"buried": r = 2.3
	var out := Vector2(from.x, from.z) - p
	return crew.ground(p + (out.normalized() if out.length() > 0.5 else Vector2.RIGHT) * r)

func robot_at(rid: String) -> Vector3:
	var n: Node = crew.robot(rid)
	return n.global_position if n != null else crew.world.player.global_position

func pose(rid: String) -> String:
	match rid:
		"kobalt": return "picar"
		"brisa": return "salto_aire"
		"lira": return "gesto_jarras"
		"vigia": return "pose_apoyado"
	return "pose_trabajando"

## Metros desde un punto hasta el borde de lo que se toca aquí.
func edge(p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var r: float = {"buried": 1.3, "rockfall": 2.3, "nest": 2.0, "roots": 1.3, "garden": 1.3, "machine": 1.7, "tunnel": 2.6, "sparks": 1.2}.get(kind, 0.9)
	var d := q.distance_to(at) - r
	if shore != Vector2.INF:
		d = minf(d, q.distance_to(shore) - (2.6 if kind == "tunnel" else 0.5))
	return d

func lights(p: Vector3) -> bool:
	return kind == "machine" and int(mem.st) > 0 and Vector2(p.x, p.z).distance_to(at) < def.light

func _ripe() -> bool:
	return def.has("every") and Game.abs_hours() >= float(mem.get("at", 0.0))

# ------------------------------------------------------------------ tecla E
## Desde dónde se toca: el centro o la otra punta.
func _spot_for(p: Vector3) -> Vector2:
	if kind == "islet" and int(mem.st) == 0 or kind == "roots" and int(mem.st) == 0:
		return shore
	if kind == "tunnel" and Vector2(p.x, p.z).distance_to(shore) < Vector2(p.x, p.z).distance_to(at):
		return shore
	return at

func action(pos: Vector3) -> Dictionary:
	var p := _spot_for(pos)
	var r: float = 0.5 if p == shore and kind != "tunnel" else maxf({"rockfall": 2.3, "nest": 2.0, "machine": 1.7, "tunnel": 2.6}.get(kind, 1.2), 0.5)
	if kind in ["rockfall", "buried"] and int(mem.st) == 1:
		r = 0.9
	var d := Vector2(pos.x, pos.z).distance_to(p) - r
	if d > REACH:
		return {}
	var a := {"dist": maxf(d, 0.0), "pos": crew.ground(p, 1.0)}
	match int(mem.st):
		0:
			var who := _helper()
			if who != "":
				return a.merged({"text": tr("crew_ask").format({"n": Data.robots[who].name}), "extra": tr("crew_do_" + kind), "act": func(): crew.send_to_spot(who, self), "anim": "saludo"})
			if kind == "sparks":
				return a.merged({"text": tr("crew_do_sparks"), "no": tr("crew_no_sparks").format({"n": int(def.solo.pulses) - _hits}), "act": func(): pass,
					"extra": _better()})
			var cost: Dictionary = def.solo.get("cost", {})
			var no := ""
			if not Game.has_items(cost):
				no = tr("crew_need") + " " + UiTheme.cost_text(cost)
			elif Game.battery < def.solo.energy:
				no = tr("toast_no_energy")
			return a.merged({"text": tr("crew_do_" + kind), "extra": _better(), "no": no, "hold": def.solo.hold, "during": _solo_tick,
				"act": func():
					if Game.take_items(cost):
						Game.use_energy(def.solo.energy)
						done_by("riko"), "anim": "interactuar"})
		1:
			if def.get("cache", false):
				return a.merged({"text": tr("crew_open_cache"), "hold": 1.2, "act": func(): give(float(mem.get("share", 1.0)), crew.world.player.global_position), "anim": "recoger"})
			if kind == "tunnel":
				return a.merged({"text": tr("crew_cross"), "hold": def.cross, "act": _cross.bind(p), "anim": "interactuar"})
			if def.has("every"):
				if _ripe():
					return a.merged({"text": tr("crew_pick_garden"), "hold": 1.4, "act": _gather, "anim": "recoger"})
				return a.merged({"text": tr("crew_garden_rest"), "no": tr("crew_garden_wait").format({"h": int(ceil(float(mem.at) - Game.abs_hours()))}), "act": func(): pass})
	return {}

## Un robot de los que van con RIKO que sepa hacer esto, o "".
func _helper() -> String:
	for rid in crew.party():
		if fits(rid) and crew.job(rid).o != "spot":
			return rid
	return ""

## A quién convendría traer. Mientras no se conozca a nadie así, no se dice su nombre.
func _better() -> String:
	if "*" in def.robots:
		return tr("crew_better_all")
	for rid in def.robots:
		if not Game.companion(rid).is_empty():
			return tr("crew_better").format({"n": Data.robots[rid].name})
	return tr("crew_better_any")

func _solo_tick(delta: float, k: float) -> void:
	working(k, delta)

# ------------------------------------------------------------------ abrirlo
## Mientras se trabaja aquí (0..1): polvo, chispas, temblor.
func working(k: float, delta: float) -> void:
	_shake -= delta
	if _shake > 0.0:
		return
	_shake = 0.55
	match kind:
		"rockfall", "tunnel", "buried":
			Sfx.play("harvest_stone", -8.0, randf_range(0.7, 0.9))
			var p := global_position if kind != "tunnel" else crew.ground(_spot_for(crew.world.player.global_position))
			crew.world.add_child(Fx.burst(p + Vector3(randf_range(-1, 1), 1.2, randf_range(-1, 1)), Color("b8a890"), 14))
		"roots":
			Sfx.play("harvest_soft", -8.0, 0.8)
			for i in _segs.size():
				if k * _segs.size() > i and not _segs[i].visible:
					_grow(_segs[i])
		"garden":
			Sfx.play("harvest_soft", -8.0, 0.8)
			crew.world.add_child(Fx.burst(global_position + Vector3.UP * 0.6, Color("8dff9a"), 10))
		"machine":
			Sfx.play("zap", -14.0, randf_range(1.1, 1.4))
			crew.world.add_child(Fx.burst(global_position + Vector3.UP * 2.4, Color("9fe8ff"), 8))
		"sparks":
			crew.world.add_child(Fx.ring(global_position + Vector3.UP, _light.light_color, 4.0))

func _grow(m: MeshInstance3D) -> void:
	m.visible = true
	var full := m.scale
	m.scale = full * 0.05
	m.create_tween().tween_property(m, "scale", full, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Abierto. Devuelve true si quien lo ha hecho tiene que traer el alijo (BRISA).
func done_by(rid: String) -> bool:
	var alone := rid == "riko"
	mem["by"] = rid
	mem["share"] = float(def.solo.get("share", 1.0)) if alone else 1.0
	see()
	var fetch := kind in ["islet", "nest"]
	mem["st"] = 2 if fetch else 1
	match kind:
		"rockfall", "buried":
			Sfx.play("harvest_stone", 0.0, 0.6)
			crew.world.camera_rig.shake = 0.6 if kind == "rockfall" else 0.2
			crew.world.add_child(Fx.burst(global_position + Vector3.UP * 1.5, Color("b8a890"), 40))
		"tunnel":
			Sfx.play("harvest_stone", 0.0, 0.5)
			crew.world.camera_rig.shake = 0.8
			for p in points():
				crew.world.add_child(Fx.burst(crew.ground(p, 1.5), Color("b8a890"), 40))
			Events.toast.emit(tr("crew_tunnel_open"), Color("ffb066"))
		"machine":
			Sfx.play("unlock", -3.0)
			crew.world.add_child(Fx.ring(global_position + Vector3.UP, Color("9fe8ff"), def.light))
			var n := 0
			for s in crew.spots.list:
				if not s.seen() and s.at.distance_to(at) < def.marks:
					s.see()
					n += 1
			Events.toast.emit(tr("crew_machine_on").format({"n": n}), Color("9fe8ff"))
		"roots", "garden":
			Sfx.play("unlock", -5.0)
			crew.world.add_child(Fx.ring(global_position + Vector3.UP * 0.5, Color("8dff9a"), 5.0))
		"sparks":
			Sfx.play("pulse", -6.0)
	_dress(true)
	if fetch and alone:
		give(float(mem.share), crew.world.player.global_position)
	Game.note("spot", {"kind": kind, "by": rid})
	Events.tutorial_event.emit("crew_spot:" + kind)
	return fetch and not alone

## El botín, entero o en parte según quién lo abrió.
func give(share: float, where: Vector3) -> void:
	mem["st"] = 2
	var loot: Dictionary = crew.cfg.loot[crew.world.planet_id]
	for id in loot:
		var n := int(round(float(loot[id]) * share))
		if n > 0:
			Game.add_item(id, n, where + Vector3.UP * 2.0)
	Sfx.play("done", -4.0)
	_dress(true)

func _gather() -> void:
	var y: Dictionary = crew.cfg.harvest[crew.world.planet_id]
	for id in y:
		Game.add_item(id, int(y[id]), global_position + Vector3.UP * 1.5)
	mem["at"] = Game.abs_hours() + def.every
	Sfx.play("pop", -4.0)

## Sale por la otra boca, con quien vaya con él.
func _cross(from: Vector2) -> void:
	var to := shore if from == at else at
	var out := crew.ground(to) + _front(to) * 4.2
	Sfx.play("ui_open", -6.0, 0.6)
	crew.world._move_player(out)
	for rid in crew.party():
		if crew.job(rid).o == "follow":
			crew._beside(crew.robot(rid))

# ------------------------------------------------------------------ cómo se ve
func _show(part: String, on: bool) -> void:
	if _parts.has(part):
		_parts[part].visible = on

func _dress(live: bool) -> void:
	var st := int(mem.st)
	match kind:
		"rockfall", "buried":
			_show("rock", st == 0)
			_show("rubble", st > 0)
			_show("cache", st > 0)
			if st > 0:
				_unsolid(at)
				_solid(at, 0.9)
		"tunnel":
			for i in 2:
				_show("plug%d" % i, st == 0)
		"roots", "garden":
			_show("sleep", st == 0)
			_show("awake", st > 0)
			if kind == "roots":
				for m in _segs:
					if st > 0 and live and not m.visible:
						_grow(m)
					else:
						m.visible = st > 0
				if st > 0:
					crew.world.decks.append({"a": _ends[0], "b": _ends[1], "w": 2.3, "arc": _arc()})
		"machine":
			_show("glow", st > 0)
		"sparks":
			_show("hive", st == 0)
			for o in _orbs:
				o.visible = st == 0
	if _parts.has("cache") and st == 2:
		(_parts.cache as MeshInstance3D).mesh = Models.mesh("crew_cache_open")

func tick(delta: float, riko: Vector3) -> void:
	_t += delta
	var d := Vector2(riko.x, riko.z).distance_to(at)
	if kind == "machine":
		var on := int(mem.st) > 0
		_light.light_energy = lerpf(_light.light_energy, 2.2 if on else 0.0, 1.0 - exp(-delta * 2.0))
		if on:
			_parts.glow.rotation.y += delta * 0.4
			if d < 4.6:
				Game.charge(delta * def.charge)
	elif kind == "sparks":
		_swarm(delta, d)
	elif int(mem.st) > 0 and _parts.has("awake"):
		var k := 1.0 if _ripe() else 0.72
		_parts.awake.scale = _parts.awake.scale.lerp(Vector3.ONE * k, 1.0 - exp(-delta * 2.0))

## Las chispas del nido pican a quien se arrima. Tres pulsos las espantan; la luz de VIGÍA o la
## canción de LIRA, sin gastar nada.
func _swarm(delta: float, d: float) -> void:
	var on := int(mem.st) == 0
	_light.light_energy = (1.2 + 0.4 * sin(_t * 9.0)) if on else 0.0
	if not on:
		return
	var close: bool = d < def.sting_range
	for i in _orbs.size():
		var a := _t * (1.6 if close else 0.8) + i * TAU / _orbs.size()
		var r := 1.7 + 0.5 * sin(_t * 1.7 + i)
		_orbs[i].position = Vector3(cos(a) * r, 1.6 + 0.6 * sin(_t * 2.1 + i * 2.0), sin(a) * r)
		_orbs[i].rotation.y = -a - PI * 0.5
	# Un pulso de RIKO cerca cuenta: se nota porque vuelve a empezar su espera.
	var cd: float = crew.world.player._pulse_cd
	if cd > _pulse_was and d < 8.5:
		_hits += 1
		crew.world.add_child(Fx.burst(global_position + Vector3.UP * 1.8, _light.light_color, 18))
		if _hits >= int(def.solo.pulses):
			done_by("riko")
	_pulse_was = cd
	_sting -= delta
	if close and _sting <= 0.0 and int(mem.st) == 0:
		_sting = def.sting_every
		var guard: bool = crew.with_riko("vigia", 14.0) or crew.with_riko("lira", 14.0)
		if not guard and Game.use_energy(def.sting):
			Sfx.play("zap", -6.0)
			crew.world.add_child(Fx.beam(_orbs[0].global_position, crew.world.player.global_position + Vector3.UP * 1.2, _light.light_color))
