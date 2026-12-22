class_name SongArms
extends SkeletonModifier3D
## Lleva las manos de un robot a su instrumento: dos huesos por brazo (hombro y codo) resueltos a
## mano, encima de la animación que tenga puesta. song_stage.gd mueve los puntos `right` y `left`
## al ritmo de lo que toca.

var right := Vector3.ZERO      # destino de cada mano, en el espacio de `space`
var left := Vector3.ZERO
var space: Node3D              # el instrumento
var weight := 0.0              # 0 = la animación, 1 = las manos en el instrumento
var goal := 0.0

var _arms := []

func attach(rig: RobotRig) -> void:
	rig.esqueleto.add_child(self)
	for s in ["d", "i"]:
		_arms.append([rig.esqueleto.find_bone("hombro_" + s), rig.esqueleto.find_bone("codo_" + s), rig.esqueleto.find_bone("mano_" + s)])

func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	weight = move_toward(weight, goal, delta * 2.5)
	if sk == null or space == null or weight <= 0.0:
		return
	var to := sk.global_transform.affine_inverse() * space.global_transform
	for i in 2:
		if _arms[i][0] >= 0:
			_reach(sk, _arms[i], to * (right if i == 0 else left), 1.0 if i == 0 else -1.0)

func _reach(sk: Skeleton3D, arm: Array, target: Vector3, side: float) -> void:
	var a := sk.get_bone_rest(arm[1]).origin.length()
	var b := sk.get_bone_rest(arm[2]).origin.length()
	var par := sk.get_bone_global_pose(sk.get_bone_parent(arm[0]))
	var s := par * sk.get_bone_pose_position(arm[0])
	var d := target - s
	var l := clampf(d.length(), absf(a - b) + 0.02, (a + b) * 0.995)
	var dir := d.normalized()
	# El codo, hacia fuera, abajo y un poco atrás.
	var pole := Vector3(side * 0.75, -0.8, 0.35)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var c := clampf((a * a + l * l - b * b) / (2.0 * a * l), -1.0, 1.0)
	var elbow := s + dir * a * c + pole * a * sqrt(1.0 - c * c)
	var u := (elbow - s).normalized()
	var f := (s + dir * l - elbow).normalized()
	var x := u.cross(f)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	var up := Basis(x, -u, x.cross(-u))
	var lo := Basis(x, -f, x.cross(-f))
	_turn(sk, arm[0], par.basis.orthonormalized().inverse() * up)
	_turn(sk, arm[1], up.inverse() * lo)

func _turn(sk: Skeleton3D, bone: int, want: Basis) -> void:
	sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(want.get_rotation_quaternion(), smoothstep(0.0, 1.0, weight)))
