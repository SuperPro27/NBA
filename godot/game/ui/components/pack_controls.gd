extends RefCounted
## Shared surfaces used by the pack, reveal and catalog controls.
## Interaction.bind_reference_press is connected once by the owner, never on a theme change.

const FACE := preload("res://assets/ui/themes/openpack_theme.tres")


static func pill(button: Button, light: bool, primary := false) -> void:
	var paper := Color("#f6fbff") if light else Color("#364959")
	var edge := Color("#57c6df") if light else Color("#8bcedf")
	var ink := Color("#354961") if light else Color("#edf8ff")
	if primary:
		paper = Color("#55dcf7") if light else Color("#219ebd")
		edge = paper.lightened(0.23)
		ink = Color("#103f58") if light else Color.WHITE
	button.add_theme_font_override(&"font", FACE.get_font(&"font", &"Button"))
	for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		var style := _base(state, paper, edge, light)
		style.set_border_width_all(3 if state != &"focus" else 5)
		style.content_margin_left = 20.0
		style.content_margin_right = 20.0
		if state == &"normal" or state == &"hover":
			style.shadow_color = Color("#089ad2", 0.34 if primary else 0.25)
			style.shadow_size = 28 if primary else 19
			style.shadow_offset = Vector2(0, 9)
		button.add_theme_stylebox_override(state, style)
		button.add_theme_color_override(_color_key(state, false), Color(ink, 0.46 if state == &"disabled" else 1.0))


static func skip_icon() -> Texture2D:
	# Keep the advance glyph distinct from the double triangle used to skip reveals.
	var image := Image.new()
	var icon := """<svg xmlns="http://www.w3.org/2000/svg" width="80" height="80">
	<path d="M 16 12 L 56 40 L 16 68 Z M 65 12 V 68" fill="none" stroke="white"
		stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>
	</svg>"""
	if image.load_svg_from_string(icon) == OK:
		return ImageTexture.create_from_image(image)
	return FACE.get_icon(&"skip", &"PickerIconButton")


static func circle(button: Button, light: bool) -> void:
	var paper := Color("#f4f9ff", 0.90) if light else Color("#354959", 0.95)
	var ink := Color("#536780") if light else Color("#dfedf8")
	for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		var style := _base(state, paper, Color("#b5d7ef", 0.53), light)
		button.add_theme_stylebox_override(state, style)
		button.add_theme_color_override(_color_key(state, true), ink)
		button.add_theme_color_override(_color_key(state, false), ink)


static func _color_key(state: StringName, icon: bool) -> StringName:
	if icon:
		return StringName("icon_%s_color" % state)
	return &"font_color" if state == &"normal" else StringName("font_%s_color" % state)


static func _base(state: StringName, paper: Color, edge: Color, light: bool) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new()
	surface.set_corner_radius_all(88)
	surface.corner_detail = 16
	surface.bg_color = paper
	surface.border_color = edge
	surface.set_border_width_all(1)
	match state:
		&"focus":
			surface.draw_center = false
			surface.set_border_width_all(4)
			surface.border_color = Color("#268da8") if light else Color("#b2ebff")
		&"pressed":
			surface.bg_color = paper.darkened(0.085)
		&"disabled":
			surface.bg_color.a = 0.42
			surface.border_color.a = 0.28
		_:
			if state == &"hover":
				surface.bg_color = paper.lightened(0.09)
			surface.shadow_color = Color("#345784", 0.26) if light else Color(0, 0, 0, 0.32)
			surface.shadow_offset = Vector2(0, 8)
			surface.shadow_size = 18
	return surface


static func badge(fresh: bool) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#ed4a86") if fresh else Color("#485975", 0.96)
	surface.set_corner_radius_all(26 if fresh else 5)
	surface.corner_detail = 12
	if fresh:
		surface.content_margin_left = 9
		surface.content_margin_right = 9
	else:
		surface.corner_radius_top_right = 22
	surface.shadow_color = Color("#263953", 0.24)
	surface.shadow_size = 9
	surface.shadow_offset = Vector2(0, 4)
	return surface
