extends Node3D
## Rastro en el suelo alrededor de algo escondido: vetas del impacto (piezas) o goterones de
## luz (núcleos, ecos y fragmentos) que apuntan hacia ello y se juntan al acercarse.

const MARK := preload("res://shaders/search_mark.gdshader")

var center := Vector2.ZERO
var _mat: ShaderMaterial
var _wave := -100.0
var _far := 60.0

## `cfg` son los números de data/systems/search.json, sección «marks».
func setup(f: Dictionary, cfg: Dictionary, color: Color, seed_v: int) -> void:
	center = f.pos
	_far = cfg.to
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var burnt: bool = f.kind == "part"
	_mat = ShaderMaterial.new()
	_mat.shader = MARK
	if not burnt:
		_mat.set_shader_parameter("stain", Color(color.darkened(0.75), 0.55))
		_mat.set_shader_parameter("glow", 0.9)
	_mat.set_shader_parameter("ember", color if not burnt else Color("ff7a26"))
	var w: Node = Game.world
	var streaks: Array[Transform3D] = []
	var data: Array[Color] = []
	var stones: Array[Transform3D] = []
	var arms := []
	for i in int(cfg.arms):
		arms.append((i + rng.randf_range(-0.25, 0.25)) * TAU / cfg.arms)
	for i in int(cfg.count):
		# Más juntas cerca: la distancia crece con el cuadrado del azar
		var t := rng.randf()
		var d := lerpf(cfg.from, cfg.to, t * t)
		var a: float = arms[rng.randi() % arms.size()] + rng.randf_range(-0.2, 0.2) * (0.35 + t)
		var p := center + Vector2.from_angle(a) * d
		if w.is_liquid_at(p.x, p.y) or w.height_at(p.x, p.y) < w.gen.water + 0.05:
			continue
		var long := lerpf(4.2, 1.5, d / cfg.to) * rng.randf_range(0.75, 1.3)
		var wide := long * rng.randf_range(0.2, 0.3)
		streaks.append(_lying(p, a, long, wide))
		data.append(Color(rng.randf(), d, 0.0))
		for k in rng.randi_range(0, 2):
			var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.3, 1.4)
			var s := rng.randf_range(0.35, 1.0)
			stones.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(q.x, w.height_at(q.x, q.y), q.y)))
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = streaks.size()
	for i in streaks.size():
		mm.set_instance_transform(i, streaks[i])
		mm.set_instance_custom_data(i, data[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	sm.mesh = Models.mesh("pebble")
	sm.instance_count = stones.size()
	for i in stones.size():
		sm.set_instance_transform(i, stones[i])
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = sm
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smi)

## Tumbada sobre el suelo, con la parte ancha mirando al centro.
func _lying(p: Vector2, a: float, long: float, wide: float) -> Transform3D:
	var w: Node = Game.world
	var dir := Vector2.from_angle(a)
	var side := dir.orthogonal()
	var at := func(q: Vector2) -> Vector3: return Vector3(q.x, w.height_at(q.x, q.y), q.y)
	var x: Vector3 = at.call(p - dir * long * 0.5) - at.call(p + dir * long * 0.5)
	var z: Vector3 = at.call(p + side * 0.5) - at.call(p - side * 0.5)
	x = x.normalized()
	var n := z.cross(x).normalized()
	if n.y < 0.0:
		n = -n
	z = x.cross(n).normalized()
	return Transform3D(Basis(x * long, n, z * wide), at.call(p) + n * 0.07)

## Mientras se sigue otro rastro, este se queda en segundo plano.
func dim(on: bool) -> void:
	_mat.set_shader_parameter("fade", 0.25 if on else 1.0)

## El escáner enciende las marcas en una onda que va desde RIKO hacia el centro.
func light_up(from: float) -> void:
	_wave = from + 4.0

func _process(delta: float) -> void:
	if _wave > -20.0:
		_wave -= delta * 24.0
		_mat.set_shader_parameter("wave", _wave)
