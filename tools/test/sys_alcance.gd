extends "res://tools/test/sys_test.gd"
## ¿Se puede llegar a pie a todo lo que pide la historia? Recorre el planeta desde el aterrizaje,
## sin cruzar líquido, y comprueba piezas, núcleos, ecos, fragmentos y sitios de las mecánicas.
##   godot --headless --path . -- --sistema=alcance [--seed=77] [--planet=ceniza]

const CELL := 2.0

func run() -> void:
	var gen: PlanetGen = w.gen
	var n := int(gen.size / CELL)
	var seen := PackedByteArray()
	seen.resize(n * n)
	var start := _cell(gen, gen.landing)
	var queue: Array[Vector2i] = [start]
	seen[start.y * n + start.x] = 1
	var solid := gen.liquid == "ice"      # por el hielo se anda
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = c + d
			if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n or seen[q.y * n + q.x] != 0:
				continue
			var x := (q.x + 0.5) * CELL - gen.half
			var z := (q.y + 0.5) * CELL - gen.half
			seen[q.y * n + q.x] = 1 if solid or gen.height(x, z) >= gen.water - 0.35 else 2
			if seen[q.y * n + q.x] == 1:
				queue.append(q)
	print("[alcance] %s, semilla %d: se llega a pie al %d %% del planeta" % [Game.planet_id, Game.seed_value, 100 * queue.size() / (n * n)])
	for f in w.features:
		_check(gen, seen, n, f.pos, "%s %s" % [f.kind, f.id], 5.0)
	for s in w.sites:
		if s.sys == "crew":      # islotes y raíces: se abren con ayuda de un robot
			continue
		_check(gen, seen, n, s.pos, "sitio %s %s" % [s.sys, s.id], maxf(4.0, float(s.get("r", 4.0)) * 0.5))

func _cell(gen: PlanetGen, p: Vector2) -> Vector2i:
	return Vector2i(int((p.x + gen.half) / CELL), int((p.y + gen.half) / CELL))

func _check(gen: PlanetGen, seen: PackedByteArray, n: int, p: Vector2, what: String, near_m: float) -> void:
	var c := _cell(gen, p)
	var r := int(ceil(near_m / CELL))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var q := c + Vector2i(dx, dy)
			if q.x >= 0 and q.y >= 0 and q.x < n and q.y < n and seen[q.y * n + q.x] == 1:
				ok(true, what)
				return
	ok(false, "no se llega a %s en %s" % [what, p.round()])
