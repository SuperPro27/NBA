extends SceneTree
## 验证主页触控、撕包中断、快进和重复计数。

const Main := preload("res://game/main.tscn")
const Store := preload("res://game/cards/openpack_collection_store.gd")
const Pouch := preload("res://game/ui/components/openpack_pouch.gd")
const Reveal := preload("res://game/ui/components/openpack_reveal.gd")
const Text := preload("res://game/core/text_catalog.gd")

var _view: SubViewport
var _store: Store
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(1125, 2436)
	root.add_child(_view)
	var directory := preload("res://tests/tmp_paths.gd").workspace().path_join("motion-match/qa").path_join(Store.new().new_receipt_id())
	_store = Store.new(directory)
	var main := Main.instantiate()
	var opening := main.find_child("PackOpeningScreen") as Control
	opening.set("collection_directory", directory)
	opening.set("picker_intro_enabled", false)
	_view.add_child(main)
	var completed: Variant = await _exercise(main, opening)
	_view.queue_free()
	# 等待视口销毁及音频线程释放最后一个播放实例。
	await create_timer(0.25).timeout
	await process_frame
	_expect(completed == true, "The test must reach the gallery after registration.")
	print("Motion match: %d failure(s)." % _failed)
	quit(1 if _failed else 0)


func _exercise(main: Node, opening: Control) -> bool:
	var home := main.find_child("HomePage") as Control
	var single := home.find_child("Packs") as Button
	var batch := home.find_child("HomeBatch") as Button
	var gallery := home.find_child("HomeCollection") as Button
	var pouch := opening.find_child("OpenPackPouch") as Pouch
	var fast := opening.find_child("BatchRevealSkip") as Button
	if not _expect(batch != null and fast != null, "Home and the reveal must offer their shortcuts."):
		return false
	for dimensions in [Vector2i(1370, 2436), Vector2i(1125, 2500), Vector2i(1125, 2436)]:
		_view.size = dimensions
		await process_frame
		await process_frame
		var screen := Rect2(Vector2.ZERO, Vector2(dimensions))
		var areas: Array[Rect2] = []
		for button: Button in [single, batch, gallery]:
			var area := button.get_global_rect()
			_expect(button.is_visible_in_tree() and not button.disabled and area.has_area() and screen.encloses(area),
				"%s must be reachable at %s." % [button.name, dimensions])
			for other in areas:
				_expect(not area.intersects(other), "Home button hit areas must not overlap.")
			areas.append(area)

	# Releasing outside a pressed button must restore its visual scale without opening.
	var center := batch.get_global_rect().get_center()
	_mouse(center, true)
	await create_timer(0.12).timeout
	_expect(batch.offset_transform_scale.x < 1.0 and batch.get_global_rect().get_center().is_equal_approx(center),
		"Press feedback should shrink the batch action in place.")
	_move_out(center)
	_mouse(Vector2(8, 8), false)
	await create_timer(0.20).timeout
	_expect(not opening.visible and batch.offset_transform_scale.is_equal_approx(Vector2.ONE),
		"Releasing outside should cancel and restore the original button.")

	_click(batch)
	if not await _until(func() -> bool: return _can_tear(pouch)):
		return _expect(false, "Home batch shortcut did not reach a tearable pouch.")
	_expect(pouch.get("_extra_packs") == Store.TEN_PACK_COUNT - 1 and not fast.is_visible_in_tree(),
		"Ten wrappers should be ready before any reveal or fast-forward.")
	_seam(pouch, 0.02, true)
	_seam(pouch, 0.35, true, true)
	_seam(pouch, 0.35, false, false, true)
	_expect(_can_tear(pouch) and _store.owned_counts().is_empty(), "A canceled batch tear grants nothing.")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	_view.push_input(escape, true)
	await process_frame
	await process_frame
	_expect(home.is_visible_in_tree() and _store.resume_receipt().is_empty(),
		"Leaving the canceled tear restores Home with no outstanding pack.")

	_click(single)
	await process_frame
	var picker_skip := opening.find_child("PickerSkip") as Button
	_expect(picker_skip.is_visible_in_tree() and not fast.is_visible_in_tree(),
		"The single action keeps the normal picker.")
	_click(picker_skip)
	if not await _until(func() -> bool: return _can_tear(pouch)):
		return _expect(false, "Picker skip must lead to one sealed pack.")
	_expect(pouch.get("_extra_packs") == 0, "A canceled batch cannot leak into a single tear.")
	_seam(pouch, 0.02, true)
	_seam(pouch, 0.51, true, true)
	_seam(pouch, 1.18, true, true)
	_seam(pouch, 1.18, false)
	var reveal := opening.find_child("OpenPackReveal", true, false) as Reveal
	if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.REVEALING and fast.is_visible_in_tree()):
		return _expect(false, "Fast-forward is missing after the first single card settles.")
	var receipt := _store.resume_receipt()
	var owned := _store.owned_counts()
	_expect(not receipt.has("packs") and _store.progress_snapshot().total == 5, "The first tear commits only five cards.")
	var fast_center := fast.get_global_rect().get_center()
	_expect(fast_center.x > _view.size.x * 0.75 and fast_center.y > _view.size.y * 0.80,
		"Reveal fast-forward should stay near the bottom right.")
	_click(fast)
	await create_timer(0.55).timeout
	_expect(reveal.get("_state") == Reveal.State.REVEALING and fast.is_visible_in_tree(),
		"A quick tap must not fast-forward, even after the hold delay expires.")
	_mouse(fast_center, true)
	await create_timer(0.18).timeout
	_move_out(fast_center)
	await create_timer(0.40).timeout
	_mouse(Vector2(8, 8), false)
	_expect(reveal.get("_state") == Reveal.State.REVEALING and fast.is_visible_in_tree(),
		"Sliding off before the hold threshold cancels fast-forward.")
	_mouse(fast_center, true)
	await create_timer(0.22).timeout
	_expect(reveal.get("_state") == Reveal.State.REVEALING, "A partial hold must not advance the reveal.")
	await create_timer(0.38).timeout
	_mouse(fast_center, false)
	if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.HAUL):
		return _expect(false, "Holding reveal fast-forward should enter the single-pack summary.")
	fast.pressed.emit()
	if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.HAUL):
		return _expect(false, "Double fast-forward should stop at the five-card summary.")
	_expect(not fast.is_visible_in_tree() and _store.resume_receipt() == receipt and _store.owned_counts() == owned,
		"Fast-forward cannot register or duplicate the saved cards.")
	opening.call("close")
	await process_frame
	await process_frame
	_expect(not batch.is_visible_in_tree() or batch.disabled, "A pending pack takes priority over a batch.")
	_expect(single.text == Text.get_ui_text(&"openpack.album.continue"), "The unfinished reveal offers resume.")
	_click(single)
	if not await _until(func() -> bool: return fast.is_visible_in_tree()):
		return _expect(false, "The resumed reveal needs fast-forward too.")
	_expect(_store.owned_counts() == owned and _store.resume_receipt() == receipt, "Resuming preserves the original receipt.")
	# Finish this fixture and seed a predictable second pack with repeats from the first.
	_expect(_store.mark_presented(receipt.id) == OK, "The first test receipt should be acknowledgeable.")
	var id := str(receipt.card_ids[0])
	var cards: Array[String] = [id, id, id, id, id]
	var second := _store.new_receipt_id()
	if not _expect(_store.commit(second, cards) == OK, "A repeated-card fixture should be writable."):
		return false
	opening.call("close")
	await process_frame
	await process_frame
	_click(single)
	if not await _until(func() -> bool: return fast.is_visible_in_tree()):
		return _expect(false, "A second saved pack must also be skippable.")
	# Native touch events bypass mouse emulation. Leaving the hit area cancels a hold.
	fast_center = fast.get_global_rect().get_center()
	_touch(fast_center, true)
	await create_timer(0.14).timeout
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = fast_center - Vector2(250, 160)
	drag.relative = drag.position - fast_center
	_view.push_input(drag, true)
	await create_timer(0.42).timeout
	_touch(drag.position, false)
	_expect(reveal.get("_state") == Reveal.State.REVEALING and fast.is_visible_in_tree(),
		"Sliding a finger outside before the threshold must cancel the hold.")
	_touch(fast_center, true)
	await create_timer(0.60).timeout
	_touch(fast_center, false)
	if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.HAUL):
		return _expect(false, "A sustained touch must show the single-pack summary.")
	await create_timer(0.42).timeout
	var copies := Text.get_ui_text(&"openpack.album.copies")
	for index in cards.size():
		var badge := reveal.find_child("HaulCopies%d" % index, true, false) as Label
		var expected := copies % (int(owned[id]) + index + 1)
		_expect(badge != null and badge.is_visible_in_tree() and badge.text == expected,
			"Card %d must show cumulative copies %s, in pack order." % [index, expected])
	var collect := reveal.find_child("Collect", true, false) as Button
	_expect(collect.is_visible_in_tree() and not collect.disabled, "Summary should keep Collect interactive.")
	_click(collect)
	await process_frame
	var album := opening.find_child("OpenPackCollectionView") as Control
	var transfer := album.find_child("TransferCards")
	_expect(transfer.get_child_count() == 5, "Collect transfers a single set of five.")
	(album.find_child("RegistrationSkip") as Button).pressed.emit()
	var rewards := album.find_child("RegistrationRewards") as Control
	if not album.get("_awards").is_empty():
		(album.find_child("Done") as Button).pressed.emit()
	if rewards.is_visible_in_tree():
		(rewards.find_child("MissionSkip", true, false) as Button).pressed.emit()
		(rewards.get_node("%ProgressDone") as Button).pressed.emit()
	_expect(_store.resume_receipt().is_empty() and _store.progress_snapshot().total == 10,
		"Registration acknowledges the second pack without changing the ten-card inventory.")
	opening.call("close")
	await process_frame
	await process_frame
	_expect(batch.is_visible_in_tree() and not batch.disabled, "The batch action returns after registration.")
	_click(gallery)
	await process_frame
	_expect((main.find_child("CollectionBackpack") as Control).is_visible_in_tree()
			and (main.find_child("GalleryTab") as Button).button_pressed, "Home collection shortcut opens the gallery.")
	return true


func _can_tear(pouch: Pouch) -> bool:
	return pouch.is_visible_in_tree() and pouch.mouse_filter == Control.MOUSE_FILTER_STOP


func _seam(pouch: Pouch, across: float, pressed: bool, drag := false, cancel := false) -> void:
	var uv := Vector2(0.0, 0.125).lerp(Vector2(1.0, 0.065), across)
	var point := pouch.get_global_transform_with_canvas() * (pouch.pack_rect.position + pouch.pack_rect.size * uv)
	if drag:
		var motion := InputEventScreenDrag.new()
		motion.position = point
		_view.push_input(motion, true)
	else:
		var touch := InputEventScreenTouch.new()
		touch.position = point
		touch.pressed = pressed
		touch.canceled = cancel
		_view.push_input(touch, true)


func _touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 2
	event.position = point
	event.pressed = pressed
	_view.push_input(event, true)


func _move_out(center: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(8, 8)
	motion.global_position = motion.position
	motion.relative = motion.position - center
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	_view.push_input(motion, true)


func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_mouse(point, true)
	_mouse(point, false)


func _mouse(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	_view.push_input(event, true)


func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func _expect(ok: bool, message: String) -> bool:
	if not ok:
		_failed += 1
		push_error(message)
	return ok
