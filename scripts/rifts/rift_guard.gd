extends Node3D
## Vigía de la grieta: una máscara uriana que flota. Patrulla con un abanico de luz delante o,
## en las salas de caza, duerme hasta que alguien se lleva la luz. Si alcanza a RIKO le bebe
## batería y se queda quieto un rato. El pulso lo deja a oscuras.

const Art := preload("res://scripts/rifts/rift_art.gd")

var room: Node3D
var how := "patrol"             # patrol o hunt
var route: Array = []           # puntos en el plano de la sala
var at := Vector2.ZERO
var look := Vector2(0, -1)
var awake := true
var notice := 0.0               # 0..1: cuánto lleva viendo a RIKO
var _leg := 0
var _rest := 0.0
var _pause := 0.0
var _t := 0.0
var _body: Node3D
var _cone: MeshInstance3D
var _mat: StandardMaterial3D
var _eye: OmniLight3D

func setup() -> void:
	at = route[0]
	awake = how == "patrol"
	_t = room.rng.randf() * 10.0
	_body = Art.model("rift_guard")
	add_child(_body)
	_mat = Art.light_mat(Color(1.0, 0.75, 0.35, 0.5))
	if how == "patrol":
		_cone = Art.inst(Art.cone_mesh(room.cfg.guard.sight, room.cfg.guard.cone), _mat)
	else:
		_cone = Art.glow_disc(2.4, Color(1.0, 0.3, 0.2, 0.35))
		_mat = _cone.material_override
	_cone.position.y = 0.09
	add_child(_cone)
	_eye = OmniLight3D.new()
	_eye.position = Vector3(0, 1.6, -0.8)
	_eye.light_color = Color("ffb050")
	_eye.omni_range = 4.5
	_eye.light_energy = 1.0
	add_child(_eye)
	if route.size() > 1:
		look = (Vector2(route[1]) - at).normalized()
	_place()

func _place() -> void:
	position = Vector3(at.x, 0.0, -at.y)
	rotation.y = atan2(-look.x, look.y)
	_body.position.y = (1.35 if awake else 0.75) + 0.14 * sin(_t * 1.7)

func _speed() -> float:
	return 1.0 + room.depth * float(room.cfg.guard.deeper)

func tick(delta: float, p: Vector2) -> void:
	_t += delta
	_rest = maxf(0.0, _rest - delta)
	var color := Color(1.0, 0.75, 0.35, 0.5)
	if _rest > 0.0:
		notice = 0.0
		color = Color(0.3, 0.45, 0.9, 0.16)
	elif how == "patrol":
		_patrol(delta, p)
		color = color.lerp(Color(1.0, 0.14, 0.08, 0.95), notice)
	elif awake:
		_hunt(delta, p)
		color = Color(1.0, 0.2, 0.1, 0.7)
	else:
		color = Color(0.4, 0.5, 1.0, 0.15)
	_mat.albedo_color = _mat.albedo_color.lerp(color, 1.0 - exp(-delta * 8.0))
	_eye.light_color = Color(color, 1.0)
	_eye.light_energy = 1.2 if awake and _rest <= 0.0 else 0.25
	_place()

func _patrol(delta: float, p: Vector2) -> void:
	var sees := sees_at(p)
	notice = clampf(notice + delta / float(room.cfg.guard.notice) * (1.0 if sees else -0.8), 0.0, 1.0)
	if notice >= 1.0:
		room.hurt(to_global(Vector3(0, 1.5, 0)))
		_rest = room.cfg.guard.rest
		return
	if sees:      # se queda mirando
		_turn(p - at, delta * 3.0)
		return
	if route.size() < 2:
		return
	_pause = maxf(0.0, _pause - delta)
	var to: Vector2 = route[(_leg + 1) % route.size()]
	var d := to - at
	if d.length() < 0.15:
		_leg = (_leg + 1) % route.size()
		_pause = 0.7
		return
	_turn(d, delta * 3.5)
	if _pause <= 0.0 and look.dot(d.normalized()) > 0.9:
		at = at.move_toward(to, float(room.cfg.guard.speed) * _speed() * (1.25 if room.place.pact == "watch" else 1.0) * delta)

func _hunt(delta: float, p: Vector2) -> void:
	if not p.is_finite():
		return
	var d := p - at
	_turn(d, delta * 5.0)
	# Rodea las columnas y no se amontona con los demás
	var step := d.normalized()
	for b in room.def.get("blocks", []):
		var away: Vector2 = at - room.plane(b)
		var gap := away.length() - float(b[2]) - 0.7
		if gap < 1.0:
			step += away.normalized() * (1.0 - gap) + away.normalized().orthogonal() * 0.5
	for g in room.guards:
		if g != self and g.at.distance_to(at) < 2.4:
			step += (at - g.at).normalized() * 0.6
	at += step.normalized() * float(room.cfg.hunter.speed) * _speed() * delta
	if d.length() < float(room.cfg.hunter.reach):
		room.hurt(to_global(Vector3(0, 1.5, 0)))
		_rest = room.cfg.hunter.rest

func sees_at(p: Vector2) -> bool:
	if not p.is_finite():
		return false
	var d := p - at
	var l := d.length()
	if l < 1.3:
		return true
	if l > float(room.cfg.guard.sight) or look.angle_to(d) > deg_to_rad(room.cfg.guard.cone) or look.angle_to(d) < -deg_to_rad(room.cfg.guard.cone):
		return false
	return room.clear_run(at, d / l, l) >= l - 0.05

func _turn(d: Vector2, k: float) -> void:
	if d.length() > 0.05:
		look = Vector2.from_angle(lerp_angle(look.angle(), d.angle(), clampf(k, 0.0, 1.0)))

## Se han llevado la luz.
func wake() -> void:
	if how == "hunt" and not awake:
		awake = true
		_rest = 0.8
		Sfx.play("chispa", -4.0, 0.6)

func stun() -> void:
	if awake:
		_rest = room.cfg.guard.stun
		notice = 0.0

## Fuera de peligro (sala abierta, o ya no puede quitar más): baja al suelo y se apaga.
func sleep(delta: float) -> void:
	_t += delta
	if room.entered:
		awake = false
	_mat.albedo_color.a = move_toward(_mat.albedo_color.a, 0.0 if room.entered else 0.4, delta)
	_eye.light_energy = move_toward(_eye.light_energy, 0.15, delta)
	_place()
