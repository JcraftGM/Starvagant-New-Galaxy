class_name Chunk
extends Node3D
## Un trozo de 64×64 m del planeta: terreno, líquido, decoración y cosas interactivas.
## Las cosas (árboles, rocas…) se dibujan con MultiMesh; al cosecharlas se ocultan
## escalando su instancia a cero y reaparecen cuando toca.

const HALF := ChunkBuilder.SIZE * 0.5

var cx: int
var cz: int
var things: Array = []          # dicts: m, k, p, r, s, (fid), mm (MultiMesh), mi (índice), alive
var colliders: Array = []       # Vector3(x, z, r) en coordenadas de mundo
var hgrid: PackedFloat32Array
var spawns: Array = []
var _decor_mm: Array[MultiMeshInstance3D] = []
var _ctrl_img: Image            # rgb = color del suelo, a = densidad de hierba
var _ctrl_tex: ImageTexture
var _markers := {}              # índice de la pieza -> PartMarker
var _respawn_timer := 0.0
var world: Node

func setup(data: Dictionary, p_world: Node, terrain_mat: Material, liquid_mat: Material, decor_range: float) -> void:
	world = p_world
	cx = data.cx
	cz = data.cz
	name = "Chunk_%d_%d" % [cx, cz]
	position = Vector3(cx * ChunkBuilder.SIZE, 0, cz * ChunkBuilder.SIZE)
	hgrid = data.hgrid
	spawns = data.spawns

	# Terreno
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data.arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	am.surface_set_material(0, terrain_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)

	# Líquido
	if data.liquid:
		var pm := PlaneMesh.new()
		pm.size = Vector2(ChunkBuilder.SIZE, ChunkBuilder.SIZE)
		pm.subdivide_width = 16
		pm.subdivide_depth = 16
		var wmi := MeshInstance3D.new()
		wmi.mesh = pm
		wmi.material_override = liquid_mat
		wmi.position = Vector3(ChunkBuilder.SIZE * 0.5, world.gen.water, ChunkBuilder.SIZE * 0.5)
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wmi)

	# Hierba
	var style := GrassField.style_of(world.gen.cfg)
	if style != "" and world.quality > 0.0:
		_ctrl_img = data.ctrl
		_ctrl_tex = ImageTexture.create_from_image(_ctrl_img)
		var height_tex := ImageTexture.create_from_image(data.height_img)
		var gmat := GrassField.material(style, height_tex, _ctrl_tex, Vector2(position.x, position.z), world.gen.water)
		var bb := am.get_aabb()
		for block in GrassField.blocks(style, world.quality * float(GfxQuality.get_value("grass")), gmat, bb.position.y, bb.end.y, hash([cx, cz])):
			add_child(block)

	# Decoración
	for model in data.decor:
		_add_decor(model, data.decor[model], decor_range)

	# Cosas interactivas / sólidas
	things = data.things
	var harvested: Dictionary = Game.planet_state().harvested
	var now := Game.abs_hours()
	var by_model := {}
	for i in things.size():
		var t: Dictionary = things[i]
		t["id"] = "%d,%d,%d" % [cx, cz, i]
		if t.has("fid"):
			t["id"] = t.fid
		var alive := true
		if harvested.has(t.id):
			var at: float = harvested[t.id]
			if at < 0.0 or at > now:
				alive = false
		if t.has("gone"):
			alive = false
		t["alive"] = alive
		if t.k == "part":
			var marker := preload("res://scripts/entities/part_marker.gd").new()
			marker.position = t.p - position
			marker.fid = t.id
			marker.setup(t.r, _ground_basis(t), t.ground, alive)
			add_child(marker)
			_markers[i] = marker
			for c in world.colony.blocked_circles():
				_cover_craters(Vector3(c.x, 0, c.y), c.z)
		# Un MultiMesh por modelo y cuadrante de 32 m: la cámara descarta lo que no ve
		var quad := int(t.p.x - position.x >= HALF) + 2 * int(t.p.z - position.z >= HALF)
		var bkey := "%s#%d" % [t.m, quad]
		if not by_model.has(bkey):
			by_model[bkey] = []
		t["mi"] = by_model[bkey].size()
		by_model[bkey].append(i)
	for bkey in by_model:
		var idxs: Array = by_model[bkey]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Models.mesh(things[idxs[0]].m)
		mm.instance_count = idxs.size()
		for j in idxs.size():
			var t: Dictionary = things[idxs[j]]
			t["mm"] = mm
			mm.set_instance_transform(j, _xf(t) if t.alive else _hidden())
			var tint := 0.9 + fmod(absf(t.p.x * 0.37 + t.p.z * 0.11), 0.2)
			mm.set_instance_color(j, Color(tint, tint, tint))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var big: bool = Kinds.get_kind(things[idxs[0]].k).has("solid") or things[idxs[0]].k in ["tree", "glowtree", "part", "probe", "altar", "ashtree", "frost", "stormtree"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if things[idxs[0]].k != "pebble" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not big:
			mmi.visibility_range_end = decor_range * 1.2
		add_child(mmi)
	_rebuild_colliders()

func _add_decor(model: String, buf: PackedFloat32Array, decor_range: float) -> void:
	var parts: Array = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for k in buf.size() / 16:
		var o := k * 16
		parts[int(buf[o + 3] >= HALF) + 2 * int(buf[o + 11] >= HALF)].append_array(buf.slice(o, o + 16))
	for part in parts:
		if part.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Models.mesh(model)
		mm.instance_count = part.size() / 16
		mm.buffer = part
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = decor_range
		add_child(mmi)
		_decor_mm.append(mmi)

## Giro de la cosa y, si trae la normal del suelo, inclinación con la ladera.
func _ground_basis(t: Dictionary) -> Basis:
	var b := Basis(Vector3.UP, t.r)
	return Basis(Quaternion(Vector3.UP, t.n)) * b if t.has("n") else b

func _xf(t: Dictionary) -> Transform3D:
	var b := _ground_basis(t).scaled(Vector3.ONE * t.s)
	return Transform3D(b, t.p - position)

func _hidden() -> Transform3D:
	return Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -500, 0))

func _rebuild_colliders() -> void:
	colliders.clear()
	for t in things:
		if not t.alive:
			continue
		var r: float = Kinds.collide_radius(t.k) * t.s
		if Kinds.get_kind(t.k).get("pillars", false):
			var off := Basis(Vector3.UP, t.r) * Vector3(2.2 * t.s, 0, 0)
			colliders.append(Vector3(t.p.x + off.x, t.p.z + off.z, 0.6 * t.s))
			colliders.append(Vector3(t.p.x - off.x, t.p.z - off.z, 0.6 * t.s))
		elif r > 0.0:
			colliders.append(Vector3(t.p.x, t.p.z, r))

func set_alive(i: int, alive: bool) -> void:
	var t: Dictionary = things[i]
	t.alive = alive
	var mm: MultiMesh = t.mm
	mm.set_instance_transform(t.mi, _xf(t) if alive else _hidden())
	if not alive and _markers.has(i):
		_markers[i].collect()
	_rebuild_colliders()

## Quita una cosa de la vista sin darla por recogida, o la devuelve (una pieza que va y viene).
func veil(i: int, on: bool) -> void:
	var t: Dictionary = things[i]
	t.alive = not on
	t.mm.set_instance_transform(t.mi, _hidden() if on else _xf(t))
	_rebuild_colliders()

## Despeja vegetación decorativa en un círculo (al construir).
func clear_decor(center: Vector3, radius: float) -> void:
	var local := center - position
	if _ctrl_img:
		var touched := false
		var r := int(ceil(radius)) + 1
		for j in range(maxi(0, int(local.z) - r), mini(_ctrl_img.get_height(), int(local.z) + r + 1)):
			for i in range(maxi(0, int(local.x) - r), mini(_ctrl_img.get_width(), int(local.x) + r + 1)):
				if Vector2(i - local.x, j - local.z).length() < radius + 0.7:
					var c := _ctrl_img.get_pixel(i, j)
					c.a = 0.0
					_ctrl_img.set_pixel(i, j, c)
					touched = true
		if touched:
			_ctrl_tex.update(_ctrl_img)
	for mmi in _decor_mm:
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var o := mm.get_instance_transform(i).origin
			if Vector2(o.x - local.x, o.z - local.z).length() < radius:
				mm.set_instance_transform(i, _hidden())
	_cover_craters(center, radius)

## Un cráter vacío desaparece si se construye encima.
func _cover_craters(center: Vector3, radius: float) -> void:
	for i in _markers:
		var p: Vector3 = things[i].p
		if not things[i].alive and Vector2(p.x - center.x, p.z - center.z).length() < radius + 5.0:
			_markers[i].visible = false

func _process(delta: float) -> void:
	_respawn_timer -= delta
	if _respawn_timer > 0.0:
		return
	_respawn_timer = 3.0 + randf()
	var harvested: Dictionary = Game.planet_state().harvested
	var now := Game.abs_hours()
	var changed := false
	for i in things.size():
		var t: Dictionary = things[i]
		if t.alive or t.has("gone") or not harvested.has(t.id):
			continue
		var at: float = harvested[t.id]
		if at >= 0.0 and at <= now:
			harvested.erase(t.id)
			t.alive = true
			var mm: MultiMesh = t.mm
			mm.set_instance_transform(t.mi, _xf(t))
			changed = true
	if changed:
		_rebuild_colliders()

## Altura interpolada (igual que la malla).
func height_local(lx: float, lz: float) -> float:
	var g := ChunkBuilder.RES + 3
	var fx := lx / ChunkBuilder.STEP + 1.0
	var fz := lz / ChunkBuilder.STEP + 1.0
	var i := clampi(int(fx), 0, g - 2)
	var j := clampi(int(fz), 0, g - 2)
	var tx := fx - i
	var tz := fz - j
	var h00 := hgrid[j * g + i]
	var h10 := hgrid[j * g + i + 1]
	var h01 := hgrid[(j + 1) * g + i]
	var h11 := hgrid[(j + 1) * g + i + 1]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)
