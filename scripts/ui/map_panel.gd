extends WindowBase
## Mapa del planeta (M): se dibuja a partir del generador (altura y bioma) en un hilo.

var tex_rect: TextureRect
var overlay: Control
const RES := 256
static var _cache := {}

func build() -> void:
	title_label.text = tr("ui_map") + " — " + tr("planet_" + Game.planet_id)
	glyph_name = "map"
	custom_minimum_size = Vector2(700, 780)
	var leg := HFlowContainer.new()
	leg.add_theme_constant_override("h_separation", 18)
	body.add_child(leg)
	for e in [[UiTheme.PINK, "ui_map_you"], [UiTheme.CYAN, "ui_map_colony"], [UiTheme.GOLD, "ui_map_parts"], [UiTheme.DIM, "ui_map_found"]]:
		var h := HBoxContainer.new()
		h.add_child(UiTheme.swatch(e[0], 12))
		h.add_child(UiTheme.label(tr(e[1]), 14, UiTheme.DIM))
		leg.add_child(h)
	for e in Game.world.systems.map_legend():
		var h := HBoxContainer.new()
		h.add_child(UiTheme.swatch(e[0], 12))
		h.add_child(UiTheme.label(tr(e[1]), 14, UiTheme.DIM))
		leg.add_child(h)
	tex_rect = TextureRect.new()
	tex_rect.custom_minimum_size = Vector2(640, 640)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	body.add_child(tex_rect)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	tex_rect.add_child(overlay)
	var key := "%s_%d" % [Game.planet_id, Game.seed_value]
	if _cache.has(key):
		tex_rect.texture = _cache[key]
	else:
		var img := _render()
		var t := ImageTexture.create_from_image(img)
		_cache[key] = t
		tex_rect.texture = t

func _render() -> Image:
	var w: Node = Game.world
	var gen: PlanetGen = w.gen
	var img := Image.create(RES, RES, false, Image.FORMAT_RGB8)
	var step := gen.size / RES
	for j in RES:
		for i in RES:
			var x := -gen.half + (i + 0.5) * step
			var z := -gen.half + (j + 0.5) * step
			var h := gen.height(x, z)
			var c: Color
			if h < gen.water:
				c = Color(w.cfg.get("water_color", "#1c5a5a")).darkened(clampf((gen.water - h) / 6.0, 0.0, 0.6))
			else:
				c = gen.ground_color(x, z, h, 0.0)
				c = c.darkened(c.a * 0.4)
				c = c.lightened(clampf((h - gen.water) / gen.hs * 0.25, 0.0, 0.3))
			c.a = 1.0
			img.set_pixel(i, j, c)
	return img

func _process(_d: float) -> void:
	overlay.queue_redraw()

func _to_map(p: Vector2) -> Vector2:
	var gen: PlanetGen = Game.world.gen
	var s := overlay.size
	var side := minf(s.x, s.y)
	var off := (s - Vector2(side, side)) * 0.5
	return off + (p + Vector2(gen.half, gen.half)) / gen.size * side

func _draw_overlay() -> void:
	var w: Node = Game.world
	var font := UiTheme.font()
	for b in w.colony.buildings:
		overlay.draw_circle(_to_map(Vector2(b.global_position.x, b.global_position.z)), 3.0, UiTheme.CYAN)
	if Game.has_flag("radar") and w.planet_id == "fronda":
		for f in w.features:
			if f.kind == "part" and not Game.planet_state().harvested.has(f.id):
				var mp := _to_map(f.pos)
				overlay.draw_circle(mp, 6.0, UiTheme.GOLD)
				overlay.draw_string(font, mp + Vector2(8, 4), tr("part_" + f.part), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.GOLD)
	for f in w.features:
		if Game.planet_state().harvested.has(f.id) and f.kind != "part":
			overlay.draw_circle(_to_map(f.pos), 2.5, UiTheme.DIM)
	w.systems.draw_map(self)
	var pp := _to_map(Vector2(w.player.global_position.x, w.player.global_position.z))
	overlay.draw_circle(pp, 7.0, Color.WHITE)
	overlay.draw_circle(pp, 4.0, UiTheme.PINK)
