extends Node3D
## Lo que rodea a una pieza de la nave en el mundo: el cráter y, mientras no se recoja,
## una columna de luz dorada, un anillo que late en el suelo, luz propia, humo y chispas.
## El dorado es el color de las piezas también en el radar, el mapa y los marcadores.
## La columna, el anillo y la luz solo se encienden al llegar cerca (search.gd, glow): de lejos,
## las piezas se buscan.

const GOLD := Color("ffc25c")
const BEAM_H := 26.0
const BEAM := 0.6              # fuerza de la columna de luz
const FX_RANGE := 110.0        # más lejos no hace falta (la cámara llega a 95 m)

var fid := ""                  # pieza que marca
var _glow := 0.0
var _live: Node3D              # todo lo que desaparece al recoger la pieza
var _light: OmniLight3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
var _t := randf() * TAU

var _beam_mat: ShaderMaterial
var _smoke_fx: CPUParticles3D
var _spark_fx: CPUParticles3D

## `ground` es la orientación de la pieza sobre la ladera y `heights`, la rejilla de alturas
## del suelo (ver ChunkBuilder._settle). La columna de luz siempre va vertical.
func setup(yaw: float, ground: Basis, heights: PackedFloat32Array, active: bool) -> void:
	var crater := MeshInstance3D.new()
	crater.mesh = _crater_mesh(yaw, heights)
	add_child(crater)
	if active:
		_build_live(ground)

## Copia del cráter con cada vértice subido o bajado a la altura del terreno que tiene debajo.
func _crater_mesh(yaw: float, heights: PackedFloat32Array) -> Mesh:
	var src := Models.mesh("part_crater")
	var out := ArrayMesh.new()
	var rot := Basis(Vector3.UP, yaw)
	var n := ChunkBuilder.CRATER_N
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in vs.size():
			var v := rot * vs[i]
			var gx := clampf(v.x + n / 2, 0.0, n - 1.001)
			var gz := clampf(v.z + n / 2, 0.0, n - 1.001)
			var ix := int(gx)
			var iz := int(gz)
			var k := iz * n + ix
			var h0 := lerpf(heights[k], heights[k + 1], gx - ix)
			var h1 := lerpf(heights[k + n], heights[k + n + 1], gx - ix)
			v.y += lerpf(h0, h1, gz - iz)
			vs[i] = v
			# La normal se inclina lo mismo que el suelo en ese punto
			var dx := heights[k + 1] - heights[k]
			var dz := heights[k + n] - heights[k]
			var m := rot * ns[i]
			ns[i] = Vector3(m.x - dx * m.y, m.y, m.z - dz * m.y).normalized()
		arrays[Mesh.ARRAY_VERTEX] = vs
		arrays[Mesh.ARRAY_NORMAL] = ns
		arrays[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, src.surface_get_material(s))
	return out

func _build_live(ground: Basis) -> void:
	_live = Node3D.new()
	add_child(_live)

	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = preload("res://shaders/part_beam.gdshader")
	_beam_mat.set_shader_parameter("color", GOLD)
	_beam_mat.set_shader_parameter("strength", 0.0)
	var cm := CylinderMesh.new()
	cm.top_radius = 1.5
	cm.bottom_radius = 3.4
	cm.height = BEAM_H
	cm.radial_segments = 24
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.mesh = cm
	beam.material_override = _beam_mat
	beam.position.y = BEAM_H * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_live.add_child(beam)

	var tm := TorusMesh.new()
	tm.inner_radius = 0.955
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 4
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.albedo_color = GOLD
	_ring = MeshInstance3D.new()
	_ring.mesh = tm
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var holder := Node3D.new()
	holder.basis = ground
	holder.add_child(_ring)
	_live.add_child(holder)

	_light = OmniLight3D.new()
	_light.light_color = Color("ffe6bf")      # casi blanca: resalta la pieza sin teñirla
	_light.omni_range = 14.0
	_light.omni_attenuation = 1.2
	_light.position = Vector3(0, 5.5, 0)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 90.0
	_light.distance_fade_length = 20.0
	_live.add_child(_light)

	_smoke_fx = _smoke()
	_spark_fx = _sparks()
	_live.add_child(_smoke_fx)
	_live.add_child(_spark_fx)

func _soft_mat(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m

func _particles(amount: int, life: float, mesh: Mesh, additive: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.mesh = mesh
	p.material_override = _soft_mat(additive)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = FX_RANGE
	return p

func _smoke() -> CPUParticles3D:
	# Bocanadas de borde suave que siempre miran a la cámara
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color.WHITE)
	gt.gradient.set_color(1, Color(1, 1, 1, 0))
	var qm := QuadMesh.new()
	qm.size = Vector2(1.6, 1.6)
	var p := _particles(16, 5.0, qm, false)
	_smoke_mat = p.material_override
	_smoke_mat.albedo_texture = gt
	_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	p.position = Vector3(-1.6, 1.2, -1.2)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.5
	p.direction = Vector3(0.25, 1, 0.1)
	p.spread = 10.0
	p.gravity = Vector3(0.15, 0.1, 0)
	p.initial_velocity_min = 1.3
	p.initial_velocity_max = 2.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.0
	var c := Curve.new()
	c.add_point(Vector2(0, 0.3))
	c.add_point(Vector2(1, 1))
	p.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color(0.12, 0.11, 0.13, 0.6))
	g.set_color(1, Color(0.4, 0.4, 0.45, 0.0))
	p.color_ramp = g
	return p

func _sparks() -> CPUParticles3D:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.09, 0.09)
	var p := _particles(18, 3.0, bm, true)
	p.position = Vector3(0, 1.0, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 3.2
	p.direction = Vector3.UP
	p.spread = 15.0
	p.gravity = Vector3(0, 0.4, 0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.2
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.8, 0.4, 1.0))
	g.set_color(1, Color(1.0, 0.35, 0.1, 0.0))
	p.color_ramp = g
	return p

func _process(delta: float) -> void:
	if _live == null:
		set_process(false)
		return
	if Game.world == null:   # el mundo se está cerrando
		return
	_t += delta
	var want: float = Game.world.systems.get_system("search").glow(fid) if fid != "" else 1.0
	_glow = lerpf(_glow, want, 1.0 - exp(-delta * 4.0))
	_live.visible = _glow > 0.01
	if not _live.visible:
		return
	_beam_mat.set_shader_parameter("strength", BEAM * _glow)
	_smoke_fx.emitting = _glow > 0.3
	_spark_fx.emitting = _glow > 0.3
	var k := fmod(_t * 0.45, 1.0)
	var r := lerpf(3.2, 7.5, ease(k, 0.6))
	_ring.scale = Vector3(r, 1.0, r)
	_ring.position.y = 0.5
	_ring_mat.albedo_color = Color(GOLD, (1.0 - k) * minf(1.0, k * 8.0) * 0.8 * _glow)
	# De noche la luz sube para que la pieza se siga viendo entera, y el humo se oscurece
	var night := 1.0 - clampf((maxf(Clock.alfa_elevation(), 0.0) + maxf(Clock.omega_elevation(), 0.0)) * 4.0, 0.0, 1.0)
	_light.light_energy = (lerpf(0.75, 4.0, night) + 0.25 * sin(_t * 2.8)) * _glow
	_smoke_mat.albedo_color = Color.WHITE.lerp(Color(0.3, 0.32, 0.36), night)

## La pieza se ha recogido: destello y queda solo el cráter.
func collect() -> void:
	if _live == null:
		return
	_live.queue_free()
	_live = null
	var fx := preload("res://scripts/entities/fx.gd")
	add_child(fx.ring(Vector3(0, 0.8, 0), GOLD, 11.0))
	add_child(fx.burst(Vector3(0, 2.5, 0), GOLD, 60))
