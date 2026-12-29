extends Control

signal intro_finished
signal selection_started
signal landed
signal selected

# Native port of OpenPack src/select3d.js at ac1688d5c273922b9ff60d653be2389ceac2086c.
const BACKGROUND := preload("res://assets/vfx/pack_opening/openpack_carousel_bg.gdshader")
const FOIL := preload("res://assets/vfx/pack_opening/openpack_carousel_foil.gdshader")
const REFLECTION := preload("res://assets/vfx/pack_opening/openpack_carousel_reflection.gdshader")
const FLOOR_FADE := preload("res://assets/vfx/pack_opening/openpack_carousel_floor.gdshader")
const FRONT_ART := "res://assets/ui/openpack/pack-hi.webp"
const BACK_ART := "res://assets/ui/openpack/pack-back-hi.webp"
const SWAP_SOUND := "res://assets/audio/sfx/openpack/hover.wav"
const CHOOSE_SOUND := "res://assets/audio/sfx/openpack/grab-1.wav"
const PACK_COUNT := 10
const SLOT_ANGLE := TAU / PACK_COUNT
const RING_RADIUS := 2.5
const FRONT_PUSH := 1.8
const BASE_SCALE := 0.86
const FOCUS_SCALE := 0.42
const DEFAULT_INTRO_PACK_INTERVAL := 0.10
const DEFAULT_INTRO_FLIGHT_DURATION := 0.42
const DEFAULT_INTRO_SETTLE_DURATION := 0.30
const INTRO_ORIGIN := Vector3(-11.0, 5.5, 7.0)
const INTRO_TANGENT_A := Vector3(-5.0, 3.5, 4.0)
const INTRO_TANGENT_B := Vector3(-3.0, 0.0, -RING_RADIUS)
const INTRO_DOCK := Vector3(0.0, 0.0, -RING_RADIUS)
const FLIGHT_TIME := 0.66
const DISSOLVE_TIME := 0.40
const HANDOFF_DEPTH := 3.0
const MESH_COLUMNS := 22
const MESH_ROWS := 36
const FOIL_LIP := 0.014
const FOIL_PUFF := 0.034
const STAGE_MAX_ASPECT := 1000.0 / 2150.0
const FOCUSED_WIDTH_FRACTION := 0.51
const FOCUSED_CENTER_Y := 0.462
const NO_POINTER := -2
const MOUSE_POINTER := -1

enum Phase { INTRO, SPIN, FLIGHT, DISSOLVE, DONE }

# Coordinates are local to this full-screen Control.
var handoff_rect := Rect2()
var draw_backdrop := true

var _mobile := OS.has_feature("mobile")
var _viewport_box: SubViewportContainer
var _world: SubViewport
var _camera: Camera3D
var _background_material: ShaderMaterial
var _floor_fade: ShaderMaterial
var _foley: AudioStreamPlayer
var _swap_stream: AudioStream
var _choose_stream: AudioStream
var _wrappers: Array[MeshInstance3D] = []
var _reflections: Array[MeshInstance3D] = []
var _aspect := 1.656
var _phase := Phase.INTRO
var _animate_on_ready := true
var _time := 0.0
var _intro_elapsed := 0.0
var _intro_pack_interval := DEFAULT_INTRO_PACK_INTERVAL
var _intro_flight_duration := DEFAULT_INTRO_FLIGHT_DURATION
var _intro_settle_duration := DEFAULT_INTRO_SETTLE_DURATION
var _spin_pos := 0.0
var _spin_velocity := 0.0
var _target_slot := NAN
var _last_focus := 0
var _sound_volume := 0.85
var _foley_level := 0.0
var _pointer := NO_POINTER
var _press_at := Vector2.ZERO
var _press_slot := 0.0
var _press_time := 0
var _previous_x := 0.0
var _previous_ms := 0
var _travel := 0.0
var _hero := 0
var _hero_start := Vector3.ZERO
var _hero_scale := 1.0
var _hero_yaw := 0.0
var _transition_elapsed := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_build_world()
	resized.connect(_resize_world)
	visibility_changed.connect(_sync_visibility)
	_resize_world()
	reset(_animate_on_ready)


func configure_intro(pack_interval: float, flight_duration: float, settle_duration: float) -> void:
	_intro_pack_interval = maxf(0.02, pack_interval)
	_intro_flight_duration = maxf(0.08, flight_duration)
	_intro_settle_duration = maxf(0.0, settle_duration)


func reset(animate_intro: bool = true) -> void:
	_animate_on_ready = animate_intro
	if _world == null:
		return
	_cancel_pointer()
	_phase = Phase.INTRO if animate_intro else Phase.SPIN
	_intro_elapsed = 0.0
	_spin_pos = 0.0
	_spin_velocity = 0.0
	_target_slot = NAN
	_last_focus = 0
	_transition_elapsed = 0.0
	modulate.a = 1.0
	_viewport_box.material = _floor_fade
	_foley.stop()
	for wrapper in _wrappers:
		wrapper.set_instance_shader_parameter(&"selection_flash", 0.0)
	if animate_intro:
		for index in PACK_COUNT:
			_wrappers[index].hide()
			_reflections[index].hide()
	else:
		_layout_ring()
	_sync_visibility()


func select_focused() -> bool:
	if _phase != Phase.SPIN:
		return false
	_cancel_pointer()
	_spin_pos = roundf(_spin_pos)
	_layout_ring()
	_hero = _focus_index()
	var wrapper := _wrappers[_hero]
	_hero_start = wrapper.position
	_hero_yaw = wrapper.rotation.y
	_hero_scale = wrapper.scale.x
	_transition_elapsed = 0.0
	_phase = Phase.FLIGHT
	selection_started.emit()
	_play_foley(_choose_stream, -8.0)
	_viewport_box.material = null
	for reflection in _reflections:
		reflection.hide()
	return true


func _build_world() -> void:
	if draw_backdrop:
		var background := ColorRect.new()
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_background_material = ShaderMaterial.new()
		_background_material.shader = BACKGROUND
		_background_material.set_shader_parameter(&"mobile_amount", 1.0 if _mobile else 0.0)
		background.material = _background_material
		add_child(background)
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_viewport_box = SubViewportContainer.new()
	_viewport_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_box.stretch = true
	_floor_fade = ShaderMaterial.new()
	_floor_fade.shader = FLOOR_FADE
	add_child(_viewport_box)
	_viewport_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_world = SubViewport.new()
	_world.transparent_bg = true
	_world.own_world_3d = true
	_world.gui_disable_input = true
	if not _mobile:
		_world.msaa_3d = Viewport.MSAA_2X
	_viewport_box.add_child(_world)
	_camera = Camera3D.new()
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.fov = 36.0
	_camera.near = 0.1
	_camera.far = 100.0
	_world.add_child(_camera)
	_camera.make_current()
	_foley = AudioStreamPlayer.new()
	_foley.bus = &"SFX"
	add_child(_foley)
	if ResourceLoader.exists(SWAP_SOUND):
		_swap_stream = load(SWAP_SOUND) as AudioStream
	if ResourceLoader.exists(CHOOSE_SOUND):
		_choose_stream = load(CHOOSE_SOUND) as AudioStream

	var front := _load_art(FRONT_ART)
	var back := _load_art(BACK_ART)
	if front == null:
		var placeholder := Image.create_empty(300, 497, false, Image.FORMAT_RGBA8)
		placeholder.fill(Color(0.49, 0.42, 0.74))
		front = ImageTexture.create_from_image(placeholder)
	if back == null:
		back = front
	_aspect = float(front.get_height()) / float(front.get_width())
	var mesh := build_pouch(front)
	var foil_material := wrapper_material(FOIL, front, back)
	var reflection_material := wrapper_material(REFLECTION, front, back)
	var reflection_mesh := QuadMesh.new()
	reflection_mesh.size = Vector2(1.0, _aspect)
	for index in PACK_COUNT:
		var wrapper := MeshInstance3D.new()
		wrapper.name = "Wrapper%d" % index
		wrapper.mesh = mesh
		wrapper.material_override = foil_material
		_world.add_child(wrapper)
		_wrappers.append(wrapper)
		var reflection := MeshInstance3D.new()
		reflection.name = "Reflection%d" % index
		reflection.mesh = reflection_mesh
		reflection.material_override = reflection_material
		_world.add_child(reflection)
		_reflections.append(reflection)


func _load_art(path: String) -> Texture2D:
	if _mobile:
		var reduced := path.get_basename() + "-720.webp"
		if ResourceLoader.exists(reduced):
			path = reduced
	return ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path) else null


static func wrapper_material(shader: Shader, front: Texture2D, back: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"front_art", front)
	material.set_shader_parameter(&"back_art", back)
	return material


func _play_foley(stream: AudioStream, level: float) -> void:
	if stream == null:
		return
	_foley_level = level
	_foley.stream = stream
	_foley.volume_db = _current_foley_db()
	_foley.play()


func set_sound_volume(value: float) -> void:
	_sound_volume = clampf(value, 0.0, 1.0)
	if is_instance_valid(_foley):
		_foley.volume_db = _current_foley_db()


func _current_foley_db() -> float:
	return -80.0 if _sound_volume <= 0.0 else linear_to_db(_sound_volume) + _foley_level


func set_side_margin(margin: float) -> void:
	_viewport_box.offset_left = -margin
	_viewport_box.offset_right = margin


func _has_point(point: Vector2) -> bool:
	return _viewport_box != null and _viewport_box.get_rect().has_point(point)


func _resize_world() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or _world == null:
		return
	_viewport_box.stretch_shrink = maxi(1, ceili(size.y / (1280.0 if _mobile else 1600.0)))
	var aspect := size.x / size.y
	if _background_material != null:
		_background_material.set_shader_parameter(&"view_aspect", aspect)
	# Frame the focused wrapper and let the side wrappers extend past the picker edges.
	var focused_scale := BASE_SCALE + FOCUS_SCALE
	var frame_height := focused_scale / (FOCUSED_WIDTH_FRACTION * minf(aspect, STAGE_MAX_ASPECT))
	var focused_depth := RING_RADIUS + FRONT_PUSH
	_camera.position.z = focused_depth + frame_height / (2.0 * tan(deg_to_rad(_camera.fov * 0.5)))
	_camera.position.y = (FOCUSED_CENTER_Y - 0.5) * frame_height
	var pack_bottom := FOCUSED_CENTER_Y + focused_scale * _aspect * 0.5 / frame_height
	_floor_fade.set_shader_parameter(&"fade_band", Vector2(pack_bottom + 0.081, pack_bottom + 0.325))


func _sync_visibility() -> void:
	var active := is_visible_in_tree() and _phase != Phase.DONE
	if _world != null:
		_world.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	set_process(active)
	if not active:
		_cancel_pointer()
		if _foley != null:
			_foley.stop()


func _process(delta: float) -> void:
	var motion_delta := minf(delta, 0.05)
	_time += motion_delta
	match _phase:
		Phase.INTRO:
			_step_intro(delta)
		Phase.SPIN:
			_step_spin(motion_delta)
			_layout_ring()
			var next_focus := _focus_index()
			if next_focus != _last_focus:
				_last_focus = next_focus
				if absf(_spin_velocity) <= 6.0:
					_play_foley(_swap_stream, -13.0)
		Phase.FLIGHT:
			_step_flight(motion_delta)
		Phase.DISSOLVE:
			_transition_elapsed += motion_delta
			modulate.a = 1.0 - smoothstep(0.0, DISSOLVE_TIME, _transition_elapsed)
			if _transition_elapsed >= DISSOLVE_TIME:
				_phase = Phase.DONE
				_sync_visibility()
				selected.emit()


func _step_intro(delta: float) -> void:
	_intro_elapsed += delta
	var last_arrival := (PACK_COUNT - 1) * _intro_pack_interval + _intro_flight_duration
	var carry := -SLOT_ANGLE / _intro_pack_interval
	var settle_distance := minf(SLOT_ANGLE, -carry * _intro_settle_duration * 0.5)
	# The arrival angle includes the coast so the first slot remains aligned at rest.
	var first_slot := PI + settle_distance - carry * _intro_flight_duration
	if _intro_elapsed >= last_arrival + _intro_settle_duration:
		var rest_angle := first_slot + carry * last_arrival - settle_distance
		_spin_pos = roundf(-rest_angle / SLOT_ANGLE)
		_last_focus = _focus_index()
		_phase = Phase.SPIN
		_layout_ring()
		intro_finished.emit()
		return
	var wheel_angle := carry * minf(_intro_elapsed, last_arrival)
	if _intro_elapsed > last_arrival:
		var progress := (_intro_elapsed - last_arrival) / _intro_settle_duration
		wheel_angle -= settle_distance * progress * (2.0 - progress)
	for index in PACK_COUNT:
		var arrival_delay := index * _intro_pack_interval
		var travel_time := _intro_elapsed - arrival_delay
		if travel_time < 0.0:
			continue
		var angle := first_slot - carry * arrival_delay + wheel_angle
		var focus := maxf(cos(angle), 0.0)
		var pop := _front_pop(focus)
		var progress := minf(travel_time / _intro_flight_duration, 1.0)
		var blend := smoothstep(0.70, 1.0, progress)
		var flight := pow(progress, 1.4)
		var ring_position := _ring_position(angle, pop)
		ring_position.y = focus * sin(_time) * 0.05
		var position := _intro_flight_position(flight).lerp(ring_position, blend)
		var yaw := lerp_angle(PI * flight, angle, blend)
		var pack_scale := lerpf(BASE_SCALE * (0.62 + 0.38 * flight), BASE_SCALE + FOCUS_SCALE * pop, blend)
		_apply_pose(index, position, yaw, pack_scale, focus, minf(1.0, progress * 3.0))


func _intro_flight_position(t: float) -> Vector3:
	var u := 1.0 - t
	return INTRO_ORIGIN * u * u * u + INTRO_TANGENT_A * 3.0 * u * u * t \
			+ INTRO_TANGENT_B * 3.0 * u * t * t + INTRO_DOCK * t * t * t


func _step_spin(delta: float) -> void:
	if _pointer != NO_POINTER:
		return
	if not is_nan(_target_slot):
		_spin_pos = lerpf(_spin_pos, _target_slot, minf(1.0, delta * 9.0))
		if absf(_spin_pos - _target_slot) < 0.001:
			_spin_pos = _target_slot
			_target_slot = NAN
	elif absf(_spin_velocity) > 0.45:
		_spin_pos += _spin_velocity * delta
		_spin_velocity *= exp(-3.4 * delta)
	else:
		_spin_velocity = 0.0
		var nearest := roundf(_spin_pos)
		_spin_pos = lerpf(_spin_pos, nearest, minf(1.0, delta * 10.0))
		if absf(nearest - _spin_pos) < 0.0008:
			_spin_pos = nearest


func _layout_ring() -> void:
	for index in PACK_COUNT:
		var angle := wrapf((index - _spin_pos) * SLOT_ANGLE, -PI, PI)
		var focus := maxf(0.0, cos(angle))
		var pop := _front_pop(focus)
		var position := _ring_position(angle, pop)
		position.y = focus * sin(_time) * 0.05
		_apply_pose(index, position, angle, BASE_SCALE + FOCUS_SCALE * pop, focus, 1.0)


func _front_pop(focus: float) -> float:
	# Keep the adjacent wrappers near the focus pack while the rear row recedes.
	return smoothstep(0.38, 0.89, focus)


func _ring_position(angle: float, pop: float) -> Vector3:
	return Vector3(RING_RADIUS * sin(angle), 0.0, RING_RADIUS * cos(angle) + pop * FRONT_PUSH)


func _apply_pose(index: int, position_3d: Vector3, yaw: float, pack_scale: float, focus: float, opacity: float) -> void:
	var wrapper := _wrappers[index]
	wrapper.visible = opacity > 0.01
	wrapper.position = position_3d
	wrapper.rotation.y = yaw
	wrapper.scale = Vector3.ONE * pack_scale
	wrapper.set_instance_shader_parameter(&"focus", pow(focus, 1.5))
	wrapper.set_instance_shader_parameter(&"wrapper_opacity", opacity)
	var reflection := _reflections[index]
	var reflection_opacity := opacity * smoothstep(0.0, 0.6, focus) * smoothstep(0.06, 0.4, absf(cos(yaw)))
	reflection.visible = reflection_opacity > 0.01 and (not _mobile or position_3d.z > RING_RADIUS * 0.45)
	if not reflection.visible:
		return
	reflection.position = position_3d - Vector3(0.0, pack_scale * _aspect * 1.21, 0.0)
	reflection.rotation.y = yaw
	reflection.scale = Vector3.ONE * pack_scale
	reflection.set_instance_shader_parameter(&"show_back", 1.0 if cos(yaw) < 0.0 else 0.0)
	reflection.set_instance_shader_parameter(&"reflection_opacity", reflection_opacity)


func _step_flight(delta: float) -> void:
	_transition_elapsed += delta
	var progress := minf(_transition_elapsed / FLIGHT_TIME, 1.0)
	var eased := 2.0 * progress * progress if progress < 0.5 else 1.0 - pow(2.0 - 2.0 * progress, 2.0) * 0.5
	var center := handoff_rect.get_center() if handoff_rect.has_area() else size * 0.5
	var hero_target := _camera.project_position(_viewport_point(center), HANDOFF_DEPTH)
	var hero_scale := (BASE_SCALE + FOCUS_SCALE) * 1.7
	if handoff_rect.has_area():
		hero_scale = handoff_rect.size.y * 2.0 * HANDOFF_DEPTH * tan(deg_to_rad(_camera.fov * 0.5)) / (_aspect * size.y)
	var hero := _wrappers[_hero]
	hero.position = _hero_start.lerp(hero_target, eased)
	hero.rotation.y = lerp_angle(_hero_yaw, 0.0, eased)
	hero.scale = Vector3.ONE * lerpf(_hero_scale, hero_scale, eased)
	hero.set_instance_shader_parameter(&"selection_flash", sin(progress * PI) * 0.9)
	var opacity := maxf(0.0, 1.0 - progress * 1.7)
	for index in PACK_COUNT:
		if index == _hero:
			continue
		var wrapper := _wrappers[index]
		wrapper.visible = opacity > 0.01
		wrapper.scale *= 1.0 - 0.48 * delta
		wrapper.set_instance_shader_parameter(&"wrapper_opacity", opacity)
	if progress >= 1.0:
		_phase = Phase.DISSOLVE
		_transition_elapsed = 0.0
		landed.emit()


func _gui_input(event: InputEvent) -> void:
	if _phase != Phase.SPIN or _pointer != NO_POINTER:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_begin_pointer(event.index, event.position)
	elif event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_begin_pointer(MOUSE_POINTER, event.position)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				_spin_velocity = 0.0
				var base_slot := roundf(_spin_pos) if is_nan(_target_slot) else _target_slot
				_target_slot = base_slot + (1.0 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0)
				accept_event()


func _begin_pointer(id: int, point: Vector2) -> void:
	_pointer = id
	_press_at = point
	_press_slot = _spin_pos
	_press_time = Time.get_ticks_msec()
	_previous_ms = _press_time
	_previous_x = point.x
	_travel = 0.0
	_spin_velocity = 0.0
	_target_slot = NAN
	set_process_input(true)
	accept_event()


func _input(event: InputEvent) -> void:
	if _pointer == NO_POINTER:
		return
	if event is InputEventMouseMotion and _pointer == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION:
		_move_pointer((make_input_local(event) as InputEventMouseMotion).position)
	elif event is InputEventMouseButton and _pointer == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_end_pointer((make_input_local(event) as InputEventMouseButton).position, event.canceled)
	elif event is InputEventScreenDrag and event.index == _pointer:
		_move_pointer((make_input_local(event) as InputEventScreenDrag).position)
	elif event is InputEventScreenTouch and event.index == _pointer and (not event.pressed or event.canceled):
		_end_pointer((make_input_local(event) as InputEventScreenTouch).position, event.canceled)
	else:
		return
	get_viewport().set_input_as_handled()


func _move_pointer(point: Vector2) -> void:
	var offset := point - _press_at
	_travel = maxf(_travel, absf(offset.x) + absf(offset.y))
	var per_slot := maxf(size.x * 0.25, 1.0)
	_spin_pos = _press_slot - offset.x / per_slot
	var now := Time.get_ticks_msec()
	var elapsed := float(maxi(8, now - _previous_ms)) / 1000.0
	var velocity := -(point.x - _previous_x) / (per_slot * elapsed)
	_spin_velocity = _spin_velocity * 0.6 + velocity * 0.4
	_previous_ms = now
	_previous_x = point.x


func _end_pointer(point: Vector2, canceled: bool) -> void:
	_cancel_pointer()
	var elapsed := Time.get_ticks_msec() - _press_time
	var offset := point - _press_at
	var travel := maxf(_travel, absf(offset.x) + absf(offset.y))
	if canceled:
		_spin_velocity = 0.0
	elif travel < maxf(8.0, size.x * 0.0213) and elapsed < 350:
		_spin_velocity = 0.0
		var clicked := _raycast_index(point)
		if clicked == _focus_index():
			select_focused()
		elif clicked >= 0:
			var current := roundi(_spin_pos)
			var difference := posmod(clicked - current, PACK_COUNT)
			if difference > PACK_COUNT * 0.5:
				difference -= PACK_COUNT
			_target_slot = float(current + difference)
	elif Time.get_ticks_msec() - _previous_ms > 120:
		_spin_velocity = 0.0


func _cancel_pointer() -> void:
	_pointer = NO_POINTER
	set_process_input(false)


func _focus_index() -> int:
	return posmod(roundi(_spin_pos), PACK_COUNT)


func _viewport_point(point: Vector2) -> Vector2:
	return (point - _viewport_box.position) * Vector2(_world.size) / _viewport_box.size


func _raycast_index(point: Vector2) -> int:
	var screen_point := _viewport_point(point)
	var origin := _camera.project_ray_origin(screen_point)
	var direction := _camera.project_ray_normal(screen_point)
	var near_distance := INF
	var best := -1
	for index in PACK_COUNT:
		var wrapper := _wrappers[index]
		var local_origin := wrapper.to_local(origin)
		var local_direction := wrapper.to_local(origin + direction) - local_origin
		if absf(local_direction.z) < 0.0001:
			continue
		var distance := -local_origin.z / local_direction.z
		if distance <= 0.0 or distance >= near_distance:
			continue
		var hit := local_origin + local_direction * distance
		if absf(hit.x) <= 0.5 and absf(hit.y) <= _aspect * 0.5:
			best = index
			near_distance = distance
	return best


static func build_pouch(front: Texture2D) -> ArrayMesh:
	var aspect := float(front.get_height()) / front.get_width()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var faces := PackedVector2Array()
	var indices := PackedInt32Array()
	var step_u := 1.0 / MESH_COLUMNS
	var step_v := 1.0 / MESH_ROWS
	for face in 2:
		var sheet := 1.0 if face == 0 else -1.0
		var first := vertices.size()
		for row in range(MESH_ROWS + 1):
			var v := row * step_v
			for col in range(MESH_COLUMNS + 1):
				var u := col * step_u
				var dx := (_thickness(u + 0.001, v) - _thickness(u - 0.001, v)) / 0.002
				var dy := (_thickness(u, v + 0.001) - _thickness(u, v - 0.001)) / (0.002 * aspect)
				vertices.append(Vector3(u - 0.5, (v - 0.5) * aspect, sheet * _thickness(u, v)))
				normals.append(Vector3(-dx, -dy, sheet).normalized())
				uvs.append(Vector2(u if face == 0 else 1.0 - u, 1.0 - v))
				faces.append(Vector2(face, 0.0))
		for row in MESH_ROWS:
			for col in MESH_COLUMNS:
				var a := first + row * (MESH_COLUMNS + 1) + col
				var b := a + 1
				var c := a + MESH_COLUMNS + 1
				var d := c + 1
				if face == 0:
					indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
				else:
					indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var contour := _art_contour(front, aspect)
	for index in contour.size():
		var point := contour[index]
		var next := contour[(index + 1) % contour.size()]
		var tangent := (next - point).normalized()
		var normal := Vector3(tangent.y, -tangent.x, 0.0)
		var first := vertices.size()
		vertices.append_array(PackedVector3Array([
			Vector3(point.x, point.y, FOIL_LIP), Vector3(point.x, point.y, -FOIL_LIP),
			Vector3(next.x, next.y, FOIL_LIP), Vector3(next.x, next.y, -FOIL_LIP),
		]))
		for corner in 4:
			normals.append(normal)
			uvs.append(Vector2.ZERO)
			faces.append(Vector2(2.0, 0.0))
		indices.append_array(PackedInt32Array([first, first + 2, first + 1, first + 1, first + 2, first + 3]))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = faces
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _art_contour(texture: Texture2D, aspect: float) -> PackedVector2Array:
	var image := texture.get_image()
	if image == null:
		return PackedVector2Array()
	if image.is_compressed() and image.decompress() != OK:
		return PackedVector2Array()
	image.resize(120, roundi(120 * aspect), Image.INTERPOLATE_BILINEAR)
	var width := image.get_width()
	var height := image.get_height()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for row in height:
		var first := 0
		while first < width and image.get_pixel(first, row).a < 0.5:
			first += 1
		var last := width - 1
		while last > first and image.get_pixel(last, row).a < 0.5:
			last -= 1
		if last - first < width * 0.45:
			continue
		var y := (0.5 - (row + 0.5) / height) * aspect
		left.append(Vector2(float(first) / width - 0.5, y))
		right.append(Vector2(float(last + 1) / width - 0.5, y))
	right.reverse()
	left.append_array(right)
	return left


static func _thickness(u: float, v: float) -> float:
	var x := pow(maxf(0.0, sin(PI * clampf(u, 0.0, 1.0))), 0.6)
	var body := clampf((v - 0.10) / 0.83, 0.0, 1.0)
	var y := pow(maxf(0.0, sin(PI * body)), 0.55)
	return FOIL_LIP + FOIL_PUFF * x * y
