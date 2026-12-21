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
	"bush_fiber_0": 0.6, "bush_fiber_1": 0.6, "fern": 1.2, "grass": 2.6, "flower_pink": 2.0, "reed": 1.4, "mushroom_glow": 0.2,
	"ash_tree_0": 0.1, "ash_tree_1": 0.1, "frost_tree_0": 0.15, "frost_tree_1": 0.15, "storm_tree_0": 0.35, "storm_tree_1": 0.35,
	"ash_grass": 2.0, "ice_grass": 1.5, "storm_grass": 3.2, "ember_flower": 1.5,
}
## Modelos cuyo dosel se desvanece si tapa al robot o le hace de techo. Los edificios («bld_») solo si lo tapan.
const CANOPY := ["tree_giant_0", "tree_giant_1", "tree_fronda_0", "tree_fronda_1", "tree_fronda_2", "tree_fronda_blue",
	"tree_fronda_pink", "tree_pine_0", "tree_pine_1", "tree_glow_0", "tree_glow_1", "ash_tree_0", "ash_tree_1", "frost_tree_0", "frost_tree_1", "storm_tree_0", "storm_tree_1",
	"ruin_arch", "ruin_pillar_0", "ruin_pillar_1",
	"obsidian_spire_0", "obsidian_spire_1", "ice_spire_0", "ice_spire_1", "node_monolith"]

static var _mesh_cache := {}
static var _mat_cache := {}

static func material(kind: String, wind: float = 0.0, fade: float = 0.0, tint: Color = Color.WHITE) -> ShaderMaterial:
	var key := "%s|%.2f|%.1f|%s" % [kind, wind, fade, tint.to_html()]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = VEG_SHADER
	m.set_shader_parameter("wind", wind)
	m.set_shader_parameter("fade_canopy", fade)
	m.set_shader_parameter("tint", tint)
	match kind:
		"Glow":
			m.set_shader_parameter("emissive", 1.6)
			m.set_shader_parameter("roughness_v", 0.5)
		"Metal":
			m.set_shader_parameter("metallic_v", 0.55)
			m.set_shader_parameter("roughness_v", 0.42)
		_:
			m.set_shader_parameter("roughness_v", 0.85)
	_mat_cache[key] = m
	return m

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
	var out := ArrayMesh.new()
	var wind: float = WIND.get(name, 0.0)
	var fade := 1.0 if name in CANOPY else (0.5 if name.begins_with("bld_") else 0.0)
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
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			out.surface_set_material(out.get_surface_count() - 1, material(mat_name, wind, fade, tint))
	inst.free()
	_mesh_cache[key] = out
	return out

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
			mi.set_surface_override_material(s, material(_mat_name(src.surface_get_material(s)), 0.0, 0.0, tint))
	return inst

static func _mat_name(m: Material) -> String:
	if m == null:
		return "Base"
	var n := m.resource_name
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
