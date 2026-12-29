extends Control

const Booster := preload("res://game/cards/openpack_booster.gd")
const CardPreview := preload("res://game/cards/card_preview.gd")
const Inspection := preload("res://game/ui/components/openpack_card_inspection.gd")
const CARD_BACK := preload("res://assets/cards/backs/openpack.jpg")
const CORNER_RADIUS := 0.027
const CORNER_STEPS := 5
const EDGE_SECTIONS := 12
const ART_CROP := 0.115

class CardProjection:
	var face: Vector2
	var basis: Basis
	var distance: float
	var pixels: Vector2
	var center: Vector2

	func project(point: Vector2, depth: float) -> Vector2:
		var local := point / face
		var camera := basis * Vector3(local.x, local.y, depth)
		return face * Vector2(camera.x, camera.y) * (distance / (distance + camera.z))

	func to_canvas(point: Vector2, depth: float) -> Vector2:
		return center + project(point, depth) * pixels


var card_thickness := Inspection.DEFAULT_THICKNESS
var card_spacing := Inspection.DEFAULT_SPACING

var _cards: Array[Dictionary] = []
var _texture_at: Callable
var _front: CardPreview
var _active := 0
var _tilt := Vector2.ZERO
var _pointer_y := 0.5
var _exposure := 0.0
var _projection := CardProjection.new()


func track_cards(cards: Array[Dictionary], texture_at: Callable) -> void:
	_cards = cards
	_texture_at = texture_at


func show_pose(front: CardPreview, index: int, tilt: Vector2, pointer_y: float, exposure: float) -> void:
	_front = front
	_active = index
	_tilt = tilt
	_pointer_y = pointer_y
	_exposure = exposure
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_front) or _active >= _cards.size() or _exposure <= 0.01 or absf(_tilt.x) <= 0.02:
		return
	var material := (_front.get_node("Surface") as ColorRect).material as ShaderMaterial
	_fit_projection(_front, material)
	var direction := signf(_tilt.x)
	var outline := _near_outline(_projection.face, direction)
	var alpha := smoothstep(0.01, 0.44, _exposure)
	var stride := card_thickness + card_spacing * _exposure
	for index in range(_cards.size() - 1, _active - 1, -1):
		var tier := Booster.tier_of(_cards[index])
		var depth := (index - _active) * stride
		_draw_card_body(outline, depth, tier, alpha)
		if index > _active:
			var artwork := _texture_at.call(index) as Texture2D
			_draw_art_strip(outline, depth, direction, artwork if artwork != null else CARD_BACK, alpha)


func _fit_projection(preview: CardPreview, material: ShaderMaterial) -> void:
	# Use the same camera and fit as the card face so the rounded side wall meets its outline.
	var face: Vector2 = material.get_shader_parameter(&"face_size")
	var fov: float = material.get_shader_parameter(&"reference_fov")
	var strength: float = material.get_shader_parameter(&"reference_tilt_strength")
	var fill: float = material.get_shader_parameter(&"card_fill")
	var angles := _tilt * strength * face / face.length()
	var yaw := -angles.x
	var pitch := angles.y
	var right := Vector3(cos(yaw), 0.0, sin(yaw))
	var down := Vector3(sin(yaw) * sin(pitch), cos(pitch), -cos(yaw) * sin(pitch))
	_projection.face = face
	_projection.basis = Basis(right, down, right.cross(down))
	_projection.distance = 0.5 * (1.0 + 1.0 / tan(deg_to_rad(fov) * 0.5))
	var margin := minf(_tilt.length(), 1.0)
	var extent := face * 0.5 + Vector2.ONE * 0.025 * margin
	var bounds := Vector2.ZERO
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		bounds = bounds.max(_projection.project(extent * corner, 0.0).abs())
	var slot := Vector2(CardPreview.SLOT_ASPECT, 1.0)
	var fit := slot * (0.5 - 0.023 * margin) / (fill * bounds)
	_projection.center = preview.position + preview.size * 0.5
	_projection.pixels = preview.size * fill / slot * minf(1.0, minf(fit.x, fit.y))


func _near_outline(face: Vector2, direction: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var corner := face * 0.5 - Vector2.ONE * CORNER_RADIUS
	for step in CORNER_STEPS + 1:
		var angle := lerpf(-PI * 0.5, 0.0, float(step) / CORNER_STEPS)
		points.append(Vector2(direction * (corner.x + CORNER_RADIUS * cos(angle)),
			-corner.y + CORNER_RADIUS * sin(angle)))
	for section in range(1, EDGE_SECTIONS):
		points.append(Vector2(face.x * 0.5 * direction, lerpf(-corner.y, corner.y, float(section) / EDGE_SECTIONS)))
	for step in CORNER_STEPS + 1:
		var angle := float(step) / CORNER_STEPS * PI * 0.5
		points.append(Vector2(direction * (corner.x + CORNER_RADIUS * cos(angle)),
			corner.y + CORNER_RADIUS * sin(angle)))
	return points


func _draw_card_body(outline: PackedVector2Array, depth: float, tier: int, alpha: float) -> void:
	var rim := PackedVector2Array()
	var outline_back := PackedVector2Array()
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var triangles := PackedInt32Array()
	var tint: Color = Booster.TIER_COLORS[tier]
	for point in outline:
		var along := point.y / _projection.face.y + 0.5
		var front := _projection.to_canvas(point, depth)
		var back := _projection.to_canvas(point, depth + card_thickness)
		var color := _side_color(tier, tint, along)
		rim.append(front)
		outline_back.append(back)
		vertices.append(front)
		vertices.append(back)
		colors.append(Color(color, alpha))
		colors.append(Color(color.darkened(0.16), alpha))
	for index in range(1, outline.size()):
		var edge := rim[index] - rim[index - 1]
		var wall := outline_back[index - 1] - rim[index - 1]
		if edge.cross(wall) * signf(_tilt.x) >= -0.005:
			continue
		var start := (index - 1) * 2
		triangles.append_array(PackedInt32Array([start, start + 1, start + 3, start, start + 3, start + 2]))
	if not triangles.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), triangles, vertices, colors)
	var pixel := _projection.pixels.y / 420.0
	var specular := Color("#fffaf0").lerp(tint, 0.20 if tier >= 2 else 0.05)
	draw_polyline(rim, Color(specular, alpha * 0.82), 0.90 * pixel, true)
	draw_polyline(outline_back, Color(tint.darkened(0.42), alpha * 0.57), 0.67 * pixel, true)


func _side_color(tier: int, tint: Color, along: float) -> Color:
	var glint := 1.0 - smoothstep(0.08, 0.45, absf(along - _pointer_y))
	if tier < 2:
		return Color("#dbd9d2").lerp(Color("#fffdf3"), 0.66 + glint * 0.24).lerp(tint, 0.07)
	if tier <= 3:
		var reflection := 0.53 + 0.32 * cos((along - _pointer_y * 0.28) * TAU)
		return Color("#a8b9d3").lerp(Color("#fbfeff"), reflection).lerp(tint, 0.14 + glint * 0.08)
	var hue := fposmod(along * 1.24 + _pointer_y * 0.27 + tint.h * 0.45, 1.0)
	var spectrum := Color.from_hsv(hue, 0.42 + 0.27 * glint, 0.98)
	return Color("#e3e8f1").lerp(spectrum, 0.78).lerp(tint, 0.12)


func _draw_art_strip(outline: PackedVector2Array, depth: float, direction: float, texture: Texture2D, alpha: float) -> void:
	var polygon := PackedVector2Array()
	var uvs := PackedVector2Array()
	var inset := Vector2(_projection.face.x * ART_CROP * direction, 0.0)
	for point in outline:
		polygon.append(_projection.to_canvas(point, depth))
		uvs.append(point / _projection.face + Vector2(0.5, 0.5))
	for index in range(outline.size() - 1, -1, -1):
		var inside := outline[index] - inset
		polygon.append(_projection.to_canvas(inside, depth))
		uvs.append(inside / _projection.face + Vector2(0.5, 0.5))
	draw_polygon(polygon, PackedColorArray([Color(1.0, 1.0, 1.0, alpha)]), uvs, texture)
