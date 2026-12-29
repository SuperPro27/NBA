extends ScrollContainer
## Two fingers claim zoom. Native ScrollContainer handles a single finger.

signal zoom_requested(step: int, viewport_point: Vector2)
signal pinch_preview(ratio: float, viewport_point: Vector2)
signal pinch_finished

const VirtualGrid := preload("res://game/ui/components/collection_virtual_grid.gd")
const PINCH_THRESHOLD := 1.18

var can_zoom: Callable
var reflow_back: Texture2D = preload("res://assets/cards/backs/openpack.jpg")
var _fingers: Dictionary[int, Vector2] = {}
var _owns_pinch := false
var _pair := Vector2i(-1, -1)
var _initial_distance := 1.0

var _wave: CardWave


# A drawing-only child keeps the native scroll clip, hit testing and tile pool intact.
# Old faces are held only while the new layout is being presented.
class CardWave extends Node2D:
	var card_back: Texture2D
	const UV := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
	const TURN_TIME := 0.29
	const DELAY := 0.064

	var previous: Array[Dictionary] = []
	var current: Array[Dictionary] = []
	var grid: VirtualGrid
	var viewport_size: Vector2
	var elapsed := 0.0
	var duration := 0.0
	var playing := false
	var target_columns := 0
	var loading := false
	var outgoing_delay := 0.078

	func collect(columns: int, preview := Transform2D.IDENTITY) -> Array[Dictionary]:
		var tiles: Array[Dictionary] = []
		var offset := grid.global_position - global_position
		var clip := Rect2(Vector2.ZERO, viewport_size)
		var stride := grid.card_rect(columns + 1).position
		var first_row := 0
		for tile: Button in grid.get_children():
			if not tile.visible:
				continue
			var face := tile.get_node("Face") as TextureRect
			var bounds := preview * Rect2(offset + tile.position + face.position, face.size)
			if face.texture == null or not clip.intersects(bounds):
				continue
			var row := roundi(tile.position.y / stride.y)
			first_row = row if tiles.is_empty() else mini(first_row, row)
			var column := roundi(tile.position.x / stride.x)
			var distance := row + absf(column - (columns - 1) * 0.5)
			tiles.append({"bounds": bounds, "face": face.texture, "distance": distance})
		for item in tiles:
			item.distance -= first_row
		return tiles

	func play(columns: int) -> void:
		target_columns = columns
		playing = true
		_refresh_target()
		var last := 0.0
		for tile in previous:
			last = maxf(last, float(tile.distance))
		outgoing_delay = minf(0.078, maxf(0.0, duration - 0.19) / maxf(last, 1.0)) if columns < 11 else 0.078
		set_process(true)

	func _refresh_target() -> void:
		loading = grid.is_processing()
		current = collect(target_columns)
		for tile in current:
			duration = maxf(duration, float(tile.distance) * DELAY + TURN_TIME + 0.045)

	func _process(delta: float) -> void:
		# Eleven-column grids materialize a limited number of new faces per frame.
		if loading:
			_refresh_target()
		elapsed += delta
		if elapsed >= duration:
			stop()
		else:
			queue_redraw()

	func stop() -> void:
		set_process(false)
		if is_instance_valid(grid):
			grid.modulate.a = 1.0
		hide()
		queue_free()

	func _draw() -> void:
		for tile in previous:
			var t := (elapsed - float(tile.distance) * outgoing_delay) / 0.10
			if t < 1.0:
				_draw_card(tile, maxf(0.0, t) * PI * 0.5)
		for tile in current:
			var t := (elapsed - float(tile.distance) * DELAY - 0.045) / TURN_TIME
			if t > 0.0:
				_draw_card(tile, (1.0 - minf(t, 1.0)) * PI * 1.5)

	func _draw_card(tile: Dictionary, angle: float) -> void:
		var bounds: Rect2 = tile.bounds
		if angle == 0.0:
			draw_texture_rect(tile.face, bounds, false)
			return
		var center := bounds.get_center()
		var half_width := maxf(0.5, bounds.size.x * 0.5 * absf(cos(angle)))
		var perspective := sin(angle) * 0.12
		var left := bounds.size.y * 0.5 * (1.0 - perspective)
		var right := bounds.size.y - left
		var quad := PackedVector2Array([center + Vector2(-half_width, -left), center + Vector2(half_width, -right),
			center + Vector2(half_width, right), center + Vector2(-half_width, left)])
		draw_polygon(quad, [Color.WHITE], UV, card_back if cos(angle) < 0.0 else tile.face)


func begin_reflow(grid: VirtualGrid, columns: int, preview: Transform2D) -> void:
	cancel_reflow()
	if DisplayServer.get_name() == "headless":
		return
	_wave = CardWave.new()
	_wave.card_back = reflow_back
	add_child(_wave)
	_wave.set_process(false)
	_wave.grid = grid
	_wave.viewport_size = size
	_wave.previous = _wave.collect(columns, preview)
	grid.modulate.a = 0.0


func play_reflow(columns: int) -> bool:
	if not is_instance_valid(_wave):
		return false
	_wave.play(columns)
	return true


func cancel_reflow() -> void:
	if is_instance_valid(_wave):
		_wave.stop()
	_wave = null


func _ready() -> void:
	resized.connect(func() -> void:
		# 换列定位时顶部栏会改变可见高度，保留待播放的翻牌动画。
		if is_instance_valid(_wave) and not _wave.playing and is_equal_approx(_wave.viewport_size.x, size.x):
			_wave.viewport_size = size
		else:
			cancel_reflow()
	)
	get_v_scroll_bar().value_changed.connect(func(_value: float) -> void:
		if is_instance_valid(_wave) and _wave.playing:
			cancel_reflow()
	)


func blocks_card_activation() -> bool:
	return _owns_pinch


func reset_gesture() -> void:
	cancel_reflow()
	_fingers.clear()
	_pair = Vector2i(-1, -1)
	if _owns_pinch:
		_owns_pinch = false
		propagate_notification(NOTIFICATION_SCROLL_END)
		pinch_finished.emit()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _owns_pinch and event.device == InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			# Let the GUI release its mouse focus without activating the first tile.
			event.canceled = true
		return
	if event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		_fingers[event.index] = event.position
		if _owns_pinch:
			get_viewport().set_input_as_handled()
			if _pair.x >= 0:
				pinch_preview.emit(_pinch_ratio(), _pinch_center())


func _on_mouse_button(event: InputEventMouseButton) -> void:
	if not event.pressed or _owns_pinch or event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	if not _eligible(event.position):
		return
	get_viewport().set_input_as_handled()
	var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
	if event.shift_pressed:
		scroll_vertical += roundi(step * size.y * 0.13 * maxf(event.factor, 0.1))
	else:
		zoom_requested.emit(step, event.position)


func _on_touch(event: InputEventScreenTouch) -> void:
	if event.pressed and not event.canceled:
		if not _owns_pinch and not _eligible(event.position):
			return
		_fingers[event.index] = event.position
		if not _owns_pinch and _fingers.size() == 2:
			_begin_pinch()
		if _owns_pinch:
			get_viewport().set_input_as_handled()
		return
	if not _fingers.has(event.index):
		return
	if _owns_pinch:
		get_viewport().set_input_as_handled()
		if event.index == _pair.x or event.index == _pair.y:
			if not event.canceled:
				_fingers[event.index] = event.position
				var ratio := _pinch_ratio()
				if ratio >= PINCH_THRESHOLD:
					zoom_requested.emit(-1, _pinch_center())
				elif ratio <= 1.0 / PINCH_THRESHOLD:
					zoom_requested.emit(1, _pinch_center())
			_pair = Vector2i(-1, -1)
			pinch_finished.emit()
	_fingers.erase(event.index)
	if _fingers.is_empty() and _owns_pinch:
		_owns_pinch = false
		propagate_notification(NOTIFICATION_SCROLL_END)


func _begin_pinch() -> void:
	var ids := _fingers.keys()
	_pair = Vector2i(ids[0], ids[1])
	_initial_distance = maxf(_fingers[_pair.x].distance_to(_fingers[_pair.y]), 1.0)
	_owns_pinch = true
	# The engine's setter cancels any native drag and momentum before takeover.
	scroll_vertical = scroll_vertical
	propagate_notification(NOTIFICATION_SCROLL_BEGIN)
	pinch_preview.emit(1.0, _pinch_center())


func _pinch_ratio() -> float:
	return _fingers[_pair.x].distance_to(_fingers[_pair.y]) / _initial_distance


func _pinch_center() -> Vector2:
	return (_fingers[_pair.x] + _fingers[_pair.y]) * 0.5


func _eligible(point: Vector2) -> bool:
	var local := get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, size).has_point(local) and can_zoom.is_valid() and can_zoom.call(point)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] \
			or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		reset_gesture()
