extends Node3D
## Colocación de edificios: un fantasma sigue al ratón sobre el terreno, verde si se puede
## construir, ámbar si se puede pero quedaría fuera de la red eléctrica y rojo si no se puede.
## Los círculos azules marcan hasta dónde llega la red (baliza y postes).
## Clic para colocar, Q/R para girar, clic derecho o Esc para cancelar.

const BuildingScript := preload("res://scripts/entities/building.gd")

var active := false
var id := ""
var ghost: MeshInstance3D
var ring: MeshInstance3D
var mat_ok: StandardMaterial3D
var mat_bad: StandardMaterial3D
var mat_far: StandardMaterial3D
var mat_grid: StandardMaterial3D
var grid_rings: Array = []
var off_grid := false          # el sitio vale, pero sin energía
var rot := 0.0
var pos := Vector3.ZERO
var reason := ""
var hint: Label
var hint_panel: PanelContainer

func _ready() -> void:
	mat_ok = _mat(Color(0.4, 1.0, 0.6, 0.45))
	mat_bad = _mat(Color(1.0, 0.35, 0.35, 0.45))
	mat_far = _mat(Color(1.0, 0.76, 0.25, 0.5))
	mat_grid = _mat(Color(0.35, 0.85, 1.0, 0.55))
	mat_grid.no_depth_test = true
	mat_grid.cull_mode = BaseMaterial3D.CULL_DISABLED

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
	var spin := Models.spin_part(d)
	if spin:
		spin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(spin)
	Game.world.add_child(ghost)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	var r: float = d.get("radius", 2.0)
	tm.inner_radius = r - 0.1
	tm.outer_radius = r + 0.1
	ring.mesh = tm
	Game.world.add_child(ring)
	if BuildingScript.uses_grid(d):
		for n in Game.world.colony.grid_nodes():
			var gr := _grid_ring(n.global_position, n.def.grid_range)
			Game.world.add_child(gr)
			grid_rings.append(gr)
	if id == "pylon":
		for n in Game.world.systems.grid_sources():
			var gr := _grid_ring(n.pos, n.range)
			Game.world.add_child(gr)
			grid_rings.append(gr)
	hint_panel = PanelContainer.new()
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_parent().root.add_child(hint_panel)
	get_parent().place(hint_panel, Control.PRESET_CENTER_BOTTOM, 112)
	var hv := VBoxContainer.new()
	hint_panel.add_child(hv)
	var th := HBoxContainer.new()
	th.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.add_child(th)
	th.add_child(UiTheme.tex_rect(UiTheme.icon("bld_" + id), 40))
	th.add_child(UiTheme.title(tr("bld_" + id), 20))
	hint = UiTheme.label("", 15, UiTheme.GOLD)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(hint)
	var keys := HBoxContainer.new()
	keys.alignment = BoxContainer.ALIGNMENT_CENTER
	keys.add_theme_constant_override("separation", 16)
	hv.add_child(keys)
	keys.add_child(UiTheme.key_hint(tr("key_lmb"), tr("hint_k_place"), 13, UiTheme.DIM))
	keys.add_child(UiTheme.key_hint("Q+R", tr("hint_k_rotate"), 13, UiTheme.DIM))
	keys.add_child(UiTheme.key_hint("Shift", tr("hint_k_repeat"), 13, UiTheme.DIM))
	keys.add_child(UiTheme.key_hint(tr("key_rmb"), tr("hint_k_cancel"), 13, UiTheme.DIM))
	Game.world.camera_rig.locked_rotation = true

## Cinta circular que sigue el relieve: el alcance de un nodo de la red.
func _grid_ring(center: Vector3, r: float) -> MeshInstance3D:
	var w: Node = Game.world
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 97:
		var a := i * TAU / 96.0
		for rr in [r - 0.16, r + 0.16]:
			var p: Vector3 = center + Vector3(cos(a), 0, sin(a)) * rr
			p.y = maxf(w.height_at(p.x, p.z), w.gen.water) + 0.25
			st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat_grid
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func cancel() -> void:
	if ghost:
		ghost.queue_free()
		ring.queue_free()
		hint_panel.queue_free()
	for g in grid_rings:
		g.queue_free()
	grid_rings.clear()
	ghost = null
	active = false
	if Game.world:
		Game.world.camera_rig.locked_rotation = false

func _process(_delta: float) -> void:
	if not active:
		return
	# Si alguien habla, el aviso se ve encima del cuadro de diálogo
	var dialog: Control = get_parent().dialog
	var bottom := -112.0 - (dialog.size.y + 8.0 if dialog.visible else 0.0)
	if hint_panel.offset_bottom != bottom:
		hint_panel.offset_bottom = bottom
		hint_panel.offset_top = bottom
	var w: Node = Game.world
	var ray: Array = w.camera_rig.mouse_ray()
	var hit = w.ray_terrain(ray[0], ray[1])
	if hit == null:
		return
	pos = hit
	pos.y = w.height_at(pos.x, pos.z)
	reason = w.colony.check_place(id, pos)
	ghost.global_position = Vector3(pos.x, w.colony.seat_height(pos, Data.building(id).get("radius", 2.0)), pos.z)
	ghost.rotation.y = rot
	ring.global_position = pos + Vector3.UP * 0.15
	var d := Data.building(id)
	off_grid = reason == "" and BuildingScript.uses_grid(d) and not w.colony.in_grid(pos, d.get("radius", 2.0))
	if off_grid and id == "pylon":
		off_grid = not w.systems.grid_sources().any(func(n): return n.pos.distance_to(pos) <= n.range + d.radius)
	var tip: Dictionary = w.systems.place_hint(id, pos) if reason == "" and not off_grid else {}
	var m := mat_bad if reason != "" else (mat_far if off_grid else mat_ok)
	for g in [ghost] + ghost.get_children():
		g.material_override = m
	ring.material_override = m
	hint.text = tr(reason) if reason != "" else (tr("hint_off_grid") if off_grid else tip.get("text", ""))
	hint.add_theme_color_override("font_color", UiTheme.RED if reason != "" else tip.get("color", UiTheme.GOLD))
	hint.visible = hint.text != ""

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
