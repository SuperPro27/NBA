extends Control
## Decorative glyphs. Navigation, focus and presses stay on the parent button.

const REFERENCE_SIZE := 93.0
const SHADOW_OFFSETS := [
	Vector2(-2, 3), Vector2(0, 1), Vector2(1, 5), Vector2(3, 3),
	Vector2(5, 5), Vector2(4, 8), Vector2(7, 7), Vector2(7, 2),
]
const HOUSE := [
	Vector2(-32, 25), Vector2(-32, -12), Vector2(-31, -16), Vector2(-16, -31),
	Vector2(-13, -32), Vector2(13, -32), Vector2(16, -31), Vector2(31, -16),
	Vector2(32, -12), Vector2(32, 25), Vector2(31, 29), Vector2(28, 32),
	Vector2(-28, 32), Vector2(-31, 29), Vector2(-32, 25),
]

var _index := 0
var _active := true
var _light := true
var _top: Color
var _bottom: Color


func _init() -> void:
	size = Vector2.ONE * 86.0
	mouse_filter = MOUSE_FILTER_IGNORE
	focus_mode = FOCUS_NONE


func configure(index: int, active: bool, light: bool) -> void:
	_index = index
	_active = active
	_light = light
	queue_redraw()


func _draw() -> void:
	var unit := minf(size.x, size.y) / REFERENCE_SIZE
	if unit <= 0.0:
		return
	draw_set_transform(size * 0.5, 0.0, Vector2.ONE * unit)
	if _light:
		_top = Color("#627389") if _active else Color("#92a2b7")
		_bottom = Color("#344054") if _active else Color("#404c5f")
	else:
		_top = Color("#eefbff") if _active else Color("#c3d7eb")
		_bottom = Color("#86e4f6") if _active else Color("#91a5ba")
	match _index:
		0:
			_home()
		1:
			if _active:
				var shape := _outline(Rect2(-28, -34, 56, 68), 7.0).slice(0, -1)
				draw_polygon(shape, _colors(shape))
				draw_rect(Rect2(-17,-20,34,22), Color("#e4eef6") if _light else Color("#233441"))
			else:
				_card(Rect2(-26, -32, 52, 64), 6.0, 5.5)
		2:
			_people()
		3:
			_exchange()
		4:
			for y in [-23.5, 0.0, 23.5]:
				_line(PackedVector2Array([Vector2(-29, y), Vector2(29, y)]), 5.8, true)


func _ink(point: Vector2) -> Color:
	return _top.lerp(_bottom, clampf(0.5 + (point.x + point.y) / 112.0, 0.0, 1.0))


func _colors(path: PackedVector2Array) -> PackedColorArray:
	var colors := PackedColorArray()
	for point in path:
		colors.append(_ink(point))
	return colors


func _line(path: PackedVector2Array, width: float, caps := false) -> void:
	# Offset the original stroke to soften its shadow without lengthening sharp corners.
	var shade := Color("#49608b", 0.036) if _light else Color(0, 0, 0, 0.048)
	for offset in SHADOW_OFFSETS:
		draw_polyline(Transform2D(0.0, offset) * path, shade, width, true)
	draw_polyline_colors(path, _colors(path), width, true)
	if caps:
		for point in [path[0], path[-1]]:
			draw_circle(point, width * 0.5, _ink(point), true, -1.0, true)


func _home() -> void:
	var path := PackedVector2Array(HOUSE)
	var door := PackedVector2Array([Vector2(7, 32), Vector2(7, 15)])
	for i in range(1, 11):
		door.append(Vector2(0, 15) + Vector2.from_angle(-PI * i / 10.0) * 7.0)
	door.append(Vector2(-7, 32))
	if not _active:
		_line(path, 5.0)
		_line(door, 4.0)
		return
	# Cut out the doorway so the actual navigation surface shows through.
	var body := path.slice(0, 12)
	body.append_array(door)
	body.append_array(path.slice(12, -1))
	draw_polygon(body, _colors(body))
	var sill := PackedVector2Array([Vector2(-8, 26), Vector2(8, 26), Vector2(8, 32), Vector2(-8, 32)])
	draw_polygon(sill, _colors(sill))
	draw_polyline_colors(path, _colors(path), 1.0, true)
	draw_polyline_colors(door.slice(1, -1), _colors(door.slice(1, -1)), 0.75, true)


func _outline(rect: Rect2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var half := rect.size * 0.5 - Vector2.ONE * radius
	var corners := [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]
	for i in 4:
		var center: Vector2 = rect.get_center() + half * corners[i]
		for j in 5:
			var angle := (i - 1.0 + j * 0.25) * PI * 0.5
			points.append(center + Vector2.from_angle(angle) * radius)
	points.append(points[0])
	return points


func _card(rect: Rect2, radius: float, weight: float) -> void:
	_line(_outline(rect, radius), weight)
	var window := Rect2(rect.position + rect.size * Vector2(0.18, 0.19), rect.size * Vector2(0.64, 0.35))
	_line(_outline(window, 2.4), weight * 0.63)


func _people() -> void:
	for side in [-1.0, 1.0]:
		var arc := PackedVector2Array()
		for i in 13:
			var angle := lerpf(-0.93, -0.015, i / 12.0)
			arc.append(Vector2.from_angle(angle) * Vector2(side * 30.0, 30.0))
		_line(arc, 5.5, true)
	_line(PackedVector2Array([Vector2(-4, 29), Vector2(4, 29)]), 5.5, true)
	for center in [Vector2(0, -22), Vector2(-23.5, 20.5), Vector2(23.5, 20.5)]:
		var shape := PackedVector2Array()
		for i in 19:
			var angle := lerpf(0.75 * PI, 2.25 * PI, i / 18.0)
			shape.append(center + Vector2(0, -5) + Vector2.from_angle(angle) * 9.8)
		for offset in [Vector2(10.5, 4), Vector2(12.5, 8), Vector2(13.5, 15), Vector2(-13.5, 15),
				Vector2(-12.5, 8), Vector2(-10.5, 4)]:
			shape.append(center + offset)
		shape.append(shape[0])
		_line(shape, 4.1)


func _exchange() -> void:
	var spark := PackedVector2Array([Vector2(4, -20), Vector2(-14, -33), Vector2(-14, -14),
		Vector2(-33, -14), Vector2(-20, -2)])
	_line(spark, 5.0)
	_line(Transform2D(PI, Vector2.ZERO) * spark, 5.0)
	_card(Rect2(-35, -2, 30, 38), 4.0, 4.8)
	_card(Rect2(5, -36, 30, 38), 4.0, 4.8)
