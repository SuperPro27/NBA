extends VBoxContainer
## The effects browser has its own scroll and filter. It shares inventory and the
## saved effect order with card details, never the board's per-slot draft.

signal back_requested
signal help_requested
signal modal_changed(active: bool)

const Text := preload("res://game/core/text_catalog.gd")
const Modal := preload("res://game/ui/components/collection_modal.gd")
const Flair := preload("res://game/ui/components/collection_flair_sheet.gd")
const Icons := preload("res://game/ui/components/collection_shortcut_icons.gd")
const Grid := preload("res://game/ui/components/collection_virtual_grid.gd")
const Motion := preload("res://game/ui/components/collection_interaction.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const Header := preload("res://game/ui/components/collection_backpack_header.gd")
const Preview := preload("res://game/cards/card_preview.tscn")
const Booster := preload("res://game/cards/openpack_booster.gd")

@onready var _scroll: ScrollContainer = %EffectsScroll
@onready var _grid: Grid = %EffectsGrid
@onready var _only: Button = %EffectsOnly
@onready var _back: Button = %EffectsBack
@onready var _help: Button = %EffectsHelp
@onready var _modal: Modal = %EffectsModal
@onready var _stage: ColorRect = %EffectsBackdrop
@onready var _layer: CanvasLayer = %EffectsLayer

var _by_id: Dictionary
var _owned: Dictionary
var _effects: Array
var _save: Callable
var _selected := ""
var _icons := Icons.new()
var _light := true
var _ink: Color
var _paper: Color
var _switch_pos := 0.0
var _switch_motion: Tween


func _ready() -> void:
	%EffectsTitle.text = _text("effects")
	_only.text = _text("effects_only")
	_back.accessibility_name = Text.get_ui_text(&"collection.showcase.back")
	_back.text = ""
	_help.accessibility_name = _text("help")
	_help.text = "?"
	_help.draw.connect(_draw_help)
	for button in [_back, _help, _only]:
		Motion.bind_reference_press(button)
	_back.pressed.connect(back_requested.emit)
	_help.pressed.connect(help_requested.emit)
	_back.draw.connect(_draw_back)
	_only.draw.connect(_draw_switch)
	_only.toggled.connect(_toggle_filter)
	_grid.card_pressed.connect(_choose_card)
	_scroll.resized.connect(_visible_tiles.call_deferred)
	_scroll.get_v_scroll_bar().value_changed.connect(_visible_tiles.unbind(1))
	_modal.cancelled.connect(_finish_sheet)
	_modal.choice_selected.connect(_apply)
	theme_changed.connect(_palette, CONNECT_DEFERRED)
	_palette()


func open(by_id: Dictionary, owned: Dictionary, effects: Array, save: Callable) -> void:
	_by_id = by_id
	_owned = owned
	_effects = effects
	_save = save
	_only.set_pressed_no_signal(false)
	if _switch_motion != null:
		_switch_motion.kill()
	_switch_pos = 0.0
	_only.queue_redraw()
	show()
	_rebuild(true)
	_back.grab_focus()
	Motion.animate_in(self, 0.18)


func dismiss() -> void:
	if _layer.visible:
		_modal.dismiss()
		_finish_sheet()
	hide()
	_save = Callable()
	_grid.configure([], {}, 3, true)


func _toggle_filter(enabled: bool) -> void:
	if _switch_motion != null:
		_switch_motion.kill()
	_switch_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_switch_motion.tween_method(func(value: float) -> void:
		_switch_pos = value
		_only.queue_redraw()
	, _switch_pos, float(enabled), 0.14)
	_rebuild(true)
	Motion.animate_in(_scroll, 0.14)


func _rebuild(reset: bool) -> void:
	var cards: Array[Dictionary] = []
	var active := 0
	var total := 0
	for id: String in _by_id:
		if int(_owned.get(id, 0)) <= 0:
			continue
		total += 1
		if id in _effects:
			active += 1
		if not _only.button_pressed:
			cards.append(_by_id[id])
	if _only.button_pressed:
		for id: String in _effects:
			if _by_id.has(id) and int(_owned.get(id, 0)) > 0:
				cards.append(_by_id[id])
	%EffectsCount.text = "%s   %d/%d" % [_text("effect"), active, total]
	%EffectsEmpty.visible = cards.is_empty()
	%EffectsEmpty.text = _text("empty" if total == 0 else "effects_empty")
	_grid.visible = not cards.is_empty()
	_grid.configure(cards, _owned, 3, true)
	if reset:
		_scroll.scroll_vertical = 0
	_visible_tiles.call_deferred()


func _visible_tiles() -> void:
	if not _grid.is_visible_in_tree():
		return
	_grid.refresh(_scroll.get_global_rect())
	for tile: Button in _grid.get_children():
		if not tile.visible:
			continue
		var badge := tile.get_node_or_null("FlairBadge") as Control
		if badge == null:
			badge = Control.new()
			badge.name = "FlairBadge"
			badge.mouse_filter = MOUSE_FILTER_IGNORE
			badge.size = Vector2(76, 76)
			tile.add_child(badge)
			badge.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_KEEP_SIZE)
			badge.draw.connect(_draw_badge.bind(badge))
		badge.visible = tile.get_meta(&"card_id") in _effects


func _choose_card(id: String) -> void:
	if _modal.visible or not _by_id.has(id) or int(_owned.get(id, 0)) <= 0:
		return
	var card: Dictionary = _by_id[id]
	var face := Booster.load_card_face(card, true)
	if face == null:
		return
	_selected = id
	var current := int(id in _effects)
	var preview := Preview.instantiate()
	preview.limit_to_texture_resolution = false
	_stage.add_child(preview)
	var tier := Booster.tier_of(card)
	Flair.preview_choice(preview, tier, true, current, face)
	var choices: Array[String] = [_text("effects_none"), _text("effect")]
	# The overlay's CanvasLayer breaks Control theme inheritance.
	var host := get_parent_control()
	while host != null and host.theme == null:
		host = host.get_parent_control()
	_modal.theme = host.theme if host != null else null
	_layer.show()
	modal_changed.emit(true)
	_modal.present_choices(_text("effects_view"), choices, current, _text("close"), self,
		get_viewport().gui_get_focus_owner(), [], _text("effects_use"), true, Rect2(0, 0.509, 1, 0.491),
		Vector2(174, 24), Vector2(134, 131), Vector2(493, 129), Vector2(310, 302))
	Flair.style(_modal, _stage, preview, tier, true, str(card.name))


func _apply(index: int) -> void:
	var id := _selected
	_finish_sheet()
	if not _save.is_valid() or int(_owned.get(id, 0)) <= 0:
		return
	if not _save.call(id, index == 1):
		%EffectsCount.text = _text("write_error")
		return
	_rebuild(false)
	_restore_focus.call_deferred(id)


func _restore_focus(id: String) -> void:
	if not is_visible_in_tree() or _modal.visible:
		return
	if _only.button_pressed and id not in _effects:
		_only.grab_focus()
	else:
		_grid.focus_card(id)


func _finish_sheet() -> void:
	_layer.hide()
	for child in _stage.get_children():
		child.queue_free()
	_selected = ""
	modal_changed.emit(false)


func _palette() -> void:
	if not is_inside_tree():
		return
	_light = get_theme_color(&"font_color", &"Label").get_luminance() < 0.4
	_ink = Color("#46596f") if _light else Color("#deebf9")
	_paper = Color("#ecf4fa") if _light else Color("#243648")
	%EffectsTitle.add_theme_font_size_override(&"font_size", 52)
	%EffectsCount.add_theme_font_size_override(&"font_size", 35)
	%EffectsCount.add_theme_color_override(&"font_color", _ink)
	%EffectsCount.add_theme_stylebox_override(&"normal", _count_indent())
	_help.add_theme_font_size_override(&"font_size", 58)
	_only.add_theme_font_size_override(&"font_size", 33)
	_only.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for button: Button in [_only, _help]:
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		for color in [&"font_color", &"font_pressed_color", &"font_hover_color", &"font_hover_pressed_color", &"font_focus_color"]:
			button.add_theme_color_override(color, _ink)
	PackControls.circle(_back, _light)
	_back.queue_redraw()
	_only.queue_redraw()
	queue_redraw()


func _count_indent() -> StyleBoxEmpty:
	var box := StyleBoxEmpty.new()
	box.content_margin_left = 42
	return box


func _draw() -> void:
	var frame := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	draw_rect(frame, Color("#e5eef6") if _light else Color("#182735"))
	var bar: Rect2 = $EffectsToolbar.get_rect()
	var panel := StyleBoxFlat.new()
	panel.bg_color = _paper
	panel.corner_radius_bottom_left = 38
	panel.corner_radius_bottom_right = 38
	panel.shadow_size = 24
	panel.shadow_color = Color("#385780", 0.22) if _light else Color(0, 0, 0, 0.31)
	panel.shadow_offset = Vector2(7, 12)
	draw_style_box(panel, bar)
	var colors := Header.LINE
	for i in colors.size() - 1:
		var a := frame.position.x + frame.size.x * i / (colors.size() - 1)
		var b := frame.position.x + frame.size.x * (i + 1) / (colors.size() - 1)
		var y := bar.position.y
		draw_polygon([Vector2(a, y), Vector2(b, y), Vector2(b, y + 8), Vector2(a, y + 8)],
			[colors[i], colors[i + 1], colors[i + 1], colors[i]])


func _draw_help() -> void:
	_help.draw_arc(_help.size * 0.5, 35, 0, TAU, 48, _ink, 5, true)


func _draw_back() -> void:
	var center := _back.size * 0.5
	_back.draw_set_transform(center)
	_back.draw_polyline([Vector2(-12,-30), Vector2(-39,-5), Vector2(-12,20)], _ink, 5, true)
	_back.draw_line(Vector2(-36,-5), Vector2(20,-5), _ink, 5, true)
	_back.draw_arc(Vector2(18,11), 16, -PI * 0.5, PI * 0.5, 22, _ink, 5, true)
	_back.draw_line(Vector2(20,27), Vector2(2,27), _ink, 5, true)


func _draw_switch() -> void:
	var y := _only.size.y * 0.5
	var a := Vector2(_only.size.x - 164, y)
	var b := Vector2(_only.size.x - 77, y)
	var color := Color("#c8d7e4" if _light else "#52677d").lerp(Color("#04c5b5"), _switch_pos)
	_only.draw_line(a, b, color, 76, true)
	for point in [a, b]:
		_only.draw_circle(point, 38, color, true, -1, true)
	var knob := a.lerp(b, _switch_pos)
	_only.draw_circle(knob + Vector2(4, 6), 43, Color("#385780", 0.16), true, -1, true)
	_only.draw_circle(knob, 41, Color("#edf5fb"), true, -1, true)


func _draw_badge(badge: Control) -> void:
	badge.draw_circle(Vector2(38, 38), 34, Color("#485975", 0.95), true, -1, true)
	badge.draw_texture_rect(_icons.icon(3, false), Rect2(12, 12, 52, 52), false)


func _text(key: String) -> String:
	return Text.get_ui_text(StringName("collection.backpack." + key))
