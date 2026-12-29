extends RefCounted
## Styling scoped to the local deck editor. The picker and the list keep their own controls.
const Controls := preload("res://game/ui/components/pack_controls.gd")
const Visuals := preload("res://game/ui/components/deck_visuals.gd")
const INK := Color("#495b77")
const STATES := [&"normal", &"hover", &"pressed", &"disabled"]


static func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.corner_detail = 14
	return box


static func _lift(box: StyleBoxFlat, pale: bool, strength := 1.0) -> void:
	box.shadow_color = Color("#4c6893", 0.31 * strength) if pale else Color(0, 0, 0, 0.30 * strength)
	box.shadow_offset = Vector2(5, 12)
	box.shadow_size = 26


static func back(button: Button, pale: bool) -> void:
	Controls.circle(button, false)
	button.add_theme_font_size_override(&"font_size", 33)
	for state in STATES:
		var box := button.get_theme_stylebox(state) as StyleBoxFlat
		box.bg_color = Color("#4a5a73") if pale else Color("#2b405b")
		if state == &"pressed":
			box.bg_color = box.bg_color.darkened(0.12)
		box.content_margin_left = 78
		box.content_margin_right = 35
		if state == &"normal" or state == &"hover":
			_lift(box, pale, 0.80)


static func arrow(button: Button) -> void:
	var center := Vector2(42, button.size.y * 0.5)
	var ink := Color("#edf5ff")
	button.draw_polyline([center + Vector2(7, -16), center + Vector2(-10, 0),
		center + Vector2(7, 16)], ink, 4.0, true)


static func name_field(field: LineEdit, pale: bool) -> void:
	var body := _box(Color("#eaf2fb", 0.40) if pale else Color("#203146", 0.60), 48)
	body.content_margin_left = 79
	body.content_margin_right = 79
	field.add_theme_stylebox_override(&"normal", body)
	var focus := _box(Color.TRANSPARENT, 48)
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.border_color = Color("#6d9abe")
	field.add_theme_stylebox_override(&"focus", focus)
	field.add_theme_font_size_override(&"font_size", 33)
	field.add_theme_color_override(&"font_color", INK if pale else Color("#eaf6ff"))


static func name_details(field: LineEdit) -> void:
	var pale := Visuals.light(field.get_parent_control())
	_rim(field, 48, pale)
	if field.has_focus():
		return
	var ink := INK if pale else Color("#eaf6ff")
	field.draw_set_transform(Vector2(field.size.x - 44, field.size.y * 0.5), -PI * 0.25)
	field.draw_polyline([Vector2(-22, 0), Vector2(-13, -6), Vector2(19, -6), Vector2(19, 6),
		Vector2(-13, 6), Vector2(-22, 0)], ink, 2.7, true)
	field.draw_line(Vector2(10, -6), Vector2(10, 6), ink, 2.7, true)
	field.draw_set_transform(Vector2.ZERO)


static func well(button: Button, pale: bool, hero := false) -> void:
	var radius := 22 if hero else 15
	var base := Color("#eff5fa") if hero else Color("#e9f0f8")
	if not pale:
		base = Color("#26394c") if hero else Color("#1a2b3d")
	for state in STATES:
		var box := _box(base, radius)
		if state == &"pressed" or state == &"hover":
			box.bg_color = base.darkened(0.065 if state == &"pressed" else 0.025)
		button.add_theme_stylebox_override(state, box)
	var focus := _box(Color.TRANSPARENT, radius)
	focus.draw_center = false
	focus.border_color = Color("#66abc9")
	focus.set_border_width_all(4)
	button.add_theme_stylebox_override(&"focus", focus)


static func _rim(item: Control, radius: int, pale: bool) -> void:
	# Fading strokes stay inside the hit area and never darken the neighboring card.
	var shadow := Color("#7793b3") if pale else Color.BLACK
	var gleam := Color.WHITE if pale else Color("#84abcc")
	for i in range(4):
		var offset := 1.0 + i * 2.0
		var bounds := Rect2(Vector2.ONE * offset, item.size - Vector2.ONE * offset * 2.0)
		if not bounds.has_area():
			return
		var r := minf(radius - offset, minf(bounds.size.x, bounds.size.y) * 0.5)
		var start := bounds.position
		var end := bounds.end
		var ink := Color(shadow, 0.23 - 0.052 * i)
		var edge := Color(gleam, (0.72 if pale else 0.24) * (1.0 - 0.23 * i))
		# Blend the shadow into the highlight across the two diagonal corners.
		var centers := [start + Vector2.ONE * r, Vector2(end.x - r, start.y + r),
			end - Vector2.ONE * r, Vector2(start.x + r, end.y - r)]
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var steps := 14 if radius >= 22 else 6
		for corner in range(4):
			for step in range(steps + 1):
				var t := float(step) / steps
				var angle := PI + (corner + t) * PI * 0.5
				var weight := clampf((1.0 + cos(angle - PI * 0.25) * 1.45) * 0.5, 0.0, 1.0)
				points.append(centers[corner] + Vector2.from_angle(angle) * r)
				colors.append(ink.lerp(edge, weight))
		points.append(points[0])
		colors.append(colors[0])
		item.draw_polyline_colors(points, colors, 2.2, true)


static func hero(button: Button, row: HBoxContainer = null, round_hint := false) -> void:
	var pale := Visuals.light(button.get_parent_control())
	var stripe := _box(Color("#e5edf6") if pale else Color("#1f3044"), 22)
	stripe.corner_radius_bottom_left = 0
	stripe.corner_radius_bottom_right = 0
	button.draw_style_box(stripe, Rect2(0, 0, button.size.x, 45))
	_rim(button, 22, pale)
	if row == null or row.get_child_count() > 0:
		return
	var center := button.size * 0.5 + Vector2(0, 24)
	var mark := Color("#e2edf7") if pale else Color("#32485e")
	if round_hint:
		button.draw_circle(center, 37, mark, true, -1, true)
	else:
		button.draw_style_box(_box(mark, 8), Rect2(center - Vector2(51, 70), Vector2(102, 140)))
	var ink := Color("#bed1e8") if pale else Color("#95b5d1")
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		button.draw_line(center - axis * 20, center + axis * 20, ink, 3.6, true)


static func slot(tile: Button) -> void:
	_rim(tile, 15, Visuals.light(tile.get_parent_control()))
	Visuals.draw_plus(tile)


static func _wash(item: Control, top: float, bottom: float, color: Color, reverse := false) -> void:
	var width := item.size.x + 1200
	var clear := Color(color, 0)
	var first := color if reverse else clear
	var last := clear if reverse else color
	item.draw_polygon([Vector2(-1200, top), Vector2(width, top), Vector2(width, bottom), Vector2(-1200, bottom)],
		[first, first, last, last])


static func divider(gap: Control) -> void:
	var top := gap.size.y * 0.63
	_wash(gap, top, top + 46, Color("#7591b1", 0.23) if Visuals.light(gap) else Color(0, 0, 0, 0.22), true)


static func footer(item: Control) -> void:
	_wash(item, 0, item.size.y, Color("#c7ddf2", 0.90) if Visuals.light(item) else Color("#17283c", 0.92))


static func count_strip(item: Control) -> void:
	var pale := Visuals.light(item)
	var base := _box(Color("#f1f7fc") if pale else Color("#30485d"), 44)
	_lift(base, pale, 0.76)
	item.draw_style_box(base, Rect2(Vector2.ZERO, item.size + Vector2(8, 0)))
	var ink := Color("#667c96") if pale else Color("#c8d6ef")
	var card := _box(Color.TRANSPARENT, 6)
	card.draw_center = false
	card.border_color = ink
	card.set_border_width_all(4)
	var mid := item.size.y * 0.5
	item.draw_style_box(card, Rect2(23, mid - 26, 41, 52))
	item.draw_rect(Rect2(31, mid - 17, 25, 17), ink, false, 2.5, true)


static func scrollbar(bar: VScrollBar, pale: bool) -> void:
	var track := _box(Color.TRANSPARENT, 4)
	track.set_content_margin_all(3.0)
	bar.add_theme_stylebox_override(&"scroll", track)
	bar.add_theme_stylebox_override(&"scroll_focus", track)
	for state in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
		var color := Color("#97b3cf") if pale else Color("#9ac6e9")
		var grab := _box(Color(color, 0.48 if state == &"grabber" else 0.92), 4)
		grab.set_content_margin_all(3)
		bar.add_theme_stylebox_override(state, grab)


static func actions(save: Button, cancel: Button, pale: bool) -> void:
	Controls.circle(cancel, pale)
	Controls.pill(save, pale, true)
	for button in [save, cancel]:
		button.add_theme_font_size_override(&"font_size", 44)
		for state in STATES:
			var box := button.get_theme_stylebox(state) as StyleBoxFlat
			box.set_border_width_all(2)
			box.border_color = Color(Color.WHITE, 0.45 if pale else 0.19)
			if state == &"normal" or state == &"hover":
				_lift(box, pale, 0.91)
				box.shadow_size = 44
				box.shadow_offset = Vector2(5, 19)
			if button == cancel and pale:
				box.bg_color = Color("#eaf3fb") if state != &"pressed" else Color("#dde9f5")
			if button == save:
				box.bg_color = Color("#5cc9f5") if pale else Color("#1686ae")
				if state == &"pressed":
					box.bg_color = box.bg_color.darkened(0.12)
				box.shadow_color = Color("#07ade3", 0.31)
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		save.add_theme_color_override(key, Color.WHITE)
