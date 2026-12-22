class_name Kinds
extends RefCounted
## Comportamiento de cada tipo de "cosa" del mundo: cuánto tarda en cosecharse,
## qué da, en qué fase del día, si choca y cuándo reaparece (horas de juego).

const T := {
	"tree":      {"time": 2.2, "yield": {"wood": 4}, "bonus": ["fiber", 0.3, 1], "energy": 2.0, "respawn": 30.0, "collide": 0.55, "verb": "act_cut", "scale": [0.8, 1.25]},
	"giant":     {"collide": 1.9, "solid": true, "scale": [0.9, 1.2]},
	"glowtree":  {"time": 1.8, "yield": {"sap": 2}, "need": ["night"], "alt": {"wood": 2}, "energy": 1.5, "respawn": 23.0, "collide": 0.45, "verb": "act_tap", "scale": [0.85, 1.2]},
	"bush":      {"time": 1.0, "yield": {"fiber": 3}, "energy": 0.5, "respawn": 18.0, "collide": 0.0, "verb": "act_gather", "scale": [0.8, 1.3]},
	"flower":    {"time": 0.8, "yield": {"pollen": 2}, "need": ["pink", "mixed"], "alt": {"fiber": 1}, "double": "mixed", "energy": 0.3, "respawn": 14.0, "collide": 0.0, "verb": "act_gather", "scale": [0.9, 1.4]},
	"shroom":    {"time": 1.0, "yield": {"sap": 1}, "need": ["night"], "alt": {"fiber": 1}, "energy": 0.4, "respawn": 16.0, "collide": 0.0, "verb": "act_gather", "scale": [0.8, 1.4]},
	"rock":      {"time": 2.0, "yield": {"stone": 3}, "energy": 2.0, "respawn": 46.0, "collide": 0.9, "verb": "act_mine", "scale": [0.7, 1.3]},
	"ore_iron":  {"time": 3.0, "yield": {"iron_ore": 4}, "bonus": ["stone", 0.5, 1], "energy": 3.0, "respawn": 46.0, "collide": 1.1, "verb": "act_mine", "scale": [0.8, 1.2]},
	"ore_copper":{"time": 3.0, "yield": {"copper_ore": 4}, "bonus": ["stone", 0.5, 1], "energy": 3.0, "respawn": 46.0, "collide": 1.1, "verb": "act_mine", "scale": [0.8, 1.2]},
	"crystal":   {"time": 2.5, "yield": {"crystal": 2}, "need": ["blue", "mixed"], "double": "mixed", "energy": 2.0, "respawn": 40.0, "collide": 0.8, "verb": "act_mine", "scale": [0.8, 1.3]},
	"log":       {"time": 1.6, "yield": {"wood": 3}, "bonus": ["sap", 0.25, 1], "energy": 1.0, "respawn": 60.0, "collide": 0.7, "verb": "act_cut", "scale": [0.8, 1.1]},
	"scrap":     {"time": 1.8, "yield": {"scrap": 3}, "bonus": ["copper_ore", 0.4, 2], "energy": 1.0, "respawn": -1.0, "collide": 0.6, "verb": "act_salvage", "scale": [0.8, 1.3]},
	"probe":     {"time": 2.5, "yield": {"titanium_coin": 8, "scrap": 2}, "bonus": ["circuit", 0.5, 1], "energy": 1.0, "respawn": -1.0, "collide": 1.1, "verb": "act_search", "lore": "probe", "scale": [1.0, 1.0]},
	"hollow":    {"time": 2.0, "loot": [["sap", 2], ["fiber", 4], ["crystal", 1], ["scrap", 3], ["titanium_coin", 5]], "energy": 1.0, "respawn": -1.0, "collide": 0.0, "verb": "act_search", "scale": [1.0, 1.2]},
	"altar":     {"time": 3.0, "yield": {"crystal": 3}, "energy": 1.0, "respawn": -1.0, "collide": 2.3, "verb": "act_study", "lore": "echo", "scale": [1.0, 1.0]},
	"ruin":      {"collide": 0.7, "solid": true, "scale": [0.9, 1.2]},
	"arch":      {"collide": 0.0, "solid": true, "pillars": true, "scale": [1.0, 1.1]},
	"core":      {"time": 2.0, "yield": {"robot_core": 1}, "energy": 0.0, "respawn": -1.0, "collide": 0.6, "verb": "act_take", "scale": [1.0, 1.0]},
	"echo":      {"time": 1.5, "yield": {}, "energy": 0.0, "respawn": -1.0, "collide": 0.0, "verb": "act_listen", "lore": "echo", "scale": [1.0, 1.0]},
	"part":      {"time": 3.0, "yield": {}, "energy": 0.0, "respawn": -1.0, "collide": 3.0, "verb": "act_recover", "scale": [1.0, 1.0]},
	"pebble":    {"collide": 0.0},
	# Planetas 2-4
	"sulfur":    {"time": 2.0, "yield": {"sulfur": 3}, "energy": 2.0, "respawn": 40.0, "collide": 0.8, "verb": "act_mine", "scale": [0.8, 1.3]},
	"obsidian":  {"time": 2.6, "yield": {"obsidian": 3}, "energy": 2.5, "respawn": 46.0, "collide": 0.9, "verb": "act_mine", "scale": [0.8, 1.4]},
	"titanium":  {"time": 3.2, "yield": {"titanium": 3}, "bonus": ["iron_ore", 0.5, 2], "energy": 3.0, "respawn": 46.0, "collide": 1.1, "verb": "act_mine", "scale": [0.8, 1.2]},
	"ashtree":   {"time": 2.0, "yield": {"wood": 2}, "bonus": ["sulfur", 0.3, 1], "energy": 2.0, "respawn": 40.0, "collide": 0.5, "verb": "act_cut", "scale": [0.8, 1.2]},
	"vent":      {"collide": 1.0, "solid": true, "scale": [0.9, 1.2]},
	"ice":       {"time": 1.6, "yield": {"ice": 3}, "energy": 1.5, "respawn": 30.0, "collide": 0.9, "verb": "act_mine", "scale": [0.8, 1.4]},
	"pearl":     {"time": 2.4, "yield": {"pearl": 1}, "need": ["night", "mixed"], "alt": {"ice": 1}, "energy": 1.0, "respawn": 40.0, "collide": 0.6, "verb": "act_gather", "scale": [0.9, 1.2]},
	"coral":     {"time": 2.0, "yield": {"crystal": 2}, "bonus": ["cold_plasma", 0.15, 1], "energy": 2.0, "respawn": 40.0, "collide": 0.7, "verb": "act_mine", "scale": [0.8, 1.3]},
	"frost":     {"time": 1.8, "yield": {"wood": 2}, "bonus": ["ice", 0.5, 1], "energy": 1.5, "respawn": 30.0, "collide": 0.5, "verb": "act_cut", "scale": [0.8, 1.2]},
	"exotic":    {"time": 3.0, "yield": {"exotic_matter": 2}, "need": ["mixed", "night"], "alt": {"crystal": 1}, "energy": 3.0, "respawn": 46.0, "collide": 0.9, "verb": "act_mine", "scale": [0.8, 1.3]},
	"shard":     {"time": 3.5, "yield": {"node_shard": 1}, "energy": 2.0, "respawn": -1.0, "collide": 1.0, "verb": "act_recover", "scale": [1.0, 1.0]},
	"stormtree": {"time": 2.2, "yield": {"wood": 3}, "bonus": ["exotic_matter", 0.1, 1], "energy": 2.0, "respawn": 40.0, "collide": 0.5, "verb": "act_cut", "scale": [0.8, 1.3]},
}

static func get_kind(k: String) -> Dictionary:
	return T.get(k, {})

## ¿Da lo suyo con esta luz? (los cristales, con la azul o la mezcla; la savia, de noche…)
static func opens(k: String, phase: String) -> bool:
	var need: Array = T.get(k, {}).get("need", [])
	return need.is_empty() or phase in need

static func interactive(k: String) -> bool:
	var d: Dictionary = T.get(k, {})
	return d.has("time")

static func collide_radius(k: String) -> float:
	return T.get(k, {}).get("collide", 0.0)
