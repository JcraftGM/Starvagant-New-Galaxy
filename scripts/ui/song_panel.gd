extends WindowBase
## Componer la canción de la noche: cuatro huecos, quién toca cada uno y las frases que se han
## oído. Lo que se elige suena al momento, en bucle. La otra pestaña es el cuaderno: las mezclas
## especiales que ya se han descubierto. Las reglas están en scripts/systems/song.gd.
##
## La guía puede resaltar aquí (focus.button): «song:phrase» (la primera libre),
## «song:phrase:<frase>», «song:slot:<n>», «song:voice» (el primer robot libre),
## «song:voice:<robot>», «song:listen» y «song:sing».

const Song := preload("res://scripts/systems/song.gd")
const PLANET_TINT := {"fronda": Color("8dff9a"), "ceniza": Color("ff9a5c"), "nacar": Color("a8e8ff"), "umbra": Color("b79aff")}

var song: Node
var tab := 0
var mix: Array
var slot := 0                  # hueco que se está rellenando
var looping := true
var night := -1                # día en que RIKO se sentó a cantar; -1 si solo se ensaya
var _scores := []              # [SongScore, hueco]
var _page: VBoxContainer
var _singing := false

func build() -> void:
	custom_minimum_size = Vector2(1190, 640)
	title_label.text = tr("song_title")
	glyph_name = "note"
	header_icon.modulate = UiTheme.PINK
	header_extra.add_child(tabs([tr("song_tab_mix"), tr("song_tab_book")], func(i):
		tab = i
		_rebuild(), tab))
	if song.ready_to_sing():
		night = Clock.day
	mix = song.last_mix()
	if mix.all(func(s): return s.p == ""):
		looping = true
	slot = _next_free(0)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 10)
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_page)
	Sfx.hush(true, 0.6)
	_rebuild()
	if tab == 0:
		_sound()

func _exit_tree() -> void:
	if not _singing:
		song.player.stop(0.4)
		Sfx.hush(false, 2.0)

func _process(delta: float) -> void:
	super(delta)
	var on: bool = song.player.playing and looping
	for s in _scores:
		s[0].at(song.player.beat() if on and s[1] >= 0 else -1.0)

func _rebuild() -> void:
	_scores = []
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	if tab == 0:
		_compose()
	else:
		_book()

# ------------------------------------------------------------------ componer
func _compose() -> void:
	set_subtitle(tr("song_how"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_page.add_child(row)
	for i in mix.size():
		row.add_child(_slot_card(i))
	_voices()
	_library()
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(gap)
	_footer()

func _slot_card(i: int) -> Control:
	var s: Dictionary = mix[i]
	var has: bool = s.p != ""
	var tint: Color = Song.TINT[song.phrase(s.p).color] if has else UiTheme.DIM
	var b := Button.new()
	b.name = "song_slot_%d" % (i + 1)
	b.theme_type_variation = "TabButton"
	b.toggle_mode = true
	b.button_pressed = i == slot
	b.custom_minimum_size = Vector2(0, 132)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		slot = i
		_rebuild())
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 11)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	top.add_child(UiTheme.title(str(i + 1), 18, UiTheme.CYAN if i == slot else UiTheme.DIM))
	var nm := UiTheme.title(song.phrase_name(s.p) if has else tr("song_pick"), 17, tint.lightened(0.25) if has else UiTheme.DIM)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(nm)
	if has:
		var x := Button.new()
		x.icon = UiTheme.glyph("close")
		x.expand_icon = true
		x.theme_type_variation = "FlatButton"
		x.custom_minimum_size = Vector2(26, 26)
		x.focus_mode = Control.FOCUS_NONE
		x.tooltip_text = tr("song_remove")
		x.pressed.connect(func():
			s.p = ""
			slot = i
			_changed())
		top.add_child(x)
	var sc := SongScore.new(song.phrase(s.p), tint, Vector2(0, 40))
	v.add_child(sc)
	_scores.append([sc, i if has else -1])
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 6)
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.modulate.a = 1.0 if has else 0.5
	v.add_child(who)
	var list: Array = s.v if not s.v.is_empty() else ["riko"]
	for r in list:
		who.add_child(UiTheme.tex_rect(SongStage.portrait(r), 34))
	who.add_child(UiTheme.label(" + ".join(list.map(func(r): return Song.robot_name(r) if r != "riko" else "RIKO")), 14, UiTheme.TEXT))
	_mark(b, "song:slot:%d" % (i + 1))
	return b

func _voices() -> void:
	var band: Array = song.band()
	section(tr("song_who"), _page)
	if band.is_empty():
		_page.add_child(UiTheme.wrap(tr("song_alone"), 15, UiTheme.DIM, 1100))
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_page.add_child(row)
	var first_free := ""
	for v in band:
		if first_free == "" and _slot_of(v) < 0:
			first_free = v
	for v in ["riko"] + band:
		row.add_child(_voice_button(v, v == first_free))

func _voice_button(v: String, free: bool) -> Button:
	var mine: bool = v in mix[slot].v or (v == "riko" and mix[slot].v.is_empty())
	var at := _slot_of(v)
	var b := Button.new()
	b.name = "song_voice_" + v
	b.theme_type_variation = "TabButton"
	b.toggle_mode = true
	b.button_pressed = mine
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(120, 78)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = "%s: %s" % [Song.robot_name(v) if v != "riko" else "RIKO", tr("song_inst_" + v)]
	b.pressed.connect(func(): _pick_voice(v))
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	var pic := UiTheme.tex_rect(SongStage.portrait(v), 44)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(pic)
	var ins := UiTheme.label(tr("song_inst_" + v), 13, UiTheme.TEXT if mine else UiTheme.DIM)
	ins.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ins.clip_text = true
	ins.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ins.custom_minimum_size = Vector2(108, 0)
	box.add_child(ins)
	if at >= 0:
		var n := UiTheme.keycap(str(at + 1), 12)
		n.position = Vector2(5, 5)
		b.add_child(n)
	_mark(b, "song:voice:" + v)
	if free:
		_mark(b, "song:voice")
	return b

func _library() -> void:
	var known: Array = song.known()
	section("%s  %d/%d" % [tr("song_phrases"), known.size(), song.cfg.phrases.size()], _page)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 16)
	for c in Song.COLORS:
		var one := HBoxContainer.new()
		one.add_theme_constant_override("separation", 5)
		var dot := UiTheme.swatch(Song.TINT[c], 11)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		one.add_child(dot)
		one.add_child(UiTheme.label(tr("song_sky_" + c), 13, UiTheme.DIM))
		legend.add_child(one)
	_page.get_child(-1).add_child(legend)
	var grid := VBoxContainer.new()
	grid.add_theme_constant_override("separation", 5)
	_page.add_child(grid)
	var first := true
	for p in Song.PLANETS:
		var ids: Array = song.cfg.phrases.map(func(f): return f.id).filter(func(i): return song.planet_of(i) == p)
		if p != Game.planet_id and not ids.any(song.knows):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		grid.add_child(row)
		var pl := UiTheme.title(tr("planet_" + p), 14, PLANET_TINT[p])
		pl.custom_minimum_size = Vector2(76, 0)
		row.add_child(pl)
		for i in ids:
			var free: bool = song.knows(i) and _slot_with(i) < 0
			row.add_child(_phrase_chip(i, first and free))
			if free:
				first = false

func _phrase_chip(pid: String, next: bool) -> Control:
	var ph: Dictionary = song.phrase(pid)
	var b := Button.new()
	b.name = "song_phrase_" + pid
	b.theme_type_variation = "TabButton"
	b.custom_minimum_size = Vector2(101, 40)
	b.focus_mode = Control.FOCUS_NONE
	if not song.knows(pid):
		b.disabled = true
		b.text = "?"
		b.modulate.a = 0.4
		b.tooltip_text = tr("song_unknown")
		return b
	var at := _slot_with(pid)
	b.toggle_mode = true
	b.button_pressed = at >= 0
	b.tooltip_text = "%s\n%s · %s" % [song.phrase_name(pid), tr("planet_" + song.planet_of(pid)), tr("song_sky_" + ph.color)]
	b.pressed.connect(func(): _pick_phrase(pid))
	var sc := SongScore.new(ph, Song.TINT[ph.color], Vector2.ZERO)
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	b.add_child(sc)
	_scores.append([sc, at])
	if at >= 0:
		var n := UiTheme.keycap(str(at + 1), 11)
		n.position = Vector2(3, 3)
		b.add_child(n)
	_mark(b, "song:phrase:" + pid)
	if next:
		_mark(b, "song:phrase")
	return b

func _footer() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_page.add_child(row)
	var said := _verdict()
	var t := UiTheme.wrap(said[0], 15, said[1], 430)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(t)
	row.add_child(UiTheme.icon_button("dice", tr("song_random"), func():
		mix = song.random_mix()
		slot = 0
		_changed()))
	var listen := UiTheme.icon_button("stop" if looping else "play", tr("song_mute" if looping else "song_listen"), func():
		looping = not looping
		_sound()
		_rebuild())
	listen.name = "song_listen"
	row.add_child(listen)
	_mark(listen, "song:listen")
	var sing := UiTheme.icon_button("note", tr("song_sing"), _sing, "PrimaryButton")
	sing.name = "song_sing"
	sing.disabled = night < 0 or not song.complete(mix)
	row.add_child(sing)
	_mark(sing, "song:sing")

## Lo que se sabe de esta mezcla. Una especial sin descubrir no se anuncia.
func _verdict() -> Array:
	var left := mix.filter(func(s): return s.p == "").size()
	if left > 0:
		return [tr("song_left").format({"n": left}), UiTheme.TEXT]
	var tail: String = "" if night >= 0 else "\n" + tr("song_rehearse") + " " + song.why_not()
	var known: Array = song.mixes_of(mix).filter(song.found)
	if known.is_empty():
		return [tr("song_unknown_mix") + tail, UiTheme.TEXT if tail == "" else UiTheme.DIM]
	return ["  ·  ".join(known.map(func(m): return "%s: %s" % [song.mix_title(m), song.mix_effect(m)])) + tail, UiTheme.GOLD]

# ------------------------------------------------------------------ elegir
func _pick_phrase(pid: String) -> void:
	var at := _slot_with(pid)
	if at >= 0:
		mix[at].p = ""
		slot = at
	else:
		mix[slot].p = pid
		if not looping:
			for v in (mix[slot].v if not mix[slot].v.is_empty() else ["riko"]):
				song.player.solo(v, pid)
		slot = _next_free(slot)
	_changed()

func _pick_voice(v: String) -> void:
	var s: Dictionary = mix[slot]
	if v == "riko":
		s.v = []
	elif v in s.v:
		s.v.erase(v)
	else:
		var at := _slot_of(v)
		if at >= 0:
			mix[at].v.erase(v)
		s.v.append(v)
		if s.v.size() > int(song.cfg.voices_max):
			s.v.pop_front()
	_changed()

func _changed() -> void:
	Sfx.play("click", -14.0)
	_sound()
	_rebuild()

func _sound() -> void:
	var parts := SongPlayer.parts_of(mix)
	if looping and not parts.is_empty():
		song.player.loop(parts)
	else:
		song.player.stop(0.2)

## El siguiente hueco sin frase a partir de este; si no queda ninguno, este mismo.
func _next_free(from: int) -> int:
	for i in mix.size():
		var k := (from + i) % mix.size()
		if mix[k].p == "":
			return k
	return from

func _slot_with(pid: String) -> int:
	for i in mix.size():
		if mix[i].p == pid:
			return i
	return -1

func _slot_of(v: String) -> int:
	for i in mix.size():
		if v in mix[i].v:
			return i
	return -1

func _sing() -> void:
	_singing = true
	hud.close_window()
	song.sing(mix, night)

func _mark(c: Control, id: String) -> void:
	if hud.tutorial.focus("button") == id:
		UiTheme.glow(c)

# ------------------------------------------------------------------ cuaderno
func _book() -> void:
	song.player.stop(0.3)
	var pages: Array = song.book()
	var have := pages.filter(song.found).size()
	set_subtitle(tr("song_book_sub").format({"n": have, "m": pages.size()}))
	var g := UiTheme.wrap(song.today_text(), 16, UiTheme.GOLD if not song.gift().is_empty() else UiTheme.DIM, 1100)
	_page.add_child(g)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_page.add_child(grid)
	for m in pages:
		if m == "eight":
			_page.add_child(_page_card(m, true))
		else:
			grid.add_child(_page_card(m, false))

func _page_card(m: String, wide: bool) -> Control:
	var have: bool = song.found(m)
	var p := PanelContainer.new()
	p.theme_type_variation = "Card" if have else "CardLocked"
	p.custom_minimum_size = Vector2(278, 118 if not wide else 92)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	h.add_child(_page_icon(m, have))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	var width := 190.0 if not wide else 780.0
	v.add_child(UiTheme.title(song.mix_title(m) if have else "???", 17, UiTheme.readable(song.mix_color(m)) if have else UiTheme.DIM))
	v.add_child(UiTheme.wrap(song.mix_effect(m) if have else tr("song_page_blank"), 14, UiTheme.TEXT if have else UiTheme.DIM, width))
	if have:
		var again := UiTheme.icon_button("play", tr("song_again"), func():
			mix = song.usable(song.state.found[m])
			slot = _next_free(0)
			tab = 0
			looping = true
			_tabs_to(0)
			_sound()
			_rebuild(), "FlatButton")
		again.add_theme_font_size_override("font_size", 14)
		again.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		again.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		(h if wide else v).add_child(again)
	return p

func _tabs_to(i: int) -> void:
	(header_extra.get_child(0).get_child(i) as Button).button_pressed = true

func _page_icon(m: String, have: bool) -> Control:
	if not have:
		return UiTheme.tex_rect(UiTheme.glyph("lock"), 30, UiTheme.DIM)
	var x := m.get_slice(":", 1)
	match m.get_slice(":", 0):
		"pair":
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", -8)
			for r in x.split("+"):
				h.add_child(UiTheme.tex_rect(SongStage.portrait(r), 38))
			return h
		"planet": return UiTheme.tex_rect(UiTheme.icon("item_echo"), 46, PLANET_TINT[x].lightened(0.3))
		"color": return UiTheme.tex_rect(UiTheme.glyph({"blue": "sun", "pink": "sun", "mixed": "star", "night": "moon"}[x]), 38, Song.TINT[x])
	return UiTheme.tex_rect(UiTheme.glyph("note"), 44, UiTheme.GOLD)
