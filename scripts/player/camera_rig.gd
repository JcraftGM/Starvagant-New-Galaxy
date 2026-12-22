extends Node3D
## Cámara isométrica: perspectiva con FOV estrecho, giros de 90° (Q/R) y zoom con la rueda.

var target: Node3D
var focus: Node3D              # si lo hay, la cámara lo sigue en vez de a `target` (una sala entera)
var camera: Camera3D
var yaw := 45.0
var yaw_target := 45.0
var pitch := -42.0
var distance := 52.0
var distance_target := 52.0
const MIN_D := 24.0
const MAX_D := 95.0
var shake := 0.0
var locked := false
var locked_rotation := false

func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 30.0
	camera.near = 1.0
	camera.far = 600.0
	add_child(camera)
	camera.current = true
	distance_target = float(Loc.get_setting("video", "zoom", 52.0))
	distance = distance_target

func snap() -> void:
	if target:
		global_position = (focus if focus else target).global_position
	_update_cam(0.0)

func _unhandled_input(event: InputEvent) -> void:
	if locked:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance_target = maxf(MIN_D, distance_target * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance_target = minf(MAX_D, distance_target * 1.1)
	if locked_rotation:
		return
	if event.is_action_pressed("rotate_left"):
		yaw_target -= 90.0
	elif event.is_action_pressed("rotate_right"):
		yaw_target += 90.0

func _process(delta: float) -> void:
	if target and not locked:
		var tp := (focus if focus else target).global_position
		global_position = global_position.lerp(tp, 1.0 - exp(-delta * 6.0))
	yaw = lerpf(yaw, yaw_target, 1.0 - exp(-delta * 8.0))
	distance = lerpf(distance, distance_target, 1.0 - exp(-delta * 6.0))
	shake = maxf(0.0, shake - delta * 2.0)
	_update_cam(delta)
	# Para el shader del dosel: posición del jugador en espacio de vista
	if target:
		var pv := camera.global_transform.affine_inverse() * (target.global_position + Vector3.UP * 1.0)
		RenderingServer.global_shader_parameter_set("player_view_pos", pv)
		RenderingServer.global_shader_parameter_set("player_world_pos", target.global_position)
		RenderingServer.global_shader_parameter_set("canopy_fade", 0.075 * 52.0 / distance)
	if Game.world and Game.world.day_cycle:
		Game.world.day_cycle.cam_distance = distance

var _pitch_extra := 0.0

## Si el terreno tapa al robot (mesetas entre la cámara y él), la cámara se inclina más.
func _occlusion_pitch() -> float:
	var w: Node = Game.world
	if w == null or target == null:
		return 0.0
	for extra in [0.0, 10.0, 20.0, 30.0]:
		var b := Basis.from_euler(Vector3(deg_to_rad(pitch - extra), deg_to_rad(yaw), 0.0))
		var cam_p := global_position + b * Vector3(0, 0, distance)
		var clear := true
		for i in range(1, 12):
			var t := i / 12.0
			var p := global_position.lerp(cam_p, t)
			if w.height_at(p.x, p.z) > p.y - 1.5:
				clear = false
				break
		if clear:
			return extra
	return 32.0

func _update_cam(delta: float) -> void:
	_pitch_extra = lerpf(_pitch_extra, _occlusion_pitch(), 1.0 - exp(-maxf(delta, 0.016) * 3.0))
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch - _pitch_extra), deg_to_rad(yaw), 0.0))
	var off := b * Vector3(0, 0, distance)
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.4
	camera.global_transform = Transform3D(b, global_position + off + b * sh)

## Dirección "adelante" en el plano (para mover al jugador relativo a la cámara).
func forward_flat() -> Vector3:
	var f := -camera.global_transform.basis.z
	f.y = 0
	return f.normalized()

func right_flat() -> Vector3:
	var r := camera.global_transform.basis.x
	r.y = 0
	return r.normalized()

func mouse_ray() -> Array:
	var mp := get_viewport().get_mouse_position()
	return [camera.project_ray_origin(mp), camera.project_ray_normal(mp)]
