extends Node
## Bus de señales global.

signal inventory_changed
signal item_gained(id: String, amount: int, world_pos: Vector3)
## Unidades que no cabían en los almacenes y se han perdido.
signal item_lost(id: String, amount: int)
signal toast(text: String, color: Color)
signal say(speaker: String, text: String)
signal phase_changed(phase: String)
signal hour_changed(hour: int)
signal day_changed(day: int)
signal unlocked(flag: String)
signal part_found(part: String)
signal building_placed(id: String, node: Node)
signal quest_updated
signal energy_changed(value: float, max_value: float)
signal power_changed(produced: float, consumed: float, stored: float, capacity: float)
signal planet_ready(planet_id: String)
signal request_travel(planet_id: String)
signal open_station(building: Node)
signal companions_changed
signal window_opened(kind: String)
## Algo digno de recordar («night», «rift», «route»…). Lo guarda Game.note(): de ahí salen las
## frases de los robots.
signal happened(what: String, data: Dictionary)
## Cualquier acción que cuenta para misiones o lecciones: «harvest:tree», «craft:bioresin»,
## «build:workshop», «echo:», «core:», «chispa:»…
signal tutorial_event(kind: String)
