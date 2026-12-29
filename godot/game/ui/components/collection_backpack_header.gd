extends VBoxContainer
## The pinned row shares the same scroll coordinates as the card groups.

const Shortcuts := preload("res://game/ui/components/collection_shortcut_icons.gd")
const SYMBOLS := preload("res://assets/ui/atlases/ccg_control_symbols.png")
const HEADER_HEIGHT := 218.0
const TOOL_HEIGHT := 352.0
const SLOTS_HEIGHT := 185.0
const PINNED_HEIGHT := 120.0
const LINE := [Color("#58c8c3"), Color("#bbd72f"), Color("#eea951"), Color("#e991ac"),
	Color("#bb8eea"), Color("#78aaf2")]

@onready var _header: Control = $Header
@onready var _toolbar: Control = $Toolbar
@onready var _keys: HBoxContainer = %BackpackShortcuts
@onready var _tools: Control = $Toolbar/Tools
@onready var _mode: CheckButton = %CatalogMode
@onready var _all: CheckButton = %ShowSlots
@onready var _count: Button = %CollectionProgressButton
@onready var _search: Button = %BackpackSearch
@onready var _help: Button = %BackpackHelp
@onready var _scroll: ScrollContainer = %BackpackScroll
@onready var _spacer: Control = $Browsing/BackpackScroll/Content/HeaderSpace

var _catalog := false
var _filtered := false
var _scale := 1.0
var _paper := Color("#ecf4fa")
var _ink := Color("#48596d")
var _faint := Color("#8ba2b8")
var _light := true
var _panel: StyleBoxFlat
var _chip: StyleBoxFlat
var _thumb: StyleBoxFlat
var _icons := Shortcuts.new()
var _configured := false


func configure() -> void:
	_configured = true
	for button in [_mode, _search, _help, _count]:
		_use_symbol(button)
	_help.draw.connect(_draw_help)
	_search.draw.connect(_draw_search)
	_count.draw.connect(_draw_count)
	for toggle in [_mode, _all]:
		toggle.draw.connect(_draw_toggle.bind(toggle))
		toggle.toggled.connect(_toggle_changed.bind(toggle))
	for button: Button in _keys.get_children():
		button.draw.connect(_draw_shortcut.bind(button, button.get_index()))
		button.clip_text = true
	_scroll.get_v_scroll_bar().value_changed.connect(_fold)
	resized.connect(_fit)
	_toolbar.resized.connect(queue_redraw)
	_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _configured:
		_fit.call_deferred()


func _use_symbol(control: Button) -> void:
	if not control.text.is_empty():
		control.accessibility_name = control.text
		control.tooltip_text = control.text
		control.text = ""


func refresh(catalog: bool, filtered: bool) -> void:
	_catalog = catalog
	_filtered = filtered
	_use_symbol(_search)
	$SlotsRow.visible = catalog
	_all.visible = catalog
	_count.tooltip_text = "%s · %s" % [_count.accessibility_name, %LifetimeProgressLabel.text]
	_count.accessibility_description = %LifetimeProgressLabel.text
	# Keep the native CheckButton semantics, but animate the two knobs independently.
	for toggle in [_mode, _all]:
		toggle.add_theme_color_override(&"button_checked_color", Color.TRANSPARENT)
		toggle.add_theme_color_override(&"button_unchecked_color", Color.TRANSPARENT)
		if not toggle.has_meta(&"thumb_tween"):
			toggle.set_meta(&"thumb_at", float(toggle.button_pressed))
	_fit()


func _box(base: Color, radius: float, depth: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = base
	box.set_corner_radius_all(roundi(radius * _scale))
	for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(edge, 0.0)
	box.set_border_width_all(maxi(1, roundi(2.0 * _scale)))
	box.border_color = Color(1, 1, 1, 0.55 if _light else 0.11)
	box.shadow_color = Color(0.16, 0.29, 0.51, 0.23) if _light else Color(0, 0, 0, 0.22)
	box.shadow_size = roundi(depth * _scale)
	box.shadow_offset = Vector2(6, 12) * _scale if depth > 0.0 else Vector2.ZERO
	return box


func _surface(button: Button, box: StyleBoxFlat) -> void:
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, box)
	for color in [&"font_color", &"font_focus_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(color, _ink)


func _fit() -> void:
	if not _configured:
		return
	_scale = clampf(minf(size.x / 1000.0, size.y / 2108.0), 0.56, 1.08)
	_light = get_theme_color(&"font_color", &"Label").get_luminance() < 0.4
	_paper = Color("#ecf4fa") if _light else Color("#243648")
	_ink = Color("#46596f") if _light else Color("#deebf9")
	_faint = Color("#8ca3bb") if _light else Color("#94aec9")
	_panel = _box(_paper, 44.0, 31.0)
	_chip = _box(_paper, 36.0, 5.0)
	_chip.shadow_offset = Vector2(-3, -4) * _scale
	_thumb = _box(Color("#edf5fb"), 48.0, 22.0)
	var empty := _box(Color.TRANSPARENT, 24.0, 0.0)
	empty.set_border_width_all(0)
	for button in [_count, _search, _help, _mode]:
		_surface(button, empty)
	var key_surface := _box(_paper, 22.0, 22.0)
	key_surface.corner_radius_top_left = roundi(46.0 * _scale)
	key_surface.corner_radius_bottom_right = roundi(46.0 * _scale)
	key_surface.content_margin_top = 86.0 * _scale
	key_surface.shadow_offset = Vector2(8, 11) * _scale
	key_surface.shadow_color.a = 0.16 if _light else 0.22
	_keys.add_theme_constant_override(&"separation", roundi(0.036 * size.x))
	_keys.offset_top = -295.0 * _scale
	_keys.offset_bottom = -153.0 * _scale
	for key: Button in _keys.get_children():
		key.custom_minimum_size.y = 142.0 * _scale
		key.add_theme_font_size_override(&"font_size", roundi(26.0 * _scale))
		_surface(key, key_surface)
		key.queue_redraw()
	var slot_box := _box(_paper, 56.0, 25.0)
	_surface(_all, slot_box)
	_all.offset_top = 35.0 * _scale
	_all.offset_bottom = 139.0 * _scale
	var blank := AtlasTexture.new()
	blank.atlas = SYMBOLS
	blank.region = Rect2(0, 0, 151.0 * _scale, 1.0)
	for toggle in [_mode, _all]:
		for state in [&"checked", &"unchecked"]:
			toggle.add_theme_icon_override(state, blank)
	_all.add_theme_constant_override(&"h_separation", roundi(36.0 * _scale))
	_all.add_theme_font_size_override(&"font_size", roundi(33.0 * _scale))
	_tools.offset_top = -PINNED_HEIGHT * _scale
	%BackpackTitle.offset_top = -HEADER_HEIGHT * _scale
	%BackpackTitle.offset_bottom = -76.0 * _scale
	%BackpackTitle.add_theme_font_size_override(&"font_size", roundi(52.0 * _scale))
	%BackpackTitle.add_theme_color_override(&"font_color", Color("#252c37") if _light else _ink)
	_help.offset_left = -100.0 * _scale
	_help.offset_top = -198.0 * _scale
	_help.offset_bottom = -96.0 * _scale
	%OwnedTotal.offset_left = 80.0 * _scale
	%OwnedTotal.add_theme_font_size_override(&"font_size", roundi(36.0 * _scale))
	%OwnedTotal.add_theme_font_override(&"font", get_theme_font(&"font", &"PageTitle"))
	%OwnedTotal.add_theme_color_override(&"font_color", _ink)
	for button in [_count, _mode, _all, _help, _search]:
		button.queue_redraw()
	_fold(_scroll.scroll_vertical)


func _fold(value: float) -> void:
	# Compensate every pixel removed from the header inside the scroll content.
	# This keeps the scroll range, pinch anchor and row restoration stable.
	var t := clampf(value / ((615.0 if _catalog else 490.0) * _scale), 0.0, 1.0)
	var header := roundf(lerpf(HEADER_HEIGHT, 12.0, t) * _scale)
	var tools := roundf(lerpf(TOOL_HEIGHT, PINNED_HEIGHT, t) * _scale)
	var slots := roundf(lerpf(SLOTS_HEIGHT, 12.0, t) * _scale)
	_header.custom_minimum_size.y = header
	_toolbar.custom_minimum_size.y = tools
	$SlotsRow.custom_minimum_size.y = slots
	_spacer.custom_minimum_size.y = maxf(0.0, roundf((HEADER_HEIGHT + TOOL_HEIGHT + SLOTS_HEIGHT) * _scale)
		- header - tools - slots) if _catalog else maxf(0.0, roundf((HEADER_HEIGHT + TOOL_HEIGHT + 56.0) * _scale) - header - tools)
	_keys.modulate.a = clampf((0.89 - t) * 3.0, 0.0, 1.0)
	_keys.visible = _keys.modulate.a > 0.0
	_all.modulate.a = clampf(1.0 - t * 3.3, 0.0, 1.0)
	_all.visible = _catalog and _all.modulate.a > 0.0
	_header.modulate.a = clampf((0.58 - t) * 5.0, 0.0, 1.0)
	_help.visible = _header.modulate.a > 0.0
	queue_redraw()


func _draw() -> void:
	if _panel == null:
		return
	var x := _toolbar.position.x
	var y := _header.custom_minimum_size.y
	var w := _toolbar.size.x
	if w < 100.0:
		return
	var h := _toolbar.custom_minimum_size.y
	var band := maxf(0.0, y - 66.0 * _scale)
	var extent := get_viewport_rect().size.x
	var left := -global_position.x
	for i in LINE.size() - 1:
		var a := left + extent * i / (LINE.size() - 1)
		var b := left + extent * (i + 1) / (LINE.size() - 1)
		draw_polygon([Vector2(a, band), Vector2(b, band), Vector2(b, band + 7), Vector2(a, band + 7)],
			[LINE[i], LINE[i + 1], LINE[i + 1], LINE[i]])
	draw_style_box(_panel, Rect2(x, y, w, h))
	if h > PINNED_HEIGHT * _scale + 8:
		var r := minf(44.0 * _scale, (h - PINNED_HEIGHT * _scale) * 0.5)
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var start := Color("#dfddee") if _light else Color("#403d60")
		var end := Color("#c2d6e9") if _light else Color("#29455f")
		for side in 2:
			for step in 9:
				var angle := PI + (side + step / 8.0) * PI * 0.5
				var center := Vector2(r if side == 0 else w - r, y + r)
				var p := center + Vector2.from_angle(angle) * (r - 2.0)
				points.append(p)
				colors.append(start.lerp(end, p.x / maxf(w, 1.0)))
		var diagonal := (h - PINNED_HEIGHT * _scale) * 0.21
		if diagonal > r + 0.25:
			points.append(Vector2(w - 2, y + diagonal))
			colors.append(end)
		points.append(Vector2(2, y + h - PINNED_HEIGHT * _scale))
		colors.append(start)
		draw_polygon(points, colors)
	var row_y := y + h - PINNED_HEIGHT * _scale
	draw_line(Vector2(w * 0.844, row_y + 20 * _scale), Vector2(w * 0.844, y + h - 20 * _scale),
		Color(_faint, 0.48), 2.0, true)


func _toggle_changed(enabled: bool, toggle: CheckButton) -> void:
	var start := float(not enabled)
	if toggle.has_meta(&"thumb_tween"):
		start = float(toggle.get_meta(&"thumb_at"))
		(toggle.get_meta(&"thumb_tween") as Tween).kill()
	toggle.set_meta(&"thumb_at", start)
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	toggle.set_meta(&"thumb_tween", tween)
	tween.tween_method(func(t: float) -> void:
		toggle.set_meta(&"thumb_at", t)
		toggle.queue_redraw()
	, start, float(enabled), 0.14)
	tween.tween_callback(toggle.remove_meta.bind(&"thumb_tween"))


func _draw_toggle(toggle: CheckButton) -> void:
	var pos := float(toggle.get_meta(&"thumb_at", float(toggle.button_pressed)))
	var k := _scale
	var left := toggle.size.x - 179 * k
	var y := toggle.size.y * 0.5
	var color := Color("#c8d7e4" if _light else "#52677d").lerp(Color("#04c5b5"), pos)
	var a := Vector2(left + 39 * k, y)
	var b := Vector2(left + 130 * k, y)
	if pos > 0.0:
		var glow := Color(color, 0.11 * pos)
		toggle.draw_line(a, b, glow, 88 * k, true)
		toggle.draw_circle(a, 44 * k, glow, true, -1.0, true)
		toggle.draw_circle(b, 44 * k, glow, true, -1.0, true)
	toggle.draw_line(a, b, color, 76 * k, true)
	toggle.draw_circle(a, 38 * k, color, true, -1.0, true)
	toggle.draw_circle(b, 38 * k, color, true, -1.0, true)
	toggle.draw_style_box(_thumb, Rect2(a.lerp(b, pos) - Vector2.ONE * 41 * k, Vector2.ONE * 82 * k))
	if toggle == _mode:
		var center := Vector2(left - 55 * k, y)
		toggle.draw_texture_rect_region(SYMBOLS, Rect2(center - Vector2.ONE * 41 * k, Vector2.ONE * 82 * k),
			Rect2(64, 0, 64, 64), _ink)


func _draw_help() -> void:
	var p := _help.size * 0.5
	_help.draw_arc(p, 35 * _scale, 0, TAU, 48, _faint, 5.0 * _scale, true)
	_help.draw_string(_help.get_theme_font(&"font"), p + Vector2(-30, 20) * _scale, "?", HORIZONTAL_ALIGNMENT_CENTER,
		60.0 * _scale, roundi(58.0 * _scale), _faint)


func _draw_search() -> void:
	var p := _search.size * 0.5 + Vector2(-6, -6) * _scale
	_search.draw_arc(p, 23 * _scale, 0, TAU, 40, _ink, 5.0 * _scale, true)
	_search.draw_line(p + Vector2(15, 15) * _scale, p + Vector2(34, 34) * _scale, _ink, 5.0 * _scale, true)
	if _filtered:
		_search.draw_circle(p + Vector2(26, -22) * _scale, 10 * _scale, Color("#e36388"), true, -1.0, true)


func _draw_count() -> void:
	var y := _count.size.y * 0.5
	var w: float = %OwnedTotal.get_theme_font(&"font").get_string_size(%OwnedTotal.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		%OwnedTotal.get_theme_font_size(&"font_size")).x + 102.0 * _scale
	_count.draw_style_box(_chip, Rect2(8 * _scale, y - 31 * _scale, minf(_count.size.x, w), 62 * _scale))
	_count.draw_texture_rect_region(SYMBOLS, Rect2(17 * _scale, y - 32 * _scale, 64 * _scale, 64 * _scale),
		Rect2(0, 0, 64, 64), _ink)


func _draw_shortcut(button: Button, which: int) -> void:
	var unit := minf(_scale * 0.91, button.size.x / 194.0)
	var origin := Vector2(button.size.x * 0.5 - 50.0 * unit, -5.0 * unit)
	button.draw_set_transform(origin, 0.0, Vector2.ONE * unit)
	# The paper follows the raised top of each symbol above the button's rim.
	var cap := PackedVector2Array([Vector2(-3, 8), Vector2(12, -3), Vector2(20, -7),
		Vector2(30, -8), Vector2(75, -6), Vector2(88, -3), Vector2(98, 8)])
	if which == 3:
		button.draw_circle(Vector2(73, 28), 35, _paper, true, -1, true)
	else:
		button.draw_colored_polygon(cap, _paper)
	button.draw_texture_rect(_icons.icon(which, _light), Rect2(0, 0, 100, 100), false)
	button.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
