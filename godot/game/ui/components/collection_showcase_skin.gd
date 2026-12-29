extends RefCounted
## Shared surfaces for the saved items, picker and the two editors. Button
## captions are kept intact for accessibility when their visual is a symbol.

const FONT := preload("res://assets/ui/themes/openpack_theme.tres")
const ROLE := &"showcase_role"
const ICONS := ["back", "close", "help", "remove", "effect", "top", "pencil", "index"]
const RAINBOW := [Color("#cc89df"), Color("#8590fa"), Color("#58ccea"), Color("#51d4ae"),
	Color("#dbe635"), Color("#eaac4b"), Color("#e4848f"), Color("#cc89df")]

var light := true
var _cache := {}
var ink: Color
var paper: Color
var recess: Color
var outline: Color


func palette(day: bool) -> void:
	light = day
	ink = Color("#43546c") if light else Color("#e3f3ff")
	paper = Color("#edf5fb") if light else Color("#31465b")
	recess = Color("#e5eff9") if light else Color("#213448")
	outline = Color("#a9b9ce") if light else Color("#809fb7")
	_cache.clear()


static func box(color: Color, radius: int, depth := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_detail = 16
	style.set_corner_radius_all(radius)
	if depth > 0:
		style.shadow_size = depth
		style.shadow_color = Color("#355487", 0.28)
		style.shadow_offset = Vector2(depth * 0.24, depth * 0.47)
	return style


func _surface(role: String, state: String) -> StyleBox:
	var key := role + state
	if _cache.has(key):
		return _cache[key]
	var base := paper
	var radius := 80
	var depth := 28
	match role:
		"blank", "help", "text", "empty_well":
			base = Color.TRANSPARENT
			depth = 0
		"slot", "create":
			base = recess
			depth = 0
			radius = 12 if role == "slot" else 24
		"saved":
			radius = 36
			depth = 14
		"primary":
			base = Color("#52daf4") if light else Color("#138da8")
		"remove":
			base = Color("#fff2f5") if light else Color("#673b54")
		"effect", "lock":
			base = Color("#4b5d79", 0.95)
			depth = 12
	if state in ["pressed", "hover_pressed"]:
		base = base.darkened(0.06)
	elif state == "hover":
		base = base.lightened(0.045)
	elif state == "disabled" and role == "primary":
		base = Color("#a9bfdb") if light else Color("#405771")
	elif state == "disabled":
		base.a *= 0.60
	var style := box(base, radius, depth)
	if role in ["slot", "create"]:
		style.border_color = Color("#cbd9eb") if light else Color("#152537")
		style.border_width_top = 7
		style.border_width_left = 6
		style.shadow_color = Color(1, 1, 1, 0.85 if light else 0.10)
		style.shadow_size = 4
		style.shadow_offset = Vector2(4, 4)
	elif depth > 0:
		style.border_width_top = 2
		style.border_color = Color(1, 1, 1, 0.53 if light else 0.18)
		if role == "primary" and state != "disabled":
			style.shadow_color = Color("#15a5db", 0.38)
	if state == "focus":
		style = box(Color.TRANSPARENT, mini(radius, 30) if role in ["blank", "text", "empty_well"] else radius)
		style.draw_center = false
		style.set_border_width_all(4)
		style.border_color = Color("#54cbd8", 0.68)
	_cache[key] = style
	return style


func apply(root: Control) -> void:
	for node: Control in root.find_children("*", "Control", true, false):
		if not node.has_meta(ROLE):
			continue
		var role: String = node.get_meta(ROLE)
		if node is Button:
			style_button(node, role)
		elif node is LineEdit:
			field(node)
		elif node is PanelContainer:
			var surface := box(paper, 42 if role == "sheet" else 31, 28)
			surface.corner_radius_bottom_left = 0 if role == "sheet" else 31
			surface.corner_radius_bottom_right = surface.corner_radius_bottom_left
			node.add_theme_stylebox_override(&"panel", surface)
		elif node is Label:
			node.add_theme_color_override(&"font_color", ink)


func style_button(button: Button, role: String) -> void:
	button.set_meta(ROLE, role)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var icon := role in ICONS
	if icon:
		if button.accessibility_name.is_empty():
			button.accessibility_name = button.text
		var draw := _draw_symbol.bind(button)
		if not button.draw.is_connected(draw):
			button.draw.connect(draw)
	var face := ink
	if role in ["primary", "effect", "lock"]:
		face = Color.WHITE
	elif role in ["slot", "create"]:
		face = outline
	elif role == "empty_well":
		face = Color("#899ab4")
	elif role == "remove":
		face = Color("#b44a65") if light else Color("#ffd5e2")
	var font_size := 35
	match role:
		"primary", "action":
			font_size = 44
		"slot", "create":
			font_size = 104
		"empty_well":
			font_size = 125
		"counter":
			font_size = 40
	button.add_theme_font_override(&"font", FONT.get_font(&"font", &"Button"))
	button.add_theme_font_size_override(&"font_size", 1 if icon else font_size)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var key := "font_color" if state == "normal" else "font_%s_color" % state
		var tint := Color(face, 0.72) if state == "disabled" else face
		button.add_theme_color_override(key, Color.TRANSPARENT if icon else tint)
		button.add_theme_stylebox_override(state, _surface(role, state))
	button.queue_redraw()


func field(edit: LineEdit) -> void:
	edit.set_meta(ROLE, "field")
	var surface := box(recess, 58)
	surface.border_width_top = 6
	surface.border_width_left = 5
	surface.border_color = Color("#cfdded") if light else Color("#1a2b3f")
	surface.content_margin_left = 32
	surface.content_margin_right = 32
	edit.add_theme_stylebox_override(&"normal", surface)
	edit.add_theme_stylebox_override(&"focus", _surface("action", "focus"))
	edit.add_theme_color_override(&"font_color", ink)
	edit.add_theme_color_override(&"caret_color", ink)
	edit.add_theme_color_override(&"font_placeholder_color", Color(ink, 0.66))


func _draw_symbol(button: Button) -> void:
	var role: String = button.get_meta(ROLE)
	var tint := ink
	var k := minf(button.size.x, button.size.y) * 0.01
	button.draw_set_transform(button.size * 0.5, 0, Vector2.ONE * k)
	match role:
		"back":
			button.draw_arc(Vector2(5, -5), 16, -PI / 2, PI / 2, 24, tint, 4.4, true)
			button.draw_line(Vector2(5, -21), Vector2(-3, -21), tint, 4.4, true)
			button.draw_line(Vector2(5, 11), Vector2(-24, 11), tint, 4.4, true)
			_path(button, [Vector2(-10, -3), Vector2(-24, 11), Vector2(-10, 25)], tint)
		"close", "remove":
			tint = Color("#cc6780") if role == "remove" else tint
			button.draw_line(Vector2(-19, 19), Vector2(19, -19), tint, 4.3, true)
			button.draw_line(Vector2(-19, -19), Vector2(19, 19), tint, 4.3, true)
		"help":
			button.draw_circle(Vector2.ZERO, 34, Color(tint, 0.65), false, 5, true)
			button.draw_arc(Vector2(0, -8), 9, PI, TAU + 1.25, 24, tint, 5, true)
			button.draw_line(Vector2(3, 0), Vector2(0, 9), tint, 5, true)
			button.draw_circle(Vector2(0, 18), 3, tint, true, -1, true)
		"effect":
			_path(button, [Vector2(-19,-13),Vector2(-19,12)], Color.WHITE)
			_path(button, [Vector2(-31,0),Vector2(-7,0)], Color.WHITE)
			_path(button, [Vector2(27,6),Vector2(27,-28),Vector2(1,-28),Vector2(1,19),Vector2(13,19)], Color.WHITE)
			button.draw_line(Vector2(10,-15),Vector2(21,-15),Color.WHITE,3,true)
			button.draw_line(Vector2(23,12),Vector2(23,28),Color.WHITE,3,true)
			button.draw_line(Vector2(15,20),Vector2(31,20),Color.WHITE,3,true)
		"top":
			_path(button, [Vector2(-18,1), Vector2(0,-19), Vector2(18,1)], tint)
			button.draw_line(Vector2(0,-16), Vector2(0,23), tint, 4, true)
		"pencil":
			_path(button,[Vector2(-21,22), Vector2(-18,9), Vector2(12,-21), Vector2(21,-12),
				Vector2(-9,19), Vector2(-21,22)],tint)
		"index":
			_path(button,[Vector2(-24,18), Vector2(-24,-17), Vector2(24,-17), Vector2(24,18),
				Vector2(-24,18)],tint)
			_path(button,[Vector2(-13,-18), Vector2(-10,-25),Vector2(10,-25),Vector2(13,-18)],tint)
			button.draw_circle(Vector2(0,0),10,tint,false,4,true)


func _path(button: Button, points: PackedVector2Array, tint: Color) -> void:
	button.draw_polyline(points, tint, 4.0, true)
