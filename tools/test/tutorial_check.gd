extends Node
## Repaso de los tutoriales sin jugar (unos 15 s). Conviene pasarlo al tocar misiones,
## edificios o textos, porque avisa de lo que se ha quedado viejo:
##   · cada lección y cada práctica usan campos y condiciones que existen y nombran misiones,
##     edificios, mejoras, avisos… reales
##   · su icono, la parte de la interfaz que ilumina y lo que hace su botón «Guíame» existen
##   · su tarjeta cabe en pantalla, sin pisar los paneles, en los seis idiomas, aunque la ficha de
##     estado tenga todas sus filas
## Uso: godot --headless --fixed-fps 60 --path . -- --tutocheck
## Termina con «[repaso] BIEN» o con la lista de fallos.

const Lessons := preload("res://scripts/tutorial/lessons.gd")
const Practices := preload("res://scripts/tutorial/practices.gd")
const Help := preload("res://scripts/ui/help_panel.gd")
const LESSON := ["id", "topic", "icon", "when", "done", "until", "keys", "spot", "urgent", "during", "now", "guide", "quiet", "inside", "sys"]
const PRACTICE := ["id", "sys", "lesson", "more", "when", "hold", "later", "done", "auto", "early", "now", "act1"]

class Ear extends Logger:
	var heard: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		heard.append("%s (%s:%d)" % [rationale if rationale != "" else code, file, line])

var bad: Array[String] = []
var source := ""               # todo el código y los datos, para buscar mejoras y banderas
var events: Array[PackedStringArray] = []      # avisos que lanza el código, a trozos: ["mode", "*", "*"]
var answers := {}              # mecánica -> condiciones a las que responde
var ear := Ear.new()

func _ready() -> void:
	OS.add_logger(ear)
	_run()

func _run() -> void:
	while Game.world == null or not Game.world._boot_done:
		await get_tree().process_frame
	var hud: Node = Game.world.hud
	hud.set_process(false)
	hud.dialog.visible = false
	hud.tutorial.set_process(false)
	for p in hud.tutorial.PARTS:
		hud.reveal(p, true)
	source = _read("res://scripts", ".gd") + _read("res://data", ".json")
	_find_events()
	var ids := {}
	for l in Lessons.all():
		if ids.has(l.id):
			bad.append("%s: repetida" % l.id)
		ids[l.id] = true
		_lesson(hud, l)
	for p in Practices.all():
		_practice(hud, p, ids)
	for c in Help.CONTROLS:
		_conditions(hud, {"id": "control " + c[0], "when": c.slice(2)}, ["when"])
	await _fits(hud)
	for t in ear.heard:
		bad.append("aviso del motor: " + t)
	for b in bad:
		print("[repaso] MAL ", b)
	print("[repaso] %s: %d lecciones y %d prácticas" % ["BIEN" if bad.is_empty() else "%d fallos" % bad.size(), ids.size(), Practices.all().size()])
	get_tree().quit(1 if bad else 0)

func _read(dir: String, ext: String) -> String:
	var out := ""
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext) and not f in ["lessons.json", "practices.json"]:
			out += FileAccess.get_file_as_string(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		if d != "lessons":
			out += _read(dir + "/" + d, ext)
	return out

# ------------------------------------------------------------------ datos
func _lesson(hud: Node, l: Dictionary) -> void:
	_fields(l, LESSON)
	if not l.topic in Lessons.TOPICS:
		bad.append("%s: tema desconocido «%s»" % [l.id, l.topic])
	var ic: String = l.get("icon", "")
	var tex: Texture2D = UiTheme.glyph(ic.substr(6)) if ic.begins_with("glyph:") else UiTheme.icon(ic)
	if tex == null:
		bad.append("%s: no hay icono «%s»" % [l.id, ic])
	if l.has("spot") and not hud.parts.has(l.spot) and not hud.part_rect(l.spot).has_area():      # las de las mecánicas se esconden hasta que sirven
		bad.append("%s: no existe la parte de la interfaz «%s»" % [l.id, l.spot])
	var g: String = l.get("guide", "")
	if g != "" and Practices.get_def(g).is_empty() and not (g.begins_with("pin:build:") and Data.buildings.has(g.get_slice(":", 2))):
		bad.append("%s: «Guíame» no sabe qué es «%s»" % [l.id, g])
	_conditions(hud, l, ["when", "done", "until"])

func _practice(hud: Node, p: Dictionary, lessons: Dictionary) -> void:
	_fields(p, PRACTICE)
	for l in [p.lesson] + p.get("more", []):
		if not lessons.has(l):
			bad.append("práctica %s: no hay lección «%s»" % [p.id, l])
	if p.has("sys") and not Game.world.systems.get_system(p.sys).has_method("guide_practice"):
		bad.append("práctica %s: «%s» no da los pasos" % [p.id, p.sys])
	if not Lessons.all().any(func(l): return l.id == p.lesson and l.get("guide", "") == p.id):
		bad.append("práctica %s: su lección no la ofrece con «Guíame»" % p.id)
	_conditions(hud, p, ["when", "hold", "later", "done"])

func _fields(of: Dictionary, known: Array) -> void:
	for k in of:
		if not k in known:
			bad.append("%s: campo desconocido «%s»" % [of.id, k])

func _conditions(hud: Node, of: Dictionary, lists: Array) -> void:
	for list in lists:
		for c in of.get(list, []):
			for one in String(c).split("|"):
				one = one.trim_prefix("!")
				hud.tutorial.lessons.check(one)      # si no la conoce, deja un aviso
				if not _exists(one):
					bad.append("%s: «%s» no puede cumplirse nunca" % [of.id, one])

## Lo que el código puede apuntar como hecho: las señales, con «*» donde va un valor.
func _find_events() -> void:
	var r := RegEx.create_from_string("(tutorial_event\\.emit|did|on_event)\\(\"([^\"]+)\"")
	for m in r.search_all(source):
		var parts := m.get_string(2).split(":")
		for i in parts.size():
			if parts[i] == "" or "%" in parts[i]:
				parts[i] = "*"
		if m.get_string(1) == "on_event":
			parts.append("*")
		if parts[0] != "*":
			events.append(parts)

## ¿Existe eso de lo que habla la condición?
func _exists(c: String) -> bool:
	var a := c.split(":")
	var x := a[1] if a.size() > 1 else ""
	match a[0]:
		"quest", "quest_done": return Data.quests.main.values().any(func(list): return list.any(func(q): return q.id == x))
		"built": return Data.buildings.has(x)
		"have": return Data.items.has(x)
		"planet": return x in Data.planet_order
		"upgrade": return ('"upgrade": "%s"' % x) in source
		"sys": return a.size() > 2 and a[2] in _answers(x)
		"near": return ('"%s"' % x) in source
		"phase": return Array(x.split(",")).all(func(p): return Data.game.phases.any(func(f): return f.id == p))
		"flag":
			var f := c.substr(5)
			return ('"%s"' % f) in source or (f.begins_with("part_") and ('"%s"' % f.substr(5)) in source)
		"did":
			var d := c.substr(4)
			match d.get_slice(":", 0):
				"build": return Data.buildings.has(d.get_slice(":", 1))
				"window": return FileAccess.file_exists("res://scripts/ui/%s.gd" % d.get_slice(":", 1))
			var parts := d.split(":")      # «mode:lamp» también se apunta con «mode:lamp:trap»
			return events.any(func(e): return parts.size() <= e.size() and range(parts.size()).all(func(i): return e[i] in ["*", parts[i]]))
	return true

## Condiciones a las que responde una mecánica: lo que va entre comillas en sus funciones check().
func _answers(id: String) -> Array:
	if not answers.has(id):
		var dir := "res://scripts/systems/" + id
		var code := "\n" + FileAccess.get_file_as_string(dir + ".gd") if FileAccess.file_exists(dir + ".gd") else ""
		if DirAccess.dir_exists_absolute(dir):
			code += _read(dir, ".gd")
		var words := []
		for f in code.split("\nfunc "):
			if f.begins_with("check("):
				words.append_array(RegEx.create_from_string("\"([^\"]*)\"").search_all(f).map(func(m): return m.get_string(1).trim_suffix(":")))
		answers[id] = words
	return answers[id]

# ------------------------------------------------------------------ tamaño
func _fits(hud: Node) -> void:
	var card: Control = hud.tutorial.lessons.card
	for c in hud.status_box.get_children():
		c.visible = true
	await get_tree().process_frame
	var from: float = hud.part_rect("status").end.y
	var to: float = hud.part_rect("resources").position.y
	for lang in ["es", "en", "zh", "pt", "ko", "ja"]:
		TranslationServer.set_locale(lang)
		UiTheme.on_language_changed()
		var tallest := ["", 0.0]
		for l in Lessons.all():
			card.show_lesson(l)
			for i in 3:
				await get_tree().process_frame
			var r := card.get_global_rect()
			if r.size.y > tallest[1]:
				tallest = [l.id, r.size.y]
			if r.position.y < from or (to > from and r.end.y > to) or r.size.x > card.WIDTH + 60.0:
				bad.append("%s en %s: la tarjeta no cabe (%s)" % [l.id, lang, r])
			for part in ["title", "text", "do", "more"]:
				if "{" in Lessons.text(l.id, part):
					bad.append("%s en %s: falta un número en «%s»" % [l.id, lang, part])
		print("[repaso] %s: la tarjeta más alta es %s, %d px" % [lang, tallest[0], tallest[1]])
	card.dismiss()
