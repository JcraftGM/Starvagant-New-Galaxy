extends Node3D
## Cinemáticas en el motor: llegada a URIANAS (intro), viajes entre planetas y final.
## Se pueden saltar con Esc, Enter o clic.

signal finished

var kind := "intro"
var dest := ""
var space: Node3D
var _skip := false
var _done := false
var _debris: Array = []
var _song: SongEnding          # el final con la canción de las ocho voces, si se ha tocado

func _ready() -> void:
	space = preload("res://scripts/cinematics/space_scene.gd").new()
	add_child(space)
	match kind:
		"intro": _intro()
		"travel": _travel()
		"ending": _ending()

func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey and event.pressed and event.physical_keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]) or (event is InputEventMouseButton and event.pressed):
		_skip = true

func _wait(t: float) -> bool:
	var e := 0.0
	while e < t:
		if _skip:
			return false
		await get_tree().process_frame
		e += get_process_delta_time()
	return true

func _say(key: String, args: Array = []) -> void:
	var txt := tr(key)
	if args.size() > 0:
		txt = txt % args
	space.say(txt)

func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()

func _process(delta: float) -> void:
	for d in _debris:
		d[0].position += d[1] * delta
		d[0].rotate(d[2], delta * 2.0)

# ------------------------------------------------------------------ intro
func _intro() -> void:
	Sfx.music("intro")
	var cam: Camera3D = space.camera
	var ship: Node3D = space.ship
	var fronda: MeshInstance3D = space.planets["fronda"]
	ship.position = Vector3(0, 0, -40)
	ship.rotation_degrees = Vector3(0, 90, 0)
	ship.visible = false
	cam.position = Vector3(8, 3, -20)
	cam.look_at(Vector3(0, 0, -40))
	space.flash.color = Color(0, 0, 0, 1)
	_say("cin_intro_1")
	if not await _wait(4.5):
		_finish()
		return
	_say("cin_intro_2")
	if not await _wait(4.5):
		_finish()
		return
	space.flash.color = Color(1, 1, 1, 1)
	space.do_flash(1.2)
	ship.visible = true
	_say("cin_intro_3", [Data.game.protagonist_name])
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ship, "position", Vector3(0, 0, -70), 9.0)
	tw.tween_property(cam, "position", Vector3(-14, 5, -30), 9.0)
	for i in 90:
		cam.look_at(ship.position)
		if not await _wait(0.05):
			_finish()
			return
	_say("cin_intro_4")
	# Mira hacia las dos estrellas
	var tw2 := create_tween()
	tw2.tween_method(func(t):
		cam.look_at(ship.position.lerp(Vector3(0, 10, -560), t)), 0.0, 1.0, 3.0)
	if not await _wait(5.0):
		_finish()
		return
	_say("cin_intro_5")
	if not await _wait(5.0):
		_finish()
		return
	_say("cin_intro_6")
	Sfx.play("deny", 0.0)
	if not await _wait(1.0):
		_finish()
		return
	Sfx.play("zap", 0.0)
	# Aproximación al planeta
	_say("cin_intro_7", [Data.game.ai_name])
	cam.position = ship.position + Vector3(10, 4, 18)
	var tw3 := create_tween().set_parallel(true)
	tw3.tween_property(ship, "position", fronda.position + Vector3(0, 6, 22), 8.0).set_ease(Tween.EASE_IN)
	tw3.tween_property(cam, "position", fronda.position + Vector3(14, 12, 50), 8.0)
	for i in 160:
		cam.look_at(ship.position)
		ship.rotate_z(sin(i * 0.4) * 0.01)
		if not await _wait(0.05):
			_finish()
			return
	# La nave se parte en la atmósfera
	_say("cin_intro_8")
	Sfx.play("ship_launch", 0.0)
	var parts := ["part_ai_core", "part_hull_panel", "part_reactor", "part_antenna", "part_landing_gear", "part_heat_shield", "part_wing", "part_jump_engine"]
	for p in parts:
		var m := MeshInstance3D.new()
		m.mesh = Models.mesh(p)
		m.scale = Vector3.ONE * 0.16
		space.add_child(m)
		m.position = ship.position
		var v := (fronda.position - ship.position).normalized() * 3.0 + Vector3(randf_range(-2, 2), randf_range(-1.5, 1.5), randf_range(-2, 2))
		_debris.append([m, v, Vector3(randf(), randf(), randf()).normalized()])
		var fire := OmniLight3D.new()
		fire.light_color = Color("ff9a3a")
		fire.light_energy = 3.0
		fire.omni_range = 4.0
		m.add_child(fire)
	ship.visible = false
	space.do_flash(0.6)
	if not await _wait(4.0):
		_finish()
		return
	_say("cin_intro_9")
	var tw4 := create_tween()
	tw4.tween_property(space.flash, "color", Color(1, 1, 1, 1), 2.5)
	if not await _wait(3.0):
		_finish()
		return
	_finish()

# ------------------------------------------------------------------ viaje
func _travel() -> void:
	Sfx.music("intro")
	var cam: Camera3D = space.camera
	var ship: Node3D = space.ship
	var from: MeshInstance3D = space.planets.get(Game.planet_id, space.planets["fronda"])
	var to: MeshInstance3D = space.planets.get(dest, space.planets["ceniza"])
	ship.position = from.position + Vector3(0, 2, 20)
	cam.position = ship.position + Vector3(-12, 5, 16)
	_say("cin_travel_1", [tr("planet_" + Game.planet_id)])
	Sfx.play("ship_launch", -2.0)
	var dir := (to.position - from.position).normalized()
	ship.look_at(ship.position + dir, Vector3.UP)
	ship.rotate_object_local(Vector3.UP, -PI / 2)
	var tw := create_tween()
	tw.tween_property(ship, "position", ship.position + dir * 30.0, 4.0).set_ease(Tween.EASE_IN)
	for i in 80:
		cam.look_at(ship.position)
		if not await _wait(0.05):
			_finish()
			return
	space.do_flash(1.0)
	ship.position = to.position + Vector3(-20, 4, 30)
	cam.position = to.position + Vector3(-4, 10, 64)
	_say("cin_travel_2", [tr("planet_" + dest)])
	var tw2 := create_tween()
	tw2.tween_property(ship, "position", to.position + Vector3(0, 0, to.mesh.radius + 2.0), 5.0).set_ease(Tween.EASE_IN)
	for i in 100:
		cam.look_at(ship.position)
		if not await _wait(0.05):
			_finish()
			return
	var tw3 := create_tween()
	tw3.tween_property(space.flash, "color", Color(1, 1, 1, 1), 1.0)
	if not await _wait(1.0):
		_finish()
		return
	_finish()

# ------------------------------------------------------------------ final
const VOCAL := "res://assets/audio/music/credits_vocal.ogg"     # «Coordenadas», cuando exista

func _ending() -> void:
	_song = SongEnding.make(self)
	if _song == null:
		Sfx.music("finale")
	var cam: Camera3D = space.camera
	var umbra: MeshInstance3D = space.planets["umbra"]
	space.ship.visible = false
	var node := MeshInstance3D.new()
	node.mesh = Models.building_afloat("bld_node")
	node.position = umbra.position + Vector3(30, 0, 30)
	node.scale = Vector3.ONE * 0.8
	space.add_child(node)
	var glow := OmniLight3D.new()
	glow.light_color = Color("ff7ae0")
	glow.light_energy = 6.0
	glow.omni_range = 40.0
	glow.position = Vector3(0, 10, 0)
	node.add_child(glow)
	var fleet := ["ship_semilla", "ship_grulla", "ship_faro", "ship_vagabundo"]
	for i in fleet.size():
		var s := MeshInstance3D.new()
		s.mesh = Models.mesh(fleet[i])
		s.scale = Vector3.ONE * 0.6
		s.position = node.position + Vector3(-14 + i * 9, -6 + (i % 2) * 4, 14)
		space.add_child(s)
	cam.position = node.position + Vector3(0, 12, 60)
	cam.look_at(node.position + Vector3(0, 8, 0))
	space.flash.color = Color(1, 1, 1, 1)
	var tw0 := create_tween()
	tw0.tween_property(space.flash, "color:a", 0.0, 2.0)
	_say("cin_end_1")
	if not await _wait(_song.until(1) if _song else 5.0):
		_end_text()
		return
	_say("cin_end_2")
	space.do_flash(1.5)
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.6
	cm.height = 800.0
	beam.mesh = cm
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color("ff9af0")
	bm.emission_enabled = true
	bm.emission = Color("ff9af0")
	bm.emission_energy_multiplier = 6.0
	beam.material_override = bm
	# Sale del anillo del nodo y pasa por delante de UMBRA.
	var from := node.position + Vector3(0, 10, 0)
	var way := Vector3(-150, 34, 24)
	beam.position = from + way.normalized() * cm.height * 0.5
	beam.quaternion = Quaternion(Vector3.UP, way.normalized())
	space.add_child(beam)
	var tw := create_tween()
	tw.tween_property(cam, "position", node.position + Vector3(-30, 20, 80), _song.until(5) if _song else 10.0)
	if _song:
		_song.ray = [from, from + way * 0.8]
	var i := 0
	while (_song.until(5) > 0.0) if _song else (i < 200):
		i += 1
		if _song and _song.until(3) == 0.0:
			_say("end_song")
		cam.look_at(node.position + Vector3(0, 8, 0))
		if not await _wait(0.05):
			_end_text()
			return
	_end_text()

func _end_text() -> void:
	_skip = false
	space.subtitle.text = ""
	var msg := Game.player_message if Game.player_message != "" else tr("cin_end_default_msg")
	var text := tr("cin_end_transmission") % [Data.game.protagonist_name, msg]
	var l := UiTheme.label(text, 22, Color.WHITE)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.grow_vertical = Control.GROW_DIRECTION_BOTH
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(1000, 0)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	space.canvas.add_child(bg)
	space.canvas.add_child(l)
	l.modulate.a = 0.0
	create_tween().tween_property(l, "modulate:a", 1.0, 2.0)
	if _song:
		_song.whole()
	await _wait(_song.left(SongEnding.CREW_BAR) if _song else 14.0)
	_skip = false
	if _song:
		create_tween().tween_property(l, "modulate:a", 0.0, 0.5)
		await _song.encore()
		create_tween().tween_property(l, "modulate:a", 1.0, 0.8)
	l.text = tr("credits")
	var secs := maxf(16.0, _song.rest() if _song else 0.0)
	if ResourceLoader.exists(VOCAL):
		if _song:
			_song.bow_out(2.5)
			Sfx.hush(false, 0.5)
		Sfx.music("credits_vocal")
		secs = maxf(16.0, load(VOCAL).get_length())
	await _wait(secs)
	_finish()
