@tool
extends ShaderMaterial

const EDITOR_VIEWPORT := preload("res://game/cards/card_editor_viewport.gd")
const GRAIN := preload("res://assets/cards/shared/m0_poke_holo/grain.webp")


func configure(view: EDITOR_VIEWPORT, mask: Texture2D) -> void:
	# The editor already projects the layers. Only the foil needs card-space UVs.
	shader = preload("res://game/cards/card_preview.gdshader")
	set_shader_parameter("has_card_face", true)
	set_shader_parameter("use_depth_view", true)
	set_shader_parameter("depth_view", view.get_texture())
	set_shader_parameter("depth_view_tilt", Vector2.ONE)
	set_shader_parameter("drop_shadow", Color.TRANSPARENT)
	set_shader_parameter("reference_noise", GRAIN)
	set_shader_parameter("has_reference_grain", true)
	set_shader_parameter("reference_mask", mask)
	set_shader_parameter("has_reference_mask", mask != null)
	set_shader_parameter("face_size", view.paper_size())
	set_shader_parameter("artwork_bounds", view.artwork_bounds)


func fit(view: EDITOR_VIEWPORT) -> void:
	var fill := view.height_fraction
	set_shader_parameter("card_fill", fill)
	set_shader_parameter("depth_view_aspect", Vector2(view.size).aspect())
	set_shader_parameter("radiant_card_size", view.paper_size() * view.size.y * fill)


func set_profile(profile: Vector4) -> void:
	# Flareon's native V alternate art uses the film weight instead of profile.y.
	var native := int(profile.x) == 9
	set_shader_parameter("has_reference_style", native)
	set_shader_parameter("foil_profile", profile)
	var film := profile.y / 1.5 if native else 1.0
	set_shader_parameter("lighting_layer_weights", Vector3(film, 0.28, 0.28))


func update_pose(angles: Vector2) -> void:
	var radians := angles * PI / 180.0
	var facing := cos(radians.x) * cos(radians.y)
	set_shader_parameter("hover_strength", smoothstep(0.1, 0.5, facing))
	set_shader_parameter("tilt", radians if facing > 0.1 else Vector2.ZERO)
	set_shader_parameter("pointer_uv", (Vector2(0.5, 0.5) + angles / 60.0).clampf(0.0, 1.0))
