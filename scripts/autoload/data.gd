extends Node
## Carga los datos del juego (JSON en res://data). Todo el contenido es data-driven
## para poder añadir planetas, edificios o misiones sin tocar código.

var game: Dictionary = {}
var items: Dictionary = {}
var buildings: Dictionary = {}
var recipes: Dictionary = {}
var planets: Dictionary = {}
var planet_order: Array = []
var quests: Dictionary = {}
var robots: Dictionary = {}
var dialogue: Dictionary = {}
var _systems: Dictionary = {}

func _ready() -> void:
	game = _load("res://data/game.json")
	items = _load("res://data/items.json")
	buildings = _load("res://data/buildings.json")
	recipes = _load("res://data/recipes.json")
	quests = _load("res://data/quests.json")
	robots = _load("res://data/robots.json")
	for id in ["fronda", "ceniza", "nacar", "umbra"]:
		var p := _load("res://data/planets/%s.json" % id)
		if not p.is_empty():
			planets[id] = p
			planet_order.append(id)

func _load(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var v = JSON.parse_string(txt)
	if v == null:
		push_error("JSON inválido: " + path)
		return {}
	return v

## Números de una mecánica (data/systems/<id>.json).
func system(id: String) -> Dictionary:
	if not _systems.has(id):
		_systems[id] = _load("res://data/systems/%s.json" % id)
	return _systems[id]

func planet(id: String) -> Dictionary:
	return planets.get(id, {})

func building(id: String) -> Dictionary:
	return buildings.get(id, {})

func item_color(id: String) -> Color:
	return Color(items.get(id, {}).get("color", "#ffffff"))

func item_icon(id: String) -> String:
	return items.get(id, {}).get("icon", "•")
