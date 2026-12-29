extends Control
## Short, non-interactive completion cue. The grid owns the actual faces so their
## textures can continue to load while we lift them and draw the highlights.

const CHIME := preload("res://assets/audio/sfx/openpack/chime.wav")
const DURATION := 1.12

var _faces: Array[TextureRect] = []
var _rects: Array[Rect2] = []
var _banner := Label.new()
var _sound := AudioStreamPlayer.new()
var _glow := StyleBoxFlat.new()
var _rim := StyleBoxFlat.new()
var _phase := 0.0
var _row := false


func _ready() -> void:
	hide()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.theme_type_variation = &"OpenPackTitle"
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_banner)
	_sound.stream = CHIME
	_sound.bus = &"SFX"
	_sound.volume_db = -8.0
	add_child(_sound)
	_glow.draw_center = false
	_glow.set_corner_radius_all(13)
	_glow.set_border_width_all(5)
	_glow.shadow_size = 18
	_rim.set_corner_radius_all(11)
	_rim.set_border_width_all(3)


func present(event: Dictionary, target: String, slots: Dictionary[String, Button],
		viewport: ScrollContainer, light: bool, finished: Callable) -> Tween:
	dismiss()
	_row = event.kind == "row"
	position = get_parent().get_global_transform().affine_inverse() * viewport.global_position
	size = viewport.size
	var local := get_global_transform().affine_inverse()
	var bounds := Rect2(Vector2.ZERO, size)
	var anchor := local * slots[target].get_global_rect()
	for id: String in event.ids:
		var face := slots[id].get_node("Face") as TextureRect
		var rect := local * face.get_global_rect()
		if not bounds.grow(1.0).encloses(rect):
			continue
		_faces.append(face)
		_rects.append(rect)
		face.offset_transform_enabled = true
		face.offset_transform_visual_only = true
		face.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_setup_banner(event.label, anchor, light)
	_sample(0.0)
	show()
	_sound.play()
	var settings := get_node_or_null("/root/AppSettings")
	if settings != null:
		settings.vibrate(32, 0.42)
	var tween := create_tween()
	tween.tween_method(_sample, 0.0, 1.0, DURATION)
	tween.tween_callback(dismiss)
	tween.tween_callback(finished)
	return tween


func _setup_banner(caption: String, anchor: Rect2, light: bool) -> void:
	var k := minf(size.x / 965.0, size.y / 720.0)
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("#fffefa") if light else Color("#283d53")
	paper.set_corner_radius_all(roundi(52 * k))
	paper.set_border_width_all(maxi(2, roundi(5 * k)))
	paper.border_color = Color("#efce34")
	paper.shadow_color = Color(0.10, 0.21, 0.37, 0.24)
	paper.shadow_offset = Vector2(0.0, 9.0 * k)
	paper.shadow_size = roundi(16.0 * k)
	_banner.add_theme_stylebox_override(&"normal", paper)
	_banner.add_theme_color_override(&"font_color", Color("#405373") if light else Color("#fff3ba"))
	_banner.add_theme_font_size_override(&"font_size", maxi(12, roundi(52 * k)))
	_banner.text = caption
	_banner.size = Vector2(maxf(478 * k, _banner.get_combined_minimum_size().x + 120 * k), 104 * k)
	_banner.pivot_offset = _banner.size * 0.5
	var y := anchor.position.y - _banner.size.y - 42 * k
	if y < 18 * k:
		y = anchor.end.y + 36 * k
	_banner.position = Vector2((size.x - _banner.size.x) * 0.5, minf(y, size.y - _banner.size.y - 12 * k))


func dismiss() -> void:
	hide()
	_sound.stop()
	for face in _faces:
		face.offset_transform_position = Vector2.ZERO
		face.offset_transform_scale = Vector2.ONE
		face.offset_transform_enabled = false
	_faces.clear()
	_rects.clear()


func _pulse(i: int) -> float:
	var delay := 0.28 * i / maxf(1, _faces.size() - 1) if _row else 0.04
	return sin(PI * clampf((_phase - delay) / 0.37, 0.0, 1.0))


func _sample(t: float) -> void:
	_phase = t
	for i in _faces.size():
		var face := _faces[i]
		var strength := _pulse(i)
		face.offset_transform_position = Vector2(0, -minf(_rects[i].position.y, face.size.y * 0.062) * strength)
		face.offset_transform_scale = Vector2.ONE * (1.0 + 0.033 * strength)
	var enter := smoothstep(0.045, 0.147, t)
	var leave := smoothstep(0.80, 0.99, t)
	_banner.modulate.a = enter * (1.0 - leave)
	_banner.scale = Vector2.ONE * (0.77 + 0.39 * enter - 0.16 * smoothstep(0.147, 0.24, t) - 0.10 * leave)
	queue_redraw()


func _draw() -> void:
	var strength := smoothstep(0.0, 0.07, _phase) * (1.0 - smoothstep(0.63, 0.98, _phase))
	for i in _rects.size():
		var pulse := _pulse(i)
		var rect := _rects[i]
		rect.position += _faces[i].offset_transform_position
		rect = rect.grow(0.014 * rect.size.y * pulse)
		var tint := Color("#ffdb54").lerp(Color("#fff9c1"), pulse)
		_glow.border_color = Color(tint, 0.95 * strength)
		_glow.shadow_color = Color(tint, (0.48 + 0.49 * pulse) * strength)
		draw_style_box(_glow, rect.grow(5))
		_rim.bg_color = Color(1.0, 0.97, 0.79, 0.36 * pulse)
		_rim.border_color = Color(Color.WHITE, strength)
		draw_style_box(_rim, rect.grow(1.0))
		for j in 4:
			var t := clampf((_phase - 0.036 * i - 0.094 * j) / 0.46, 0.0, 1.0)
			if t <= 0.0 or t >= 1.0:
				continue
			var corner := Vector2(0.09 if j % 2 == 0 else 0.91, 0.91 if (i + j) % 3 == 0 else 0.14)
			var star := rect.position + rect.size * corner - Vector2(0, 0.21 * t * rect.size.y)
			var radius := sin(t * PI) * rect.size.x * (0.124 if j < 2 else 0.077)
			_star(star, radius, tint)


func _star(at: Vector2, radius: float, color: Color) -> void:
	# Tiny stars at the two endpoints can collapse to zero-area triangles.
	if radius < 1.5:
		return
	var points := PackedVector2Array()
	for i in 8:
		var offset := Vector2.from_angle(i * PI * 0.25) * radius * (1.0 if i % 2 == 0 else 0.23)
		points.append(at + offset * Vector2(0.74, 1.0))
	draw_colored_polygon(points, color)
	for i in points.size():
		points[i] = at.lerp(points[i], 0.71)
	draw_colored_polygon(points, Color.WHITE)
