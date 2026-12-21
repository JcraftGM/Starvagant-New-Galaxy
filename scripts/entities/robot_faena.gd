class_name RobotFaena
extends Node3D
## Lo que un robot hace con las manos al trabajar: saca la herramienta del original (cortador de
## mineral u hoz), pone la animación que toca y, si pica, lanza el rayo hasta la cosa con chispas.

const DATOS := "res://data/objetos_original.json"
const HOZ := "guadana-hoz-faena"
const SIEGA := ["bush", "flower", "shroom"]
const COGE := ["core", "pearl", "hollow"]
const TOCA := ["probe", "altar", "echo"]

static var _herramientas := {}

var rig: RobotRig
var modo := ""               # "", "picar", "segar", "coger", "tocar"
var _cortador: BoneAttachment3D
var _hoz: BoneAttachment3D
var _boca: Marker3D
var _rayo: MeshInstance3D
var _mat: StandardMaterial3D
var _chispas: CPUParticles3D
var _luz: OmniLight3D
var _punto := Vector3.ZERO
var _t := 0.0

static func crear(p_rig: RobotRig) -> RobotFaena:
	var f := RobotFaena.new()
	f.rig = p_rig
	return f

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	if _herramientas.is_empty():
		_herramientas = JSON.parse_string(FileAccess.get_file_as_string(DATOS)).herramientas
	var id: String = rig.medidas.get("cortador", "minero-picolaser")
	var info: Dictionary = _herramientas[id]
	var color := Color(info.color)
	_cortador = _colgar(id)
	_boca = Marker3D.new()
	_boca.position = Vector3(info.boca[0], info.boca[1], info.boca[2])
	_cortador.add_child(_boca)
	_hoz = _colgar(HOZ)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(color.r * 1.7, color.g * 1.7, color.b * 1.7, 0.92)
	_rayo = MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.035
	cil.bottom_radius = 0.05
	cil.height = 1.0
	cil.radial_segments = 6
	cil.rings = 1
	_rayo.mesh = cil
	_rayo.material_override = _mat
	_rayo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rayo.visible = false
	add_child(_rayo)
	_chispas = CPUParticles3D.new()
	_chispas.amount = 22
	_chispas.lifetime = 0.55
	_chispas.emitting = false
	_chispas.local_coords = false
	_chispas.spread = 65.0
	_chispas.initial_velocity_min = 1.5
	_chispas.initial_velocity_max = 4.5
	_chispas.gravity = Vector3(0, -9, 0)
	_chispas.scale_amount_min = 0.03
	_chispas.scale_amount_max = 0.09
	var bola := SphereMesh.new()
	bola.radius = 0.5
	bola.height = 1.0
	bola.radial_segments = 5
	bola.rings = 2
	_chispas.mesh = bola
	_chispas.material_override = _mat
	add_child(_chispas)
	_luz = OmniLight3D.new()
	_luz.light_color = color
	_luz.omni_range = 4.0
	_luz.visible = false
	add_child(_luz)

func _colgar(id: String) -> BoneAttachment3D:
	var m := MeshInstance3D.new()
	m.mesh = Models.mesh("original/objetos/" + id)
	var a := rig.colgar(m, "mano_d")
	a.visible = false
	return a

static func modo_para(k: String) -> String:
	if k in SIEGA:
		return "segar"
	if k in COGE:
		return "coger"
	if k in TOCA:
		return "tocar"
	return "picar"

## Trabajar en una cosa del mundo ({k, p, s}). Se puede llamar en cada fotograma.
func trabajar(cosa: Dictionary, dura: float) -> void:
	var m := modo_para(cosa.k)
	var alto := 1.1 if Kinds.get_kind(cosa.k).get("verb", "") in ["act_cut", "act_tap"] and cosa.k != "log" else 0.5
	var p: Vector3 = cosa.p + Vector3.UP * alto * float(cosa.s)
	# El rayo toca la superficie, no el centro
	var hacia := rig.global_position - p
	hacia.y = 0.0
	p += hacia.normalized() * minf(Kinds.collide_radius(cosa.k) * float(cosa.s) * 0.7, hacia.length() * 0.6)
	_punto = p
	if modo == m:
		return
	parar()
	modo = m
	_t = 0.0
	rig.mirar(p)
	match m:
		"picar":
			_cortador.visible = true
			rig.actuar("picar", true)
		"segar":
			_hoz.visible = true
			rig.actuar("segar", true)
		"coger":
			rig.actuar("recoger", false, maxf(dura, 1.4))
		"tocar":
			rig.actuar("interactuar", false, maxf(dura, 1.4))

func parar() -> void:
	if modo == "":
		return
	modo = ""
	_cortador.visible = false
	_hoz.visible = false
	_rayo.visible = false
	_luz.visible = false
	_chispas.emitting = false
	rig.mirar(null)
	rig.soltar()

func _process(delta: float) -> void:
	if modo != "picar":
		return
	_t += delta
	if _t < 0.22:   # mientras levanta el cortador
		return
	var a := _boca.global_position
	var d := _punto - a
	var l := d.length()
	if l < 0.05:
		_rayo.visible = false
		return
	var dir := d / l
	var lado := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var g := 1.0 + sin(_t * 47.0) * 0.25
	_rayo.global_transform = Transform3D(Basis(lado * g, dir * l, lado.cross(dir) * g), a + d * 0.5)
	_rayo.visible = true
	_chispas.global_position = _punto
	_chispas.direction = (-dir + Vector3.UP).normalized()
	_chispas.emitting = true
	_luz.global_position = _punto - dir * 0.3
	_luz.light_energy = 1.2 + sin(_t * 31.0) * 0.4
	_luz.visible = true
