extends Control

enum DepthFoil { BACKGROUND, ARTWORK, FULL_FACE }

const CARD_FILL := 0.86
const SLOT_ASPECT := 630.0 / 880.0
const RESPONSE_SPEED := 16.0
const DEPTH_VIEW := preload("res://game/cards/card_depth_viewport.gd")
const MAX_DEPTH_VIEW_EDGE := 1024.0
const DEPTH_VIEW_SAMPLE_SCALE := 1.35

@export var card_face: Texture2D
@export var artwork_window := Rect2(0.085, 0.103, 0.83, 0.369)
@export var drop_shadow := Color(0.006, 0.009, 0.017, 0.55)
@export var limit_to_texture_resolution := true

@onready var _surface: ColorRect = $Surface
@onready var _material := _surface.material as ShaderMaterial

var _touch_index := -1
var _target_tilt := Vector2.ZERO
var _tilt := Vector2.ZERO
var _target_pointer := Vector2(0.5, 0.5)
var _pointer := Vector2(0.5, 0.5)
var _target_hover := 0.0
var _hover := 0.0
var _response_speed := RESPONSE_SPEED
var _face_size := Vector2(SLOT_ASPECT, 1.0)
var _card_fill := CARD_FILL
var _depth_view: DEPTH_VIEW
var _reference_mask: Texture2D
var _cosmos_mask: Texture2D
var _reference_grain: Texture2D
var _reference_glitter: Texture2D
var _foil_kind := 0


func _ready() -> void:
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(_update_card_fill)
	get_viewport().size_changed.connect(_update_card_fill)
	visibility_changed.connect(_update_depth_view)
	set_process(false)
	set_process_input(false)
	_material.set_shader_parameter("drop_shadow",
		Vector4(drop_shadow.r, drop_shadow.g, drop_shadow.b, drop_shadow.a))
	_material.set_shader_parameter("use_depth_view", false)
	_apply_artwork()


func set_sample(texture: Texture2D, window: Rect2) -> void:
	_clear_depth_view()
	_clear_parallax_layers()
	card_face = texture
	artwork_window = window
	_apply_artwork()
	_reset_tilt()


func set_preview_perspective(degrees: float, tilt_strength := 0.45, response_speed := RESPONSE_SPEED) -> void:
	_material.set_shader_parameter("reference_fov", degrees)
	_material.set_shader_parameter("reference_tilt_strength", clampf(tilt_strength, 0.0, 0.75))
	_response_speed = maxf(response_speed, 0.01)


func set_foil_profile(profile: Vector4, preview_on_parallax := false, depth_foil := DepthFoil.BACKGROUND) -> void:
	_foil_kind = roundi(profile.x)
	_material.set_shader_parameter("foil_profile", profile)
	_update_reference_noise()
	_material.set_shader_parameter("preview_foil_on_parallax", preview_on_parallax)
	_material.set_shader_parameter("depth_foil", depth_foil if _depth_view != null else DepthFoil.BACKGROUND)
	if _depth_view != null:
		_depth_view.set_cosmos(_foil_kind == 3 and not preview_on_parallax and depth_foil == DepthFoil.BACKGROUND)
		_update_depth_view()


func set_lighting_layer_weights(weights: Vector3) -> void:
	_material.set_shader_parameter("lighting_layer_weights", weights)
	if _depth_view != null:
		_depth_view.set_film_weight(weights.x)
		_update_depth_view()


func set_cosmos_layers(bottom: Texture2D, middle: Texture2D, top: Texture2D, mask: Texture2D) -> void:
	_set_cosmos_textures(bottom, middle, top)
	_cosmos_mask = mask
	_update_reference_mask()
	_material.set_shader_parameter("use_cosmos_layers", bottom != null and middle != null and top != null and mask != null)


func set_parallax_cosmos(bottom: Texture2D, middle: Texture2D, top: Texture2D) -> void:
	# The moving opaque layers provide the mask for this version.
	_set_cosmos_textures(bottom, middle, top)
	_material.set_shader_parameter("parallax_cosmos_enabled", bottom != null and middle != null and top != null)


func _set_cosmos_textures(bottom: Texture2D, middle: Texture2D, top: Texture2D) -> void:
	_material.set_shader_parameter("cosmos_bottom", bottom)
	_material.set_shader_parameter("cosmos_middle", middle)
	_material.set_shader_parameter("cosmos_top", top)
	if _depth_view != null:
		_depth_view.set_cosmos_textures(bottom, middle, top)
		_update_depth_view()


func set_reference_textures(foil: Texture2D, mask: Texture2D, grain: Texture2D, glitter: Texture2D) -> void:
	_material.set_shader_parameter("reference_foil", foil)
	_reference_mask = mask
	_update_reference_mask()
	_reference_grain = grain
	_reference_glitter = glitter
	_update_reference_noise()
	_material.set_shader_parameter("has_reference_foil", foil != null)
	_material.set_shader_parameter("has_reference_mask", mask != null)
	_material.set_shader_parameter("has_reference_grain", grain != null)
	_material.set_shader_parameter("has_reference_glitter", glitter != null)


func _update_reference_noise() -> void:
	# V and Shiny V use grain. Other foil styles can use glitter.
	var use_grain := _foil_kind == 7 or _foil_kind == 9
	_material.set_shader_parameter("reference_noise", _reference_grain if use_grain else _reference_glitter)


func _update_reference_mask() -> void:
	# Both shader branches share a sampler to fit WebGL's texture unit limit.
	_material.set_shader_parameter("reference_mask", _reference_mask if _reference_mask != null else _cosmos_mask)


func set_reference_style(enabled: bool, variant: int, art_layout: int) -> void:
	_material.set_shader_parameter("has_reference_style", enabled)
	_material.set_shader_parameter("reference_variant", variant)
	_material.set_shader_parameter("reference_art_layout", art_layout)


func set_parallax_layers(background: Texture2D, subject: Texture2D, foreground: Texture2D,
		layout: Array[Rect2], depth: Vector3, subject_in_front := false) -> void:
	var slots := [&"parallax_background", &"parallax_subject", &"parallax_foreground"]
	var textures: Array[Texture2D] = [background, subject, foreground]
	for index in range(slots.size()):
		var rect := layout[index]
		_material.set_shader_parameter(slots[index], textures[index])
		_material.set_shader_parameter(String(slots[index]) + "_rect",
			Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	_material.set_shader_parameter("parallax_depth", depth)
	_material.set_shader_parameter("parallax_subject_in_front", subject_in_front)
	_material.set_shader_parameter("has_parallax_layers", true)


func set_depth_layers(layers: Array[Texture2D], layout: Array[Rect2], depth: Vector3,
		face_mask: Vector4, feather_artwork_window: bool, layer_window: Rect2, keepout: Rect2,
		print_mask: Texture2D = null) -> void:
	_depth_view = DEPTH_VIEW.new()
	_depth_view.name = "CardDepthViewport"
	add_child(_depth_view)
	_depth_view.configure(card_face, layer_window, layers, layout, depth, keepout, print_mask)
	_depth_view.set_cosmos_textures(_material.get_shader_parameter("cosmos_bottom"),
		_material.get_shader_parameter("cosmos_middle"), _material.get_shader_parameter("cosmos_top"))
	# The 2D and 3D paths are exclusive. Foil follows both visible cutouts in depth order.
	var has_prop := print_mask != null and layers.size() > 2
	_material.set_shader_parameter("depth_has_prop", has_prop)
	if has_prop:
		var prop := layout[2]
		_material.set_shader_parameter("parallax_foreground", layers[2])
		_material.set_shader_parameter("parallax_foreground_rect", Vector4(prop.position.x,
			prop.position.y, prop.size.x, prop.size.y))
		_material.set_shader_parameter("depth_prop_z", depth.z)
	if print_mask != null and layers.size() > 1:
		var subject := layout[1]
		_material.set_shader_parameter("parallax_subject", layers[1])
		_material.set_shader_parameter("parallax_subject_rect", Vector4(subject.position.x,
			subject.position.y, subject.size.x, subject.size.y))
	_material.set_shader_parameter("depth_registration", _depth_view.registration)
	_material.set_shader_parameter("depth_has_registration", _depth_view.registration != null)
	_material.set_shader_parameter("depth_view", _depth_view.get_texture())
	_material.set_shader_parameter("depth_view_tilt", DEPTH_VIEW.TILT_LIMIT * PI / 180.0)
	_material.set_shader_parameter("depth_cosmos_face_mask", face_mask)
	_material.set_shader_parameter("depth_cosmos_subject_z", depth.y)
	_material.set_shader_parameter("depth_feather_artwork_window", feather_artwork_window)
	_material.set_shader_parameter("depth_artwork_bounds",
		Vector4(layer_window.position.x, layer_window.position.y, layer_window.end.x, layer_window.end.y))
	_material.set_shader_parameter("depth_artwork_keepout", Vector4(keepout.position.x, keepout.position.y, keepout.end.x, keepout.end.y))
	_material.set_shader_parameter("depth_has_print_mask", print_mask != null)
	_material.set_shader_parameter("depth_print_mask", print_mask)
	_material.set_shader_parameter("use_depth_view", true)
	_update_card_fill()


func _clear_depth_view() -> void:
	if _depth_view == null:
		return
	_material.set_shader_parameter("use_depth_view", false)
	_material.set_shader_parameter("depth_foil", DepthFoil.BACKGROUND)
	_material.set_shader_parameter("depth_view", null)
	_material.set_shader_parameter("depth_has_prop", false)
	_material.set_shader_parameter("parallax_foreground", null)
	_material.set_shader_parameter("parallax_subject", null)
	_material.set_shader_parameter("depth_registration", null)
	_material.set_shader_parameter("depth_has_registration", false)
	_material.set_shader_parameter("depth_print_mask", null)
	_material.set_shader_parameter("depth_has_print_mask", false)
	_depth_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	remove_child(_depth_view)
	_depth_view.queue_free()
	_depth_view = null


func _clear_parallax_layers() -> void:
	_material.set_shader_parameter("has_parallax_layers", false)
	_material.set_shader_parameter("parallax_cosmos_enabled", false)
	_material.set_shader_parameter("parallax_background", null)
	_material.set_shader_parameter("parallax_subject", null)
	_material.set_shader_parameter("parallax_foreground", null)


func set_radiant_glow(color_srgb: Vector3) -> void:
	_material.set_shader_parameter("radiant_card_glow", color_srgb)


func set_reverse_brightness(brightness: float) -> void:
	_material.set_shader_parameter("reference_reverse_brightness", brightness)


func _apply_artwork() -> void:
	_material.set_shader_parameter("card_face", card_face)
	_material.set_shader_parameter("has_card_face", card_face != null)
	_material.set_shader_parameter("artwork_bounds", Vector4(artwork_window.position.x, artwork_window.position.y,
		artwork_window.end.x, artwork_window.end.y))
	if card_face != null:
		var aspect := card_face.get_size().aspect()
		_face_size = Vector2(minf(aspect, SLOT_ASPECT), minf(1.0, SLOT_ASPECT / aspect))
	_material.set_shader_parameter("face_size", _face_size)
	_update_card_fill()


func _update_card_fill() -> void:
	_card_fill = CARD_FILL
	if card_face != null:
		var pixel_transform := get_viewport().get_final_transform() * get_global_transform_with_canvas()
		var screen_size := size * pixel_transform.get_scale().abs()
		var projected_size := screen_size * _face_size / Vector2(SLOT_ASPECT, 1.0)
		if projected_size.x > 0.0 and projected_size.y > 0.0:
			if limit_to_texture_resolution and not OS.has_feature("mobile"):
				var available_fill := card_face.get_size() / projected_size
				_card_fill = minf(CARD_FILL, minf(available_fill.x, available_fill.y))
			_material.set_shader_parameter("radiant_card_size", projected_size * _card_fill)
			if _depth_view != null:
				var longest_edge := maxf(screen_size.x, screen_size.y)
				var resolution_scale := minf(DEPTH_VIEW_SAMPLE_SCALE, MAX_DEPTH_VIEW_EDGE / longest_edge)
				var resolution := Vector2i((screen_size * resolution_scale).round()).max(Vector2i(2, 2))
				var height_fraction := _card_fill * _face_size.y
				var card_pixels := Vector2(card_face.get_size().aspect(), 1.0) * screen_size.y * height_fraction
				_material.set_shader_parameter("depth_view_aspect", float(resolution.x) / resolution.y)
				_depth_view.fit(resolution, height_fraction, card_pixels)
				_update_depth_view()
	_material.set_shader_parameter("card_fill", _card_fill)


func _update_depth_view() -> void:
	if _depth_view == null:
		return
	if is_visible_in_tree():
		_depth_view.show_pose(_tilt, _pointer, _hover)
	else:
		_depth_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _has_point(point: Vector2) -> bool:
	var hit_size := size * _card_fill * _face_size / Vector2(SLOT_ASPECT, 1.0)
	return Rect2((size - hit_size) * 0.5, hit_size).grow(4.0).has_point(point)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and _touch_index < 0:
		_touch_index = event.index
		set_process_input(true)
		_point_at(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _touch_index < 0 and event.device != InputEvent.DEVICE_ID_EMULATION:
		_point_at(event.position)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and event.index == _touch_index:
		var local_event := make_input_local(event) as InputEventScreenDrag
		_point_at(local_event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and event.index == _touch_index and (not event.pressed or event.canceled):
		_reset_tilt()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_reset_tilt()


func _on_mouse_exited() -> void:
	if _touch_index < 0:
		_reset_tilt()


func _point_at(position: Vector2) -> void:
	if size.x > 0.0 and size.y > 0.0:
		_target_pointer = (position / size).clamp(Vector2.ZERO, Vector2.ONE)
		_target_tilt = ((_target_pointer - Vector2(0.5, 0.5)) * (2.0 / _card_fill)).clamp(-Vector2.ONE, Vector2.ONE)
		_target_hover = 1.0
		set_process(true)


func _reset_tilt() -> void:
	_touch_index = -1
	set_process_input(false)
	_target_tilt = Vector2.ZERO
	_target_pointer = Vector2(0.5, 0.5)
	_target_hover = 0.0
	if is_node_ready():
		set_process(true)


func _process(delta: float) -> void:
	var response := 1.0 - exp(-_response_speed * delta)
	_tilt = _tilt.lerp(_target_tilt, response)
	_pointer = _pointer.lerp(_target_pointer, response)
	_hover = lerpf(_hover, _target_hover, response)
	if _tilt.distance_squared_to(_target_tilt) < 0.000001 \
			and _pointer.distance_squared_to(_target_pointer) < 0.000001 and absf(_hover - _target_hover) < 0.001:
		_tilt = _target_tilt
		_pointer = _target_pointer
		_hover = _target_hover
		set_process(false)
	_material.set_shader_parameter("tilt", _tilt)
	_material.set_shader_parameter("pointer_uv", _pointer)
	_material.set_shader_parameter("hover_strength", _hover)
	_update_depth_view()
