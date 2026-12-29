extends Control

signal confirmed
signal choice_selected(index: int)
signal cancelled

const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const MAX_PANEL_WIDTH := 880.0
const VIEWPORT_MARGIN := Vector2(28.0, 34.0)

@onready var _panel: PanelContainer = %Panel
@onready var _scrim: ColorRect = %Scrim
@onready var _title: Label = %Title
@onready var _scroll: ScrollContainer = %Scroll
@onready var _body: VBoxContainer = %Body
@onready var _message: Label = %Message
@onready var _choice_insets: MarginContainer = %ChoiceInsets
@onready var _choices: GridContainer = %Choices
@onready var _actions: BoxContainer = %Actions
@onready var _cancel: Button = %Cancel
@onready var _confirm: Button = %Confirm

var _blocked_content: Control
var _focus_return: Control
var _saved_mouse_behavior: Control.MouseBehaviorRecursive
var _saved_focus_behavior: Control.FocusBehaviorRecursive
var _closing := false
var _apply_choice := false
var _initial_choice := -1
var _pending_choice := -1
var _bottom_aligned := false
var _reference_rect := Rect2()
var _choice_tile_size := Vector2.ZERO


func _ready() -> void:
	_cancel.pressed.connect(_cancelled)
	_confirm.pressed.connect(_confirmed)
	Interaction.bind_reference_press(_cancel)
	Interaction.bind_reference_press(_confirm)
	resized.connect(_reflow)
	_panel.minimum_size_changed.connect(_reflow)
	_body.minimum_size_changed.connect(_reflow)


func present_confirmation(title: String, message: String, cancel_text: String, confirm_text: String,
		content: Control, source: Control = null) -> void:
	_title.text = title
	_title.visible = not title.is_empty()
	_message.text = message
	_message.show()
	_choice_insets.hide()
	_cancel.text = cancel_text
	_confirm.text = confirm_text
	_confirm.disabled = false
	_confirm.show()
	_apply_choice = false
	_bottom_aligned = false
	_reference_rect = Rect2()
	_choice_tile_size = Vector2.ZERO
	_set_footer_sizes(Vector2.ZERO, Vector2.ZERO)
	_present(content, source)
	_cancel.grab_focus()


func present_choices(title: String, choices: Array[String], selected: int, cancel_text: String,
		content: Control, source: Control = null, disabled_items: Array[int] = [], apply_text := "",
		bottom_aligned := false, reference_rect := Rect2(), row_dimensions := Vector2(90.0, 16.0),
		cancel_size := Vector2.ZERO, confirm_size := Vector2.ZERO, option_tile_size := Vector2.ZERO) -> void:
	_title.text = title
	_title.visible = not title.is_empty()
	_message.hide()
	_apply_choice = not apply_text.is_empty()
	_initial_choice = selected
	_pending_choice = selected
	_bottom_aligned = bottom_aligned
	_reference_rect = reference_rect
	_choice_tile_size = option_tile_size
	_confirm.visible = _apply_choice
	_confirm.text = apply_text
	_confirm.disabled = true
	_cancel.text = cancel_text
	_set_footer_sizes(cancel_size, confirm_size)
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_choice_insets.show()
	var tiled := _choice_tile_size.x > 0.0
	_choices.columns = 2 if tiled else 1
	_choices.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if tiled else Control.SIZE_EXPAND_FILL
	_choices.add_theme_constant_override(&"v_separation", roundi(row_dimensions.y))
	_choices.add_theme_constant_override(&"h_separation", 28 if tiled else 0)
	_choice_insets.add_theme_constant_override(&"margin_left", 49 if tiled else 0)
	_choice_insets.add_theme_constant_override(&"margin_top", 180 if tiled else 0)
	var initial_focus := _cancel
	for index in choices.size():
		var item := Button.new()
		item.custom_minimum_size = _choice_tile_size if tiled else Vector2(0.0, row_dimensions.x)
		item.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if tiled else Control.SIZE_EXPAND_FILL
		item.text = choices[index]
		item.alignment = HORIZONTAL_ALIGNMENT_CENTER if tiled else HORIZONTAL_ALIGNMENT_LEFT
		item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		item.tooltip_text = item.text
		item.disabled = index in disabled_items
		item.toggle_mode = true
		item.set_pressed_no_signal(index == selected)
		Interaction.bind_reference_press(item)
		item.pressed.connect(_choose.bind(index))
		_choices.add_child(item)
		if index == selected and not item.disabled and not tiled:
			initial_focus = item
	_present(content, source)
	initial_focus.grab_focus()


func _set_footer_sizes(cancel_size: Vector2, confirm_size: Vector2) -> void:
	var stack := confirm_size.x > 0.0
	_actions.vertical = stack
	_actions.move_child(_confirm, 0 if stack else 1)
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER if cancel_size.x > 0.0 else BoxContainer.ALIGNMENT_BEGIN
	_actions.add_theme_constant_override(&"separation", 44 if stack else 16)
	_cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if cancel_size.x > 0.0 else Control.SIZE_EXPAND_FILL
	_cancel.custom_minimum_size = cancel_size if cancel_size.x > 0.0 else Vector2(0.0, 104.0)
	_confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if stack else Control.SIZE_EXPAND_FILL
	_confirm.custom_minimum_size = confirm_size if stack else Vector2(0.0, 104.0)


func dismiss() -> void:
	if not visible:
		return
	Interaction.cancel_overlay_motion(_panel)
	_closing = false
	_panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	hide()
	if is_instance_valid(_blocked_content):
		_blocked_content.mouse_behavior_recursive = _saved_mouse_behavior
		_blocked_content.focus_behavior_recursive = _saved_focus_behavior
	if is_instance_valid(_focus_return) and _focus_return.is_visible_in_tree():
		_focus_return.grab_focus()
	_blocked_content = null
	_focus_return = null


func cancel() -> void:
	if visible:
		_cancelled()


func _present(content: Control, source: Control) -> void:
	dismiss()
	_focus_return = source if is_instance_valid(source) else get_viewport().gui_get_focus_owner()
	_blocked_content = content
	_saved_mouse_behavior = content.mouse_behavior_recursive
	_saved_focus_behavior = content.focus_behavior_recursive
	content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	content.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	show()
	_scroll.scroll_vertical = 0
	_reflow()
	var reveal_delay := 0.19 if _actions.vertical else 0.075
	Interaction.animate_reference_overlay(_panel, _scrim, _bottom_aligned, reveal_delay)


func _reflow() -> void:
	if not visible or size == Vector2.ZERO:
		return
	var safe := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var screen_area := DisplayServer.get_display_safe_area()
		if screen_area.has_area():
			var to_local := get_screen_transform().affine_inverse()
			var top_left := to_local * Vector2(screen_area.position)
			var bottom_right := to_local * Vector2(screen_area.end)
			var clipped := safe.intersection(Rect2(top_left, bottom_right - top_left))
			if clipped.has_area():
				safe = clipped
	var room := safe.size - VIEWPORT_MARGIN * 2.0
	if _choice_tile_size.x > 0.0:
		var ratio := minf(1.0, minf(safe.size.x / 1125.0, safe.size.y / 2436.0))
		for item: Control in _choices.get_children():
			item.custom_minimum_size = _choice_tile_size * ratio
		var indent := roundi(49.0 * ratio)
		var head_space := roundi(180.0 * ratio)
		if _choice_insets.get_theme_constant(&"margin_left") != indent:
			_choice_insets.add_theme_constant_override(&"margin_left", indent)
		if _choice_insets.get_theme_constant(&"margin_top") != head_space:
			_choice_insets.add_theme_constant_override(&"margin_top", head_space)
	var minimum := _panel.get_combined_minimum_size()
	if _reference_rect.has_area():
		var target := Rect2(safe.position + safe.size * _reference_rect.position, safe.size * _reference_rect.size)
		target = target.intersection(safe)
		if target.has_area():
			_panel.size = target.size
			_panel.position = target.position.min(safe.end - _panel.size).max(safe.position).round()
			return
	var content_height := minimum.y + _body.get_combined_minimum_size().y
	_panel.size = Vector2(minf(MAX_PANEL_WIDTH, room.x), minf(content_height, room.y))
	_panel.position = (safe.get_center() - _panel.size * 0.5).round()
	if _bottom_aligned:
		_panel.position.y = safe.end.y - VIEWPORT_MARGIN.y - _panel.size.y


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancelled()


func _dismiss_with_motion(notify: Callable) -> void:
	if _closing or not visible:
		return
	_closing = true
	_panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var finish := func() -> void:
		dismiss()
		notify.call()
	Interaction.animate_reference_overlay_exit(_panel, _scrim, finish, _bottom_aligned)


func _cancelled() -> void:
	_dismiss_with_motion(func() -> void: cancelled.emit())


func _confirmed() -> void:
	if _confirm.disabled:
		return
	if _apply_choice:
		_dismiss_with_motion(func() -> void: choice_selected.emit(_pending_choice))
	else:
		_dismiss_with_motion(func() -> void: confirmed.emit())


func _choose(index: int) -> void:
	if _closing:
		return
	if _apply_choice:
		_pending_choice = index
		for item: Button in _choices.get_children():
			item.set_pressed_no_signal(item.get_index() == index)
		_confirm.disabled = index == _initial_choice
	else:
		_dismiss_with_motion(func() -> void: choice_selected.emit(index))
