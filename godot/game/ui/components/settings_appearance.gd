extends RefCounted
## Surface geometry in the 1125-wide settings canvas.

const PackControls := preload("res://game/ui/components/pack_controls.gd")
const THUMB_RADIUS := 42.0

var light: bool
var ink: Color
var muted: Color
var paper: Color
var base: Color
var accent: Color
var rim: Color
var _shadow: Color
var _disc: StyleBoxFlat
var _rail: StyleBoxFlat


func _init(is_light: bool) -> void:
	light = is_light
	ink = Color("#3b4656") if light else Color("#edf8ff")
	muted = Color("#6e7f99") if light else Color("#bfcede")
	paper = Color("#edf5fa") if light else Color("#354959")
	base = Color("#eff6fa") if light else Color("#253543")
	accent = Color("#00c6b6") if light else Color("#29d0c2")
	rim = Color("#b5c7de") if light else Color("#8296ae")
	_shadow = Color("#5177a8", 0.28) if light else Color(Color.BLACK, 0.38)
	_disc = surface(paper if light else Color("#d8ecf4"), 46, 32, 17)
	_disc.shadow_color = Color("#40639c", 0.28) if light else _shadow
	_disc.shadow_offset = Vector2(10.0, 16.0)
	_rail = surface(rim, 44)


func surface(fill: Color, radius: int, shade := 0, drop := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.corner_detail = 16
	style.shadow_color = _shadow
	style.shadow_size = shade
	style.shadow_offset = Vector2(0.0, drop)
	if shade > 0:
		style.border_color = Color(Color.WHITE, 0.72 if light else 0.14)
		style.border_width_left = 2
		style.border_width_top = 2
	return style


func panel(inset: int) -> StyleBoxFlat:
	var style := surface(base, 38, 28, 12)
	style.shadow_color.a = 0.16 if light else 0.33
	style.content_margin_top = 0.0 if inset == 36 else 48.0
	style.content_margin_bottom = 0.0 if inset == 36 else 96.0
	style.content_margin_left = inset
	style.content_margin_right = inset
	return style


func well() -> StyleBoxFlat:
	var fill := surface(paper, 38)
	fill.set_content_margin_all(8)
	fill.set_border_width_all(3)
	fill.border_color = Color("#d9e5ed") if light else Color("#192f40")
	fill.border_width_bottom = 0
	fill.border_width_right = 0
	return fill


func fade(top: Color, bottom: Color) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([top, bottom])
	texture.fill_to = Vector2(0, 1)
	return texture


func backdrop() -> GradientTexture2D:
	var sky := Color("#d0e1f2") if light else Color("#26354a")
	var stripe := Color("#69d2e8") if light else Color("#1f7284")
	var texture := fade(sky, stripe)
	texture.fill_from = Vector2(0.55, 0.036)
	texture.fill_to = Vector2(0.551, 0.052)
	texture.width = 128
	texture.height = 1024
	return texture


func pill(button: Button) -> void:
	button.add_theme_font_size_override(&"font_size", 34)
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color",
			&"font_hover_pressed_color", &"font_disabled_color"]:
		button.add_theme_color_override(key, muted)
	var idle := surface(paper, 76, 30, 13)
	var pushed := surface(paper.darkened(0.03), 76, 10, 4)
	if button.toggle_mode:
		idle.content_margin_left = 72
	for state in [&"normal", &"hover", &"disabled"]:
		button.add_theme_stylebox_override(state, idle)
	for state in [&"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, idle if button.toggle_mode else pushed)
	var focus := surface(Color.TRANSPARENT, 76)
	focus.border_color = Color(accent, 0.5)
	focus.set_border_width_all(3)
	button.add_theme_stylebox_override(&"focus", focus)


func radio(button: Button) -> void:
	var center := Vector2(42.0, button.size.y * 0.5)
	var color := accent if button.button_pressed else rim
	button.draw_circle(center, 30, color, true, -1, true)
	button.draw_circle(center, 16, paper, true, -1, true)


func volume(slider: HSlider) -> void:
	var middle := slider.size.y * 0.5
	var span := slider.size.x - 2.0 * THUMB_RADIUS
	var start := Vector2(THUMB_RADIUS, middle)
	var end := start + Vector2(span, 0)
	var tip := start.lerp(end, slider.ratio)
	slider.draw_line(start, end, rim, 12.0, true)
	var cyan := Color("#00c4de") if light else Color("#55dcf7")
	var teal := Color("#00ddb1") if light else accent
	if slider.ratio > 0:
		var h := Vector2(0, 6)
		var fill := teal if slider.ratio >= 1.0 else cyan.lerp(teal, slider.ratio)
		slider.draw_polygon(PackedVector2Array([start - h, tip - h, tip + h, start + h]),
			PackedColorArray([cyan, fill, fill, cyan]))
	for i in range(1, 10):
		var tick := start.lerp(end, i / 10.0)
		slider.draw_rect(Rect2(tick - Vector2(2.5, 6), Vector2(5, 12)), Color(rim, 0.85))
	_thumb(slider, tip, THUMB_RADIUS)


func toggle(button: CheckButton, amount: float, show_sound: bool) -> void:
	var center := Vector2(button.size.x - 96.0, button.size.y * 0.5)
	_rail.bg_color = Color(rim, 0.32).lerp(accent, amount)
	button.draw_style_box(_rail, Rect2(center - Vector2(84, 39), Vector2(168, 78)))
	_thumb(button, center + Vector2(lerpf(-44, 44, amount), 0), THUMB_RADIUS)
	if show_sound:
		var symbol := &"sound" if button.button_pressed else &"muted"
		var icon := PackControls.FACE.get_icon(symbol, &"PickerIconButton")
		button.draw_texture_rect(icon, Rect2(center - Vector2(186, 44), Vector2(88, 88)), false, muted)


func _thumb(item: Control, center: Vector2, radius: float) -> void:
	item.draw_style_box(_disc, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))


func return_arrow(button: Button) -> void:
	var center := button.size * 0.5
	button.draw_arc(center + Vector2(14, -6), 19, -PI * 0.5, PI * 0.5, 24, muted, 5.5, true)
	button.draw_line(center + Vector2(-3, -25), center + Vector2(15, -25), muted, 5.5, true)
	button.draw_polyline(PackedVector2Array([center + Vector2(15, 13), center + Vector2(-33, 13),
		center + Vector2(-15, -5)]), muted, 5.5, true)
	button.draw_line(center + Vector2(-33, 13), center + Vector2(-15, 31), muted, 5.5, true)
