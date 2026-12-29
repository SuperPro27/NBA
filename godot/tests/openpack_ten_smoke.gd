extends SceneTree
## 在独立库存中验证十连开包流程和回执。

const OpeningScene := preload("res://game/ui/screens/openpack_opening.tscn")
const Store := preload("res://game/cards/openpack_collection_store.gd")
const Pouch := preload("res://game/ui/components/openpack_pouch.gd")
const Reveal := preload("res://game/ui/components/openpack_reveal.gd")
const Text := preload("res://game/core/text_catalog.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")

var _view: SubViewport
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := preload("res://tests/tmp_paths.gd").workspace().path_join("ten-pack-smoke-" + Store.new().new_receipt_id())
	_check_store(directory.path_join("store"))
	var store := Store.new(directory)
	_view = SubViewport.new()
	_view.size = Vector2i(1125, 2436)
	root.add_child(_view)
	var opening := OpeningScene.instantiate()
	opening.collection_directory = directory
	_view.add_child(opening)
	await process_frame
	opening.open_ten()
	await process_frame
	var pouch := opening.get_node("%OpenPackPouch") as Pouch
	var reveal := opening.find_child("OpenPackReveal", true, false) as Reveal
	_check(pouch.is_visible_in_tree() and pouch.get("_extra_packs") == 9
		and pouch.mouse_filter == Control.MOUSE_FILTER_STOP and store.owned_counts().is_empty(),
		"Ten packs go directly to the tear without granting inventory.")
	_touch(pouch, 0.02, true)
	_touch(pouch, 0.24, true, true)
	_touch(pouch, 0.24, false)
	_check(store.owned_counts().is_empty(), "An incomplete tear grants nothing.")
	_touch(pouch, 0.02, true)
	_touch(pouch, 0.51, true, true)
	_touch(pouch, 1.18, true, true)
	_touch(pouch, 1.18, false)
	var receipt := store.resume_receipt()
	var packs: Array = receipt.get("packs", [])
	if not _check(packs.size() == 10 and receipt.card_ids.size() == 50 and store.progress_snapshot().total == 50,
			"A successful tear saves ten ordered packs exactly once."):
		quit(1)
		return
	for ids: Array in packs:
		_check(ids.size() == Booster.PACK_SIZE, "Every pack has five cards.")
	_check(store.commit_batch(receipt.id, packs) == OK and store.progress_snapshot().total == 50,
		"Retrying a ten-pack tear is idempotent.")
	if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.REVEALING):
		_check(false, "First pack did not reach reveal.")
		quit(1)
		return
	_check(not pouch.visible and _ids(reveal) == packs[0], "The first preview comes from the saved pack.")
	opening.close()
	_check(store.mark_batch_viewed(receipt.id, 8) == OK, "Checkpoint after eight packs is accepted.")
	opening.open()
	if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.REVEALING):
		_check(false, "Re-entry did not reach pack nine.")
		quit(1)
		return
	_check(_ids(reveal) == packs[8] and not pouch.visible, "A regular re-entry resumes the ninth pack.")
	for card in Booster.PACK_SIZE:
		if not await _until(func() -> bool: return reveal.get("_state") == Reveal.State.REVEALING):
			_check(false, "Card %d in pack nine was unreachable." % card)
			quit(1)
			return
		for down: bool in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_RIGHT
			key.pressed = down
			_view.push_input(key, true)
	if not await _until(func() -> bool:
			return opening.get("_batch_index") == 9 and reveal.get("_state") == Reveal.State.REVEALING):
		_check(false, "The tenth pack was unreachable.")
		quit(1)
		return
	_check(store.resume_receipt().viewed_packs == 9 and _ids(reveal) == packs[9]
		and opening.get_node("%BatchPackLabel").text == Text.get_ui_text(&"openpack.batch.index") % 10,
		"The ninth checkpoint leads to the saved tenth pack and label.")
	var skip := opening.get_node("%BatchRevealSkip") as Button
	skip.pressed.emit()
	var results := opening.get_node("%OpenPackBatchResults") as Control
	await process_frame
	_check(results.is_visible_in_tree() and store.resume_receipt().viewed_packs == 10,
		"Fast-forward reaches the result checkpoint.")
	opening.close()
	opening.open_ten()
	await process_frame
	await process_frame
	_check(results.is_visible_in_tree() and not pouch.visible and results.get_node("%PackResults").get_child_count() == 10,
		"Resuming the results never re-tears or generates new cards.")
	var counts := {}
	var tiles: Array = results.get("_tiles")
	if not _check(tiles.size() == 50, "The result page must show all fifty cards."):
		quit(1)
		return
	for index in tiles.size():
		var tile: Control = tiles[index]
		var id: String = receipt.card_ids[index]
		counts[id] = int(counts.get(id, 0)) + 1
		var face := tile.get_node("Face") as TextureRect
		_check(tile.get_meta(&"card_id") == id and face.texture != null
			and face.texture.resource_path.ends_with("/" + id + ".png")
			and tile.get_node("OwnedCount").text == str(counts[id])
			and tile.has_node("NewCardBadge") == (counts[id] == 1), "Card artwork, order and counts at %d." % index)
	_check(counts == store.owned_counts(), "Results match inventory.")
	var awards := store.receipt_awards(receipt.id)
	_check(awards.any(func(entry: Dictionary) -> bool: return entry.id == "total:50"),
		"Fifty cards unlock the lifetime milestone on the same receipt.")
	(results.get_node("%Continue") as Button).pressed.emit()
	var album := opening.get_node("%OpenPackCollectionView") as Control
	_check(album.get_node("%TransferCards").get_child_count() == 50, "One registration transfers all fifty cards.")
	(album.get_node("%RegistrationSkip") as Button).pressed.emit()
	var rewards := album.get_node("%RegistrationRewards") as Control
	if not _check(not rewards.is_visible_in_tree() and (album.get_node("%Done") as Button).is_visible_in_tree()
			and not store.resume_receipt().is_empty(), "The catalog waits for Continue before showing earned items."):
		quit(1)
		return
	if not album.get("_awards").is_empty():
		(album.find_child("Done") as Button).pressed.emit()
	if rewards.is_visible_in_tree():
		(rewards.find_child("MissionSkip", true, false) as Button).pressed.emit()
		_check((rewards.get_node("%ProgressDone") as Button).text == "OK"
			and rewards.find_child("RewardGrid", true, false) != null
			and not store.resume_receipt().is_empty(), "The item grid is the last step before acknowledgement.")
		(rewards.get_node("%ProgressDone") as Button).pressed.emit()
	_check(store.resume_receipt().is_empty() and store.owned_counts() == counts
		and store.progress_snapshot().registered == counts.size(), "Confirmation grants no additional cards.")
	opening.close()
	opening.open(true)
	_check(pouch.get("_extra_packs") == 2 and store.progress_snapshot().total == 50, "Legacy three-pack mode stays independent.")
	opening.close()
	_view.queue_free()
	# 等待视口销毁及音频线程释放最后一个播放实例。
	await create_timer(0.25).timeout
	await process_frame
	print("Ten-pack opening, resume, fifty results and registration: %d failure(s)." % _failures)
	quit(int(_failures > 0))


func _check_store(directory: String) -> void:
	var store := Store.new(directory)
	var packs: Array = []
	for index in 10:
		packs.append(["sv8-1", "sv8-2", "sv8-3", "sv8-4", "sv8-5"])
	_check(store.commit_batch("bad", packs.slice(0, 9)) == ERR_INVALID_PARAMETER,
		"Nine-pack payloads remain invalid.")
	var malformed := packs.duplicate(true)
	malformed[9].pop_back()
	_check(store.commit_batch("short", malformed) == ERR_INVALID_PARAMETER and store.owned_counts().is_empty(),
		"An invalid tenth pack does not commit the first nine.")
	if not _check(store.commit_batch("ten", packs) == OK and store.owned_counts().get("sv8-1") == 10,
			"Repeated cards count across all ten packs."):
		return
	var body: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("ten.json")))
	_check(body.version == 4 and body.packs == packs and not body.has("card_ids"), "Ten packs persist as V4.")
	_check(store.mark_batch_viewed("ten", 11) == ERR_INVALID_PARAMETER
		and store.mark_batch_viewed("ten", 10) == OK and store.mark_batch_viewed("ten", 1) == OK
		and Store.new(directory).resume_receipt().viewed_packs == 10, "Checkpoint stays monotonic within 0–10.")
	_check(store.mark_presented("ten") == OK and store.commit_batch("three", packs.slice(0, 3)) == OK
		and store.mark_batch_viewed("three", 4) == ERR_INVALID_PARAMETER
		and store.resume_receipt().viewed_packs == 0 and store.progress_snapshot().total == 65,
		"V3 and V4 keep independent pack limits and shared inventory.")


func _touch(pouch: Pouch, across: float, pressed: bool, dragging := false) -> void:
	var uv := Vector2(0.0, 0.125).lerp(Vector2(1.0, 0.065), across)
	var position := pouch.get_global_transform_with_canvas() * (pouch.pack_rect.position + pouch.pack_rect.size * uv)
	if dragging:
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = position
		_view.push_input(drag, true)
	else:
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = position
		touch.pressed = pressed
		_view.push_input(touch, true)


func _ids(reveal: Reveal) -> Array:
	return reveal.get_cards().map(func(card: Dictionary) -> String: return str(card.id))


func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 6500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
		_failures += 1
	return ok
