extends Control
## Native rendering and timing of OpenPack's pack.js and motion.js.

signal grabbed
signal rip_progress(strength: float)
signal tear_released(success: bool, strength: float)
signal reveal_requested

const Tear := preload("res://game/ui/components/openpack_tear.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const ART := preload("res://assets/ui/openpack/pack.webp")
const BACK_ART := preload("res://assets/ui/openpack/pack-back-hi.webp")
const SWEEP_SHADER := preload("res://assets/vfx/pack_opening/openpack_seam_sweep.gdshader")
const HINT_SHADER := preload("res://assets/vfx/pack_opening/openpack_tear_hint.gdshader")
const PACK_WIDTH := 300.0
const NO_POINTER := -2
const MOUSE_POINTER := -1
const GUIDE_LINE_Y := 0.095
const GUIDE_PRECHARGE_TIME := 0.28
const GUIDE_SWEEP_TIME := 1.23
const GUIDE_CYCLE_TIME := 1.68
const CUT_GLOW := Color("#ff43d7")
const CUT_CORE := Color("#fff0fc")
const SEAM_GLOW := Color("#72e7da")
const SEAM_CORE := Color("#edfff9")
const DRAG_DIM_IN := 0.83
const DRAG_DIM_OUT := 0.19
const DRAG_BACKGROUND_DIM := 0.44
const DRAG_FOIL_DIM := 0.38
const STRIP_PEEL_START := 0.10
const STRIP_DETACH_TIME := 0.18
const STRIP_EXIT_TIME := 0.90
const DROP_START := 0.735
const CARD_SLIDE_START := 0.92
const DROP_END := 1.12
const BATCH_PEEL_STEP := 0.19
const BATCH_DROP_START := 0.24
const BATCH_DROP_END := 0.77
const BATCH_CARD_SLIDE_START := 1.44
const BATCH_LAYER_OFFSET := Vector2(0.034, -0.021)
const REFERENCE_EXTRA_LAYERS := 2
const WRAP_COLUMNS := 18
const WRAP_ROWS := 30
const STRIP_FLIGHT := [
	# Time since the cut, travel toward the screen edges, roll, and projected span/face.
	[STRIP_DETACH_TIME, Vector2(0.0, 0.0), 18.0, Vector2(1.0, 1.0)],
	[0.20, Vector2(0.17, 0.24), 30.0, Vector2(0.76, 0.86)],
	[0.25, Vector2(0.34, 0.64), 112.0, Vector2(0.57, 0.05)],
	[0.35, Vector2(0.39, 0.82), 157.0, Vector2(0.43, -0.78)],
	[0.425, Vector2(0.50, 0.93), 195.0, Vector2(0.40, -0.80)],
	[0.575, Vector2(0.77, 1.0), 238.0, Vector2(0.39, -0.64)],
	[0.725, Vector2(0.92, 0.89), 253.0, Vector2(0.34, -0.38)],
	[0.85, Vector2(0.998, 0.68), 268.0, Vector2(0.24, -0.14)],
	[STRIP_EXIT_TIME, Vector2(1.055, 0.58), 270.0, Vector2(0.22, -0.09)],
]

@export var tear_backdrop: ColorRect
@export var inner_foil: Control
@export var flying_strip: Control

var pack_rect := Rect2():
	set(value):
		pack_rect = value
		if is_node_ready() and pack_rect.has_area():
			_layout_hint()
			_layout_sweep()
var _internal_size := Vector2.ZERO
var _tear := Tear.new()
var _pointer := NO_POINTER
var _interactive := false
var _opened := false
var _dealt := false
var _tier := 0
var _guide_enabled := false
var _hint: Label
var _sweep: ColorRect
var _sweep_bounds := Rect2()
var _guide_elapsed := 0.0
var _clock := 0.0
var _held_y := 0.0
var _after_tear := 0.0
var _extra_packs := 0
var _strip_center := Vector2.ZERO
var _body_bounds := Rect2()
var _crack_path := PackedVector2Array()
var _cut_head: GradientTexture2D
var _drag_dim := 0.0
var _rip_step := 0
var _last_pulse_ms := 0
var _gap := 0.0
var _gap_speed := 0.0
var _gap_target := 0.0
var _tick_remainder := 0.0
var _wrap_mesh := ArrayMesh.new()
var _wrap_uvs := PackedVector2Array()
var _wrap_indices := PackedInt32Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner_foil.draw.connect(_draw_inner_foil)
	flying_strip.draw.connect(_draw_flying_strip)
	_internal_size = Vector2(PACK_WIDTH, PACK_WIDTH * ART.get_height() / ART.get_width())
	_build_wrap_grid()
	_build_sweep()
	var head_gradient := Gradient.new()
	head_gradient.offsets = PackedFloat32Array([0.0, 0.30, 0.56, 1.0])
	head_gradient.colors = PackedColorArray([Color("#fff7ff"), Color("#ffceed"), Color(CUT_GLOW, 0.52), Color(CUT_GLOW, 0.0)])
	_cut_head = GradientTexture2D.new()
	_cut_head.width = 96
	_cut_head.height = 48
	_cut_head.fill = GradientTexture2D.FILL_RADIAL
	_cut_head.fill_from = Vector2(0.5, 0.5)
	_cut_head.fill_to = Vector2(1.0, 0.5)
	_cut_head.gradient = head_gradient
	_hint = Label.new()
	_hint.name = "PackTearHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.text = TextCatalog.get_ui_text(&"openpack.tear_guide")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var gradient := ShaderMaterial.new()
	gradient.shader = HINT_SHADER
	_hint.material = gradient
	add_child(_hint)
	if pack_rect.has_area():
		_layout_hint()
		_layout_sweep()
	reset()


func reset() -> void:
	_release_pointer()
	_tear.setup(_internal_size)
	_opened = false
	_dealt = false
	_interactive = false
	_after_tear = 0.0
	_extra_packs = 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gap = 0.0
	_gap_target = 0.0
	_gap_speed = 0.0
	_tick_remainder = 0.0
	_crack_path.clear()
	_guide_elapsed = 0.0
	_set_drag_dim(0.0)
	_sweep.hide()
	_hint.hide()
	inner_foil.hide()
	flying_strip.hide()
	hide()
	set_process(false)


func arm(tier: int, guide: bool) -> void:
	reset()
	_tier = clampi(tier, 0, Booster.TIER_COLORS.size() - 1)
	_guide_enabled = guide
	_clock = 0.0
	show()
	set_process(true)
	queue_redraw()


func enable_tear() -> void:
	_interactive = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_update_guide(0.0)


func set_batch_size(count: int) -> void:
	_extra_packs = maxi(0, count - 1)


func set_guide_light_theme(light: bool) -> void:
	var gradient := _hint.material as ShaderMaterial
	gradient.set_shader_parameter(&"ink_left", Color("#29466b") if light else Color("#f1faff"))
	gradient.set_shader_parameter(&"ink_right", Color("#24645d") if light else Color("#9bd9f2"))


func cancel_drag() -> void:
	if _pointer != NO_POINTER:
		_stop(Vector2.ZERO, true)


func _gui_input(event: InputEvent) -> void:
	if not _interactive or _pointer != NO_POINTER or not pack_rect.has_area():
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_start(event.position, event.index)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		_start(event.position, MOUSE_POINTER)


func _start(point: Vector2, pointer: int) -> void:
	var position_in_pack := _internal_at(point)
	var viewport_scale := (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().x
	_tear.pointer_scale = pack_rect.size.x * absf(viewport_scale) / PACK_WIDTH
	if not _tear.begin(position_in_pack):
		return
	_pointer = pointer
	_hint.hide()
	_sweep.hide()
	_guide_elapsed = 0.0
	_held_y = _idle_y()
	_rip_step = 0
	_last_pulse_ms = 0
	_gap = 0.0
	_gap_target = 0.0
	_gap_speed = 0.0
	_crack_path.clear()
	set_process_input(true)
	accept_event()
	grabbed.emit()


func _input(event: InputEvent) -> void:
	if _pointer == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion:
			_move((make_input_local(event) as InputEventMouseMotion).position)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_stop((make_input_local(event) as InputEventMouseButton).position, event.canceled)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _pointer:
		_move((make_input_local(event) as InputEventScreenDrag).position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and event.index == _pointer and (not event.pressed or event.canceled):
		_stop((make_input_local(event) as InputEventScreenTouch).position, event.canceled)
		get_viewport().set_input_as_handled()


func _move(point: Vector2) -> void:
	var position_in_pack := _internal_at(point)
	if _tear.move(position_in_pack):
		_open_seam()
		return
	if _tear.invalidated:
		_gap_target = 0.0
		rip_progress.emit(0.0)
		return
	var trace := _tear.crack_path(position_in_pack)
	if trace.size() < 2 or trace == _crack_path:
		return
	_crack_path = trace
	_gap_target = maxf(1.5, _tear.gap_width)
	# Two faint detents along a real cut. Coalesce fast motion and leave the
	# stronger snap to the successful receipt commit in OpenPackOpening.
	var step := int(_tear.tear_progress >= 0.22) + int(_tear.tear_progress >= 0.57)
	if step > _rip_step:
		_rip_step = step
		var now := Time.get_ticks_msec()
		if now - _last_pulse_ms >= 70:
			_last_pulse_ms = now
			get_node("/root/AppSettings").vibrate(8, 0.10 + step * 0.04)
	rip_progress.emit(clampf(_tear.intensity, 0.12, 1.0))
	queue_redraw()


func _stop(point: Vector2, canceled: bool) -> void:
	if not canceled:
		_move(point)
	if _pointer != NO_POINTER:
		_release_pointer()
		_tear.reset()
		_gap_target = 0.0
		tear_released.emit(false, 0.0)


func _release_pointer() -> void:
	_pointer = NO_POINTER
	set_process_input(false)


func _open_seam() -> void:
	_opened = true
	_interactive = false
	_after_tear = 0.0
	_strip_center = _polygon_bounds(_tear.small_piece).get_center()
	_body_bounds = _polygon_bounds(_tear.large_piece).grow(15.0)
	inner_foil.show()
	flying_strip.show()
	_release_pointer()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tear_released.emit(true, minf(1.0, 0.6 + _tear.peak_speed / 4.0))


func _process(delta: float) -> void:
	_clock += delta
	var cutting := _is_cutting()
	var dim_time := DRAG_DIM_IN if cutting else DRAG_DIM_OUT
	_set_drag_dim(move_toward(_drag_dim, 1.0 if cutting else 0.0, delta / dim_time))
	_tick_remainder = minf(0.1, _tick_remainder + delta)
	while _tick_remainder >= 1.0 / 60.0:
		_gap_speed = (_gap_speed + (_gap_target - _gap) * 0.18) * 0.70
		_gap += _gap_speed
		_tick_remainder -= 1.0 / 60.0
	if _opened:
		_after_tear += delta
		inner_foil.queue_redraw()
		flying_strip.queue_redraw()
		var cascade := float(_extra_packs) * BATCH_PEEL_STEP
		var deal_time := CARD_SLIDE_START
		if _extra_packs > 0:
			# Keep the three-pack pause after the last wrapper leaves.
			deal_time = BATCH_CARD_SLIDE_START + maxi(0, _extra_packs - REFERENCE_EXTRA_LAYERS) * BATCH_PEEL_STEP
		if _after_tear >= STRIP_EXIT_TIME + cascade:
			flying_strip.hide()
		if not _dealt and _after_tear >= deal_time:
			_dealt = true
			reveal_requested.emit()
		if _dealt and _drop_amount(_after_tear - cascade) >= 1.0:
			inner_foil.hide()
			hide()
			set_process(false)
	_update_guide(delta)
	queue_redraw()


func _is_cutting() -> bool:
	return _pointer != NO_POINTER and not _tear.invalidated and _crack_path.size() >= 2


func _set_drag_dim(amount: float) -> void:
	if amount == _drag_dim:
		return
	_drag_dim = amount
	if tear_backdrop != null:
		tear_backdrop.visible = amount > 0.0
		tear_backdrop.color.a = amount * DRAG_BACKGROUND_DIM


func _drop_amount(elapsed: float) -> float:
	var begin := BATCH_DROP_START if _extra_packs > 0 else DROP_START
	var end := BATCH_DROP_END if _extra_packs > 0 else DROP_END
	return clampf(inverse_lerp(begin, end, elapsed), 0.0, 1.0)


func _body_drop_offset(base: Transform2D, elapsed: float) -> Vector2:
	var axis := _tear.exit_axis
	var bounds := base * _body_bounds
	var trailing_edge := bounds.position + bounds.size * (Vector2.ONE - axis) * 0.5
	var travel := _distance_to_edge(Rect2(Vector2.ZERO, size), trailing_edge, axis)
	return axis * travel * pow(_drop_amount(elapsed), 2.2)


func open_mouth_position() -> Vector2:
	var base := _pack_transform()
	return base * _tear.split_pivot + _body_drop_offset(base, _after_tear)


func _update_guide(delta: float) -> void:
	var waiting := (_interactive and _pointer == NO_POINTER and _gap <= 0.25
		and _drag_dim <= 0.02 and pack_rect.has_area())
	_hint.visible = _guide_enabled and waiting
	_sweep.visible = waiting
	if waiting:
		_guide_elapsed += delta
		var motion_time := fposmod(_guide_elapsed, GUIDE_CYCLE_TIME) - GUIDE_PRECHARGE_TIME
		var motion := clampf(motion_time / GUIDE_SWEEP_TIME, 0.0, 1.0)
		var progress := -0.035 + 0.36 * motion + 0.695 * smoothstep(0.30, 1.0, motion)
		var strength := smoothstep(0.0, 0.12, motion_time) * (1.0 - smoothstep(0.89, 1.0, motion))
		var light := _sweep.material as ShaderMaterial
		light.set_shader_parameter(&"head_progress", progress)
		light.set_shader_parameter(&"head_strength", strength)
		light.set_shader_parameter(&"line_charge", smoothstep(GUIDE_PRECHARGE_TIME - 0.04, GUIDE_PRECHARGE_TIME + 0.07, _guide_elapsed))
		_sweep.position = pack_rect.position + _sweep_bounds.position * (pack_rect.size.x / PACK_WIDTH) + Vector2(0.0, _idle_y())


func _layout_hint() -> void:
	var ratio := pack_rect.size.x / PACK_WIDTH
	var font_size := roundi(19.0 * ratio)
	_hint.add_theme_font_size_override(&"font_size", font_size)
	_hint.size = Vector2(pack_rect.size.x, 29.0 * ratio)
	_hint.position = pack_rect.position - Vector2(0.0, 49.0 * ratio)
	var font := _hint.get_theme_font(&"font")
	var ink_width := font.get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var ink_left := (_hint.size.x - ink_width) * 0.5
	(_hint.material as ShaderMaterial).set_shader_parameter(&"ink_bounds", Vector2(ink_left, ink_left + ink_width))


func _build_sweep() -> void:
	var first := Vector2(0.0, GUIDE_LINE_Y * _internal_size.y)
	var last := Vector2(_internal_size.x, first.y)
	_sweep_bounds = Rect2(first, last - first).grow(34.0)
	var light := ShaderMaterial.new()
	light.shader = SWEEP_SHADER
	light.set_shader_parameter(&"draw_size", _sweep_bounds.size)
	light.set_shader_parameter(&"line_start", first - _sweep_bounds.position)
	light.set_shader_parameter(&"line_end", last - _sweep_bounds.position)
	_sweep = ColorRect.new()
	_sweep.name = "PackSeamGuide"
	_sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sweep.material = light
	add_child(_sweep)


func _layout_sweep() -> void:
	_sweep.size = _sweep_bounds.size * (pack_rect.size.x / PACK_WIDTH)
	_update_guide(0.0)


func _idle_y() -> float:
	return sin(_clock * TAU / 5.0) * 7.0 * pack_rect.size.x / PACK_WIDTH


func _internal_at(point: Vector2) -> Vector2:
	var y := _idle_y() if _pointer == NO_POINTER else _held_y
	return (point - pack_rect.position - Vector2(0.0, y)) / (pack_rect.size.x / PACK_WIDTH)


func _draw() -> void:
	if not pack_rect.has_area() or _internal_size == Vector2.ZERO:
		return
	var base := _pack_transform()
	draw_set_transform_matrix(base)
	if _opened:
		for index in range(_extra_packs, -1, -1):
			var elapsed := _after_tear - index * BATCH_PEEL_STEP
			var wrapper := _batch_transform(base, index)
			if elapsed < 0:
				draw_set_transform_matrix(wrapper)
				draw_texture_rect(ART, Rect2(Vector2.ZERO, _internal_size), false)
			elif _drop_amount(elapsed) < 1.0:
				_draw_split(wrapper, elapsed, index == 0)
	else:
		if _extra_packs > REFERENCE_EXTRA_LAYERS:
			for index in range(_extra_packs, 0, -1):
				draw_set_transform_matrix(_batch_transform(base, index))
				draw_texture_rect(ART, Rect2(Vector2.ZERO, _internal_size), false)
			draw_set_transform_matrix(base)
		_draw_intact(base)


func _batch_transform(base: Transform2D, index: int) -> Transform2D:
	# Limit the whole stack to the original three-pack footprint even on narrow screens.
	var spacing := minf(1.0, float(REFERENCE_EXTRA_LAYERS) / maxi(1, _extra_packs))
	base.origin += base.basis_xform(BATCH_LAYER_OFFSET * PACK_WIDTH * index * spacing)
	return base


func _pack_transform() -> Transform2D:
	var ratio := pack_rect.size.x / PACK_WIDTH
	var idle := _held_y if _opened or _pointer != NO_POINTER else _idle_y()
	var origin := pack_rect.position + Vector2(0.0, idle)
	return Transform2D(0.0, Vector2.ONE * ratio, 0.0, origin)


func _draw_intact(base: Transform2D) -> void:
	var wrap := Rect2(Vector2.ZERO, _internal_size)
	var crack_amount := clampf(_gap / 10.0, 0.0, 1.0)
	var pulling := _is_cutting()
	var shade := Color.WHITE.darkened(_drag_dim * DRAG_FOIL_DIM)
	if _crack_path.size() < 2 or (not pulling and crack_amount <= 0.025):
		draw_texture_rect(ART, wrap, false, shade)
		return
	var power := lerpf(0.68, 1.0, crack_amount) if pulling else crack_amount
	_draw_folding_wrapper(crack_amount, shade)
	var ribbon := Tear.ribbon(_crack_path, _gap)
	if not Geometry2D.triangulate_polygon(ribbon).is_empty():
		draw_colored_polygon(ribbon, Color(0.045, 0.055, 0.08, 0.94 * crack_amount))
	_draw_seam_light(_crack_path, lerpf(7.0, 22.0, power), power, lerpf(2.0, 9.0, power), CUT_GLOW, CUT_CORE)
	if pulling:
		var tip := _crack_path[-1]
		var guide := _remaining_guide()
		if not guide.is_empty():
			draw_line(guide[0], guide[1], Color(CUT_GLOW, 0.46), 2.0, true)
		var heading := _crack_path[-2].direction_to(tip)
		draw_set_transform_matrix(base * Transform2D(heading.angle(), tip))
		draw_texture_rect(_cut_head, Rect2(-36.0, -17.0, 72.0, 34.0), false, Color(1, 1, 1, power))


func _remaining_guide() -> PackedVector2Array:
	if not _is_cutting() or _tear.path.is_empty():
		return PackedVector2Array()
	var y := GUIDE_LINE_Y * _internal_size.y
	var origin := _tear.path[0]
	if absf(origin.y - y) >= _internal_size.y * 0.04:
		return PackedVector2Array()
	var tip := _crack_path[-1].x
	var edge := 0.0 if origin.x > _internal_size.x * 0.5 else _internal_size.x
	if absf(edge - tip) <= 10.0:
		return PackedVector2Array()
	return PackedVector2Array([Vector2(tip + signf(edge - tip) * 8.0, y), Vector2(edge, y)])


func _build_wrap_grid() -> void:
	for row in WRAP_ROWS + 1:
		var v := pow(float(row) / WRAP_ROWS, 1.27)
		for column in WRAP_COLUMNS + 1:
			_wrap_uvs.append(Vector2(float(column) / WRAP_COLUMNS, v))
			if row == WRAP_ROWS or column == WRAP_COLUMNS:
				continue
			var top := row * (WRAP_COLUMNS + 1) + column
			var bottom := top + WRAP_COLUMNS + 1
			_wrap_indices.append_array(PackedInt32Array([top, top + 1, bottom, bottom, top + 1, bottom + 1]))


func _draw_folding_wrapper(amount: float, shading: Color) -> void:
	var entrance := _crack_path[0]
	var track := _crack_path[-1] - entrance
	var tangent := track.normalized()
	var outward := tangent.orthogonal()
	if (_internal_size * 0.5 - entrance).dot(outward) > 0.0:
		outward = -outward
	var length := maxf(1.0, track.length())
	var corner_width := minf(length, PACK_WIDTH * 0.37)
	var lip_depth := _internal_size.y * GUIDE_LINE_Y
	var curl_amount := minf(1.0, amount * 1.75) * smoothstep(0.05, 0.82, length / PACK_WIDTH)
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	vertices.resize(_wrap_uvs.size())
	colors.resize(_wrap_uvs.size())
	# The corner rolls into the pouch while the seam stays anchored to the swipe.
	for index in _wrap_uvs.size():
		var point := _wrap_uvs[index] * _internal_size
		var delta := point - entrance
		var corner := curl_amount * (1.0 - smoothstep(0.0, corner_width, delta.dot(tangent)))
		var depth := clampf(delta.dot(outward) / lip_depth, 0.0, 1.0)
		var bend := lip_depth * depth * corner
		vertices[index] = point + (tangent * 0.16 - outward * 0.74) * bend
		var rim := smoothstep(0.72, 1.0, depth)
		var crease := 1.0 - smoothstep(0.06, 0.46, absf(depth - 0.51))
		var light := clampf(1.0 + corner * (0.40 * rim - 0.30 * crease), 0.68, 1.40)
		colors[index] = Color(shading.r * light, shading.g * light, shading.b * light)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = _wrap_uvs
	arrays[Mesh.ARRAY_INDEX] = _wrap_indices
	_wrap_mesh.clear_surfaces()
	_wrap_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	draw_mesh(_wrap_mesh, ART)


func _draw_split(base: Transform2D, elapsed: float, flash_on_cut: bool) -> void:
	var body := base
	body.origin += _body_drop_offset(base, elapsed)
	draw_set_transform_matrix(body)
	_draw_foil(self, _tear.large_piece)
	var mouth := _mouth_open_amount(elapsed)
	if mouth > 0.0:
		draw_polyline(_tear.seam, Color(SEAM_GLOW, 0.78 * mouth), 2.1, true)
	if elapsed < STRIP_DETACH_TIME:
		var peel := smoothstep(STRIP_PEEL_START, STRIP_DETACH_TIME, elapsed)
		draw_set_transform_matrix(base * _strip_transform(elapsed))
		_draw_foil(self, _tear.small_piece, ART, PACK_WIDTH * 0.12 * peel)
	var flash := 1.0 - smoothstep(0.065, 0.158, elapsed) if flash_on_cut else 0.0
	if flash > 0.0:
		draw_set_transform_matrix(base)
		var seam := _tear.seam
		_draw_seam_light(seam, lerpf(9.0, 36.0, flash), flash, 19.0 * flash, SEAM_GLOW, SEAM_CORE, 0.30)


func _strip_peel_transform(seconds: float) -> Transform2D:
	if seconds <= STRIP_PEEL_START:
		return Transform2D.IDENTITY
	var tangent := (_tear.seam[-1] - _tear.seam[0]).normalized()
	var outward := _tear.mover_direction
	var peel := smoothstep(STRIP_PEEL_START, STRIP_DETACH_TIME, seconds)
	var pivot := _tear.seam[-1].lerp(_tear.split_pivot, smoothstep(0.15, 0.24, seconds))
	var toss := smoothstep(0.155, 0.30, seconds)
	var rise := 0.12 * smoothstep(0.146, 0.192, seconds) + 0.82 * toss
	var drift := 0.32 * smoothstep(0.14, 0.24, seconds)
	var turn := signf(outward.cross(tangent)) * deg_to_rad(18.0) * peel
	var travel := PACK_WIDTH * (outward * rise + tangent * drift)
	return Transform2D(turn, pivot + travel) * Transform2D(0.0, -pivot)


func _strip_transform(seconds: float) -> Transform2D:
	if seconds <= STRIP_DETACH_TIME:
		return _strip_peel_transform(seconds)
	var index := 1
	while index < STRIP_FLIGHT.size() - 1 and seconds > STRIP_FLIGHT[index][0]:
		index += 1
	var from: Array = STRIP_FLIGHT[index - 1]
	var to: Array = STRIP_FLIGHT[index]
	var weight := clampf(inverse_lerp(from[0], to[0], seconds), 0.0, 1.0)
	var progress: Vector2 = from[1].lerp(to[1], weight)
	var stretch: Vector2 = from[3].lerp(to[3], weight)
	var tangent := _tear.seam[0].direction_to(_tear.seam[-1])
	var outward := _tear.mover_direction
	var along := Vector2(signf(tangent.x), 0.0) if absf(tangent.x) >= absf(tangent.y) else Vector2(0.0, signf(tangent.y))
	var up := along.orthogonal()
	if up.dot(outward) < 0.0:
		up = -up
	var launch := _strip_peel_transform(STRIP_DETACH_TIME) * _strip_center
	var frame := _flight_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, flying_strip.size)
	var apex := frame.grow(-minf(frame.size.x, frame.size.y) * 0.14)
	var travel := along * progress.x * _distance_to_edge(frame, launch, along)
	travel += up * progress.y * _distance_to_edge(apex, launch, up)
	var turn := signf(outward.cross(tangent)) * deg_to_rad(lerpf(from[2], to[2], weight))
	var axes := Transform2D(tangent.angle(), Vector2.ZERO)
	var pitch := axes.scaled_local(stretch) * axes.inverse()
	return Transform2D(turn, launch + travel) * pitch * Transform2D(0.0, -_strip_center)


func _distance_to_edge(frame: Rect2, origin: Vector2, axis: Vector2) -> float:
	var edge := frame.position + frame.size * (Vector2.ONE + axis) * 0.5
	return maxf(0.0, (edge - origin).dot(axis))


func _polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		bounds = bounds.expand(point)
	return bounds


func _flight_canvas_transform() -> Transform2D:
	return flying_strip.get_global_transform_with_canvas().affine_inverse() \
		* get_global_transform_with_canvas() * _pack_transform()


func _draw_flying_strip() -> void:
	if not _opened:
		return
	var base := _flight_canvas_transform()
	for index in range(_extra_packs, -1, -1):
		var elapsed := _after_tear - index * BATCH_PEEL_STEP
		if elapsed < STRIP_DETACH_TIME or elapsed >= STRIP_EXIT_TIME:
			continue
		var motion := _strip_transform(elapsed)
		if absf(motion.determinant()) <= 0.0002:
			continue
		var wrapper := _batch_transform(base, index)
		flying_strip.draw_set_transform_matrix(wrapper * motion)
		var curl := PACK_WIDTH * lerpf(0.12, 0.042, smoothstep(STRIP_DETACH_TIME, 0.34, elapsed))
		_draw_foil(flying_strip, _tear.small_piece, BACK_ART if motion.determinant() < 0.0 else ART, curl)


func _mouth_open_amount(elapsed: float) -> float:
	return smoothstep(STRIP_PEEL_START, STRIP_DETACH_TIME + 0.04, elapsed)


func _draw_inner_foil() -> void:
	if not _opened or _tear.seam.size() < 2:
		return
	var base := _pack_transform()
	for index in range(_extra_packs, -1, -1):
		var elapsed := _after_tear - index * BATCH_PEEL_STEP
		if elapsed > STRIP_PEEL_START and _drop_amount(elapsed) < 1.0:
			_draw_inner_rim(_batch_transform(base, index), elapsed)


func _draw_inner_rim(base: Transform2D, elapsed: float) -> void:
	var seam := _tear.seam
	var mouth := _mouth_open_amount(elapsed)
	var body := base
	body.origin += _body_drop_offset(base, elapsed)
	inner_foil.draw_set_transform_matrix(body)
	var outward := _tear.mover_direction
	var reflected := Color("#6cbccd").lerp(Booster.TIER_COLORS[_tier], 0.18)
	var highlights := PackedVector2Array()
	for index in seam.size():
		var across := float(index) / (seam.size() - 1)
		var curl := (2.5 + 12.0 * sin(PI * across)) * mouth
		highlights.append(seam[index] + outward * curl)
	for index in seam.size() - 1:
		var rim_start := highlights[index]
		var rim_end := highlights[index + 1]
		var shading := PackedColorArray([
			Color("#1b2332"), Color("#1b2332"), reflected, reflected,
		])
		inner_foil.draw_primitive(PackedVector2Array([seam[index], seam[index + 1], rim_end, rim_start]),
			shading, PackedVector2Array())
	inner_foil.draw_polyline(highlights, reflected.lightened(0.45), 2.25, true)


func _draw_foil(canvas: CanvasItem, polygon: PackedVector2Array, art: Texture2D = ART, curl := 0.0) -> void:
	if polygon.size() < 3:
		return
	var uv := PackedVector2Array()
	var vertices := PackedVector2Array()
	var origin := _tear.seam[0]
	var span := _tear.seam[-1] - origin
	for index in polygon.size():
		var start := polygon[index]
		var edge := polygon[(index + 1) % polygon.size()] - start
		var steps := maxi(1, ceili(edge.length() / 18.0)) if curl > 0.0 else 1
		for step in steps:
			var point := start + edge * (float(step) / steps)
			var across := clampf((point - origin).dot(span) / span.length_squared(), 0.0, 1.0)
			uv.append(point / _internal_size)
			vertices.append(point - _tear.mover_direction * (curl * sin(PI * across)))
	var shade := Color.WHITE.darkened(_drag_dim * DRAG_FOIL_DIM)
	canvas.draw_polygon(vertices, PackedColorArray([shade]), uv, art)


func _draw_seam_light(path: PackedVector2Array, radius: float, power: float, core_width: float,
		tint: Color, core: Color, cap_length := 0.70) -> void:
	var center := Color(tint, power * 0.9)
	var edge := Color(tint, 0.0)
	var gradient := PackedColorArray([center, edge, edge, center])
	var cap := PackedColorArray([center, edge, edge, edge])
	var last := path.size() - 1
	var start_axis := path[0].direction_to(path[1])
	var offset := start_axis.orthogonal() * radius
	draw_primitive(PackedVector2Array([path[0], path[0] + offset,
		path[0] - start_axis * radius * cap_length, path[0] - offset]), cap, PackedVector2Array())
	for index in range(1, path.size()):
		var start := path[index - 1]
		var end := path[index]
		var next_offset := start.direction_to(path[mini(index + 1, last)]).orthogonal() * radius
		draw_primitive(PackedVector2Array([start, start + offset, end + next_offset, end]), gradient, PackedVector2Array())
		draw_primitive(PackedVector2Array([start, start - offset, end - next_offset, end]), gradient, PackedVector2Array())
		offset = next_offset
	var end_axis := path[last - 1].direction_to(path[last])
	draw_primitive(PackedVector2Array([path[last], path[last] - offset,
		path[last] + end_axis * radius * cap_length, path[last] + offset]), cap, PackedVector2Array())
	if core_width > 0.5:
		var hot := Color(core, minf(1.0, power * 1.6))
		draw_polyline(path, hot, core_width, true)
		draw_circle(path[last], core_width * 0.5, hot, true, -1.0, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_drag()
