extends Button
## Only sustained pointer contact skips a reveal. Keyboard and accessible
## activation still use the normal Button.pressed action.

const TextCatalog := preload("res://game/core/text_catalog.gd")
const HOLD_TIME := 0.48
const MOUSE := -1
const NONE := -2

var _pointer := NONE
var _elapsed := 0.0


func _ready() -> void:
	button_mask = 0
	visibility_changed.connect(_cancel)
	set_process(false)
	set_process_input(false)


func _gui_input(event: InputEvent) -> void:
	if disabled or _pointer != NONE or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_pointer = event.index
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_pointer = MOUSE
	else:
		return
	accept_event()
	set_process_input(true)
	set_process(true)
	button_down.emit()


func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion and _pointer == MOUSE:
		if not Rect2(Vector2.ZERO, size).has_point(make_input_local(event).position):
			_cancel()
	elif event is InputEventScreenDrag and event.index == _pointer:
		if not Rect2(Vector2.ZERO, size).has_point(make_input_local(event).position):
			_cancel()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and _pointer == MOUSE:
		if not event.pressed or event.canceled:
			_cancel()
	elif event is InputEventScreenTouch and event.index == _pointer:
		if not event.pressed or event.canceled:
			_cancel()
	else:
		return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_cancel()


func _cancel() -> void:
	if _pointer == NONE:
		return
	_pointer = NONE
	_elapsed = 0.0
	set_process(false)
	set_process_input(false)
	button_up.emit()
	queue_redraw()


func _process(delta: float) -> void:
	if disabled or not is_visible_in_tree():
		_cancel()
		return
	_elapsed += delta
	queue_redraw()
	if _elapsed >= HOLD_TIME:
		_cancel()
		pressed.emit()


func _draw() -> void:
	var center := size * 0.5
	var ink := get_theme_color(&"icon_normal_color")
	for x in [-24.0, 3.0]:
		var origin := center + Vector2(x, -11)
		var path := PackedVector2Array([origin + Vector2(0, -18), origin + Vector2(23, 0),
			origin + Vector2(0, 18), origin + Vector2(0, -18)])
		draw_polyline(path, ink, 5.0, true)
	draw_string(get_theme_font(&"font"), Vector2(0, center.y + 41), TextCatalog.get_ui_text(&"openpack.hold"),
		HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, ink)
	if _elapsed > 0.0:
		draw_arc(center, minf(center.x, center.y) - 5.0, -PI * 0.5, TAU * _elapsed / HOLD_TIME - PI * 0.5,
			60, Color("#26d9ec"), 7.0, true)
