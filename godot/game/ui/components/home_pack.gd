extends Control
## Single, interactive foil pack for the home screen. The picker owns all draws.

signal activated

const Carousel := preload("res://game/ui/components/openpack_carousel.gd")
const NONE := -2
const MOUSE := -1
const TAP_DISTANCE := 22.0
const TAP_MSEC := 420
const SPIN_LIMIT := Vector2(0.86, 0.38)
const DISPLAY_RATIO := 1246.0 / 652.0

@onready var _image: TextureRect = $Surface
@onready var _viewport: SubViewport = $World
@onready var _camera: Camera3D = $World/Camera
@onready var _pack: MeshInstance3D = $World/Pack
@onready var _aspect := float(_image.texture.get_height()) / _image.texture.get_width()

var _pointer := NONE
var _origin := Vector2.ZERO
var _press_ms := 0
var _dragged := false
var _hit := Rect2()
var _tilt := Vector2.ZERO
var _goal := Vector2.ZERO
var _pressure := 0.0
var _time := 0.0


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var front := _image.texture
	_pack.mesh = Carousel.build_pouch(front)
	_pack.material_override = Carousel.wrapper_material(Carousel.FOIL, front, front)
	_pack.set_instance_shader_parameter(&"focus", 1.0)
	_image.texture = _viewport.get_texture()
	_image.stretch_mode = TextureRect.STRETCH_SCALE
	if not OS.has_feature("mobile"):
		_viewport.msaa_3d = Viewport.MSAA_2X
	resized.connect(_layout)
	visibility_changed.connect(_sync_visibility)
	_layout()
	_sync_visibility()


func _layout() -> void:
	_cancel()
	if size.x < 2.0 or size.y < 2.0:
		return
	var width := minf(size.x * 0.5362, size.y * 0.9055 / DISPLAY_RATIO)
	var extent := Vector2(width, width * DISPLAY_RATIO)
	_hit = Rect2((size - extent) * 0.5, extent)
	# Fit the actual window's pixel budget, including stretched desktop previews.
	var pixel_scale := get_screen_transform().get_scale().abs()
	var pixels := (size * pixel_scale * 1.35).ceil()
	_viewport.size = Vector2i((pixels * minf(1.0, 1600.0 / maxf(1.0, pixels.y))).max(Vector2(2, 2)))
	var height := size.y / width
	_camera.position = Vector3(0.0, 0.0, height / (2.0 * tan(deg_to_rad(_camera.fov * 0.5))))


func _sync_visibility() -> void:
	_cancel()
	_tilt = Vector2.ZERO
	_pressure = 0.0
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
	set_process(active)
	if active:
		_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	var down := _pointer != NONE
	var response := 1.0 - exp(-delta * (22.0 if down else 10.0))
	_tilt = _tilt.lerp(_goal, response)
	_pressure = lerpf(_pressure, 1.0 if down else 0.0, response)
	var idle := 1.0 - _pressure
	var yaw := _tilt.x + (0.025 * sin(_time * 1.15) - 0.003) * idle
	_pack.rotation = Vector3(_tilt.y, yaw, -0.002 * idle - 0.06 * _tilt.x)
	_pack.position.y = 0.0042 * sin(_time * 1.75) * idle
	_pack.scale = Vector3(1.0, DISPLAY_RATIO / _aspect, 1.0) * (1.0 - 0.038 * _pressure - 0.082 * _tilt.length())


func _has_point(point: Vector2) -> bool:
	return _hit.has_point(point)


func _gui_input(event: InputEvent) -> void:
	if _pointer != NONE or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_begin(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_begin(MOUSE, event.position)


func _begin(id: int, point: Vector2) -> void:
	if not _hit.has_point(point):
		return
	_pointer = id
	_origin = point
	_press_ms = Time.get_ticks_msec()
	_dragged = false
	set_process_input(true)
	accept_event()


func _input(event: InputEvent) -> void:
	if _pointer == NONE or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch and event.pressed and event.index != _pointer:
		_dragged = true
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag and event.index == _pointer:
		_move((make_input_local(event) as InputEventScreenDrag).position)
	elif event is InputEventScreenTouch and event.index == _pointer and (not event.pressed or event.canceled):
		_release((make_input_local(event) as InputEventScreenTouch).position, event.canceled)
	elif event is InputEventMouseMotion and _pointer == MOUSE:
		_move((make_input_local(event) as InputEventMouseMotion).position)
	elif event is InputEventMouseButton and _pointer == MOUSE and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_release((make_input_local(event) as InputEventMouseButton).position, event.canceled)
	else:
		return
	get_viewport().set_input_as_handled()


func _move(point: Vector2) -> void:
	var travel := point - _origin
	_dragged = _dragged or travel.length() >= TAP_DISTANCE
	_goal = (travel * Vector2(2.25, 1.35) / _hit.size.x).clamp(-SPIN_LIMIT, SPIN_LIMIT)


func _release(point: Vector2, canceled: bool) -> void:
	_move(point)
	var tap := not canceled and not _dragged and _hit.has_point(point) and Time.get_ticks_msec() - _press_ms < TAP_MSEC
	_cancel()
	if tap:
		activated.emit()


func _cancel() -> void:
	set_process_input(false)
	_pointer = NONE
	_goal = Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_cancel()
