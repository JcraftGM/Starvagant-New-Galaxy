class_name PlanetGen
extends RefCounted
## Generador procedural de un planeta: alturas, biomas y color del suelo.
## Es determinista (semilla) y se puede llamar desde hilos: solo lee.

const WALK := 4.0                 # casilla de walkable()

var cfg: Dictionary
var seed_value: int
var size: float
var half: float
var hs: float              # escala de altura
var water: float           # nivel del líquido
var plateau: float
var liquid: String         # "water" | "lava" | "ice"
var biome_rules: Array
var biome_names: Array
var biome_cfg: Dictionary
var landing := Vector2.ZERO
var flats: Array[Vector4] = []   # zonas allanadas: x, z, radio y altura (sin escalar)
var landing_biome: String
var _land := {}                  # lo que ya calculó walkable()

var n_base := FastNoiseLite.new()
var n_detail := FastNoiseLite.new()
var n_plat := FastNoiseLite.new()
var n_moist := FastNoiseLite.new()
var n_dense := FastNoiseLite.new()
var n_color := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()

func _init(p_cfg: Dictionary, p_seed: int) -> void:
	cfg = p_cfg
	seed_value = p_seed + int(cfg.get("index", 0)) * 7919
	size = cfg.get("size", 1024)
	half = size * 0.5
	hs = cfg.get("height_scale", 22.0)
	water = cfg.get("water_level", -1.2)
	plateau = cfg.get("plateau", 0.55)
	liquid = cfg.get("liquid", "water")
	biome_cfg = cfg.get("biomes", {})
	biome_names = biome_cfg.keys()
	biome_rules = cfg.get("biome_rules", [])
	landing_biome = cfg.get("landing_biome", biome_names[0] if biome_names.size() > 0 else "")

	n_base.seed = seed_value
	n_base.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_base.frequency = cfg.get("base_freq", 0.0035)
	n_base.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_base.fractal_octaves = 4
	n_base.domain_warp_enabled = true
	n_base.domain_warp_amplitude = 40.0
	n_base.domain_warp_frequency = 0.004

	n_detail.seed = seed_value + 1
	n_detail.frequency = 0.02
	n_detail.fractal_octaves = 3

	n_plat.seed = seed_value + 2
	n_plat.frequency = 0.006
	n_plat.fractal_octaves = 2

	n_moist.seed = seed_value + 3
	n_moist.frequency = 0.006
	n_moist.fractal_octaves = 2

	n_dense.seed = seed_value + 4
	n_dense.frequency = 0.008
	n_dense.fractal_octaves = 3

	n_color.seed = seed_value + 5
	n_color.frequency = 0.08
	n_color.fractal_octaves = 2

	n_ridge.seed = seed_value + 6
	n_ridge.frequency = 0.01
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_ridge.fractal_octaves = 3

## Altura del terreno en coordenadas de mundo (metros).
func height(x: float, z: float) -> float:
	var c := n_base.get_noise_2d(x, z)
	var h := c * 0.6 + 0.1
	h += n_detail.get_noise_2d(x, z) * 0.09
	# Mesetas con escalones
	var p := (n_plat.get_noise_2d(x, z) * 0.5 + 0.5)
	var pm := smoothstep(plateau, plateau + 0.07, p)
	if pm > 0.0:
		var ridge := n_ridge.get_noise_2d(x, z) * 0.08
		h += pm * (0.55 + ridge)
	var style: String = cfg.get("terrain_style", "forest")
	if style == "volcanic":
		# Cauces de lava: el ridged invertido corta canales
		var ch := 1.0 - absf(n_ridge.get_noise_2d(x * 0.5, z * 0.5))
		h -= smoothstep(0.82, 0.97, ch) * 0.5
	elif style == "ice":
		h = lerpf(h, floor(h * 6.0) / 6.0, 0.35)
	elif style == "storm":
		h += absf(n_ridge.get_noise_2d(x * 0.7, z * 0.7)) * 0.25
	# Zona de aterrizaje llana
	var dl := Vector2(x, z).distance_to(landing)
	h = lerpf(0.12, h, smoothstep(26.0, 60.0, dl))
	for f in flats:
		var d2 := (x - f.x) * (x - f.x) + (z - f.y) * (z - f.y)
		if d2 < (f.z + FLAT_EDGE) * (f.z + FLAT_EDGE):
			h = lerpf(f.w, h, smoothstep(f.z, f.z + FLAT_EDGE, sqrt(d2)))
	# Bordes del mundo: montañas
	var e := maxf(absf(x), absf(z))
	h += smoothstep(half - 70.0, half - 5.0, e) * 1.6
	return h * hs

const FLAT_EDGE := 14.0      # metros en los que un llano se funde con el relieve

## Allana un círculo a su altura media (sin bajar del agua). Antes de generar el terreno.
func flatten(p: Vector2, r: float) -> void:
	var sum := height(p.x, p.y)
	for i in 12:
		var q := p + Vector2.from_angle(i * TAU / 12.0) * r * (0.45 if i % 2 == 0 else 0.9)
		sum += height(q.x, q.y)
	flats.append(Vector4(p.x, p.y, r, maxf(sum / 13.0, water + 1.2) / hs))

func is_liquid(x: float, z: float) -> bool:
	return height(x, z) < water

func moisture(x: float, z: float) -> float:
	return n_moist.get_noise_2d(x, z)

func density(x: float, z: float) -> float:
	return n_dense.get_noise_2d(x, z)

## Bioma en un punto, según las reglas del JSON del planeta (la primera que encaja gana).
func biome(x: float, z: float, h: float = INF) -> String:
	if h == INF:
		h = height(x, z)
	if Vector2(x, z).distance_to(landing) < 34.0:
		return landing_biome
	var hn := (h - water) / hs
	var m := moisture(x, z)
	var d := density(x, z)
	for r in biome_rules:
		if r.has("h_min") and hn < r.h_min: continue
		if r.has("h_max") and hn > r.h_max: continue
		if r.has("m_min") and m < r.m_min: continue
		if r.has("m_max") and m > r.m_max: continue
		if r.has("d_min") and d < r.d_min: continue
		if r.has("d_max") and d > r.d_max: continue
		return r.biome
	return biome_names[0]

## Color del suelo (rgb) + oscuridad del dosel (a).
func ground_color(x: float, z: float, h: float, slope: float) -> Color:
	var b := biome(x, z, h)
	var bc: Dictionary = biome_cfg.get(b, {})
	var pal: Array = bc.get("ground", ["#4f8a3a", "#6aa548", "#8ab858"])
	var t := n_color.get_noise_2d(x, z) * 0.5 + 0.5
	var c0 := Color(pal[0])
	var c1 := Color(pal[1])
	var c2 := Color(pal[2])
	var col := c0.lerp(c1, clampf(t * 2.0, 0.0, 1.0)) if t < 0.5 else c1.lerp(c2, clampf((t - 0.5) * 2.0, 0.0, 1.0))
	# Orillas
	var shore: Color = Color(cfg.get("shore_color", "#6a6a48"))
	var sh := 1.0 - smoothstep(water, water + 1.2, h)
	col = col.lerp(shore, sh * 0.8)
	# Pendientes: roca
	var rock: Color = Color(cfg.get("rock_color", "#6b6f66"))
	col = col.lerp(rock, smoothstep(0.55, 0.85, slope))
	col.a = bc.get("dark", 0.0)
	return col

## Aspecto del suelo en un punto: color (a = oscuridad del dosel), pesos de las cuatro
## capas de textura y densidad de hierba. El borde de los biomas se ondula para que las
## transiciones parezcan naturales. La roca de las pendientes y la orilla las pone el shader.
func ground_at(x: float, z: float, h: float) -> Dictionary:
	var wx := n_detail.get_noise_2d(x * 2.3, z * 2.3) * 9.0
	var wz := n_detail.get_noise_2d(z * 2.3 + 500.0, x * 2.3) * 9.0
	var bc: Dictionary = biome_cfg.get(biome(x + wx, z + wz, h), {})
	var pal: Array = bc.get("ground", ["#4f8a3a", "#6aa548", "#8ab858"])
	var t := n_color.get_noise_2d(x, z) * 0.5 + 0.5
	var col := Color(pal[0]).lerp(Color(pal[1]), t * 2.0) if t < 0.5 else Color(pal[1]).lerp(Color(pal[2]), t * 2.0 - 1.0)
	col.a = bc.get("dark", 0.0)
	var w: Array = bc.get("layers", [1, 0, 0, 0])
	return {"color": col, "weights": Color(w[0], w[1], w[2], w[3]), "grass": GrassField.density_of(bc)}

## Tierra a la que se llega andando desde el aterrizaje sin cruzar líquido, en casillas de WALK
## metros: Vector2i -> true. Vacío si el líquido es hielo, que se pisa.
func walkable() -> Dictionary:
	if liquid == "ice" or not _land.is_empty():
		return _land
	var out := {}
	var n := int(size / WALK)
	var start := Vector2i(((landing + Vector2(half, half)) / WALK).floor())
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		out[c] = true
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var q := c + d
			if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n or seen.has(q):
				continue
			seen[q] = true
			var p := walk_pos(q)
			if height(p.x, p.y) >= water - 0.2:
				queue.append(q)
	_land = out
	return out

func walk_pos(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * WALK - Vector2(half, half)

## ¿Se llega andando a este punto?
func on_foot(p: Vector2) -> bool:
	return liquid == "ice" or walkable().has(Vector2i(((p + Vector2(half, half)) / WALK).floor()))

## Busca una posición que cumpla una regla (para piezas de la nave y especiales).
func find_spot(rng: RandomNumberGenerator, min_d: float, max_d: float, want_biome: String = "", near_water: bool = false, tries: int = 400) -> Vector2:
	var best := Vector2.ZERO
	var best_score := -INF
	for i in tries:
		var a := rng.randf() * TAU
		var d := rng.randf_range(min_d, max_d)
		var p := landing + Vector2(cos(a), sin(a)) * d
		if absf(p.x) > half - 80.0 or absf(p.y) > half - 80.0:
			continue
		var h := height(p.x, p.y)
		if h < water + 0.4:
			continue
		var score := rng.randf() * 0.5
		if want_biome != "" and biome(p.x, p.y, h) == want_biome:
			score += 2.0
		if near_water:
			var wet := false
			for k in 8:
				var q := p + Vector2(cos(k * TAU / 8.0), sin(k * TAU / 8.0)) * 14.0
				if height(q.x, q.y) < water:
					wet = true
					break
			if wet:
				score += 2.0
		if score > best_score:
			best_score = score
			best = p
			if score > 2.4:
				break
	return best
