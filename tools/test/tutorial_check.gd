extends Node
## Repaso de los tutoriales sin jugar (unos 15 s). Conviene pasarlo al tocar misiones,
## edificios o textos, porque avisa de lo que se ha quedado viejo:
##   · cada lección usa condiciones que existen y nombra misiones, edificios, mejoras… reales
##   · su icono y la parte de la interfaz que ilumina existen
##   · su tarjeta cabe en pantalla, sin pisar los paneles, en los seis idiomas
## Uso: godot --headless --fixed-fps 60 --path . -- --tutocheck
## Termina con «[repaso] BIEN» o con la lista de fallos.

const Lessons := preload("res://scripts/tutorial/lessons.gd")

class Ear extends Logger:
	var heard: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		heard.append("%s (%s:%d)" % [rationale if rationale != "" else code, file, line])

var bad: Array[String] = []
var source := ""               # todo el código y los datos, para buscar señales y banderas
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
	var ids := {}
	for l in Lessons.all():
		if ids.has(l.id):
			bad.append("%s: repetida" % l.id)
		ids[l.id] = true
		_lesson(hud, l)
	await _fits(hud)
	for t in ear.heard:
		bad.append("aviso del motor: " + t)
	for b in bad:
		print("[repaso] MAL ", b)
	print("[repaso] %s: %d lecciones" % ["BIEN" if bad.is_empty() else "%d fallos" % bad.size(), ids.size()])
	get_tree().quit(1 if bad else 0)

func _read(dir: String, ext: String) -> String:
	var out := ""
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext) and f != "lessons.json":
			out += FileAccess.get_file_as_string(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		if d != "lessons":
			out += _read(dir + "/" + d, ext)
	return out

# ------------------------------------------------------------------ datos
func _lesson(hud: Node, l: Dictionary) -> void:
	if not l.topic in Lessons.TOPICS:
		bad.append("%s: tema desconocido «%s»" % [l.id, l.topic])
	var ic: String = l.get("icon", "")
	var tex: Texture2D = UiTheme.glyph(ic.substr(6)) if ic.begins_with("glyph:") else UiTheme.icon(ic)
	if tex == null:
		bad.append("%s: no hay icono «%s»" % [l.id, ic])
	if l.has("spot") and not hud.parts.has(l.spot) and not hud.part_rect(l.spot).has_area():      # las de las mecánicas se esconden hasta que sirven
		bad.append("%s: no existe la parte de la interfaz «%s»" % [l.id, l.spot])
	for list in ["when", "done", "until"]:
		for c in l.get(list, []):
			for one in String(c).split("|"):
				one = one.trim_prefix("!")
				hud.tutorial.lessons.check(one)      # si no la conoce, deja un aviso
				if not _exists(one):
					bad.append("%s: «%s» no puede cumplirse nunca" % [l.id, one])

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
		"sys": return Game.world.systems.get_system(x) != null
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
			# Un aviso con hueco («rift:rest:%d») vale para todos los de su familia
			if d.contains(":") and ('tutorial_event.emit("%s%%' % d.left(d.rfind(":") + 1)) in source:
				return true
			return ['did("%s', 'tutorial_event.emit("%s', 'on_event("%s'].any(func(s): return (s % d) in source) \
				or ('tutorial_event.emit("%s:" + ' % d.get_slice(":", 0)) in source      # «light_fill:» + color
	return true

# ------------------------------------------------------------------ tamaño
func _fits(hud: Node) -> void:
	var card: Control = hud.tutorial.lessons.card
	var from: float = hud.part_rect("battery").end.y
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
