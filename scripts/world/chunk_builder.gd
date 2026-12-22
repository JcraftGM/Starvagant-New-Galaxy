class_name ChunkBuilder
extends RefCounted
## Construye los datos de un chunk (terreno + vegetación + puntos de interés) en un hilo.
## No toca el árbol de escena: devuelve arrays que el hilo principal convierte en nodos.

const SIZE := 64.0
const RES := 64              # celdas por lado (1 m)
const STEP := SIZE / RES
const COARSE := 4.0          # paso de la rejilla de color y capas del suelo (m)

## Recetas de puntos de interés: listas de [modelo, tipo, cantidad_min, cantidad_max, radio_min, radio_max]
const POIS := {
	"scrap_site":     {"r": 7.0, "items": [["scrap_pile", "scrap", 3, 5, 1.0, 5.0], ["pebble", "pebble", 4, 8, 1.0, 6.0]]},
	"probe":          {"r": 6.0, "items": [["probe_pod", "probe", 1, 1, 0.0, 0.0], ["scrap_pile", "scrap", 1, 2, 3.0, 5.0]]},
	"ruin_pillars":   {"r": 8.0, "items": [["ruin_pillar_0", "ruin", 2, 3, 4.5, 7.0], ["ruin_pillar_1", "ruin", 2, 3, 4.5, 7.0], ["crystal_blue", "crystal", 1, 2, 0.0, 3.0]]},
	"ruin_arch":      {"r": 8.0, "items": [["ruin_arch", "arch", 1, 1, 0.0, 0.0], ["ruin_pillar_1", "ruin", 1, 2, 5.0, 7.0], ["flower_pink", "flower", 2, 4, 2.0, 6.0]]},
	"hollow":         {"r": 6.0, "items": [["hollow_stump", "hollow", 1, 1, 0.0, 0.0], ["mushroom_glow", "shroom", 4, 7, 2.0, 5.0]]},
	"crystal_garden": {"r": 7.0, "items": [["crystal_blue", "crystal", 5, 8, 1.0, 6.0], ["pebble", "pebble", 3, 6, 1.0, 6.0]]},
	"shroom_ring":    {"r": 6.0, "items": [["mushroom_glow", "shroom", 8, 12, 3.5, 4.5], ["mushroom_glow", "shroom", 1, 1, 0.0, 0.0]]},
	"flower_field":   {"r": 8.0, "items": [["flower_pink", "flower", 10, 16, 0.5, 7.0]]},
	"plumbo_herd":    {"r": 8.0, "items": [["bush_fiber_0", "bush", 3, 5, 2.0, 7.0]], "spawn": ["plumbo", 3, 5]},
	"ore_outcrop":    {"r": 7.0, "items": [["ore_iron", "ore_iron", 1, 2, 1.0, 5.0], ["ore_copper", "ore_copper", 1, 2, 1.0, 5.0], ["rock_1", "rock", 1, 2, 3.0, 6.0]]},
	"altar":          {"r": 10.0, "items": [["ruin_altar", "altar", 1, 1, 0.0, 0.0], ["ruin_pillar_0", "ruin", 4, 4, 7.5, 8.0]]},
	# Planetas 2-4
	"vent_field":     {"r": 8.0, "items": [["sulfur_vent", "vent", 2, 3, 1.0, 6.0], ["sulfur_crystal", "sulfur", 3, 5, 1.0, 7.0]]},
	"obsidian_spires":{"r": 8.0, "items": [["obsidian_spire_0", "obsidian", 2, 3, 1.0, 7.0], ["obsidian_spire_1", "obsidian", 1, 2, 1.0, 7.0]]},
	"ice_field":      {"r": 8.0, "items": [["ice_chunk", "ice", 4, 7, 1.0, 7.0], ["ice_spire_0", "ice", 1, 2, 3.0, 7.0]]},
	"pearl_bed":      {"r": 7.0, "items": [["pearl_clam", "pearl", 3, 6, 0.5, 6.0], ["coral_crystal", "coral", 1, 3, 2.0, 6.0]]},
	"exotic_vein":    {"r": 7.0, "items": [["exotic_crystal", "exotic", 3, 5, 0.5, 6.0]]},
	"giant_ruin":     {"r": 12.0, "items": [["ruin_arch", "arch", 1, 1, 0.0, 0.0], ["ruin_pillar_0", "ruin", 3, 5, 6.0, 11.0], ["ruin_pillar_1", "ruin", 2, 4, 6.0, 11.0], ["exotic_crystal", "exotic", 1, 2, 2.0, 6.0]]},
}

## Construye un chunk. `features` son cosas globales (piezas, núcleos, ecos) dentro del chunk.
## `blocked` son círculos (Vector3(x, z, r)) donde no se coloca vegetación (edificios).
## `clearings` son los claros (piezas de la nave y sitios de las mecánicas), también los de
## chunks vecinos: Vector4(x, z, radio sin cosas, radio de suelo desnudo).
static func build(gen: PlanetGen, cx: int, cz: int, features: Array, blocked: Array, quality: float, clearings: Array = []) -> Dictionary:
	var ox := cx * SIZE
	var oz := cz * SIZE
	var n := RES + 1
	var cfg := gen.cfg
	var model_map: Dictionary = cfg.get("model_map", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([gen.seed_value, cx, cz])

	# --- alturas con borde para normales
	var g := n + 2
	var hgrid := PackedFloat32Array()
	hgrid.resize(g * g)
	for j in g:
		for i in g:
			hgrid[j * g + i] = gen.height(ox + (i - 1) * STEP, oz + (j - 1) * STEP)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var biome_idx := PackedByteArray()
	verts.resize(n * n)
	normals.resize(n * n)
	colors.resize(n * n)
	biome_idx.resize(n * n)
	var has_liquid := false
	var bnames: Array = gen.biome_names
	for j in n:
		for i in n:
			var h := hgrid[(j + 1) * g + (i + 1)]
			var hl := hgrid[(j + 1) * g + i]
			var hr := hgrid[(j + 1) * g + (i + 2)]
			var hd := hgrid[j * g + (i + 1)]
			var hu := hgrid[(j + 2) * g + (i + 1)]
			var nrm := Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			var x := ox + i * STEP
			var z := oz + j * STEP
			var k := j * n + i
			verts[k] = Vector3(i * STEP, h, j * STEP)
			normals[k] = nrm
			var b := gen.biome(x, z, h)
			biome_idx[k] = maxi(0, bnames.find(b))
			if h < gen.water:
				has_liquid = true
	var weights := PackedByteArray()
	var ctrl := PackedByteArray()
	_paint_ground(gen, ox, oz, hgrid, g, blocked + clearings.map(func(cl): return Vector3(cl.x, cl.y, cl.w)), features, colors, weights, ctrl)
	var indices := PackedInt32Array()
	indices.resize(RES * RES * 6)
	var t := 0
	for j in RES:
		for i in RES:
			var a := j * n + i
			var b2 := a + 1
			var c := a + n
			var d := c + 1
			indices[t] = a; indices[t + 1] = b2; indices[t + 2] = c
			indices[t + 3] = b2; indices[t + 4] = d; indices[t + 5] = c
			t += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = weights
	arrays[Mesh.ARRAY_INDEX] = indices

	var ctx := {
		"gen": gen, "ox": ox, "oz": oz, "hgrid": hgrid, "g": g, "rng": rng,
		"things": [], "occ": blocked.duplicate(), "spawns": [], "model_map": model_map,
	}

	# --- especiales globales (piezas, núcleos, ecos)
	for f in features:
		var p: Vector2 = f.pos
		var y := _h(ctx, p.x, p.y)
		var thing := {"m": f.model, "k": f.kind, "p": Vector3(p.x, y, p.y), "r": rng.randf() * TAU, "s": 1.0, "fid": f.id}
		if f.kind == "part":
			_settle(gen, thing)
			thing.r = f.get("yaw", 0.0) + (thing.r / TAU - 0.5) * 0.5
		ctx.things.append(thing)
		ctx.occ.append(Vector3(p.x, p.y, f.get("clear", 5.0)))

	# --- puntos de interés
	var pois: Array = cfg.get("pois", [])
	if pois.size() > 0:
		var n_poi := 1 + (1 if rng.randf() < 0.55 else 0)
		for q in n_poi:
			var name := _weighted(rng, pois)
			var def: Dictionary = POIS.get(name, {})
			if def.is_empty():
				continue
			var r: float = def.r
			var px := ox + rng.randf_range(r, SIZE - r)
			var pz := oz + rng.randf_range(r, SIZE - r)
			if Vector2(px, pz).distance_to(gen.landing) < 30.0:
				continue
			if _blocked(ctx.occ, px, pz, r):
				continue
			var py := _h(ctx, px, pz)
			if py < gen.water + 0.3:
				continue
			for it in def.items:
				var cnt := rng.randi_range(it[2], it[3])
				for c2 in cnt:
					var a := rng.randf() * TAU
					var d := rng.randf_range(it[4], it[5])
					if it[4] == it[5] and it[4] == 0.0:
						d = 0.0
					var tx: float = px + cos(a) * d
					var tz: float = pz + sin(a) * d
					var ty := _h(ctx, tx, tz)
					if ty < gen.water:
						continue
					var kd := Kinds.get_kind(it[1])
					var sr: Array = kd.get("scale", [0.9, 1.1])
					ctx.things.append({"m": model_map.get(it[0], it[0]), "k": it[1], "p": Vector3(tx, ty, tz), "r": rng.randf() * TAU, "s": rng.randf_range(sr[0], sr[1])})
			if def.has("spawn"):
				var sp: Array = def.spawn
				for c3 in rng.randi_range(sp[1], sp[2]):
					ctx.spawns.append({"type": sp[0], "pos": Vector3(px + rng.randf_range(-5, 5), py, pz + rng.randf_range(-5, 5))})
			ctx.occ.append(Vector3(px, pz, r))

	# --- vegetación y recursos dispersos (rejilla con jitter)
	var bcfg: Dictionary = gen.biome_cfg
	var cell := 4.0
	var cells := int(SIZE / cell)
	for j in cells:
		for i in cells:
			var cxp := ox + (i + 0.5) * cell
			var czp := oz + (j + 0.5) * cell
			var bi := biome_idx[clampi(int((czp - oz) / STEP), 0, RES) * n + clampi(int((cxp - ox) / STEP), 0, RES)]
			var bname: String = bnames[bi]
			var bc: Dictionary = bcfg.get(bname, {})
			var spacing: float = bc.get("spacing", 4.0)
			# Con espaciado mayor que la celda, se salta proporcionalmente
			var chance: float = bc.get("fill", 0.8) * (cell * cell) / (spacing * spacing)
			if rng.randf() > chance:
				continue
			var px := cxp + rng.randf_range(-cell * 0.45, cell * 0.45)
			var pz := czp + rng.randf_range(-cell * 0.45, cell * 0.45)
			var py := _h(ctx, px, pz)
			if py < gen.water + 0.15:
				continue
			if _blocked(ctx.occ, px, pz, 1.0):
				continue
			if Vector2(px, pz).distance_to(gen.landing) < 14.0:
				continue
			var things: Array = bc.get("things", [])
			if things.is_empty():
				continue
			var pick := _weighted_entry(rng, things)
			var kind: String = pick[2]
			var kd2 := Kinds.get_kind(kind)
			var sr2: Array = kd2.get("scale", [0.85, 1.15])
			var model: String = model_map.get(pick[0], pick[0])
			ctx.things.append({"m": model, "k": kind, "p": Vector3(px, py - 0.05, pz), "r": rng.randf() * TAU, "s": rng.randf_range(sr2[0], sr2[1])})
			if kind == "giant":
				ctx.occ.append(Vector3(px, pz, 3.0))

	# --- claros (piezas de la nave, sitios): lo que los taparía se marca como «gone».
	# No se quita de la lista porque las partidas guardadas identifican cada cosa por su índice.
	for t2 in ctx.things:
		if t2.has("fid"):
			continue
		var extra := 4.0 if t2.k == "giant" else 0.0
		for cl in clearings:
			if Vector2(t2.p.x - cl.x, t2.p.z - cl.y).length() < cl.z + extra:
				t2["gone"] = true
				break
	ctx.occ.append_array(clearings.map(func(cl): return Vector3(cl.x, cl.y, cl.w + 0.5)))

	# --- decoración (no interactiva) con MultiMesh
	var decor := {}      # modelo -> PackedFloat32Array (12 floats transform + 4 color)
	var max_w := 1.0
	for bn in bcfg:
		var s := 0.0
		for d2 in bcfg[bn].get("decor", []):
			s += d2[1]
		max_w = maxf(max_w, s)
	var samples := int(SIZE * SIZE / 260.0 * max_w * quality)
	for q2 in samples:
		var px := ox + rng.randf() * SIZE
		var pz := oz + rng.randf() * SIZE
		var bi2 := biome_idx[clampi(int(round((pz - oz) / STEP)), 0, RES) * n + clampi(int(round((px - ox) / STEP)), 0, RES)]
		var bc2: Dictionary = bcfg.get(bnames[bi2], {})
		var dlist: Array = bc2.get("decor", [])
		var total := 0.0
		for d3 in dlist:
			total += d3[1]
		if rng.randf() * max_w > total:
			continue
		var py := _h(ctx, px, pz)
		if py < gen.water + 0.05:
			continue
		if _blocked(ctx.occ, px, pz, 0.0):
			continue
		var e := _weighted_entry(rng, dlist)
		if GrassField.is_grass(e[0]):
			continue      # la hierba la dibuja GrassField
		var mname: String = model_map.get(e[0], e[0])
		var sc := rng.randf_range(e[2], e[3])
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		if not decor.has(mname):
			decor[mname] = PackedFloat32Array()
		var tint := rng.randf_range(0.85, 1.12)
		var arr: PackedFloat32Array = decor[mname]
		arr.append_array([basis.x.x, basis.y.x, basis.z.x, px - ox, basis.x.y, basis.y.y, basis.z.y, py - 0.05, basis.x.z, basis.y.z, basis.z.z, pz - oz, tint, tint, tint, 1.0])
		decor[mname] = arr

	return {
		"cx": cx, "cz": cz, "arrays": arrays, "liquid": has_liquid, "things": ctx.things,
		"decor": decor, "spawns": ctx.spawns, "hgrid": hgrid,
		"ctrl": Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, ctrl),
		"height_img": Image.create_from_data(g, g, false, Image.FORMAT_RF, hgrid.to_byte_array()),
	}

## Color, capas de textura y densidad de hierba del suelo. Se calculan en una rejilla de
## 4 m con los bordes de bioma ondulados y se interpolan: transiciones suaves y más barato
## que evaluar el bioma en cada vértice.
static func _paint_ground(gen: PlanetGen, ox: float, oz: float, hgrid: PackedFloat32Array, g: int, blocked: Array, features: Array,
		colors: PackedColorArray, weights: PackedByteArray, ctrl: PackedByteArray) -> void:
	var n := RES + 1
	var cn := int(SIZE / COARSE) + 1
	var ratio := int(COARSE / STEP)
	var ccol: Array[Color] = []
	var cwei: Array[Color] = []
	var cden := PackedFloat32Array()
	for j in cn:
		for i in cn:
			var x := ox + i * COARSE
			var z := oz + j * COARSE
			var h := hgrid[(j * ratio + 1) * g + (i * ratio + 1)]
			var s := gen.ground_at(x, z, h)
			ccol.append(s.color)
			cwei.append(s.weights)
			cden.append(s.grass)
	weights.resize(n * n * 4)
	ctrl.resize(n * n * 4)
	var clear: Array = []
	for b in blocked:
		if b.x > ox - b.z - 2.0 and b.x < ox + SIZE + b.z + 2.0 and b.y > oz - b.z - 2.0 and b.y < oz + SIZE + b.z + 2.0:
			clear.append(b)
	for f in features:
		clear.append(Vector3(f.pos.x, f.pos.y, float(f.get("clear", 5.0)) * 0.55))
	for j in n:
		var cj := mini(j / ratio, cn - 2)
		var fz := float(j - cj * ratio) / ratio
		for i in n:
			var ci := mini(i / ratio, cn - 2)
			var fx := float(i - ci * ratio) / ratio
			var q := cj * cn + ci
			var col := ccol[q].lerp(ccol[q + 1], fx).lerp(ccol[q + cn].lerp(ccol[q + cn + 1], fx), fz)
			var w := cwei[q].lerp(cwei[q + 1], fx).lerp(cwei[q + cn].lerp(cwei[q + cn + 1], fx), fz)
			var d := lerpf(lerpf(cden[q], cden[q + 1], fx), lerpf(cden[q + cn], cden[q + cn + 1], fx), fz)
			for c in clear:
				var dx: float = ox + i * STEP - c.x
				var dz: float = oz + j * STEP - c.y
				var rr: float = c.z
				d *= smoothstep(rr * rr * 0.8, (rr + 1.2) * (rr + 1.2), dx * dx + dz * dz)
			var k := j * n + i
			colors[k] = col
			var o := k * 4
			weights[o] = int(w.r * 255.0)
			weights[o + 1] = int(w.g * 255.0)
			weights[o + 2] = int(w.b * 255.0)
			weights[o + 3] = int(w.a * 255.0)
			ctrl[o] = col.r8
			ctrl[o + 1] = col.g8
			ctrl[o + 2] = col.b8
			ctrl[o + 3] = int(clampf(d, 0.0, 1.0) * 255.0)

const CRATER_N := 19         # muestras de altura por lado (cada metro) para amoldar el cráter

## Apoya una pieza grande en la ladera: altura media bajo su base, normal del suelo ("n")
## y alturas de alrededor ("ground"), con las que el cráter se amolda al terreno.
static func _settle(gen: PlanetGen, thing: Dictionary) -> void:
	const R := 3.5
	var p: Vector3 = thing.p
	var hl := gen.height(p.x - R, p.z)
	var hr := gen.height(p.x + R, p.z)
	var hd := gen.height(p.x, p.z - R)
	var hu := gen.height(p.x, p.z + R)
	thing.p.y = lerpf(p.y, (hl + hr + hd + hu) * 0.25, 0.5)
	var n := Vector3(hl - hr, 2.0 * R, hd - hu).normalized()
	# Como mucho 20°, para que siempre se lea la silueta
	var tilt := n.angle_to(Vector3.UP)
	thing["n"] = Vector3.UP.slerp(n, minf(1.0, deg_to_rad(20.0) / tilt)) if tilt > 0.01 else Vector3.UP
	var ground := PackedFloat32Array()
	ground.resize(CRATER_N * CRATER_N)
	for j in CRATER_N:
		for i in CRATER_N:
			ground[j * CRATER_N + i] = gen.height(p.x + i - CRATER_N / 2, p.z + j - CRATER_N / 2) - thing.p.y
	thing["ground"] = ground

## Altura interpolada a partir de la rejilla del chunk (coincide con la malla).
static func _h(ctx: Dictionary, x: float, z: float) -> float:
	var lx: float = (x - ctx.ox) / STEP + 1.0
	var lz: float = (z - ctx.oz) / STEP + 1.0
	var g: int = ctx.g
	if lx < 0.0 or lz < 0.0 or lx >= g - 1 or lz >= g - 1:
		return ctx.gen.height(x, z)
	var i := int(lx)
	var j := int(lz)
	var fx := lx - i
	var fz := lz - j
	var hg: PackedFloat32Array = ctx.hgrid
	var h00 := hg[j * g + i]
	var h10 := hg[j * g + i + 1]
	var h01 := hg[(j + 1) * g + i]
	var h11 := hg[(j + 1) * g + i + 1]
	# Igual que la triangulación del chunk (a, b, c) / (b, d, c)
	if fx + fz <= 1.0:
		return h00 + (h10 - h00) * fx + (h01 - h00) * fz
	return h11 + (h01 - h11) * (1.0 - fx) + (h10 - h11) * (1.0 - fz)

static func _blocked(occ: Array, x: float, z: float, r: float) -> bool:
	for o in occ:
		var dx: float = x - o.x
		var dz: float = z - o.y
		var rr: float = o.z + r
		if dx * dx + dz * dz < rr * rr:
			return true
	return false

static func _weighted(rng: RandomNumberGenerator, list: Array) -> String:
	return _weighted_entry(rng, list)[0]

static func _weighted_entry(rng: RandomNumberGenerator, list: Array) -> Array:
	var total := 0.0
	for e in list:
		total += e[1]
	var r := rng.randf() * total
	for e in list:
		r -= e[1]
		if r <= 0.0:
			return e
	return list[list.size() - 1]
