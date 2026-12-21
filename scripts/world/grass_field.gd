class_name GrassField
extends RefCounted
## Hierba del terreno. Un único parche de 8×8 m (malla compartida) se repite 64 veces por
## chunk; el shader lee la altura, el color y la densidad del suelo de dos texturas, así
## que no hay que colocar matas una a una. Quitar hierba (al construir) es pintar la
## densidad a cero.

const PATCH := 8.0
const BLOCK := 4                       # parches por lado en cada bloque dibujado (32 m)
const SHADER := preload("res://shaders/grass.gdshader")

## Cada planeta usa un estilo: nombre del modelo de decoración que sustituye.
const STYLES := {
	"grass":       {"h": 0.68, "w": 0.095, "blades": 6, "lean": 0.42, "per_m2": 3.2, "tip": "#a8b85a", "mix": 0.22, "gain": 1.42, "sway": 1.0},
	"ash_grass":   {"h": 0.42, "w": 0.060, "blades": 5, "lean": 0.60, "per_m2": 1.9, "tip": "#b8764a", "mix": 0.55, "gain": 1.6, "sway": 0.8, "night": 0.10, "night_tip": "#ff6a2a"},
	"ice_grass":   {"h": 0.40, "w": 0.060, "blades": 5, "lean": 0.30, "per_m2": 1.8, "tip": "#a8c8d8", "mix": 0.60, "gain": 1.1, "sway": 0.45},
	"storm_grass": {"h": 0.66, "w": 0.070, "blades": 6, "lean": 0.45, "per_m2": 2.6, "tip": "#7a88c8", "mix": 0.40, "gain": 1.5, "sway": 1.5, "night": 0.16, "night_tip": "#c25aff"},
}

static var _meshes := {}

static func is_grass(name: String) -> bool:
	return STYLES.has(name)

## Estilo que usa un planeta (el primero que aparece en su decoración).
static func style_of(cfg: Dictionary) -> String:
	for bn in cfg.get("biomes", {}):
		for d in cfg.biomes[bn].get("decor", []):
			if STYLES.has(d[0]):
				return d[0]
	return ""

## Densidad 0..1 de un bioma a partir del peso de la hierba en su decoración.
static func density_of(biome: Dictionary) -> float:
	for d in biome.get("decor", []):
		if STYLES.has(d[0]):
			return clampf(pow(float(d[1]) / 80.0, 0.6), 0.0, 1.0)
	return 0.0

static func patch_mesh(style: String, quality: float) -> ArrayMesh:
	var key := "%s|%.2f" % [style, quality]
	if _meshes.has(key):
		return _meshes[key]
	var st: Dictionary = STYLES[style]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(style)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var custom := PackedFloat32Array()
	var idx := PackedInt32Array()
	# Matas en rejilla con desorden: cubren el parche sin calvas ni grupos
	var side := int(round(sqrt(PATCH * PATCH * float(st.per_m2) * quality)))
	var cell := PATCH / side
	for gz in side:
		for gx in side:
			var cx := (gx + rng.randf()) * cell - PATCH * 0.5
			var cz := (gz + rng.randf()) * cell - PATCH * 0.5
			var keep := rng.randf()
			var size := rng.randf_range(0.72, 1.28)
			for b in int(st.blades):
				var a := rng.randf() * TAU
				var r := sqrt(rng.randf()) * 0.24
				var bx := cx + cos(a) * r
				var bz := cz + sin(a) * r
				var face := rng.randf() * TAU
				var rt := Vector3(cos(face), 0, sin(face))
				var out := Vector3(cos(a), 0, sin(a)) * float(st.lean) * rng.randf_range(0.3, 1.0)
				var h: float = float(st.h) * size * rng.randf_range(0.7, 1.15)
				var w: float = float(st.w) * rng.randf_range(0.8, 1.25)
				var root := Vector3(bx, 0, bz)
				var i0 := verts.size()
				# dos en la raíz, dos a media altura y la punta
				var rows := [[0.0, 1.0], [0.52, 0.72]]
				for row in rows:
					var t: float = row[0]
					var c := root + Vector3.UP * h * t + out * h * t * t
					for s in [-1.0, 1.0]:
						verts.append(c + rt * w * float(row[1]) * s * 0.5)
						norms.append((Vector3(-rt.z, 0.6, rt.x) + rt * s * 0.6).normalized())
						custom.append_array([bx, bz, keep, t])
				verts.append(root + Vector3.UP * h + out * h)
				norms.append(Vector3(-rt.z, 0.8, rt.x).normalized())
				custom.append_array([bx, bz, keep, 1.0])
				idx.append_array([i0, i0 + 1, i0 + 2, i0 + 1, i0 + 3, i0 + 2, i0 + 2, i0 + 3, i0 + 4])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_CUSTOM0] = custom
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_meshes[key] = m
	return m

static func material(style: String, height_tex: Texture2D, ctrl_tex: Texture2D, origin: Vector2, water: float) -> ShaderMaterial:
	var st: Dictionary = STYLES[style]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("height_tex", height_tex)
	m.set_shader_parameter("ctrl_tex", ctrl_tex)
	m.set_shader_parameter("chunk_origin", origin)
	m.set_shader_parameter("water_level", water)
	m.set_shader_parameter("tip_color", Color(st.get("tip")))
	m.set_shader_parameter("tip_mix", st.get("mix"))
	m.set_shader_parameter("tip_gain", st.get("gain"))
	m.set_shader_parameter("sway", st.get("sway"))
	if st.has("night"):
		m.set_shader_parameter("night_tip", st.night)
	return m

## Bloques de 32 m con 16 parches cada uno, girados al azar para que no se repitan.
static func blocks(style: String, quality: float, mat: Material, h_min: float, h_max: float, seed_v: int) -> Array:
	var out := []
	var mesh := patch_mesh(style, quality)
	var n := int(ChunkBuilder.SIZE / (PATCH * BLOCK))
	var ext := PATCH * BLOCK
	for bz in n:
		for bx in n:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = BLOCK * BLOCK
			for k in BLOCK * BLOCK:
				var p := Vector3((k % BLOCK + 0.5) * PATCH, 0, (k / BLOCK + 0.5) * PATCH)
				var turn := absi(hash([seed_v, bx, bz, k])) % 4
				mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, turn * PI * 0.5), p))
			mm.custom_aabb = AABB(Vector3(-0.5, h_min - 1.0, -0.5), Vector3(ext + 1.0, h_max - h_min + 2.5, ext + 1.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.position = Vector3(bx * ext, 0, bz * ext)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(mmi)
	return out
