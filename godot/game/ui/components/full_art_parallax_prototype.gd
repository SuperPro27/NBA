extends Control

signal closed

const DepthView := preload("res://game/cards/card_depth_viewport.gd")
const Sample := preload("res://game/cards/full_art_parallax_sample.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const CARD_ASPECT := 63.0 / 88.0
const MAX_RENDER_EDGE := 1024
const RENDER_SCALE := 1.6
const NO_POINTER := -2
const MOUSE_POINTER := -1
const TEXT_KEYS: Array[StringName] = [
	&"parallax.full_art.yaw", &"parallax.full_art.pitch", &"parallax.full_art.depth",
	&"parallax.full_art.contour", &"parallax.full_art.background", &"parallax.full_art.subject",
	&"parallax.full_art.foreground",
]

@export_range(-180.0, 180.0, 0.1) var default_yaw := 0.0
@export_range(-25.0, 25.0, 0.1) var default_pitch := 0.0
@export_range(0.0, 4.0, 0.01) var default_depth_multiplier := 3.0
@export_range(0.0, 1.0, 0.01) var default_contour_strength := 0.23
@export_range(-0.16, 0.0, 0.001) var default_background_depth := -0.10
@export_range(0.0, 0.12, 0.001) var default_subject_depth := 0.055
@export_range(-0.02, 0.18, 0.001) var default_foreground_depth := 0.10

@onready var _layout: VBoxContainer = $Layout
@onready var _preview: TextureRect = %PrototypeCardView
@onready var _back: Button = %PrototypeBack
@onready var _yaw: HSlider = %YawSlider
@onready var _pitch: HSlider = %PitchSlider
@onready var _depth: HSlider = %DepthSlider
@onready var _contour: HSlider = %ContourSlider
@onready var _background: HSlider = %BackgroundSlider
@onready var _subject: HSlider = %SubjectSlider
@onready var _foreground: HSlider = %ForegroundSlider
@onready var _sliders: Array[HSlider] = [_yaw, _pitch, _depth, _contour, _background, _subject, _foreground]
@onready var _readouts: Array[Label] = [%YawValue, %PitchValue, %DepthValue, %ContourValue,
	%BackgroundValue, %SubjectValue, %ForegroundValue]

var _depth_view: DepthView
var _card_number := ""
var _pointer := NO_POINTER
var _drag_start := Vector2.ZERO
var _drag_pose := Vector2.ZERO


func _ready() -> void:
	%PrototypeTitle.text = TextCatalog.get_ui_text(&"parallax.full_art.title")
	%PrototypeDrag.text = TextCatalog.get_ui_text(&"parallax.full_art.drag")
	_back.text = TextCatalog.get_ui_text(&"openpack.back")
	%PrototypeRecenter.text = TextCatalog.get_ui_text(&"parallax.full_art.recenter")
	%PrototypeReset.text = TextCatalog.get_ui_text(&"parallax.full_art.reset")
	_back.pressed.connect(close)
	%PrototypeRecenter.pressed.connect(_set_pose.bind(Vector2.ZERO))
	%PrototypeReset.pressed.connect(_reset_defaults)
	_preview.gui_input.connect(_on_preview_input)
	_preview.resized.connect(_fit_view)
	for slider in _sliders:
		slider.value_changed.connect(_refresh_preview.unbind(1))
	set_process_input(false)
	set_process_unhandled_input(false)
	_reset_defaults()
	if visible:
		open.call_deferred(Sample.load_morpeko())


func open(art: Sample.Artwork) -> bool:
	if art == null:
		return false
	if _depth_view != null:
		return _card_number == art.card_number
	if _card_number != art.card_number:
		_card_number = art.card_number
		_reset_defaults()
	var card_name: String = Sample.CARD_NAMES.get(_card_number, _card_number)
	%PrototypeTitle.text = "%s · %s" % [card_name, TextCatalog.get_ui_text(&"parallax.full_art.open")]
	(_foreground.get_parent() as Control).visible = art.layers.size() == 3
	_depth_view = DepthView.new()
	_depth_view.name = "PrototypeDepthViewport"
	add_child(_depth_view)
	Sample.configure(_depth_view, art, Vector3(_background.value, _subject.value, _foreground.value))
	_preview.texture = _depth_view.get_texture()
	show()
	set_process_unhandled_input(true)
	_fit_view()
	_back.grab_focus()
	return true


func close() -> void:
	_release_pointer()
	set_process_unhandled_input(false)
	hide()
	if _depth_view != null:
		_depth_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_preview.texture = null
		remove_child(_depth_view)
		_depth_view.queue_free()
		_depth_view = null
	closed.emit()


func set_content_insets(insets: Vector4) -> void:
	_layout.offset_left = insets.x
	_layout.offset_top = insets.y
	_layout.offset_right = -insets.z
	_layout.offset_bottom = -insets.w


func _fit_view() -> void:
	if _depth_view == null or _preview.size.x <= 0.0 or _preview.size.y <= 0.0:
		return
	var display_scale := (get_viewport().get_final_transform() * _preview.get_global_transform_with_canvas()).get_scale().abs()
	var display_size := _preview.size * display_scale
	var scale := minf(RENDER_SCALE, MAX_RENDER_EDGE / maxf(1.0, maxf(display_size.x, display_size.y)))
	var resolution := Vector2i((display_size * scale).round()).max(Vector2i(2, 2))
	var height_fraction := minf(0.72, 0.88 * display_size.aspect() / CARD_ASPECT)
	var card_pixels := Vector2(CARD_ASPECT, 1.0) * float(resolution.y) * height_fraction
	_depth_view.fit(resolution, height_fraction, card_pixels)
	_refresh_preview()


func _refresh_preview() -> void:
	for index in _sliders.size():
		var template := TextCatalog.get_ui_text(TEXT_KEYS[index])
		var value := _sliders[index].value
		_readouts[index].text = template if template.begins_with("$") else template % value
	if _depth_view != null:
		_depth_view.show_turn(Vector2(_yaw.value, _pitch.value),
			Vector3(_background.value, _subject.value, _foreground.value), _depth.value, _contour.value)


func _reset_defaults() -> void:
	_yaw.set_value_no_signal(default_yaw)
	_pitch.set_value_no_signal(default_pitch)
	_depth.set_value_no_signal(default_depth_multiplier)
	_contour.set_value_no_signal(default_contour_strength)
	_background.set_value_no_signal(default_background_depth)
	_subject.set_value_no_signal(default_subject_depth)
	_foreground.set_value_no_signal(default_foreground_depth)
	_refresh_preview()


func _set_pose(pose: Vector2) -> void:
	_yaw.set_value_no_signal(pose.x)
	_pitch.set_value_no_signal(pose.y)
	_refresh_preview()


func _on_preview_input(event: InputEvent) -> void:
	if _pointer != NO_POINTER:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_begin_pointer(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		_begin_pointer(MOUSE_POINTER, event.position)


func _begin_pointer(pointer: int, point: Vector2) -> void:
	_pointer = pointer
	_drag_start = point
	_drag_pose = Vector2(_yaw.value, _pitch.value)
	_preview.mouse_default_cursor_shape = Control.CURSOR_DRAG
	set_process_input(true)
	_preview.accept_event()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and event.index == _pointer:
		_move_pointer(_preview.make_input_local(event).position)
	elif event is InputEventScreenTouch and event.index == _pointer and (not event.pressed or event.canceled):
		_end_pointer(_preview.make_input_local(event).position, event.canceled)
	elif _pointer == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION and event is InputEventMouseMotion:
		_move_pointer(_preview.make_input_local(event).position)
	elif _pointer == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION \
			and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_end_pointer(_preview.make_input_local(event).position, false)
	else:
		return
	get_viewport().set_input_as_handled()


func _move_pointer(point: Vector2) -> void:
	var delta := (point - _drag_start) / _preview.size.max(Vector2.ONE)
	var yaw := wrapf(_drag_pose.x + delta.x * 360.0, -180.0, 180.0)
	var pitch := clampf(_drag_pose.y + delta.y * 100.0, _pitch.min_value, _pitch.max_value)
	_set_pose(Vector2(yaw, pitch))


func _end_pointer(point: Vector2, canceled: bool) -> void:
	if canceled:
		_set_pose(_drag_pose)
	else:
		_move_pointer(point)
	_release_pointer()


func _release_pointer() -> void:
	_pointer = NO_POINTER
	_preview.mouse_default_cursor_shape = Control.CURSOR_MOVE
	set_process_input(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _notification(what: int) -> void:
	if (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT) \
			and _pointer != NO_POINTER:
		_end_pointer(_drag_start, true)
