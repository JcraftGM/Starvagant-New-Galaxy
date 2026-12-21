extends PanelContainer
## Resumen en la parte alta de la pantalla: al terminar los primeros pasos (lo aprendido y lo
## que queda) y al volver a una partida después de mucho tiempo («¿dónde lo dejaste?»).

const WIDTH := 620.0

var hud: Node
var _life := 0.0
var _body: VBoxContainer
var _closing := false

func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	add_child(_body)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)
	grow_horizontal = Control.GROW_DIRECTION_BOTH

# ------------------------------------------------------------------ contenidos
## Fin de los primeros pasos.
func graduation() -> void:
	_life = 26.0
	_head("star", tr("gd_end_title"), tr("gd_end_text"))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_body.add_child(row)
	for e in [["item_wood", "gd_can_gather"], ["bld_workshop", "gd_can_craft"], ["bld_solar", "gd_can_power"], ["part_hull_panel", "gd_can_scan"], ["bld_harvester", "gd_can_auto"]]:
		var v := VBoxContainer.new()
		v.custom_minimum_size = Vector2(106, 0)
		var ic := UiTheme.tex_rect(UiTheme.icon(e[0]), 54)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(ic)
		var l := UiTheme.label("✓ " + tr(e[1]), 13, UiTheme.GREEN)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(106, 0)
		v.add_child(l)
		row.add_child(v)
	_parts()
	_foot(tr("gd_end_go"), false)
	_confetti()

## Vuelta a una partida guardada hace tiempo.
func recap(quest: String, next: String) -> void:
	_life = 40.0
	_head("journal", tr("gd_recap_title"), "%s · %s · %s" % [tr("planet_" + Game.planet_id), tr("ui_day_n") % Clock.day, tr("phase_" + Clock.phase)])
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	_body.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UiTheme.title(quest, 19, UiTheme.TEXT))
	if next != "":
		v.add_child(UiTheme.wrap(tr("gd_recap_next").format({"x": next}), 16, UiTheme.GOLD, WIDTH - 80.0))
	_parts()
	_foot(tr("gd_recap_go"), true)

func _head(glyph: String, title: String, sub: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	_body.add_child(h)
	h.add_child(UiTheme.tex_rect(UiTheme.glyph(glyph), 40, UiTheme.GOLD))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UiTheme.title(title, 26, UiTheme.GOLD))
	v.add_child(UiTheme.wrap(sub, 16, Color("d0e4e0"), WIDTH - 110.0))

## Las ocho piezas de la nave: cuántas hay y cuántas faltan.
func _parts() -> void:
	if Game.has_flag("planet_ceniza"):
		return
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	_body.add_child(h)
	for part in Data.planet("fronda").parts:
		var have: bool = part in Game.parts_found
		h.add_child(UiTheme.tex_rect(UiTheme.icon("part_" + part), 40, Color.WHITE if have else Color(0.2, 0.26, 0.3, 0.9)))
	var left := UiTheme.label(tr("gd_parts_left").format({"n": 8 - Game.parts_found.size()}), 15, UiTheme.TEXT)
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(left)

func _foot(go: String, offer_guide: bool) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	_body.add_child(h)
	h.add_child(UiTheme.key_hint("G", tr("gd_ask"), 14, UiTheme.DIM))
	h.add_child(UiTheme.key_hint("F1", tr("ui_help"), 14, UiTheme.DIM))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	if offer_guide:
		var g := UiTheme.icon_button("arrow", tr("gd_guide_me"), func():
			hud.tutorial.ask()
			close())
		g.focus_mode = Control.FOCUS_NONE
		h.add_child(g)
	var b := UiTheme.icon_button("check", go, close, "PrimaryButton")
	b.focus_mode = Control.FOCUS_NONE
	h.add_child(b)

# ------------------------------------------------------------------ vida
func open() -> void:
	modulate.a = 0.0
	await get_tree().process_frame
	pivot_offset = Vector2(size.x * 0.5, 0)
	scale = Vector2(0.9, 0.9)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.3)
	tw.tween_property(self, "scale", Vector2.ONE, 0.5)

func _process(delta: float) -> void:
	visible = hud.window == null
	if not visible or _closing:
		return
	_life -= delta
	if _life <= 0.0:
		close()

func close() -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.3)
	tw.tween_callback(queue_free)

func _confetti() -> void:
	var p := CPUParticles2D.new()
	p.position = Vector2(WIDTH * 0.5, 10)
	p.amount = 90
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime = 2.6
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(WIDTH * 0.45, 4)
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.gravity = Vector2(0, 420)
	p.initial_velocity_min = 160.0
	p.initial_velocity_max = 420.0
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 8.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75])
	g.colors = PackedColorArray([UiTheme.CYAN, UiTheme.PINK, UiTheme.GOLD, UiTheme.GREEN])
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	p.color_initial_ramp = g
	p.z_index = 5
	add_child(p)
	p.emitting = true
