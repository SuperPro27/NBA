extends Control

const Booster := preload("res://game/cards/openpack_booster.gd")
const CardPreview := preload("res://game/cards/card_preview.gd")
const CardScene := preload("res://game/cards/card_preview.tscn")
const Inspection := preload("res://game/ui/components/openpack_card_inspection.gd")
const StackRenderer := preload("res://game/ui/components/openpack_stack_renderer.gd")
const CARD_FILL := Inspection.CARD_FILL

var _cards: Array[Dictionary] = []
var _faces: Array[Texture2D] = []
var _card_ids: Array[String] = []
var _front: CardPreview
var _material: ShaderMaterial
var _stack: StackRenderer
var _guide: Control
var _pointer_on_stage := Vector2.ZERO
var _tilt := Vector2.ZERO
var _tilt_goal := Vector2.ZERO
var _pointer_uv := Inspection.CENTER_UV
var _pointer_goal := Inspection.CENTER_UV
var _light := 0.0
var _light_goal := 0.0
var _exposure := 0.0
var _exposure_goal := 0.0


func _ready() -> void:
	_stack = StackRenderer.new()
	_stack.name = "RemainingStack"
	_stack.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_stack)
	# The padded slot can move its origin offscreen while the card is still visible.
	# Give both custom drawings the full card bounds so canvas culling tracks the face.
	_stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_front = CardScene.instantiate()
	_front.name = "FrontCard"
	_front.mouse_filter = MOUSE_FILTER_IGNORE
	_front.limit_to_texture_resolution = false
	_front.drop_shadow.a = 0.0
	add_child(_front)
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_material = (_front.get_node("Surface") as ColorRect).material as ShaderMaterial
	_guide = Control.new()
	_guide.name = "PointerGuide"
	_guide.mouse_filter = MOUSE_FILTER_IGNORE
	_guide.draw.connect(_draw_guide)
	add_child(_guide)
	_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reset_pose()
	hide()


func show_cards(cards: Array[Dictionary], faces: Array[Texture2D]) -> void:
	_cards = cards
	_faces = faces
	_card_ids.clear()
	for card in _cards:
		_card_ids.append(String(card["id"]))
	_stack.track_cards(_cards, func(index: int) -> Texture2D: return _faces[index])
	reset_pose()
	_apply_front()
	show()


func clear_cards() -> void:
	hide()
	reset_pose()
	_cards.clear()
	_faces.clear()
	_card_ids.clear()
	_front.set_sample(null, Rect2())
	_front.set_process(false)


func update_face(id: String, texture: Texture2D) -> void:
	var index := _card_ids.find(id)
	if index < 0:
		return
	_faces[index] = texture
	if index == 0:
		_apply_front()
	elif _stack.visible:
		_stack.queue_redraw()


func get_front_texture() -> Texture2D:
	return _front.card_face


func get_card_ids() -> Array[String]:
	return _card_ids.duplicate()


## Bounds in the registration panel's coordinates, excluding the shader's padding.
func get_face_rect() -> Rect2:
	var face_size := size * CARD_FILL
	return Rect2(position + (size - face_size) * 0.5, face_size)


func hover_pose(point: Vector2) -> void:
	if not get_face_rect().has_point(point):
		release_pose()
		return
	_track_pointer(point, 0.55)
	_tilt_goal = Inspection.hover_tilt(_pointer_goal)
	_set_exposure(Inspection.hover_exposure(_tilt_goal))


func drag_pose(point: Vector2, press: Vector2, expose_stack: bool) -> void:
	_track_pointer(point, 0.86)
	_tilt_goal = Inspection.drag_tilt(point - press, size * CARD_FILL, _pointer_goal)
	_set_exposure(Inspection.drag_exposure(_tilt_goal) if expose_stack else 0.0)


func release_pose() -> void:
	_tilt_goal = Vector2.ZERO
	_pointer_goal = Inspection.CENTER_UV
	_light_goal = 0.0
	_exposure_goal = 0.0


func reset_pose() -> void:
	release_pose()
	_tilt = Vector2.ZERO
	_pointer_uv = Inspection.CENTER_UV
	_light = 0.0
	_exposure = 0.0
	_stack.hide()
	_guide.hide()
	_write_pose()
	set_process(false)


func _track_pointer(point: Vector2, intensity: float) -> void:
	_pointer_on_stage = point
	_pointer_goal = Inspection.pointer_uv(point - position, size)
	_light_goal = intensity
	_guide.show()
	set_process(true)


func _set_exposure(amount: float) -> void:
	_exposure_goal = amount
	if _exposure_goal > 0.0:
		_stack.show()


func _apply_front() -> void:
	Inspection.apply_style(_front, _material, _faces[0], Booster.tier_of(_cards[0]))
	_write_pose()


func _write_pose() -> void:
	Inspection.write_pose(_material, _tilt, _pointer_uv, _light)
	Inspection.write_shadow(_material, _front.drop_shadow, _tilt, _exposure)


func _process(delta: float) -> void:
	var pose_response := 1.0 - exp(-Inspection.POSE_SPEED * delta)
	var feedback_response := 1.0 - exp(-Inspection.FEEDBACK_SPEED * delta)
	_tilt = _tilt.lerp(_tilt_goal, pose_response)
	_pointer_uv = _pointer_uv.lerp(_pointer_goal, feedback_response)
	_light = lerpf(_light, _light_goal, feedback_response)
	_exposure = lerpf(_exposure, _exposure_goal, feedback_response)
	if _light_goal == 0.0 and _light < 0.01:
		_light = 0.0
		_pointer_uv = Inspection.CENTER_UV
		_guide.hide()
	if _exposure_goal == 0.0 and _exposure < 0.01:
		_exposure = 0.0
		_stack.hide()
	if _light_goal == 0.0 and _light == 0.0 and _exposure == 0.0 and _tilt.length_squared() < 0.00001:
		_tilt = Vector2.ZERO
		set_process(false)
	_write_pose()
	if _guide.visible:
		_guide.queue_redraw()
	if _stack.visible:
		_stack.show_pose(_front, 0, _tilt, _pointer_uv.y, _exposure)


func _draw_guide() -> void:
	var stage_size := (get_parent() as Control).size
	var units := minf(stage_size.x / 375.0, stage_size.y / 812.0)
	Inspection.draw_guide(_guide, _pointer_on_stage - position, _light, units)
