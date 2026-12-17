extends Node
## Idiomas: carga res://localization/<idioma>.json en el TranslationServer.
## Las claves que falten en un idioma caen al inglés y luego al español.

const LANGS := ["es", "en", "zh", "pt", "ko", "ja"]
const LANG_NAMES := {"es": "Español", "en": "English", "zh": "中文", "pt": "Português", "ko": "한국어", "ja": "日本語"}

var settings := ConfigFile.new()
var _tables: Dictionary = {}

func _ready() -> void:
	settings.load("user://settings.cfg")
	for lang in LANGS:
		_tables[lang] = _read(lang)
	var es: Dictionary = _tables.get("es", {})
	var en: Dictionary = _tables.get("en", {})
	for lang in LANGS:
		var t := Translation.new()
		t.locale = lang
		var table: Dictionary = _tables[lang]
		for key in es.keys():
			var txt = table.get(key, en.get(key, es[key]))
			t.add_message(key, txt)
		TranslationServer.add_translation(t)
	var lang: String = settings.get_value("general", "lang", "")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			lang = a.substr(7)
	if lang == "":
		lang = OS.get_locale_language()
		if not lang in LANGS:
			lang = "es"
	set_lang(lang)

func _read(lang: String) -> Dictionary:
	var path := "res://localization/%s.json" % lang
	if not FileAccess.file_exists(path):
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v is Dictionary else {}

func set_lang(lang: String) -> void:
	TranslationServer.set_locale(lang)
	settings.set_value("general", "lang", lang)
	settings.save("user://settings.cfg")

func lang() -> String:
	return TranslationServer.get_locale().substr(0, 2)

func t(key: String, args: Array = []) -> String:
	var s := tr(key)
	if args.size() > 0:
		s = s % args
	return s

## Nombre traducido de un ítem / edificio / pieza.
func item(id: String) -> String:
	return tr("item_" + id)

func get_setting(section: String, key: String, default_value = null):
	return settings.get_value(section, key, default_value)

func set_setting(section: String, key: String, value) -> void:
	settings.set_value(section, key, value)
	settings.save("user://settings.cfg")
