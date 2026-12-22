extends "res://tools/test/sys_test.gd"
## «La canción de las ocho voces» (docs/mecanicas/song.md): cuándo se puede cantar, qué deja cada
## mezcla especial y cuánto dura, el cuaderno, la escena con la tripulación y el guardado.

var s: Node
var _usec := 0

func _process(delta: float) -> void:
	_usec += int(delta * 1e6)

func run() -> void:
	Game.guide_state["act1"] = false
	Game.guide_state["mode"] = "off"
	_take()
	ok(s.phrase("umbra_6").notes.size() > 3 and s.cfg.phrases.size() == 28, "hay 28 frases")
	_phrases()
	# --- sin ecos no se ve nada
	ok(not s.stone.visible and s.known().is_empty(), "sin ecos no hay piedra")
	await hour(19.0)
	await move(s._spot)
	await seconds(0.7)
	ok(w.player.target_act.is_empty(), "ni acción")
	hear(["fronda_1", "fronda_3", "fronda_6"])
	await seconds(0.7)
	ok(not s.stone.visible and s.why_not() != "", "con tres ecos todavía no")
	hear(["fronda_7"])
	await seconds(0.7)
	ok(s.stone.visible, "con cuatro sale la piedra")
	ok(s.stone_pos().distance_to(w.colony.find_one("beacon").global_position) > w.colony.find_one("beacon").radius + 1.5, "no se come la baliza")
	# --- cuándo
	await hour(12.0)
	ok(not s.ready_to_sing(), "de día no se canta")
	await hour(17.2)
	ok(not s.ready_to_sing(), "ni nada más caer la noche")
	await hour(18.5)
	quiet()
	ok(s.ready_to_sing() and s.check("ready"), "pasado el enjambre, sí")
	await move(s.stone_pos() + Vector3(1.0, 0, 0.6))
	await seconds(0.4)
	ok(not w.player.target_act.is_empty(), "la tecla E lo ofrece")
	await press("interact")
	ok(w.hud.window_kind() == "song_panel" and Game.guide_state.did.has("song:open"), "y abre la composición")
	# --- componer
	var p: Node = w.hud.window
	ok(p.find_child("song_sing", true, false).disabled, "vacía no se puede tocar")
	for id in ["fronda_1", "fronda_3", "fronda_6", "fronda_7"]:
		(p.find_child("song_phrase_" + id, true, false) as Button).pressed.emit()
		await frames(2)
	ok(s.complete(p.mix) and s.player.playing, "se eligen cuatro y suenan")
	await seconds(1.0)
	ok(s.player._on.size() >= 5, "cuatro voces y el fondo a la vez (%d)" % s.player._on.size())
	p._pick_phrase("fronda_6")
	await frames(2)
	ok(not s.complete(p.mix) and p.slot == 2, "quitar una deja el hueco listo")
	p._pick_phrase("fronda_6")
	ok(s.mixes_of(p.mix) == ["planet:fronda", "color:blue"], "cuatro azules de FRONDA son dos mezclas")
	ok(not tr("song_mix_planet").format({"p": "FRONDA"}) in p._verdict()[0], "pero sin tocarla no se anuncia")
	var day: int = Clock.day
	(p.find_child("song_sing", true, false) as Button).pressed.emit()
	await frames(3)
	# --- la escena
	ok(s.stage != null and w.player.input_locked and w.hud.window == null, "empieza la escena")
	await seconds(3.0)
	ok(w.player.model.accion() == "pose_sentado", "RIKO se sienta")
	await until(func(): return s.stage == null, 60.0)
	ok(s.stage == null, "y termina sola")
	await seconds(1.0)
	ok(not w.player.input_locked and w.hud.visible and w.player.model.accion() == "" and w.player.model.position == Vector3.ZERO, "todo vuelve a su sitio")
	ok(Game.guide_state.did.has("song:sung") and Game.guide_state.did.has("song:new"), "las lecciones se enteran")
	ok(Game.last_fact("song").get("mixes", []).size() == 2, "y los robots se acordarán")
	# --- el regalo
	ok(s.found("planet:fronda") and s.found("color:blue") and not s.found("eight"), "el cuaderno se escribe")
	ok(not s.ready_to_sing(), "una canción por noche")
	near(w.systems.mult("harvest", {}), 1.0, "esta noche todavía no cambia nada")
	Clock.day = day + 1
	near(w.systems.mult("harvest", {}), 1.1, "al día siguiente, 10 % más de cosecha")
	near(w.systems.mult("solar", null), 1.1, "y paneles al 110 %")
	near(w.systems.mult("crop", null), 1.0, "los cultivos, igual")
	await seconds(0.7)
	ok(s._row.visible, "se ve en la fila de estado")
	Clock.day = day + 2
	near(w.systems.mult("harvest", {}), 1.0, "y dura un solo día")
	await seconds(0.7)
	ok(not s._row.visible, "la fila se quita")
	# --- los otros cielos
	hear(["ceniza_2", "ceniza_4", "nacar_3", "umbra_4", "ceniza_5", "ceniza_6", "nacar_4", "umbra_3", "ceniza_1", "nacar_2", "umbra_5", "fronda_4", "umbra_6"])
	await sing(["ceniza_2", "ceniza_4", "nacar_3", "umbra_4"])
	Clock.day += 1
	near(w.systems.add("night_waves"), -1.0, "cuatro de noche: una oleada menos")
	near(w.systems.add("mixed_seconds"), 0.0, "y la Convergencia, igual")
	near(w.systems.mult("harvest", {}), 1.0, "mezclar planetas no da cosecha")
	await sing(["ceniza_5", "ceniza_6", "nacar_4", "umbra_3"])
	Clock.day += 1
	near(w.systems.add("mixed_seconds"), 30.0, "cuatro de la Convergencia: 30 s más")
	await sing(["ceniza_1", "nacar_2", "umbra_5", "fronda_4"])
	Clock.day += 1
	near(w.systems.mult("crop", null), 1.1, "cuatro rosas: cultivos al 110 %")
	await sing(["ceniza_1", "ceniza_2", "ceniza_4", "ceniza_5"])
	Clock.day += 1
	near(w.systems.mult("harvest", {}), 1.0, "la cosecha de CENIZA no vale en FRONDA")
	ok(s.gift() == ["planet:ceniza"], "aunque el regalo está")
	var had: int = s.state.found.size()
	await sing(["ceniza_1", "ceniza_2", "nacar_2", "fronda_1"])
	Clock.day += 1
	ok(s.gift().is_empty() and s.state.found.size() == had, "una mezcla corriente no apunta nada")
	# --- la tripulación
	for i in 8:
		w._create_robot()
	await frames(5)
	for c in Game.companions:
		c.mood = 50.0
		c.task = "operate"
	Game.companion("pixel").task = "explore"
	var pixel: Node = w.companion_node("pixel")
	pixel.away_t = 50.0
	Game.set_duty("vigia", "pilot")      # sin esperar: las rutas devuelven a la colonia a un piloto sin vuelo
	ok(not "vigia" in s.band() and s.band().size() == 7, "quien pilota una nave no canta")
	await seconds(0.5)
	Game.set_duty("vigia", "follow")
	await hour(19.0)
	var pair: Array = s.pairs()[0]
	s.sing(mix(["fronda_1", "ceniza_4", "nacar_2", "umbra_6"], [pair, [], [], ["pixel"]]))
	await seconds(2.5)
	ok(Game.duty(pair[0]) == "song" and w.companion_node(pair[0]).global_position.distance_to(s.stage.centre) < 5.5, "acuden junto a la baliza")
	ok(pixel.visible and s.stage.cast.size() == 9, "también quien estaba de viaje, y quien no toca escucha")
	ok(s.stage.cast[pair[0]].has("arms") and not s.stage.cast["lira"].has("arms"), "solo llevan instrumento los que tocan")
	await skip()
	ok(Game.duty(pair[0]) == "" and Game.duty("vigia") == "follow" and not pixel.visible, "y vuelven a lo suyo")
	near(Game.companion(pair[0]).mood, 63.0, "la pareja gana 10 de ánimo, más 3 por tocar", 0.6)
	near(Game.companion("pixel").mood, 53.0, "los demás que tocan, 3", 0.6)
	near(Game.companion("lira").mood, 50.0, "y quien escucha, nada", 0.6)
	ok(s.found(s.pair_id(pair)), "la pareja queda en el cuaderno")
	# --- las ocho voces
	Clock.day += 1
	var pr: Array = s.pairs()
	var all := mix(["fronda_1", "ceniza_4", "nacar_2", "umbra_6"], [pr[0], pr[1], pr[2], pr[3]])
	ok("eight" in s.mixes_of(all), "ocho robots en cuatro frases son las ocho voces")
	Game.set_duty("vigia", "")
	s.sing(all)
	await seconds(3.0)
	ok(s.stage.plan.size() == 7 and s.stage.plan[4].parts.size() == 9, "con las ocho, RIKO se suma al final")
	await skip()
	ok(s.state.has("final") and s.found("eight"), "queda guardada la canción final")
	# --- cuaderno
	s.open(1)
	await frames(4)
	ok(w.hud.window != null and w.hud.window._page.get_child_count() == 3, "el cuaderno se abre")
	w.hud.close_window()
	for m in s.book():
		ok(s.mix_title(m) != "" and not "{" in s.mix_title(m) + s.mix_effect(m), "texto de " + m)
	ok(s.book().size() == 13, "trece páginas")
	for i in 40:
		var r: Array = s.random_mix()
		var who: Array = s.singers(r)
		ok(s.complete(r) and who.size() == _unique(who).size() and _unique(r.map(func(x): return x.p)).size() == 4, "al azar sale una mezcla entera")
	# --- oír un eco
	var n: int = s.player._on.size()
	Game.echoes.append("echo_nacar_1")
	Events.tutorial_event.emit("echo:")
	await frames(2)
	ok(s.player._on.size() == n + 1, "un eco nuevo toca su frase")
	# --- guardar, y cerrar a medias
	Clock.day += 1
	s.sing(all)
	await seconds(1.5)
	ok(Game.duty("brisa") == "song", "están cantando")
	await reload()
	_take()
	ok(Game.duty("brisa") == "" and Game.duty("lira") == "", "al volver nadie se queda esperando")
	ok(s.found("eight") and s.sung_tonight() and s.complete(s.last_mix()), "el cuaderno y la última mezcla se guardan")
	Clock.day += 1
	ok("eight" in s.gift(), "y el regalo también")
	# --- partida de antes de esta versión
	Game.systems.erase("song")
	await reload()
	_take()
	ok(s.known().size() == Game.echoes.size() and s.book().filter(s.found).is_empty(), "una partida antigua trae sus frases y el cuaderno en blanco")
	await _ending(all)

## El final: como siempre sin la canción; con ella, la escena sigue la mezcla, el mensaje lleva la
## canción entera y cuatro pulsaciones bastan para salir. La música de fondo vuelve siempre.
func _ending(all: Array) -> void:
	var main: Node = get_parent()
	var score := AudioServer.get_bus_index("Score")
	Events.request_travel.emit("__ending__")
	await seconds(1.0)
	ok(main.current._song == null and Sfx._music_name == "finale", "sin la canción, el final de siempre")
	main.current._finish()
	await seconds(0.5)
	Game.systems["song"] = {"final": all.duplicate(true)}
	Game.systems["song"] = JSON.parse_string(JSON.stringify(Game.systems["song"]))
	Events.request_travel.emit("__ending__")
	await seconds(2.0)
	var c: Node = main.current
	var e: SongEnding = c._song
	ok(e != null and e.player.playing and AudioServer.get_bus_volume_db(score) < -60.0, "la mezcla suena y la música de fondo calla")
	near(e.until(1), e.player.spin + SongPlayer.LEAD - 2.0, "la escena va con la música", 0.2)
	await until(func(): return e.until(2) <= 0.0, 20.0)
	await seconds(0.3)
	ok(e._plan[2].parts.size() == 6 and e._faces.values().filter(func(f): return f.modulate.a > 0.0).size() == 6, "entran de dos en dos")
	ok(c.space.subtitle.text == tr("cin_end_2"), "se enciende el transmisor")
	await until(func(): return e.until(4) <= 0.0, 30.0)
	ok(c.space.subtitle.text == tr("end_song"), "y con él, una canción")
	await until(func(): return e._whole[0].playing, 12.0)
	await seconds(1.0)
	ok(e._from == 0.0 and e._t < 1.5 and c.space.subtitle.text == "", "la canción entera empieza con el mensaje")
	await until(func(): return e.left(SongEnding.CREW_BAR) <= 0.0, 40.0)
	await seconds(1.0)
	ok(e._from == 0.0, "la banda entra sin cortar la canción")
	c._skip = true
	await seconds(1.0)
	near(e._from, SongEnding.LAST_BAR * SongEnding.BAR, "saltar lleva la canción a la despedida")
	await until(func(): return main.current != c, e.rest() + 3.0)
	ok(Game.has_flag("game_completed") and main.current != c, "acaba y vuelve al menú")
	await seconds(2.5)
	near(AudioServer.get_bus_volume_db(score), 0.0, "la música de fondo vuelve", 0.1)
	# saltándolo todo, y saliendo de golpe
	Events.request_travel.emit("__ending__")
	await seconds(0.5)
	c = main.current
	for i in 4:
		c._skip = true
		await seconds(0.3)
	await frames(2)
	ok(main.current != c, "cuatro pulsaciones y fuera")
	Events.request_travel.emit("__ending__")
	await seconds(0.3)
	main.current._finish()
	await seconds(2.6)
	ok(AudioServer.get_bus_volume_db(score) > -0.2 and Sfx._music_name == "menu" and (Sfx.music_a.playing or Sfx.music_b.playing), "salir de golpe no deja el menú en silencio")

func _take() -> void:
	s = w.systems.get_system("song")
	s.player.clock = func(): return _usec

## Ninguna frase se pisa a sí misma ni se sale de su vuelta.
func _phrases() -> void:
	for f in s.cfg.phrases:
		var end := 0.0
		for n in f.notes:
			ok(n[0] >= end - 0.01 and n[1] >= -1 and n[1] <= 8, "notas en orden en " + f.id)
			end = n[0] + n[2]
		ok(end <= 8.01 and tr("song_" + f.id) != "song_" + f.id, f.id + " cabe en dos compases y tiene nombre")
	for c in s.COLORS:
		ok(s.cfg.phrases.filter(func(f): return f.color == c).size() == 7, "siete frases de color " + c)

func hear(list: Array) -> void:
	for id in list:
		if not "echo_" + id in Game.echoes:
			Game.echoes.append("echo_" + id)

func mix(p: Array, v: Array = [[], [], [], []]) -> Array:
	var out := []
	for i in 4:
		out.append({"p": p[i], "v": Array(v[i]).duplicate()})
	return out

## Canta de noche y salta la escena.
func sing(p: Array) -> void:
	await hour(19.0)
	quiet()
	ok(s.ready_to_sing(), "esta noche se puede cantar")
	s.sing(mix(p))
	await seconds(1.6)
	await skip()

## Si está «El cielo manda», da por pasadas las oleadas de esta noche.
func quiet() -> void:
	var sky: Node = w.systems.get_system("sky")
	if sky != null and sky.has_method("tonight"):
		sky.call("tonight")["wave"] = 99

func skip() -> void:
	s.stage._close()
	await until(func(): return s.stage == null, 5.0)
	await seconds(0.8)

func _unique(a: Array) -> Array:
	var o := []
	for x in a:
		if not x in o:
			o.append(x)
	return o
