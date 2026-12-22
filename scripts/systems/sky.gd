extends GameSystem
## El cielo manda (docs/mecanicas/sky.md). Cada noche es distinta: tranquila, normal o dura. SOLA
## avisa dos horas antes de lo que viene y por dónde, y al amanecer se premia lo que no llegó a
## apagarse. Qué viene depende del planeta: son los «frentes» de scripts/systems/sky. Y en cada
## Convergencia pasa una sola cosa, elegida entre lo que ofrecen todas las mecánicas.

const FRONTS := {
	"swarm": preload("res://scripts/systems/sky/swarm.gd"),
	"vents": preload("res://scripts/systems/sky/vents.gd"),
	"frost": preload("res://scripts/systems/sky/frost.gd"),
	"ice_song": preload("res://scripts/systems/sky/ice_song.gd"),
	"storm": preload("res://scripts/systems/sky/storm.gd"),
}
const Happenings := preload("res://scripts/systems/sky/happenings.gd")
const Card := preload("res://scripts/ui/night_card.gd")
const DIRS := ["e", "se", "s", "sw", "w", "nw", "n", "ne"]      # el norte del mapa es -Z
const KIND_COLORS := {"calm": UiTheme.CYAN, "normal": UiTheme.GOLD, "hard": UiTheme.RED}

var fronts: Array[SkyFront] = []
var happen: Node3D                 # lo que puede pasar en una Convergencia
var zones: Array = []              # luces sueltas que cambian a las chispas: {what, pos, r, until}
var sleeping := false
var _now := 0.0
var _look := 0.0
var _event := {}                   # acontecimiento en marcha
var _stretched := false
var _rows: Array[HBoxContainer] = []      # filas bajo la batería: la noche y lo propio del planeta
var _curtain: ColorRect

func provides() -> Array:
	return ["drain", "machine", "solar", "harvest", "move_speed"]

func sites(taken: Array) -> Array:
	var out := []
	for fid in cfg.planets.get(world.planet_id, {}).get("fronts", []):
		out.append_array(FRONTS[fid].sites(self, cfg.get(fid, {}), taken))
	return out

func setup() -> void:
	var mine: Dictionary = cfg.planets.get(world.planet_id, {})
	for fid in mine.get("fronts", []):
		var f: SkyFront = FRONTS[fid].new()
		f.sky = self
		f.world = world
		f.cfg = cfg.get(fid, {})
		f.name = fid.capitalize()
		add_child(f)
		fronts.append(f)
		f.setup()
	happen = Happenings.new()
	happen.sky = self
	happen.world = world
	happen.name = "Happenings"
	add_child(happen)
	happen.setup(cfg.events, mine)
	for i in 2:
		_rows.append(_build_row())
	# La noche empezó en otro planeta: aquí no había nada que defender.
	var t: Dictionary = state.get("tonight", {})
	if t.has("dusk") and t.dusk != world.planet_id:
		t["away"] = true
	_plan()
	Events.phase_changed.connect(_on_phase)

func tick(delta: float) -> void:
	_now += delta
	zones = zones.filter(func(z): return z.until > _now)
	for f in fronts:
		f.tick(delta)
	happen.tick(delta)
	_look -= delta
	if _look > 0.0:
		return
	_look = 0.25
	_night()
	_convergence()
	_draw_rows()

# ------------------------------------------------------------------ qué noche toca
func tonight() -> Dictionary:
	if state.get("tonight", {}).is_empty():
		_plan()
	return state.tonight

## Decide la noche de hoy. Sale de la semilla y del día: volver a cargar no la cambia.
func _plan() -> void:
	if int(state.get("tonight", {}).get("day", -1)) == Clock.day:
		return
	var r := RandomNumberGenerator.new()
	r.seed = hash([Game.seed_value, id, Clock.day])
	var kind := _kind(r)
	var side := r.randi() % DIRS.size()
	state["tonight"] = {"day": Clock.day, "kind": kind, "side": side, "side2": (side + 3 + r.randi() % 3) % DIRS.size(),
		"wave": 0, "sent": 0, "hits": 0, "freed": 0, "caught": 0, "drunk": 0.0, "won": 0.0}

## Nunca dos noches duras seguidas ni tres tranquilas, y las primeras nunca son duras.
func _kind(r: RandomNumberGenerator) -> String:
	var last: Array = state.get_or_add("last", [])
	if last.is_empty():
		return "calm"
	var options := {}
	for k in cfg.kinds:
		if k == "hard" and (int(state.get("nights", 0)) < int(cfg.safe_nights) or last[-1] == "hard"):
			continue
		if k == "calm" and last.size() > 1 and last[-1] == "calm" and last[-2] == "calm":
			continue
		options[k] = cfg.kinds[k].weight
	return pick(options, r)

## Elige una clave de {clave: peso}.
static func pick(weights: Dictionary, r: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in weights:
		total += weights[k]
	var x := r.randf() * total
	for k in weights:
		x -= weights[k]
		if x <= 0.0:
			return k
	return weights.keys()[-1]

func waves() -> int:
	return maxi(0, int(cfg.kinds[tonight().kind].waves) + int(world.systems.add("night_waves")))

## Fuerza de cada oleada en este planeta.
func per() -> int:
	return maxi(2, int(round(cfg.kinds[tonight().kind].per * float(cfg.planets[world.planet_id].get("scale", 1.0)))))

func wave_hour(i: int) -> float:
	var n := waves()
	return float(cfg.hours.only) if n < 2 else lerpf(cfg.hours.first, cfg.hours.last, float(i) / (n - 1))

## Lado por el que llega la oleada i: las noches duras alternan dos.
func side_of(i: int) -> int:
	return int(tonight().side2 if tonight().kind == "hard" and i % 2 == 1 else tonight().side)

func dir_name(i: int) -> String:
	return tr("dir_" + DIRS[i])

## Rumbo (0 a 7) de un punto visto desde RIKO.
func dir_to(p: Vector3) -> String:
	var d: Vector3 = p - world.player.global_position
	return dir_name(posmod(int(round(atan2(d.z, d.x) / (TAU / 8.0))), 8))

## Edificios que la noche puede apagar.
func targets() -> Array:
	var out := []
	for f in fronts:
		for b in f.targets():
			if not b in out:
				out.append(b)
	return out

func tint() -> Color:
	return Color(world.cfg.get("hazard_tint", "#7af7ff"))

# ------------------------------------------------------------------ aviso, oleadas y amanecer
func _night() -> void:
	_plan()
	var t := tonight()
	if not t.has("warned") and Clock.hour >= float(cfg.warn_hour):
		t["warned"] = not targets().is_empty() and waves() > 0
		if t.warned:
			_warn(t)
	if Clock.phase != "night":
		return
	if not t.has("dusk"):
		t["dusk"] = world.planet_id
		for b in world.colony.buildings:
			b.extra.erase("dark")
	while int(t.wave) < waves() and Clock.hour >= wave_hour(int(t.wave)):
		# Si el reloj ha dado un salto, las que quedaron atrás ya no vienen.
		if Clock.hour < wave_hour(int(t.wave)) + float(cfg.hours.late) and not targets().is_empty() and not t.has("away"):
			t.sent += 1
			for f in fronts:
				f.wave(per(), side_of(int(t.wave)) * TAU / 8.0)
			Events.tutorial_event.emit("wave")
		t.wave += 1

func _warn(t: Dictionary) -> void:
	Events.say.emit(Data.game.ai_name, tr("sky_warn_%s_%s" % [main_front(), t.kind]).format({"n": per(), "w": waves(),
		"a": dir_name(int(t.side)), "b": dir_name(int(t.side2))}))

## ¿Ha pasado ya lo peor de esta noche? (la canción espera a que haya calma)
func swarm_over() -> bool:
	if Clock.phase != "night":
		return false
	return int(tonight().wave) >= waves() and fronts.all(func(f): return f.active() == 0)

## Un frente ha apagado una máquina: al amanecer no contará.
func hit(b: Node) -> void:
	b.extra["dark"] = true
	tonight().hits += 1

func _on_phase(p: String) -> void:
	if p != "night" and state.get("tonight", {}).has("dusk"):
		_dawn()

func _dawn() -> void:
	var t := tonight()
	for f in fronts:
		f.dawn()
	var list := targets()
	var kept := list.filter(func(b): return not b.extra.has("dark"))
	var last: Array = state.get_or_add("last", [])
	last.append(t.kind)
	if last.size() > 3:
		last.pop_front()
	state["nights"] = int(state.get("nights", 0)) + 1
	state["tonight"] = {}
	_plan()
	if t.has("away") or list.is_empty() or int(t.sent) + int(t.get("slept", 0)) == 0:
		return
	var worth: float = cfg.kinds[t.kind].worth * (float(cfg.dawn.sleep) if t.has("slept") else 1.0)
	var gift := {"titanium_coin": int(round(mini(kept.size(), int(cfg.dawn.coin_max)) * worth))}
	for k in cfg.planets[world.planet_id].get("gift", {}):
		gift[k] = int(round(cfg.planets[world.planet_id].gift[k] * worth * kept.size() / list.size()))
	for k in gift.keys():
		if gift[k] <= 0:
			gift.erase(k)
		else:
			Game.add_item(k, gift[k], world.player.global_position + Vector3.UP * 2.0, true)
	var how := "slept" if t.has("slept") else ("all" if kept.size() == list.size() else ("none" if kept.is_empty() else "some"))
	Events.say.emit(Data.game.ai_name, tr("sky_dawn_" + how).format({"k": kept.size(), "n": list.size()}))
	Game.note("night", {"kind": t.kind, "kept": kept.size(), "of": list.size(), "lost": list.size() - kept.size(), "freed": t.freed, "caught": t.caught, "slept": t.has("slept")})
	Events.tutorial_event.emit("dawn")
	var card := Card.new()
	world.hud.root.add_child(card)
	card.show_night(t, list, gift)

# ------------------------------------------------------------------ dormir
## Dormir hasta el amanecer: la noche sigue sin RIKO y el premio es menor.
func sleep() -> void:
	if sleeping or Clock.phase != "night":
		return
	sleeping = true
	world.hud.close_window()
	world.player.input_locked = true
	await _fade(1.0)
	var t := tonight()
	var left := maxi(0, waves() - int(t.wave))
	t["slept"] = left
	if not t.has("away"):
		for f in fronts:
			f.sleep(left, per())
	t.wave = waves()
	Clock.hour = Clock.day_hours - 0.01
	Game.charge(Game.battery_max)
	while Clock.phase == "night":
		await get_tree().process_frame
	world.player.input_locked = false
	await _fade(0.0)
	sleeping = false

func _fade(to: float) -> void:
	if _curtain == null:
		_curtain = ColorRect.new()
		_curtain.color = Color(0.0, 0.01, 0.03)
		_curtain.modulate.a = 0.0
		_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
		_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		world.hud.root.add_child(_curtain)
	var tw := _curtain.create_tween()
	tw.tween_property(_curtain, "modulate:a", to, 0.9)
	await tw.finished

# ------------------------------------------------------------------ la Convergencia
func convergence_events() -> Array:
	return happen.list()

func _convergence() -> void:
	var on := Clock.phase == "mixed"
	_stretch(on)
	if not on:
		if not _event.is_empty():
			_event.end.call()
			_event = {}
		return
	if not _event.is_empty():
		return
	var last: Dictionary = state.get("event", {})
	var again: bool = int(last.get("day", -1)) == Clock.day      # partida cargada a mitad
	if again and last.get("planet", "") != world.planet_id:
		return
	if Clock.day < int(cfg.events.first_day) or Clock.hour < float(cfg.events.hour) or world.interior != null:
		return
	var options: Array = world.systems.convergence_events()
	var weights := {}
	for e in options:
		if again == (e.id == last.get("id", "")) or options.size() == 1:
			weights[e.id] = e.weight
	if weights.is_empty():
		return
	var r := RandomNumberGenerator.new()
	r.randomize()
	var chosen := pick(weights, r)
	_event = options.filter(func(e): return e.id == chosen)[0]
	state["event"] = {"day": Clock.day, "id": chosen, "planet": world.planet_id}
	_event.begin.call()
	Events.tutorial_event.emit("happening")

## Alguna mecánica alarga la Convergencia: el reloj va más despacio mientras dura.
func _stretch(on: bool) -> void:
	var extra: float = world.systems.add("mixed_seconds") if on else 0.0
	if extra <= 0.0:
		if _stretched:
			_stretched = false
			Clock.speed = 1.0
		return
	var base := 0.0
	for p in Clock.phases:
		if p.id == "mixed":
			base = (p.end - p.start) * Clock.hour_seconds * Clock.day_mult
	_stretched = true
	Clock.speed = base / (base + extra)

# ------------------------------------------------------------------ luces sueltas y chispas
## Una luz soltada en el suelo cambia a las chispas de alrededor durante un rato:
## «slow» las frena, «lure» las atrae y «hide» hace que no vean a RIKO si está dentro.
## Devuelve la zona, por si quien la pone quiere moverla.
func zone(what: String, pos: Vector3, r: float, seconds: float) -> Dictionary:
	var z := {"what": what, "pos": pos, "r": r, "until": _now + seconds}
	zones.append(z)
	return z

func zone_at(what: String, p: Vector3) -> Dictionary:
	for z in zones:
		if z.what == what and Vector2(z.pos.x - p.x, z.pos.z - p.z).length() < z.r:
			return z
	return {}

# ------------------------------------------------------------------ respuestas al juego
func mult(what: String, who: Variant) -> float:
	var m := 1.0
	for f in fronts:
		m *= f.mult(what, who)
	return m

func add(what: String, who: Variant) -> float:
	var n := 0.0
	for f in fronts:
		n += f.add(what, who)
	return n

func stops(b: Node) -> bool:
	return fronts.any(func(f): return f.stops(b))

func on_pulse(from: Vector3) -> void:
	for f in fronts:
		f.on_pulse(from)

func building_status(b: Node) -> String:
	for f in fronts:
		var s := f.status(b)
		if s != "":
			return s
	return ""

func interaction(pos: Vector3, _facing: Vector3) -> Dictionary:
	var best: Dictionary = happen.interaction(pos)
	for f in fronts:
		var a := f.interaction(pos)
		if not a.is_empty() and (best.is_empty() or a.dist < best.dist):
			best = a
	return best

func guide_blocked(b: Node, guide: RefCounted) -> Dictionary:
	for f in fronts:
		var s := f.blocked(b, guide)
		if not s.is_empty():
			return s
	return {}

## Prácticas: «swarm» (soltar la primera chispa pegada) y «trap» (poner una lámpara trampa).
func guide_practice(what: String, guide: RefCounted) -> Dictionary:
	var best := _nearest(func(b): return stops(b)) if what == "swarm" else _nearest(func(b): return b.id == "lamp" and b.mode() != "trap")
	if what == "swarm":
		return guide_blocked(best, guide) if best != null else {}
	if best == null:
		return guide._building("lamp") if not _nearest(func(b): return b.id == "lamp") else {}
	var cost: Dictionary = best.def.modes.trap.cost
	if not Game.has_items(cost):
		return guide._items(cost, guide._a("mode_lamp_trap"))
	if guide._inside(best):
		return guide._step("press:trap", "gd_mode_pick", {"x": tr("mode_lamp_trap")}, {"window": "station_panel", "focus": {"button": "mode:trap"}, "cost": cost})
	return guide._step("enter:trap", "gd_mode_go", {"x": guide._a("bld_lamp")}, {"keys": "E", "pos": best.global_position, "name": tr("bld_lamp"), "size": best.radius, "hint": tr("gd_h_station")})

## El edificio más cercano a RIKO que cumpla algo, o null.
func _nearest(good: Callable) -> Node:
	var best: Node = null
	for b in world.colony.buildings:
		if good.call(b) and (best == null or world.player.global_position.distance_to(b.global_position) < world.player.global_position.distance_to(best.global_position)):
			best = b
	return best

## «free:<máquina>»: acercarse y lanzar el pulso.
func bot_step(step: Dictionary, bot: Node) -> bool:
	if not step.sig.begins_with("free:"):
		return false
	if bot._go(step.pos, 5.0):
		bot._key("pulse", 1.3)
	return true

func check(cond: String) -> bool:
	var t: Dictionary = state.get("tonight", {})
	match cond:
		"warned": return t.get("warned", false) and Clock.phase == "pink"
		"stuck": return fronts.any(func(f): return world.colony.buildings.any(f.stops))
		"freed": return int(t.get("freed", 0)) > 0
		"dawned": return int(state.get("nights", 0)) > 0
		"event": return not _event.is_empty()
		"eruption": return here.has("vents_seen")
		"night": return Clock.phase == "night" and waves() > 0
	return fronts.any(func(f): return f.check(cond))

# ------------------------------------------------------------------ interfaz
func _build_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UiTheme.tex_rect(UiTheme.glyph("moon"), 18, UiTheme.CYAN))
	row.add_child(UiTheme.label("", 15, UiTheme.TEXT))
	row.visible = false
	world.hud.status_box.add_child(row)
	return row

func _show_row(row: HBoxContainer, d: Dictionary) -> void:
	row.visible = not d.is_empty()
	if d.is_empty():
		return
	(row.get_child(0) as TextureRect).texture = UiTheme.glyph(d.glyph)
	(row.get_child(0) as TextureRect).modulate = d.color
	(row.get_child(1) as Label).text = d.text
	(row.get_child(1) as Label).add_theme_color_override("font_color", d.color.lerp(Color.WHITE, 0.4))

func _draw_rows() -> void:
	_show_row(_rows[0], _night_row())
	var own := {}
	if happen.text() != "":
		own = {"glyph": "star", "color": UiTheme.PINK, "text": happen.text()}
	for f in fronts:
		if own.is_empty():
			own = f.row()
	_show_row(_rows[1], own)

func _night_row() -> Dictionary:
	var t := tonight()
	if not t.get("warned", false) or t.has("away"):
		return {}
	var color: Color = KIND_COLORS[t.kind]
	var i := int(t.wave)
	var here_now := 0
	for f in fronts:
		here_now += f.active()
	if Clock.phase == "night" and (i > 0 or here_now > 0):
		return {"glyph": "moon", "color": color, "text": tr("sky_now_" + main_front()).format({"i": mini(maxi(i, 1), waves()), "w": waves(), "k": here_now})}
	return {"glyph": "moon", "color": color, "text": "%s: %d × %d · %s" % [tr("sky_kind_" + t.kind), waves(), per(), sides_text()]}

func sides_text() -> String:
	return dir_name(int(tonight().side)) + (", " + dir_name(int(tonight().side2)) if tonight().kind == "hard" else "")

## El que manda en la noche de este planeta: da nombre a sus textos.
func main_front() -> String:
	return cfg.planets[world.planet_id].fronts[0]

## Lados por los que aún falta alguna oleada.
func _coming() -> Array:
	var t := tonight()
	var out := []
	if t.get("warned", false) and not t.has("away"):
		for i in range(int(t.wave), waves()):
			if not side_of(i) in out:
				out.append(side_of(i))
	return out

func draw_radar(hud: Node, at: Callable) -> void:
	var c: Vector2 = hud.radar.size * 0.5
	var me: Vector3 = world.player.global_position
	var beat := 0.55 + 0.35 * sin(Time.get_ticks_msec() / 260.0)
	for s: int in _coming():
		var a := s * TAU / 8.0
		var p: Vector2 = at.call(me + Vector3(cos(a), 0, sin(a)) * 1000.0)
		var angle := (p - c).angle()
		hud.radar.draw_arc(c, p.distance_to(c) + 1.0, angle - 0.36, angle + 0.36, 14, Color(KIND_COLORS[tonight().kind], beat), 5.0, true)
	for f in fronts:
		f.draw_radar(hud, at)
	happen.draw_radar(hud, at)

func draw_map(map: Control) -> void:
	var font := UiTheme.font()
	var beacon: Node = world.colony.find_one("beacon")
	if beacon != null:
		var c: Vector2 = map._to_map(Vector2(beacon.global_position.x, beacon.global_position.z))
		for s: int in _coming():
			var d := Vector2.from_angle(s * TAU / 8.0)
			var from := c + d * 92.0
			var to := c + d * 34.0
			var color: Color = KIND_COLORS[tonight().kind]
			map.overlay.draw_line(from, to, color, 3.0, true)
			var q := d.orthogonal() * 7.0
			map.overlay.draw_colored_polygon(PackedVector2Array([to - d * 10.0, to + q, to - q]), color)
			var text := "%d × %d" % [range(int(tonight().wave), waves()).filter(func(i): return side_of(i) == s).size(), per()]
			var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var at := from + Vector2(d.x * (wide * 0.5 + 12.0), d.y * 18.0)
			map.overlay.draw_rect(Rect2(at - Vector2(wide * 0.5 + 6.0, 12.0), Vector2(wide + 12.0, 23.0)), Color(0.02, 0.05, 0.09, 0.85))
			map.overlay.draw_string(font, at + Vector2(-wide * 0.5, 5.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color.lerp(Color.WHITE, 0.35))
	for f in fronts:
		f.draw_map(map)
	happen.draw_map(map)

## En la Baliza: lo que viene esta noche y dormir hasta el amanecer.
func station_section(panel: Control, b: Node) -> void:
	if b.id != "beacon" or not (tonight().get("warned", false) or Clock.phase == "night"):
		return
	panel.section(tr("sky_night"), panel.body)
	if tonight().get("warned", false):
		panel.body.add_child(UiTheme.label("%s: %d × %d · %s" % [tr("sky_kind_" + tonight().kind), waves(), per(), sides_text()], 16, KIND_COLORS[tonight().kind]))
	if Clock.phase != "night":
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.body.add_child(row)
	var bt: Button = panel.button(tr("sky_sleep"), sleep)
	bt.theme_type_variation = "PrimaryButton"
	row.add_child(bt)
	row.add_child(UiTheme.wrap(tr("sky_sleep_text"), 14, UiTheme.DIM, 470))

## Texto que sube y se desvanece en el mundo («+40 ⚡»).
func float_text(pos: Vector3, text: String, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 72
	l.outline_size = 14
	l.pixel_size = 0.01
	l.modulate = color.lerp(Color.WHITE, 0.25)
	world.add_child(l)
	l.global_position = pos
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", pos.y + 2.2, 1.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)
