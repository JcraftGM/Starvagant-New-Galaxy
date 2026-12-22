class_name RobotRig
extends Node3D
## Un robot hecho con el creador de personajes del Starvagant original (aspectos y exportador en
## tools/original/): su malla con huesos, sus animaciones y lo que se mueve por código (párpados,
## mirada, antenas, capas). Mira a +X, como todos los modelos del juego.
##
## Quien lo usa le dice en cada fotograma a qué velocidad va (mover) y qué hace:
##   actuar("minar_mano", true)   cuerpo entero, hasta soltar()
##   actuar("recoger")            cuerpo entero, una vez
##   gesto("guantes_gancho")      solo brazos y cabeza, encima de lo que haga

const DIR := "res://assets/models/original/robots/%s.glb"
const BUCLES := ["quieto", "andar", "trotar", "correr", "agachado", "minar_mano", "salto_aire", "picar", "segar",
	"pose_sentado", "pose_apoyado", "pose_trabajando", "pose_calentandose", "pose_agachado"]
const ARRIBA := ["torso", "cuello", "cabeza", "hombro_i", "codo_i", "mano_i", "dedos_i", "hombro_d", "codo_d", "mano_d", "dedos_d",
	"piston-vastago-codo_i", "piston-cuerpo-hombro_i", "piston-vastago-codo_d", "piston-cuerpo-hombro_d"]
const GESTOS := ["gesto_estirar", "gesto_reloj", "gesto_cuello", "gesto_pie", "gesto_mirar", "gesto_sacudir", "gesto_rascar", "gesto_jarras"]

static var _medidas := {}
static var _materiales := {}

var id: String
var medidas: Dictionary
var esqueleto: Skeleton3D
var malla: MeshInstance3D
var anim: AnimationPlayer
var arbol: AnimationTree
var retoques: RobotRetoques
## Gestos de espera al azar cuando lleva un rato quieto.
var gestos := true
var velocidad := 0.0

var _bt: AnimationNodeBlendTree
var _ranura := ""           # "a" o "b": la del cuerpo entero que suena
var _accion := ""
var _accion_bucle := false
var _resto := 0.0
var _gesto_en := 6.0
var _v := 0.0

static func crear(p_id: String) -> RobotRig:
	var r := RobotRig.new()
	r.id = p_id
	r._montar()
	return r

static func existe(p_id: String) -> bool:
	return ResourceLoader.exists(DIR % p_id)

func _montar() -> void:
	if _medidas.is_empty():
		_medidas = JSON.parse_string(FileAccess.get_file_as_string("res://data/robots_modelo.json"))
	medidas = _medidas.get(id, {})
	var escena: Node3D = load(DIR % id).instantiate()
	escena.rotation.y = -PI / 2.0   # el original mira a -Z
	add_child(escena)
	esqueleto = escena.find_children("*", "Skeleton3D", true, false)[0]
	malla = escena.find_children("*", "MeshInstance3D", true, false)[0]
	anim = escena.find_children("*", "AnimationPlayer", true, false)[0]
	for s in malla.mesh.get_surface_count():
		var m := malla.mesh.surface_get_material(s)
		var propio := _material(m.resource_name if m else "liso")
		if propio:
			malla.set_surface_override_material(s, propio)
	pintar()
	for n in anim.get_animation_list():
		anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR if n in BUCLES else Animation.LOOP_NONE
	_montar_arbol()
	retoques = RobotRetoques.new()
	esqueleto.add_child(retoques)
	retoques.montar(self)
	_gesto_en = randf_range(4.0, 9.0)

static func _material(nombre: String) -> Material:
	var ruta := ""
	match nombre:
		"liso": ruta = "res://shaders/robot.gdshader"
		"liso_doble": ruta = "res://shaders/robot_doble.gdshader"
		"brillo": ruta = "res://shaders/robot_brillo.gdshader"
		"llama": ruta = "res://shaders/robot_llama.gdshader"
		_: return null   # las telas con dibujo traen su textura
	if not _materiales.has(ruta):
		var m := ShaderMaterial.new()
		m.shader = load(ruta)
		_materiales[ruta] = m
	return _materiales[ruta]

func duracion(clip: String) -> float:
	return anim.get_animation(clip).length if anim.has_animation(clip) else 0.0

## Segundo de una marca del original (coger, golpe, pulsa…), o -1.
func marca(clip: String, nombre: String) -> float:
	return float(medidas.get("marcas", {}).get(clip, {}).get(nombre, -1.0))

func altura() -> float:
	return float(medidas.get("altura", 2.0))

# ------------------------------------------------------------------ Árbol de animación

func _nodo_anim(nombre: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = nombre
	return n

func _montar_arbol() -> void:
	_bt = AnimationNodeBlendTree.new()
	# Movimiento: quieto → andar → trotar → correr. Los tres bucles van con la misma fase (cada uno
	# con su ritmo), así que se mezclan sin que se crucen los pies.
	_bt.add_node("quieto", _nodo_anim("quieto"))
	for c in ["andar", "trotar", "correr"]:
		_bt.add_node(c, _nodo_anim(c))
		_bt.add_node("r_" + c, AnimationNodeTimeScale.new())
		_bt.connect_node("r_" + c, 0, c)
	for m in ["m_trotar", "m_correr", "m_mueve"]:
		var b := AnimationNodeBlend2.new()
		b.sync = true
		_bt.add_node(m, b)
	_bt.connect_node("m_trotar", 0, "r_andar")
	_bt.connect_node("m_trotar", 1, "r_trotar")
	_bt.connect_node("m_correr", 0, "m_trotar")
	_bt.connect_node("m_correr", 1, "r_correr")
	_bt.connect_node("m_mueve", 0, "quieto")
	_bt.connect_node("m_mueve", 1, "m_correr")
	# Cuerpo entero: dos ranuras que se turnan, para fundir una acción con la siguiente.
	var t := AnimationNodeTransition.new()
	t.xfade_time = 0.22
	t.allow_transition_to_self = true
	t.add_input("base")
	t.add_input("a")
	t.add_input("b")
	for i in t.get_input_count():
		t.set_input_reset(i, i != 0)
	_bt.add_node("cuerpo", t)
	_bt.connect_node("cuerpo", 0, "m_mueve")
	for r in ["a", "b"]:
		_bt.add_node("clip_" + r, _nodo_anim("quieto"))
		_bt.add_node("r_" + r, AnimationNodeTimeScale.new())
		_bt.connect_node("r_" + r, 0, "clip_" + r)
	_bt.connect_node("cuerpo", 1, "r_a")
	_bt.connect_node("cuerpo", 2, "r_b")
	# Gestos: solo de cintura para arriba.
	var os := AnimationNodeOneShot.new()
	os.fadein_time = 0.15
	os.fadeout_time = 0.25
	os.filter_enabled = true
	var raiz := anim.get_node(anim.root_node)
	var ruta := str(raiz.get_path_to(esqueleto))
	for h in ARRIBA:
		os.set_filter_path(NodePath(ruta + ":" + h), true)
	_bt.add_node("gesto", os)
	_bt.add_node("clip_gesto", _nodo_anim("saludo"))
	_bt.add_node("r_gesto", AnimationNodeTimeScale.new())
	_bt.connect_node("r_gesto", 0, "clip_gesto")
	_bt.connect_node("gesto", 0, "cuerpo")
	_bt.connect_node("gesto", 1, "r_gesto")
	_bt.connect_node("output", 0, "gesto")
	arbol = AnimationTree.new()
	arbol.tree_root = _bt
	add_child(arbol)
	arbol.anim_player = arbol.get_path_to(anim)
	arbol.active = true
	arbol.set("parameters/cuerpo/transition_request", "base")

func _process(delta: float) -> void:
	_v = lerpf(_v, velocidad, 1.0 - exp(-delta * 10.0))
	var vel: Dictionary = medidas.get("velocidad", {})
	var va: float = vel.get("andar", 1.0)
	var vt: float = vel.get("trotar", 4.0)
	var vc: float = vel.get("correr", 7.0)
	var kt := clampf((_v - va) / (vt - va), 0.0, 1.0)
	var kc := clampf((_v - vt) / (vc - vt), 0.0, 1.0)
	# Zancadas por segundo: las de la mezcla que se ve, a la velocidad de verdad.
	var za := va * duracion("andar")
	var zt := vt * duracion("trotar")
	var zc := vc * duracion("correr")
	var zancada := lerpf(lerpf(za, zt, kt), zc, kc)
	var ritmo := maxf(_v, 0.3) / maxf(zancada, 0.1)
	for c in ["andar", "trotar", "correr"]:
		arbol.set("parameters/r_%s/scale" % c, ritmo * duracion(c))
	arbol.set("parameters/m_trotar/blend_amount", kt)
	arbol.set("parameters/m_correr/blend_amount", kc)
	arbol.set("parameters/m_mueve/blend_amount", smoothstep(0.12, maxf(0.45, va * 0.6), _v))
	if _accion != "" and not _accion_bucle:
		_resto -= delta
		if _resto <= 0.0:
			soltar()
	# Gestos de espera, como en el original: si lleva un rato quieto y libre.
	if gestos and _accion == "" and _v < 0.1:
		_gesto_en -= delta
		if _gesto_en <= 0.0:
			actuar(GESTOS[randi() % GESTOS.size()])
			_gesto_en = randf_range(7.0, 14.0)
	else:
		_gesto_en = maxf(_gesto_en, 4.0)
		if _accion.begins_with("gesto_") and _v > 0.3:
			soltar()

# ------------------------------------------------------------------ Lo que hace

func mover(v: float) -> void:
	velocidad = v

## Una acción de cuerpo entero. `bucle`: sigue hasta soltar(). `dura`: la estira a esos segundos.
func actuar(clip: String, bucle: bool = false, dura: float = -1.0, ritmo: float = 1.0) -> void:
	if not anim.has_animation(clip):
		return
	if _accion == clip and bucle:
		return
	var largo := duracion(clip)
	if dura > 0.0:
		ritmo = largo / dura
	_ranura = "b" if _ranura == "a" else "a"
	(_bt.get_node("clip_" + _ranura) as AnimationNodeAnimation).animation = clip
	arbol.set("parameters/r_%s/scale" % _ranura, ritmo)
	arbol.set("parameters/cuerpo/transition_request", _ranura)
	_accion = clip
	_accion_bucle = bucle
	_resto = largo / maxf(ritmo, 0.01) - 0.2

func soltar(clip: String = "") -> void:
	if _accion == "" or (clip != "" and _accion != clip):
		return
	_accion = ""
	_accion_bucle = false
	arbol.set("parameters/cuerpo/transition_request", "base")

func accion() -> String:
	return _accion

## Un gesto de cintura para arriba, encima de lo que haga el cuerpo.
func gesto(clip: String, ritmo: float = 1.0) -> void:
	if not anim.has_animation(clip):
		return
	(_bt.get_node("clip_gesto") as AnimationNodeAnimation).animation = clip
	arbol.set("parameters/r_gesto/scale", ritmo)
	arbol.set("parameters/gesto/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func saludar() -> void:
	gesto("saludo")

## Hacia dónde mira la cabeza (punto del mundo), o null para que mire a su aire.
func mirar(p: Variant) -> void:
	retoques.objetivo = p

func destello(color: Color, fuerza: float = 0.8, dura: float = 0.35) -> void:
	malla.set_instance_shader_parameter("destello_color", color)
	malla.set_instance_shader_parameter("destello", fuerza)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: malla.set_instance_shader_parameter("destello", v), fuerza, 0.0, dura)

## Le pone la pintura elegida en los puestos de trueque (solo RIKO la lleva).
func pintar() -> void:
	malla.set_instance_shader_parameter("pintura", Models.paint_of(id))

## Posición en el mundo de un hueso (la mano, la cabeza…).
func hueso_global(nombre: String) -> Vector3:
	var b := esqueleto.find_bone(nombre)
	if b < 0:
		return global_position
	return esqueleto.global_transform * esqueleto.get_bone_global_pose(b).origin

## Largo del muslo (x) y altura de la rodilla (y), en reposo: para sentarlo en su sitio.
func piernas() -> Vector3:
	var rodilla := esqueleto.find_bone("rodilla_i")
	var muslo := esqueleto.find_bone("muslo_i")
	if rodilla < 0 or muslo < 0:
		return Vector3.ZERO
	var yr := esqueleto.get_bone_global_rest(rodilla).origin.y
	return Vector3(esqueleto.get_bone_global_rest(muslo).origin.y - yr, yr, 0)

## Cuelga algo de un hueso (una herramienta en la mano).
func colgar(nodo: Node3D, hueso: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.bone_name = hueso
	esqueleto.add_child(a)
	a.add_child(nodo)
	return a
