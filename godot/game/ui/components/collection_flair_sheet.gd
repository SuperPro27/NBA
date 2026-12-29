extends Control
## Skin and preview shared by the display board and the collection's effects browser.

const Modal := preload("res://game/ui/components/collection_modal.gd")
const CardPreview := preload("res://game/cards/card_preview.gd")
const CardStyle := preload("res://game/ui/components/openpack_card_style.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const Text := preload("res://game/core/text_catalog.gd")


const Motion := preload("res://game/ui/components/collection_interaction.gd")
const Icons := preload("res://game/ui/components/collection_shortcut_icons.gd")

var _modal: Modal
var _light := true
var _ink: Color
var _paper: Color
var _preview: CardPreview
var _panel: PanelContainer
var _close: Button
var _confirm: Button
var _title: Label
var _switch: Button
var _choices: GridContainer
var _tag: Label
var _icons := Icons.new()


static func style(modal: Modal, backdrop: ColorRect, preview: CardPreview, tier: int,
		personal := false, card_name := "") -> void:
	var skin := new()
	skin.name = "FlairStage"
	skin.mouse_filter = MOUSE_FILTER_IGNORE
	backdrop.add_child(skin)
	backdrop.move_child(skin, 0)
	skin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	skin._setup(modal, preview, tier, personal, card_name)
	Motion.animate_in(backdrop, 0.13)


func _setup(modal: Modal, preview: CardPreview, tier: int, personal: bool, card_name: String) -> void:
	_modal = modal
	_preview = preview
	_panel = modal.get_node("%Panel")
	_close = modal.get_node("%Cancel")
	_confirm = modal.get_node("%Confirm")
	_title = modal.get_node("%Title")
	_choices = modal.get_node("%Choices")
	_light = modal.get_theme_color(&"font_color", &"Label").get_luminance() < 0.4
	_ink = Color("#485975") if _light else Color("#deebf9")
	_paper = Color("#edf5fa") if _light else Color("#243648")
	# The stage replaces the blur. Keep touch on the actual preview, outside the sheet.
	modal.get_node("%Scrim").hide()
	modal.mouse_filter = MOUSE_FILTER_IGNORE
	preview.mouse_filter = MOUSE_FILTER_STOP
	(preview.get_node("Surface").material as ShaderMaterial).set_shader_parameter("drop_shadow", Vector4(0.07, 0.12, 0.20, 0.08))
	var sheet := _surface(_paper, 66)
	sheet.corner_radius_bottom_left = 0
	sheet.corner_radius_bottom_right = 0
	sheet.content_margin_top = 30.0
	sheet.content_margin_left = 20.0
	sheet.content_margin_right = 20.0
	sheet.content_margin_bottom = 19.0
	_panel.add_theme_stylebox_override(&"panel", sheet)
	_title.text = Text.get_ui_text(&"collection.backpack.effects_view")
	_title.add_theme_color_override(&"font_color", _ink)
	_title.add_theme_font_size_override(&"font_size", 52)
	_title.add_theme_constant_override(&"outline_size", 0)
	_title.custom_minimum_size.y = 84
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.add_theme_stylebox_override(&"normal", _inset())
	if not card_name.is_empty():
		_tag = Label.new()
		_tag.text = card_name
		_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_tag.add_theme_color_override(&"font_color", _ink)
		_tag.add_theme_font_size_override(&"font_size", 31)
		_tag.add_theme_stylebox_override(&"normal", _surface(_paper, 38))
		_title.add_child(_tag)
		_tag.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
		_tag.offset_left = -356
		_tag.offset_right = -18
		_tag.offset_top = 6
		_tag.offset_bottom = -6
	_close.accessibility_name = _close.text
	_close.text = ""
	PackControls.circle(_close, _light)
	_close.draw.connect(_cross)
	_confirm.text = Text.get_ui_text(&"collection.backpack.effects_use")
	PackControls.pill(_confirm, _light, true)
	_confirm.add_theme_font_size_override(&"font_size", 42)
	_confirm.add_theme_stylebox_override(&"disabled", _surface(Color("#a8beda") if _light else Color("#445872"), 65))
	_confirm.add_theme_color_override(&"font_disabled_color", Color("#eff6fe", 0.91))
	_confirm.add_theme_color_override(&"font_color", Color.WHITE)
	for button: Button in _choices.get_children():
		var chosen := button.get_index()
		button.visible = not button.disabled
		button.add_theme_font_size_override(&"font_size", 36)
		button.clip_text = true
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			var box := _surface(_paper, 22)
			if state == &"pressed" or state == &"hover_pressed":
				box.set_border_width_all(12)
				box.border_color = _ink
			if state == &"focus":
				box.draw_center = false
				box.shadow_size = 0
			button.add_theme_stylebox_override(state, box)
			var key := &"font_color" if state == &"normal" else StringName("font_%s_color" % state)
			button.add_theme_color_override(key, _ink)
		button.draw.connect(_draw_selected.bind(button))
		button.pressed.connect(preview_choice.bind(preview, tier, personal, chosen))
	# This control previews a real available effect, with no purchase or inventory change.
	if not (_choices.get_child(1) as Button).disabled:
		_switch = Button.new()
		_switch.name = "FlairPreviewToggle"
		_switch.accessibility_name = (_choices.get_child(1) as Button).text
		_switch.tooltip_text = _switch.accessibility_name
		add_child(_switch)
		PackControls.circle(_switch, _light)
		Motion.bind_reference_press(_switch)
		_switch.draw.connect(_draw_switch)
		_switch.pressed.connect(_switch_choice)
	resized.connect(_fit)
	_fit()
	modal.visibility_changed.connect(_restore, CONNECT_ONE_SHOT)


func _fit() -> void:
	var unit := minf(size.x / 1216.0, size.y / 2688.0)
	var outer := Vector2(CardPreview.SLOT_ASPECT, 1.0) * 685.0 * unit / CardPreview.CARD_FILL
	_preview.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	_preview.size = outer
	_preview.position = size * Vector2(0.5, 0.264) - outer * 0.5
	if _switch != null:
		_switch.size = Vector2.ONE * 142 * unit
		_switch.position = Vector2(minf(size.x * 0.89, size.x * 0.5 + 470 * unit), size.y * 0.453) - _switch.size * 0.5
	queue_redraw()


func _surface(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.corner_detail = 14
	box.set_border_width_all(2)
	box.border_color = Color(1, 1, 1, 0.47 if _light else 0.10)
	box.shadow_color = Color("#385780", 0.21) if _light else Color(0, 0, 0, 0.24)
	box.shadow_size = 26
	box.shadow_offset = Vector2(10, 12)
	return box


func _inset() -> StyleBoxEmpty:
	var box := StyleBoxEmpty.new()
	box.content_margin_left = 28
	return box


func _switch_choice() -> void:
	var next := int((_choices.get_child(0) as Button).button_pressed)
	(_choices.get_child(next) as Button).pressed.emit()


func _draw_switch() -> void:
	var width := _switch.size.x
	var color := Color("#55ccea")
	_switch.draw_arc(_switch.size * 0.5, width * 0.44, 0, TAU, 48, color, width * 0.037, true)
	# A flat mask makes the active shortcut lighter than its toolbar counterpart.
	_switch.draw_texture_rect(_icons.icon(3, false), Rect2(_switch.size * 0.18, _switch.size * 0.64), false, color)


func _draw_selected(button: Button) -> void:
	if not button.button_pressed:
		return
	var point := Vector2(button.size.x - 24, 24)
	button.draw_circle(point, 36, _ink, true, -1, true)
	button.draw_polyline([point + Vector2(-19,-3), point + Vector2(-5,11), point + Vector2(20,-14)], _paper, 5, true)


func _cross() -> void:
	var center := _close.size * 0.5
	for d in [Vector2(26, 26), Vector2(26, -26)]:
		_close.draw_line(center - d, center + d, _ink, 6, true)


func _draw() -> void:
	var a := Color("#d1cedf") if _light else Color("#323548")
	var b := Color("#bac8e3") if _light else Color("#243648")
	draw_polygon([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)], [a, a.lerp(b, 0.36), b, b.lerp(a, 0.5)])
	var unit := minf(size.x / 1216.0, size.y / 2688.0)
	draw_set_transform(size * Vector2(0.735, 0.485), -0.16, Vector2.ONE * unit)
	var mark := StyleBoxFlat.new()
	mark.draw_center = false
	mark.border_color = Color("#847eac", 0.13)
	mark.set_corner_radius_all(70)
	mark.set_border_width_all(50)
	draw_style_box(mark, Rect2(-262, -379, 524, 758))
	mark.set_corner_radius_all(14)
	mark.set_border_width_all(42)
	draw_style_box(mark, Rect2(-166, -278, 332, 235))


func _restore() -> void:
	# The same modal can next be used for a deletion or a different card.
	_modal.get_node("%Scrim").show()
	_modal.mouse_filter = MOUSE_FILTER_STOP
	_panel.remove_theme_stylebox_override(&"panel")
	_title.remove_theme_color_override(&"font_color")
	_title.remove_theme_font_size_override(&"font_size")
	_title.remove_theme_constant_override(&"outline_size")
	_title.remove_theme_stylebox_override(&"normal")
	_title.custom_minimum_size.y = 0
	_title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if _tag != null:
		_tag.hide()
		_tag.queue_free()
	_close.draw.disconnect(_cross)
	_close.accessibility_name = ""
	for button: Button in [_close, _confirm]:
		button.remove_theme_font_override(&"font")
		button.remove_theme_font_size_override(&"font_size")
		for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			button.remove_theme_stylebox_override(state)
			button.remove_theme_color_override(&"font_color" if state == &"normal" else StringName("font_%s_color" % state))
			button.remove_theme_color_override(StringName("icon_%s_color" % state))
	queue_free()


static func preview_choice(preview: CardPreview, tier: int, personal: bool, index: int, face: Texture2D = null) -> void:
	CardStyle.apply(preview, face if face != null else preview.card_face, tier if personal or index == 1 else 0)
	if personal and index == 1:
		preview.set_foil_profile(Vector4(3, 0.56, 0.24, 1.0))
		preview.set_lighting_layer_weights(Vector3(0.76, 0.60, 0.40))
