extends RefCounted
## Lo que rodea a una sala de luz: la niebla de abajo, columnas urianas a distintas alturas con las
## plantas del planeta encima y la luz que sube del fondo. No se pisa ni se choca con ello.

const AmbientFx := preload("res://scripts/world/ambient_fx.gd")

## Colores de cada planeta y lo que crece: `low` cabe delante de la sala; `high` solo detrás y a los lados.
const LOOKS := {
	"fronda": {"stone": Color(0.95, 1.05, 0.95), "sun": Color("fff2d6"), "rim": Color("7fd8ff"), "ambient": Color("6fa59a"), "fog": Color("2f7468"),
		"glow": Color("3f9480"), "deep": Color("143c3c"), "accent": Color("ff8ad0"),
		"low": ["fern", "bush_fiber_0", "mushroom_glow", "flower_pink", "wildflower_0", "crystal_blue"],
		"high": ["tree_fronda_0", "tree_fronda_1", "tree_fronda_pink", "tree_fronda_blue", "tree_glow_0", "ruin_pillar_0"]},
	"ceniza": {"stone": Color(0.78, 0.63, 0.6), "sun": Color("ffd2a4"), "rim": Color("ff7a4a"), "ambient": Color("8a665c"), "fog": Color("7a2f22"),
		"glow": Color("b4482c"), "deep": Color("341218"), "accent": Color("ffb45a"),
		"low": ["ember_flower", "sulfur_crystal", "lava_rock_0", "ash_grass", "lava_rock_1"],
		"high": ["ash_tree_0", "ash_tree_1", "obsidian_spire_0", "obsidian_spire_1", "ruin_pillar_1"]},
	"nacar": {"stone": Color(1.12, 1.18, 1.28), "sun": Color("fff8f0"), "rim": Color("8fb8ff"), "ambient": Color("86a8c8"), "fog": Color("4f86b4"),
		"glow": Color("78b4dc"), "deep": Color("285078"), "accent": Color("ecfaff"),
		"low": ["coral_crystal", "ice_chunk", "pearl_clam", "ice_grass", "coral_crystal"],
		"high": ["frost_tree_0", "frost_tree_1", "ice_spire_0", "ice_spire_1", "ruin_pillar_0"]},
	"umbra": {"stone": Color(0.74, 0.66, 0.98), "sun": Color("e6dcff"), "rim": Color("5fe0c4"), "ambient": Color("7468a4"), "fog": Color("40277c"),
		"glow": Color("6e46ba"), "deep": Color("1c1040"), "accent": Color("5fe0c4"),
		"low": ["exotic_crystal", "mushroom_glow", "storm_grass", "node_monolith"],
		"high": ["storm_tree_0", "storm_tree_1", "ruin_pillar_0", "ruin_pillar_1", "ruin_arch"]},
}
const MIST := -8.6             # altura de la niebla
const AROUND := 13             # casillas de alrededor que se llenan
const SMALL := {"crystal_blue": 0.7, "node_monolith": 0.45, "exotic_crystal": 0.8, "coral_crystal": 0.8}

static func build(room: Node3D) -> Node3D:
	var out := Node3D.new()
	var look: Dictionary = room.look
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(room.def.id) + 7
	_mist(out, look)
	var lots := {}
	_columns(room, rng, look, lots)
	_giants(room, rng, lots)
	for model: String in lots:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Models.mesh(model, look.stone if model.begins_with("lr_") or model.begins_with("ruin") else Color.WHITE)
		mm.instance_count = lots[model].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, lots[model][i])
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		out.add_child(n)
	_lamps(room, rng, look, out)
	var motes := AmbientFx.new()
	motes.setup({"ambient_fx": ["void"]}, room.eye)
	out.add_child(motes)
	return out

static func _mist(out: Node3D, look: Dictionary) -> void:
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * 280.0
	var m := MeshInstance3D.new()
	m.mesh = p
	m.position.y = MIST
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/light_mist.gdshader")
	for k in ["glow", "deep", "accent"]:
		mat.set_shader_parameter(k, look[k])
	m.material_override = mat
	out.add_child(m)

## Columnas más bajas que la sala, más hondas cuanto más cerca, para que no parezcan suelo.
static func _columns(room: Node3D, rng: RandomNumberGenerator, look: Dictionary, lots: Dictionary) -> void:
	var used: Array[Vector2] = []
	for i in room.logic.map.size():
		if room.logic.map[i] != " ":
			used.append(Vector2(room.logic.xy(i)))
	var box: Rect2 = room.area.grow(AROUND)
	var spots: Array[Vector2] = []
	for attempt in 900:
		if spots.size() >= 78:
			break
		var p := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
		var near := INF
		var behind := true         # detrás de la sala tal como se mira
		for u in used:
			near = minf(near, u.distance_to(p))
			if absf(u.x - p.x) < 3.5 and u.y < p.y:
				behind = false
		if near < 1.9 or spots.any(func(s): return s.distance_to(p) < 1.7):
			continue
		spots.append(p)
		var y := -1.5 - rng.randf() * 1.6 - 2.6 / maxf(near - 0.6, 1.0)
		var wide := rng.randf_range(0.7, 1.25)
		_add(lots, "lr_pier" if rng.randf() < 0.3 else "lr_tile_%d" % (rng.randi() % 2), room.at(p, y), rng.randi() % 4 * PI * 0.5, Vector3(wide, 1.0, wide))
		var tall := behind and near > 2.6 and rng.randf() < 0.5
		var kind: String = look.high[rng.randi() % look.high.size()] if tall else look.low[rng.randi() % look.low.size()]
		_add(lots, kind, room.at(p, y), rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.6, 0.85) * (SMALL.get(kind, 1.0) if not tall else 0.62))
		for k in rng.randi_range(1, 3):
			var q: String = look.low[rng.randi() % look.low.size()]
			var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.25, 0.42) * wide
			_add(lots, q, room.at(p + off, y), rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.4, 0.7) * SMALL.get(q, 1.0))

## Pilares enormes al fondo, para que se vea que la sala es una entre muchas.
static func _giants(room: Node3D, rng: RandomNumberGenerator, lots: Dictionary) -> void:
	var box: Rect2 = room.area.grow(7)
	for k in 16:
		var a := lerpf(PI * 0.96, TAU * 1.02, k / 15.0) + rng.randf_range(-0.06, 0.06)
		var p := box.get_center() + Vector2(cos(a) * (box.size.x * 0.5 + rng.randf_range(2.0, 9.0)), sin(a) * (box.size.y * 0.5 + rng.randf_range(3.0, 10.0)))
		var s := rng.randf_range(1.7, 2.9)
		_add(lots, "lr_wall" if k % 3 == 0 else "lr_tile_0", room.at(p, rng.randf_range(-2.5, 3.5)), rng.randi() % 4 * PI * 0.5, Vector3(s, s * 1.2, s))

static func _add(lots: Dictionary, model: String, pos: Vector3, turn: float, size: Vector3) -> void:
	lots.get_or_add(model, []).append(Transform3D(Basis(Vector3.UP, turn).scaled(size), pos))

## Luz que sube de la niebla y pinta las columnas por abajo.
static func _lamps(room: Node3D, rng: RandomNumberGenerator, look: Dictionary, out: Node3D) -> void:
	for k in 5:
		var a := k * TAU / 5.0 + rng.randf_range(-0.3, 0.3)
		var l := OmniLight3D.new()
		l.position = room.at(room.mid + Vector2(cos(a) * room.area.size.x, sin(a) * room.area.size.y) * 0.55, -4.6)
		l.light_color = look.accent if k % 2 else look.glow.lightened(0.25)
		l.omni_range = 17.0
		l.light_energy = 2.4
		out.add_child(l)
