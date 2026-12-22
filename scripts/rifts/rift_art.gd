extends RefCounted
## Piezas de las grietas que se hacen por código: islas de losas con su roca colgando, puentes
## de luz, haces, velos y desgarrones. Las medidas van en metros y el plano es (derecha, frente):
## quien llama las coloca con el frente en -Z.

const SHADER := "res://shaders/rift_%s.gdshader"
const BLUE := Color("5aa0ff")
const PINK := Color("ff6fc4")
const GOLD := Color("ffc25a")
const ORB := {"blue": BLUE, "pink": PINK, "gold": GOLD}
## Color de cada tramo: del azul de ALFA al rosa de OMEGA, y dorado al fondo.
const DEPTH := [Color("4f9bff"), Color("9a7bff"), Color("ff6fb8"), Color("ff9a5a"), Color("ffcf7a")]

static func mat(which: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER % which)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

static func inst(mesh: Mesh, material: Material = null, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if material:
		mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Un modelo de Blender con los materiales del juego.
static func model(name: String, tint: Color = Color.WHITE) -> MeshInstance3D:
	return inst(Models.mesh(name, tint), null, true)

# ------------------------------------------------------------------ islas
## Contorno de un rectángulo de esquinas redondas (o de un disco, con round = la mitad del lado).
static func _outline(half: Vector2, round_r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := minf(round_r, minf(half.x, half.y))
	var c := half - Vector2(r, r)
	var arc := 5 if r < 4.0 else 9
	for q in 4:
		var sx := 1.0 if q == 0 or q == 3 else -1.0
		var sy := 1.0 if q < 2 else -1.0
		for i in arc:
			var a := (q + i / float(arc - 1)) * PI * 0.5
			out.append(Vector2(c.x * sx, c.y * sy) + Vector2(cos(a), sin(a)) * r)
		# lados largos: puntos intermedios, para que el borde pueda ser irregular
		var to := (q + 1) % 4
		var next := Vector2(c.x * (1.0 if to == 0 or to == 3 else -1.0), c.y * (1.0 if to < 2 else -1.0)) + Vector2.from_angle(to * PI * 0.5) * r
		var from := out[out.size() - 1]
		var n := int(from.distance_to(next) / 2.2)
		for i in range(1, n):
			out.append(from.lerp(next, i / float(n)))
	return out

## Isla de `half` metros a cada lado. Devuelve un nodo con el suelo arriba (y = 0).
static func isle(half: Vector2, round_r: float, accent: Color, seed_value: int) -> Node3D:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var line := _outline(half, round_r)
	var n := line.size()
	var wob := PackedFloat32Array()
	for i in n:
		wob.append(r.randf_range(0.25, 0.75))
	var root := Node3D.new()
	# --- suelo: borde de roca, filo de luz y losas
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for step in [[1.0, 0.0], [0.0, 0.25], [-0.9, 1.0]]:
		var ring := PackedVector2Array()
		for i in n:
			var p := line[i]
			var out: Vector2 = p.normalized()
			ring.append(p + out * (step[0] * wob[i] if step[0] > 0.0 else step[0]))
		rings.append([ring, step[1]])
	var add := func(p: Vector2, edge: float) -> void:
		st.set_color(Color(edge, 0, 0))
		st.set_uv(p)
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p.x, 0.0, -p.y))
	for k in 2:
		var a: Array = rings[k]
		var b: Array = rings[k + 1]
		for i in n:
			var j := (i + 1) % n
			for v in [[a[0][i], a[1]], [b[0][i], b[1]], [a[0][j], a[1]], [a[0][j], a[1]], [b[0][i], b[1]], [b[0][j], b[1]]]:
				add.call(v[0], v[1])
	var inner: PackedVector2Array = rings[2][0]
	for i in n:
		add.call(inner[i], 1.0)
		add.call(Vector2.ZERO, 1.0)
		add.call(inner[(i + 1) % n], 1.0)
	st.index()
	root.add_child(inst(st.commit(), mat("floor", {"accent": accent}), false))
	# --- roca que cuelga debajo
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var deep := clampf(minf(half.x, half.y) * 1.1, 3.5, 9.0)
	var levels := [[0.0, 1.0], [-0.5, 1.02], [-0.18 * deep - 0.6, 0.86], [-0.42 * deep - 0.6, 0.60], [-0.72 * deep, 0.33], [-deep, 0.10]]
	var tips := []
	for l in levels:
		var ring := []
		for i in n:
			var p := line[i] + line[i].normalized() * wob[i]
			var k: float = l[1]
			var j := 0.0 if l[0] > -0.6 else 0.16
			var q := p * k * (1.0 + r.randf_range(-j, j))
			ring.append(Vector3(q.x, l[0] + (r.randf_range(-0.8, 0.8) * j * 5.0), -q.y))
		tips.append(ring)
	var top_c := Color(0.50, 0.44, 0.62)
	for k in levels.size() - 1:
		for i in n:
			var j := (i + 1) % n
			var c1 := top_c.darkened(0.12 * k + r.randf_range(0.0, 0.18)).lerp(accent, 0.05 * k)
			c1.a = 1.0
			for v in [tips[k][i], tips[k][j], tips[k + 1][i], tips[k][j], tips[k + 1][j], tips[k + 1][i]]:
				st.set_color(c1)
				st.add_vertex(v)
	for i in n:
		st.set_color(top_c.darkened(0.6))
		st.add_vertex(tips[-1][i])
		st.set_color(top_c.darkened(0.6))
		st.add_vertex(tips[-1][(i + 1) % n])
		st.set_color(top_c.darkened(0.6))
		st.add_vertex(Vector3(0, -deep * 1.25, 0))
	st.generate_normals()
	root.add_child(inst(st.commit(), Models.material("Rock", 0.0, 0.0, Color.WHITE, false, 0.0), true))
	return root

# ------------------------------------------------------------------ luz
## Puente de luz entre dos puntos del nodo. El material lleva `on`.
static func bridge(a: Vector3, b: Vector3, half: float, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dir := b - a
	var len_v := dir.length()
	var side := dir.cross(Vector3.UP).normalized() * half
	var up := Vector3.UP * 0.05
	for v in [[-1, 0], [1, 0], [-1, 1], [-1, 1], [1, 0], [1, 1]]:
		st.set_uv(Vector2(v[0], v[1] * len_v))
		st.add_vertex(a + dir * v[1] + side * v[0] + up)
	return inst(st.commit(), mat("bridge", {"color": color, "len": len_v}))

## Haz a ras de suelo: `w` de ancho, `l` de largo hacia -Z, a la altura del nodo.
static func beam_mesh(w: float, l: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
		st.set_uv(Vector2(v[0], v[1]))
		st.add_vertex(Vector3((v[0] - 0.5) * w, 0.0, -v[1] * l))
	return st.commit()

## Cortina vertical de `w` metros a lo ancho (X) y `h` de alto.
static func curtain_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
		st.set_uv(Vector2(v[0], v[1]))
		st.add_vertex(Vector3((v[0] - 0.5) * w, v[1] * h, 0.0))
	return st.commit()

## Desgarrón de `h` metros de alto (mira solo a la cámara). El material lleva `open`.
static func tear(h: float, calm: float = 0.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(h * (0.78 if calm < 0.5 else 0.62), h)
	var mi := inst(q, mat("tear", {"calm": calm}))
	mi.extra_cull_margin = h
	return mi

static func void_sphere() -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = 420.0
	s.height = 840.0
	s.radial_segments = 48
	s.rings = 24
	var mi := inst(s, mat("void"))
	mi.extra_cull_margin = 16384.0
	return mi

## Bola de luz que se lleva en la mano.
static func orb(color: Color) -> Node3D:
	var root := Node3D.new()
	var s := SphereMesh.new()
	s.radius = 0.24
	s.height = 0.48
	s.radial_segments = 16
	s.rings = 8
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color.lightened(0.35) * 2.2
	root.add_child(inst(s, m))
	var halo := QuadMesh.new()
	halo.size = Vector2(2.0, 2.0)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = _soft()
	hm.albedo_color = Color(color, 0.85)
	root.add_child(inst(halo, hm))
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = 1.6
	l.omni_range = 5.5
	root.add_child(l)
	return root

static var _soft_tex: GradientTexture2D
## Mancha redonda y suave para halos y luces en el suelo.
static func _soft() -> GradientTexture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.30), Color(1, 1, 1, 0.0)])
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(1.0, 0.5)
		_soft_tex.width = 128
		_soft_tex.height = 128
	return _soft_tex

static func glow_disc(radius: float, color: Color) -> MeshInstance3D:
	var p := PlaneMesh.new()
	p.size = Vector2(radius, radius) * 2.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _soft()
	m.albedo_color = color
	return inst(p, m)

## Abanico de vista de un vigía: `sight` metros y `cone` grados a cada lado, hacia -Z.
static func cone_mesh(sight: float, cone: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	for i in n:
		var a0 := deg_to_rad(lerpf(-cone, cone, i / float(n)))
		var a1 := deg_to_rad(lerpf(-cone, cone, (i + 1) / float(n)))
		for v in [[Vector3.ZERO, Color(1, 1, 1, 0.75)], [Vector3(sin(a0), 0, -cos(a0)) * sight, Color(1, 1, 1, 0.12)], [Vector3(sin(a1), 0, -cos(a1)) * sight, Color(1, 1, 1, 0.12)]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	return st.commit()

static func light_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	return m

## Letrero flotante en la letra del juego.
static func sign_text(text: String, color: Color, size: int = 52) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UiTheme.bold()
	l.font_size = size
	l.outline_size = 14
	l.outline_modulate = Color(0.02, 0.02, 0.06, 0.9)
	l.modulate = color
	l.pixel_size = 0.012
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	return l
