extends RefCounted

const CardPreview := preload("res://game/cards/card_preview.gd")
const CardStyle := preload("res://game/ui/components/openpack_card_style.gd")
const CARD_FILL := CardPreview.CARD_FILL
const DEFAULT_FOV := 25.0
const DEFAULT_TILT_STRENGTH := 0.92
const DEFAULT_THICKNESS := 0.035
const DEFAULT_SPACING := 0.023
const POSE_SPEED := 18.0
const FEEDBACK_SPEED := 28.0
const CENTER_UV := Vector2(0.5, 0.5)


static func apply_style(preview: CardPreview, material: ShaderMaterial, texture: Texture2D, tier: int,
		fov := DEFAULT_FOV, tilt_strength := DEFAULT_TILT_STRENGTH) -> void:
	CardStyle.apply(preview, texture, tier)
	if tier < 2:
		preview.set_lighting_layer_weights(Vector3(0.0, 0.34, 0.18))
	# The enclosing gesture owns the pose, including when the texture is upgraded.
	preview.set_process(false)
	material.set_shader_parameter(&"card_fill", CARD_FILL)
	material.set_shader_parameter(&"reference_fov", fov)
	material.set_shader_parameter(&"reference_tilt_strength", tilt_strength)


static func pointer_uv(local: Vector2, slot_size: Vector2) -> Vector2:
	var border := (1.0 - CARD_FILL) * 0.5
	return (local / slot_size).clamp(Vector2.ONE * border, Vector2.ONE * (1.0 - border))


static func hover_tilt(uv: Vector2) -> Vector2:
	return (uv * 2.0 - Vector2.ONE) * Vector2(-0.73, 0.24)


static func drag_tilt(offset: Vector2, face_size: Vector2, uv: Vector2) -> Vector2:
	var motion := offset / (face_size * Vector2(0.28, 0.49))
	var response := (motion + (uv * 2.0 - Vector2.ONE) * 0.22) * Vector2(-1.0, 0.65)
	var limits := Vector2(1.0, 0.43)
	return response.clamp(-limits, limits)


static func hover_exposure(tilt: Vector2) -> float:
	return smoothstep(0.26, 0.56, absf(tilt.x))


static func drag_exposure(tilt: Vector2) -> float:
	return smoothstep(0.09, 0.70, absf(tilt.x))


static func rub_travel(offset_x: float, stage_width: float) -> float:
	var limit := stage_width * 0.025
	return clampf(offset_x * 0.12, -limit, limit)


static func write_pose(material: ShaderMaterial, tilt: Vector2, uv := CENTER_UV, light := 0.0) -> void:
	material.set_shader_parameter(&"tilt", tilt)
	material.set_shader_parameter(&"pointer_uv", uv)
	material.set_shader_parameter(&"hover_strength", light)


static func write_shadow(material: ShaderMaterial, shadow: Color, tilt: Vector2, exposure: float) -> void:
	var inspection := smoothstep(0.14, 0.72, maxf(absf(tilt.x), exposure * 0.7))
	material.set_shader_parameter(&"drop_shadow", Vector4(shadow.r, shadow.g, shadow.b, lerpf(shadow.a, 0.12, inspection)))


static func draw_guide(canvas: CanvasItem, point: Vector2, light: float, units: float) -> void:
	var radius := 8.0 * units
	canvas.draw_circle(point, radius, Color(0.9, 0.95, 1.0, 0.09 * light), true, -1.0, true)
	canvas.draw_arc(point, radius, 0.0, TAU, 32, Color(0.1, 0.13, 0.19, 0.48 * light), 2.0 * units, true)
	canvas.draw_arc(point, radius, 0.0, TAU, 32, Color(0.95, 0.98, 1.0, 0.83 * light), units, true)
	canvas.draw_circle(point, 1.5 * units, Color(1.0, 0.97, 0.90, 0.80 * light), true, -1.0, true)
