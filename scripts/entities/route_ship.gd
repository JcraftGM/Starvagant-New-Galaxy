extends Node3D
## Una nave que baja junto a la baliza a recoger a su piloto, o a dejarlo, y se vuelve a ir.
## Solo es lo que se ve: el viaje lo lleva scripts/systems/routes.gd.

const Fx := preload("res://scripts/entities/fx.gd")

signal aboard                  # el piloto ha subido, o ha bajado

const DOWN := 3.6              # segundos que tarda en posarse
const WAIT := 14.0             # lo que espera como mucho al piloto
const REST := 3.0              # y lo que se queda después de dejarlo
const UP := 4.5
const HIGH := 46.0

var spot := Vector3.ZERO
var leaving := true
var _mesh: MeshInstance3D
var _light: OmniLight3D
var _jet: CPUParticles3D
var _t := 0.0
var _step := "down"
var _in := false

func setup(model: String, p_spot: Vector3, p_leaving: bool) -> void:
	spot = p_spot
	leaving = p_leaving
	_mesh = MeshInstance3D.new()
	_mesh.mesh = Models.mesh(model)
	add_child(_mesh)
	rotation.y = randf_range(-0.9, 0.3)

func _ready() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color("9fdcff")
	_light.omni_range = 13.0
	_light.position.y = 0.6
	add_child(_light)
	# Trazos finos que se apagan al bajar
	_jet = CPUParticles3D.new()
	_jet.amount = 110
	_jet.lifetime = 0.45
	_jet.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_jet.emission_box_extents = Vector3(1.8, 0.1, 0.5)
	_jet.direction = Vector3.DOWN
	_jet.spread = 7.0
	_jet.gravity = Vector3.ZERO
	_jet.initial_velocity_min = 8.0
	_jet.initial_velocity_max = 14.0
	_jet.particle_flag_align_y = true
	_jet.scale_amount_min = 0.5
	_jet.scale_amount_max = 1.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.05))
	_jet.scale_amount_curve = shrink
	var streak := CapsuleMesh.new()
	streak.radius = 0.055
	streak.height = 1.3
	streak.radial_segments = 6
	streak.rings = 1
	streak.material = Fx._mat(Color(0.6, 0.88, 1.0, 0.6))
	_jet.mesh = streak
	add_child(_jet)
	_place(1.0)
	Sfx.play("ship_launch", -12.0, 1.15)

## El piloto está al pie de la nave.
func board() -> void:
	if _step == "wait" and not _in:
		_in = true
		aboard.emit()
		_go("up")

func _go(step: String) -> void:
	_step = step
	_t = 0.0
	if step == "up":
		Sfx.play("ship_launch", -7.0)

func _process(delta: float) -> void:
	_t += delta
	match _step:
		"down":
			_place(pow(1.0 - minf(_t / DOWN, 1.0), 2.2))
			if _t >= DOWN:
				_go("wait")
				get_parent().add_child(Fx.ring(spot + Vector3.UP * 0.3, Color("cfe6ee"), 7.0))
				if not leaving:
					_in = true
					aboard.emit()
		"wait":
			_place(0.0)
			if _t > (WAIT if leaving else REST):
				if leaving:
					board()
				else:
					_go("up")
		"up":
			_place(pow(minf(_t / UP, 1.0), 2.4))
			if _t >= UP:
				queue_free()

## h: 0 posada, 1 arriba del todo.
func _place(h: float) -> void:
	var fly := h > 0.0
	global_position = spot + Vector3.UP * HIGH * h
	_mesh.rotation = Vector3(sin(_t * 2.1) * 0.03, 0, cos(_t * 1.7) * 0.03 + 0.12 * h) if fly else Vector3.ZERO
	_mesh.scale = Vector3.ONE * (1.0 - 0.35 * h)
	_jet.emitting = fly
	_light.light_energy = 3.0 if fly else 0.6
