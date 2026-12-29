extends SceneTree

const MAIN := preload("res://game/main.tscn")
const BOOSTER := preload("res://game/cards/openpack_booster.gd")
const CAROUSEL := preload("res://game/ui/components/openpack_carousel.gd")
const POUCH := preload("res://game/ui/components/openpack_pouch.gd")
const REVEAL := preload("res://game/ui/components/openpack_reveal.gd")
const REGISTRATION_PREVIEW := preload("res://game/ui/components/openpack_registration_preview.gd")
const STORE := preload("res://game/cards/openpack_collection_store.gd")
const OPENPACK_FONT_PATH := "res://assets/ui/fonts/noto_sans_sc_variable.ttf"
const CHINESE_RARITIES := [
	"普通", "少见", "稀有", "闪卡", "双重稀有", "超稀有", "插画稀有",
	"特别插画稀有", "隐藏稀有", "极稀有",
]
const DESIGN_SIZE := Vector2i(1125, 2436)
const ORIGINAL_SIZE := Vector2(733, 1024)
const THUMBNAIL_SIZE := Vector2(368, 514)
const PORTRAIT_CHECK_SIZES: Array[Vector2i] = [
	DESIGN_SIZE,
	Vector2i(1370, 2436),
	Vector2i(1125, 2500),
	Vector2i(3110, 2436),
]

var _viewport: SubViewport
var _pouch: POUCH


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_viewport = SubViewport.new()
	_viewport.size = DESIGN_SIZE
	root.add_child(_viewport)
	var main := MAIN.instantiate()
	_viewport.add_child(main)
	await process_frame
	var opening := main.find_child("PackOpeningScreen") as Control
	var directory := preload("res://tests/tmp_paths.gd").workspace().path_join("pack-smoke-" + STORE.new().new_receipt_id())
	var failure := FileAccess.open(directory, FileAccess.WRITE)
	if not _check(failure != null, "The test requires a writable scratch directory."):
		return
	failure.store_string("Blocked directory for the first commit.")
	failure.close()
	opening.set("collection_directory", directory)
	var store := STORE.new(directory)
	var pack_tab := main.find_child("Packs") as Button
	pack_tab.pressed.emit()
	await process_frame
	await process_frame
	var carousel := opening.find_child("OpenPackCarousel", true, false) as Control
	_pouch = opening.find_child("OpenPackPouch") as POUCH
	var reveal := opening.find_child("OpenPackReveal", true, false) as Control
	if not _check(carousel != null and _pouch != null and reveal != null,
			"The card pack entry should mount the native OpenPack carousel, pouch, and reveal."):
		return
	if not _check(carousel.visible and not _pouch.visible and not reveal.visible,
			"The picker should be the first stage."):
		return
	var back := opening.find_child("PackBack") as Button
	if not _check(back.text.is_empty() and back.icon != null and back.accessibility_name == "返回"
			and opening.find_child("PackMute") == null and opening.find_child("PackVolume") == null,
			"The picker should keep its accessible back button and leave audio controls to Settings."):
		return
	var music := opening.find_child("PackMusic") as AudioStreamPlayer
	if not _check(music.playing and music.bus == &"Music"
			and is_equal_approx(music.volume_db, linear_to_db(0.85) - 9.0),
			"Picker music should use the Music bus and keep its reference mix gain."):
		return
	if not await _check_portrait_layout(opening, carousel, reveal):
		return
	if not _check_picker_intro(opening, carousel):
		return
	if not _check_picker_presentation(opening, carousel) or not _check_picker_skip(opening, carousel, reveal, store):
		return
	_send_click(_focused_pack_rect(carousel).get_center(), MOUSE_BUTTON_LEFT)
	if not _check(carousel.get("_phase") == CAROUSEL.Phase.FLIGHT
			and (carousel.get("_viewport_box") as SubViewportContainer).material == null
			and not opening.find_child("PickerControls").visible,
			"Tapping the focus pack should start an unclipped handoff and hide the picker controls."):
		return
	await create_timer(1.22).timeout
	if not _check(not carousel.visible and _pouch.visible and _pouch.mouse_filter == Control.MOUSE_FILTER_STOP,
			"Choosing a pack should hand off from the carousel to a tearable pack."):
		return
	if not _check(not back.is_visible_in_tree(),
			"The tear close-up should be free of the back button."):
		return
	var rip := opening.find_child("PackRip") as AudioStreamPlayer
	_pouch.rip_progress.emit(0.5)
	if not _check(rip.playing and rip.bus == &"SFX" and (rip.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED
			and rip.stream.resource_path.ends_with("/reference_tear_drag.wav") and is_equal_approx(rip.pitch_scale, 1.0),
			"The reference drag sound should play once at its original pitch on the SFX bus."):
		return
	_pouch.rip_progress.emit(0.0)

	var hint := _pouch.get_node("PackTearHint") as Label
	if not _check(hint.is_visible_in_tree() and hint.text == "沿亮线划开封边"
			and hint.mouse_filter == Control.MOUSE_FILTER_IGNORE and _uses_openpack_font(hint, hint.text, 400.0),
			"A tearable first pack should show the localized gesture hint without blocking input."):
		return
	var sweep := _pouch.get_node("PackSeamGuide") as ColorRect
	if not _check_waiting_tear_guide(hint, sweep):
		return
	var backdrop := _pouch.tear_backdrop
	if not _check(backdrop != null and not backdrop.visible and backdrop.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and backdrop.get_global_rect().is_equal_approx(opening.get_global_rect()),
			"The tear shadow should cover the stage and margins without intercepting the swipe."):
		return
	_touch(0, _along_diagonal(0.02), true)
	_drag(0, _along_diagonal(0.52))
	_drag(0, _along_diagonal(0.532))
	_drag(1, _along_diagonal(0.99))
	var slit := _pouch._crack_path
	if not _check(not _pouch._opened and not hint.visible and not sweep.visible and slit.size() >= 2
			and slit[-1].y < slit[0].y - 5.0 and is_equal_approx(slit[-1].x, POUCH.PACK_WIDTH * 0.532),
			"A partial swipe should follow the rising path and stop at the held finger."):
		return
	_pouch._process(0.25)
	if not _check(backdrop.visible and backdrop.color.a > 0.1 and backdrop.color.a < POUCH.DRAG_BACKGROUND_DIM,
			"The background should progressively dim while the cut is held."):
		return
	_touch(0, _along_diagonal(0.99), false, true)
	await create_timer(0.46).timeout
	if not _check(not _pouch._opened and hint.visible and sweep.visible and absf(_pouch._gap) <= 0.25
			and not backdrop.visible and is_zero_approx(backdrop.color.a) and store.resume_receipt().is_empty(),
			"A canceled touch should reseal the wrapper and restore the light without writing a receipt."):
		return

	var selected_ids := _card_ids(reveal)
	_touch(0, Vector2(0.98, POUCH.GUIDE_LINE_Y), true)
	_drag(0, Vector2(0.62, POUCH.GUIDE_LINE_Y))
	var remaining := _pouch._remaining_guide()
	if not _check(remaining.size() == 2 and remaining[0].x < POUCH.PACK_WIDTH * 0.62
			and is_zero_approx(remaining[1].x) and _pouch._rip_step == 1,
			"Swiping from the right should guide toward the left and cross the first detent."):
		return
	_drag(0, Vector2(0.27, POUCH.GUIDE_LINE_Y))
	if not _check(_pouch._rip_step == 2, "Only advancing the cut progresses the tactile feedback."):
		return
	_touch(0, Vector2(0.27, POUCH.GUIDE_LINE_Y), false, true)
	if not _check(_pouch._remaining_guide().is_empty() and store.owned_counts().is_empty(),
			"Canceling a right-to-left cut clears the guide without granting any cards."):
		return
	_touch(0, Vector2(0.02, POUCH.GUIDE_LINE_Y), true)
	_drag(0, Vector2(0.51, POUCH.GUIDE_LINE_Y))
	remaining = _pouch._remaining_guide()
	if not _check(remaining.size() == 2 and remaining[0].x > POUCH.PACK_WIDTH * 0.51
			and is_equal_approx(remaining[1].x, POUCH.PACK_WIDTH) and _pouch._rip_step == 1,
			"A new cut from the left resets the detents and guides toward the right."):
		return
	_drag(0, Vector2(1.18, POUCH.GUIDE_LINE_Y))
	_touch(0, Vector2(1.18, POUCH.GUIDE_LINE_Y), false)
	var save_error := opening.find_child("PackSaveError") as Label
	if not _check(save_error.visible and not bool(_pouch.get("_opened"))
			and _card_ids(reveal) == selected_ids and store.owned_counts().is_empty(),
			"A horizontal swipe along the guide should reach the save step and stay retryable after a failed write."):
		return
	if not _check(DirAccess.remove_absolute(directory) == OK, "The scratch path can be restored for the retry."):
		return
	_complete_tear()
	var receipt := store.resume_receipt()
	var seam := _pouch._tear.seam
	if not _check(_pouch._opened and reveal.visible and receipt.get("card_ids") == selected_ids
			and seam.size() >= 2 and seam[-1].y < seam[0].y - 8.0 and not hint.visible,
			"A drag outside the stage should cut along the tracked diagonal and save before lift."):
		return
	if not _check_pack_art(reveal, true) or not _check_tear_handoff(opening, reveal, rip):
		return
	_touch(0, _along_diagonal(1.18), false)
	await create_timer(REVEAL.FIRST_CARD_SECONDS + 0.08).timeout
	if not _check(reveal.visible and not _pouch.visible and back.is_visible_in_tree()
			and reveal.get("_state") == REVEAL.State.REVEALING,
			"The back button should return after the pouch has left and the first card has settled."):
		return
	back.pressed.emit()
	pack_tab.pressed.emit()
	await create_timer(0.40).timeout
	if not _check(reveal.visible and not carousel.visible and reveal.get("_index") == 0
			and _card_ids(reveal) == selected_ids and store.resume_receipt() == receipt,
			"Re-entry should resume the saved cards in their original order."):
		return
	if not _check_pack_art(reveal, true):
		return
	var stamp := reveal.get("_stamp") as Label
	for tier in range(4, CHINESE_RARITIES.size()):
		reveal.call("_show_hit", tier)
		if not _check(stamp.text == CHINESE_RARITIES[tier] and _uses_openpack_font(stamp, stamp.text, 650.0),
				"The reveal stamp should render the Chinese title for tier %d in the opening typeface." % tier):
			return
		reveal.call("_clear_hit")
	if not await _swipe_through_pack(reveal):
		return
	if not await _check_portrait_haul(reveal):
		return
	var album := opening.find_child("OpenPackCollectionView") as Control
	if not await _check_album_registration(album, reveal, store, receipt):
		return
	var done := album.find_child("Done") as Button
	done.pressed.emit()
	var rewards := album.find_child("RegistrationRewards") as Control
	if not store.receipt_awards(str(receipt["id"])).is_empty():
		if not _check(rewards.is_visible_in_tree() and not done.visible and store.resume_receipt() == receipt,
				"The themed collection plays after Continue and holds the receipt."):
			return
		(rewards.find_child("MissionSkip", true, false) as Button).pressed.emit()
		(rewards.get_node("%ProgressDone") as Button).pressed.emit()
	if not _check(store.resume_receipt().is_empty(), "All items are acknowledged once."):
		return
	var registration_background := (opening.find_child("OpenPackBackground") as ColorRect).material as ShaderMaterial
	if not _check(carousel.visible and not reveal.visible and not _pouch.visible
			and registration_background.get_shader_parameter(&"registration_header") == false,
			"Continuing should restore the picker and clear the registration background."):
		return
	back.pressed.emit()
	if not _check(not opening.visible and pack_tab.is_visible_in_tree(),
			"Back should restore the Home pack entry."):
		return
	(main.find_child("GalleryTab") as Button).pressed.emit()
	await process_frame
	var backpack := main.find_child("CollectionBackpack") as Control
	if not _check(backpack.visible and backpack.get("_owned") == store.owned_counts() and not album.visible,
			"The backpack should read the same saved inventory as registration."):
		return
	(main.find_child("HomeTab") as Button).pressed.emit()
	opening.open_collection()
	await process_frame
	if not await _check_card_zoom(opening, album, back, receipt["card_ids"][0]):
		return
	if not await _check_all_duplicate_registration(album, receipt):
		return
	back.pressed.emit()
	await create_timer(0.10).timeout
	_viewport.free()
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	print("OpenPack tear, swipe, NEW, five-card reveal, card-back flight, lifetime count, registration and HD zoom verified.")
	quit()


func _check_picker_intro(opening: Control, carousel: Control) -> bool:
	var saved_enabled: Variant = opening.get("picker_intro_enabled")
	var saved_interval: Variant = opening.get("picker_intro_pack_interval")
	var saved_flight: Variant = opening.get("picker_intro_flight_duration")
	var saved_settle: Variant = opening.get("picker_intro_settle_duration")
	if not _check(saved_enabled is bool and saved_interval is float and saved_flight is float and saved_settle is float,
			"The opening scene should expose editable intro timings and a skip switch."):
		return false
	var completed: Array[int] = [0]
	var on_finished := func() -> void: completed[0] += 1
	carousel.connect("intro_finished", on_finished)
	opening.set("picker_intro_enabled", true)
	var timings: Array[Vector3] = [Vector3(0.06, 0.28, 0.16), Vector3(0.18, 0.80, 0.65), Vector3(0.04, 0.26, 0.0)]
	for timing in timings:
		opening.set("picker_intro_pack_interval", timing.x)
		opening.set("picker_intro_flight_duration", timing.y)
		opening.set("picker_intro_settle_duration", timing.z)
		opening.set("_first_picker", true)
		opening.call("_show_picker")
		var total := (CAROUSEL.PACK_COUNT - 1) * timing.x + timing.y + timing.z
		var finished_before := completed[0]
		carousel.call("_step_intro", total - 0.01)
		if not _check(not carousel.call("select_focused") and completed[0] == finished_before,
				"The carousel should keep playing until its configured duration elapses."):
			return false
		carousel.call("_step_intro", 0.02)
		if not _check(completed[0] == finished_before + 1 and carousel.get("_phase") == CAROUSEL.Phase.SPIN,
				"The intro must finish on time and enable pack selection for every timing preset."):
			return false
	carousel.disconnect("intro_finished", on_finished)
	opening.set("picker_intro_enabled", false)
	opening.set("_first_picker", true)
	opening.call("_show_picker")
	var skipped: bool = carousel.get("_phase") == CAROUSEL.Phase.SPIN
	opening.set("picker_intro_enabled", saved_enabled)
	opening.set("picker_intro_pack_interval", saved_interval)
	opening.set("picker_intro_flight_duration", saved_flight)
	opening.set("picker_intro_settle_duration", saved_settle)
	return _check(skipped, "Disabling the intro should make the picker available immediately.")


func _check_portrait_layout(opening: Control, carousel: Control, reveal: Control) -> bool:
	var stage := opening.find_child("PackStage") as Control
	var header := opening.find_child("PackHeader") as Control
	var skip := opening.find_child("PickerSkip") as Button
	var camera_viewport := carousel.get("_world") as SubViewport
	for viewport_size in PORTRAIT_CHECK_SIZES:
		_viewport.size = viewport_size
		await process_frame
		await process_frame
		var frame := stage.get_global_rect()
		var header_rect := header.get_global_rect()
		var visible_area := Rect2(Vector2.ZERO, Vector2(viewport_size))
		if not _check(frame.size.x <= 1000.01 and frame.size.x <= frame.size.y * 9.0 / 16.0
				and is_equal_approx(frame.get_center().x, visible_area.get_center().x)
				and visible_area.encloses(frame) and stage.clip_contents,
				"The opening must use a centered, clipped portrait column at %s." % viewport_size):
			return false
		if not _check(is_equal_approx(header_rect.position.x, frame.position.x)
				and is_equal_approx(header_rect.end.x, frame.end.x)
				and header_rect.end.y <= frame.position.y and visible_area.encloses(header_rect),
				"The header must align with the portrait column above its usable stage."):
			return false
		var surface := (carousel.get("_viewport_box") as Control).get_global_rect()
		if not _check(surface.encloses(frame) and surface.size.x > frame.size.x
				and is_equal_approx(surface.get_center().x, frame.get_center().x)
				and (viewport_size != DESIGN_SIZE or is_equal_approx(surface.size.x, visible_area.size.x)),
				"Side wrappers should bleed beyond the column without shifting the center pack."):
			return false
		var skip_rect := skip.get_global_rect()
		if not _check(visible_area.encloses(skip_rect) and skip_rect.end.is_equal_approx(frame.end),
				"The picker skip must stay in the bottom-right of its portrait frame."):
			return false
		var pack_rect: Rect2 = _pouch.get("pack_rect")
		var seam := Rect2(pack_rect.position, Vector2(pack_rect.size.x, pack_rect.size.y * 0.20))
		var hidden_bottom := pack_rect.end.y - stage.size.y
		if not _check(camera_viewport.size.x < camera_viewport.size.y and carousel.size.is_equal_approx(stage.size)
				and reveal.size.is_equal_approx(stage.size) and _pouch.size.is_equal_approx(stage.size)
				and pack_rect.size.x >= stage.size.x * 0.90 and hidden_bottom > pack_rect.size.y * 0.05
				and Rect2(Vector2.ZERO, stage.size).encloses(seam) and carousel.get("handoff_rect") == pack_rect,
				"The picker must hand off to a cropped close-up with its full tear band inside the portrait stage."):
			return false
	_viewport.size = DESIGN_SIZE
	await process_frame
	await process_frame
	return true


func _check_tear_handoff(opening: Control, reveal: Control, rip: AudioStreamPlayer) -> bool:
	var finish_playing := false
	for player: AudioStreamPlayer in opening.get("_foley"):
		if player.playing and player.stream.resource_path.ends_with("/reference_tear_release.wav"):
			finish_playing = player.bus == &"SFX"
	if not _check(finish_playing and not rip.playing,
			"Cutting the last edge should stop the drag sound and play the reference release once on the effects bus."):
		return false
	var tear := _pouch._tear
	var left := tear.seam[0]
	var right := tear.seam[-1]
	var peel := _pouch._strip_transform(0.135)
	var side := _pouch._strip_transform(0.25)
	var rear := _pouch._strip_transform(0.40)
	var canvas := _pouch._flight_canvas_transform()
	var last_strip := canvas * (_pouch._strip_transform(0.85) * _pouch._strip_center)
	if not _check(_pouch._strip_transform(0.08).is_equal_approx(Transform2D.IDENTITY)
			and (peel * left).y - left.y < (peel * right).y - right.y - 12.0
			and absf(side.determinant()) < 0.1 and rear.determinant() < -0.25
			and last_strip.x >= _pouch.flying_strip.size.x * 0.97
			and _pouch.flying_strip.get_global_rect().is_equal_approx(opening.get_global_rect()),
			"The strip should peel, turn edge-on, show its back, and leave from the full-screen edge."):
		return false
	if not _check(_pouch.inner_foil.get_index() < reveal.get_index() and reveal.get_index() < _pouch.get_index(),
			"The card should emerge in front of the inner foil and behind the pouch face."):
		return false
	var first := reveal.find_child("PulledCard1", true, false) as Control
	_pouch.set_process(false)
	_pouch._process(POUCH.CARD_SLIDE_START - 0.015)
	if not _check(not first.visible and _pouch.visible and not _pouch.flying_strip.visible,
			"The opened pouch should hide the card until the foil clears."):
		return false
	_pouch._process(0.02)
	var first_top := first.position + first.pivot_offset
	first_top.y -= first.size.y * REVEAL.CARD_FILL * first.scale.y * 0.5
	var mouth := _pouch.open_mouth_position()
	var back := opening.find_child("PackBack") as Button
	if not _check(first.visible and not back.is_visible_in_tree() and reveal.get("_state") == REVEAL.State.ANTICIPATING
			and is_equal_approx(first_top.x, mouth.x) and first_top.y >= mouth.y
			and first_top.y < mouth.y + 15.0,
			"The first card should start its slide just behind the moving mouth."):
		return false
	_pouch._process(POUCH.DROP_END - _pouch._after_tear + 0.01)
	return _check(not _pouch.visible and not _pouch.inner_foil.visible,
			"The pouch and inner foil should be gone before the card settles.")


func _check_waiting_tear_guide(hint: Label, sweep: ColorRect) -> bool:
	var glow := sweep.material as ShaderMaterial
	var guide_start: Vector2 = glow.get_shader_parameter(&"line_start")
	var guide_end: Vector2 = glow.get_shader_parameter(&"line_end")
	if not _check(is_equal_approx(guide_start.y, guide_end.y) and guide_end.x > guide_start.x,
			"The waiting light must follow the same height across the entire wrapper."):
		return false
	_pouch._guide_elapsed = 0.0
	_pouch._update_guide(0.0)
	var left := float(glow.get_shader_parameter(&"head_progress"))
	var idle_strength := float(glow.get_shader_parameter(&"head_strength"))
	_pouch._update_guide(POUCH.GUIDE_PRECHARGE_TIME + 0.12)
	var charge := float(glow.get_shader_parameter(&"head_progress"))
	var charged_strength := float(glow.get_shader_parameter(&"head_strength"))
	_pouch._update_guide(POUCH.GUIDE_SWEEP_TIME * 0.84 - 0.12)
	var right := float(glow.get_shader_parameter(&"head_progress"))
	_pouch._update_guide(POUCH.GUIDE_SWEEP_TIME * 0.16)
	var end_strength := float(glow.get_shader_parameter(&"head_strength"))
	_pouch._update_guide(POUCH.GUIDE_CYCLE_TIME - _pouch._guide_elapsed + 0.01)
	var repeated := float(glow.get_shader_parameter(&"head_progress"))
	var repeat_strength := float(glow.get_shader_parameter(&"head_strength"))
	var line_charge := float(glow.get_shader_parameter(&"line_charge"))
	_pouch._guide_enabled = false
	_pouch._update_guide(0.0)
	var works_without_hint := sweep.is_visible_in_tree() and not hint.visible
	_pouch._guide_enabled = true
	_pouch._update_guide(0.0)
	if not _check(left < 0.0 and is_zero_approx(idle_strength) and charge < 0.10 and charged_strength > 0.8
			and right > 0.65 and is_zero_approx(end_strength) and repeated < 0.0 and is_zero_approx(repeat_strength)
			and is_equal_approx(line_charge, 1.0) and works_without_hint,
			"The horizontal sweep should gather on the left, cross to the right, and restart after fading."):
		return false
	var ink := hint.material as ShaderMaterial
	var original_left: Color = ink.get_shader_parameter(&"ink_left")
	var original_right: Color = ink.get_shader_parameter(&"ink_right")
	_pouch.set_guide_light_theme(true)
	var first_ink: Color = ink.get_shader_parameter(&"ink_left")
	var last_ink: Color = ink.get_shader_parameter(&"ink_right")
	ink.set_shader_parameter(&"ink_left", original_left)
	ink.set_shader_parameter(&"ink_right", original_right)
	var text_luma := maxf(first_ink.srgb_to_linear().get_luminance(), last_ink.srgb_to_linear().get_luminance())
	var background_luma := Color("#eaf0f2").srgb_to_linear().get_luminance()
	return _check(first_ink != last_ink and (background_luma + 0.05) / (text_luma + 0.05) >= 4.5,
			"Both ends of the gradient hint should stay legible against the light opening background.")


func _check_picker_presentation(opening: Control, carousel: Control) -> bool:
	var hint := opening.find_child("PickerHint") as Label
	var skip := opening.find_child("PickerSkip") as Button
	var pack := _focused_pack_rect(carousel)
	var hint_rect := hint.get_global_rect()
	var width_ratio := pack.size.x / opening.size.x
	return _check(hint.is_visible_in_tree() and hint.text == "\u3000点击想开封的卡包！"
			and hint.mouse_filter == Control.MOUSE_FILTER_IGNORE and _uses_openpack_font(hint, hint.text, 400.0)
			and skip.is_visible_in_tree() and skip.text.is_empty() and skip.icon != null
			and skip.accessibility_name == "跳过" and skip.tooltip_text == "跳过"
			and absf(hint_rect.get_center().y / opening.size.y - 0.235) < 0.015
			and hint_rect.end.y < pack.position.y and width_ratio > 0.44 and width_ratio < 0.47
			and absf(pack.get_center().x / opening.size.x - 0.5) < 0.015
			and absf(pack.get_center().y / opening.size.y - 0.495) < 0.025,
			"The localized picker hint should sit above a centered, reference-sized focus pack.")


func _focused_pack_rect(carousel: Control) -> Rect2:
	var camera := carousel.get("_camera") as Camera3D
	var wrappers: Array[MeshInstance3D] = carousel.get("_wrappers")
	var wrapper := wrappers[carousel.call("_focus_index")]
	var half_height := float(carousel.get("_aspect")) * 0.5
	# The camera now renders the side wrappers past the safe touch column.
	var surface := carousel.get("_viewport_box") as SubViewportContainer
	var stage_scale := surface.size / Vector2(camera.get_viewport().size)
	var to_viewport := surface.get_global_transform_with_canvas()
	var top_left := camera.unproject_position(wrapper.to_global(Vector3(-0.5, half_height, 0.0)))
	var bottom_right := camera.unproject_position(wrapper.to_global(Vector3(0.5, -half_height, 0.0)))
	return Rect2(to_viewport * (top_left * stage_scale), (bottom_right - top_left) * stage_scale)


func _check_picker_skip(opening: Control, carousel: Control, reveal: Control, store: STORE) -> bool:
	var saved_intro: Variant = opening.get("picker_intro_enabled")
	opening.set("picker_intro_enabled", true)
	opening.set("_first_picker", true)
	opening.call("_show_picker")
	opening.set("picker_intro_enabled", saved_intro)
	var skip := opening.find_child("PickerSkip") as Button
	var hint := opening.find_child("PickerHint") as Label
	if not _check(skip.is_visible_in_tree() and not hint.is_visible_in_tree()
			and carousel.get("_phase") == CAROUSEL.Phase.INTRO,
			"Skip should be usable while the carousel intro is still playing."):
		return false
	var prepared := _card_ids(reveal)
	_send_click(skip.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	var receipt := str(opening.get("_receipt_id"))
	skip.pressed.emit()
	if not _check(not carousel.visible and _pouch.visible and not reveal.visible
			and _pouch.mouse_filter == Control.MOUSE_FILTER_STOP and not skip.is_visible_in_tree()
			and not receipt.is_empty() and str(opening.get("_receipt_id")) == receipt
			and _card_ids(reveal) == prepared and store.resume_receipt().is_empty(),
			"Skip must open the same prepared pack for tearing without committing or processing a second click."):
		return false
	opening.call("_show_picker")
	return true


func _card_ids(reveal: Control) -> Array[String]:
	var ids: Array[String] = []
	for card: Dictionary in reveal.call("get_cards"):
		ids.append(str(card.get("id", "")))
	return ids


func _check_pack_art(reveal: Control, full_size: bool) -> bool:
	var previews: Array = reveal.get("_previews")
	var ids := _card_ids(reveal)
	var expected_size := ORIGINAL_SIZE if full_size else THUMBNAIL_SIZE
	var directory := "/openpack/hires/" if full_size else "/openpack/"
	for index in previews.size():
		var face := previews[index].get("card_face") as Texture2D
		if not _check(face != null and face.get_size() == expected_size
				and face.resource_path.ends_with(directory + ids[index] + ".png"),
				"The initial pack texture for %s should have size %s" % [ids[index], expected_size]):
			return false
	return true


func _swipe_through_pack(reveal: Control) -> bool:
	var cards: Array = reveal.get("_previews")
	var first := cards[0] as Control
	var second := cards[1] as Control
	var badge := first.get_node_or_null("NewCardBadge") as Label
	if not _check(badge != null and badge.is_visible_in_tree() and badge.text == "NEW",
			"The first new card should regain its badge when the receipt resumes."):
		return false
	var point := first.get_global_transform_with_canvas() * (first.size * 0.5)
	var swipe := Vector2(reveal.size.x * 0.30, 0.0)
	var origin := first.position
	var badge_origin := badge.global_position
	_send_touch(0, point, true)
	_send_drag(0, point + swipe)
	_send_drag(1, point + swipe * 2.0)
	var remaining := reveal.get("_remaining_stack") as Control
	if not _check(first.position.x > origin.x and is_equal_approx(first.position.y, origin.y)
			and first.position.x - origin.x <= reveal.size.x * 0.026
			and remaining != null and remaining.visible and not second.visible
			and reveal.get("_index") == 0 and (badge.global_position - badge_origin).is_equal_approx(first.position - origin),
			"A held right swipe should expose the remaining layers while keeping their center nearly fixed."):
		return false
	_send_touch(0, point + swipe, false, true)
	await create_timer(0.22).timeout
	if not _check(first.position.is_equal_approx(origin) and not remaining.visible and not second.visible
			and reveal.get("_index") == 0, "Canceling a right swipe should close the stack again."):
		return false
	var right_edge_side := float(reveal.get("_stack_side"))
	_send_touch(0, point, true)
	var left_point := point - swipe * 1.43
	_send_drag(0, left_point)
	await create_timer(0.23).timeout
	var guide := reveal.get("_pointer_guide") as Control
	var stage_point := reveal.get_global_transform_with_canvas().affine_inverse() * left_point
	var reticle: Vector2 = reveal.get("_pointer_on_stage")
	if not _check(remaining.visible and guide.visible and reveal.find_child("RemainingRarities", true, false) == null
			and float(reveal.get("_stack_side")) == -right_edge_side and not second.visible
			and first.position.x < origin.x and origin.x - first.position.x <= reveal.size.x * 0.026
			and reticle.is_equal_approx(stage_point),
			"A left drag should expose the opposite edges and keep the reticle at the actual touch point."):
		return false
	_send_drag(0, point)
	await create_timer(0.22).timeout
	if not _check(not remaining.visible and guide.visible and badge.modulate.a < 0.04,
			"The layers should close at center during the same held gesture, with the badge still out of the way."):
		return false
	_send_drag(0, point + swipe)
	await create_timer(0.15).timeout
	if not _check(remaining.visible and float(reveal.get("_stack_side")) == right_edge_side and reveal.get("_index") == 0,
			"Reversing the same gesture should open the other side without replacing the current card."):
		return false
	_send_touch(0, point + swipe, false)
	await create_timer(0.24).timeout
	if not _check(not guide.visible and not remaining.visible and reveal.get("_index") == 0,
			"Releasing a left inspection should restore the face without advancing it."):
		return false
	for index in cards.size():
		var card := cards[index] as Control
		point = card.get_global_transform_with_canvas() * (card.size * 0.5)
		_send_touch(0, point, true)
		_send_drag(0, point + swipe)
		var outgoing_surface := (card.get_node("Surface") as ColorRect).material as ShaderMaterial
		if index == 0:
			await create_timer(0.09).timeout
		var previous_tilt: Vector2 = outgoing_surface.get_shader_parameter(&"tilt")
		_send_touch(0, point + swipe, false)
		if index == 0:
			var tilt: Vector2 = outgoing_surface.get_shader_parameter(&"tilt")
			var incoming_surface := (second.get_node("Surface") as ColorRect).material as ShaderMaterial
			var incoming_tilt: Vector2 = incoming_surface.get_shader_parameter(&"tilt")
			if not _check(second.visible and is_equal_approx(second.modulate.a, 1.0)
					and second.position.is_equal_approx(origin) and second.get_index() < first.get_index()
					and absf(previous_tilt.x) > 0.30 and tilt.is_equal_approx(previous_tilt)
					and incoming_tilt.is_equal_approx(previous_tilt) and int(reveal.get("_index")) == 0,
					"A committed turn should immediately expose the next card at its place in the stack and preserve both tilts."):
				return false
		await create_timer(0.39).timeout
		if index + 1 < cards.size():
			if not _check(reveal.get("_index") == index + 1, "Each completed right swipe should advance exactly one card."):
				return false
			if not _check_pack_art(reveal, true):
				return false
	await create_timer(0.30).timeout
	if not _check(reveal.get("_state") == REVEAL.State.HAUL,
			"The fifth card should hand off to the pack overview."):
		return false
	var shown_ids := {}
	var ids := _card_ids(reveal)
	for index in cards.size():
		badge = cards[index].get_node_or_null("NewCardBadge") as Label
		var visible_badge := badge != null and badge.is_visible_in_tree()
		if not _check(visible_badge == (not shown_ids.has(ids[index])),
				"The overview for an empty collection should mark the first card of each ID."):
			return false
		shown_ids[ids[index]] = true
	return true


func _check_portrait_haul(reveal: Control) -> bool:
	if not _check_pack_art(reveal, false):
		return false
	var caption := reveal.get("_caption") as Label
	var rarity := reveal.get("_rarity_label") as Label
	var collect := reveal.get("_collect") as Button
	if not _check(caption.text == "开包结果" and collect.text == "收下卡牌"
			and _uses_openpack_font(caption, caption.text, 400.0) and _uses_openpack_font(collect, collect.text, 500.0)
			and rarity.text == CHINESE_RARITIES[reveal.get("_cue_tier")]
			and _uses_openpack_font(rarity, rarity.text, 650.0),
			"The result heading and collect action should use Chinese text and the opening typeface."):
		return false
	var cards: Array = reveal.get("_previews")
	for viewport_size in PORTRAIT_CHECK_SIZES:
		_viewport.size = viewport_size
		await process_frame
		await process_frame
		var frame := reveal.get_global_rect().grow(0.5)
		var slots: Array[Rect2] = []
		for card: Control in cards:
			var face_size := card.size * REVEAL.CARD_FILL
			var face := card.get_global_transform() * Rect2((card.size - face_size) * 0.5, face_size)
			if not _check(card.visible and frame.encloses(face), "Every card must fit at %s." % viewport_size):
				return false
			slots.append(face)
		if not _check(slots[0].end.x < slots[1].position.x and slots[1].end.x < slots[2].position.x
				and slots[3].end.x < slots[4].position.x and slots[2].end.y < slots[3].position.y
				and is_equal_approx(slots[0].position.y, slots[2].position.y)
				and is_equal_approx(slots[3].position.y, slots[4].position.y),
				"The five-card overview should retain its 3+2 order in portrait."):
			return false
	_viewport.size = DESIGN_SIZE
	await process_frame
	await process_frame
	return true


func _check_album_registration(album: Control, reveal: Control, store: STORE, receipt: Dictionary) -> bool:
	var artwork := reveal.get("card_artwork") as Node
	var late_face := _hd_test_face(Color.CORNFLOWER_BLUE)
	(artwork.get("_faces") as Dictionary).clear()
	artwork.call("_cache_face", _card_ids(reveal)[0], late_face)
	if not _check_pack_art(reveal, false):
		return false
	(artwork.get("_faces") as Dictionary).clear()
	var collect := reveal.get("_collect") as Button
	collect.pressed.emit()
	collect.pressed.emit()
	var transfer := album.find_child("Transfer") as Control
	var backs := album.find_child("TransferCards") as Control
	var featured := album.find_child("RegistrationCard") as REGISTRATION_PREVIEW
	if not _check(transfer.is_visible_in_tree() and backs.get_child_count() == receipt["card_ids"].size()
			and not featured.is_visible_in_tree()
			and store.resume_receipt() == receipt,
			"Collect should start one flight of all saved cards before showing the registration prompt."):
		return false
	await create_timer(0.46).timeout
	var first_back := backs.get_child(0) as TextureRect
	if not _check(not reveal.visible and first_back.is_visible_in_tree()
			and first_back.texture.resource_path == "res://assets/cards/backs/openpack.jpg",
			"The result should dissolve into the native card-back flight."):
		return false
	var lifetime := album.find_child("LifetimeReadout") as Control
	var deadline := Time.get_ticks_msec() + 1700
	while not lifetime.is_visible_in_tree() and Time.get_ticks_msec() < deadline:
		await process_frame
	var count := album.find_child("LifetimeCount") as Label
	var total := 0
	for copies in store.owned_counts().values():
		total += int(copies)
	if not _check(lifetime.is_visible_in_tree() and count.text == "%d 张" % total
			and not first_back.visible and not featured.is_visible_in_tree(),
			"The final lifetime total should appear after the card backs land and include every saved copy."):
		return false
	deadline = Time.get_ticks_msec() + 1700
	while not featured.is_visible_in_tree() and Time.get_ticks_msec() < deadline:
		await process_frame
	var instruction := album.find_child("Instruction") as Label
	var skip := album.find_child("RegistrationSkip") as Button
	if not _check(featured.is_visible_in_tree() and not transfer.is_visible_in_tree()
			and instruction.text == "向上轻滑卡牌，\n即可将卡牌登记至图鉴中。"
			and skip.icon != null and skip.accessibility_name == "跳过",
			"The illustrated Simplified Chinese swipe prompt should follow the lifetime total."):
		return false
	var pending: Array[String] = album.get("_pending")
	var first_id := pending[0]
	var other_id := pending[1]
	var bundled_face := BOOSTER.load_high_resolution_face(first_id)
	if not _check(bundled_face != null and featured.get_front_texture() == bundled_face
			and bundled_face.get_size() == ORIGINAL_SIZE,
			"The first registration frame should bind the bundled HD face with a cold cache."):
		return false
	if not await _check_registration_rub(featured, pending):
		return false
	var face_rect := featured.get_face_rect()
	var canvas := (featured.get_parent() as Control).get_global_transform_with_canvas()
	var center := canvas * face_rect.get_center()
	var swipe := canvas.basis_xform(Vector2(0.0, -face_rect.size.y * 0.30))
	_send_touch(0, center, true)
	_send_drag(0, center + swipe)
	var held_position := featured.position
	artwork.call("_cache_face", other_id, late_face)
	if not _check(featured.get_front_texture() == bundled_face, "Another card's response should leave the held card alone."):
		return false
	artwork.call("_cache_face", first_id, late_face)
	if not _check(featured.get_front_texture() == late_face and featured.position == held_position,
			"An HD response should sharpen the held card without interrupting the swipe."):
		return false
	_send_touch(0, center + swipe, false, true)
	await create_timer(0.22).timeout
	if not _check(featured.is_visible_in_tree(), "A canceled upward swipe should leave the card ready to register."):
		return false
	artwork.call("_cache_face", first_id, bundled_face)
	var progress_label := album.find_child("Progress") as Label
	var previous_progress := progress_label.text
	_send_touch(0, center, true)
	_send_drag(0, center + swipe)
	_send_touch(0, center + swipe, false)
	var incoming := album.find_child("IncomingCard") as TextureRect
	deadline = Time.get_ticks_msec() + 1000
	while not incoming.is_visible_in_tree() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(incoming.is_visible_in_tree() and incoming.texture == bundled_face,
			"The card flying into the album should start with its bundled HD face."):
		return false
	var flight_position := incoming.position
	var flight_size := incoming.size
	var slots: Dictionary = album.get("_slots")
	var slot_face := (slots[first_id] as Control).get_node("Face") as TextureRect
	var slot_frame := slot_face.get_global_rect()
	var incoming_frame := incoming.get_global_rect()
	if not _check(incoming_frame.size.is_equal_approx(slot_frame.size)
			and is_equal_approx(incoming_frame.position.x, slot_frame.position.x)
			and incoming_frame.position.y >= slot_frame.position.y
			and incoming_frame.position.y <= slot_frame.position.y + slot_frame.size.y * 0.79,
			"The card should enter at slot size, from just below its own position."):
		return false
	artwork.call("_cache_face", other_id, late_face)
	if not _check(incoming.texture == bundled_face, "Another card's response should leave the flying card alone."):
		return false
	artwork.call("_cache_face", first_id, late_face)
	if not _check(incoming.texture == late_face and incoming.position == flight_position and incoming.size == flight_size,
			"An HD response should sharpen the flying card without changing its animation."):
		return false
	var glint := album.find_child("SlotGlint") as ColorRect
	deadline = Time.get_ticks_msec() + 1000
	while not glint.is_visible_in_tree() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(not featured.is_visible_in_tree() and glint.is_visible_in_tree()
			and not incoming.is_visible_in_tree() and not (album.get("_counts") as Dictionary).is_empty()
			and slot_face.texture != null and slot_face.texture.get_size() == THUMBNAIL_SIZE
			and glint.get_global_rect().get_center().is_equal_approx(slot_face.get_global_rect().get_center())
			and progress_label.text == previous_progress,
			"The first card should land and start the flash before the displayed collection count advances."):
		return false
	var material := glint.material as ShaderMaterial
	var half_face: Vector2 = material.get_shader_parameter(&"card_half_size")
	var quad: Vector2 = material.get_shader_parameter(&"quad_size")
	var texture_size := slot_face.texture.get_size()
	var fitted := texture_size * minf(slot_face.size.x / texture_size.x, slot_face.size.y / texture_size.y)
	if not _check((glint.size * half_face * 2.0 / quad).is_equal_approx(fitted),
			"The flash should start at the fitted card image within its slot."):
		return false
	deadline = Time.get_ticks_msec() + 1000
	while progress_label.text == previous_progress and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(not glint.is_visible_in_tree() and progress_label.text != previous_progress,
			"The count should update after the expanding frame has faded."):
		return false
	var registered_before := store.owned_counts(str(receipt["id"])).size()
	var registered_after := store.owned_counts().size()
	if not await _check_registration_total(album, glint, registered_before, registered_after):
		return false
	var done := album.find_child("Done") as Button
	var awards := store.receipt_awards(str(receipt["id"]))
	var rewards := album.find_child("RegistrationRewards") as Control
	if not _check(not rewards.is_visible_in_tree(), "Awards must wait until Continue leaves the catalog."):
		return false
	deadline = Time.get_ticks_msec() + 1000
	while not done.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	var opening := album.get_parent().get_parent() as Control
	var back := opening.find_child("PackBack") as Button
	var backdrop := (opening.find_child("OpenPackBackground") as ColorRect).material as ShaderMaterial
	var recess := slot_face.get_parent().get_node("Recess") as ColorRect
	var glow := done.get_node("ContinueGlow") as Panel
	if not _check(done.visible and done.text == "继续" and done.has_focus() and not back.visible
			and glow.is_visible_in_tree() and not recess.visible
			and backdrop.get_shader_parameter(&"registration_header") == true
			and (store.resume_receipt().is_empty() if awards.is_empty() else store.resume_receipt() == receipt)
			and album.get("_counts") == store.owned_counts(),
			"Registration should show the header, card faces and illuminated Continue button."):
		return false
	var expected := {}
	for id: String in receipt["card_ids"]:
		expected[id] = int(expected.get(id, 0)) + 1
	return _check(store.owned_counts() == expected, "Re-entry and repeated Collect must not add another pack.")


func _check_registration_rub(featured: REGISTRATION_PREVIEW, pending: Array[String]) -> bool:
	var face_rect := featured.get_face_rect()
	var canvas := (featured.get_parent() as Control).get_global_transform_with_canvas()
	var center := canvas * face_rect.get_center()
	var horizontal := canvas.basis_xform(Vector2(face_rect.size.x * 0.29, 0.0))
	var stack := featured.get_node("RemainingStack") as Control
	var pointer := featured.get_node("PointerGuide") as Control
	var surface := (featured.get_node("FrontCard/Surface") as ColorRect).material as ShaderMaterial
	_send_touch(0, center, true)
	_send_drag(0, center - horizontal)
	await create_timer(0.18).timeout
	# A zero-sized drawing can be culled even when is_visible_in_tree() is true.
	for layer: Control in [stack, pointer]:
		if not _check(layer.get_global_rect().is_equal_approx(featured.get_global_rect()),
				"Both inspection drawings must cover the preview when its origin crosses the viewport edge."):
			return false
	var left_tilt: Vector2 = surface.get_shader_parameter(&"tilt")
	if not _check(left_tilt.x > 0.65 and stack.is_visible_in_tree() and pointer.is_visible_in_tree()
			and featured.get_card_ids() == pending,
			"Rubbing left should reveal only the pending new cards and show pointer feedback."):
		return false
	_send_drag(0, center + horizontal)
	await create_timer(0.18).timeout
	var right_tilt: Vector2 = surface.get_shader_parameter(&"tilt")
	if not _check(right_tilt.x < -0.65 and stack.is_visible_in_tree() and pointer.is_visible_in_tree()
			and stack.get_global_rect().is_equal_approx(featured.get_global_rect())
			and pointer.get_global_rect().is_equal_approx(featured.get_global_rect()),
			"The same stack should tilt the other way when rubbed to the right."):
		return false
	var up := canvas * (face_rect.get_center() - Vector2(0.0, face_rect.size.y * 0.30))
	_send_touch(0, up, false)
	await create_timer(0.34).timeout
	var rest_tilt: Vector2 = surface.get_shader_parameter(&"tilt")
	return _check(featured.is_visible_in_tree() and featured.get_face_rect().is_equal_approx(face_rect)
		and rest_tilt.is_zero_approx() and not stack.visible and not pointer.visible,
		"Ending a horizontal rub should restore the centered card without registering it.")


func _check_registration_total(album: Control, glint: ColorRect, before: int, after: int) -> bool:
	var summary := album.find_child("RegistrationTotal") as Control
	var title := album.find_child("RegistrationTotalTitle") as Label
	var count := album.find_child("RegistrationTotalCount") as Label
	var progress := album.find_child("RegistrationTotalProgress") as ProgressBar
	var done := album.find_child("Done") as Button
	var deadline := Time.get_ticks_msec() + 6500
	while not summary.is_visible_in_tree() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(summary.is_visible_in_tree() and title.text == "图鉴登记数量"
			and not glint.is_visible_in_tree() and not done.visible
			and album.get("_next") == (album.get("_pending") as Array).size()
			and count.text == str(before) and progress.value == before
			and progress.max_value == (album.get("_slots") as Dictionary).size(),
			"After the last flash, the summary should start at the previous total of unique cards."):
		return false
	var scroll := album.find_child("Cards") as ScrollContainer
	var viewport_before := scroll.get_global_rect()
	var scroll_before := scroll.scroll_vertical
	var slots: Dictionary = album.get("_slots")
	var pending: Array[String] = album.get("_pending")
	var last_slot := slots[pending.back()] as Control
	var last_rect := last_slot.get_global_rect()
	var previous := before
	deadline = Time.get_ticks_msec() + 2600
	while summary.is_visible_in_tree() and Time.get_ticks_msec() < deadline:
		var current := count.text.to_int()
		if not _check(progress.value == current and current >= previous and current <= after and not done.visible,
				"The count and progress bar should increase together during the summary."):
			return false
		previous = current
		await process_frame
	await process_frame
	return _check(not summary.is_visible_in_tree() and previous == after and done.visible
		and scroll.get_global_rect().is_equal_approx(viewport_before) and scroll.scroll_vertical == scroll_before
		and last_slot.get_global_rect().is_equal_approx(last_rect),
		"The summary should finish at the distinct count and reveal Continue without moving the card grid.")


func _check_all_duplicate_registration(album: Control, receipt: Dictionary) -> bool:
	var id := str(receipt["card_ids"][0])
	var cards := BOOSTER.cards_from_receipt([id, id, id, id, id])
	var before := {id: 359, "sv8-191": 1, "sv8-192": 2, "sv8-247": 1}
	var owned := before.duplicate()
	owned[id] += 5
	var lifetime := album.find_child("LifetimeReadout") as Control
	var featured := album.find_child("RegistrationCard") as REGISTRATION_PREVIEW
	var skip := album.find_child("RegistrationSkip") as Button
	album.call("register_pack", cards, before, owned)
	var deadline := Time.get_ticks_msec() + 2000
	while not lifetime.is_visible_in_tree() and Time.get_ticks_msec() < deadline:
		await process_frame
	var count := album.find_child("LifetimeCount") as Label
	if not _check(lifetime.is_visible_in_tree() and count.text == "368 张" and not featured.is_visible_in_tree(),
			"A pack of repeats still plays the transfer and counts all five copies."):
		return false
	skip.pressed.emit()
	var done := album.find_child("Done") as Button
	var summary := album.find_child("RegistrationTotal") as Control
	var title := album.find_child("Title") as Label
	var main_count := album.find_child("Progress") as Label
	var special_count := album.find_child("SpecialCount") as Label
	var gold_count := album.find_child("GoldCount") as Label
	var repeat_slot := (album.get("_slots") as Dictionary)[id] as Button
	if not _check(not repeat_slot.has_node("Copies") and repeat_slot.accessibility_name.ends_with(str(owned[id]))
			and (repeat_slot.get_node("Face") as TextureRect).texture != null,
			"Duplicate copies stay accessible without covering the registration artwork."):
		return false
	return _check(done.is_visible_in_tree() and not lifetime.is_visible_in_tree()
		and not summary.is_visible_in_tree() and album.get("_counts") == owned
		and title.text == "浪涌电光" and main_count.text == "◆  2 / 191"
		and special_count.text == "★  1" and gold_count.text == "✦  1",
		"Skipping the transfer should keep the final copy counts and show distinct cards in each set category.")


func _check_card_zoom(opening: Control, album: Control, back: Button, card_id: String) -> bool:
	var artwork := opening.get_node_or_null("OpenPackCardArtwork")
	var reveal := opening.find_child("OpenPackReveal", true, false)
	if not _check(artwork != null and reveal.get("card_artwork") == artwork,
			"The pack reveal and collection should share the same HD card artwork loader."):
		return false
	var slots: Dictionary = album.get("_slots")
	var slot := slots[card_id] as Control
	var scroll := album.find_child("Cards") as ScrollContainer
	scroll.ensure_control_visible(slot)
	await process_frame
	var scroll_position := scroll.scroll_vertical
	var tile_center := slot.get_global_transform_with_canvas() * (slot.size * 0.5)
	var detail := album.find_child("CardDetail") as Control
	(artwork.get("_faces") as Dictionary).erase(card_id)
	_send_click(tile_center, MOUSE_BUTTON_RIGHT)
	if not _check(detail == null or not detail.visible, "Right-click should leave the collection grid in view."):
		return false
	_send_click(tile_center, MOUSE_BUTTON_LEFT)
	if not _check(detail != null and detail.is_visible_in_tree(), "Left-clicking an owned card should enlarge it."):
		return false
	var preview := detail.find_child("EnlargedCard") as Control
	var face := slot.get_node("Face") as TextureRect
	var material := (preview.get_node("Surface") as ColorRect).material as ShaderMaterial
	var initial_face := BOOSTER.load_high_resolution_face(card_id)
	if not _check(initial_face != null and preview.get("card_face") == initial_face
			and initial_face.get_size() == ORIGINAL_SIZE and face.texture.get_size() == THUMBNAIL_SIZE
			and preview.size.x > face.size.x * 3.0
			and is_equal_approx(float(material.get_shader_parameter(&"card_fill")), REVEAL.CARD_FILL),
			"The zoom should display the clicked card and use the portrait stage."):
		return false
	var hd_face := _hd_test_face(Color.WHITE)
	artwork.call("_cache_face", "other-card", hd_face)
	if not _check(preview.get("card_face") == initial_face,
			"An unrelated HD response must not replace the card being viewed."):
		return false
	artwork.call("_cache_face", card_id, hd_face)
	if not _check(preview.get("card_face") == hd_face and face.texture.get_width() < hd_face.get_width(),
			"The open detail should switch to the HD texture while the grid keeps its thumbnail."):
		return false
	back.pressed.emit()
	if not _check(opening.visible and album.visible and not detail.visible and scroll.scroll_vertical == scroll_position,
			"Back should close the preview and retain the collection scroll position."):
		return false
	_send_click(tile_center, MOUSE_BUTTON_LEFT)
	if not _check(preview.get("card_face") == hd_face, "Reopening the card should use cached HD immediately."):
		return false
	var backdrop := detail.get_global_transform_with_canvas() * Vector2(10.0, 10.0)
	_send_click(backdrop, MOUSE_BUTTON_LEFT)
	if not _check(not detail.visible and scroll.scroll_vertical == scroll_position,
			"Clicking the backdrop should return to the same collection position."):
		return false
	_send_click(tile_center, MOUSE_BUTTON_LEFT)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	_viewport.push_input(escape, true)
	return _check(opening.visible and not detail.visible and scroll.scroll_vertical == scroll_position,
		"Escape should dismiss only the card detail.")


func _uses_openpack_font(control: Control, value: String, weight: float) -> bool:
	var font := control.get_theme_font(&"font") as FontVariation
	if font == null or font.base_font == null or font.base_font.resource_path != OPENPACK_FONT_PATH:
		return false
	var text_server := TextServerManager.get_primary_interface()
	var coordinates := text_server.font_get_variation_coordinates(font.get_rids()[0])
	if coordinates.get(text_server.name_to_tag("wght")) != weight:
		return false
	for index in value.length():
		if not font.base_font.has_char(value.unicode_at(index)):
			return false
	return true


func _hd_test_face(color: Color) -> Texture2D:
	var image := Image.create_empty(735, 1024, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _point(uv: Vector2) -> Vector2:
	var rect: Rect2 = _pouch.get("pack_rect")
	return _pouch.get_global_transform_with_canvas() * (rect.position + rect.size * uv)


func _touch(index: int, uv: Vector2, pressed: bool, canceled := false) -> void:
	_send_touch(index, _point(uv), pressed, canceled)


func _drag(index: int, uv: Vector2) -> void:
	_send_drag(index, _point(uv))


func _complete_tear() -> void:
	_touch(0, _along_diagonal(0.02), true)
	_drag(0, _along_diagonal(0.51))
	_drag(0, _along_diagonal(1.18))


func _along_diagonal(across: float) -> Vector2:
	return Vector2(0.0, 0.125).lerp(Vector2(1.0, 0.065), across)


func _send_touch(index: int, point: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	_viewport.push_input(event, true)


func _send_drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	_viewport.push_input(event, true)


func _send_click(point: Vector2, button: MouseButton) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.button_mask = (1 << (button - 1)) if pressed else 0
		event.pressed = pressed
		_viewport.push_input(event, true)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition
