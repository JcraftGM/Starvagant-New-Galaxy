extends Node3D
## La luz de un frasco cuando se ve: una columna que baja del cielo, un charco en el suelo o una
## bola que flota. Se crea con shaft(), pool() u orb() y se despide con fade().

const Fx := preload("res://scripts/entities/fx.gd")

var color := Color.WHITE
var light: OmniLight3D
var kind := ""
var level := 1.0               # fuerza, de 0 a 1
var _mats: Array[StandardMaterial3D] = []
var _alphas: Array[float] = []
var _energy := 2.0
var _ring: MeshInstance3D
var _t := 0.0

## Columna de luz de `h` metros: el cielo entrando en un frasco.
static func shaft(c: Color, h: float = 16.0, r: float = 1.1) -> Node3D:
	var g := _new("shaft", c, 7.0, 2.6)
	var q := QuadMesh.new()
	q.size = Vector2(r * 4.0, h)
	var beam: MeshInstance3D = g._add(q, 0.62, _beam(), Vector3(0, h * 0.5 - 0.1, 0))
	beam.material_override.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	var d := PlaneMesh.new()
	d.size = Vector2.ONE * r * 3.4
	g._add(d, 0.5, _disc(), Vector3(0, 0.12, 0))
	g.light.position.y = 1.6
	return g

## Charco de luz de radio `r` en el suelo.
static func pool(c: Color, r: float) -> Node3D:
	var g := _new("pool", c, r * 1.15, 2.2)
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * r * 2.0
	g._add(q, 0.4, _disc(), Vector3(0, 0.25, 0))
	var tm := TorusMesh.new()
	tm.inner_radius = r * 0.975
	tm.outer_radius = r
	tm.rings = 56
	tm.ring_segments = 4
	g._ring = g._add(tm, 0.75, null, Vector3(0, 0.3, 0))
	g.light.position.y = 3.0
	return g

## Bola de luz de radio `r` que alumbra a `far` metros.
static func orb(c: Color, r: float = 0.3, far: float = 7.0) -> Node3D:
	var g := _new("orb", c, far, 2.0)
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	g._add(sm, 0.95, null, Vector3.ZERO, c.lerp(Color.WHITE, 0.35))
	var q := QuadMesh.new()
	q.size = Vector2.ONE * r * 7.0
	var halo: MeshInstance3D = g._add(q, 0.55, _disc(), Vector3.ZERO)
	halo.material_override.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return g

## Una bola que tapa lo que tiene detrás: su color se distingue también sobre la nieve.
func solid() -> void:
	var c := color
	var m := _mats[0]
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_color = Color(pow(c.r, 1.5), pow(c.g, 1.5), pow(c.b, 1.5), 1.0)
	m.emission_enabled = true
	m.emission = m.albedo_color
	m.emission_energy_multiplier = 0.5
	_alphas[0] = 1.0

static func _new(what: String, c: Color, far: float, energy: float) -> Node3D:
	var g = load("res://scripts/systems/light/glow.gd").new()
	g.kind = what
	g.color = c
	g._energy = energy
	g.light = OmniLight3D.new()
	g.light.light_color = c
	g.light.omni_range = far
	g.light.light_energy = energy
	g.add_child(g.light)
	return g

func _add(mesh: Mesh, alpha: float, tex: Texture2D, at: Vector3, tint: Color = Color(-1, 0, 0)) -> MeshInstance3D:
	var m: StandardMaterial3D = Fx._mat(Color(color if tint.r < 0.0 else tint, alpha))
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.emission_enabled = false
	m.albedo_texture = tex
	m.disable_receive_shadows = true
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = at
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	_mats.append(m)
	_alphas.append(alpha)
	return n

func _process(delta: float) -> void:
	_t += delta
	var beat := 1.0 + 0.12 * sin(_t * 5.0)
	for i in _mats.size():
		_mats[i].albedo_color.a = _alphas[i] * level * beat
	light.light_energy = _energy * level * beat
	if _ring != null:
		_ring.rotation.y += delta * 0.4

## Cambia de luz: el color de todo a la vez.
func paint(c: Color) -> void:
	color = c
	light.light_color = c
	for i in _mats.size():
		var a := _mats[i].albedo_color.a
		_mats[i].albedo_color = Color(c.lerp(Color.WHITE, 0.35) if kind == "orb" and i == 0 else c, a)

## Aparece poco a poco.
func rise(time: float = 0.35) -> Node3D:
	level = 0.0
	create_tween().tween_property(self, "level", 1.0, time)
	return self

## Se apaga y desaparece.
func fade(time: float = 0.6) -> void:
	var tw := create_tween()
	tw.tween_property(self, "level", 0.0, time)
	tw.tween_callback(queue_free)

static var _textures := {}

## Disco que se deshace hacia el borde.
static func _disc() -> Texture2D:
	if not _textures.has("disc"):
		var gt := GradientTexture2D.new()
		gt.width = 128
		gt.height = 128
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.gradient = Gradient.new()
		gt.gradient.set_color(0, Color(1, 1, 1, 1))
		gt.gradient.set_color(1, Color(1, 1, 1, 0))
		gt.gradient.add_point(0.55, Color(1, 1, 1, 0.35))
		_textures["disc"] = gt
	return _textures.disc

## Haz que se abre hacia arriba: bordes suaves, más denso abajo y nada en lo alto.
static func _beam() -> Texture2D:
	if not _textures.has("beam"):
		var im := Image.create(64, 96, false, Image.FORMAT_RGBA8)
		for y in 96:
			var up := 1.0 - y / 95.0
			var half := lerpf(0.42, 1.0, up)
			for x in 64:
				var side := absf(x / 31.5 - 1.0) / half
				var a := pow(clampf(1.0 - side, 0.0, 1.0), 1.4) * pow(1.0 - up, 0.9) * smoothstep(0.0, 0.03, up)
				im.set_pixel(x, y, Color(1, 1, 1, a))
		_textures["beam"] = ImageTexture.create_from_image(im)
	return _textures.beam
