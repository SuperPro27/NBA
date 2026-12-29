extends RefCounted

const ACTIVE_TWEEN := &"collection_press_tween"
const APPEAR_TWEEN := &"collection_appear_tween"
const TAP_RING := preload("res://assets/vfx/collection_tap_ring.gdshader")
const TAP_DIAMETER := 368.0
const TAP_DURATION := 0.25
const SHEET_SETTLE := 0.25
const SCRIM_IN := 0.133
const SCRIM_OUT := 0.117


static func bind_press(button: BaseButton, reference_motion := false) -> void:
	var on_down := _press.bind(button, true, reference_motion)
	if button.visibility_changed.is_connected(_reset_hidden.bind(button)):
		return
	button.offset_transform_enabled = true
	button.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	button.offset_transform_visual_only = true
	button.button_down.connect(on_down)
	button.button_up.connect(_press.bind(button, false, reference_motion))
	button.mouse_exited.connect(_press.bind(button, false, reference_motion))
	button.visibility_changed.connect(_reset_hidden.bind(button))
	var tree := Engine.get_main_loop() as SceneTree
	var settings := tree.root.get_node_or_null("AppSettings") if tree != null else null
	if settings != null and not button.pressed.is_connected(settings.play_ui_feedback):
		button.pressed.connect(settings.play_ui_feedback)


static func bind_reference_press(button: BaseButton) -> void:
	bind_press(button, true)


static func _reset_hidden(button: BaseButton) -> void:
	if not button.is_visible_in_tree():
		reset_press(button)


static func reset_press(button: BaseButton) -> void:
	_kill_press(button)
	button.offset_transform_scale = Vector2.ONE


static func _kill_appear(item: Control) -> void:
	if item.has_meta(APPEAR_TWEEN):
		var previous := item.get_meta(APPEAR_TWEEN) as Tween
		if previous != null and previous.is_valid():
			previous.kill()
		item.remove_meta(APPEAR_TWEEN)


static func animate_in(item: Control, duration := 0.18) -> void:
	_kill_appear(item)
	item.modulate.a = 0.0
	var tween := item.create_tween()
	tween.tween_property(item, ^"modulate:a", 1.0, duration)
	item.set_meta(APPEAR_TWEEN, tween)
	tween.finished.connect(item.remove_meta.bind(APPEAR_TWEEN))


static func animate_reference_overlay(panel: Control, scrim: ColorRect, rises_from_bottom: bool,
		delay := 0.075, duration := 0.0) -> void:
	_kill_appear(panel)
	var shader := scrim.material as ShaderMaterial if scrim != null else null
	var settle := duration if duration > 0.0 else (SHEET_SETTLE if rises_from_bottom else 0.10)
	var reduced := DisplayServer.get_name() == "headless"
	var travel := panel.size.y * 0.50 if rises_from_bottom else 0.0
	panel.offset_transform_enabled = true
	panel.offset_transform_visual_only = true
	panel.offset_transform_position = Vector2.ZERO if reduced else Vector2(0.0, travel)
	panel.modulate.a = 1.0 if reduced else 0.0
	if scrim != null:
		scrim.modulate.a = 1.0
	if shader != null:
		shader.set_shader_parameter(&"fade", 1.0 if reduced else 0.0)
	if reduced:
		return
	# The scrim leads by two frames. The sheet loses ~37% of its remaining
	# travel every 1/60 s and reaches full opacity before settling.
	var start := delay + (0.033 if rises_from_bottom else 0.0)
	var tween := panel.create_tween().set_parallel(true)
	if rises_from_bottom:
		tween.tween_property(panel, ^"offset_transform_position", Vector2.ZERO, settle) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT).set_delay(start)
	tween.tween_property(panel, ^"modulate:a", 1.0, minf(settle, 0.133)).set_delay(start)
	if shader != null:
		tween.tween_method(func(alpha: float) -> void: shader.set_shader_parameter(&"fade", alpha),
			0.0, 1.0, SCRIM_IN).set_delay(delay)
	elif scrim != null and not scrim.is_ancestor_of(panel):
		scrim.modulate.a = 0.0
		tween.tween_property(scrim, ^"modulate:a", 1.0, SCRIM_IN).set_delay(delay)
	panel.set_meta(APPEAR_TWEEN, tween)
	tween.finished.connect(panel.remove_meta.bind(APPEAR_TWEEN))


static func animate_reference_overlay_exit(panel: Control, scrim: ColorRect, completed: Callable,
		slides_down := true) -> void:
	_kill_appear(panel)
	if DisplayServer.get_name() == "headless":
		completed.call()
		return
	var shader := scrim.material as ShaderMaterial if scrim != null else null
	var tween := panel.create_tween().set_parallel(true)
	if slides_down:
		# A short hold lets the pressed control recover before the whole sheet clears.
		var parent := panel.get_parent_control()
		var travel := maxf(panel.size.y, parent.size.y - panel.position.y) if parent != null else panel.size.y
		tween.tween_property(panel, ^"offset_transform_position", Vector2(0.0, travel), 0.05).set_delay(0.067)
	else:
		tween.tween_property(panel, ^"modulate:a", 0.0, 0.083).set_delay(0.034)
	if shader != null:
		var start := float(shader.get_shader_parameter(&"fade"))
		tween.tween_method(func(alpha: float) -> void: shader.set_shader_parameter(&"fade", alpha),
			start, 0.0, SCRIM_OUT)
	elif scrim != null and not scrim.is_ancestor_of(panel):
		tween.tween_property(scrim, ^"modulate:a", 0.0, SCRIM_OUT)
	panel.set_meta(APPEAR_TWEEN, tween)
	tween.finished.connect(panel.remove_meta.bind(APPEAR_TWEEN))
	tween.finished.connect(completed)


static func cancel_overlay_motion(panel: Control) -> void:
	_kill_appear(panel)


static func _press(button: BaseButton, down: bool, reference_motion: bool) -> void:
	if not button.is_visible_in_tree():
		return
	if down:
		var point := button.get_local_mouse_position()
		if not Rect2(Vector2.ZERO, button.size).has_point(point):
			point = button.size * 0.5
		show_tap_at(button, point)
	if not down and button.offset_transform_scale.is_equal_approx(Vector2.ONE) and not button.has_meta(ACTIVE_TWEEN):
		return
	_kill_press(button)
	var pressed_scale := 0.90 if reference_motion else 0.96
	var duration := 0.05 if down else 0.10
	var tween := button.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, ^"offset_transform_scale", Vector2.ONE * (pressed_scale if down else 1.0), duration)
	button.set_meta(ACTIVE_TWEEN, tween)
	tween.finished.connect(button.remove_meta.bind(ACTIVE_TWEEN))


## Anchor feedback to the original touch even when the control scrolls or disappears.
## Successful activation alone triggers the audio and haptic feedback in bind_press.
static func show_tap_at(control: Control, local_point: Vector2) -> void:
	if DisplayServer.get_name() == "headless" or not control.is_visible_in_tree():
		return
	var layer := CanvasLayer.new()
	layer.name = "CollectionTapFeedback"
	layer.layer = 90
	var ring := ColorRect.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.size = Vector2.ONE * TAP_DIAMETER
	ring.position = control.get_global_transform_with_canvas() * local_point - ring.size * 0.5
	var shader := ShaderMaterial.new()
	shader.shader = TAP_RING
	ring.material = shader
	layer.add_child(ring)
	control.get_viewport().add_child(layer)
	var tween := layer.create_tween()
	tween.tween_method(func(progress: float) -> void: shader.set_shader_parameter(&"progress", progress),
		0.0, 1.0, TAP_DURATION)
	tween.finished.connect(layer.queue_free)


static func _kill_press(button: BaseButton) -> void:
	if button.has_meta(ACTIVE_TWEEN):
		var previous := button.get_meta(ACTIVE_TWEEN) as Tween
		if previous != null and previous.is_valid():
			previous.kill()
		button.remove_meta(ACTIVE_TWEEN)
