extends Control
## Pack selection is a safe-area page. All geometry below is measured in the
## 1216 × 2688 reference frame. Only the pack itself preserves its aspect ratio.

signal open_requested(count: int)
signal gallery_requested
signal back_requested

const TextCatalog := preload("res://game/core/text_catalog.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const Store := preload("res://game/cards/openpack_collection_store.gd")
const Motion := preload("res://game/ui/components/collection_interaction.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const ACTION := preload("res://assets/vfx/pack_opening/home_action.gdshader")
const FONT := preload("res://assets/ui/fonts/noto_sans_sc_variable.ttf")
const REFERENCE := Vector2(1216, 2688)

@onready var _tools = $HomeTools
@onready var _sheet = $HomePackSheet
@onready var _pack = $PackImage
@onready var _ribbon = $Ribbon
@onready var _hint = $Ribbon/HomeTitle
@onready var _single: Button = $Packs
@onready var _batch: Button = $HomeBatch
@onready var _tip: Label = $HomeBatch/BatchTip
@onready var _odds: Button = $HomeOdds
@onready var _back: Button = $HomeBack
@onready var _other: Button = $HomeOther

var _series := ""
var _progress: Dictionary
var _pending := false
var _light := true
var _sheet_trigger: Control
var _action_material := ShaderMaterial.new()
var _typeface := FontVariation.new()


func _ready() -> void:
	var cards := Booster.collection_cards()
	if not cards.is_empty():
		var key := StringName("openpack.album.series." + str(cards[0].get("setId", "")))
		_series = TextCatalog.get_ui_text(key)
		if _series.begins_with("$"):
			_series = str(cards[0].get("set", ""))
	_typeface.base_font = FONT
	_typeface.variation_opentype = {2003265652: 440.0}
	_action_material.shader = ACTION
	_batch.text = TextCatalog.get_ui_text(&"main.home.open_quantity") % Store.TEN_PACK_COUNT
	_tip.text = TextCatalog.get_ui_text(&"main.home.batch_tip") % (Store.TEN_PACK_COUNT * Booster.PACK_SIZE)
	_odds.text = TextCatalog.get_ui_text(&"main.home.odds")
	_back.accessibility_name = TextCatalog.get_ui_text(&"main.home.return")
	_other.text = TextCatalog.get_ui_text(&"main.home.pick_other")
	_single.pressed.connect(_request_open.bind(1))
	_batch.pressed.connect(_request_open.bind(Store.TEN_PACK_COUNT))
	_odds.pressed.connect(_show_sheet.bind("odds", _odds))
	_back.pressed.connect(func() -> void: back_requested.emit())
	_other.pressed.connect(show_packs)
	_pack.activated.connect(_request_open.bind(1))
	_tools.action_requested.connect(_tool_action)
	_sheet.action_requested.connect(_sheet_action)
	_sheet.dismissed.connect(_restore_focus)
	_back.draw.connect(_draw_back)
	_other.draw.connect(_draw_chevron)
	for button: Button in [_single, _batch, _odds, _back, _other]:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		Motion.bind_reference_press(button)
	resized.connect(_fit)
	_fit()


func set_light_theme(light: bool) -> void:
	_light = light
	_tools.set_light_theme(light)
	_action_material.set_shader_parameter(&"dark_theme", not light)
	for button: Button in [_single, _batch, _odds, _back, _other]:
		var primary := button == _single or button == _batch
		PackControls.pill(button, light, primary)
		if primary:
			button.material = _action_material
		var ink := Color.WHITE if primary else (Color("#57647a") if light else Color("#edf6ff"))
		button.add_theme_font_override(&"font", _typeface)
		for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
			button.add_theme_color_override(state, ink)
		for state in [&"normal", &"hover", &"pressed", &"focus"]:
			var paper := button.get_theme_stylebox(state) as StyleBoxFlat
			paper.set_content_margin_all(0)
			paper.corner_detail = 24
			if button == _other:
				paper.corner_radius_top_right = 0
				paper.corner_radius_bottom_right = 0
				paper.content_margin_right = 55.0
			if state == &"focus":
				paper.set_border_width_all(0)
				continue
			if not primary:
				paper.bg_color = Color("#eaf2f8") if light else Color("#314458")
				if state == &"pressed":
					paper.bg_color = paper.bg_color.darkened(0.08)
			paper.set_border_width_all(0)
			paper.border_width_top = 3
			paper.border_width_left = 2
			paper.border_color = Color(1, 1, 1, 0.57 if light else 0.16)
			if state != &"pressed":
				paper.shadow_color = Color(0.16, 0.58, 0.91, 0.25) if primary else Color(0.21, 0.32, 0.52, 0.20)
				paper.shadow_size = 36 if primary else 26
				paper.shadow_offset = Vector2(5, 18 if primary else 10)
		button.queue_redraw()
	var tag := StyleBoxFlat.new()
	tag.set_corner_radius_all(40)
	tag.bg_color = Color("#8093ac", 0.96) if light else Color("#465d76")
	tag.shadow_color = Color(0.11, 0.25, 0.44, 0.16)
	tag.shadow_size = 8
	_tip.add_theme_stylebox_override(&"normal", tag)
	for label: Label in [_hint, _tip]:
		label.add_theme_font_override(&"font", _typeface)
		label.add_theme_color_override(&"font_color", Color.WHITE)
	_fit()


func refresh(snapshot: Dictionary) -> void:
	_progress = snapshot.progress
	_pending = snapshot.pending
	_single.text = TextCatalog.get_ui_text(&"openpack.album.continue" if _pending else &"main.home.open_pack")
	_hint.text = TextCatalog.get_ui_text(&"main.home.resume" if _pending else &"main.home.prompt")
	_pack.accessibility_name = _series + " " + _single.text
	_batch.visible = not _pending
	_sheet.update_progress(_progress)
	_tools.configure(_progress.registered, _progress.catalog_size, _progress.total)
	for key: String in ["meter", "hourglass", "bookmark", "help", "ticket"]:
		var button: Button = _tools.button_for(key)
		match key:
			"meter":
				button.accessibility_name = TextCatalog.get_ui_text(&"collection.progress.lifetime") % _progress.total
			"hourglass":
				button.accessibility_name = TextCatalog.get_ui_text(&"collection.progress.catalog_count") % [
					_progress.registered, _progress.catalog_size]
			"bookmark":
				button.accessibility_name = TextCatalog.get_ui_text(&"main.nav.gallery")
			"help":
				button.accessibility_name = TextCatalog.get_ui_text(&"main.home.help")
			"ticket":
				button.accessibility_name = TextCatalog.get_ui_text(&"main.home.packs")
		button.tooltip_text = button.accessibility_name
	_fit()


func _request_open(count: int) -> void:
	if is_visible_in_tree() and not _sheet.visible:
		open_requested.emit(1 if _pending else count)


func _tool_action(action: String) -> void:
	match action:
		"bookmark":
			gallery_requested.emit()
		"ticket":
			_show_sheet("packs", _tools.button_for(action))
		"help":
			_show_sheet("help", _tools.button_for(action))
		_:
			_show_sheet("progress", _tools.button_for(action))


func show_packs() -> void:
	_show_sheet("packs", _other)


func _show_sheet(kind: String, source: Control) -> void:
	if _sheet.visible or not is_visible_in_tree():
		return
	_sheet_trigger = source
	_sheet.present(kind, _series, _progress, _pending, _light)


func _sheet_action(action: String) -> void:
	match action:
		"gallery":
			gallery_requested.emit()
		"single", "three":
			_request_open(Store.BATCH_PACK_COUNT if action == "three" else 1)


func _restore_focus() -> void:
	if is_instance_valid(_sheet_trigger) and _sheet_trigger.is_visible_in_tree():
		_sheet_trigger.grab_focus()
	_sheet_trigger = null


func _place(item: Control, x: float, y: float, w: float, h: float) -> void:
	var ratio := size / REFERENCE
	item.position = (Vector2(x, y) * ratio).round()
	item.size = (Vector2(w, h) * ratio).round()


func _fit() -> void:
	if not is_node_ready() or size.x < 2.0 or size.y < 2.0:
		return
	var k := minf(size.x / REFERENCE.x, size.y / REFERENCE.y)
	_place(_tools, 512, 50, 704, 280)
	_place(_pack, 0, 520, 1216, 1376)
	_place(_ribbon, 0, 1905, 1216, 105)
	_hint.add_theme_font_size_override(&"font_size", maxi(15, roundi(39 * k)))
	for button: Button in [_batch, _single]:
		button.add_theme_font_size_override(&"font_size", maxi(16, roundi(46 * k)))
	_place(_batch, 53, 2054, 531, 140)
	_place(_single, 342 if _pending else 633, 2054, 532, 140)
	_tip.add_theme_font_size_override(&"font_size", maxi(11, roundi(27 * k)))
	_tip.size = Vector2(315, 52) * k
	_tip.position = Vector2((_batch.size.x - _tip.size.x) * 0.5, -28 * k)
	_odds.add_theme_font_size_override(&"font_size", maxi(14, roundi(34 * k)))
	_other.add_theme_font_size_override(&"font_size", maxi(14, roundi(34 * k)))
	_place(_odds, 52, 2370, 374, 78)
	_place(_other, 783, 2352, 433, 128)
	_back.size = (Vector2.ONE * 142 * k).round()
	_back.position = (size * Vector2(0.5, 2409.0 / 2688.0) - _back.size * 0.5).round()
	_back.queue_redraw()
	_other.queue_redraw()


func _draw_back() -> void:
	var k := _back.size.y / 142.0
	var ink := Color("#647288") if _light else Color("#d4e3f1")
	_back.draw_set_transform(_back.size * 0.5, 0.0, Vector2.ONE * k)
	var stem := PackedVector2Array([Vector2(6,-28), Vector2(16,-28)])
	for i in 21:
		stem.append(Vector2(16, -7) + Vector2.from_angle(-PI * 0.5 + PI * i / 20.0) * 21.0)
	stem.append(Vector2(-34,14))
	_back.draw_polyline(stem, ink, 6.5, true)
	_back.draw_polyline(PackedVector2Array([Vector2(-13,-7), Vector2(-35,14), Vector2(-13,35)]), ink, 6.5, true)
	_back.draw_circle(Vector2(6,-28), 3.25, ink, true, -1, true)


func _draw_chevron() -> void:
	var k := _other.size.y / 128.0
	var ink := Color("#59677b") if _light else Color("#dfeaff")
	_other.draw_set_transform(_other.size * Vector2(0.86, 0.5), 0.0, Vector2.ONE * k)
	_other.draw_polyline(PackedVector2Array([Vector2(-10,-21), Vector2(11,0), Vector2(-10,21)]), ink, 4.5, true)
