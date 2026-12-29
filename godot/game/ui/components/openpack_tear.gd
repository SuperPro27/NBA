extends RefCounted
## The tear path and complementary wrapper pieces from Luango/openpack's pack.js.
## Works in the source pack coordinate system, using its 300-unit reference width.

# Source revision ac1688d5c273922b9ff60d653be2389ceac2086c.
const START_DISTANCE := 12.0
const PREVIEW_START_DISTANCE := 4.0
const SAMPLE_DISTANCE := 16.0
const TURN_SEGMENT := 14.0
const TURN_KINK_LIMIT := PI / 2.0
const TURN_TOTAL_LIMIT := PI * 0.39
const CRIMP_CORNER_WIDTH := 0.10
const CRIMP_CORNER_DEPTH := 0.22
const CRIMP_MIDDLE_DEPTH := 0.15
const BORDER_MARGIN := 12.0
const CROSS_DISTANCE := 90.0
const TEAR_WIDTH := 10.0

var path := PackedVector2Array()
var gap_polygon := PackedVector2Array()
var seam := PackedVector2Array()
var small_piece := PackedVector2Array()
var large_piece := PackedVector2Array()
var exit_axis := Vector2.ZERO
var mover_direction := Vector2.ZERO
var split_pivot := Vector2.ZERO
var scratch_only := false
var invalidated := false
var gap_width := 0.0
var tear_progress := 0.0
var intensity := 0.0
var peak_speed := 0.0
var pointer_scale := 1.0

var _size := Vector2(300.0, 554.0)
var _dragging := false
var _crack_path := PackedVector2Array()
var _length := 0.0
var _heading := Vector2.ZERO
var _heading_anchor := Vector2.ZERO
var _cumulative_turn := 0.0
var _motion_point := Vector2.ZERO
var _motion_ticks := 0


func setup(rect_size: Vector2) -> void:
	_size = rect_size
	reset()


func reset() -> void:
	path.clear()
	_crack_path.clear()
	gap_polygon.clear()
	seam.clear()
	small_piece.clear()
	large_piece.clear()
	exit_axis = Vector2.ZERO
	mover_direction = Vector2.ZERO
	split_pivot = Vector2.ZERO
	scratch_only = false
	invalidated = false
	gap_width = 0.0
	tear_progress = 0.0
	intensity = 0.0
	peak_speed = 0.0
	_dragging = false
	_length = 0.0
	_heading = Vector2.ZERO
	_heading_anchor = Vector2.ZERO
	_cumulative_turn = 0.0


func begin(point: Vector2) -> bool:
	if _size.x <= 0.0 or _size.y <= 0.0 or point.clamp(Vector2.ZERO, _size) != point:
		return false
	reset()
	var corner := point.x < _size.x * CRIMP_CORNER_WIDTH or point.x > _size.x * (1.0 - CRIMP_CORNER_WIDTH)
	var crimp_depth := _size.y * (CRIMP_CORNER_DEPTH if corner else CRIMP_MIDDLE_DEPTH)
	scratch_only = point.y > crimp_depth and point.y < _size.y - crimp_depth
	path.append(point)
	_heading_anchor = point
	_motion_point = point
	_motion_ticks = Time.get_ticks_msec()
	_dragging = true
	return true


func move(point: Vector2) -> bool:
	if not _dragging or invalidated:
		return false
	if scratch_only:
		_sample_speed(point)
		return false
	var clamped_point := point.clamp(Vector2.ZERO, _size)
	var segment_length := clamped_point.distance_to(path[-1])
	var crosses_border := _length + segment_length > CROSS_DISTANCE and _near_border(clamped_point)
	if is_zero_approx(segment_length) or (segment_length < SAMPLE_DISTANCE and not crosses_border):
		return false
	path.append(clamped_point)
	_length += segment_length
	if _length <= START_DISTANCE:
		return false
	_sample_turn(clamped_point)
	if invalidated:
		_crack_path.clear()
		gap_polygon.clear()
		gap_width = 0.0
		return false

	peak_speed = maxf(peak_speed, _sample_speed(point))
	tear_progress = minf(1.0, _length / (_size.y * 0.60))
	var rough_path := _jittered_path()
	_crack_path = PackedVector2Array([_snap_border(rough_path[0])])
	for vertex in rough_path:
		_append_distinct(_crack_path, vertex)
	if crosses_border:
		_dragging = false
		_split_wrapper()
		gap_polygon.clear()
		gap_width = 0.0
		return true

	var eased := pow(tear_progress, 1.4)
	gap_width = eased * TEAR_WIDTH * (1.0 + intensity * 0.7)
	gap_polygon = ribbon(_crack_path, gap_width)
	return false


func crack_path(point: Vector2) -> PackedVector2Array:
	if not _dragging or scratch_only or invalidated:
		return PackedVector2Array()
	var tip := point.clamp(Vector2.ZERO, _size)
	var trace := _crack_path.duplicate()
	if trace.is_empty():
		if path[0].distance_to(tip) < PREVIEW_START_DISTANCE:
			return trace
		trace.append(_snap_border(path[0]))
		_append_distinct(trace, path[0])
	_append_distinct(trace, tip)
	return trace


static func ribbon(trace: PackedVector2Array, width: float) -> PackedVector2Array:
	if trace.size() < 2 or width <= 0.5:
		return PackedVector2Array()
	var last := trace.size() - 1
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for index in trace.size():
		var span := trace[mini(last, index + 1)] - trace[maxi(0, index - 1)]
		var normal := _normal(span.normalized())
		var taper := minf(1.0, float(last - index) / (last * 0.30))
		var jitter := (absf(fmod(sin(index * 33.7) * 5417.0, 1.0)) - 0.50) * 5.0
		# SVG accepts overlapping strokes. Keep the Godot ribbon triangulatable.
		var offset := normal * maxf(width * 0.03, width * 0.50 + jitter) * taper
		left.append(trace[index] + offset)
		if index < last:
			right.append(trace[index] - offset)
	right.reverse()
	left.append_array(right)
	return left


func _sample_turn(point: Vector2) -> void:
	var heading_vector := point - _heading_anchor
	if heading_vector.length() < TURN_SEGMENT:
		return
	var direction := heading_vector.normalized()
	if _heading != Vector2.ZERO:
		var turn := _heading.angle_to(direction)
		_cumulative_turn += turn
		invalidated = absf(turn) > TURN_KINK_LIMIT or absf(_cumulative_turn) > TURN_TOTAL_LIMIT
	_heading = direction
	_heading_anchor = point


func _sample_speed(point: Vector2) -> float:
	var now := Time.get_ticks_msec()
	var speed := point.distance_to(_motion_point) * pointer_scale / maxf(1.0, now - _motion_ticks)
	intensity = minf(1.0, speed / 2.5)
	_motion_point = point
	_motion_ticks = now
	return speed


func _near_border(point: Vector2) -> bool:
	return (point.x < BORDER_MARGIN or point.x > _size.x - BORDER_MARGIN
		or point.y < BORDER_MARGIN or point.y > _size.y - BORDER_MARGIN)


func _nearest_edge(point: Vector2) -> int:
	var distances := [point.y, _size.x - point.x, _size.y - point.y, point.x]
	var edge := 0
	for index in range(1, distances.size()):
		if distances[index] < distances[edge]:
			edge = index
	return edge


func _snap_border(point: Vector2) -> Vector2:
	match _nearest_edge(point):
		0:
			return Vector2(point.x, 0.0)
		1:
			return Vector2(_size.x, point.y)
		2:
			return Vector2(point.x, _size.y)
	return Vector2(0.0, point.y)


func _perimeter_parameter(point: Vector2) -> float:
	match _nearest_edge(point):
		0:
			return point.x / _size.x
		1:
			return 1.0 + point.y / _size.y
		2:
			return 2.0 + (_size.x - point.x) / _size.x
	return 3.0 + (_size.y - point.y) / _size.y


func _clockwise_corners(start: float, end: float) -> PackedVector2Array:
	var corners := [Vector2.ZERO, Vector2(_size.x, 0.0), _size, Vector2(0.0, _size.y)]
	var span := fposmod(end - start, 4.0)
	var first := floori(start) + 1
	var result := PackedVector2Array()
	for index in range(first, first + 4):
		var distance := index - start
		if distance > 0.0001 and distance < span - 0.0001:
			result.append(corners[index % corners.size()])
	return result


func _jittered_path() -> PackedVector2Array:
	var result := path.duplicate()
	for index in range(1, path.size() - 1):
		var span := path[index + 1] - path[index - 1]
		var jitter := (absf(fmod(sin(index * 51.3) * 7919.0, 1.0)) - 0.50) * 2.60
		result[index] = (path[index] + _normal(span.normalized()) * jitter).clamp(Vector2.ZERO, _size)
	return result


func _split_wrapper() -> void:
	var entrance := _crack_path[0]
	var exit := _snap_border(path[-1])
	seam = _crack_path.duplicate()
	_append_distinct(seam, exit)
	var start_at := _perimeter_parameter(entrance)
	var end_at := _perimeter_parameter(exit)
	var corners_a := _clockwise_corners(end_at, start_at)
	var corners_b := _clockwise_corners(start_at, end_at)
	corners_b.reverse()
	var piece_a := seam.duplicate()
	var piece_b := seam.duplicate()
	piece_a.append_array(corners_a)
	piece_b.append_array(corners_b)
	var a_smaller := absf(_signed_area(piece_a)) < absf(_signed_area(piece_b))
	small_piece = piece_a if a_smaller else piece_b
	large_piece = piece_b if a_smaller else piece_a
	var small_center := _centroid(small_piece)
	split_pivot = (entrance + exit) * 0.5
	var normal := _normal((exit - entrance).normalized())
	mover_direction = normal if (small_center - split_pivot).dot(normal) >= 0.0 else -normal
	var spans_top_bottom := ((entrance.y <= 0.5 and exit.y >= _size.y - 0.5)
		or (exit.y <= 0.5 and entrance.y >= _size.y - 0.5))
	if spans_top_bottom:
		exit_axis = Vector2.RIGHT if small_center.x < _size.x * 0.5 else Vector2.LEFT
	else:
		exit_axis = Vector2.DOWN if path[0].y < _size.y * 0.5 else Vector2.UP


func _append_distinct(vertices: PackedVector2Array, point: Vector2) -> void:
	if vertices.is_empty() or not vertices[-1].is_equal_approx(point):
		vertices.append(point)


func _centroid(vertices: PackedVector2Array) -> Vector2:
	var total := Vector2.ZERO
	for vertex in vertices:
		total += vertex
	return total / vertices.size()


func _signed_area(vertices: PackedVector2Array) -> float:
	var twice_area := 0.0
	for index in vertices.size():
		twice_area += vertices[index].cross(vertices[(index + 1) % vertices.size()])
	return twice_area * 0.5


static func _normal(direction: Vector2) -> Vector2:
	return Vector2(-direction.y, direction.x)
