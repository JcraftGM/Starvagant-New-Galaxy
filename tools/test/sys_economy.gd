extends "res://tools/test/sys_test.gd"
## Economía con decisiones (docs/mecanicas/economy.md): tope, mejoras, vecindad, trueque, pistas,
## pinturas y encargos con racha.

var eco: GameSystem
var beacon := Vector3.ZERO
var heard: Array[String] = []

func run() -> void:
	Events.tutorial_event.connect(func(n): heard.append(n))
	eco = w.systems.get_system("economy")
	beacon = w.colony.find_one("beacon").global_position
	await _before()
	Game.guide_state["act1"] = true
	for q in Data.quests.main.fronda:
		if q.get("act1", false):
			Game.quest_state.done.append(q.id)
	await seconds(2.2)
	await _cap()
	await _modes()
	await _near()
	await _post()
	await _extras()
	await _orders()
	await _keep()

## En los primeros pasos no asoma nada.
func _before() -> void:
	ok(not eco.started() and not Game.has_flag("depot"), "al empezar, el Almacén no se ofrece")
	ok(eco.map_legend().is_empty() and eco.interaction(eco.post, Vector3.FORWARD).is_empty(), "ni se ve el puesto de trueque")
	ok(eco.quests().is_empty() and eco.state.get("board", {}).is_empty(), "ni hay encargos")
	ok(eco.place_hint("workshop", beacon + Vector3(8, 0, 0)).is_empty(), "ni se habla de vecinos")
	for c in ["full", "modes", "moded", "linked", "pair", "post_lost", "post", "orders"]:
		ok(not eco.check(c), "ni sale la lección de «%s»" % c)

func _cap() -> void:
	ok(Game.has_flag("depot"), "tras los primeros pasos se puede construir el Almacén")
	near(Game.storage, 200, "la baliza guarda 200 de cada cosa")
	give({"wood": 500})
	ok(Game.count("wood") == 200 and "eco:full:wood" in heard, "lo que pasa de 200 se pierde, y se avisa")
	heard.clear()
	give({"wood": 5})
	ok(not "eco:full:wood" in heard, "el aviso sale una sola vez")
	ok(eco.check("full"), "y su lección puede salir")
	Game.add_item("wood", 30, null, true)
	ok(Game.count("wood") == 230, "los premios entran aunque esté lleno")
	give({"wood": 5})
	ok(Game.count("wood") == 230, "y lo que ya se tiene no se pierde")
	give({"titanium_coin": 900})
	ok(Game.count("titanium_coin") >= 900, "los titanios no tienen tope")
	Game.inventory["wood"] = 230
	var shed := await build("warehouse", beacon + Vector3(-12, 0, 0))
	await seconds(1.2)
	near(Game.storage, 400, "cada Almacén suma 200")
	ok(not eco.check("full"), "con sitio de sobra se olvida el aviso")
	w.hud.open_station(shed)
	await frames(3)
	ok(w.hud.window != null, "el Almacén abre su panel")
	w.hud.close_window()
	w.colony.remove(shed)
	await seconds(1.2)
	near(Game.storage, 200, "sin él, vuelve a 200")
	ok(Game.count("wood") >= 230, "pero nada de lo guardado se pierde")
	Game.inventory["wood"] = 0

func _modes() -> void:
	Game.set_flag("part_reactor")
	Game.set_flag("part_heat_shield")
	Game.set_flag("part_antenna")
	Game.set_flag("planet_ceniza")
	give({"crystal": 20, "copper_wire": 30, "pollen": 20, "solar_cell": 4, "bioresin": 4, "sap": 20, "obsidian": 8, "iron_plate": 20, "circuit": 8})
	var sun := await build("solar", beacon + Vector3(0, 0, 12))
	ok(eco.check("modes") and not eco.check("moded"), "hay una mejora que elegir")
	var plain := await _day(sun)
	ok(sun.set_mode("blue") and "mode:solar:blue" in heard, "se instala el espejo azul")
	near(await _day(sun) / plain, 1.06, "el espejo azul rinde un 6 % más al día", 0.03)
	Clock.hour = 6.0
	var blue: float = sun.output()
	ok(sun.set_mode("pink"), "se cambia por el rosa")
	ok(blue > sun.output() * 1.3, "de mañana rinde más el azul")
	near(await _day(sun) / plain, 1.06, "el espejo rosa rinde un 6 % más al día", 0.03)
	ok(eco.check("moded"), "y se sabe que ya hay una")
	var ex := await build("extractor", beacon + Vector3(14, 0, 6))
	ex.efficiency = 1.0
	near(ex.pace(), 1.0, "un extractor nuevo va a su paso")
	ex.set_mode("double")
	near(ex.pace(), 1.36, "con doble turno, un 36 % más")
	near(ex.consumption(), 7.7, "y gasta un 54 % más")
	ex.set_mode("deep")
	near(ex.pace(), 0.65, "con broca honda va más despacio")
	ok("titanium" in ex.auto_kinds() and "sulfur" in ex.auto_kinds(), "pero saca titanio y azufre")
	var gh := await build("greenhouse", beacon + Vector3(-14, 0, 8))
	gh.set_mode("pink")
	near(gh.crop_factor("night"), 0.0, "con luz rosa el invernadero para de noche")
	near(gh.crop_factor("pink"), 4.0, "y con OMEGA crece cuatro veces más")
	gh.set_mode("sap")
	ok(gh.makes("night").has("sap") and not gh.makes("night").has("fiber"), "con la otra, de noche da savia")
	ok(gh.makes("blue").has("fiber"), "y de día, fibra")
	for b in [sun, ex, gh]:
		w.colony.remove(b)

## Lo que da un panel solar en un día entero.
func _day(b: Node) -> float:
	var sum := 0.0
	for i in 92:
		Clock.hour = i * Clock.day_hours / 92.0
		sum += b.output()
	return sum

func _near() -> void:
	ok(eco.feeds("harvester", "workshop") and eco.feeds("refinery", "workshop"), "la Cosechadora y la Refinería abastecen al Taller")
	ok(not eco.feeds("solar", "workshop") and not eco.feeds("workshop", "workshop"), "y un panel no")
	heard.clear()
	var shop := await build("workshop", beacon + Vector3(0, 0, -16))
	near(shop.pace(), 1.0, "el Taller solo va a su paso")
	var at: Vector3 = shop.global_position
	ok(eco.place_hint("refinery", at + Vector3(5, 0, 0)).get("text", "").contains("15"), "al colocar la vecina se avisa del +15 %")
	ok(eco.place_hint("refinery", at + Vector3(12, 0, 0)).is_empty(), "y lejos no")
	var ref := await build("refinery", at + Vector3(5, 0, 0))
	await seconds(1.2)
	near(shop.pace(), 1.15, "con la Refinería al lado, un 15 % más")
	ok("eco:linked:workshop" in heard and eco.check("linked"), "y se avisa")
	w.hud.open_station(shop)
	await frames(3)
	w.hud.close_window()
	w.colony.remove(ref)
	await seconds(1.2)
	near(shop.pace(), 1.0, "sin ella, como antes")

func _post() -> void:
	ok(Vector2(eco.post.x - beacon.x, eco.post.z - beacon.z).length() > 30.0, "la sonda está lejos de la baliza")
	Game.inventory["copper_wire"] = 0
	await move(eco.post + Vector3(0, 0, 3.0))
	await seconds(1.3)
	ok(eco.here.get("known", false) and eco.check("post_lost"), "al pasar cerca sale en el mapa")
	ok(not eco.map_legend().is_empty(), "y en la leyenda")
	ok(not w.player.target_act.is_empty() and w.player.target_act.get("no", "") != "", "sin materiales dice qué falta")
	give({"copper_wire": 4, "circuit": 2, "scrap": 6})
	await seconds(0.3)
	await press("interact")
	await seconds(3.6)
	ok(eco.is_open() and "eco:post" in heard, "con ellos se repara manteniendo E")
	await seconds(0.3)
	await press("interact")
	ok(w.hud.window != null, "y después se comercia")
	w.hud.close_window()
	var p := Vector2(w.player.global_position.x - eco.post.x, w.player.global_position.z - eco.post.z).length()
	var pushed: Vector3 = w.resolve_collision(eco.post + Vector3(0.3, 0, 0), 0.4)
	ok(p > 1.5 and Vector2(pushed.x - eco.post.x, pushed.z - eco.post.z).length() > 1.9, "no se atraviesa")
	# Precios
	Game.inventory["titanium_coin"] = 500
	Game.inventory["titanium"] = 0
	ok("titanium" in eco.goods() and not "ice" in eco.goods(), "se vende lo de los planetas conocidos")
	near(eco.buy_price("titanium"), 2.4 * 5 * 1.3, "lo de fuera vale un 30 % más", 0.6)
	near(eco.buy_price("wood"), 0.6 * 10 * 0.7, "lo de aquí, un 30 % menos", 0.6)
	var first: int = eco.buy_price("titanium")
	ok(eco.buy("titanium") and Game.count("titanium") == 5 and Game.count("titanium_coin") == 500 - first, "se compra un lote")
	near(eco.index("titanium"), 1.1, "y sube un 10 %")
	eco.sell("titanium")
	near(eco.index("titanium"), 0.99, "al vender baja")
	var h := Clock.day
	Clock.day += 1
	near(eco.index("titanium"), 1.0, "en un día vuelve a su sitio")
	Clock.day = h
	# No hay dinero gratis: comprar y vender lo mismo siempre pierde
	for id in eco.goods():
		ok(eco.sell_price(id) < eco.buy_price(id), "comprar y vender %s no da dinero" % id)
	var made := 0
	give({"iron_plate": 200})
	for i in 12:
		made += eco.sell_price("iron_plate")
		eco.sell("iron_plate")
	ok(eco.sell_price("iron_plate") < eco.buy_price("iron_plate") and made < 60, "vender mucho de lo mismo hunde el precio (%d)" % made)
	ok("eco:buy:titanium" in heard and "eco:sell:iron_plate" in heard, "y se avisa de cada trato")

func _extras() -> void:
	Game.inventory["titanium_coin"] = 500
	var n: int = eco.hidden_echoes().size()
	ok(n > 0, "quedan ecos por encontrar")
	var id: String = eco.hidden_echoes()[0].id
	ok(eco.buy_hint() and id in eco.here.hints and eco.hidden_echoes().size() == n - 1, "la pista marca el eco más cercano")
	ok(eco.map_legend().size() == 2, "y sale en el mapa")
	w.hud.toggle_window("map") if w.hud.has_method("toggle_window") else w.hud.press_action("map")
	await frames(4)
	if w.hud.window:
		w.hud.close_window()
	var had: int = Game.count("titanium_coin")
	ok(eco.use_paint("riko", "alfa") and Game.count("titanium_coin") == had - 30, "la pintura de RIKO se paga")
	ok(eco.use_paint("riko", "") and eco.use_paint("riko", "alfa") and Game.count("titanium_coin") == had - 30, "y se paga una sola vez")
	for g in ["bld", "ship"]:
		ok(eco.use_paint(g, "omega"), "se pinta " + g)
	await frames(3)
	Game.inventory["titanium_coin"] = 0
	ok(not eco.use_paint("riko", "fronda") and eco.painted("riko") == "alfa", "sin titanios no se pinta")
	w.hud.open_window(_panel())
	await frames(3)
	w.hud.close_window()

func _panel() -> Control:
	var p: Control = load("res://scripts/ui/trade_panel.gd").new()
	p.eco = eco
	return p

func _orders() -> void:
	heard.clear()
	ok(eco.check("orders") and eco.state.board.offers.size() == 3, "hay tres encargos al día")
	var kinds := {}
	for d in 12:
		Clock.day += 1
		await seconds(1.1)
		for o in eco.state.board.offers:
			kinds[o.kind] = true
			ok(o.pay >= 4 and o.pay <= 45 and int(o.n) >= 2, "encargo razonable: %s" % str(o))
			ok(not eco.order_title(o).contains("{"), "con su texto: " + eco.order_title(o))
	ok(kinds.size() == 4, "salen los cuatro tipos (%s)" % str(kinds.keys()))
	w.hud.open_station(w.colony.find_one("beacon"))
	await frames(3)
	w.hud.close_window()
	# Entregar, con racha
	var paid := []
	for i in 6:
		Clock.day += 1
		await seconds(1.1)
		var o := {"id": "order_t%d" % i, "kind": "raw", "by": "ai", "item": "stone", "n": 10, "pay": 20, "obj": [{"t": "have", "v": "stone", "n": 10}, {"t": "deliver", "v": "stone", "n": 1}]}
		eco.state.board.offers.append(o)
		ok(eco.take_order(o) and not eco.take_order(o), "se acepta uno cada vez")
		Game.inventory["stone"] = 0
		ok(Quests.active().any(func(q): return q.id == o.id), "sale en las misiones")
		ok(not eco.deliver(), "sin el material no se entrega")
		give({"stone": 12})
		var before: int = Game.count("titanium_coin")
		await seconds(0.6)
		ok(not eco.order().is_empty(), "tener el material no basta: hay que entregarlo")
		ok(eco.deliver() and Game.count("stone") == 2, "se entrega en la baliza")
		paid.append(Game.count("titanium_coin") - before)
	ok(paid == [20, 22, 24, 26, 28, 30], "cada encargo seguido paga un 10 %% más, hasta el 50 %% (%s)" % str(paid))
	ok("eco:order_take" in heard and "eco:order_done" in heard, "y se avisa")
	# Cosechar
	var g := {"id": "order_g", "kind": "gather", "by": "ai", "thing": "tree", "n": 3, "pay": 10, "obj": [{"t": "harvest", "v": "tree", "n": 3}]}
	eco.state.board.offers.append(g)
	eco.take_order(g)
	var had: int = Game.count("titanium_coin")
	for i in 3:
		Events.harvested.emit("tree", w.player.global_position) if Events.has_signal("harvested") else null
		Quests.on_event("harvest", "tree", 1)
	await seconds(0.6)
	ok(eco.order().is_empty() and Game.count("titanium_coin") - had == 15, "el de recoger se cobra solo (%d)" % (Game.count("titanium_coin") - had))
	# Fuera de plazo
	Clock.day += 1
	await seconds(1.1)
	eco.take_order(eco.state.board.offers[0])
	Clock.day += 1
	await seconds(1.2)
	ok(eco.order().is_empty() and eco.streak() == 0, "si se acaba el tiempo se pierde la racha, y nada más")

func _keep() -> void:
	eco.take_order(eco.state.board.offers[0])
	var id: String = eco.order().id
	Game.inventory["wood"] = 180
	await build("warehouse", beacon + Vector3(-12, 0, 0))
	await seconds(1.2)
	await reload()
	eco = w.systems.get_system("economy")
	await seconds(1.2)
	ok(eco.is_open() and eco.here.hints.size() == 1, "el puesto y las pistas se guardan")
	ok(eco.painted("riko") == "alfa" and eco.owns("ship", "omega"), "las pinturas también")
	ok(eco.order().get("id", "") == id, "y el encargo en curso")
	near(Game.storage, 400, "y el Almacén sigue contando")
	await travel("ceniza")
	eco = w.systems.get_system("economy")
	await seconds(1.2)
	near(Game.storage, 400, "el Almacén de FRONDA cuenta también en CENIZA")
	ok(not eco.is_open() and eco.here.sites.has("post"), "cada planeta tiene su sonda")
	ok(eco.is_local("titanium") and not eco.is_local("pollen"), "aquí el titanio es de casa y el polen, de fuera")
	near(eco.buy_price("pollen"), 1.6 * 5 * 1.3, "y se nota en el precio", 0.6)
	ok(eco.order().get("id", "") == id, "el encargo viaja con RIKO")
