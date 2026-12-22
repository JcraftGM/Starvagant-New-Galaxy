extends GameSystem
## La canción de las ocho voces (propuesta 8). Cada eco es una frase. Pasado el enjambre, RIKO se
## sienta junto a la baliza, elige cuatro y decide quién toca cada una: la mezcla suena al momento
## y deja un regalo para el día siguiente. Ninguna mezcla está mal y nadie obliga a cantar.
##
## Una mezcla es una lista de `slots` huecos: {"p": "fronda_1", "v": ["brisa", "musgo"]}. Con "v"
## vacío la silba RIKO. Las especiales («planet:fronda», «color:blue», «pair:brisa+musgo»,
## «eight») no se anuncian: se descubren cantando y quedan apuntadas en el cuaderno.
##
## La música la toca song_player.gd, la escena la mueve song_stage.gd y se compone en
## scripts/ui/song_panel.gd. Aquí están las reglas. Más: docs/mecanicas/song.md.

const PLANETS := ["fronda", "ceniza", "nacar", "umbra"]
const COLORS := ["blue", "mixed", "pink", "night"]
const VOICES := ["brisa", "kobalt", "pixel", "orbita", "musgo", "chatarra", "vigia", "lira"]
const TINT := {"blue": Color("6fa8ff"), "mixed": Color("c08cff"), "pink": Color("ff8ad0"), "night": Color("4fd8c8")}
const AWAY := ["pilot", "route"]       # encargos que se los llevan a otro planeta
const REACH := 1.9                     # a cuánto de la piedra se puede sentar RIKO

var player: SongPlayer
var stage: SongStage
var stone: Node3D
var _light: OmniLight3D
var _row: HBoxContainer
var _row_label: Label
var _row_for := ""
var _spot := Vector3.INF
var _built := -1                       # edificios que había al elegir el sitio
var _slow := 0.0
var _phrases := {}                     # id -> frase
var _t := 0.0

func provides() -> Array:
	return ["harvest", "solar", "crop", "night_waves", "mixed_seconds"]

func setup() -> void:
	for p in cfg.phrases:
		_phrases[p.id] = p
	# Si se cerró el juego a mitad de una canción, nadie se queda esperando junto a la baliza.
	for c in Game.companions:
		if c.get("duty", "") == "song":
			c["duty"] = ""
	player = SongPlayer.new()
	player.name = "SongPlayer"
	add_child(player)
	_make_stone()
	_make_row()
	Events.tutorial_event.connect(_on_event)

func _exit_tree() -> void:
	Sfx.hush(false, 0.3)

func tick(delta: float) -> void:
	_t += delta
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.5
		_place_stone()
		_update_row()
	if stone.visible and stage == null:
		# La piedra respira; cuando se puede cantar, respira más fuerte.
		var on := 1.0 if ready_to_sing() else 0.25
		_light.light_energy = lerpf(_light.light_energy, on * (1.6 + 0.7 * sin(_t * 1.9)), 1.0 - exp(-delta * 2.0))

# ------------------------------------------------------------------ frases y voces
func phrase(pid: String) -> Dictionary:
	return _phrases.get(pid, {})

func planet_of(pid: String) -> String:
	return pid.get_slice("_", 0)

func knows(pid: String) -> bool:
	return _phrases.has(pid) and "echo_" + pid in Game.echoes

## Frases que se han oído, en el orden de los planetas.
func known() -> Array:
	return cfg.phrases.map(func(p): return p.id).filter(knows)

func phrase_name(pid: String) -> String:
	return tr("song_" + pid)

## Robots que pueden tocar esta noche (los que llevan una nave están lejos).
func band() -> Array:
	return VOICES.filter(func(v):
		var c := Game.companion(v)
		return not c.is_empty() and not c.get("duty", "") in AWAY)

## Parejas que se llevan bien. Las decide la tripulación (crew.json); si esa parte no está, las de
## aquí.
func pairs() -> Array:
	var p: Array = Data.system("crew").get("pairs", [])
	return p if not p.is_empty() else cfg.pairs

static func pair_id(p: Array) -> String:
	return "pair:%s+%s" % [p[0], p[1]]

static func singers(mix: Array) -> Array:
	var out := []
	for s in mix:
		if s.get("p", "") != "":
			out.append_array(s.v)
	return out

func blank() -> Array:
	var out := []
	for i in int(cfg.slots):
		out.append({"p": "", "v": []})
	return out

func complete(mix: Array) -> bool:
	return mix.size() == int(cfg.slots) and mix.all(func(s): return s.get("p", "") != "")

## La última mezcla que se tocó, sin lo que hoy no se puede (un robot de viaje).
func last_mix() -> Array:
	return usable(state.get("last", []))

func usable(mix: Array) -> Array:
	var out := blank()
	var here_now := band()
	for i in mini(mix.size(), out.size()):
		if knows(mix[i].get("p", "")):
			out[i].p = mix[i].p
			out[i].v = Array(mix[i].v).filter(func(v): return v in here_now)
	return out

func random_mix() -> Array:
	var out := blank()
	var pool := known()
	pool.shuffle()
	var who := band()
	who.shuffle()
	for i in mini(out.size(), pool.size()):
		out[i].p = pool[i]
		if not who.is_empty() and randf() < 0.85:
			out[i].v = [who.pop_back()]
	# Con más de cuatro robots, algunas frases van a dos voces.
	for i in out.size():
		if out[i].v.size() == 1 and who.size() > 0 and randf() < 0.6:
			out[i].v.append(who.pop_back())
	return out

# ------------------------------------------------------------------ mezclas especiales
## Todas las páginas del cuaderno, en orden.
func book() -> Array:
	var out := []
	for p in PLANETS:
		out.append("planet:" + p)
	for c in COLORS:
		out.append("color:" + c)
	for p in pairs():
		out.append(pair_id(p))
	out.append("eight")
	return out

## Mezclas especiales que cumple esta composición (pueden ser varias a la vez).
func mixes_of(mix: Array) -> Array:
	if not complete(mix):
		return []
	var out := []
	var first: Dictionary = phrase(mix[0].p)
	if mix.all(func(s): return planet_of(s.p) == planet_of(mix[0].p)):
		out.append("planet:" + planet_of(mix[0].p))
	if mix.all(func(s): return phrase(s.p).color == first.color):
		out.append("color:" + first.color)
	var who := singers(mix)
	for p in pairs():
		if p[0] in who and p[1] in who:
			out.append(pair_id(p))
	if VOICES.all(func(v): return v in who):
		out.append("eight")
	return out

func found(mid: String) -> bool:
	return state.get("found", {}).has(mid)

func mix_title(mid: String) -> String:
	var k := mid.get_slice(":", 0)
	var x := mid.get_slice(":", 1)
	match k:
		"planet": return tr("song_mix_planet").format({"p": tr("planet_" + x)})
		"color": return tr("song_mix_color").format({"c": tr("phase_" + x)})
		"pair": return "%s + %s" % [robot_name(x.get_slice("+", 0)), robot_name(x.get_slice("+", 1))]
	return tr("song_mix_eight")

func mix_effect(mid: String) -> String:
	var k := mid.get_slice(":", 0)
	var x := mid.get_slice(":", 1)
	match k:
		"planet": return tr("song_fx_harvest").format({"n": _pct(cfg.harvest), "p": tr("planet_" + x)})
		"pair": return tr("song_fx_pair").format({"n": int(cfg.pair_mood)})
		"color":
			match x:
				"blue": return tr("song_fx_blue").format({"n": _pct(cfg.solar)})
				"pink": return tr("song_fx_pink").format({"n": _pct(cfg.crop)})
				"mixed": return tr("song_fx_mixed").format({"n": int(cfg.mixed_seconds)})
				"night": return tr("song_fx_night").format({"n": absi(int(cfg.night_waves))})
	return tr("song_fx_eight")

func mix_color(mid: String) -> Color:
	var x := mid.get_slice(":", 1)
	match mid.get_slice(":", 0):
		"planet": return Color(Data.planets.get(x, {}).get("color", "#8dff9a"))
		"color": return TINT[x]
		"pair": return UiTheme.PINK
	return UiTheme.GOLD

static func _pct(m: float) -> int:
	return int(round((m - 1.0) * 100.0))

static func robot_name(rid: String) -> String:
	return Data.robots.get(rid, {}).get("name", rid.to_upper())

# ------------------------------------------------------------------ el regalo del día siguiente
## Mezclas cuyo efecto vale hoy.
func gift() -> Array:
	var g: Dictionary = state.get("gift", {})
	return g.mixes if int(g.get("day", -1)) == Clock.day else []

func mult(what: String, _who: Variant) -> float:
	match what:
		"harvest": return float(cfg.harvest) if "planet:" + world.planet_id in gift() else 1.0
		"solar": return float(cfg.solar) if "color:blue" in gift() else 1.0
		"crop": return float(cfg.crop) if "color:pink" in gift() else 1.0
	return 1.0

func add(what: String, _who: Variant) -> float:
	match what:
		"night_waves": return float(cfg.night_waves) if "color:night" in gift() else 0.0
		"mixed_seconds": return float(cfg.mixed_seconds) if "color:mixed" in gift() else 0.0
	return 0.0

# ------------------------------------------------------------------ cuándo se canta
func enough() -> bool:
	return known().size() >= int(cfg.need)

func sung_tonight() -> bool:
	return int(state.get("sung", -1)) == Clock.day

## ¿Ha pasado ya el enjambre? Lo dice el cielo; si esa mecánica no está, basta con esperar un rato.
func swarm_over() -> bool:
	var sky := world.systems.get_system("sky") as GameSystem
	if sky != null and sky.has_method("swarm_over"):
		return sky.call("swarm_over")
	return Clock.phase_progress() * (float(_night().end) - float(_night().start)) >= float(cfg.wait_h)

func _night() -> Dictionary:
	for p in Clock.phases:
		if p.id == "night":
			return p
	return {"start": 17.0, "end": 23.0}

## Por qué no se puede cantar ahora, ya traducido, o "".
func why_not() -> String:
	if not enough():
		return tr("song_need").format({"n": int(cfg.need), "m": known().size()})
	if not Clock.is_night():
		return tr("song_wait_night")
	if sung_tonight():
		return tr("song_done_tonight")
	if not swarm_over():
		return tr("song_wait_swarm")
	return ""

func ready_to_sing() -> bool:
	return why_not() == ""

## Canta: deja el regalo y monta la escena. `night` es el día en que se sentó RIKO, por si la
## medianoche llega mientras elige.
func sing(mix: Array, night: int = Clock.day) -> void:
	if not complete(mix) or stage != null:
		return
	var got := mixes_of(mix)
	var book_now: Dictionary = state.get_or_add("found", {})
	var fresh := got.filter(func(m): return not book_now.has(m))
	for m in got:
		book_now[m] = mix.duplicate(true)
	state["last"] = mix.duplicate(true)
	state["sung"] = night
	state["count"] = int(state.get("count", 0)) + 1
	state["gift"] = {"day": night + 1, "mixes": got}
	if "eight" in got:
		state["final"] = mix.duplicate(true)
	for v in singers(mix):
		_cheer(v, float(cfg.mood))
	for p in pairs():
		if pair_id(p) in got:
			_cheer(p[0], float(cfg.pair_mood))
			_cheer(p[1], float(cfg.pair_mood))
	_row_for = "?"
	stage = SongStage.new()
	stage.setup(self, mix, "eight" in got)
	world.add_child(stage)
	stage.done.connect(_after.bind(mix, got, fresh))

func _cheer(rid: String, n: float) -> void:
	var c := Game.companion(rid)
	if not c.is_empty():
		c["mood"] = clampf(float(c.get("mood", 70.0)) + n, 0.0, 100.0)

func _after(mix: Array, got: Array, fresh: Array) -> void:
	stage = null
	_place_stone()
	var first := int(state.count) == 1
	for m in fresh:
		Events.toast.emit("%s: %s" % [mix_title(m), mix_effect(m)], UiTheme.readable(mix_color(m)))
	if not fresh.is_empty():
		Sfx.play("unlock", -4.0)
	if "eight" in fresh:
		Events.say.emit(Data.game.ai_name, tr("say_song_eight"))
	elif first:
		Events.say.emit(Data.game.ai_name, tr("say_song_first" if fresh.is_empty() else "say_song_page"))
	elif not fresh.is_empty() and state.found.size() == fresh.size():
		Events.say.emit(Data.game.ai_name, tr("say_song_page"))
	Game.note("song", {"voices": singers(mix), "phrases": mix.map(func(s): return s.p), "mixes": got, "new": fresh})
	Events.tutorial_event.emit("song:sung")
	if not fresh.is_empty():
		Events.tutorial_event.emit("song:new")
	_update_row()

## Al oír un eco nuevo suena su frase, con la voz de la piedra que la guardaba.
func _on_event(kind: String) -> void:
	if not kind.begins_with("echo") or Game.echoes.is_empty() or stage != null:
		return
	var pid: String = Game.echoes.back().trim_prefix("echo_")
	if not _phrases.has(pid):
		return
	Sfx.hush(true, 0.4)
	player.solo("echo", pid, 2.0)
	Events.toast.emit(tr("song_new_phrase").format({"n": phrase_name(pid)}), TINT[phrase(pid).color])
	get_tree().create_timer(player.spin + 0.6, false).timeout.connect(func():
		if stage == null and world.hud.window_kind() != "song_panel":
			Sfx.hush(false, 2.0))

# ------------------------------------------------------------------ la piedra del canto
func _make_stone() -> void:
	stone = Node3D.new()
	stone.name = "SingingStone"
	add_child(stone)
	var m := MeshInstance3D.new()
	m.mesh = Models.mesh("song_stone")
	stone.add_child(m)
	_light = OmniLight3D.new()
	_light.light_color = Color("c79cff")
	_light.omni_range = 4.5
	_light.light_energy = 0.0
	_light.position.y = 1.1
	stone.add_child(_light)
	stone.visible = false

func stone_pos() -> Vector3:
	return stone.global_position

## Lo que ocupa sitio cerca de la baliza: edificios, piezas de la nave sin recoger y zonas de otras
## mecánicas. Cada uno es (x, z, radio que se ve).
func in_the_way() -> Array:
	var out := []
	for o in world.colony.buildings:
		var size: float = o.mesh_inst.mesh.get_aabb().size.x * 0.5 if o.mesh_inst else 0.0
		out.append(Vector3(o.global_position.x, o.global_position.z, maxf(o.radius, size)))
	for f in world.features:
		if f.kind == "part" and not Game.planet_state().harvested.has(f.id):
			out.append(Vector3(f.pos.x, f.pos.y, f.clear))
	for e in world.sites:
		out.append(Vector3(e.pos.x, e.pos.y, e.r))
	return out

## Sitio libre junto a la baliza, del lado de la cámara para que no la tape. Se vuelve a buscar
## cuando se construye algo.
func _place_stone() -> void:
	if stage != null:
		return
	var b: Node = world.colony.find_one("beacon")
	stone.visible = b != null and enough()
	if b == null:
		return
	var full := in_the_way()
	var n := full.size()
	if n == _built and _spot != Vector3.INF:
		stone.global_position = _spot
		return
	_built = n
	var best := INF
	for i in 24:
		var a := deg_to_rad(45.0 + (i + 1) / 2 * 15.0 * (1 if i % 2 == 0 else -1))
		for r in [b.radius + 2.6, b.radius + 3.6]:
			var p: Vector3 = b.global_position + Vector3(cos(a), 0, sin(a)) * r
			p.y = world.height_at(p.x, p.z)
			var bad: float = i * 0.05 + (r - b.radius - 2.6) + absf(p.y - b.global_position.y) * 2.0
			if world.is_liquid_at(p.x, p.z):
				bad += 50.0
			for o in full:
				if o.x != b.global_position.x or o.y != b.global_position.z:
					bad += maxf(0.0, o.z + 2.2 - Vector2(o.x - p.x, o.y - p.z).length()) * 6.0
			if bad < best:
				best = bad
				_spot = p
	stone.global_position = _spot

func interaction(pos: Vector3, _facing: Vector3) -> Dictionary:
	if stage != null or not stone.visible or world.interior != null or not Clock.is_night():
		return {}
	var d := Vector2(pos.x - _spot.x, pos.z - _spot.z).length() - 0.5
	if d > REACH:
		return {}
	var no := why_not()
	return {"dist": maxf(d, 0.0), "pos": _spot, "act": open, "anim": "",
		"text": tr("song_act_sing" if not band().is_empty() else "song_act_whistle"),
		"extra": "(%s)" % no if no != "" else ""}

## Abre la composición (0) o el cuaderno (1).
func open(tab: int = 0) -> void:
	var p := preload("res://scripts/ui/song_panel.gd").new()
	p.song = self
	p.tab = tab
	world.hud.open_window(p)
	Events.tutorial_event.emit("song:open")

# ------------------------------------------------------------------ interfaz
func _make_row() -> void:
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	_row.add_child(UiTheme.tex_rect(UiTheme.glyph("note"), 18, UiTheme.PINK))
	_row_label = UiTheme.label("", 14, UiTheme.TEXT)
	_row.add_child(_row_label)
	_row.visible = false
	world.hud.status_box.add_child(_row)

func _update_row() -> void:
	var g := gift().filter(func(m): return not m.begins_with("pair") and m != "eight")
	var key := ",".join(g)
	if key == _row_for:
		return
	_row_for = key
	_row.visible = not g.is_empty()
	_row_label.text = " · ".join(g.map(gift_short))

## El efecto en dos palabras, para la fila de estado.
func gift_short(mid: String) -> String:
	match mid:
		"color:blue": return tr("song_s_blue").format({"n": _pct(cfg.solar)})
		"color:pink": return tr("song_s_pink").format({"n": _pct(cfg.crop)})
		"color:mixed": return tr("song_s_mixed").format({"n": int(cfg.mixed_seconds)})
		"color:night": return tr("song_s_night").format({"n": absi(int(cfg.night_waves))})
	var p := tr("planet_" + mid.get_slice(":", 1))
	return tr("song_s_harvest").format({"n": _pct(cfg.harvest), "p": p})

func station_section(panel: Control, b: Node) -> void:
	if not enough():
		return
	if b.id == "transmitter":
		_transmitter(panel)
	if b.id != "beacon":
		return
	panel.section(tr("song_title"), panel.body)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	panel.body.add_child(h)
	h.add_child(UiTheme.tex_rect(UiTheme.glyph("note"), 30, UiTheme.PINK))
	var t := UiTheme.wrap(today_text(), 15, UiTheme.TEXT, 440)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(t)
	h.add_child(UiTheme.icon_button("journal", tr("song_open_book"), func(): open(1)))
	h.add_child(UiTheme.icon_button("note", tr("song_open"), func(): open(0)))

## Qué deja hoy la canción de anoche, o cuándo toca la próxima.
func today_text() -> String:
	var g := gift().filter(func(m): return not m.begins_with("pair") and m != "eight")
	if not g.is_empty():
		return tr("song_today") + " " + " ".join(g.map(func(m): return mix_effect(m)))
	var no := why_not()
	return no if no != "" else tr("song_now")

func _transmitter(panel: Control) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var on: bool = state.has("final")
	h.add_child(UiTheme.tex_rect(UiTheme.glyph("note"), 24, UiTheme.GOLD if on else UiTheme.DIM))
	h.add_child(UiTheme.wrap(tr("song_goes" if on else "song_silent"), 15, UiTheme.TEXT if on else UiTheme.DIM, 700))
	panel.body.add_child(h)

# ------------------------------------------------------------------ robots, lecciones
func companion_tick(robot: Node, delta: float) -> bool:
	return stage != null and robot.duty() == "song" and stage.move(robot, delta)

## Práctica «song»: sentarse junto a la piedra, elegir cuatro frases y cantar.
func guide_practice(_what: String, guide: RefCounted) -> Dictionary:
	if stage != null:
		return guide._step("wait:song", "gd_song_hear", {}, {"wait": true})
	if world.hud.window_kind() == "song_panel":
		var left: int = world.hud.window.mix.filter(func(s): return s.p == "").size()
		var at := {"window": "song_panel", "hint": tr("gd_h_song")}
		if left > 0:
			return guide._step("press:phrase:%d" % left, "gd_song_pick", {"n": left}, at.merged({"focus": {"button": "song:phrase"}}))
		return guide._step("press:sing", "gd_song_sing", {}, at.merged({"focus": {"button": "song:sing"}}))
	if not stone.visible or not ready_to_sing():
		return {}
	return guide._step("act:song", "gd_song_go", {}, {"pos": stone_pos(), "keys": "E", "name": tr("song_stone"), "size": 1.0})

func check(cond: String) -> bool:
	match cond:
		"ready": return ready_to_sing() and int(state.get("count", 0)) == 0
		"singing": return stage != null
		"voices": return int(state.get("count", 0)) > 0 and not band().is_empty()
		"book": return not state.get("found", {}).is_empty()
		"robots_sang": return state.get("last", []).any(func(s): return not s.v.is_empty())
	return false
