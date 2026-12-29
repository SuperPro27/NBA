extends SceneTree

const FOIL_GROUPS := [1, 4, 5, 8, 10, 11, 12, 13, 14, 15, 16, 17]
const FOIL_PATH := "res://assets/cards/shared/m0_poke_holo/"
const POKE_HOLO_GROUPS := 18


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := load("res://game/main.tscn") as PackedScene
	var scene := main.instantiate()
	root.add_child(scene)
	await process_frame
	(scene.find_child("CardFaceTab") as Button).pressed.emit()
	await process_frame
	var preview := scene.find_child("CardPreview") as Control
	if not _check(preview != null, "Main scene should show the M0 card preview"):
		return

	var second := (load("res://game/cards/card_preview.tscn") as PackedScene).instantiate() as Control
	root.add_child(second)
	var surface := preview.get_node("Surface") as ColorRect
	var material := surface.material as ShaderMaterial
	if not _check(material != second.get_node("Surface").material, "Shader state should belong to one preview"):
		return
	second.free()
	if not _check(not material.shader.get_shader_uniform_list().is_empty(), "Card shader should compile with its uniforms"):
		return
	if not _check(material.get_shader_parameter("card_face") is Texture2D, "M0 should load a complete card face"):
		return
	var gallery := scene.find_child("StartupScreen")
	var selector := gallery.find_child("EffectSelector") as OptionButton
	var rarity := gallery.find_child("RaritySelector") as OptionButton
	var samples := gallery.find_child("Samples") as HBoxContainer
	if not _check(rarity != null and rarity.item_count == POKE_HOLO_GROUPS + 1 and selector != null
			and rarity.get_item_text(POKE_HOLO_GROUPS) == "拉克丝" and samples.get_child_count() == 3,
			"The gallery should show the Poke Holo groups and Lux"):
		return
	var cards := {}
	for tier in range(POKE_HOLO_GROUPS):
		rarity.select(tier)
		rarity.item_selected.emit(tier)
		var profile: Vector4 = material.get_shader_parameter("foil_profile")
		if not _check(selector.selected == tier and selector.item_count == POKE_HOLO_GROUPS
				and not selector.disabled and int(profile.x) == tier,
				"Selecting a showcase group should default to its own effect and offer alternate presets"):
			return
		for index in range(samples.get_child_count()):
			var button := samples.get_child(index) as Button
			button.pressed.emit()
			var face := material.get_shader_parameter("card_face") as Texture2D
			var stem := button.text.to_lower().replace(" ", "_")
			var path := "res://assets/cards/illustrations/m0_poke_holo/".path_join(stem + ".png")
			if not _check(face != null and face.resource_path == path,
					"A sample should load its matching Poke Holo PNG"):
				return
			if not _check(face.get_size() == Vector2(734, 1024), "Each sample should use the full-resolution PNG"):
				return
			if not _check(material.get_shader_parameter("has_reference_style") == true
					and material.get_shader_parameter("use_cosmos_layers") == (tier == 3),
					"Each card should use its group's reference style. Card: %s" % button.text):
				return
			var expected_foil := stem + "_foil.webp" if tier in FOIL_GROUPS else ""
			var expected_mask := stem + "_mask.webp" if tier > 0 else ""
			if button.text == "SWSHP SWSH012":
				expected_mask = "morpeko_012_mask.webp"
			if not _check(_uses_texture(material, "foil", expected_foil) and _uses_texture(material, "mask", expected_mask),
					"The preview should bind the textures for this card and clear unused slots. Card: %s" % button.text):
				return
			var expected_variant := 2 if button.text == "SWSH45SV SV110" else 0
			if not _check(material.get_shader_parameter("reference_variant") == expected_variant,
					"Shiny V and basic shiny cards should have distinct style variants"):
				return
			if button.text == "SWSH45 60" or button.text == "SWSH45SV SV094":
				var layout := 2 if button.text == "SWSH45 60" else 1
				if not _check(material.get_shader_parameter("reference_art_layout") == layout,
						"The preview should select the card's reference layout. Card: %s" % button.text):
					return
			cards[face.resource_path] = true
	if not _check(cards.size() == 54, "The 18 groups should have three distinct cards each"):
		return
	var grain := load(FOIL_PATH.path_join("grain.webp")) as Texture2D
	var glitter := load(FOIL_PATH.path_join("glitter.png")) as Texture2D
	for kind in [7, 5, 9, 4]:
		preview.call("set_foil_profile", Vector4(kind, 1, 0, 1))
		var expected := grain if kind in [7, 9] else glitter
		if not _check(expected != null and material.get_shader_parameter("reference_noise") == expected,
				"Switching foil style should select the matching WebGL texture"):
			return
	rarity.select(3)
	rarity.item_selected.emit(3)
	samples.get_child(0).pressed.emit()
	var selected_face: Texture2D = material.get_shader_parameter("card_face")
	for layer in ["cosmos_bottom", "cosmos_middle", "cosmos_top"]:
		if not _check(material.get_shader_parameter(layer) is Texture2D, "Morpeko should load all three reference texture layers"):
			return
	var mask := material.get_shader_parameter("reference_mask") as Texture2D
	if not _check(mask != null and mask.resource_path.ends_with("/morpeko_012_mask.webp"), "Morpeko should use its own foil mask"):
		return
	var mask_image := mask.get_image()
	if not _check(mask_image.get_pixel(100, 140).a > 0.9 and mask_image.get_pixel(366, 256).a < 0.01,
			"The mask should keep the illustration background reflective and cut foil out of the character"):
		return
	var foil := material.get_shader_parameter("reference_foil") as Texture2D
	var alternate_mask := material.get_shader_parameter("cosmos_bottom") as Texture2D
	preview.call("set_reference_textures", foil, alternate_mask, grain, glitter)
	if not _check(material.get_shader_parameter("reference_mask") == alternate_mask,
			"The shared sampler should use the explicit reference mask first"):
		return
	preview.call("set_reference_textures", foil, null, grain, glitter)
	if not _check(not material.get_shader_parameter("has_reference_mask")
			and material.get_shader_parameter("reference_mask") == mask,
			"The shared sampler should fall back to the Cosmos mask"):
		return
	preview.call("set_reference_textures", foil, mask, grain, glitter)
	var bounds: Vector4 = material.get_shader_parameter("artwork_bounds")
	if not _check(bounds.is_equal_approx(Vector4(0.08, 0.0985, 0.92, 0.4715)), "Morpeko should use the reference illustration inset"):
		return
	for effect in range(POKE_HOLO_GROUPS):
		_select_effect(selector, effect)
		var selected_profile: Vector4 = material.get_shader_parameter("foil_profile")
		if not _check(selector.selected == effect and int(selected_profile.x) == effect
				and material.get_shader_parameter("card_face") == selected_face
				and material.get_shader_parameter("reference_mask") == mask
				and material.get_shader_parameter("has_reference_style") == (effect == 3),
				"An alternate effect should use its preset without replacing the card or its own native mask"):
			return
	samples.get_child(1).pressed.emit()
	if not _check(selector.selected == 3 and material.get_shader_parameter("has_reference_style") == true,
			"Selecting another sample in the same group should restore the native effect"):
		return
	samples.get_child(0).pressed.emit()
	var center := preview.size * 0.5
	var mouse := InputEventMouseMotion.new()
	mouse.position = center + preview.size * Vector2(0.24, -0.24)
	preview.call("_gui_input", mouse)
	preview.call("_process", 1.0)
	var tilt: Vector2 = material.get_shader_parameter("tilt")
	if not _check(tilt.x > 0.2 and tilt.y < -0.2, "Mouse motion should tilt the card along both axes"):
		return
	var hover = material.get_shader_parameter("hover_strength")
	var pointer = material.get_shader_parameter("pointer_uv")
	if not _check(hover is float and hover > 0.9 and pointer is Vector2
			and pointer.distance_to(Vector2(0.74, 0.26)) < 0.01, "Hover should send a distinct highlight center and opacity"):
		return
	preview.mouse_exited.emit()
	preview.call("_process", 1.0)
	if not _check(_is_neutral(material), "Mouse exit should return the card to center"):
		return
	if not _check(float(material.get_shader_parameter("hover_strength")) < 0.01, "Mouse exit should fade the highlight"):
		return

	var press := InputEventScreenTouch.new()
	press.index = 7
	press.position = preview.get_global_transform_with_canvas() * (center + preview.size * Vector2(0.24, 0.24))
	press.pressed = true
	root.push_input(press, true)
	preview.call("_process", 1.0)
	if not _check(not _is_neutral(material), "Touch should control the card"):
		return
	var drag := InputEventScreenDrag.new()
	drag.index = 7
	drag.position = preview.get_global_transform_with_canvas() * (center - preview.size)
	root.push_input(drag, true)
	preview.call("_process", 1.0)
	if not _check(material.get_shader_parameter("tilt") == Vector2(-1.0, -1.0), "Outside drag should clamp to the tilt limits"):
		return
	var cancel := InputEventScreenTouch.new()
	cancel.index = 7
	cancel.canceled = true
	root.push_input(cancel, true)
	preview.call("_process", 1.0)
	if not _check(_is_neutral(material), "Touch cancellation should return the card to center"):
		return
	if not _check(float(material.get_shader_parameter("hover_strength")) < 0.01, "Touch cancellation should fade the highlight"):
		return
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var fill = material.get_shader_parameter("card_fill")
		if not _check(fill is float, "The card shader should receive the native-pixel size limit"):
			return
		var face_size: Vector2 = material.get_shader_parameter("face_size")
		var pixel_transform := root.get_final_transform() * preview.get_global_transform_with_canvas()
		var draw_size := pixel_transform.get_scale().abs() * preview.size
		draw_size *= face_size / Vector2(630.0 / 880.0, 1.0) * float(fill)
		if not _check(draw_size.x <= selected_face.get_width() + 1.0 and draw_size.y <= selected_face.get_height() + 1.0,
				"Desktop preview should display the neutral card within the texture dimensions"):
			return
		print("Neutral card display: %s, source: %s" % [Vector2i(draw_size.round()), Vector2i(selected_face.get_size())])
		var card_rect := Rect2(pixel_transform * center - draw_size * 0.5, draw_size)
		var snapshot := root.get_texture().get_image()
		preview.call("_gui_input", mouse)
		preview.call("_process", 1.0)
		await RenderingServer.frame_post_draw
		var tilted := root.get_texture().get_image()
		if not _check(tilted.get_data() != snapshot.get_data(), "Tilt should change the rendered card"):
			return
		var capture_dir := preload("res://tests/tmp_paths.gd").workspace("render")
		var path := capture_dir.path_join("m0-morpeko-reference-foil.png")
		if not _check(tilted.save_png(path) == OK, "GPU screenshot should be saved"):
			return
		material.set_shader_parameter("use_cosmos_layers", false)
		await RenderingServer.frame_post_draw
		var procedural := root.get_texture().get_image()
		if not _check(procedural.get_data() != tilted.get_data() and
				procedural.save_png(capture_dir.path_join("m0-morpeko-procedural.png")) == OK,
				"Reference textures should render differently from procedural foil with the same pose and pointer"):
			return
		material.set_shader_parameter("use_cosmos_layers", true)
		material.set_shader_parameter("hover_strength", 0.0)
		await RenderingServer.frame_post_draw
		var tilted_unlit := root.get_texture().get_image()
		var hotspot_pixel := Vector2i(pixel_transform * mouse.position)
		if not _check(tilted.get_pixelv(hotspot_pixel).get_luminance() > tilted_unlit.get_pixelv(hotspot_pixel).get_luminance() + 0.025,
				"A tilted card should keep the hotspot under the pointer"):
			return
		preview.mouse_exited.emit()
		preview.call("_process", 1.0)
		var left := Vector2(0.30, 0.25)
		var right := Vector2(0.69, 0.27)
		var surface_pixels := pixel_transform.get_scale().abs() * preview.size
		var card_fraction := draw_size / surface_pixels
		if not await _check_reverse_foil(rarity, samples, material, card_rect, card_fraction):
			return
		if not await _check_cosmos_lighting(rarity, samples, material, card_rect, card_fraction):
			return
		if not await _check_full_card_foil(rarity, samples, material, card_rect, card_fraction):
			return
		_select_fixture(rarity, samples, 3, 0)
		_select_effect(selector, 1)
		var lower_card := _uv_region(card_rect, Rect2(0.14, 0.61, 0.72, 0.22))
		var reverse_left := await _lit_frame(material, card_fraction, Vector2(0.30, 0.72), Vector3(1, 0, 0))
		var reverse_right := await _lit_frame(material, card_fraction, Vector2(0.70, 0.72), Vector3(1, 0, 0))
		if not _check(not _region_matches(reverse_left, reverse_right, lower_card),
				"The generic reverse foil should still move across the lower card"):
			return
		_select_effect(selector, 3)
		material.set_shader_parameter("lighting_layer_weights", Vector3.ONE)
		material.set_shader_parameter("hover_strength", 1.0)
		material.set_shader_parameter("pointer_uv", Vector2(0.5, 0.5) + (left - Vector2(0.5, 0.5)) * card_fraction)
		await RenderingServer.frame_post_draw
		var left_lit := root.get_texture().get_image()
		material.set_shader_parameter("pointer_uv", Vector2(0.5, 0.5) + (right - Vector2(0.5, 0.5)) * card_fraction)
		await RenderingServer.frame_post_draw
		var right_lit := root.get_texture().get_image()
		if not _check(_brightness(left_lit, card_rect, left) > _brightness(right_lit, card_rect, left) + 0.03
				and _brightness(right_lit, card_rect, right) > _brightness(left_lit, card_rect, right) + 0.03,
				"The specular highlight should move between two points inside the Morpeko artwork"):
			return
		var appearances := {}
		var card_region := _uv_region(card_rect, Rect2(0.02, 0.02, 0.96, 0.96))
		for effect in range(POKE_HOLO_GROUPS):
			_select_effect(selector, effect)
			await RenderingServer.frame_post_draw
			var rendered := root.get_texture().get_image()
			appearances[hash(rendered.get_region(card_region).get_data())] = true
		if not _check(appearances.size() == POKE_HOLO_GROUPS, "Each foil profile should produce a different rendered frame"):
			return
		if not await _check_rainbow_glare_reset(rarity, samples, material, card_rect, card_fraction):
			return
		if not await _capture_showcase(rarity, samples, material, card_rect, card_fraction, capture_dir):
			return

	print("M0 card preview smoke test passed")
	quit(0)


func _check_rainbow_glare_reset(rarity: OptionButton, samples: HBoxContainer, material: ShaderMaterial,
		card_rect: Rect2, card_fraction: Vector2) -> bool:
	rarity.select(14)
	rarity.item_selected.emit(14)
	samples.get_child(0).pressed.emit()
	material.set_shader_parameter("hover_strength", 0.0)
	material.set_shader_parameter("pointer_uv", Vector2(0.5, 0.5))
	await RenderingServer.frame_post_draw
	var neutral := root.get_texture().get_image()
	material.set_shader_parameter("pointer_uv", Vector2(0.5, 0.5) + Vector2(0.15, 0.20) * card_fraction)
	await RenderingServer.frame_post_draw
	var off_center := root.get_texture().get_image()
	var interior := _uv_region(card_rect, Rect2(0.10, 0.10, 0.80, 0.80))
	return _check(not _region_matches(neutral, off_center, interior),
		"Default rainbow glare should follow pointer distance independently of foil opacity")


func _check_reverse_foil(rarity: OptionButton, samples: HBoxContainer, material: ShaderMaterial,
		card_rect: Rect2, card_fraction: Vector2) -> bool:
	_select_fixture(rarity, samples, 1, 0)
	var art := _uv_region(card_rect, Rect2(0.14, 0.14, 0.72, 0.29))
	var lower_card := _uv_region(card_rect, Rect2(0.14, 0.61, 0.72, 0.22))
	var left := await _lit_frame(material, card_fraction, Vector2(0.30, 0.72), Vector3(1, 0, 0))
	var right := await _lit_frame(material, card_fraction, Vector2(0.70, 0.72), Vector3(1, 0, 0))
	if not _check(not _region_matches(left, right, lower_card),
			"Reverse foil must move across the lower card outside the illustration"):
		return false
	var art_pointer := Vector2(0.60, 0.28)
	var unlit := await _lit_frame(material, card_fraction, art_pointer, Vector3.ZERO)
	var foil := await _lit_frame(material, card_fraction, art_pointer, Vector3(1, 0, 0))
	if not _check(_region_matches(unlit, foil, art), "Reverse foil must leave the illustration uncoated"):
		return false
	var auxiliary := await _lit_frame(material, card_fraction, art_pointer, Vector3(0, 0, 1))
	return _check(not _region_matches(unlit, auxiliary, art) and _region_matches(unlit, auxiliary, lower_card),
		"Reverse auxiliary glare should light the illustration without changing the lower card")


func _check_cosmos_lighting(rarity: OptionButton, samples: HBoxContainer, material: ShaderMaterial,
		card_rect: Rect2, card_fraction: Vector2) -> bool:
	_select_fixture(rarity, samples, 3, 0)
	var art := _uv_region(card_rect, Rect2(0.12, 0.13, 0.76, 0.31))
	var lower_card := _uv_region(card_rect, Rect2(0.16, 0.54, 0.68, 0.32))
	var art_pointer := Vector2(0.69, 0.26)
	var unlit := await _lit_frame(material, card_fraction, art_pointer, Vector3.ZERO)
	var foil := await _lit_frame(material, card_fraction, art_pointer, Vector3(1, 0, 0))
	if not _check(not _region_matches(unlit, foil, art) and _region_matches(unlit, foil, lower_card),
			"Cosmos foil should light the illustration without reaching the lower card"):
		return false
	var main_glare := await _lit_frame(material, card_fraction, Vector2(0.55, 0.68), Vector3(0, 1, 0))
	if not _check(not _region_matches(unlit, main_glare, lower_card),
			"Cosmos main glare should still reach the area below the illustration"):
		return false
	var auxiliary := await _lit_frame(material, card_fraction, art_pointer, Vector3(0, 0, 1))
	return _check(not _region_matches(unlit, auxiliary, art) and _region_matches(unlit, auxiliary, lower_card),
		"Cosmos auxiliary glare should stay inside the illustration")


func _check_full_card_foil(rarity: OptionButton, samples: HBoxContainer, material: ShaderMaterial,
		card_rect: Rect2, card_fraction: Vector2) -> bool:
	var masked_lower_card := _uv_region(card_rect, Rect2(0.69, 0.67, 0.20, 0.17))
	var card_body := _uv_region(card_rect, Rect2(0.04, 0.04, 0.92, 0.92))
	var pointer := Vector2(0.78, 0.73)
	for fixture in [Vector2i(8, 0), Vector2i(15, 1)]:
		_select_fixture(rarity, samples, fixture.x, fixture.y)
		var button := samples.get_child(fixture.y) as Button
		var unlit := await _lit_frame(material, card_fraction, pointer, Vector3.ZERO)
		var foil := await _lit_frame(material, card_fraction, pointer, Vector3(1, 0, 0))
		if not _check(not _region_matches(unlit, foil, masked_lower_card),
				"Full-card foil should reach its mask below the old illustration clip. Card: %s" % button.text):
			return false
		if fixture.x == 15:
			# Ultra Ball's reference mask is transparent at this point in the rules panel.
			var transparent_mask_pixel := Vector2i(card_rect.position + card_rect.size * Vector2(0.46, 0.723))
			if not _check(unlit.get_pixelv(transparent_mask_pixel) == foil.get_pixelv(transparent_mask_pixel),
					"Gold foil should leave transparent regions of the card's own mask alone"):
				return false
		var auxiliary := await _lit_frame(material, card_fraction, pointer, Vector3(0, 0, 1))
		if not _check(_region_matches(unlit, auxiliary, card_body),
				"This full-card style should not add auxiliary glare. Card: %s" % button.text):
			return false
	return true


func _select_fixture(rarity: OptionButton, samples: HBoxContainer, group: int, index: int) -> void:
	rarity.select(group)
	rarity.item_selected.emit(group)
	samples.get_child(index).pressed.emit()


func _select_effect(selector: OptionButton, index: int) -> void:
	selector.select(index)
	selector.item_selected.emit(index)


func _lit_frame(material: ShaderMaterial, card_fraction: Vector2, pointer: Vector2, layers: Vector3) -> Image:
	material.set_shader_parameter("lighting_layer_weights", layers)
	material.set_shader_parameter("pointer_uv", Vector2(0.5, 0.5) + (pointer - Vector2(0.5, 0.5)) * card_fraction)
	material.set_shader_parameter("hover_strength", 1.0)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _uv_region(card_rect: Rect2, uv_rect: Rect2) -> Rect2i:
	var region_start := Vector2i((card_rect.position + uv_rect.position * card_rect.size).ceil())
	var region_end := Vector2i((card_rect.position + uv_rect.end * card_rect.size).floor())
	return Rect2i(region_start, region_end - region_start)


func _region_matches(first: Image, second: Image, region: Rect2i) -> bool:
	return first.get_region(region).get_data() == second.get_region(region).get_data()


func _capture_showcase(rarity: OptionButton, samples: HBoxContainer, material: ShaderMaterial,
		card_rect: Rect2, card_fraction: Vector2, capture_dir: String) -> bool:
	var thumb_size := Vector2i(152, 212)
	var gap := 9
	var group_gap := 17
	var sheet := Image.create_empty((thumb_size.x + gap) * 9 + 2 * group_gap + gap,
		(thumb_size.y + gap) * 6 + gap, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.14, 0.14, 0.14))
	var card_pixels := Rect2i(Vector2i(card_rect.position.ceil()), Vector2i(card_rect.size.floor()) - Vector2i.ONE)
	for group in range(POKE_HOLO_GROUPS):
		rarity.select(group)
		rarity.item_selected.emit(group)
		for index in range(samples.get_child_count()):
			var button := samples.get_child(index) as Button
			button.pressed.emit()
			var bounds: Vector4 = material.get_shader_parameter("artwork_bounds")
			var art := Rect2(Vector2(bounds.x, bounds.y), Vector2(bounds.z - bounds.x, bounds.w - bounds.y))
			var pointer := art.position + art.size * Vector2(0.73, 0.40)
			material.set_shader_parameter("hover_strength", 0.0)
			await RenderingServer.frame_post_draw
			var unlit := root.get_texture().get_image()
			material.set_shader_parameter("pointer_uv", Vector2(0.5, 0.5) + (pointer - Vector2(0.5, 0.5)) * card_fraction)
			material.set_shader_parameter("hover_strength", 1.0)
			await RenderingServer.frame_post_draw
			var lit := root.get_texture().get_image()
			var art_pixels := Rect2i(Vector2i(card_rect.position + art.position * card_rect.size),
				Vector2i(art.size * card_rect.size)).grow(2)
			if not _check(lit.get_region(art_pixels).get_data() != unlit.get_region(art_pixels).get_data(),
					"Hover must light the card artwork. Card: %s" % button.text):
				return false
			var viewport_pixels := Rect2i(Vector2i.ZERO, lit.get_size())
			if not _check(_outside_matches(lit, unlit, viewport_pixels, card_pixels.grow(3)),
					"Hover must leave pixels outside the card unchanged. Card: %s" % button.text):
				return false
			var thumb := lit.get_region(card_pixels)
			thumb.resize(thumb_size.x, thumb_size.y, Image.INTERPOLATE_LANCZOS)
			thumb.convert(Image.FORMAT_RGB8)
			var group_column := group % 3
			@warning_ignore("integer_division")
			var row := group / 3
			var column := group_column * 3 + index
			var offset := Vector2i(gap + (thumb_size.x + gap) * column + group_gap * group_column,
				gap + (thumb_size.y + gap) * row)
			sheet.blit_rect(thumb, Rect2i(Vector2i.ZERO, thumb_size), offset)
	print("GPU verified hover lighting and off-card pixels for all 54 cards")
	return _check(sheet.save_png(capture_dir.path_join("m0-poke-holo-showcase-54.png")) == OK,
		"The 54-card contact sheet should be saved")


func _outside_matches(lit: Image, unlit: Image, card: Rect2i, art: Rect2i) -> bool:
	var sides: Array[Rect2i] = [
		Rect2i(card.position.x, card.position.y, card.size.x, art.position.y - card.position.y),
		Rect2i(card.position.x, art.end.y, card.size.x, card.end.y - art.end.y),
		Rect2i(card.position.x, art.position.y, art.position.x - card.position.x, art.size.y),
		Rect2i(art.end.x, art.position.y, card.end.x - art.end.x, art.size.y),
	]
	for side in sides:
		if side.has_area() and lit.get_region(side).get_data() != unlit.get_region(side).get_data():
			return false
	return true


func _uses_texture(material: ShaderMaterial, slot: String, filename: String) -> bool:
	var texture := material.get_shader_parameter("reference_" + slot) as Texture2D
	var active = material.get_shader_parameter("has_reference_" + slot)
	if filename.is_empty():
		return texture == null and active == false
	return texture != null and active == true and texture.resource_path == FOIL_PATH.path_join(filename)


func _is_neutral(material: ShaderMaterial) -> bool:
	var tilt: Vector2 = material.get_shader_parameter("tilt")
	return tilt.length() < 0.001


func _brightness(frame: Image, rect: Rect2, uv: Vector2) -> float:
	return frame.get_pixelv(Vector2i(rect.position + rect.size * uv)).get_luminance()


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition
