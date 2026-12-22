class_name Models
extends RefCounted
## Biblioteca de modelos: carga los .glb exportados desde Blender y sustituye sus
## materiales ("Base", "Glow", "Metal") por los shaders del juego. Guarda en caché
## las mallas para usarlas en MultiMesh.

const DIR := "res://assets/models/%s.glb"
const VEG_SHADER := preload("res://shaders/veg.gdshader")

## Modelos que se mueven con el viento y cuánto.
const WIND := {
	"tree_fronda_0": 0.25, "tree_fronda_1": 0.25, "tree_fronda_2": 0.25, "tree_fronda_blue": 0.25, "tree_fronda_pink": 0.25,
	"tree_pine_0": 0.12, "tree_pine_1": 0.12, "tree_giant_0": 0.04, "tree_giant_1": 0.04, "tree_glow_0": 0.3, "tree_glow_1": 0.3,
	"bush_fiber_0": 0.6, "bush_fiber_1": 0.6, "fern": 0.9, "flower_pink": 2.0, "reed": 1.4, "mushroom_glow": 0.2,
	"ash_tree_0": 0.1, "ash_tree_1": 0.1, "frost_tree_0": 0.15, "frost_tree_1": 0.15, "storm_tree_0": 0.35, "storm_tree_1": 0.35,
	"ember_flower": 1.5, "wildflower_0": 2.4, "wildflower_1": 2.4,
}
## Modelos cuyo dosel se desvanece si tapa al robot o le hace de techo. Los edificios («bld_») solo si lo tapan.
const CANOPY := ["tree_giant_0", "tree_giant_1", "tree_fronda_0", "tree_fronda_1", "tree_fronda_2", "tree_fronda_blue",
	"tree_fronda_pink", "tree_pine_0", "tree_pine_1", "tree_glow_0", "tree_glow_1", "ash_tree_0", "ash_tree_1", "frost_tree_0", "frost_tree_1", "storm_tree_0", "storm_tree_1",
	"ruin_arch", "ruin_pillar_0", "ruin_pillar_1", "light_door", "light_door_slab", "lr_wall", "lr_arch",
	"obsidian_spire_0", "obsidian_spire_1", "ice_spire_0", "ice_spire_1", "node_monolith"]

const TEX := "res://assets/textures/world/%s.png"
const LEAF_TEX := {"LeafBroad": "leaf_broad", "LeafNeedle": "leaf_needle", "LeafFeather": "leaf_feather", "LeafFrond": "leaf_frond"}
## Plantas sencillas (sin textura) que deben iluminarse como el suelo que pisan.
const SOFT := ["flower_pink", "reed", "ember_flower", "wildflower_0", "wildflower_1"]

static var _mesh_cache := {}
static var _mat_cache := {}
static var _cover := 0.0                       # musgo, nieve o ceniza sobre las rocas
static var _cover_color := Color("#4f7a2c")
static var _planet := ""
## Pinturas: grupo («bld» la colonia, «ship» las naves y el deslizador, «riko») -> color que
## sustituye al naranja de fábrica. Las elige el jugador en los puestos de trueque.
static var _paints := {}

## Ajusta los materiales al planeta (qué se posa encima de las rocas y troncos).
static func use_planet(cfg: Dictionary) -> void:
	var id: String = cfg.get("id", "")
	if id == _planet:
		return
	_planet = id
	_mesh_cache.clear()
	_mat_cache.clear()
	_cover = cfg.get("cover", 0.0)
	_cover_color = Color(cfg.get("cover_color", "#4f7a2c"))

## Cambia (o, con transparencia 0, quita) la pintura de un grupo; lo ya dibujado cambia al momento.
static func paint(group: String, color: Color) -> void:
	_paints[group] = color
	for key: String in _mat_cache:
		if key.ends_with("|" + group):
			_mat_cache[key].set_shader_parameter("paint", color)

static func paint_of(group: String) -> Color:
	return _paints.get(group, Color.TRANSPARENT)

static func _paint_group(name: String) -> String:
	if name.begins_with("bld_") or name.begins_with("mode_") or name.begins_with("post_"):
		return "bld"
	return "ship" if name.begins_with("ship_") or name == "rover" else ""

static func material(kind: String, wind: float = 0.0, fade: float = 0.0, tint: Color = Color.WHITE, soft: bool = false, cover_mul: float = 1.0, group: String = "") -> ShaderMaterial:
	var key := "%s|%.2f|%.1f|%s|%s|%.2f|%s" % [kind, wind, fade, tint.to_html(), soft, cover_mul, group]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	if LEAF_TEX.has(kind):
		m.shader = preload("res://shaders/foliage.gdshader")
		m.set_shader_parameter("leaf_tex", load(TEX % LEAF_TEX[kind]))
	elif kind == "Rock" or kind == "Bark":
		m.shader = preload("res://shaders/surface.gdshader")
		m.set_shader_parameter("detail_tex", load(TEX % ("ground_rock" if kind == "Rock" else "bark")))
		m.set_shader_parameter("tex_scale", 0.34 if kind == "Rock" else 0.42)
		m.set_shader_parameter("bump", 1.0 if kind == "Rock" else 1.4)
		m.set_shader_parameter("cover", (_cover if kind == "Rock" else _cover * 0.55) * cover_mul)
		m.set_shader_parameter("cover_color", _cover_color)
	elif kind == "Crystal" or kind == "Ice":
		m.shader = preload("res://shaders/crystal.gdshader")
		m.set_shader_parameter("emissive", 0.55 if kind == "Crystal" else 0.14)
	else:
		m.shader = VEG_SHADER
		if group != "":
			m.set_shader_parameter("paint", paint_of(group))
	m.set_shader_parameter("wind", wind)
	m.set_shader_parameter("fade_canopy", fade)
	m.set_shader_parameter("tint", tint)
	if soft:
		m.set_shader_parameter("soft_up", 1.0)
	match kind:
		"Glow":
			m.set_shader_parameter("emissive", 0.9)
			m.set_shader_parameter("glow_night_boost", 1.7)
			m.set_shader_parameter("roughness_v", 0.5)
		"Metal":
			# Caras planas: con menos rugosidad, el reflejo del sol quema la cara entera
			m.set_shader_parameter("metallic_v", 0.35)
			m.set_shader_parameter("roughness_v", 0.6)
		"Base":
			m.set_shader_parameter("roughness_v", 0.85)
	_mat_cache[key] = m
	return m

static func exists(name: String) -> bool:
	return ResourceLoader.exists(DIR % name)

## Malla combinada de un modelo con los materiales del juego.
static func mesh(name: String, tint: Color = Color.WHITE) -> Mesh:
	var key := name + "|" + tint.to_html()
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var path := DIR % name
	if not ResourceLoader.exists(path):
		push_warning("Modelo no encontrado: " + name)
		var bm := BoxMesh.new()
		_mesh_cache[key] = bm
		return bm
	var scene: PackedScene = load(path)
	var inst := scene.instantiate()
	var out := ImporterMesh.new()
	var wind: float = WIND.get(name, 0.0)
	var group := _paint_group(name)
	var fade := 1.0 if name in CANOPY else (0.5 if group == "bld" else 0.0)
	var soft: bool = name in SOFT
	# Las vetas no se tapan con musgo o nieve: hay que reconocerlas de lejos
	var cover_mul := 0.45 if name.begins_with("ore_") else 1.0
	for mi in _mesh_instances(inst):
		var src: Mesh = mi.mesh
		var xf: Transform3D = _rel_transform(mi, inst)
		for s in src.get_surface_count():
			var arrays := src.surface_get_arrays(s)
			if xf != Transform3D.IDENTITY:
				var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				for i in vs.size():
					vs[i] = xf * vs[i]
					if ns.size() > i:
						ns[i] = (xf.basis * ns[i]).normalized()
				arrays[Mesh.ARRAY_VERTEX] = vs
				arrays[Mesh.ARRAY_NORMAL] = ns
			var mat_name := _mat_name(src.surface_get_material(s))
			out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material(mat_name, wind, fade, tint, soft, cover_mul, group), mat_name)
	inst.free()
	# Versiones simplificadas para cuando el modelo se ve pequeño (las elige Godot)
	out.generate_lods(25.0, 60.0, [])
	var res := out.get_mesh()
	_mesh_cache[key] = res
	return res

## Copia de un edificio sin el cimiento que va bajo tierra, para verlo suelto (iconos, final).
static func building_afloat(name: String) -> Mesh:
	var src := mesh(name)
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			vs[i].y = maxf(vs[i].y, -0.4)
		arrays[Mesh.ARRAY_VERTEX] = vs
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, src.surface_get_material(s))
	return out

## Parte giratoria de un edificio («spin» en data/buildings.json), colocada en su eje, o null.
## La malla es <modelo>_spin y gira sobre «axis» (vertical si no se indica).
static func spin_part(def: Dictionary) -> MeshInstance3D:
	if not def.has("spin"):
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(def.model + "_spin")
	var p: Array = def.spin.pos
	mi.position = Vector3(p[0], p[1], p[2])
	return mi

## Instancia un modelo con piezas separadas (robot, rover) con los materiales del juego.
static func scene(name: String, tint: Color = Color.WHITE) -> Node3D:
	var path := DIR % name
	var inst: Node3D = load(path).instantiate()
	for mi in _mesh_instances(inst):
		var src: Mesh = mi.mesh
		for s in src.get_surface_count():
			mi.set_surface_override_material(s, material(_mat_name(src.surface_get_material(s)), 0.0, 0.0, tint, false, 1.0, _paint_group(name)))
	return inst

static func _mat_name(m: Material) -> String:
	if m == null:
		return "Base"
	var n := m.resource_name
	for k in ["LeafBroad", "LeafNeedle", "LeafFeather", "LeafFrond", "Bark", "Rock", "Crystal", "Ice"]:
		if n.begins_with(k):
			return k
	if n.begins_with("Glow"):
		return "Glow"
	if n.begins_with("Metal"):
		return "Metal"
	return "Base"

static func _mesh_instances(n: Node) -> Array:
	var out := []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_mesh_instances(c))
	return out

static func _rel_transform(n: Node3D, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

static func aabb(name: String) -> AABB:
	return mesh(name).get_aabb()
