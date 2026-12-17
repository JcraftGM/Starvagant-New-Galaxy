extends Node3D
## Colocación de edificios: un fantasma sigue al ratón sobre el terreno, verde si se puede
## construir y rojo si no. Clic para colocar, Q/R para girar, clic derecho o Esc para cancelar.

var active := false
var id := ""
var ghost: MeshInstance3D
var ring: MeshInstance3D
var mat_ok: StandardMaterial3D
var mat_bad: StandardMaterial3D
var rot := 0.0
var pos := Vector3.ZERO
var reason := ""
var hint: Label

func _ready() -> void:
	mat_ok = _mat(Color(0.4, 1.0, 0.6, 0.45))
	mat_bad = _mat(Color(1.0, 0.35, 0.35, 0.45))

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.no_depth_test = false
	return m

func start(p_id: String) -> void:
	cancel()
	id = p_id
	active = true
	var d := Data.building(id)
	ghost = MeshInstance3D.new()
	ghost.mesh = Models.mesh(d.model)
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.world.add_child(ghost)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	var r: float = d.get("radius", 2.0)
	tm.inner_radius = r - 0.1
	tm.outer_radius = r + 0.1
	ring.mesh = tm
	Game.world.add_child(ring)
	hint = UiTheme.label("", 18, UiTheme.TEXT)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position.y = -140
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	get_parent().root.add_child(hint)
	Game.world.camera_rig.locked_rotation = true

func cancel() -> void:
	if ghost:
		ghost.queue_free()
		ring.queue_free()
		hint.queue_free()
	ghost = null
	active = false
	if Game.world:
		Game.world.camera_rig.locked_rotation = false

func _process(_delta: float) -> void:
	if not active:
		return
	var w: Node = Game.world
	var ray: Array = w.camera_rig.mouse_ray()
	var hit = w.ray_terrain(ray[0], ray[1])
	if hit == null:
		return
	pos = hit
	pos.y = w.height_at(pos.x, pos.z)
	reason = w.colony.check_place(id, pos)
	ghost.global_position = pos
	ghost.rotation.y = rot
	ring.global_position = pos + Vector3.UP * 0.15
	var m := mat_ok if reason == "" else mat_bad
	for s in ghost.mesh.get_surface_count():
		ghost.set_surface_override_material(s, m)
	ring.material_override = m
	hint.text = tr("bld_" + id) + "  —  " + (tr("hint_place") if reason == "" else tr(reason))

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if reason == "":
				var keep := id
				Game.world.colony.place(id, pos, rot)
				cancel()
				if Input.is_key_pressed(KEY_SHIFT) and Game.has_items(Data.building(keep).get("cost", {})):
					start(keep)
			else:
				Events.toast.emit(tr(reason), Color(1, 0.5, 0.4))
				Sfx.play("deny", -6.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			cancel()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("rotate_left"):
		rot += PI / 4.0
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("rotate_right"):
		rot -= PI / 4.0
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel"):
		cancel()
