extends Control

signal continue_requested

const PackControls := preload("res://game/ui/components/pack_controls.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const OpenPackTheme := preload("res://assets/ui/themes/openpack_theme.tres")
const LightTheme := preload("res://assets/ui/themes/ccg_theme_light.tres")
const DarkTheme := preload("res://assets/ui/themes/ccg_theme.tres")

const CARD_ASPECT := 63.0 / 88.0
const CARDS_PER_ROW := 3
const TILE_WIDTH := 294.0
const HORIZONTAL_GAP := 34
const ROW_GAP := 23
const TITLE_FONT_SIZE := 52
const BADGE_FONT_SIZE := 32

@onready var _insets: MarginContainer = %Insets
@onready var _title: Label = %Title
@onready var _scroll: ScrollContainer = %ResultsScroll
@onready var _packs: VBoxContainer = %PackResults
@onready var _continue_button: Button = %Continue

var _rows: Array[HBoxContainer] = []
var _tiles: Array[Control] = []
var _count_surface: StyleBoxFlat
var _new_surface: StyleBoxFlat


func _ready() -> void:
	_title.add_theme_font_override(&"font", OpenPackTheme.get_font(&"font", &"OpenPackTitle"))
	_continue_button.add_theme_font_override(&"font", OpenPackTheme.get_font(&"font", &"Button"))
	_continue_button.pressed.connect(_continue_once)
	Interaction.bind_reference_press(_continue_button)
	_count_surface = PackControls.badge(false)
	_new_surface = PackControls.badge(true)
	resized.connect(_reflow)
	_scroll.resized.connect(_reflow_tiles)
	reset()


func present(packs: Array, previously_owned: Dictionary) -> void:
	reset()
	_title.text = TextCatalog.get_ui_text(&"openpack.batch.results")
	_continue_button.text = TextCatalog.get_ui_text(&"openpack.batch.continue")
	var pack_title := TextCatalog.get_ui_text(&"openpack.batch.index")
	var counts := previously_owned.duplicate()
	for pack_index in packs.size():
		var pack: Variant = packs[pack_index]
		if pack is Array and not pack.is_empty():
			_add_pack(pack, pack_index, pack_title, counts)
	if _tiles.is_empty():
		return
	_continue_button.disabled = false
	show()
	_reflow()
	_finish_presentation.call_deferred()


func reset() -> void:
	hide()
	_continue_button.disabled = true
	_scroll.scroll_vertical = 0
	_rows.clear()
	_tiles.clear()
	for child in _packs.get_children():
		_packs.remove_child(child)
		child.queue_free()


func set_light_theme(light: bool, skin: Theme) -> void:
	theme = skin if skin != null else (LightTheme if light else DarkTheme)
	PackControls.pill(_continue_button, light)


func _add_pack(pack: Array, pack_index: int, pack_title: String, counts: Dictionary) -> void:
	var group := VBoxContainer.new()
	group.name = "Pack%d" % (pack_index + 1)
	group.add_theme_constant_override(&"separation", ROW_GAP)
	_packs.add_child(group)

	var heading := Label.new()
	heading.name = "PackHeading"
	heading.text = (pack_title % (pack_index + 1)) if "%d" in pack_title else pack_title
	heading.theme_type_variation = &"SecondaryLabel"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	group.add_child(heading)

	var row: HBoxContainer
	var card_index := 0
	for value: Variant in pack:
		if not value is Dictionary:
			continue
		var id := String(value.get("id", ""))
		if id.is_empty():
			continue
		if card_index % CARDS_PER_ROW == 0:
			row = HBoxContainer.new()
			row.name = "Cards%d" % (_rows.size() + 1)
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			group.add_child(row)
			_rows.append(row)
		var previous := int(counts.get(id, 0))
		var tile := _make_tile(value, previous + 1, previous == 0)
		card_index += 1
		tile.name = "Card%d" % card_index
		row.add_child(tile)
		_tiles.append(tile)
		counts[id] = previous + 1


func _make_tile(card: Dictionary, count: int, is_new: bool) -> Control:
	var tile := Control.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.set_meta(&"card_id", String(card["id"]))

	var face := TextureRect.new()
	face.name = "Face"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture = Booster.load_card_face(card)
	tile.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_top = 23.0

	var count_badge := _make_badge("OwnedCount", str(count), _count_surface)
	tile.add_child(count_badge)
	count_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	count_badge.offset_top = -43.0
	count_badge.offset_bottom = 3.0
	count_badge.offset_right = 114.0
	if is_new:
		var new_badge := _make_badge("NewCardBadge", TextCatalog.get_ui_text(&"openpack.new_card"), _new_surface)
		tile.add_child(new_badge)
		new_badge.position = Vector2(0, 1)
	return tile


func _make_badge(node_name: String, value: String, surface: StyleBoxFlat) -> Label:
	var badge := Label.new()
	badge.name = node_name
	badge.text = value
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_override(&"font", OpenPackTheme.get_font(&"font", &"OpenPackTitle"))
	badge.add_theme_font_size_override(&"font_size", BADGE_FONT_SIZE)
	badge.add_theme_color_override(&"font_color", Color.WHITE)
	badge.add_theme_stylebox_override(&"normal", surface)
	return badge


func _reflow() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var units := clampf(minf(size.x / 1000.0, size.y / 1300.0), 0.5, 1.0)
	var side := roundi(20.0 * units + maxf(0.0, (size.x - 1000.0) * 0.5))
	_insets.add_theme_constant_override(&"margin_left", side)
	_insets.add_theme_constant_override(&"margin_right", side)
	_title.custom_minimum_size.y = 98.0 * units
	_title.add_theme_font_size_override(&"font_size", roundi(TITLE_FONT_SIZE * units))
	_continue_button.custom_minimum_size = Vector2(438.0 * units, 122.0 * units)
	_reflow_tiles.call_deferred()


func _reflow_tiles() -> void:
	if _rows.is_empty() or _scroll.size.x <= 0.0:
		return
	var gap := roundi(HORIZONTAL_GAP * clampf(size.x / 1000.0, 0.55, 1.0))
	var available := _scroll.size.x - _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var width := minf(TILE_WIDTH, maxf(1.0, floorf((available - gap * 2.0) / CARDS_PER_ROW)))
	for row in _rows:
		row.add_theme_constant_override(&"separation", gap)
	for tile in _tiles:
		tile.custom_minimum_size = Vector2(width, ceilf(width / CARD_ASPECT) + 23.0)


func _finish_presentation() -> void:
	if visible and not _continue_button.disabled:
		_scroll.scroll_vertical = 0
		_continue_button.grab_focus()


func _continue_once() -> void:
	if not visible or _continue_button.disabled:
		return
	_continue_button.disabled = true
	continue_requested.emit()
