extends SceneTree

const MAIN := preload("res://game/main.tscn")
const GALLERY := preload("res://game/ui/screens/card_gallery.gd")
const FULL_ART_SAMPLE := preload("res://game/cards/full_art_parallax_sample.gd")
const CANVAS_SIZE := Vector2i(512, 680)
const CARD_SIZE := Vector2(430, 600)
const CARD_FRACTION := CARD_SIZE / Vector2(CANVAS_SIZE)
const SURFACE_ASPECT := 630.0 / 880.0
const CENTER := Vector2(0.5, 0.5)
const BACKGROUND := Color("#262626")
const SIDES: Array[float] = [-0.72, 0.72]
const LAYERS: Array[String] = ["parallax_background", "parallax_subject", "parallax_foreground"]
const MORPEKO_FACE := "res://assets/cards/illustrations/m0_poke_holo/swshp_swsh012.png"
const LUX_FACE := "res://assets/cards/illustrations/m0_lux/ogs_021.png"
const LUX_MASK := "res://assets/cards/shared/m0_lux/ogs_021_sweep_mask.png"
const LUX_GROUP := 18
const LUX_STYLES: Array[String] = ["白光", "金闪", "彩虹"]
const LUX_FILES: Array[String] = ["white", "gold", "rainbow"]
const LUX_FOV := 90.0
const SURFACE_COSMOS := "卡面星空闪"
const FULL_FACE_COSMOS := "3D 全闪膜"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var capture_motion := "--motion" in arguments
	var capture_gpu := "--capture" in arguments or capture_motion
	if capture_gpu and not _check(RenderingServer.get_rendering_device() != null,
			"Use the Mobile GPU renderer, without --headless, to capture or measure frames"):
		return

	var viewport := SubViewport.new()
	viewport.size = CANVAS_SIZE
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var background := ColorRect.new()
	background.size = CANVAS_SIZE
	background.color = BACKGROUND
	viewport.add_child(background)
	var scene := MAIN.instantiate()
	viewport.add_child(scene)
	await process_frame
	var gallery := scene.find_child("StartupScreen") as Control
	(gallery.find_child("CardFaceTab") as Button).pressed.emit()
	await process_frame
	var preview := scene.find_child("CardPreview") as Control
	if not _check(gallery != null and preview != null, "Both card modes should use the main preview"):
		return
	var selectors := gallery.find_child("Selectors") as HBoxContainer
	var rarity := gallery.find_child("RaritySelector") as OptionButton
	var effect := gallery.find_child("EffectSelector") as OptionButton
	var mode := gallery.find_child("ParallaxSelector") as OptionButton
	var samples := gallery.find_child("Samples") as HBoxContainer
	if not _check(selectors != null and rarity != null and effect != null and mode != null
			and rarity.get_parent().get_parent() == selectors and effect.get_parent().get_parent() == selectors
			and mode.get_parent().get_parent() == selectors,
			"Card art, native foil, and parallax should appear on one horizontal row"):
		return
	if not _check(samples != null and samples.get_child_count() == 3
			and gallery.find_child("ParallaxSamples") == null and gallery.find_child("ParallaxToggle") == null,
			"The same sample row should be used without a separate parallax category"):
		return
	if not _check(rarity.item_count == 19 and rarity.get_item_text(18) == "拉克丝"
			and rarity.selected == 3 and rarity.text == "星空闪"
			and effect.item_count == 18 and effect.selected == 3 and effect.text == "星空闪" and not effect.disabled,
			"The original group indices should stay intact and the last group should be Lux"):
		return

	var surface := preview.get_node("Surface") as ColorRect
	var material := surface.material as ShaderMaterial
	if not _check(_parallax_off(mode, material) and _offers_parallax(mode)
			and material.get_shader_parameter("reference_fov") == 0.0,
			"Morpeko starts unlayered, offers layering, and keeps the original projection"):
		return
	if not _check_full_art_cards(gallery, rarity, samples):
		return

	preview.reparent(viewport, false)
	preview.set_anchors_preset(Control.PRESET_TOP_LEFT)
	preview.position = Vector2.ZERO
	preview.size = CANVAS_SIZE
	preview.process_mode = Node.PROCESS_MODE_DISABLED
	gallery.hide()
	await process_frame

	_select(rarity, 0)
	samples.get_child(0).pressed.emit()
	var ordinary_face := material.get_shader_parameter("card_face") as Texture2D
	var ordinary_profile: Vector4 = material.get_shader_parameter("foil_profile")
	if not _check(ordinary_face != null and ordinary_face.resource_path != MORPEKO_FACE
			and _parallax_off(mode, material) and _offers_parallax(mode, false)
			and effect.item_count == 18 and effect.selected == 0,
			"An ordinary card should default to its native effect and offer 3D without a foil treatment"):
		return
	var ordinary_rest: Image
	var ordinary_foil: Image
	if capture_gpu:
		_set_capture_geometry(material)
		ordinary_foil = await _capture(viewport, material, 0.0, 1.0)
		ordinary_rest = await _capture(viewport, material, 0.0)
	_select(effect, 1)
	if not _check(effect.selected == 1 and samples.get_child(0).button_pressed and rarity.selected == 0
			and material.get_shader_parameter("card_face") == ordinary_face
			and material.get_shader_parameter("has_reference_style") == false
			and _parallax_off(mode, material),
			"A different preset on an ordinary card should keep the same card and slot and use procedural foil"):
		return
	if capture_gpu:
		_set_capture_geometry(material)
		var alternate := await _capture(viewport, material, 0.0, 1.0)
		if not _check(alternate.get_data() != ordinary_foil.get_data(),
				"The alternate effect should visibly change the same ordinary card"):
			return

	_select(rarity, 3)
	samples.get_child(0).pressed.emit()
	var morpeko_face := material.get_shader_parameter("card_face") as Texture2D
	var morpeko_profile: Vector4 = material.get_shader_parameter("foil_profile")
	if not _check(morpeko_face != null and morpeko_face.resource_path == MORPEKO_FACE
			and _parallax_off(mode, material) and _offers_parallax(mode) and effect.selected == 3,
			"Returning to Morpeko should restore its original face, native Cosmos and no parallax"):
		return
	var morpeko_foil: Image
	if capture_gpu:
		_set_capture_geometry(material)
		morpeko_foil = await _capture(viewport, material, 0.0, 1.0)
	# Exercise the legacy renderer directly now that it is hidden from the gallery.
	var sample: Dictionary = GALLERY.PARALLAX_CARDS[GALLERY.MORPEKO]
	preview.set_parallax_layers(load(sample.background), load(sample.subject), load(sample.foreground),
		sample.layout, sample.depth, true)
	preview.set_parallax_cosmos(material.get_shader_parameter("cosmos_bottom"),
		material.get_shader_parameter("cosmos_middle"), material.get_shader_parameter("cosmos_top"))
	if not _check(material.get_shader_parameter("card_face") == morpeko_face
			and material.get_shader_parameter("has_parallax_layers") == true and _has_three_layers(material)
			and material.get_shader_parameter("parallax_cosmos_enabled") == true
			and material.get_shader_parameter("foil_profile") == morpeko_profile
			and rarity.selected == 3 and effect.item_count == 18 and effect.selected == 3 and effect.text == "星空闪"
			and samples.visible and mode.text == "无分层",
			"Layering should preserve the selected Morpeko face, native Cosmos effect, and sample row"):
		return
	_select(rarity, 3)
	samples.get_child(0).pressed.emit()
	if not _check(mode.selected == 0 and material.get_shader_parameter("parallax_cosmos_enabled") == true,
			"Reselecting the same group or slot should leave the current layered style in place"):
		return
	if not await _check_layered_effects(viewport, material, rarity, effect, samples, capture_gpu):
		return
	if capture_gpu and not await _capture_sample(viewport, material, "gallery-dependent/morpeko", capture_motion):
		return
	if not _check_pointer_tilt(preview, material, "Morpeko"):
		return
	if capture_gpu and not await _check_layer_movement(viewport, material):
		return
	if not await _check_spatial_mode(viewport, preview, material, effect, mode, capture_gpu):
		return

	_select(mode, 0)
	var cosmos_mask := material.get_shader_parameter("reference_mask") as Texture2D
	if not _check(_parallax_off(mode, material) and material.get_shader_parameter("card_face") == morpeko_face
			and material.get_shader_parameter("foil_profile") == morpeko_profile
			and material.get_shader_parameter("use_cosmos_layers") == true and cosmos_mask != null
			and cosmos_mask.resource_path.ends_with("/morpeko_012_mask.webp"),
			"Disabling layers should restore the same Morpeko face and native foil"):
		return
	if capture_gpu:
		_set_capture_geometry(material)
		var restored_morpeko := await _capture(viewport, material, 0.0, 1.0)
		if not _check(restored_morpeko.get_data() == morpeko_foil.get_data(),
				"The original Cosmos hover must be pixel-identical after disabling layering"):
			return

	for slot in [1, 2]:
		_select(mode, 2 if slot == 1 else 1)
		if slot == 2:
			_select(effect, 1)
		samples.get_child(slot).pressed.emit()
		var other_cosmos := material.get_shader_parameter("card_face") as Texture2D
		if not _check(other_cosmos != null and other_cosmos != morpeko_face
				and preview.get_node_or_null("CardDepthViewport") == null
				and _parallax_off(mode, material) and _offers_parallax(mode)
				and effect.selected == 3 and effect.text == "星空闪",
				"Cosmos sample slot %d should reset layering and restore its native foil" % slot):
			return
		samples.get_child(0).pressed.emit()
		if not _check(_parallax_off(mode, material) and _offers_parallax(mode),
				"Returning to the Morpeko slot must make layering available without re-enabling it"):
			return
	_select(mode, 1)
	_select(effect, 1)
	_select(rarity, 0)
	if not _check(_parallax_off(mode, material) and _offers_parallax(mode, false)
			and material.get_shader_parameter("card_face") == ordinary_face
			and material.get_shader_parameter("foil_profile") == ordinary_profile and effect.selected == 0,
			"Switching groups while layering is active must restore the ordinary group without parallax"):
		return
	if capture_gpu:
		_set_capture_geometry(material)
		var restored := await _capture(viewport, material, 0.0)
		var restored_foil := await _capture(viewport, material, 0.0, 1.0)
		if not _check(restored.get_data() == ordinary_rest.get_data()
				and restored_foil.get_data() == ordinary_foil.get_data(),
				"Restored ordinary card and its native hover should match the original pixels"):
			return

	if not await _check_lux(viewport, preview, material, rarity, effect, mode, samples, capture_gpu):
		return
	if not _check_depth_samples(preview, material, rarity, effect, mode, samples):
		return
	if capture_gpu and not await _check_depth_opacity(preview, rarity, mode, samples):
		return
	if capture_gpu and not await _capture_ui():
		return
	print("Card-dependent parallax and Lux foil smoke test passed")
	quit()


func _check_pointer_tilt(preview: Control, material: ShaderMaterial, name: String) -> bool:
	var mouse := InputEventMouseMotion.new()
	mouse.position = preview.size * Vector2(0.78, 0.5)
	preview.call("_gui_input", mouse)
	preview.call("_process", 1.0)
	var mouse_tilt: Vector2 = material.get_shader_parameter("tilt")
	if not _check(mouse_tilt.x > 0.5, "Moving the pointer over %s should tilt the whole card" % name):
		return false
	preview.mouse_exited.emit()
	preview.call("_process", 1.0)
	return _check(material.get_shader_parameter("tilt") == Vector2.ZERO,
		"%s should return to neutral when the pointer leaves" % name)


func _check_lux(viewport: SubViewport, preview: Control, material: ShaderMaterial, rarity: OptionButton,
		effect: OptionButton, mode: OptionButton, samples: HBoxContainer, capture_gpu: bool) -> bool:
	_select(rarity, LUX_GROUP)
	var face := material.get_shader_parameter("card_face") as Texture2D
	var mask := material.get_shader_parameter("reference_mask") as Texture2D
	if not _check(face != null and face.resource_path == LUX_FACE and face.get_size() == Vector2(745, 1040)
			and mask != null and mask.resource_path == LUX_MASK and mask.get_size() == face.get_size()
			and effect.item_count == 21 and effect.selected == LUX_GROUP
			and effect.text == LUX_STYLES[0] and _offers_parallax(mode) and _parallax_off(mode, material),
			"Lux should enter with its shared card face, default white light and no layering"):
		return false
	if not _check(material.get_shader_parameter("reference_fov") == LUX_FOV,
			"Lux should enter with the 90-degree reference field of view"):
		return false
	if not _check_pointer_tilt(preview, material, "Lux"):
		return false
	var captures: Array[Image] = []
	var neutral_rect := Rect2i(Vector2i((Vector2(CANVAS_SIZE) - CARD_SIZE) * 0.5), Vector2i(CARD_SIZE))
	for slot in range(LUX_STYLES.size()):
		var button := samples.get_child(slot) as Button
		if not _check(button != null and button.visible and button.text == LUX_STYLES[slot],
				"Lux should show the %s sample button" % LUX_STYLES[slot]):
			return false
		button.pressed.emit()
		if not _check(button.button_pressed and effect.selected == LUX_GROUP + slot and effect.text == LUX_STYLES[slot]
				and material.get_shader_parameter("card_face") == face and material.get_shader_parameter("reference_mask") == mask
				and material.get_shader_parameter("reference_fov") == LUX_FOV
				and _parallax_off(mode, material),
				"Lux %s should use the same face with its own preset and no layering" % LUX_STYLES[slot]):
			return false
		if capture_gpu:
			_set_capture_geometry(material)
			var rest := await _capture(viewport, material, 0.0, 0.0, 0.34)
			var lit := await _capture(viewport, material, 0.0, 1.0, 0.34)
			var lower := await _capture(viewport, material, 0.0, 1.0, 0.71)
			if not _check(_visible_difference(rest, lit, neutral_rect) and _visible_difference(lit, lower, neutral_rect),
					"Lux %s should visibly light up and move its sweep with the pointer" % LUX_STYLES[slot]):
				return false
			if not _check(_outside_matches(rest, lit, neutral_rect.grow(2)) and _outside_matches(rest, lower, neutral_rect.grow(2))
					and _same_card_corners(rest, lit, neutral_rect) and _same_card_corners(rest, lower, neutral_rect),
					"Lux %s must leave the pixels outside the card untouched" % LUX_STYLES[slot]):
				return false
			if slot == 0:
				var tilted := await _capture(viewport, material, 0.55, 0.0, 0.34)
				if not _check(_visible_difference(rest, tilted, neutral_rect), "Lux should still render whole-card tilt without lighting"):
					return false
			for previous in captures:
				if not _check(_visible_difference(previous, lit, neutral_rect),
						"Lux %s should render a visibly distinct effect on the same card and input" % LUX_STYLES[slot]):
					return false
			captures.append(lit)
	_select(effect, LUX_GROUP)
	if not _check(samples.get_child(2).button_pressed and material.get_shader_parameter("card_face") == face
			and effect.selected == LUX_GROUP and material.get_shader_parameter("reference_fov") == LUX_FOV
			and _parallax_off(mode, material),
			"Selecting white light directly should leave Lux's rainbow sample slot and face selected"):
		return false
	if capture_gpu:
		_set_capture_geometry(material)
		var restored := await _capture(viewport, material, 0.0, 1.0, 0.34)
		if not _check(restored.get_data() == captures[0].get_data(),
				"Restoring the white preset should reproduce the exact original pixels"):
			return false
		if not await _check_lux_reference_projection(viewport, material):
			return false
	if not await _check_lux_tuning(viewport, preview, material, rarity, effect, samples, capture_gpu):
		return false
	var tuned_fov := float(material.get_shader_parameter("reference_fov"))
	_select(mode, 2)
	var view := preview.get_node_or_null("CardDepthViewport") as SubViewport
	if not _check(view != null and material.get_shader_parameter("reference_fov") == 0.0,
			"Lux 3D should use the depth camera"):
		return false
	if not _check_print_layers(view, material, face, "OGS-021"):
		return false
	for slot in range(LUX_STYLES.size()):
		samples.get_child(slot).pressed.emit()
		if not _check(view == preview.get_node_or_null("CardDepthViewport") and effect.selected == LUX_GROUP + slot
				and material.get_shader_parameter("depth_foil") == 2
				and material.get_shader_parameter("card_face") == face,
				"Lux %s should preserve the layers and use its own full-face foil" % LUX_STYLES[slot]):
			return false
	_select(mode, 0)
	if not _check(_parallax_off(mode, material) and material.get_shader_parameter("reference_fov") == tuned_fov
			and effect.selected == LUX_GROUP + 2, "Returning from Lux 3D should restore its tuned projection and selected foil"):
		return false
	_select(rarity, 3)
	samples.get_child(0).pressed.emit()
	var morpeko := material.get_shader_parameter("card_face") as Texture2D
	return _check(morpeko != null and morpeko.resource_path == MORPEKO_FACE
		and effect.item_count == 18 and effect.selected == 3 and _parallax_off(mode, material) and _offers_parallax(mode)
		and material.get_shader_parameter("reference_fov") == 0.0,
		"Returning from Lux should restore Morpeko's native effect, optional layers, and original projection")


func _check_lux_tuning(viewport: SubViewport, preview: Control, material: ShaderMaterial,
		rarity: OptionButton, effect: OptionButton, samples: HBoxContainer, capture_gpu: bool) -> bool:
	var tuning := rarity.get_node_or_null("%PerspectiveTuning") as HBoxContainer
	var strength := rarity.get_node_or_null("%TiltStrengthSlider") as HSlider
	var fov := rarity.get_node_or_null("%PerspectiveFovSlider") as HSlider
	var speed := rarity.get_node_or_null("%ResponseSpeedSlider") as HSlider
	if not _check(tuning != null and tuning.visible and strength != null and fov != null and speed != null,
			"Lux should show all three perspective controls"):
		return false
	var pose := Vector2(0.92, 0.72)
	var initial: Image
	var reduced: Image
	if capture_gpu:
		_set_capture_geometry(material)
		initial = await _capture_pose(viewport, material, pose)
	strength.value = 0.20
	if not _check(is_equal_approx(float(material.get_shader_parameter("reference_tilt_strength")), 0.20),
			"The strength slider must directly update the active projection"):
		return false
	if capture_gpu:
		reduced = await _capture_pose(viewport, material, pose)
		if not _check(initial.get_data() != reduced.get_data(),
				"At the same tilt and with lighting off, reduced strength should change the actual card"):
			return false
	fov.value = 75
	if not _check(material.get_shader_parameter("reference_fov") == 75.0,
			"The field-of-view slider must directly update the active projection"):
		return false
	if capture_gpu:
		var narrower := await _capture_pose(viewport, material, pose)
		if not _check(narrower.get_data() != reduced.get_data(),
				"With identical input and strength, reducing FOV should change the rendered card"):
			return false

	speed.value = 4
	var slow := _one_pointer_step(preview, material, 1.0 / 60.0)
	var slow_frame: Image
	var fast_frame: Image
	if capture_gpu:
		material.set_shader_parameter("hover_strength", 0.0)
		await RenderingServer.frame_post_draw
		slow_frame = viewport.get_texture().get_image()
	speed.value = 30
	var fast := _one_pointer_step(preview, material, 1.0 / 60.0)
	if not _check(slow.x > 0.0 and fast.x > slow.x * 4.0,
			"The response slider should change the first rendered tilt step: slow %.3f, fast %.3f" % [slow.x, fast.x]):
		return false
	if capture_gpu:
		material.set_shader_parameter("hover_strength", 0.0)
		await RenderingServer.frame_post_draw
		fast_frame = viewport.get_texture().get_image()
		if not _check(slow_frame.get_data() != fast_frame.get_data(),
				"The response slider must change the first GPU frame even with lighting off"):
			return false
	print("Lux response first 1/60 s tilt: speed 4 = %.4f, speed 30 = %.4f" % [slow.x, fast.x])

	speed.value = 10
	for slot in [1, 2]:
		samples.get_child(slot).pressed.emit()
		if not _check(effect.selected == LUX_GROUP + slot and is_equal_approx(strength.value, 0.20)
				and is_equal_approx(float(material.get_shader_parameter("reference_tilt_strength")), 0.20)
				and fov.value == 75.0 and material.get_shader_parameter("reference_fov") == 75.0 and speed.value == 10.0,
				"Changing the Lux sample must keep session tuning and apply its effect"):
			return false
	_select(rarity, 3)
	var ordinary_rest := _one_pointer_step(preview, material, 1.0 / 60.0)
	var ordinary_target := _one_pointer_step(preview, material, 1.0)
	var default_factor := 1.0 - exp(-16.0 / 60.0)
	if not _check(not tuning.visible and material.get_shader_parameter("reference_fov") == 0.0
			and ordinary_target.x > 0.0 and absf(ordinary_rest.x - ordinary_target.x * default_factor) < 0.002,
			"Other cards must hide Lux tuning, clear FOV, and use the default response speed"):
		return false
	_select(rarity, LUX_GROUP)
	var retained_step := _one_pointer_step(preview, material, 1.0 / 60.0)
	var retained_target := _one_pointer_step(preview, material, 1.0)
	var lux_factor := 1.0 - exp(-10.0 / 60.0)
	return _check(tuning.visible and is_equal_approx(strength.value, 0.20)
		and is_equal_approx(float(material.get_shader_parameter("reference_tilt_strength")), 0.20)
		and fov.value == 75.0 and material.get_shader_parameter("reference_fov") == 75.0 and speed.value == 10.0
		and retained_target.x > 0.0 and absf(retained_step.x - retained_target.x * lux_factor) < 0.002,
		"Returning to Lux must restore its three session values and actual response behavior")


func _one_pointer_step(preview: Control, material: ShaderMaterial, seconds: float) -> Vector2:
	preview.mouse_exited.emit()
	preview.call("_process", 1.0)
	var mouse := InputEventMouseMotion.new()
	mouse.position = preview.size * Vector2(0.78, 0.5)
	preview.call("_gui_input", mouse)
	preview.call("_process", seconds)
	return material.get_shader_parameter("tilt")


func _visible_difference(first: Image, second: Image, area: Rect2i, threshold := 0.045) -> bool:
	var changed := 0
	var samples := 0
	for y in range(area.position.y + 8, area.end.y - 8, 4):
		for x in range(area.position.x + 8, area.end.x - 8, 4):
			var a := first.get_pixel(x, y)
			var b := second.get_pixel(x, y)
			if maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b)) > threshold:
				changed += 1
			samples += 1
	return samples > 0 and float(changed) / float(samples) >= 0.02


func _same_card_corners(first: Image, second: Image, rect: Rect2i) -> bool:
	# These pixels are inside the card's bounding rectangle but outside its rounded corners.
	for point: Vector2i in [rect.position + Vector2i.ONE, rect.end - Vector2i(2, 2),
			Vector2i(rect.end.x - 2, rect.position.y + 1), Vector2i(rect.position.x + 1, rect.end.y - 2)]:
		if first.get_pixelv(point) != second.get_pixelv(point):
			return false
	return true


func _check_lux_reference_projection(viewport: SubViewport, material: ShaderMaterial) -> bool:
	var backing := viewport.get_child(0) as ColorRect
	viewport.transparent_bg = true
	backing.hide()
	var neutral := await _capture_pose(viewport, material, Vector2.ZERO)
	material.set_shader_parameter("reference_fov", 0.0)
	var legacy_neutral := await _capture_pose(viewport, material, Vector2.ZERO)
	var legacy_right := await _capture_pose(viewport, material, Vector2.RIGHT)
	material.set_shader_parameter("reference_fov", LUX_FOV)
	if not _check(_opaque_bounds(neutral).has_area() and neutral.get_data() == legacy_neutral.get_data(),
			"The face at rest should match the original projection pixel for pixel"):
		return false

	var output := preload("res://tests/tmp_paths.gd").workspace("render").path_join("lux-preview/perspective")
	if not _check(DirAccess.make_dir_recursive_absolute(output) == OK, "Create the Lux perspective proof directory"):
		return false
	var right := await _capture_pose(viewport, material, Vector2.RIGHT)
	var left := await _capture_pose(viewport, material, Vector2.LEFT)
	var down := await _capture_pose(viewport, material, Vector2.DOWN)
	var up := await _capture_pose(viewport, material, Vector2.UP)
	var right_bounds := _opaque_bounds(right)
	var left_bounds := _opaque_bounds(left)
	var down_bounds := _opaque_bounds(down)
	var up_bounds := _opaque_bounds(up)
	if not _check(right_bounds != _opaque_bounds(legacy_right)
			and _opaque_span(right, right_bounds, 0.82, true) > _opaque_span(right, right_bounds, 0.18, true) + 6
			and _opaque_span(left, left_bounds, 0.18, true) > _opaque_span(left, left_bounds, 0.82, true) + 6,
			"Without hover, yaw should produce a different silhouette from legacy and make the pointed-at edge nearer"):
		return false
	if not _check(_opaque_span(down, down_bounds, 0.82, false) > _opaque_span(down, down_bounds, 0.18, false) + 6
			and _opaque_span(up, up_bounds, 0.18, false) > _opaque_span(up, up_bounds, 0.82, false) + 6,
			"Without hover, pitch should make the lower or upper edge nearer according to pointer direction"):
		return false
	var viewport_center := Rect2i(Vector2i(2, 2), CANVAS_SIZE - Vector2i(4, 4))
	var proof := {"rest": neutral, "legacy-right": legacy_right,
		"right": right, "left": left, "down": down, "up": up}
	var corner_poses := {"upper-left": Vector2(-1, -1), "upper-right": Vector2(1, -1),
		"lower-left": Vector2(-1, 1), "lower-right": Vector2(1, 1)}
	for name: String in corner_poses:
		var corner := await _capture_pose(viewport, material, corner_poses[name])
		var bounds := _opaque_bounds(corner)
		if not _check(bounds.size.x > 200 and bounds.size.y > 280 and viewport_center.encloses(bounds),
				"Extreme %s tilt should fit the slot without a clipped edge or collapsed card: %s" % [name, bounds]):
			return false
		proof[name] = corner
		print("Lux %s projected opaque bounds: %s" % [name, bounds])
	for name: String in proof:
		var capture: Image = proof[name]
		if not _check(capture.save_png(output.path_join(name + ".png")) == OK, "Save Lux perspective proof: %s" % name):
			return false
	backing.show()
	viewport.transparent_bg = false
	return true


func _opaque_bounds(image: Image) -> Rect2i:
	var start := image.get_size()
	var end := Vector2i.ZERO
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			if image.get_pixel(x, y).a > 0.75:
				start = start.min(Vector2i(x, y))
				end = end.max(Vector2i(x + 1, y + 1))
	return Rect2i(start, (end - start).max(Vector2i.ZERO))


func _opaque_span(image: Image, bounds: Rect2i, fraction: float, vertical: bool) -> int:
	var count := 0
	if vertical:
		var x := bounds.position.x + int(bounds.size.x * fraction)
		for y in range(bounds.position.y, bounds.end.y):
			if image.get_pixel(x, y).a > 0.75:
				count += 1
	else:
		var y := bounds.position.y + int(bounds.size.y * fraction)
		for x in range(bounds.position.x, bounds.end.x):
			if image.get_pixel(x, y).a > 0.75:
				count += 1
	return count


func _select(selector: OptionButton, index: int) -> void:
	selector.select(index)
	selector.item_selected.emit(index)


func _offers_parallax(mode: OptionButton, full_foil := true) -> bool:
	return mode.item_count == (3 if full_foil else 2) and mode.get_item_text(0) == "无分层" \
		and mode.get_item_text(1) == "真 3D 分层" and (not full_foil or mode.get_item_text(2) == FULL_FACE_COSMOS)


func _parallax_off(mode: OptionButton, material: ShaderMaterial) -> bool:
	return mode.selected == 0 and mode.text == "无分层" \
		and material.get_shader_parameter("has_parallax_layers") == false \
		and material.get_shader_parameter("parallax_cosmos_enabled") == false \
		and material.get_shader_parameter("use_depth_view") == false


# Scan a rectangle wholly inside the projected paper. MSAA can leave isolated
# transparent pixels at a window or a glyph even if both materials are bound.
func _check_depth_opacity(preview: Control, rarity: OptionButton, mode: OptionButton, samples: HBoxContainer) -> bool:
	for sample in [Vector2i(0, 0), Vector2i(7, 0), Vector2i(9, 0), Vector2i(9, 2)]:
		_select(rarity, sample.x)
		samples.get_child(sample.y).pressed.emit()
		_select(mode, 1)
		var view := preview.get_node("CardDepthViewport") as SubViewport
		var camera: Camera3D = view.get("_camera")
		var card: Node3D = view.get("_card")
		var paper: Vector2 = view.get("_paper_size")
		preview.set_process(false)
		for tilt in [Vector2.LEFT, Vector2.RIGHT, Vector2(-1.0, -1.0), Vector2(1.0, 1.0)]:
			view.call("show_pose", tilt, Vector2(0.5, 0.5), 0.0)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var shot := view.get_texture().get_image()
			var lo := Vector2.ZERO
			var hi := Vector2(shot.get_size())
			for x: float in [-0.47, 0.47]:
				for y: float in [-0.47, 0.47]:
					var p := camera.unproject_position(card.to_global(Vector3(x * paper.x, y * paper.y, 0.0)))
					if x < 0.0:
						lo.x = maxf(lo.x, p.x)
					else:
						hi.x = minf(hi.x, p.x)
					if y > 0.0:
						lo.y = maxf(lo.y, p.y)
					else:
						hi.y = minf(hi.y, p.y)
			var interior := Rect2i(Vector2i(lo.ceil()), Vector2i(hi.floor() - lo.ceil()))
			if not _check(interior.has_area() and shot.get_region(interior).detect_alpha() == Image.ALPHA_NONE,
					"%s should have opaque print and window edges at tilt %s" % [GALLERY.SHOWCASE[sample.x][1][sample.y], tilt]):
				return false
		_select(mode, 0)
	return true


func _check_print_layers(view: SubViewport, material: ShaderMaterial, face: Texture2D, card: String) -> bool:
	var layers: Array[ShaderMaterial] = view.get("_layer_materials")
	var plate := layers[0]
	var fire := card == "SWSHP SWSH179"
	if not _check(plate.get_shader_parameter("edge_field") != null
			and plate.get_shader_parameter("original_print") == face
			and view.get("_recover_edges") == (not fire),
			"%s should use only its own original print and cutout coverage" % card):
		return false
	if fire:
		var registration := view.get("registration") as Texture2D
		if not _check(registration != null and layers.size() == 3
				and registration.resource_path == FULL_ART_SAMPLE.directory_for(card).path_join("registration.svg")
				and plate.get_shader_parameter("edge_field") == registration
				and material.get_shader_parameter("depth_registration") == registration
				and plate.get_shader_parameter("electric_arcs") == false
				and layers[1].get_shader_parameter("registered_plane") == 2,
				"Flareon needs its traced feet and tail, fireplace plate and separate yarn."):
			return false
	for index in range(2 if fire else 1, layers.size()):
		if not _check(layers[index].get_shader_parameter("original_print") == face
				and layers[index].get_shader_parameter("print_cutout") == true,
				"%s layer %d must not expose baked-in print erasures" % [card, index]):
			return false
	var has_prop := layers.size() == 3
	var printed: bool = material.get_shader_parameter("depth_print_mask") != null
	if not _check((plate.get_shader_parameter("prop_mask") != null) == has_prop
			and material.get_shader_parameter("depth_has_prop") == (has_prop and printed),
			"%s must preserve separate foreground coverage" % card):
		return false
	if has_prop:
		var placement: Vector4 = plate.get_shader_parameter("cutout_placement")
		var actor: Vector2 = layers[1].get_shader_parameter("depth_placement")
		var prop: Vector2 = layers[2].get_shader_parameter("depth_placement")
		if not _check(placement.is_equal_approx(Vector4(actor.x, actor.y, prop.x, prop.y))
				and (not printed or material.get_shader_parameter("parallax_foreground") == layers[2].get_shader_parameter("paint")),
				"%s should register its foreground separately at the actual render depth" % card):
			return false
	return true


func _check_depth_samples(preview: Control, material: ShaderMaterial, rarity: OptionButton,
		effect: OptionButton, mode: OptionButton, samples: HBoxContainer) -> bool:
	for group in range(LUX_GROUP):
		_select(rarity, group)
		var full_foil := group != 0
		for slot in range(3):
			samples.get_child(slot).pressed.emit()
			var card: String = GALLERY.SHOWCASE[group][1][slot]
			var stem := card.to_lower().replace(" ", "_")
			var face := material.get_shader_parameter("card_face") as Texture2D
			if not _check(face != null and face.resource_path.ends_with("/" + stem + ".png")
					and _offers_parallax(mode, full_foil) and _parallax_off(mode, material)
					and preview.get_node_or_null("CardDepthViewport") == null and effect.selected == group,
					"%s should load its own card and reset to unlayered native rendering" % card):
				return false
			_select(mode, 2 if full_foil else 1)
			var view := preview.get_node_or_null("CardDepthViewport") as SubViewport
			var profile: Vector4 = material.get_shader_parameter("foil_profile")
			var mask := material.get_shader_parameter("depth_print_mask") as Texture2D
			if not _check(view != null and view.find_children("*", "MeshInstance3D", true, false).size() >= 5
					and int(profile.x) == group and material.get_shader_parameter("depth_foil") == (2 if full_foil else 0)
					and (mask == null or mask.get_size() == face.get_size()),
					"%s should retain its native effect on at least two 3D artwork layers" % card):
				return false
			if card == "SWSHP SWSH183":
				var art := view.get("_background") as ShaderMaterial
				var city := art.get_shader_parameter("paint") as Texture2D
				var actor := material.get_shader_parameter("parallax_subject") as Texture2D
				var registration := view.get("registration") as Texture2D
				if not _check(registration != null and city != null and registration.get_size() == city.get_size()
						and art.get_shader_parameter("registered_plane") == 1
						and art.get_shader_parameter("electric_arcs") == true
						and art.get_shader_parameter("original_print") == face
						and art.get_shader_parameter("edge_field") == registration
						and material.get_shader_parameter("depth_registration") == registration
						and material.get_shader_parameter("depth_has_registration"),
						"Jolteon needs its original electric arcs and a common artwork and foil cutout."):
					return false
				if not _check(city != null and actor != null and city.get_size() == actor.get_size()
						and city.resource_path == FULL_ART_SAMPLE.directory_for(card).path_join("background.png")
						and actor.resource_path == FULL_ART_SAMPLE.directory_for(card).path_join("subject.png")
						and mask != null and not view.get("_recover_edges")
						and not material.get_shader_parameter("depth_feather_artwork_window"),
						"The city and its moving silhouette must share the same clean full-art registration."):
					return false
			elif card != GALLERY.MORPEKO and not _check_print_layers(view, material, face, card):
				return false
			if slot == 0 and group >= 6 and group <= 16:
				var bounds: Vector4 = material.get_shader_parameter("depth_artwork_bounds")
				if not _check(bounds.z - bounds.x > 0.84 and bounds.w - bounds.y > 0.74 and mask != null,
						"%s should use the extended art and keep its lettering on the card plane" % card):
					return false
			_select(mode, 0)
			if not _check(_parallax_off(mode, material) and preview.get_node_or_null("CardDepthViewport") == null
					and not material.get_shader_parameter("depth_has_registration")
					and material.get_shader_parameter("depth_registration") == null
					and not material.get_shader_parameter("depth_has_prop")
					and material.get_shader_parameter("parallax_foreground") == null,
					"%s should release its depth viewport when layering is disabled" % card):
				return false
	return true


func _check_full_art_cards(gallery: Control, rarity: OptionButton, samples: HBoxContainer) -> bool:
	var action := gallery.find_child("FullArtAction") as Button
	var full_art := gallery.find_child("FullArtParallaxPrototype") as Control
	var back := full_art.find_child("PrototypeBack") as Button
	var cases := [
		[3, 0, "morpeko_swshp_swsh012", "full_art_parallax_v2/morpeko_swshp_swsh012/background.png"],
		[1, 2, "morpeko_swsh12_116", "m0_poke_holo_parallax/swsh12_116/background.png"],
		[8, 0, "mew_v_swsh8_250", "m0_poke_holo_parallax/swsh8_250/background.png"],
		[9, 0, "flareon_v_swshp_swsh179", "m0_poke_holo_parallax/swshp_swsh179/background.png"],
		[9, 2, "jolteon_v_swshp_swsh183", "m0_poke_holo_parallax/swshp_swsh183/background.png"],
		[LUX_GROUP, 0, "lux_ogs_021", "m0_poke_holo_parallax/ogs-021/background.png"],
	]
	for entry in cases:
		_select(rarity, entry[0])
		samples.get_child(entry[1]).pressed.emit()
		var card_number := String(gallery.call("_current_card"))
		var folder := FULL_ART_SAMPLE.directory_for(card_number)
		if not _check(folder.get_file() == entry[2]
				and action.is_visible_in_tree() and not action.disabled,
				"%s should offer full-art preview from its own card folder" % card_number):
			return false
		action.pressed.emit()
		var depth_view := full_art.get_node_or_null("PrototypeDepthViewport") as SubViewport
		if not _check(full_art.is_visible_in_tree() and depth_view != null,
				"%s should open a full-art viewport" % card_number):
			return false
		var layers: Array[ShaderMaterial] = depth_view.get("_layer_materials")
		var background := layers[0].get_shader_parameter("paint") as Texture2D
		var expected_path: String = folder.path_join("background.png") \
			if FULL_ART_SAMPLE.has_authored_layers(card_number) else entry[3]
		if not _check(background != null and background.resource_path.ends_with(expected_path),
				"%s must use the selected card's background layer" % card_number):
			return false
		if card_number == "SWSHP SWSH179" and not _check(layers.size() == 3
				and depth_view.get("registration") != null and layers[0].get_shader_parameter("has_prop"),
				"Free-turn Flareon should retain the same cutout and yarn as the gallery."):
			return false
		back.pressed.emit()
		if not _check(action.is_visible_in_tree() and not full_art.visible
				and full_art.get_node_or_null("PrototypeDepthViewport") == null,
				"Returning should restore the selected card and release its full-art viewport"):
			return false
	return true


func _check_spatial_mode(viewport: SubViewport, preview: Control, material: ShaderMaterial,
		effect: OptionButton, mode: OptionButton, capture_gpu: bool) -> bool:
	_select(mode, 1)
	var depth_view := preview.get_node_or_null("CardDepthViewport") as SubViewport
	var surface_option := effect.item_count - 1
	if not _check(depth_view != null and depth_view.find_children("*", "MeshInstance3D", true, false).size() == 6
			and material.get_shader_parameter("use_depth_view") == true
			and material.get_shader_parameter("has_parallax_layers") == false and effect.selected == 3
			and effect.item_count == 19 and effect.get_item_text(surface_option) == SURFACE_COSMOS,
			"Morpeko's 3D mode should render the paper mesh and all three artwork layers with its native preset"):
		return false
	if capture_gpu:
		var tilt := Vector2(0.86, -0.50)
		var pointer := Vector2(0.32, 0.28)
		var bare := await _capture_spatial(viewport, preview, tilt, pointer, Vector3.ZERO)
		var film := await _capture_spatial(viewport, preview, tilt, pointer, Vector3(1, 0, 0))
		var glare_left := await _capture_spatial(viewport, preview, tilt, pointer, Vector3(0, 1, 1))
		var glare_right := await _capture_spatial(viewport, preview, tilt, Vector2(0.72, 0.31), Vector3(0, 1, 1))
		var art := Rect2i(95, 107, 316, 198)
		var text_area := Rect2i(110, 393, 278, 104)
		if not _check(_visible_difference(bare, film, art) and not _visible_difference(bare, film, text_area)
				and _visible_difference(bare, glare_left, art) and _visible_difference(glare_left, glare_right, art),
				"3D Cosmos must light the background without spilling onto text, and glare must follow the cursor"):
			return false
		var native := await _capture_spatial(viewport, preview, tilt, pointer, Vector3.ONE)
		_select(effect, 1)
		var trial := await _capture_spatial(viewport, preview, tilt, pointer, Vector3.ONE)
		if not _check(mode.selected == 1 and depth_view == preview.get_node("CardDepthViewport")
				and _visible_difference(native, trial, art), "Alternate presets should work on the same 3D card"):
			return false
		_select(effect, 3)
		var restored := await _capture_spatial(viewport, preview, tilt, pointer, Vector3.ONE)
		if not _check(not _visible_difference(native, restored, art), "Restoring native Cosmos should reproduce the 3D appearance"):
			return false
		_select(effect, surface_option)
		var surface_bare := await _capture_spatial(viewport, preview, tilt, pointer, Vector3.ZERO)
		var surface_film := await _capture_spatial(viewport, preview, tilt, pointer, Vector3(1, 0, 0))
		var surface_glare := await _capture_spatial(viewport, preview, tilt, pointer, Vector3(0, 1, 1))
		var neutral_film := await _capture_spatial(viewport, preview, Vector2.ZERO, pointer, Vector3(1, 0, 0))
		var neutral_bare := await _capture_spatial(viewport, preview, Vector2.ZERO, pointer, Vector3.ZERO)
		if not _check(bare.get_data() == surface_bare.get_data() and glare_left.get_data() == surface_glare.get_data()
				and neutral_film.get_data() == neutral_bare.get_data()
				and _visible_difference(film, surface_film, art)
				and not _visible_difference(bare, surface_film, text_area),
				"The comparison should change only the film, stay quiet at rest, and keep foil off the text"):
			return false
		_select(mode, 2)
		if not _check(preview.get_node_or_null("CardDepthViewport") == depth_view and effect.item_count == 18
				and effect.selected == 3 and material.get_shader_parameter("depth_foil") == 2,
				"Full-face layering should select native Cosmos on the same 3D viewport"):
			return false
		var full_face_film := await _capture_spatial(viewport, preview, tilt, pointer, Vector3(1, 0, 0))
		var full_face_glare := await _capture_spatial(viewport, preview, tilt, pointer, Vector3(0, 1, 1))
		if not _check(glare_left.get_data() == full_face_glare.get_data(), "Full-face foil should use the same glare"):
			return false
		if not _check(_visible_difference(surface_film, full_face_film, text_area, 0.018),
				"Full-face foil should reach below the artwork even with the reduced strength in the text area"):
			return false
		if not _check(not _visible_difference(bare, full_face_film, Rect2i(2, 300, 24, 240)),
				"Full-face foil should respect the card outline"):
			return false
		_select(mode, 1)
		var background_again := await _capture_spatial(viewport, preview, tilt, pointer, Vector3.ONE)
		if not _check(native.get_data() == background_again.get_data(), "Returning from surface film should reproduce the background film"):
			return false
	_select(effect, surface_option)
	_select(mode, 2)
	if not _check(preview.get_node_or_null("CardDepthViewport") == depth_view
			and material.get_shader_parameter("depth_foil") == 2 and mode.selected == 2
			and effect.selected == 3 and effect.item_count == 18,
			"Full-face layering should reuse the 3D preview and replace the artwork-only style with native Cosmos"):
		return false
	_select(mode, 0)
	return _check(preview.get_node_or_null("CardDepthViewport") == null
		and depth_view.render_target_update_mode == SubViewport.UPDATE_DISABLED
		and material.get_shader_parameter("use_depth_view") == false
		and material.get_shader_parameter("depth_foil") == 0
		and effect.item_count == 18 and effect.selected == 3
		and _parallax_off(mode, material),
		"Leaving 3D should stop its render and restore unlayered Cosmos")


func _capture_spatial(viewport: SubViewport, preview: Control, tilt: Vector2, pointer: Vector2, weights: Vector3) -> Image:
	preview.set_lighting_layer_weights(weights)
	preview.set("_target_tilt", tilt)
	preview.set("_target_pointer", pointer)
	preview.set("_target_hover", 1.0)
	preview._process(1.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _has_three_layers(material: ShaderMaterial) -> bool:
	var textures := {}
	for layer in LAYERS:
		var texture := material.get_shader_parameter(layer) as Texture2D
		if texture == null:
			return false
		textures[texture] = true
	return textures.size() == 3


func _check_layered_effects(viewport: SubViewport, material: ShaderMaterial,
		rarity: OptionButton, effect: OptionButton,
		samples: HBoxContainer, capture_gpu: bool) -> bool:
	var face: Texture2D = material.get_shader_parameter("card_face")
	var mask: Texture2D = material.get_shader_parameter("reference_mask")
	var foil: Texture2D = material.get_shader_parameter("reference_foil")
	var bindings := LAYERS.map(func(layer: String): return material.get_shader_parameter(layer))
	var native: Image
	var reverse: Image
	if capture_gpu:
		_set_capture_geometry(material)
		native = await _capture(viewport, material, 0.36, 1.0, 0.28)
	for index in [1, 5]:
		_select(effect, index)
		var profile: Vector4 = material.get_shader_parameter("foil_profile")
		var trial_mask = material.get_shader_parameter("reference_mask")
		var trial_foil = material.get_shader_parameter("reference_foil")
		if not _check(effect.selected == index and rarity.selected == 3 and samples.get_child(0).button_pressed
				and material.get_shader_parameter("card_face") == face
				and material.get_shader_parameter("has_parallax_layers") == true
				and LAYERS.map(func(layer: String): return material.get_shader_parameter(layer)) == bindings
				and material.get_shader_parameter("has_reference_style") == false and int(profile.x) == index
				and (trial_mask == null or trial_mask == mask) and (trial_foil == null or trial_foil == foil),
				"Trial effect %d should keep the same Morpeko face, slot and layers without using another card's film" % index):
			return false
		if capture_gpu:
			_set_capture_geometry(material)
			var trial := await _capture(viewport, material, 0.36, 1.0, 0.28)
			if not _check(trial.get_data() != native.get_data()
					and (reverse == null or trial.get_data() != reverse.get_data()),
					"Layered Morpeko's trial effect %d should render differently from Cosmos and other trials" % index):
				return false
			reverse = trial
	_select(effect, 3)
	if not _check(material.get_shader_parameter("parallax_cosmos_enabled") == true
			and material.get_shader_parameter("has_reference_style") == true,
			"Returning to preset 3 should restore native layered Cosmos"):
		return false
	if capture_gpu:
		_set_capture_geometry(material)
		var restored := await _capture(viewport, material, 0.36, 1.0, 0.28)
		return _check(restored.get_data() == native.get_data(),
			"The identical input should reproduce native layered Cosmos after trying other presets")
	return true


func _capture_sample(viewport: SubViewport, material: ShaderMaterial, folder: String, motion: bool) -> bool:
	_set_capture_geometry(material)
	var output := preload("res://tests/tmp_paths.gd").workspace("render").path_join(folder)
	if not _check(DirAccess.make_dir_recursive_absolute(output) == OK, "Create the capture directory for %s" % folder):
		return false
	return await _record_native(viewport, material, output, motion)


func _capture_ui() -> bool:
	var ui_viewport := SubViewport.new()
	ui_viewport.size = Vector2i(480, 1040)
	ui_viewport.size_2d_override = Vector2i(1125, 2436)
	ui_viewport.size_2d_override_stretch = true
	ui_viewport.disable_3d = true
	ui_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(ui_viewport)
	var scene := MAIN.instantiate()
	ui_viewport.add_child(scene)
	await process_frame
	(scene.find_child("CardFaceTab") as Button).pressed.emit()
	await process_frame
	var rarity := scene.find_child("RaritySelector") as OptionButton
	var effect := scene.find_child("EffectSelector") as OptionButton
	var mode := scene.find_child("ParallaxSelector") as OptionButton
	var samples := scene.find_child("Samples") as HBoxContainer
	var preview := scene.find_child("CardPreview") as Control
	var output := preload("res://tests/tmp_paths.gd").workspace("render").path_join("gallery-dependent")
	_select(rarity, 0)
	samples.get_child(0).pressed.emit()
	_select(effect, 1)
	var mouse := InputEventMouseMotion.new()
	mouse.position = preview.size * Vector2(0.59, 0.32)
	preview.call("_gui_input", mouse)
	preview.call("_process", 1.0)
	if not await _save_ui(ui_viewport, output.path_join("ui-ordinary-other-effect.png")):
		return false
	_select(rarity, 3)
	samples.get_child(0).pressed.emit()
	_select(mode, 1)
	mouse.position = preview.size * Vector2(0.85, 0.38)
	preview.call("_gui_input", mouse)
	preview.call("_process", 1.0)
	if not await _save_ui(ui_viewport, output.path_join("ui-morpeko-spatial.png")):
		return false
	_select(effect, effect.item_count - 1)
	if not await _save_ui(ui_viewport, output.path_join("ui-morpeko-surface-cosmos.png")):
		return false
	_select(mode, 2)
	if not await _save_ui(ui_viewport, output.path_join("ui-morpeko-full-face-cosmos.png")):
		return false
	mouse.position = preview.size * Vector2(0.59, 0.32)
	var lux_output := preload("res://tests/tmp_paths.gd").workspace("render").path_join("lux-preview")
	if not _check(DirAccess.make_dir_recursive_absolute(lux_output) == OK, "Create the Lux UI preview directory"):
		return false
	_select(rarity, LUX_GROUP)
	for slot in range(LUX_FILES.size()):
		samples.get_child(slot).pressed.emit()
		preview.call("_gui_input", mouse)
		preview.call("_process", 1.0)
		if not await _save_ui(ui_viewport, lux_output.path_join("ui-" + LUX_FILES[slot] + ".png")):
			return false
	samples.get_child(0).pressed.emit()
	(rarity.get_node("%TiltStrengthSlider") as HSlider).value = 0.20
	(rarity.get_node("%PerspectiveFovSlider") as HSlider).value = 75.0
	(rarity.get_node("%ResponseSpeedSlider") as HSlider).value = 10.0
	await process_frame
	mouse.position = preview.size * Vector2(0.73, 0.32)
	preview.call("_gui_input", mouse)
	preview.call("_process", 1.0)
	var tuning_output := preload("res://tests/tmp_paths.gd").workspace("render").path_join("lux-tuning")
	if not _check(DirAccess.make_dir_recursive_absolute(tuning_output) == OK, "Create the slider UI preview directory"):
		return false
	if not await _save_ui(ui_viewport, tuning_output.path_join("ui-adjusted.png")):
		return false
	ui_viewport.queue_free()
	return true


func _save_ui(viewport: SubViewport, path: String) -> bool:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	return _check(image != null and image.save_png(path) == OK, "Save the full portrait UI: %s" % path)


func _set_capture_geometry(material: ShaderMaterial) -> void:
	material.set_shader_parameter("card_fill", 1.0)
	material.set_shader_parameter("face_size", CARD_FRACTION * Vector2(SURFACE_ASPECT, 1.0))
	material.set_shader_parameter("radiant_card_size", CARD_SIZE)
	material.set_shader_parameter("lighting_layer_weights", Vector3.ONE)


func _capture(viewport: SubViewport, material: ShaderMaterial,
		horizontal_tilt: float, hover: float = 0.0, pointer_y: float = 0.5) -> Image:
	var pointer := Vector2(0.5 + horizontal_tilt * 0.5, pointer_y)
	return await _capture_pose(viewport, material, Vector2(horizontal_tilt, 0), hover, pointer)


func _capture_pose(viewport: SubViewport, material: ShaderMaterial,
		tilt: Vector2, hover: float = 0.0, pointer: Vector2 = CENTER) -> Image:
	material.set_shader_parameter("tilt", tilt)
	material.set_shader_parameter("pointer_uv", CENTER + (pointer - CENTER) * CARD_FRACTION)
	material.set_shader_parameter("hover_strength", hover)
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _record_native(viewport: SubViewport, material: ShaderMaterial, output: String, motion: bool) -> bool:
	var stable := await _capture(viewport, material, 0)
	var settled := await _capture(viewport, material, 0)
	if not _check(stable.get_data() == settled.get_data(), "The native sample should remain stable at rest"):
		return false
	if not _check(stable.save_png(output.path_join("rest.png")) == OK, "Save the native rest capture"):
		return false
	var hover := 1.0 if material.get_shader_parameter("parallax_cosmos_enabled") == true else 0.0
	for side in SIDES:
		var still := await _capture(viewport, material, side, hover)
		var name := "left.png" if side < 0 else "right.png"
		if not _check(still.save_png(output.path_join(name)) == OK, "Save the native %s capture" % name):
			return false
	if motion:
		var frame_dir := output.path_join("frames")
		if not _check(DirAccess.make_dir_recursive_absolute(frame_dir) == OK, "Create the parallax motion directory"):
			return false
		for frame in range(60):
			var horizontal_tilt := -0.72 * sin(TAU * float(frame) / 60.0)
			var image := await _capture(viewport, material, horizontal_tilt, hover)
			if not _check(image.save_png(frame_dir.path_join("%03d.png" % frame)) == OK, "Save motion frame %d" % frame):
				return false
	return true


func _check_layer_movement(viewport: SubViewport, material: ShaderMaterial) -> bool:
	# Replace only the textures for measurement. Unique colored marks let the test
	# identify each layer after normal rendering, without a debug shader path.
	var colors: Array[Color] = [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1)]
	for index in range(LAYERS.size()):
		var layer: String = LAYERS[index]
		var fixture := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
		fixture.fill(Color(0, 0, 0, 1) if index == 0 else Color(0, 0, 0, 0))
		fixture.fill_rect(Rect2i(55, 22 + index * 36, 18, 12), colors[index])
		material.set_shader_parameter(layer, ImageTexture.create_from_image(fixture))
		material.set_shader_parameter(layer + "_rect", Vector4(0, 0, 1, 1))
	var depth: Vector3 = material.get_shader_parameter("parallax_depth")
	var art: Vector4 = material.get_shader_parameter("artwork_bounds")
	for side in SIDES:
		var area := _projected_art_envelope(art, side)
		material.set_shader_parameter("parallax_depth", Vector3.ZERO)
		var control := await _capture(viewport, material, side)
		material.set_shader_parameter("parallax_depth", depth)
		var moving := await _capture(viewport, material, side)
		if not _check(_outside_matches(control, moving, area),
				"Moving the layers must not change pixels outside the tilted artwork"):
			return false
		var resting_marks := _marker_centers(control, area)
		var moving_marks := _marker_centers(moving, area)
		if not _check(resting_marks.x >= 0 and resting_marks.y >= 0 and resting_marks.z >= 0
				and moving_marks.x >= 0 and moving_marks.y >= 0 and moving_marks.z >= 0,
				"Every fixture marker should remain visible at either side of the card"):
			return false
		var motion := (moving_marks - resting_marks) * signf(side)
		if not _check(motion.x < -0.4 and motion.y > 0.4
				and absf(absf(motion.x) - motion.y) > 0.25
				and motion.z > maxf(-motion.x, motion.y) + 0.25,
				"Background should move opposite the pointer, with distinct subject and foreground motion: %s" % motion):
			return false
		print("Layer motion at tilt %s (background, subject, foreground): %s px" % [side, motion])
	return true


func _projected_art_envelope(bounds: Vector4, tilt_x: float) -> Rect2i:
	# Clip the comparison to a padded bounding box of the tilted picture opening.
	var yaw := 0.247 * tilt_x
	var aspect := Vector2(SURFACE_ASPECT, 1)
	var upper_left := Vector2(INF, INF)
	var lower_right := Vector2(-INF, -INF)
	for u in [bounds.x, bounds.z]:
		for v in [bounds.y, bounds.w]:
			var plane := (Vector2(u, v) - CENTER) * CARD_FRACTION * aspect
			var projected := Vector2(cos(yaw) * plane.x, plane.y) / (1.0 - 0.72 * sin(yaw) * plane.x)
			var pixel := (CENTER + projected / aspect) * Vector2(CANVAS_SIZE)
			upper_left = upper_left.min(pixel)
			lower_right = lower_right.max(pixel)
	var begin := Vector2i(upper_left.floor())
	var end := Vector2i(lower_right.ceil())
	return Rect2i(begin, end - begin).grow(3)


func _outside_matches(first: Image, second: Image, art: Rect2i) -> bool:
	var areas: Array[Rect2i] = [
		Rect2i(0, 0, CANVAS_SIZE.x, art.position.y),
		Rect2i(0, art.end.y, CANVAS_SIZE.x, CANVAS_SIZE.y - art.end.y),
		Rect2i(0, art.position.y, art.position.x, art.size.y),
		Rect2i(art.end.x, art.position.y, CANVAS_SIZE.x - art.end.x, art.size.y),
	]
	for area in areas:
		if first.get_region(area).get_data() != second.get_region(area).get_data():
			return false
	return true


func _marker_centers(image: Image, area: Rect2i) -> Vector3:
	var totals := Vector3.ZERO
	var counts := Vector3.ZERO
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var color := image.get_pixel(x, y)
			if color.r > 0.75 and color.g < 0.25 and color.b < 0.25:
				totals.x += x
				counts.x += 1
			elif color.g > 0.75 and color.r < 0.25 and color.b < 0.25:
				totals.y += x
				counts.y += 1
			elif color.b > 0.75 and color.r < 0.25 and color.g < 0.25:
				totals.z += x
				counts.z += 1
	if counts.x < 4 or counts.y < 4 or counts.z < 4:
		return Vector3(-1, -1, -1)
	return totals / counts


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition
