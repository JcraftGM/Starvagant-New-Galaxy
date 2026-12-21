class_name RobotRetoques
extends SkeletonModifier3D
## Lo que los robots del original mueven por código, encima de sus animaciones: parpadeo, mirada,
## inclinarse al arrancar y girar, antenas y bufandas con muelle, capas y la llama de los flotantes.

var rig: RobotRig
var objetivo: Variant = null       # punto del mundo al que mira, o null

var _cuello := -1
var _cabeza := -1
var _cadera := -1
var _torso := -1
var _parpados: Array[int] = []
var _pupila := -1
var _llama := -1
var _capas: Array[Dictionary] = []
var _colgantes: Array[Dictionary] = []

var _t := 0.0
var _parpadea_en := 2.0
var _parpadeo := -1.0
var _mira := Vector2.ZERO          # yaw, pitch
var _mira_a := Vector2.ZERO
var _mira_en := 1.0
var _pos_antes := Vector3.INF
var _yaw_antes := 0.0
var _vel := Vector3.ZERO
var _cabeceo := 0.0
var _ladeo := 0.0

func montar(p_rig: RobotRig) -> void:
	rig = p_rig
	var sk := rig.esqueleto
	var m := rig.medidas
	_cuello = sk.find_bone("cuello")
	_cabeza = sk.find_bone("cabeza")
	_cadera = sk.find_bone("cadera")
	_torso = sk.find_bone("torso")
	for p in m.get("parpados", []):
		_parpados.append(sk.find_bone(p))
	if m.get("pupila") != null:
		_pupila = sk.find_bone(m.pupila)
	if m.get("llama") != null:
		_llama = sk.find_bone(m.llama)
	for c in m.get("capas", []):
		_capas.append({"h": sk.find_bone(c.hueso), "ang": 0.12, "v": 0.0})
	for c in m.get("colgantes", []):
		_colgantes.append({
			"h": sk.find_bone(c.hueso), "dir": Vector3(c.dir[0], c.dir[1], c.dir[2]), "largo": float(c.largo),
			"w": TAU * float(c.frecuencia), "am": float(c.amortigua), "max": float(c.maxAngulo), "g": float(c.gravedad),
			"fuera": Vector3(c.fuera[0], c.fuera[1], c.fuera[2]) if c.fuera != null else Vector3.ZERO,
			"lejos": Vector3.ZERO, "sep": Vector3.ZERO, "sitio": Vector3.INF, "vel": Vector3.ZERO})
	_t = randf() * 20.0
	_parpadea_en = randf_range(1.0, 4.0)

func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or rig == null or delta <= 0.0:
		return
	delta = minf(delta, 0.1)
	_t += delta
	_movimiento(delta)
	_cara(sk, delta)
	# Inclinarse al acelerar y en las curvas.
	if _torso >= 0:
		sk.set_bone_pose_rotation(_torso, Quaternion(Vector3.RIGHT, _cabeceo) * Quaternion(Vector3.BACK, _ladeo * 0.5) * sk.get_bone_pose_rotation(_torso))
	if _cadera >= 0:
		sk.set_bone_pose_rotation(_cadera, Quaternion(Vector3.BACK, _ladeo) * sk.get_bone_pose_rotation(_cadera))
		if _llama >= 0:
			var p := sk.get_bone_pose_position(_cadera)
			sk.set_bone_pose_position(_cadera, p + Vector3(0, sin(_t * 2.1) * 0.05, 0))
			sk.set_bone_pose_scale(_llama, Vector3(1.0, 0.85 + sin(_t * 31.0) * 0.08 + sin(_t * 17.3) * 0.07 + minf(_vel.length() * 0.08, 0.5), 1.0))
	for c in _colgantes:
		_colgante(sk, c, delta)
	for c in _capas:
		var rapido := _vel.length()
		var corre := minf(1.0, rapido / 3.0)
		var quiere := 0.12 + minf(1.05, rapido * 0.13) + sin(_t * 7.3) * 0.035 * corre + sin(_t * 1.7) * 0.015
		c.v += (quiere - c.ang) * 42.0 * delta
		c.v *= exp(-delta * 7.0)
		c.ang += c.v * delta
		sk.set_bone_pose_rotation(c.h, Quaternion(Vector3.RIGHT, -c.ang) * Quaternion(Vector3.BACK, sin(_t * 5.1) * 0.05 * corre))

func _movimiento(delta: float) -> void:
	var p := rig.global_position
	var yaw := rig.global_rotation.y
	if not _pos_antes.is_finite() or p.distance_to(_pos_antes) > 3.0:
		_pos_antes = p
		_yaw_antes = yaw
	var v := (p - _pos_antes) / delta
	v.y = 0.0
	_pos_antes = p
	var antes := _vel.length()
	_vel = _vel.lerp(v, 1.0 - exp(-delta * 9.0))
	var acel := clampf((_vel.length() - antes) / delta, -30.0, 30.0)
	var giro := wrapf(yaw - _yaw_antes, -PI, PI) / delta
	_yaw_antes = yaw
	var rapido := _vel.length()
	_cabeceo = lerpf(_cabeceo, clampf(-acel * 0.016, -0.2, 0.14), 1.0 - exp(-delta * 6.0))
	_ladeo = lerpf(_ladeo, clampf(giro * rapido * 0.03, -0.28, 0.28), 1.0 - exp(-delta * 6.0))

func _cara(sk: Skeleton3D, delta: float) -> void:
	_parpadea_en -= delta
	if _parpadea_en <= 0.0:
		_parpadeo = 0.0
		_parpadea_en = randf_range(2.5, 6.5)
	var parpado := 1.0
	if _parpadeo >= 0.0:
		_parpadeo += delta
		parpado = maxf(0.08, absf(1.0 - _parpadeo / 0.08))
		if _parpadeo > 0.16:
			_parpadeo = -1.0
	for b in _parpados:
		var s := sk.get_bone_rest(b).basis.get_scale()
		sk.set_bone_pose_scale(b, Vector3(s.x, s.y * parpado, s.z))
	# Mirada: el punto que le den o, cada pocos segundos, a otro sitio.
	if objetivo is Vector3:
		var l: Vector3 = rig.global_transform.affine_inverse() * (objetivo as Vector3)
		_mira_a = Vector2(clampf(atan2(-l.z, l.x), -0.9, 0.9), clampf(atan2(l.y - rig.altura() * 0.85, Vector2(l.x, l.z).length()), -0.5, 0.4))
	else:
		_mira_en -= delta
		if _mira_en <= 0.0:
			_mira_en = randf_range(2.0, 5.5)
			_mira_a = Vector2(randf_range(-0.55, 0.55), randf_range(-0.12, 0.18))
	var quiere := _mira_a
	if rig.accion() != "" and not objetivo is Vector3:
		quiere = Vector2.ZERO   # las acciones llevan la cabeza ellas
	_mira = _mira.lerp(quiere, 1.0 - exp(-delta * 6.0))
	if _cuello >= 0:
		sk.set_bone_pose_rotation(_cuello, sk.get_bone_pose_rotation(_cuello) * Quaternion(Vector3.UP, _mira.x * 0.35) * Quaternion(Vector3.RIGHT, _mira.y * 0.4))
	if _cabeza >= 0:
		sk.set_bone_pose_rotation(_cabeza, sk.get_bone_pose_rotation(_cabeza) * Quaternion(Vector3.UP, _mira.x * 0.65) * Quaternion(Vector3.RIGHT, _mira.y * 0.6))
	if _pupila >= 0:
		sk.set_bone_pose_position(_pupila, sk.get_bone_rest(_pupila).origin + Vector3(-_mira.x * 0.05, _mira.y * 0.05, 0))

## Un colgante con la punta suelta (render/colgantes.ts del original): se queda atrás al arrancar,
## frenar y girar, y vuelve rebotando.
func _colgante(sk: Skeleton3D, c: Dictionary, delta: float) -> void:
	var b: int = c.h
	var padre := sk.get_bone_parent(b)
	var mp := sk.global_transform * sk.get_bone_global_pose(padre)
	var inv := mp.affine_inverse()
	var pie := sk.get_bone_rest(b).origin
	var d: Vector3 = c.dir
	if c.g > 0.0:
		var abajo := (inv.basis * Vector3.DOWN).normalized()
		d = (Quaternion.IDENTITY.slerp(_entre(Vector3.DOWN, abajo), c.g) * d).normalized()
	var base: Vector3 = mp * pie
	var punta: Vector3 = mp * (pie + d * c.largo)
	if not (c.sitio as Vector3).is_finite() or punta.distance_to(c.sitio) > 3.0:
		c.sitio = punta
		c.vel = Vector3.ZERO
		c.lejos = Vector3.ZERO
		c.sep = Vector3.ZERO
	var v: Vector3 = (punta - c.sitio) / delta
	var a: Vector3 = ((v - c.vel) / delta).limit_length(80.0)
	c.sitio = punta
	c.vel = v
	var n := clampi(ceili(delta * 30.0), 1, 4)
	var h := delta / n
	for i in n:
		var ac: Vector3 = -c.lejos * c.w * c.w - c.sep * 2.0 * c.am * c.w - a
		c.sep += ac * h
		c.lejos += c.sep * h
	var largo := base.distance_to(punta)
	if largo < 0.0001:
		return
	var reposo: Vector3 = (punta - base) / largo
	var dir: Vector3 = (punta + c.lejos - base).normalized()
	var ang: float = reposo.angle_to(dir)
	var tope := false
	if ang > c.max:
		dir = reposo.slerp(dir, c.max / ang).normalized()
		tope = true
	var local := (inv.basis * dir).normalized()
	if c.fuera != Vector3.ZERO:
		var dentro: float = local.dot(c.fuera) - (c.dir as Vector3).dot(c.fuera)
		if dentro < 0.0:
			local = (local - c.fuera * dentro).normalized()
			dir = (mp.basis * local).normalized()
			tope = true
	c.lejos = base + dir * largo - punta
	if tope:
		c.sep *= 0.5
	sk.set_bone_pose_rotation(b, _entre(c.dir, local))

static func _entre(a: Vector3, b: Vector3) -> Quaternion:
	if a.dot(b) < -0.9999:
		return Quaternion(Vector3.RIGHT, PI)
	return Quaternion(a, b)
