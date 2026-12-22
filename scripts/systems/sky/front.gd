class_name SkyFront
extends Node3D
## Lo que trae el cielo de un planeta: el enjambre, la helada, la tormenta, las fumarolas… sky.gd
## decide cuándo y con cuánta fuerza; cada frente sabe hacerlo. Aquí, lo que todos tienen que
## poder responder.

const COAT := preload("res://shaders/coat.gdshader")

var sky: GameSystem
var world: Node
var cfg: Dictionary            # su parte de data/systems/sky.json
var _coats := {}               # id de instancia de un edificio -> material de la capa que lo cubre

func setup() -> void:
	pass

func tick(_delta: float) -> void:
	pass

## Sitios fijos que necesita en el planeta (ver GameSystem.place). Se llama antes de crear nada.
static func sites(_sky: GameSystem, _cfg: Dictionary, _taken: Array) -> Array:
	return []

## Edificios que la noche puede apagar.
func targets() -> Array:
	return []

## Llega una oleada de fuerza `n` por el ángulo `side` (radianes en el suelo, 0 = este).
func wave(_n: int, _side: float) -> void:
	pass

## Lo que habría pasado en `waves` oleadas de fuerza `n` si RIKO duerme.
func sleep(_waves: int, _n: int) -> void:
	pass

func dawn() -> void:
	pass

## Cuántos siguen ahí ahora mismo (chispas en el aire, máquinas heladas…).
func active() -> int:
	return 0

func stops(_b: Node) -> bool:
	return false

func mult(_what: String, _who: Variant) -> float:
	return 1.0

func add(_what: String, _who: Variant) -> float:
	return 0.0

func on_pulse(_from: Vector3) -> void:
	pass

## Texto corto encima de un edificio, o "".
func status(_b: Node) -> String:
	return ""

## Fila propia bajo la batería: {glyph, color, text}, o {}.
func row() -> Dictionary:
	return {}

func interaction(_pos: Vector3) -> Dictionary:
	return {}

## Condición propia de este frente para las lecciones ("sys:sky:…").
func check(_cond: String) -> bool:
	return false

## Paso de la guía para volver a poner en marcha un edificio que este frente ha parado.
func blocked(_b: Node, _guide: RefCounted) -> Dictionary:
	return {}

func draw_radar(_hud: Node, _at: Callable) -> void:
	pass

func draw_map(_map: Control) -> void:
	pass

# ------------------------------------------------------------------ ayudas
## Máquinas conectadas que gastan o guardan energía: lo que se puede apagar.
func machines() -> Array:
	return world.colony.buildings.filter(func(b): return b.connected and b.id != "beacon" and not b.def.has("rod") and (float(b.def.get("power", 0.0)) < 0.0 or b.def.has("store")))

## Centro de una lista de edificios (la baliza si está vacía) y metros hasta el más alejado.
func around(list: Array) -> Dictionary:
	if list.is_empty():
		return {"c": world.colony.find_one("beacon").global_position, "r": 6.0}
	var sum := Vector3.ZERO
	for b in list:
		sum += b.global_position
	var c := sum / list.size()
	var r := 6.0
	for b in list:
		r = maxf(r, flat(b.global_position, c))
	return {"c": c, "r": r}

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Cubre un edificio de ceniza, hielo o luz (`amount`, de 0 a 1; con 0 se quita).
func coat(b: Node, amount: float, color: Color, wrap: float, shine: float) -> void:
	var id := b.get_instance_id()
	if amount <= 0.01:
		if _coats.has(id):
			b.mesh_inst.material_overlay = null
			if b.spin:
				b.spin.material_overlay = null
			_coats.erase(id)
		return
	if not _coats.has(id):
		var m := ShaderMaterial.new()
		m.shader = COAT
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("wrap", wrap)
		m.set_shader_parameter("shine", shine)
		_coats[id] = m
		b.mesh_inst.material_overlay = m
		if b.spin:
			b.spin.material_overlay = m
	_coats[id].set_shader_parameter("amount", amount)

## Volumen según lo lejos que está de RIKO (en dB, −60 = no se oye).
func loud(p: Vector3, near: float, far: float, db: float = 0.0) -> float:
	var d := flat(p, world.player.global_position)
	return -60.0 if d > far else db - 26.0 * clampf((d - near) / maxf(far - near, 1.0), 0.0, 1.0)

## Humo, fuego y nieve: motas blandas que miran a la cámara y toman el color de la partícula.
static func soft_mat() -> StandardMaterial3D:
	var gt := GradientTexture2D.new()
	gt.width = 64
	gt.height = 64
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color.WHITE)
	gt.gradient.set_color(1, Color(1, 1, 1, 0))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = gt
	return m
