extends RefCounted
## Dibujos pegados al relieve para la búsqueda de piezas: manchas de suelo, conos y cables.
## Las mallas van en coordenadas del mundo: el nodo se añade a algo que esté en el origen.

const CONE := preload("res://shaders/search_cone.gdshader")
const PATCH := preload("res://shaders/search_patch.gdshader")
const VEIL := preload("res://shaders/search_veil.gdshader")

static func _node(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _y(p: Vector2, up: float) -> float:
	var w: Node = Game.world
	return maxf(w.height_at(p.x, p.y), w.gen.water - 0.1) + up

## Mancha redonda de radio `r`. `look` son los parámetros de search_patch.gdshader.
static func patch(center: Vector2, r: float, look: Dictionary, up: float = 0.05) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := clampi(int(r * 1.6), 3, 14)
	const SEG := 28
	for i in rings + 1:
		for k in SEG:
			var uv := Vector2.from_angle(k * TAU / SEG) * float(i) / rings
			var p := center + uv * r
			st.set_uv(uv)
			st.set_normal(_normal(p))
			st.add_vertex(Vector3(p.x, _y(p, up), p.y))
	for i in rings:
		for k in SEG:
			var a := i * SEG + k
			var b := i * SEG + (k + 1) % SEG
			for v in [a, a + SEG, b, b, a + SEG, b + SEG]:
				st.add_index(v)
	var m := ShaderMaterial.new()
	m.shader = PATCH
	m.set_shader_parameter("seed", fposmod(center.x * 0.37 + center.y * 0.11, 17.0))
	for k in look:
		m.set_shader_parameter(k, look[k])
	return _node(st.commit(), m)

static func _normal(p: Vector2) -> Vector3:
	var w: Node = Game.world
	return Vector3(w.height_at(p.x - 0.6, p.y) - w.height_at(p.x + 0.6, p.y), 1.2, w.height_at(p.x, p.y - 0.6) - w.height_at(p.x, p.y + 0.6)).normalized()

## Cono de `half` radianes a cada lado de `angle` (Vector2.angle), de `r0` a `r1` metros.
static func cone(from: Vector2, angle: float, half: float, r0: float, r1: float, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int((r1 - r0) / 1.5)
	const ACROSS := 8
	for i in n + 1:
		var d := lerpf(r0, r1, float(i) / n)
		for k in ACROSS + 1:
			var p := from + Vector2.from_angle(angle + lerpf(-half, half, float(k) / ACROSS)) * d
			st.set_uv(Vector2(float(k) / ACROSS, d))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, _y(p, 0.18), p.y))
	for i in n:
		for k in ACROSS:
			var a := i * (ACROSS + 1) + k
			for v in [a, a + ACROSS + 1, a + 1, a + 1, a + ACROSS + 1, a + ACROSS + 2]:
				st.add_index(v)
	var m := ShaderMaterial.new()
	m.shader = CONE
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("reach", r1)
	m.set_shader_parameter("width", 2.0 * r1 * tan(half))
	return _node(st.commit(), m)

## Tubo recto entre dos puntos (un cable tenso, un hilo de luz).
static func rod(a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 1.0
	cm.radial_segments = 6
	cm.rings = 1
	var mi := _node(cm, mat)
	stretch(mi, a, b)
	return mi

static func stretch(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := maxf(d.length(), 0.01)
	var u := d / l
	var basis := Basis() if absf(u.dot(Vector3.UP)) > 0.999 else Basis(Quaternion(Vector3.UP, u))
	mi.transform = Transform3D(basis.scaled_local(Vector3(1, l, 1)), (a + b) * 0.5)

static func light_mat(c: Color, energy: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	return m

static func veil_mat(c: Color, strength: float = 1.0, lines: float = 5.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = VEIL
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("lines", lines)
	return m

static func model(name: String, at: Vector3, yaw: float = 0.0, scale: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Models.mesh(name)
	mi.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), at)
	return mi

static func lamp(at: Vector3, c: Color, r: float, energy: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = c
	l.omni_range = r
	l.light_energy = energy
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 15.0
	return l
