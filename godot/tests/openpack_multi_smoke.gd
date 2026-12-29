extends SceneTree
## Exercises the real picker, tear gesture, resume, fast-forward, and unified registration.

const Main := preload("res://game/main.tscn")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const Store := preload("res://game/cards/openpack_collection_store.gd")
const Reveal := preload("res://game/ui/components/openpack_reveal.gd")
const Pouch := preload("res://game/ui/components/openpack_pouch.gd")

var _view: SubViewport


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(1125, 2436)
	root.add_child(_view)
	var main := Main.instantiate()
	_view.add_child(main)
	await process_frame
	var opening := main.find_child("PackOpeningScreen") as Control
	var directory := preload("res://tests/tmp_paths.gd").workspace().path_join("multi-smoke-" + Store.new().new_receipt_id())
	opening.set("collection_directory", directory)
	opening.set("picker_intro_enabled", false)
	var store := Store.new(directory)
	var entry := main.find_child("Packs") as Button
	entry.pressed.emit()
	var batch := opening.find_child("OpenBatch") as Button
	if not _check(batch != null and batch.is_visible_in_tree(), "The actual picker exposes the three-pack action."):
		return
	batch.pressed.emit()
	var pouch := opening.find_child("OpenPackPouch") as Pouch
	if not await _until(func() -> bool: return pouch.mouse_filter == Control.MOUSE_FILTER_STOP):
		_check(false, "The three-pack button leads to the existing tear gesture.")
		return
	if not _check(store.owned_counts().is_empty(), "Choosing three packs grants nothing before the tear."):
		return
	_touch(pouch, 0.02, true)
	_touch(pouch, 0.51, true, true)
	_touch(pouch, 1.18, true, true)
	_touch(pouch, 1.18, false)
	var receipt := store.resume_receipt()
	var groups: Array = receipt.get("packs", [])
	if not _check(groups.size() == 3 and receipt.card_ids.size() == 15 and store.progress_snapshot().total == 15,
			"One valid tear persists three ordered packs and exactly 15 copies."):
		return
	var reveal := opening.find_child("OpenPackReveal", true, false) as Reveal
	for card_index in 5:
		if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.REVEALING):
			_check(false, "Each of the first five cards is reachable.")
			return
		_view.push_input(_accept(true), true)
		_view.push_input(_accept(false), true)
	if not await _until(func() -> bool: return store.resume_receipt().get("viewed_packs", 0) == 1):
		_check(false, "The first completed pack writes its checkpoint.")
		return
	opening.call("close")
	if not _check(entry.text == TextCatalog.get_ui_text(&"openpack.album.continue"),
			"Home offers to resume a partially revealed batch."):
		return
	entry.pressed.emit()
	if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.REVEALING):
		_check(false, "Opening re-entry resumes the next pack.")
		return
	var resumed := reveal.get_cards().map(func(card: Dictionary) -> String: return str(card.id))
	if not _check(resumed == groups[1] and not pouch.visible, "The stored second pack resumes without another tear."):
		return
	var skip := opening.find_child("BatchRevealSkip") as Button
	if not _check(skip != null and skip.is_visible_in_tree(), "The reveal fast-forward is visible."):
		return
	skip.pressed.emit()
	var results := opening.find_child("OpenPackBatchResults") as Control
	if results == null or not await _until(func() -> bool: return results.is_visible_in_tree()):
		_check(false, "Fast-forward goes to the grouped batch results.")
		return
	if not _check(store.resume_receipt().viewed_packs == 3, "Fast-forward persists the results checkpoint."):
		return
	results.emit_signal("continue_requested")
	results.emit_signal("continue_requested")
	var album := opening.find_child("OpenPackCollectionView") as Control
	var backs := album.find_child("TransferCards") as Control
	if not _check(backs.get_child_count() == 15 and not results.visible, "Continue starts one transfer for all 15 cards."):
		return
	(album.find_child("RegistrationSkip") as Button).pressed.emit()
	var reward_panel := album.find_child("RegistrationRewards") as Control
	if not album.get("_awards").is_empty():
		(album.find_child("Done") as Button).pressed.emit()
	if reward_panel.is_visible_in_tree():
		(reward_panel.find_child("MissionSkip", true, false) as Button).pressed.emit()
		(reward_panel.get_node("%ProgressDone") as Button).pressed.emit()
	if not _check(store.resume_receipt().is_empty() and store.progress_snapshot().total == 15,
			"Completing the batch registration acknowledges one receipt and keeps exactly 15 copies."):
		return
	var music := opening.find_child("PackMusic") as AudioStreamPlayer
	if not _check(music.playing, "Batch registration keeps the pack soundtrack active until closed."):
		return
	var playback := weakref(music.get_stream_playback()) as WeakRef
	opening.call("close")
	var lifetime := main.find_child("HomeLifetime") as Label
	if not _check(not music.playing and entry.text == TextCatalog.get_ui_text(&"main.home.open_pack")
			and lifetime.text == TextCatalog.get_ui_text(&"collection.progress.lifetime") % 15,
			"Closing returns to Home with all 15 cards counted and stops pack music."):
		return
	# The mix thread retires a stopped MP3 asynchronously, outside the frame clock.
	if not await _until(func() -> bool: return playback.get_ref() == null):
		_check(false, "Pack music playback must be released after closing the batch.")
		return
	main.queue_free()
	await process_frame
	print("Three-pack picker, one tear, checkpoint resume, fast-forward and one registration verified.")
	quit()


func _touch(pouch: Pouch, across: float, down: bool, drag := false) -> void:
	var uv := Vector2(0.0, 0.125).lerp(Vector2(1.0, 0.065), across)
	var point := pouch.get_global_transform_with_canvas() * (pouch.pack_rect.position + pouch.pack_rect.size * uv)
	if drag:
		var event := InputEventScreenDrag.new()
		event.index = 0
		event.position = point
		_view.push_input(event, true)
	else:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = point
		event.pressed = down
		_view.push_input(event, true)


func _accept(pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_RIGHT
	event.pressed = pressed
	return event


func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition
