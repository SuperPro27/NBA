extends SubViewport

const ART_SHADER := preload("res://game/cards/card_depth_art.gdshader")
const CARD_BACK := preload("res://assets/cards/backs/openpack.jpg")
const TILT_LIMIT := Vector2(11.0, 6.0)
const CAMERA_DISTANCE := 1.0 / 0.72
const THICKNESS := 0.014
const CORNER_RADIUS := 0.027

var registration: Texture2D

var _camera: Camera3D
var _card: Node3D
var _background: ShaderMaterial
var _layer_materials: Array[ShaderMaterial] = []
var _paper_size: Vector2
var _film_weight := 1.0
var _cosmos_enabled := false
var _has_cosmos_textures := false
var _recover_edges := false


func _init() -> void:
	transparent_bg = true
	world_3d = World3D.new()
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_DISABLED


func configure(face: Texture2D, window: Rect2, layers: Array[Texture2D],
		layout: Array[Rect2], depth: Vector3, keepout: Rect2, print_mask: Texture2D,
		print_overlap := 0.0) -> void:
	_paper_size = Vector2(face.get_size().aspect(), 1.0)
	_camera = Camera3D.new()
	_camera.position.z = CAMERA_DISTANCE
	_camera.near = 0.05
	_camera.far = 8.0
	add_child(_camera)
	_camera.current = true
	_card = Node3D.new()
	add_child(_card)

	var outline := _rounded_outline()
	var frame := _art_material(face, window, keepout, print_mask)
	frame.set_shader_parameter("is_frame", true)
	frame.set_shader_parameter("print_overlap", print_overlap)
	_add_surface(_cap(outline, 0.0, true), frame)
	var back := StandardMaterial3D.new()
	back.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	back.albedo_texture = CARD_BACK
	_add_surface(_cap(outline, -THICKNESS, false), back)
	var edge := StandardMaterial3D.new()
	edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge.cull_mode = BaseMaterial3D.CULL_DISABLED
	edge.albedo_color = Color("#b6a676")
	_add_surface(_rim(outline), edge)

	for index in range(layers.size()):
		var rect := Rect2(window.position + layout[index].position * window.size,
			layout[index].size * window.size)
		var material := _art_material(layers[index], window, keepout, print_mask)
		material.set_shader_parameter("print_overlap", print_overlap)
		material.set_shader_parameter("layer_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
		_layer_materials.append(material)
		_add_surface(_layer(rect), material)
		if index == 0:
			_background = material
	# A painted plate can have a hand-traced silhouette and two reveal masks.
	var folder := layers[0].resource_path.get_base_dir() if not layers.is_empty() else ""
	if layers.size() >= 2 and print_mask != null:
		var path := folder.path_join("registration.svg")
		if ResourceLoader.exists(path, "Texture2D"):
			var matte := load(path) as Texture2D
			if matte != null and matte.get_size() == layers[0].get_size() and matte.get_size() == layers[1].get_size():
				registration = matte
				for index in 2:
					var plane := _layer_materials[index]
					plane.set_shader_parameter("registered_plane", index + 1)
					plane.set_shader_parameter("edge_field", matte)
					plane.set_shader_parameter("original_print", face)
					plane.set_shader_parameter("electric_arcs", folder.get_file() == "jolteon_v_swshp_swsh183")

	# Derive coverage from the actual cutouts, independently for each depth.
	# The forest is a separately painted set, unrelated to the batch erasures.
	_recover_edges = layers.size() >= 2 and registration == null \
		and folder.get_base_dir() == "res://assets/cards/illustrations/m0_poke_holo_parallax"
	if _recover_edges:
		_background.set_shader_parameter("edge_field", _coverage(layers[1]))
		_background.set_shader_parameter("original_print", face)
	if _recover_edges or registration != null:
		if layers.size() > 2:
			_background.set_shader_parameter("prop_mask", _coverage(layers[2]))
			_background.set_shader_parameter("has_prop", true)
		for index in range(1 if _recover_edges else 2, layers.size()):
			var plane := _layer_materials[index]
			plane.set_shader_parameter("original_print", face)
			plane.set_shader_parameter("print_cutout", true)
	_set_layer_depths(depth)


func fit(target_size: Vector2i, height_fraction: float, card_pixels: Vector2) -> void:
	size = target_size
	_camera.fov = rad_to_deg(2.0 * atan(0.5 / (CAMERA_DISTANCE * height_fraction)))
	_background.set_shader_parameter("radiant_card_size", card_pixels)


func set_cosmos_textures(bottom: Texture2D, middle: Texture2D, top: Texture2D) -> void:
	_background.set_shader_parameter("cosmos_bottom", bottom)
	_background.set_shader_parameter("cosmos_middle", middle)
	_background.set_shader_parameter("cosmos_top", top)
	_has_cosmos_textures = bottom != null and middle != null and top != null


func set_cosmos(enabled: bool) -> void:
	_cosmos_enabled = enabled


func set_film_weight(weight: float) -> void:
	_film_weight = clampf(weight, 0.0, 1.0)


func add_front_underprint(color: Color) -> void:
	# The paper must stay opaque under the reprojected artwork and its print cutouts.
	var underprint := StandardMaterial3D.new()
	underprint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	underprint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	underprint.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	underprint.no_depth_test = true
	underprint.render_priority = -16
	underprint.albedo_color = color
	_add_surface(_cap(_rounded_outline(), 0.0, true), underprint)


func show_pose(tilt: Vector2, pointer: Vector2, hover: float) -> void:
	var angle := tilt * TILT_LIMIT * PI / 180.0
	_card.basis = Basis(Vector3.UP, -angle.x) * Basis(Vector3.RIGHT, -angle.y)
	var strength := _film_weight * hover if _cosmos_enabled and _has_cosmos_textures else 0.0
	_background.set_shader_parameter("cosmos_strength", strength)
	if strength > 0.0:
		var screen_point := pointer * Vector2(size)
		var origin := _card.to_local(_camera.project_ray_origin(screen_point))
		var direction := _card.basis.inverse() * _camera.project_ray_normal(screen_point)
		var hit := origin - direction * (origin.z / direction.z)
		var uv := Vector2(hit.x, -hit.y) / _paper_size + Vector2(0.5, 0.5)
		_background.set_shader_parameter("pointer_card_uv", uv.clamp(Vector2.ZERO, Vector2.ONE))
	render_target_update_mode = SubViewport.UPDATE_ONCE


func show_turn(angles_degrees: Vector2, depths: Vector3, multiplier: float, contour_strength: float) -> void:
	var angle := angles_degrees * PI / 180.0
	_card.basis = Basis(Vector3.UP, -angle.x) * Basis(Vector3.RIGHT, -angle.y)
	var facing := _card.basis.z.z
	# Bring deep artwork back to the paper before it reaches the edge-on pose.
	var depth_weight := smoothstep(0.10, 0.62, facing)
	var placement := depths * multiplier * depth_weight
	if _recover_edges or (registration != null and _layer_materials.size() == 3):
		# A free turn at 3x can open a gap wider than the entire overscan.
		# Preserve relative Z and slider response while approaching its limit.
		var slope := sqrt(maxf(0.0, 1.0 - facing * facing)) / maxf(facing, 0.1)
		var reach := maxf(absf(placement.x), absf(placement.y))
		if _layer_materials.size() > 2:
			reach = maxf(reach, absf(placement.z))
		# The separate yarn cutout reaches the edge of the chair earlier.
		var budget := 0.028 if _recover_edges else 0.020
		placement /= sqrt(1.0 + pow(reach * slope / budget, 2.0))
	_set_layer_depths(placement)
	var glow := contour_strength * smoothstep(0.05, 0.45, facing)
	for index in range(1, _layer_materials.size()):
		_layer_materials[index].set_shader_parameter("contour_strength", glow)
	if _cosmos_enabled and _has_cosmos_textures:
		_background.set_shader_parameter("pointer_card_uv", Vector2(0.5, 0.5) + Vector2(sin(angle.x), sin(angle.y)) * 0.29)
		_background.set_shader_parameter("cosmos_strength", 0.25 * smoothstep(0.10, 0.55, facing))
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _set_layer_depths(depths: Vector3) -> void:
	for index in _layer_materials.size():
		var priority := 0
		var coincident := 0
		for other in _layer_materials.size():
			var same_depth_before := depths[other] == depths[index] and other < index
			if depths[other] < depths[index] or same_depth_before:
				priority += 1
			if same_depth_before:
				coincident += 1
		# Keep alpha fringes ordered and avoid coplanar surfaces at zero depth.
		var depth := depths[index] + float(coincident) * 0.0005
		var material := _layer_materials[index]
		material.render_priority = priority
		material.set_shader_parameter("depth_placement", Vector2((CAMERA_DISTANCE - depth) / CAMERA_DISTANCE, depth))
	if _recover_edges or registration != null:
		var subject: Vector2 = _layer_materials[1].get_shader_parameter("depth_placement")
		var prop: Vector2 = _layer_materials[2].get_shader_parameter("depth_placement") if _layer_materials.size() > 2 else subject
		_background.set_shader_parameter("cutout_placement", Vector4(subject.x, subject.y, prop.x, prop.y))


# Small mip levels provide a scale-dependent coverage integral on the GPU.
# They control coordinates only. The card and cutout colors stay full size.
static func _coverage(layer: Texture2D) -> Texture2D:
	var mask := layer.get_image()
	if mask == null or (mask.is_compressed() and mask.decompress() != OK):
		return layer
	mask.convert(Image.FORMAT_LA8)
	mask.resize(maxi(mask.get_width() >> 2, 1), maxi(mask.get_height() >> 2, 1), Image.INTERPOLATE_TRILINEAR)
	mask.generate_mipmaps()
	return ImageTexture.create_from_image(mask)


func _art_material(paint: Texture2D, window: Rect2, keepout: Rect2, print_mask: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = ART_SHADER
	material.set_shader_parameter("paint", paint)
	material.set_shader_parameter("bounds", Vector4(window.position.x, window.position.y, window.end.x, window.end.y))
	material.set_shader_parameter("keepout", Vector4(keepout.position.x, keepout.position.y, keepout.end.x, keepout.end.y))
	material.set_shader_parameter("has_print_mask", print_mask != null)
	material.set_shader_parameter("print_mask", print_mask)
	material.set_shader_parameter("paper_size", _paper_size)
	return material


func _rounded_outline() -> PackedVector2Array:
	var points := PackedVector2Array()
	var inner := _paper_size * 0.5 - Vector2.ONE * CORNER_RADIUS
	var corners := [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]
	for corner in range(corners.size()):
		var center: Vector2 = inner * corners[corner]
		for step in range(9):
			var angle := (1.0 - corner - step / 8.0) * PI * 0.5
			points.append(center + Vector2.from_angle(angle) * CORNER_RADIUS)
	return points


func _cap(points: PackedVector2Array, z: float, front: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(points.size()):
		var a := points[index]
		var b := points[(index + 1) % points.size()]
		for point: Vector2 in ([Vector2.ZERO, a, b] if front else [Vector2.ZERO, b, a]):
			var uv := Vector2(point.x, -point.y) / _paper_size + Vector2(0.5, 0.5)
			if not front:
				uv.x = 1.0 - uv.x
			surface.set_uv(uv)
			surface.add_vertex(Vector3(point.x, point.y, z))
	return surface.commit()


func _rim(points: PackedVector2Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(points.size()):
		var a := points[index]
		var b := points[(index + 1) % points.size()]
		for vertex in [Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(a.x, a.y, -THICKNESS),
				Vector3(a.x, a.y, -THICKNESS), Vector3(b.x, b.y, 0), Vector3(b.x, b.y, -THICKNESS)]:
			surface.add_vertex(vertex)
	return surface.commit()


func _layer(rect: Rect2) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.DOWN, Vector2.RIGHT, Vector2.ONE]:
		var point := (rect.position + rect.size * uv - Vector2(0.5, 0.5)) * _paper_size
		surface.set_uv(uv)
		surface.add_vertex(Vector3(point.x, -point.y, 0.0))
	return surface.commit()


func _add_surface(mesh: Mesh, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	_card.add_child(node)
