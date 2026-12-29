@tool
extends SubViewport
class_name CardEditorViewport

const LAYER_SHADER := preload("res://game/cards/card_editor_layer.gdshader")
const CINEMA := preload("res://game/cards/card03.gd")
const DEFAULT_BACK := preload("res://assets/cards/backs/openpack.jpg")
const CAMERA_DISTANCE := 1.0 / 0.72
const PREVIEW_FILL := 0.76
const INTEL_FRAME_ID := "sunbringer_intel"
const INTEL_FRAME := preload("res://assets/cards/frames/sunbringer_intel.png")
# 银边内沿。上方留出发饰越过相框的空间，仍止于标题栏下方。
const INTEL_WINDOW := Rect2(74.0 / 1061.0, 240.0 / 1482.0, 913.0 / 1061.0, 640.0 / 1482.0)
const INTEL_ART_RECT := Rect2(0.0625, -0.062, 0.875, 0.875)

var _camera: Camera3D
var _card: Node3D
var _mesh_root: Node3D
var _paper_size := Vector2(630.0 / 880.0, 1.0)
var _corner_radius := 0.027
var _thickness := 0.014
var _layer_materials: Array[ShaderMaterial] = []
var _layer_depths: Array[float] = []
var _peek_layers: Array[int] = []
var _peek_signal := 0.0
var _smile_layer := -1
var _smile_tilt := 0.0
var _smile_end := 0.0
var _frame_material: ShaderMaterial
var _frame_z := 0.0
var _intel_frame := false
var artwork_bounds: Vector4
var height_fraction := PREVIEW_FILL
var _is_card03 := false
var _window_card: Script
var _gloss_weight := 1.0


func paper_size() -> Vector2:
	return _paper_size


func _init() -> void:
	transparent_bg = true
	world_3d = World3D.new()
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


func rebuild_card(card_data: Dictionary, textures: Dictionary) -> void:
	# Card01 is not included in the standalone Card03 project.
	_window_card = load("res://game/cards/card01.gd") if card_data.has("window_film") else null
	_gloss_weight = float(card_data.get("layer_gloss_weight", 1.0))
	if _camera == null:
		_camera = Camera3D.new()
		_camera.position.z = CAMERA_DISTANCE
		_camera.near = 0.05
		_camera.far = 10.0
		add_child(_camera)
		_camera.current = true
	if _card == null:
		_card = Node3D.new()
		add_child(_card)
	if _mesh_root != null:
		_card.remove_child(_mesh_root)
		_mesh_root.queue_free()

	_mesh_root = Node3D.new()
	_card.add_child(_mesh_root)
	_layer_materials.clear()
	_layer_depths.clear()
	_peek_layers.clear()
	_smile_layer = -1
	_smile_tilt = 0.0
	_frame_material = null

	var face_tex: Texture2D = textures.get("face", null)
	var back_tex: Texture2D = textures.get("back", DEFAULT_BACK)
	if back_tex == null:
		back_tex = DEFAULT_BACK
	var normal_tex: Texture2D = textures.get("normal", null)
	var print_mask_tex: Texture2D = textures.get("print_mask", null)

	_paper_size = Vector2(face_tex.get_size().aspect(), 1.0) if face_tex != null else Vector2(630.0 / 880.0, 1.0)
	_intel_frame = card_data.get("frame_id", "") == INTEL_FRAME_ID
	if _intel_frame:
		_paper_size.x = INTEL_FRAME.get_size().aspect()
	_corner_radius = float(card_data.get("corner_radius", 0.027))
	_thickness = float(card_data.get("thickness", 0.014))
	var window_arr: Array = card_data.get("window", [0.028, 0.025, 0.944, 0.947])
	var window := Rect2(float(window_arr[0]), float(window_arr[1]), float(window_arr[2]), float(window_arr[3]))
	artwork_bounds = Vector4(window.position.x, window.position.y, window.end.x, window.end.y)
	if _intel_frame:
		artwork_bounds = Vector4(INTEL_WINDOW.position.x, INTEL_WINDOW.position.y, INTEL_WINDOW.end.x, INTEL_WINDOW.end.y)

	var outline := _rounded_outline()

	# 1. 卡背与侧边
	var back_mat := StandardMaterial3D.new()
	back_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	back_mat.albedo_texture = back_tex
	_add_surface(_cap(outline, -_thickness, false), back_mat)

	var rim_mat := StandardMaterial3D.new()
	rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rim_mat.albedo_color = Color("#28488d") if _intel_frame else Color("#b6a676")
	_add_surface(_rim(outline), rim_mat)

	# 独立的印刷底板与卡身同面。只参与合成，不写深度，避免挡住负 Z 的画层。
	if _intel_frame:
		var plate := StandardMaterial3D.new()
		plate.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		plate.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		plate.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		plate.render_priority = -1
		plate.albedo_texture = INTEL_FRAME
		plate.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_add_surface(_cap(outline, 0.0, true), plate)

	# 2. 固定印刷卡面层 (支持与普通图层相同的合成/深度/混合参数)
	_frame_z = float(card_data.get("face_z_depth", 0.0))
	if face_tex != null and bool(card_data.get("face_visible", true)):
		_frame_material = _make_layer_material(face_tex, null, normal_tex, print_mask_tex, window, true)
		_frame_material.set_shader_parameter("layer_offset", Vector2(float(card_data.get("face_offset_x", 0.0)), float(card_data.get("face_offset_y", 0.0))))
		_frame_material.set_shader_parameter("layer_scale", float(card_data.get("face_scale", 1.0)))
		_frame_material.set_shader_parameter("layer_opacity", float(card_data.get("face_opacity", 1.0)))
		_frame_material.set_shader_parameter("blend_mode", int(card_data.get("face_blend_mode", 0)))
		_frame_material.set_shader_parameter("contour_strength", float(card_data.get("face_contour", 0.0)))
		_apply_effects(_frame_material, card_data.get("face_effects", {}))
		_frame_material.render_priority = 0
		_add_surface(_cap(outline, 0.0, true), _frame_material)

	# 3. 多图层视差栈
	var layers: Array = card_data.get("layers", [])
	for idx in range(layers.size()):
		var layer_cfg: Dictionary = layers[idx]
		if not bool(layer_cfg.get("visible", true)):
			continue
		var layer_tex: Texture2D = textures.get("layer_%d" % idx, null)
		if layer_tex == null:
			continue
		var mask_tex: Texture2D = textures.get("mask_%d" % idx, null)
		var clip_idx: int = int(layer_cfg.get("clip_parent_idx", -1))
		var clip_tex: Texture2D = textures.get("layer_%d" % clip_idx, null) if clip_idx >= 0 else null
		var is_padded := bool(layer_cfg.get("padded_125", true))
		var layer_rect := Rect2(
			window.position + (Vector2(-0.125, -0.125) if is_padded else Vector2.ZERO) * window.size,
			window.size * (1.25 if is_padded else 1.0)
		)
		var mat := _make_layer_material(layer_tex, mask_tex, normal_tex, print_mask_tex, window, false)
		mat.set_shader_parameter("has_parent_clip", clip_tex != null)
		if clip_tex != null:
			mat.set_shader_parameter("parent_clip_tex", clip_tex)
		mat.set_shader_parameter("layer_offset", Vector2(float(layer_cfg.get("offset_x", 0.0)), float(layer_cfg.get("offset_y", 0.0))))
		mat.set_shader_parameter("layer_scale", float(layer_cfg.get("scale", 1.0)))
		mat.set_shader_parameter("layer_opacity", float(layer_cfg.get("opacity", 1.0)))
		mat.set_shader_parameter("blend_mode", int(layer_cfg.get("blend_mode", 0)))
		mat.set_shader_parameter("contour_strength", float(layer_cfg.get("contour", 0.0)))
		_apply_effects(mat, layer_cfg.get("effects", {}))

		_layer_materials.append(mat)
		_layer_depths.append(float(layer_cfg.get("z_depth", 0.0)))
		if _window_card != null and layer_cfg.has("window_part"):
			var role := int(layer_cfg.window_part)
			_window_card.bind_part(mat, role, card_data)
			if role == _window_card.Part.GAZE:
				_smile_layer = _layer_materials.size() - 1
				_smile_end = maxf(float(mat.get_shader_parameter("fx_angle_reveal_start")) + 0.5,
					float(mat.get_shader_parameter("fx_angle_reveal_end")))
			elif role in [_window_card.Part.OUTFIT, _window_card.Part.ROSE]:
				_peek_layers.append(_layer_materials.size() - 1)
			_add_surface(_window_card.mesh(role, _paper_size), mat)
			continue
		var part := int(layer_cfg.get("cinema_part", 0))
		if part:
			CINEMA.bind_part(mat, part)
		if part in [CINEMA.Part.SMILE, CINEMA.Part.TOP]:
			_peek_layers.append(_layer_materials.size() - 1)
		if part in [CINEMA.Part.PEOPLE, CINEMA.Part.CURL, CINEMA.Part.HANDS, CINEMA.Part.LACE, CINEMA.Part.TOP] and not is_padded:
			_add_surface(CINEMA.flexible_paper(_paper_size), mat)
		else:
			_add_surface(_layer_quad(layer_rect), mat)

	if _window_card != null and not _intel_frame:
		_add_surface(_cap(outline, 0.0, true), _window_card.print_material())
	_is_card03 = card_data.has("cinema_neon")
	if _is_card03:
		set_cinema_motion(card_data)
		if not _intel_frame:
			# Print on the front plane after all parallax layers, including the hands.
			_add_surface(_cap(outline, 0.0, true), CINEMA.print_material())
	update_pose(Vector2.ZERO, 1.0, 0.0)


func set_cinema_motion(card: Dictionary) -> void:
	var weights := Vector3(card["cinema_neon"], card["cinema_wind"], card["cinema_silk"])
	for mat in _layer_materials:
		mat.set_shader_parameter("cinema_weights", weights)


func fit(target_size: Vector2i, zoom: float = 1.0) -> void:
	size = target_size.max(Vector2i(16, 16))
	height_fraction = clampf(PREVIEW_FILL * zoom, 0.25, 1.45)
	_camera.fov = rad_to_deg(2.0 * atan(0.5 / (CAMERA_DISTANCE * height_fraction)))


func fit_intel_front() -> void:
	# 闪卡预设采样新建的正视图，按底框原始尺寸铺满视口。
	fit(Vector2i(INTEL_FRAME.get_size()), 1.0 / PREVIEW_FILL)


func update_pose(angles_deg: Vector2, depth_multiplier: float, anim_time: float, delta := -1.0, idle_spin := false) -> void:
	if _card == null:
		return
	var rad := angles_deg * PI / 180.0
	_card.basis = Basis(Vector3.UP, -rad.x) * Basis(Vector3.RIGHT, -rad.y)
	var facing := _card.basis.z.z
	var depth_weight := smoothstep(0.08, 0.58, facing)
	var zoom := 1.0
	if (_is_card03 or _window_card != null) and not idle_spin and facing > 0.0:
		zoom += 0.20 * smoothstep(0.0, 18.0, angles_deg.x)

	var all_depths: Array[float] = []
	for z_val in _layer_depths:
		all_depths.append(z_val * depth_multiplier * depth_weight)
	var frame_z := _frame_z * depth_multiplier * depth_weight

	var tilt_deg := angles_deg.length()
	if not _peek_layers.is_empty() or _smile_layer >= 0:
		# Only horizontal movement reveals the alternate. Saturate the ramp
		# without freezing the camera, so the foil still responds afterwards.
		var target := 0.0 if idle_spin else maxf(angles_deg.x, 0.0)
		_peek_signal = target if delta <= 0.0 else lerpf(_peek_signal, target, 1.0 - exp(-12.0 * delta))
		if absf(_peek_signal - target) < 0.02:
			_peek_signal = target
		if _smile_layer >= 0:
			# Limit a fast swipe to one full expression in 0.65 s. Still renders
			# sample the pose directly. Clamp so extra tilt never delays reopening.
			var goal := minf(target, _smile_end)
			_smile_tilt = goal if delta < 0.0 else move_toward(_smile_tilt, goal, _smile_end * delta / 0.65)

	for i in range(_layer_materials.size()):
		var mat := _layer_materials[i]
		var z := all_depths[i]
		var priority := 0
		if frame_z < z:
			priority += 1
		for j in range(all_depths.size()):
			if all_depths[j] < z or (all_depths[j] == z and j < i):
				priority += 1
		mat.render_priority = priority
		if _window_card != null:
			_window_card.apply_zoom(mat, zoom)
		elif _is_card03:
			mat.set_shader_parameter("art_zoom", zoom)
		mat.set_shader_parameter("depth_placement", Vector2((CAMERA_DISTANCE - z) / CAMERA_DISTANCE, z))
		mat.set_shader_parameter("fx_gradient_time", anim_time)
		var reveal := _peek_signal if i in _peek_layers else tilt_deg
		mat.set_shader_parameter("fx_angle_reveal_tilt", _smile_tilt if i == _smile_layer else reveal)

	if _frame_material != null:
		var frame_priority := 0
		for z_val in all_depths:
			if z_val <= frame_z:
				frame_priority += 1
		_frame_material.render_priority = frame_priority
		_frame_material.set_shader_parameter("depth_placement", Vector2((CAMERA_DISTANCE - frame_z) / CAMERA_DISTANCE, frame_z))
		_frame_material.set_shader_parameter("fx_gradient_time", anim_time)
		_frame_material.set_shader_parameter("fx_angle_reveal_tilt", tilt_deg)

	render_target_update_mode = SubViewport.UPDATE_ONCE


func _make_layer_material(paint: Texture2D, mask: Texture2D, normal: Texture2D,
		print_mask: Texture2D, window: Rect2, is_frame: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _window_card.SHADER if _window_card != null else LAYER_SHADER
	mat.set_shader_parameter("paint", paint)
	mat.set_shader_parameter("has_layer_mask", mask != null)
	if mask != null:
		mat.set_shader_parameter("layer_mask", mask)
	mat.set_shader_parameter("has_normal_map", normal != null)
	if normal != null:
		mat.set_shader_parameter("normal_map", normal)
	mat.set_shader_parameter("has_print_mask", print_mask != null)
	if print_mask != null:
		mat.set_shader_parameter("print_mask", print_mask)
	mat.set_shader_parameter("bounds", Vector4(window.position.x, window.position.y, window.end.x, window.end.y))
	mat.set_shader_parameter("paper_size", _paper_size)
	mat.set_shader_parameter("corner_radius", _corner_radius)
	mat.set_shader_parameter("is_frame", is_frame)
	if _intel_frame:
		mat.set_shader_parameter("art_rect", Vector4(INTEL_ART_RECT.position.x, INTEL_ART_RECT.position.y,
			INTEL_ART_RECT.size.x, INTEL_ART_RECT.size.y))
		mat.set_shader_parameter("frame_clip", Vector4(INTEL_WINDOW.position.x, 0.12,
			INTEL_WINDOW.end.x, INTEL_WINDOW.end.y))
	return mat


func _apply_effects(mat: ShaderMaterial, fx: Dictionary) -> void:
	mat.set_shader_parameter("normal_strength", float(fx.get("normal_strength", 0.65)))

	var grad: Dictionary = fx.get("gradient", {})
	mat.set_shader_parameter("fx_gradient_enabled", bool(grad.get("enabled", false)))
	mat.set_shader_parameter("fx_gradient_mode", int(grad.get("mode", 0)))
	mat.set_shader_parameter("fx_gradient_angle", float(grad.get("angle", 35.0)))
	mat.set_shader_parameter("fx_gradient_scale", float(grad.get("scale", 2.4)))
	mat.set_shader_parameter("fx_gradient_speed", float(grad.get("speed", 0.45)))
	mat.set_shader_parameter("fx_gradient_intensity", float(grad.get("intensity", 0.65)))
	var stops: Array = grad.get("stops", ["#ff409e", "#47d9ff", "#fae04d", "#8c59ff"])
	for i in range(4):
		var col_str: String = stops[i] if i < stops.size() else "#ffffff"
		mat.set_shader_parameter("grad_stop_%d" % i, Color.from_string(col_str, Color.WHITE))

	var grid: Dictionary = fx.get("holo_grid", {})
	mat.set_shader_parameter("fx_grid_enabled", bool(grid.get("enabled", false)))
	mat.set_shader_parameter("fx_grid_density", float(grid.get("density", 18.0)))
	mat.set_shader_parameter("fx_grid_angle", float(grid.get("angle", 25.0)))
	mat.set_shader_parameter("fx_grid_intensity", float(grid.get("intensity", 0.50)))
	mat.set_shader_parameter("fx_grid_refraction", float(grid.get("refraction", 0.35)))

	var moire: Dictionary = fx.get("moire", {})
	mat.set_shader_parameter("fx_moire_enabled", bool(moire.get("enabled", false)))
	mat.set_shader_parameter("fx_moire_freq", float(moire.get("freq", 42.0)))
	mat.set_shader_parameter("fx_moire_angle", float(moire.get("angle", 15.0)))
	mat.set_shader_parameter("fx_moire_intensity", float(moire.get("intensity", 0.40)))

	var gloss: Dictionary = fx.get("gloss", {})
	mat.set_shader_parameter("fx_gloss_enabled", bool(gloss.get("enabled", false)))
	mat.set_shader_parameter("fx_gloss_mode", int(gloss.get("mode", 0)))
	mat.set_shader_parameter("fx_gloss_count", float(gloss.get("count", 1.0)))
	mat.set_shader_parameter("fx_gloss_spacing", float(gloss.get("spacing", 0.5)))
	mat.set_shader_parameter("fx_gloss_width", float(gloss.get("width", 0.265)))
	mat.set_shader_parameter("fx_gloss_angle", float(gloss.get("angle", 27.0)))
	mat.set_shader_parameter("fx_gloss_distortion", float(gloss.get("distortion", 0.0)))
	mat.set_shader_parameter("fx_gloss_seed", float(gloss.get("seed", 0.0)))
	# A gloss mask controls opacity, not additive lighting.
	var weight := 1.0 if gloss.get("as_mask", false) else _gloss_weight
	mat.set_shader_parameter("fx_gloss_intensity", float(gloss.get("intensity", 1.0)) * weight)
	mat.set_shader_parameter("fx_gloss_as_mask", bool(gloss.get("as_mask", false)))
	mat.set_shader_parameter("fx_gloss_offset", Vector2(float(gloss.get("offset_x", 0.0)), float(gloss.get("offset_y", 0.0))))
	mat.set_shader_parameter("fx_gloss_feather", float(gloss.get("feather", 1.0)))
	mat.set_shader_parameter("fx_gloss_color", Color.from_string(str(gloss.get("color", "#fff5e6")), Color.WHITE))

	var mp: Dictionary = fx.get("mask_preset", {})
	mat.set_shader_parameter("fx_mask_preset_enabled", bool(mp.get("enabled", false)))
	mat.set_shader_parameter("fx_mask_preset_type", int(mp.get("type", 0)))
	mat.set_shader_parameter("fx_mask_preset_scale", float(mp.get("scale", 1.0)))
	mat.set_shader_parameter("fx_mask_preset_feather", float(mp.get("feather", 0.25)))
	mat.set_shader_parameter("fx_mask_preset_invert", bool(mp.get("invert", false)))

	var ar: Dictionary = fx.get("angle_reveal", {})
	mat.set_shader_parameter("fx_angle_reveal_enabled", bool(ar.get("enabled", false)))
	mat.set_shader_parameter("fx_angle_reveal_start", float(ar.get("start_deg", 4.0)))
	mat.set_shader_parameter("fx_angle_reveal_end", float(ar.get("end_deg", 22.0)))
	mat.set_shader_parameter("fx_angle_reveal_invert", bool(ar.get("invert", false)))


func _add_surface(mesh: Mesh, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	_mesh_root.add_child(instance)


func _layer_quad(rect: Rect2) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.DOWN, Vector2.RIGHT, Vector2.ONE]:
		var point := (rect.position + rect.size * uv - Vector2(0.5, 0.5)) * _paper_size
		surface.set_uv(uv)
		surface.add_vertex(Vector3(point.x, -point.y, 0.0))
	return surface.commit()


func _cap(outline: PackedVector2Array, z: float, front: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(outline.size()):
		var a := outline[index]
		var b := outline[(index + 1) % outline.size()]
		for point: Vector2 in ([Vector2.ZERO, a, b] if front else [Vector2.ZERO, b, a]):
			var uv := Vector2(point.x, -point.y) / _paper_size + Vector2(0.5, 0.5)
			if not front:
				uv.x = 1.0 - uv.x
			surface.set_uv(uv)
			surface.add_vertex(Vector3(point.x, point.y, z))
	return surface.commit()


func _rim(outline: PackedVector2Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(outline.size()):
		var a := outline[index]
		var b := outline[(index + 1) % outline.size()]
		for vertex in [
			Vector3(a.x, a.y, 0.0), Vector3(b.x, b.y, 0.0), Vector3(a.x, a.y, -_thickness),
			Vector3(a.x, a.y, -_thickness), Vector3(b.x, b.y, 0.0), Vector3(b.x, b.y, -_thickness),
		]:
			surface.add_vertex(vertex)
	return surface.commit()


func _rounded_outline() -> PackedVector2Array:
	var points := PackedVector2Array()
	var inner := _paper_size * 0.5 - Vector2.ONE * _corner_radius
	var corners := [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]
	for corner in range(corners.size()):
		var center: Vector2 = inner * corners[corner]
		for step in range(9):
			var angle := (1.0 - corner - step / 8.0) * PI * 0.5
			points.append(center + Vector2.from_angle(angle) * _corner_radius)
	return points
