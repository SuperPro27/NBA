extends Button
## One tappable expansion header, with a separate collection-progress target.

signal progress_requested

const Motion := preload("res://game/ui/components/collection_interaction.gd")
const TYPEFACE := preload("res://assets/ui/fonts/noto_sans_sc_variable.ttf")
const HEIGHT := 296.0
const FONT_SIZE := 65
const BADGE_WIDTH := 462.0

var _title := ""
var _edition := 0
var _wordmark := FontVariation.new()
var _progress := Button.new()
var _count := Label.new()
var _special := Label.new()
var _arrow_angle := 0.0
var _turn: Tween
var _light := true
var _well := StyleBoxFlat.new()
var _disc := StyleBoxFlat.new()


func _ready() -> void:
	custom_minimum_size.y = HEIGHT
	mouse_filter = MOUSE_FILTER_PASS
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_wordmark.base_font = TYPEFACE
	_wordmark.variation_opentype = {2003265652: 900.0}
	_wordmark.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.14, 1.0), Vector2.ZERO)
	Motion.bind_press(self)
	_progress.name = "SeriesProgress"
	_progress.mouse_filter = MOUSE_FILTER_PASS
	_progress.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	add_child(_progress)
	_progress.set_anchors_preset(PRESET_CENTER_TOP)
	_progress.size = Vector2(BADGE_WIDTH, 106)
	_progress.position = Vector2((size.x - BADGE_WIDTH) * 0.5, 166)
	for state in [&"normal", &"pressed", &"hover", &"disabled"]:
		_progress.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	Motion.bind_reference_press(_progress)
	_progress.pressed.connect(progress_requested.emit)
	_progress.draw.connect(_draw_stats)
	_progress.mouse_entered.connect(_progress.queue_redraw)
	_progress.mouse_exited.connect(_progress.queue_redraw)
	var numbers := FontVariation.new()
	numbers.base_font = TYPEFACE
	numbers.variation_opentype = {2003265652: 680.0}
	for label in [_count, _special]:
		_progress.add_child(label)
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.add_theme_font_override(&"font", numbers)
		label.add_theme_font_size_override(&"font_size", 36)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.name = "SeriesCount"
	_count.position = Vector2(60, 0)
	_count.size = Vector2(177, 106)
	_special.name = "SpecialCount"
	_special.position = Vector2(331, 0)
	_special.size = Vector2(113, 106)
	_apply_theme()
	theme_changed.connect(_refresh_skin, CONNECT_DEFERRED)


func configure(key: String, title: String, ordinal: int, obtained: int, total: int,
		special: int, summary: String, action: String, expanded: bool) -> void:
	set_meta(&"series_id", key)
	_title = title
	_edition = ordinal % 4
	_count.text = "%d/%d" % [obtained, total]
	_special.text = str(special)
	accessibility_name = "%s  %s" % [title, summary]
	_progress.accessibility_name = "%s  %s" % [accessibility_name, action]
	_progress.tooltip_text = _progress.accessibility_name
	set_expanded(expanded, false)


func set_expanded(expanded: bool, animate := true) -> void:
	set_meta(&"expanded", expanded)
	if _turn != null:
		_turn.kill()
	var target := 0.0 if expanded else PI
	if not animate:
		_set_arrow(target)
		return
	_turn = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_turn.tween_method(_set_arrow, _arrow_angle, target, 0.17)


func _set_arrow(value: float) -> void:
	_arrow_angle = value
	queue_redraw()


func _refresh_skin() -> void:
	if is_inside_tree() and _light != (get_theme_color(&"font_color", &"Label").get_luminance() < 0.4):
		_apply_theme()


func _apply_theme() -> void:
	_light = get_theme_color(&"font_color", &"Label").get_luminance() < 0.4
	var paper := Color("#eef5fa") if _light else Color("#293e50")
	var rim := Color("#ffffff", 0.69) if _light else Color("#7e9ab3", 0.34)
	var shadow := Color("#738fb4", 0.26) if _light else Color(0, 0, 0, 0.34)
	var surface := StyleBoxFlat.new()
	surface.set_corner_radius_all(38)
	surface.corner_detail = 13
	surface.bg_color = paper
	surface.border_color = rim
	surface.border_width_left = 3
	surface.border_width_top = 4
	surface.shadow_color = shadow
	surface.shadow_size = 12
	surface.shadow_offset = Vector2(6, 9)
	add_theme_stylebox_override(&"normal", surface)
	var hover := surface.duplicate() as StyleBoxFlat
	hover.bg_color = paper.lightened(0.12)
	add_theme_stylebox_override(&"hover", hover)
	var down := surface.duplicate() as StyleBoxFlat
	down.shadow_size = 5
	down.bg_color = paper.lerp(Color("#63cbd9"), 0.06)
	add_theme_stylebox_override(&"pressed", down)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color("#44bccb", 0.65)
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(38)
	add_theme_stylebox_override(&"focus", ring)
	_progress.add_theme_stylebox_override(&"focus", ring)
	_disc = surface.duplicate() as StyleBoxFlat
	_disc.set_corner_radius_all(40)
	_disc.shadow_size = 14
	_well.set_corner_radius_all(32)
	_well.bg_color = Color("#e7eff7") if _light else Color("#1d3040")
	_well.border_color = Color("#d1ddea") if _light else Color("#182837")
	_well.border_width_left = 4
	_well.border_width_top = 4
	_well.shadow_color = rim
	_well.shadow_offset = Vector2(3, 4)
	_well.shadow_size = 4
	for label in [_count, _special]:
		label.add_theme_color_override(&"font_color", Color("#374858") if _light else Color("#e4f2fe"))
	_progress.queue_redraw()
	queue_redraw()


func _draw_stats() -> void:
	_progress.draw_style_box(_well, Rect2(0, 23, 252, 60))
	_progress.draw_style_box(_well, Rect2(270, 23, 192, 60))
	var ink := Color("#98adc6") if _light else Color("#9ebcda")
	if _progress.is_hovered():
		ink = Color("#38acbd")
	_progress.draw_colored_polygon(PackedVector2Array([
		Vector2(40, 33), Vector2(54, 53), Vector2(40, 73), Vector2(26, 53)]), ink)
	_progress.draw_line(Vector2(39, 41), Vector2(32, 53), Color.WHITE, 3.5, true)
	var star := PackedVector2Array()
	for i in 10:
		star.append(Vector2(310, 53) + Vector2.UP.rotated(i * PI / 5.0) * (22.0 if i % 2 == 0 else 12.0))
	_progress.draw_colored_polygon(star, ink)
	_progress.draw_line(Vector2(310, 40), Vector2(304, 51), Color.WHITE, 3.5, true)


func _draw() -> void:
	if _title.is_empty():
		return
	var center := Vector2(size.x - 87.0, 103.0)
	draw_style_box(_disc, Rect2(center - Vector2.ONE * 38.0, Vector2.ONE * 76.0))
	draw_set_transform(center, _arrow_angle, Vector2.ONE)
	draw_polyline(PackedVector2Array([Vector2(-19, 9), Vector2(0, -10), Vector2(19, 9)]),
		Color("#7289a2") if _light else Color("#ddedfb"), 3.0, true)
	draw_set_transform(Vector2(size.x * 0.5, 105.0), 0.0, Vector2(0.86, 1.0))
	_draw_wordmark()


func _draw_wordmark() -> void:
	# Each title comes from the catalog. The same lettering also fits translated titles.
	var width := _wordmark.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var half := width * 0.5 + 8.0
	var ink: Color = [Color("#342763"), Color("#a12f28"), Color("#2c2733"), Color("#13436b")][_edition]
	var edge: Color = [Color("#ffd15a"), Color("#fffbee"), Color("#dca846"), Color("#54dad8")][_edition]
	var face: Color = [Color("#fff7cd"), Color("#e53323"), Color("#ffe59d"), Color("#f5ffff")][_edition]
	var origin := Vector2(-width * 0.5 - 3.0,
		(_wordmark.get_ascent(FONT_SIZE) - _wordmark.get_descent(FONT_SIZE)) * 0.5)
	var accent: Color = [Color("#684ace"), Color("#21acb7"), Color("#413845"), Color("#107fc0")][_edition]
	var plate := PackedVector2Array([Vector2(-half - 12, -18), Vector2(-half + 20, -32),
		Vector2(half + 18, -32), Vector2(half + 6, 13), Vector2(half - 14, 34), Vector2(-half - 19, 34)])
	if _edition == 1:
		plate = PackedVector2Array([Vector2(-half, -31), Vector2(half + 9, -31),
			Vector2(half - 2, 30), Vector2(-half - 8, 30)])
	draw_colored_polygon(plate, accent)
	plate.append(plate[0])
	draw_polyline(plate, ink, 7, true)
	draw_polyline(plate, edge, 3, true)
	for side in [-1, 1]:
		var tip := Vector2(side * (half + 2), 0)
		draw_line(tip + Vector2(-side * 9, 16), tip + Vector2(side * 32, -8), accent, 9, true)
		draw_line(tip + Vector2(-side * 3, 25), tip + Vector2(side * 25, 8), edge, 5, true)
	draw_string_outline(_wordmark, origin + Vector2(0, 6), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 12, ink)
	draw_string_outline(_wordmark, origin, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 9, edge)
	if _edition != 1:
		draw_string_outline(_wordmark, origin, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 6, ink)
	draw_string(_wordmark, origin, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, face)
