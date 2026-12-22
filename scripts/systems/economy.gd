extends GameSystem
## Economía con decisiones (docs/mecanicas/economy.md): tope de recursos, vecindad entre
## máquinas, puestos de trueque, pinturas, pistas de ecos y encargos de la colonia con racha.
## Las mejoras A o B viven en data/buildings.json y las aplica building.gd.
##
## state: told (SOLA ya habló de las sondas), paints {grupo: pintura}, owned [«grupo:pintura»],
##        streak, board {day, planet, offers}, order (el encargo en curso), orders_done
## here:  post (puesto reparado), known (sale en el mapa), market {objeto: {x, at}}, hints [ids de eco]

const BuildingScript := preload("res://scripts/entities/building.gd")
const Guide := preload("res://scripts/tutorial/guide.gd")
const TradePanel := preload("res://scripts/ui/trade_panel.gd")
const OrdersBoard := preload("res://scripts/ui/orders_board.gd")
const Fx := preload("res://scripts/entities/fx.gd")
const POST_SOLID := 1.7
const POST_COLOR := Color("ff8a3d")
const ECHO_COLOR := Color("c79cff")

static var _in := {}           # edificio -> lo que gastan sus recetas
static var _out := {}          # edificio -> lo que puede sacar

var post := Vector3.ZERO
var post_node: Node3D
var _t := 0.0
var _watching := false         # ya está todo montado: lo que cambie desde ahora es cosa del jugador
var _supplier := {}            # edificio -> el vecino que lo abastece
var _warned := {}              # recursos llenos de los que ya se ha avisado
var _link: MeshInstance3D      # une el fantasma con el vecino al construir
var _link_to: Node3D = null

## Nada de esto asoma en los primeros pasos: empieza cuando se acaban, en cualquier modo de guía.
func started() -> bool:
	var p := Quests.act1_progress()
	return p[0] >= p[1]

func provides() -> Array:
	return ["machine"]

func setup() -> void:
	Game.storage = 0
	_count_storage()
	Events.item_lost.connect(_on_lost)
	Events.building_placed.connect(func(_id, _n): _relink())
	for g in cfg.paints.groups:
		Models.paint(g, _paint_color(state.get("paints", {}).get(g, "")))
	world.player.model.pintar()
	_relink()
	_build_post()
	_check_board()
	_watching = true

func tick(delta: float) -> void:
	_show_link()
	_t -= delta
	if _t > 0.0:
		return
	_t = 1.0
	if started() and not Game.has_flag("depot"):
		Game.set_flag("depot")
	_count_storage()
	_relink()
	_find_post()
	_check_board()
	_check_deadline()

func mult(_what: String, who: Variant) -> float:
	return cfg.neighbour.boost if _supplier.has(who) else 1.0

func check(cond: String) -> bool:
	match cond:
		"full": return not _warned.is_empty()
		"modes": return started() and world.colony.buildings.any(func(b): return b.mode() == "" and b.def.get("modes", {}).values().any(func(m): return Game.has_flag(m.get("unlock", ""))))
		"moded": return world.colony.buildings.any(func(b): return b.mode() != "")
		"linked": return not _supplier.is_empty()
		"pair": return started() and _supplier.is_empty() and _could_link()
		"post_lost": return here.get("known", false) and not here.get("post", false)
		"post": return here.get("post", false)
		"orders": return orders_open() and state.get("board", {}).get("offers", []).size() > 0
	return false

# ------------------------------------------------------------------ tope de recursos
## 200 con la baliza y 200 más por cada Almacén, esté en el planeta que esté: RIKO lleva
## consigo lo que tiene.
func _count_storage() -> void:
	var n: int = Data.building("beacon").storage
	for b in world.colony.buildings:
		if b.id != "beacon":
			n += int(b.def.get("storage", 0))
	for pid in Game.planets_state:
		if pid != Game.planet_id:
			n += warehouses(pid)
	if n != Game.storage:
		Game.storage = n
		Events.inventory_changed.emit()      # lo que estaba lleno puede haber dejado de estarlo
	for id in _warned.keys():
		if Game.room(id) > n * 0.1:
			_warned.erase(id)

## Lo que guardan los almacenes de una colonia en la que no está RIKO.
static func warehouses(pid: String) -> int:
	var n := 0
	for e in Game.planets_state.get(pid, {}).get("buildings", []):
		if e.id != "beacon":
			n += int(Data.building(e.id).get("storage", 0))
	return n

func _on_lost(id: String, _amount: int) -> void:
	if _warned.has(id):
		return
	_warned[id] = true
	Events.toast.emit(tr("eco_lost").format({"x": tr("item_" + id), "n": Game.storage}), UiTheme.RED)
	Events.tutorial_event.emit("eco:full:" + id)

# ------------------------------------------------------------------ vecindad
## Lo que gastan las recetas de un edificio.
static func inputs(id: String) -> Dictionary:
	if not _in.has(id):
		var out := {}
		for r in Data.recipes.get(Data.building(id).get("station", ""), []):
			out.merge(r.get("in", {}))
		_in[id] = out
	return _in[id]

## Lo que saca un edificio: su producto, lo que recoge o lo que fabrica.
static func outputs(id: String) -> Dictionary:
	if not _out.has(id):
		var d := Data.building(id)
		var out: Dictionary = d.get("produce", {}).duplicate()
		for m in d.get("modes", {}).values():
			for k in m.get("night_swap", {}).values():
				out[k] = 1
		if d.has("auto"):
			var kinds: Array = d.auto.kinds.duplicate()
			for m in d.get("modes", {}).values():
				kinds.append_array(m.get("kinds", []))
			for k in Kinds.T:
				if kinds.any(func(x): return k == x or k.begins_with(x + "_")):
					out.merge(Kinds.T[k].get("yield", {}))
		for r in Data.recipes.get(d.get("station", ""), []):
			out.merge(r.get("out", {}))
		_out[id] = out
	return _out[id]

static func feeds(from: String, to: String) -> bool:
	return from != to and outputs(from).keys().any(func(k): return inputs(to).has(k))

## El vecino que abastece a un edificio puesto en `pos`, o null.
func supplier_for(id: String, pos: Vector3, r: float, me: Node = null) -> Node:
	if inputs(id).is_empty():
		return null
	for b in world.colony.buildings:
		if b != me and _touching(b, pos, r) and feeds(b.id, id):
			return b
	return null

func _touching(b: Node, pos: Vector3, r: float) -> bool:
	return Vector2(b.global_position.x - pos.x, b.global_position.z - pos.z).length() < b.radius + r + cfg.neighbour.reach

func _relink() -> void:
	var before := _supplier
	_supplier = {}
	for b in world.colony.buildings:
		var s := supplier_for(b.id, b.global_position, b.radius, b)
		if s != null:
			_supplier[b] = s
			if _watching and not before.has(b):
				Events.tutorial_event.emit("eco:linked:" + b.id)

func _could_link() -> bool:
	var ids := {}
	for b in world.colony.buildings:
		ids[b.id] = true
	return ids.keys().any(func(a): return ids.keys().any(func(b): return feeds(a, b)))

func boost_pct() -> int:
	return roundi((cfg.neighbour.boost - 1.0) * 100.0)

func place_hint(id: String, pos: Vector3) -> Dictionary:
	_link_to = null
	if not started():
		return {}
	var d := Data.building(id)
	var r: float = d.get("radius", 2.0)
	var from := supplier_for(id, pos, r)
	if from != null:
		_link_to = from
		return {"text": tr("eco_near_from").format({"x": world.hud.tutorial.guide._a("bld_" + from.id), "n": boost_pct()}), "color": UiTheme.GREEN}
	for b in world.colony.buildings:
		if not _supplier.has(b) and _touching(b, pos, r) and feeds(id, b.id):
			_link_to = b
			return {"text": tr("eco_near_to").format({"x": world.hud.tutorial.guide._a("bld_" + b.id), "n": boost_pct()}), "color": UiTheme.GREEN}
	if d.get("auto", {}).get("infinite", false) and world.colony.find_resource(pos, d.auto.kinds, d.auto.range).is_empty():
		return {"text": tr("eco_needs_deep"), "color": UiTheme.GOLD}
	return {}

## Una barra verde une lo que se está colocando con su vecino.
func _show_link() -> void:
	var bc: Node = world.hud.build_ctrl
	var on: bool = bc.active and bc.reason == "" and is_instance_valid(_link_to)
	if _link == null:
		if not on:
			return
		_link = MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = 0.09
		m.bottom_radius = 0.09
		m.height = 1.0
		m.radial_segments = 8
		_link.mesh = m
		_link.material_override = Fx._mat(Color(0.45, 1.0, 0.6, 0.85))
		_link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_link)
	_link.visible = on
	if on:
		var a: Vector3 = bc.ghost.global_position + Vector3.UP * 1.2
		var b := _link_to.global_position + Vector3.UP * 1.2
		var dir := b - a
		_link.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())).scaled_local(Vector3(1, dir.length(), 1)), (a + b) * 0.5)

# ------------------------------------------------------------------ el puesto de trueque
func sites(taken: Array) -> Array:
	return [place("post", cfg.post.r, cfg.post.site, taken)]

func _build_post() -> void:
	var p: Array = here.sites.post
	post = ground(Vector2(p[0], p[1]))
	if post_node:
		post_node.queue_free()
	post_node = MeshInstance3D.new()
	post_node.mesh = Models.mesh("post_open" if is_open() else "post_broken")
	post_node.position = post
	# De frente a quien llega desde la baliza
	var home := Vector2(world.gen.landing.x - p[0], world.gen.landing.y - p[1])
	post_node.rotation.y = atan2(home.x, home.y)
	add_child(post_node)
	if is_open():
		var l := OmniLight3D.new()
		l.position = Vector3(0, 3.2, 1.6)
		l.light_color = Color("ffcf8a")
		l.omni_range = 9.0
		l.light_energy = 1.3
		post_node.add_child(l)
	world.solids = world.solids.filter(func(s): return Vector2(s.x, s.y).distance_to(Vector2(p[0], p[1])) > 1.0)
	world.solids.append(Vector3(p[0], p[1], POST_SOLID))

func is_open() -> bool:
	return here.get("post", false)

## La sonda sale en el mapa cuando se pasa cerca o cuando SOLA la oye. La primera vez espera a que
## aparezca el Reactor: antes, con la búsqueda larga recién abierta, sería otra cosa más que atender.
func _find_post() -> void:
	if here.get("known", false) or world.interior != null or not started():
		return
	var near: bool = world.player.global_position.distance_to(post) < cfg.post.see
	var heard := false
	if state.get("told", false) or Game.has_flag("part_reactor"):
		var t := float(Game.guide_state.get("t", 0.0))
		heard = t - float(here.get_or_add("since", t)) > 40.0
	if not near and not heard:
		return
	here["known"] = true
	if not state.get("told", false):
		state["told"] = true
		Events.say.emit(Data.game.ai_name, tr("say_post_found"))
	else:
		Events.toast.emit(tr("eco_post_found"), POST_COLOR)

func interaction(pos: Vector3, _facing: Vector3) -> Dictionary:
	var d := Vector2(pos.x - post.x, pos.z - post.z).length() - POST_SOLID
	if d > 2.2 or not started():
		return {}
	if is_open():
		return {"dist": d, "pos": post, "text": tr("eco_post"), "act": open_trade}
	var out := {"dist": d, "pos": post, "text": tr("eco_post_fix"), "act": repair_post, "hold": cfg.post.hold, "extra": UiTheme.cost_text(cfg.post.cost)}
	if not Game.has_items(cfg.post.cost):
		out["no"] = tr("eco_post_need") + " " + UiTheme.cost_text(cfg.post.cost)
	return out

func repair_post() -> void:
	if is_open() or not Game.take_items(cfg.post.cost):
		return
	here["post"] = true
	here["known"] = true
	_build_post()
	world.add_child(Fx.ring(post + Vector3.UP * 0.3, POST_COLOR, 6.0))
	world.add_child(Fx.burst(post + Vector3.UP * 2.0, POST_COLOR, 30))
	Sfx.play("unlock", -3.0)
	Game.note("post", {})
	Events.say.emit(tr("speaker_probe"), tr("say_post_open"))
	Events.tutorial_event.emit("eco:post")

func open_trade() -> void:
	var p := TradePanel.new()
	p.eco = self
	world.hud.open_window(p)

func draw_map(map: Control) -> void:
	if here.get("known", false):
		_diamond(map.overlay, map._to_map(Vector2(post.x, post.z)), 7.0, POST_COLOR)
	for id in here.get("hints", []):
		var f: Dictionary = world.feature(id)
		if not f.is_empty() and not Game.planet_state().harvested.has(id):
			_diamond(map.overlay, map._to_map(f.pos), 6.0, ECHO_COLOR)

func map_legend() -> Array:
	var out := []
	if here.get("known", false):
		out.append([POST_COLOR, "eco_post"])
	if not here.get("hints", []).is_empty():
		out.append([ECHO_COLOR, "item_echo"])
	return out

func draw_radar(hud: Node, at: Callable) -> void:
	if here.get("known", false):
		_diamond(hud.radar, at.call(post), 5.0, POST_COLOR)
	for id in here.get("hints", []):
		var f: Dictionary = world.feature(id)
		if not f.is_empty() and not Game.planet_state().harvested.has(id):
			_diamond(hud.radar, at.call(Vector3(f.pos.x, 0, f.pos.y)), 4.5, ECHO_COLOR)

static func _diamond(on: Control, p: Vector2, r: float, c: Color) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	on.draw_colored_polygon(pts, c)
	pts.append(pts[0])
	on.draw_polyline(pts, Color(0, 0, 0, 0.7), 1.5)

# ------------------------------------------------------------------ precios
## ¿Se saca esto en el planeta en el que está RIKO? Lo de aquí vale menos; lo de fuera, más.
func is_local(id: String) -> bool:
	return Guide.natives(Game.planet_id).any(func(k): return Kinds.get_kind(k).get("yield", {}).has(id))

## Lo que han movido el precio las últimas compras y ventas; en un día vuelve a 1.
func index(id: String) -> float:
	var m: Dictionary = here.get("market", {}).get(id, {})
	if m.is_empty():
		return 1.0
	return lerpf(m.x, 1.0, clampf((Game.abs_hours() - float(m.at)) / cfg.market.recover_h, 0.0, 1.0))

func _worth(id: String) -> float:
	if id == "echo":
		return cfg.market.hint * index(id)
	var d: Dictionary = Data.items[id]
	var where: float = 1.0
	if d.has("from"):
		where = cfg.market.local if is_local(id) else cfg.market.foreign
	return d.value * d.lot * where * index(id)

## Titanios que cuesta un lote. price_buy y price_sell dejan que otra mecánica regatee.
func buy_price(id: String) -> int:
	return maxi(1, roundi(_worth(id) * world.systems.mult("price_buy", id)))

## Titanios que dan por un lote; 0 si ya no quieren más por hoy.
func sell_price(id: String) -> int:
	return roundi(_worth(id) * cfg.market.sell * world.systems.mult("price_sell", id))

func _move(id: String, by: float) -> void:
	here.get_or_add("market", {})[id] = {"x": clampf(index(id) * by, cfg.market.low, cfg.market.high), "at": Game.abs_hours()}

## Lo que se vende en un puesto: los materiales de los planetas que ya se conocen.
func goods() -> Array:
	return Data.items.keys().filter(func(i): return Data.items[i].has("from") and Game.has_flag("planet_" + Data.items[i].from))

func can_buy(id: String) -> bool:
	return Game.count("titanium_coin") >= buy_price(id)

func buy(id: String) -> bool:
	if not Game.take_items({"titanium_coin": buy_price(id)}):
		return false
	_move(id, cfg.market.up)
	Game.add_item(id, int(Data.items[id].lot), null, true)
	Sfx.play("pop", -4.0)
	Events.tutorial_event.emit("eco:buy:" + id)
	return true

func sell(id: String) -> bool:
	var pay := sell_price(id)
	if pay <= 0 or not Game.take_items({id: int(Data.items[id].lot)}):
		return false
	_move(id, cfg.market.down)
	Game.add_item("titanium_coin", pay)
	Sfx.play("pop", -4.0, 1.2)
	Events.tutorial_event.emit("eco:sell:" + id)
	return true

# ------------------------------------------------------------------ pistas de ecos y pinturas
## Los ecos de este planeta que nadie ha oído ni tienen pista, del más cercano al más lejano.
func hidden_echoes() -> Array:
	var me := Vector2(world.player.global_position.x, world.player.global_position.z)
	var out: Array = world.features.filter(func(f): return f.kind == "echo" and not Game.planet_state().harvested.has(f.id) and not f.id in here.get("hints", []))
	out.sort_custom(func(a, b): return a.pos.distance_to(me) < b.pos.distance_to(me))
	return out

func buy_hint() -> bool:
	var list := hidden_echoes()
	if list.is_empty() or not Game.take_items({"titanium_coin": buy_price("echo")}):
		return false
	_move("echo", cfg.market.up)
	reveal_echo(list[0].id)
	Sfx.play("scan", -4.0)
	world.hud.toast(tr("eco_hint_done"), ECHO_COLOR, "item_echo")
	Events.tutorial_event.emit("eco:hint")
	return true

## Deja un eco marcado en el mapa y en el radar hasta que se escuche.
func reveal_echo(id: String) -> void:
	if not id in here.get_or_add("hints", []):
		here.hints.append(id)

func paint_def(id: String) -> Dictionary:
	for p in cfg.paints.list:
		if p.id == id:
			return p
	return {}

func _paint_color(id: String) -> Color:
	var p := paint_def(id)
	return Color(p.color) if not p.is_empty() else Color.TRANSPARENT

func painted(group: String) -> String:
	return state.get("paints", {}).get(group, "")

func owns(group: String, id: String) -> bool:
	return id == "" or "%s:%s" % [group, id] in state.get("owned", [])

## Pone una pintura; la primera vez se paga y después es suya para siempre.
func use_paint(group: String, id: String) -> bool:
	if not owns(group, id):
		if not Game.take_items({"titanium_coin": int(cfg.paints.groups[group])}):
			return false
		state.get_or_add("owned", []).append("%s:%s" % [group, id])
		Events.tutorial_event.emit("eco:paint")
	state.get_or_add("paints", {})[group] = id
	Models.paint(group, _paint_color(id))
	if group == "riko":
		world.player.model.pintar()
		world.player.model.destello(_paint_color(id) if id != "" else Color.WHITE, 0.5, 0.6)
	Sfx.play("unlock", -8.0)
	return true

# ------------------------------------------------------------------ encargos de la colonia
func orders_open() -> bool:
	return started()

func order() -> Dictionary:
	return state.get("order", {})

func streak() -> int:
	return int(state.get("streak", 0))

## Lo que se cobra por un encargo con la racha de ahora.
func reward(o: Dictionary) -> int:
	return roundi(float(o.pay) * (1.0 + cfg.orders.streak * streak()))

func hours_left() -> float:
	return maxf(0.0, float(order().get("until", 0.0)) - Game.abs_hours())

## Cada día hay encargos nuevos, pensados para el planeta en el que está RIKO.
func _check_board() -> void:
	if not orders_open():
		return
	var b: Dictionary = state.get("board", {})
	if int(b.get("day", -1)) == Clock.day and b.get("planet", "") == Game.planet_id:
		return
	var r := RandomNumberGenerator.new()
	r.seed = hash([Game.seed_value, Game.planet_id, Clock.day, "orders"])
	var offers := []
	var used := {}
	var kinds := ["raw", "made", "gather", "chispa"]
	for i in range(kinds.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var k: String = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = k
	for k in kinds + ["raw", "raw"]:
		if offers.size() >= int(cfg.orders.per_day):
			break
		var o := _offer(k, r, used)
		if not o.is_empty():
			o["id"] = "order_%d_%s_%d" % [Clock.day, Game.planet_id, offers.size()]
			offers.append(o)
	state["board"] = {"day": Clock.day, "planet": Game.planet_id, "offers": offers}

func _offer(kind: String, r: RandomNumberGenerator, used: Dictionary) -> Dictionary:
	var c: Dictionary = cfg.orders
	var known := Data.planet_order.filter(func(p): return Game.has_flag("planet_" + p)).size()
	var worth: float = r.randf_range(c.worth[0], c.worth[1]) * (1.0 + c.per_planet * (known - 1))
	var o := {"kind": kind, "by": _asker(r)}
	match kind:
		"raw", "made":
			var list := (_raw() if kind == "raw" else _made()).filter(func(i): return not used.has(i))
			if list.is_empty():
				return {}
			var id: String = list[r.randi() % list.size()]
			used[id] = true
			var v: float = Data.items[id].value
			o["item"] = id
			o["n"] = clampi(roundi(worth / v), 2, int(c.most))
			o["pay"] = maxi(4, roundi(o.n * v * c.pay[kind]))
			o["obj"] = [{"t": "have", "v": id, "n": o.n}, {"t": "deliver", "v": id, "n": 1}]
		"gather":
			var list := Guide.natives(Game.planet_id).filter(func(k): return Kinds.get_kind(k).has("need") and not used.has(k))
			if list.is_empty():
				return {}
			var k: String = list[r.randi() % list.size()]
			used[k] = true
			var v := 0.0
			var y: Dictionary = Kinds.get_kind(k)["yield"]
			for i in y:
				v += Data.items.get(i, {}).get("value", 1.0) * y[i]
			o["thing"] = k
			o["n"] = clampi(roundi(worth / v), 3, 12)
			o["pay"] = maxi(4, roundi(o.n * v * c.pay.gather))
			o["obj"] = [{"t": "harvest", "v": k, "n": o.n}]
		"chispa":
			o["n"] = r.randi_range(c.chispa.n[0], c.chispa.n[1])
			o["pay"] = roundi(o.n * c.chispa.each * (1.0 + c.per_planet * (known - 1)))
			o["obj"] = [{"t": "chispa", "n": o.n}]
	return o

## Materiales que se recogen en este planeta.
func _raw() -> Array:
	return Data.items.keys().filter(func(i): return Data.items[i].has("from") and is_local(i))

## Lo que saben fabricar las estaciones de esta colonia.
func _made() -> Array:
	var out := {}
	for st in Data.recipes:
		if not world.colony.buildings.any(func(b): return b.station() == st):
			continue
		for r in Data.recipes[st]:
			if Game.has_flag(r.get("unlock", "")):
				for i in r.get("out", {}):
					if Data.items[i].has("value"):
						out[i] = true
	return out.keys()

func _asker(r: RandomNumberGenerator) -> String:
	return Game.companions[r.randi() % Game.companions.size()].id if not Game.companions.is_empty() else "ai"

func asker_name(o: Dictionary) -> String:
	return Data.robots[o.by].name if Data.robots.has(o.by) else Data.game.ai_name

func order_title(o: Dictionary) -> String:
	match o.kind:
		"gather": return tr("order_gather").format({"x": tr("thing_" + o.thing), "n": int(o.n)})
		"chispa": return tr("order_chispa").format({"n": int(o.n)})
	return tr("order_deliver").format({"x": tr("item_" + o.item), "n": int(o.n)})

func order_desc(o: Dictionary) -> String:
	return tr("order_%s_desc" % o.kind)

func take_order(o: Dictionary) -> bool:
	if not order().is_empty():
		return false
	state.board.offers.erase(o)
	o["until"] = Game.abs_hours() + cfg.orders.hours
	state["order"] = o
	Sfx.play("click", -4.0)
	Events.tutorial_event.emit("eco:order_take")
	Events.quest_updated.emit()
	return true

func can_deliver() -> bool:
	return order().has("item") and Game.count(order().item) >= int(order().n)

func deliver() -> bool:
	if not can_deliver() or not Game.take_items({order().item: int(order().n)}):
		return false
	_pay()
	return true

func _pay() -> void:
	var o := order()
	var coins := reward(o)
	state["streak"] = mini(streak() + 1, int(cfg.orders.streak_max))
	state["orders_done"] = int(state.get("orders_done", 0)) + 1
	_close()
	Game.add_item("titanium_coin", coins)
	Sfx.play("quest_done", -4.0)
	Events.toast.emit(tr("order_paid").format({"n": coins, "s": roundi(streak() * cfg.orders.streak * 100.0)}), UiTheme.GOLD)
	Game.note("order", {"kind": o.kind, "by": o.by})
	Events.tutorial_event.emit("eco:order_done")

## Dejar un encargo a medias, o que se acabe el tiempo, rompe la racha.
func drop_order(late: bool = false) -> void:
	if order().is_empty():
		return
	state["streak"] = 0
	_close()
	Sfx.play("deny", -6.0)
	Events.toast.emit(tr("order_late" if late else "order_dropped"), UiTheme.RED)

func _close() -> void:
	var id: String = order().get("id", "")
	state.erase("order")
	for k in Game.quest_state.progress.keys():
		if String(k).begins_with(id + "/"):
			Game.quest_state.progress.erase(k)
	Events.quest_updated.emit()

func _check_deadline() -> void:
	if not order().is_empty() and hours_left() <= 0.0:
		drop_order(true)

func quests() -> Array:
	var o := order()
	if o.is_empty():
		return []
	var left := ceili(hours_left())
	return [{"id": o.id, "owner": "colony", "color": "#ffd36a",
		"name": "%s · %s" % [tr("order_from").format({"x": asker_name(o)}), tr("eco_hours_left").format({"n": left})],
		"def": {"id": o.id, "sys": id, "obj": o.obj, "title": order_title(o), "desc": order_desc(o)}}]

func quest_done(_quest: Dictionary) -> void:
	_pay()

func objective_value(o: Dictionary) -> int:
	return 0 if o.t == "deliver" else -1

func objective_label(o: Dictionary) -> String:
	return tr("obj_deliver") if o.t == "deliver" else ""

func guide_objective(o: Dictionary, _left: int, guide: RefCounted) -> Dictionary:
	if o.t != "deliver":
		return {}
	var beacon: Node = world.colony.find_one("beacon")
	if beacon == null:
		return {}
	var focus := {"focus": {"button": "order:give"}, "window": "station_panel"}
	if guide._inside(beacon):
		return guide._step("press:deliver", "gd_deliver_now", {}, focus)
	return guide._step("enter:deliver", "gd_deliver", {"x": guide.low(tr("item_" + o.v))}, _at(beacon))

## Prácticas: «post» (reparar el puesto de trueque), «order» (aceptar un encargo) y «upgrade»
## (elegir una mejora para una máquina).
func guide_practice(what: String, guide: RefCounted) -> Dictionary:
	match what:
		"post":
			if is_open():
				return {}
			if not Game.has_items(cfg.post.cost):
				return guide._items(cfg.post.cost, guide._a("eco_post"))
			return guide._step("act:post", "gd_post_fix", {"x": guide._a("eco_post")}, {"pos": post, "keys": "E", "name": tr("eco_post"), "size": POST_SOLID, "tall": 4.0,
				"cost": cfg.post.cost, "for": guide._a("eco_post")})
		"order":
			var beacon: Node = world.colony.find_one("beacon")
			if beacon == null or not order().is_empty():
				return {}
			if guide._inside(beacon):
				return guide._step("press:order", "gd_order_take", {}, {"focus": {"button": "order:take:"}, "window": "station_panel"})
			return guide._step("enter:order", "gd_order_go", {}, _at(beacon))
		"upgrade":
			var best: Node = null
			var me: Vector3 = world.player.global_position
			for b in world.colony.buildings:
				if b.mode() == "" and b.modes_open() and (best == null or me.distance_to(b.global_position) < me.distance_to(best.global_position)):
					best = b
			if best == null:
				return {}
			var open: Array = best.def.modes.keys().filter(func(m): return Game.has_flag(best.def.modes[m].get("unlock", "")))
			if not open.any(func(m): return Game.has_items(best.def.modes[m].get("cost", {}))):
				return guide._items(best.def.modes[open[0]].cost, guide._a("mode_%s_%s" % [best.id, open[0]]))
			if guide._inside(best):
				return guide._step("press:mode", "gd_mode_pick_one", {}, {"focus": {"button": "mode:"}, "window": "station_panel"})
			return guide._step("enter:mode", "gd_mode_go", {"x": guide._a("bld_" + best.id)}, _at(best))
	return {}

func _at(b: Node) -> Dictionary:
	return {"keys": "E", "pos": b.global_position, "name": tr("bld_" + b.id), "size": b.radius, "hint": tr("gd_h_station")}

# ------------------------------------------------------------------ en el panel de los edificios
func station_section(panel: Control, b: Node) -> void:
	if b.id == "beacon":
		if orders_open():
			OrdersBoard.fill(panel, self)
		return
	if b.def.has("storage"):
		_storage_section(panel)
		return
	if started() and b.def.has("station") and not inputs(b.id).is_empty():
		_near_row(panel, b)

func _near_row(panel: Control, b: Node) -> void:
	var h := HBoxContainer.new()
	panel.body.add_child(h)
	var s: Node = _supplier.get(b)
	if s != null:
		h.add_child(UiTheme.tex_rect(UiTheme.glyph("check"), 16, UiTheme.GREEN))
		h.add_child(UiTheme.label(tr("eco_near_on").format({"x": tr("bld_" + s.id), "n": boost_pct()}), 14, UiTheme.GREEN))
		return
	var names := []
	for id in Data.buildings:
		if feeds(id, b.id) and Game.has_flag(Data.buildings[id].get("unlock", "start")) and names.size() < 3:
			names.append(tr("bld_" + id))
	if names.is_empty():
		h.queue_free()
		return
	h.add_child(UiTheme.tex_rect(UiTheme.glyph("arrow"), 14, UiTheme.DIM))
	h.add_child(UiTheme.wrap(tr("eco_near_off").format({"x": ", ".join(names), "n": boost_pct()}), 14, UiTheme.DIM, 780))

## Lo que hay guardado, con lo que le queda a cada cosa para llenarse.
func _storage_section(panel: Control) -> void:
	panel.body.add_child(UiTheme.wrap(tr("eco_storage").format({"n": Game.storage}), 15, UiTheme.TEXT, 820))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	panel.scroll(330).add_child(grid)
	var ids: Array = Game.inventory.keys().filter(func(i): return not Data.items.get(i, {}).get("free", false))
	ids.sort_custom(func(x, y): return Game.count(x) > Game.count(y))
	for id in ids:
		var h := HBoxContainer.new()
		h.custom_minimum_size = Vector2(190, 0)
		grid.add_child(h)
		h.add_child(UiTheme.item_icon(id, 40))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var nm := UiTheme.label(tr("item_" + id), 12, UiTheme.DIM)
		nm.clip_text = true
		v.add_child(nm)
		var over: bool = Game.room(id) <= 0
		v.add_child(UiTheme.title("%d/%d" % [Game.count(id), Game.storage], 14, UiTheme.RED if over else UiTheme.TEXT))
		var bar := UiTheme.bar(UiTheme.RED if over else UiTheme.CYAN, 5)
		bar.max_value = Game.storage
		bar.value = Game.count(id)
		v.add_child(bar)
