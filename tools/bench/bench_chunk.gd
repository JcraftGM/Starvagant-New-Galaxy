extends SceneTree
# Mide el tiempo de construcción de chunks (godot --headless -s tools/bench/bench_chunk.gd)
func _init() -> void:
	var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/planets/fronda.json"))
	var gen = load("res://scripts/world/planet_gen.gd").new(cfg, 1234)
	var CB = load("res://scripts/world/chunk_builder.gd")
	var t0 := Time.get_ticks_msec()
	var n := 4
	for i in n:
		var d = CB.build(gen, i, 1, [], [], 1.0)
	print("ms por chunk: ", (Time.get_ticks_msec() - t0) / float(n))
	var t1 := Time.get_ticks_msec()
	for i in 10000:
		gen.height(i * 0.7, i * 0.3)
	print("us por height: ", (Time.get_ticks_msec() - t1) * 1000.0 / 10000.0)
	var t2 := Time.get_ticks_msec()
	for i in 10000:
		gen.biome(i * 0.7, i * 0.3, 1.0)
	print("us por biome: ", (Time.get_ticks_msec() - t2) * 1000.0 / 10000.0)
	quit()
