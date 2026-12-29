extends Control
## Reuses tiles for the visible rows plus one row in each direction.

signal card_pressed(card_id: String)

const Booster := preload("res://game/cards/openpack_booster.gd")
const Motion := preload("res://game/ui/components/collection_interaction.gd")
const SLOT_SHADER := preload("res://assets/vfx/pack_opening/openpack_album_slot.gdshader")
const ASPECT := 63.0 / 88.0
const GAP := 14.0
const COMPACT_GAP := 6.0
const COUNT_HEIGHT := 46.0
const DENSE_TILES_PER_FRAME := 18

var _cards: Array[Dictionary] = []
var _counts: Dictionary = {}
var _columns := 3
var _show_counts := true
var _pool: Array[Button] = []
var _active: Dictionary[int, Button] = {}
var _cell := Vector2.ZERO
var _stride := Vector2.ZERO
var _has_badges := false
var _visible_span := Vector2i.ZERO

# Catalog tiles share the same bevel, label settings and paper shadow across the pool.
var _well := ShaderMaterial.new()
var _numbers := LabelSettings.new()
var _clear := StyleBoxEmpty.new()
var _paper := StyleBoxFlat.new()
var _focus := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	resized.connect(_measure)
	theme_changed.connect(_refresh_catalog_skin, CONNECT_DEFERRED)


func configure(cards: Array[Dictionary], counts: Dictionary, columns: int, show_counts: bool) -> void:
	set_process(false)
	_cards = cards
	_counts = counts
	_columns = columns
	for index in _active.keys():
		_release(index)
	if _show_counts != show_counts:
		# Only the catalog has recessed slots. Never recycle its skin into Owned.
		for tile in _pool:
			tile.queue_free()
		_pool.clear()
	_show_counts = show_counts
	_refresh_catalog_skin()
	_measure()


func _refresh_catalog_skin() -> void:
	if _show_counts:
		return
	var light := get_theme_color(&"font_color", &"Label").get_luminance() < 0.40
	_well.shader = SLOT_SHADER
	_well.set_shader_parameter(&"well_color", Color("#e3edf5") if light else Color("#243648"))
	_well.set_shader_parameter(&"shadow_color", Color("#cddcea") if light else Color("#14212e"))
	_well.set_shader_parameter(&"rim_color", Color("#fbfcff") if light else Color("#405367"))
	_numbers.font = get_theme_font(&"font", &"PageTitle")
	_numbers.font_color = Color("#aabed9") if light else Color("#95adc4")
	_paper.bg_color = Color.TRANSPARENT
	_paper.shadow_color = Color("#385780", 0.22) if light else Color(0, 0, 0, 0.38)
	_focus.draw_center = false
	_focus.border_color = Color("#3a8592") if light else Color("#83bcc8")
	_focus.set_border_width_all(2)
	_focus.set_expand_margin_all(2.0)


func set_columns(columns: int) -> void:
	if _columns != columns:
		set_process(false)
		_columns = columns
		_measure()


func refresh(viewport_rect: Rect2) -> void:
	if _cards.is_empty() or _cell.y <= 0.0 or not is_visible_in_tree():
		return
	var stride := _stride.y
	var top := get_global_rect().position.y
	var first := maxi(0, (floori((viewport_rect.position.y - top) / stride) - 1) * _columns)
	var last := mini(_cards.size(), (ceili((viewport_rect.end.y - top) / stride) + 1) * _columns)
	for index in _active.keys():
		if index < first or index >= last:
			_release(index)
	_visible_span = Vector2i(first, last)
	if _columns > 5:
		set_process(first < last)
	else:
		_bind_visible(last - first + 1)


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or _bind_visible(DENSE_TILES_PER_FRAME):
		set_process(false)


func materialize_card(index: int) -> void:
	if index >= _visible_span.x and index < _visible_span.y and not _active.has(index):
		_bind(index)


func _bind_visible(limit: int) -> bool:
	var remaining := limit
	for index in range(_visible_span.x, _visible_span.y):
		if not _active.has(index):
			if remaining == 0:
				return false
			_bind(index)
			remaining -= 1
	return true


func focus_card(card_id: String) -> void:
	for tile: Button in _active.values():
		if tile.get_meta(&"card_id") == card_id and not tile.disabled:
			tile.grab_focus()
			return


func offset_for_card(index: int) -> float:
	@warning_ignore("integer_division")
	var row := index / _columns
	return row * _stride.y


func card_rect(index: int) -> Rect2:
	return Rect2(Vector2((index % _columns) * _stride.x, offset_for_card(index)), _cell)


func nearest_card(point: Vector2) -> int:
	if _cards.is_empty() or _stride.x <= 0.0 or _stride.y <= 0.0:
		return -1
	var column := clampi(floori((point.x + (_stride.x - _cell.x) * 0.5) / _stride.x), 0, _columns - 1)
	var row := maxi(0, floori((point.y + (_stride.y - _cell.y) * 0.5) / _stride.y))
	return mini(_cards.size() - 1, row * _columns + column)


func _measure() -> void:
	if size.x <= 0.0:
		return
	var gap := COMPACT_GAP if _columns > 5 else GAP
	if not _show_counts:
		# The shader adds a narrow rim on both sides of the measured gap.
		gap = maxf(3.0, roundf(size.x / _columns * 0.04))
	var width := maxf(1.0, floorf((size.x - gap * (_columns - 1)) / _columns))
	if not _show_counts:
		_numbers.font_size = maxi(1, roundi(width * 0.28))
		_paper.shadow_size = maxi(3, roundi(width * 0.085))
		_paper.shadow_offset = Vector2(width * 0.015, width * 0.03)
	_has_badges = _show_counts and _columns == 3
	_cell = Vector2(width, floorf(width / ASPECT))
	_stride = _cell + Vector2.ONE * gap
	var rows := ceili(float(_cards.size()) / _columns)
	custom_minimum_size.y = maxf(0.0, rows * _stride.y - gap)
	for index in _active.keys():
		_position_tile(_active[index], index)


func _bind(index: int) -> void:
	var button: Button = _pool.pop_back() if not _pool.is_empty() else _make_tile()
	var card := _cards[index]
	var id := str(card["id"])
	var owned := int(_counts.get(id, 0))
	var face := button.get_node("Face") as TextureRect
	var number := button.get_node("Number") as Label
	var count := button.get_node("Count") as Label
	button.set_meta(&"card_id", id)
	button.disabled = owned <= 0
	button.accessibility_name = str(card["name"]) if owned > 0 else "%03d" % int(card["series_number"])
	face.texture = Booster.load_card_face(card) if owned > 0 else null
	number.visible = owned <= 0
	if not _show_counts:
		(button.get_node("Recess") as ColorRect).visible = number.visible
	number.text = "%03d" % int(card.get("series_number", 0))
	count.text = str(owned) if owned > 0 else ""
	_position_tile(button, index)
	_active[index] = button
	button.show()


func _release(index: int) -> void:
	var button: Button = _active[index]
	_active.erase(index)
	button.hide()
	Motion.reset_press(button)
	(button.get_node("Face") as TextureRect).texture = null
	_pool.append(button)


func _position_tile(button: Button, index: int) -> void:
	var bounds := card_rect(index)
	button.position = bounds.position
	button.size = bounds.size
	var count := button.get_node("Count") as Label
	count.visible = _has_badges and not count.text.is_empty()
	if not _show_counts:
		return
	var number := button.get_node("Number") as Label
	if _columns > 5:
		number.add_theme_font_size_override(&"font_size", 23)
	else:
		number.remove_theme_font_size_override(&"font_size")


func _make_tile() -> Button:
	var button := Button.new()
	button.theme_type_variation = &"SampleButton"
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(button)
	if not _show_counts:
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			button.add_theme_stylebox_override(state, _paper)
		button.add_theme_stylebox_override(&"disabled", _clear)
		button.add_theme_stylebox_override(&"focus", _focus)
		var recess := ColorRect.new()
		recess.name = "Recess"
		recess.material = _well
		recess.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(recess)
		recess.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var face := TextureRect.new()
	face.name = "Face"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	button.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var number := _tile_label("Number")
	if not _show_counts:
		number.label_settings = _numbers
	button.add_child(number)
	number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var count := _tile_label("Count")
	button.add_child(count)
	count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	count.anchor_right = 0.46
	count.offset_top = -COUNT_HEIGHT
	count.offset_bottom = 0.0
	if _show_counts:
		count.add_theme_font_size_override(&"font_size", 34)
		count.add_theme_font_override(&"font", get_theme_font(&"font", &"PageTitle"))
		count.add_theme_color_override(&"font_color", Color.WHITE)
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("#4d5f79")
		plate.corner_radius_top_right = 32
		plate.corner_radius_bottom_left = 14
		plate.content_margin_right = 12
		plate.shadow_color = Color("#274871", 0.24)
		plate.shadow_size = 7
		count.add_theme_stylebox_override(&"normal", plate)
	button.pressed.connect(func() -> void: card_pressed.emit(str(button.get_meta(&"card_id"))))
	Motion.bind_press(button)
	return button


func _tile_label(node_name: String) -> Label:
	var value := Label.new()
	value.name = node_name
	value.theme_type_variation = &"SecondaryLabel"
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return value
