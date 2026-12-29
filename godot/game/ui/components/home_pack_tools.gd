extends Control
## The five home shortcuts share the reference strip's coordinate system. The meter
## reports the collection, never a countdown or spendable currency.

signal action_requested(action: String)

const Motion := preload("res://game/ui/components/collection_interaction.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const FACE := preload("res://assets/ui/themes/openpack_theme.tres")
# Rasterize the small vector sheet once at double resolution. Its symbols use the
# collection's star, with separate monochrome paths for the background controls.
const ICONS := """<svg xmlns="http://www.w3.org/2000/svg" width="472" height="104">
<defs>
 <linearGradient id="foil" x2="1" y2=".35">
  <stop stop-color="#a6c2eb"/><stop offset=".36" stop-color="#effcff"/>
  <stop offset=".65" stop-color="#c3d0f9"/><stop offset="1" stop-color="#9ab3de"/>
 </linearGradient>
 <linearGradient id="gold" x2=".32" y2="1">
  <stop stop-color="#fffec8"/><stop offset=".46" stop-color="#ffec4b"/>
  <stop offset=".77" stop-color="#ffd525"/><stop offset="1" stop-color="#ffa328"/>
 </linearGradient>
 <linearGradient id="glass" x2=".95" y2=".42">
  <stop stop-color="#5b9cde"/><stop offset=".21" stop-color="#9ffaff"/>
  <stop offset=".5" stop-color="#6994f4"/><stop offset=".74" stop-color="#8f6bf0"/>
  <stop offset="1" stop-color="#e7a8ff"/>
 </linearGradient>
</defs>
<g transform="rotate(4 48 48)">
 <path d="M18 28H78V41a7 7 0 0 0 0 14V68H18V55a7 7 0 0 0 0-14Z"
  fill="url(#foil)" stroke="#8aa5cc" stroke-width="2"/>
 <path d="M22 32H74M22 64H74M66 32V64" stroke="#f3fbff" stroke-dasharray="4 2" stroke-width="2"/>
 <circle cx="46" cy="48" r="15" fill="#bad6ef" stroke="#7898cc" stroke-width="1.5"/>
 <path d="M46 34l4 9 10 1-7 7 1 9-8-4-9 4 2-9-7-7 10-1Z" fill="url(#gold)" stroke="#fffac4"/>
</g>
<g transform="translate(96 0)">
 <path d="M32 6Q35 6 41 21L58 24Q62 25 59 29L47 41L49 56Q49 61 43 58L32 52L18 58Q13 60 14 54L17 40L5 29Q1 25 7 24L23 21Q30 6 32 6Z"
  fill="#8b76a9" opacity=".34"/>
 <path d="M32 4Q35 4 41 18L58 21Q62 22 59 26L47 38L49 53Q49 58 43 55L32 49L18 55Q13 57 14 51L17 37L5 26Q1 22 7 21L23 18Q30 4 32 4Z"
  fill="url(#gold)" stroke="#ffe989" stroke-width="1.7"/>
 <path d="M10 24L24 21L31 9L32 31Z" fill="#fffcca" opacity=".66"/>
 <path d="M32 31L45 38L46 51L32 45L18 51Z" fill="#ffb52f" opacity=".42"/>
 <path d="M18 32Q26 34 34 27" stroke="#fffde2" stroke-width="3" stroke-linecap="round" fill="none"/>
</g>
<g transform="translate(204 52) rotate(26)">
 <path d="M-25-33C-24-7 -6-10 -5 0C-5 9 -25 9 -25 33Q0 41 25 33C25 10 5 9 5 0C5-9 24-8 25-33Q0-39 -25-33Z"
  fill="url(#glass)" stroke="#8b9ee2" stroke-width="2"/>
 <ellipse cy="-33" rx="25" ry="6" fill="#c4f7ff" stroke="url(#glass)" stroke-width="3"/>
 <path d="M-17-21Q-7-18 17-22L1-4V19Q10 20 18 30Q0 34 -18 30Q-11 22 -1 19V-4Z" fill="#8652d9" opacity=".86"/>
 <path d="M-19-27Q-18-17 -10-12M-19 29Q-17 19 -10 16M-17 34Q-6 37 8 34"
  stroke="#f2fcff" stroke-width="3.5" stroke-linecap="round" fill="none" opacity=".9"/>
</g>
<g fill="none" stroke="white" stroke-width="6" stroke-linecap="round" stroke-linejoin="round">
 <circle cx="308" cy="44" r="38"/>
 <path d="M298 34C298 21 318 20 318 33C318 42 308 41 308 53"/>
 <circle cx="308" cy="64" r="3.6" fill="white" stroke="none"/>
 <path d="M366 9H426V81L396 69L366 81Z"/>
 <path d="M396 22L402 34L415 36L406 46L408 59L396 53L384 59L386 46L377 36L390 34Z" fill="white" stroke-width="1"/>
 <circle cx="455" cy="15" r="12.5" stroke-width="2"/>
 <path d="M455 8V15H462" stroke-width="2"/>
</g>
</svg>"""

const STRIP := Vector2(704, 280)
const ACTIONS := {
	"ticket": ["HomeTicket", Rect2(0, 9, 118, 142)],
	"meter": ["HomeCatalogShortcut", Rect2(118, 9, 334, 142)],
	"hourglass": ["HomeHourglass", Rect2(452, 9, 118, 142)],
	"help": ["HomeHelp", Rect2(570, 9, 134, 142)],
	"bookmark": ["HomeCollection", Rect2(555, 151, 149, 129)],
}

var _buttons: Dictionary[String, Button] = {}
var _icons: Texture2D
var _registered := 0
var _fraction := 0.0
var _lifetime := ""
var _ink: Color
var _tile: StyleBoxFlat
var _hourglass: StyleBoxFlat
var _well: StyleBoxFlat
var _fill: StyleBoxFlat
var _tag: StyleBoxFlat
var _counter: StyleBoxFlat
var _focus := StyleBoxFlat.new()


func _init() -> void:
	size = STRIP
	mouse_filter = MOUSE_FILTER_IGNORE
	_focus.draw_center = false
	_focus.set_corner_radius_all(30)
	_focus.set_border_width_all(4)
	var blank := StyleBoxEmpty.new()
	for action: String in ACTIONS:
		var button := Button.new()
		button.name = ACTIONS[action][0]
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			button.add_theme_stylebox_override(state, blank)
		button.add_theme_stylebox_override(&"focus", _focus)
		button.draw.connect(_draw_tool.bind(action))
		button.pressed.connect(action_requested.emit.bind(action))
		add_child(button)
		button.owner = self
		_buttons[action] = button
	resized.connect(_fit)
	_fit()
	set_light_theme(true)
	configure(0, 0, 0)


func _ready() -> void:
	var atlas := Image.new()
	if atlas.load_svg_from_string(ICONS, 2.0) == OK:
		atlas.fix_alpha_edges()
		atlas.generate_mipmaps()
		_icons = ImageTexture.create_from_image(atlas)
	for button: Button in _buttons.values():
		Motion.bind_reference_press(button)


func button_for(action: String) -> Button:
	return _buttons.get(action)


func _fit() -> void:
	var unit := minf(size.x / STRIP.x, size.y / STRIP.y)
	var origin := Vector2(size.x - STRIP.x * unit, 0.0)
	for action: String in _buttons:
		var rect: Rect2 = ACTIONS[action][1]
		var button := button_for(action)
		button.size = rect.size
		button.scale = Vector2.ONE * unit
		button.position = origin + rect.position * unit


func configure(registered: int, capacity: int, lifetime: int) -> void:
	_registered = maxi(registered, 0)
	_fraction = clampf(float(_registered) / capacity, 0.0, 1.0) if capacity > 0 else 0.0
	var format := TextCatalog.get_ui_text(&"openpack.album.lifetime_count")
	_lifetime = format % maxi(0, lifetime) if format.contains("%d") else format
	button_for("meter").queue_redraw()
	button_for("hourglass").queue_redraw()


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(radius)
	box.corner_detail = 18
	box.bg_color = color
	return box


func set_light_theme(light: bool) -> void:
	_ink = Color("#432f58", 0.55) if light else Color("#edf7ff", 0.91)
	_focus.border_color = Color("#347b9f") if light else Color("#88e8fa")
	_tile = _box(Color("#f2f7fb") if light else Color("#354959"), 46)
	_tile.border_color = Color("#c8d9e9") if light else Color("#587087")
	_tile.set_border_width_all(5)
	_tile.shadow_color = Color("#283d74", 0.26) if light else Color(0, 0, 0, 0.33)
	_tile.shadow_offset = Vector2(7, 11)
	_tile.shadow_size = 32
	_hourglass = _tile.duplicate() as StyleBoxFlat
	_hourglass.set_corner_radius_all(18)
	_hourglass.set_border_width_all(2)
	_hourglass.shadow_size = 25
	_well = _box(Color("#e7eff6") if light else Color("#23374a"), 20)
	_well.border_color = Color("#d3e1eb") if light else Color("#1b2a3c")
	_well.border_width_top = 7
	_well.border_width_left = 3
	_well.shadow_color = Color(1, 1, 1, 0.69 if light else 0.16)
	_well.shadow_offset = Vector2(0, 3)
	_well.shadow_size = 3
	_fill = _box(Color("#21d6c4"), 17)
	_fill.border_width_top = 4
	_fill.border_color = Color("#78eddd")
	_tag = _box(Color("#7d8ca4") if light else Color("#526a82"), 22)
	_tag.shadow_color = Color("#293f62", 0.22)
	_tag.shadow_offset = Vector2(2, 4)
	_tag.shadow_size = 8
	_counter = _box(Color("#c5d6eb", 0.88) if light else Color("#9ebbd4", 0.95), 18)
	_counter.corner_radius_top_right = 0
	_counter.corner_radius_bottom_left = 0
	for button: Button in _buttons.values():
		button.queue_redraw()


func _draw_tool(action: String) -> void:
	var button := button_for(action)
	var rect: Rect2 = ACTIONS[action][1]
	button.draw_set_transform(-rect.position)
	match action:
		"ticket":
			button.draw_style_box(_tile, Rect2(19, 34, 92, 92))
			_icon(button, Rect2(0, 0, 96, 96), Rect2(17, 32, 96, 96))
		"meter":
			_draw_meter(button)
		"hourglass":
			_draw_hourglass(button)
		"help":
			_icon(button, Rect2(264, 0, 88, 88), Rect2(582, 36, 88, 88), _ink)
		"bookmark":
			_icon(button, Rect2(352, 0, 88, 88), Rect2(582, 177, 88, 88), _ink)


func _draw_meter(button: Button) -> void:
	button.draw_style_box(_tile, Rect2(124, 34, 320, 90))
	button.draw_style_box(_well, Rect2(147, 60, 269, 37))
	var end := 151.0 + _fraction * 247.0
	if _fraction > 0.0:
		button.draw_style_box(_fill, Rect2(151, 64, end - 135.0, 32))
	_icon(button, Rect2(96, 0, 64, 64), Rect2(end - 32, 41, 64, 64))
	var font := FACE.get_font(&"font", &"Button")
	var length := minf(font.get_string_size(_lifetime, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x, 216)
	var width := clampf(length + 73, 164, 286)
	button.draw_style_box(_tag, Rect2(280 - width * 0.5, 105, width, 40))
	var left := 280 - (length + 34) * 0.5
	_icon(button, Rect2(440, 0, 30, 30), Rect2(left, 110, 30, 30))
	_number(button, _lifetime, font, Vector2(297, 125), 27, length, Color("#f2f8ff"))


func _draw_hourglass(button: Button) -> void:
	button.draw_style_box(_hourglass, Rect2(464, 28, 104, 104))
	button.draw_colored_polygon(PackedVector2Array([Vector2(465, 66), Vector2(451, 80), Vector2(465, 94)]), _hourglass.bg_color)
	_icon(button, Rect2(160, 0, 104, 104), Rect2(464, 28, 104, 104))
	_icon(button, Rect2(96, 0, 64, 64), Rect2(496, 15, 47, 47))
	button.draw_style_box(_counter, Rect2(496, 95, 72, 37))
	_number(button, str(_registered), FACE.get_font(&"font", &"OpenPackTitle"),
		Vector2(533, 113), 30, 63, Color("#293b50"))


func _number(button: Button, text: String, font: Font, center: Vector2, height: int, width: float, color: Color) -> void:
	var measured := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	var font_size := clampi(floori(height * width / maxf(1, measured)), 10, height)
	var origin := center + Vector2(-width * 0.5, (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	button.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


func _icon(button: Button, source: Rect2, target: Rect2, tint := Color.WHITE) -> void:
	if _icons != null:
		button.draw_texture_rect_region(_icons, target, Rect2(source.position * 2, source.size * 2), tint)
