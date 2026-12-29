extends SceneTree
## The same seven overlapping goals as the backpack report, from real receipts.

const Opening := preload("res://game/ui/screens/openpack_opening.tscn")
const Catalog := preload("res://game/cards/collection_catalog.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const Store := preload("res://game/cards/openpack_collection_store.gd")
const Text := preload("res://game/core/text_catalog.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)


func _run() -> void:
	var directory := preload("res://tests/tmp_paths.gd").workspace().path_join("reward-check-" + Store.new().new_receipt_id())
	var store := Store.new(directory)
	var previous: Array[String] = []
	for card: Dictionary in Catalog.read().cards:
		var number := int(card.series_number)
		match str(card.series_id):
			"series_02":
				if number in [36, 37, 38, 39, 41, 42, 43, 44]:
					previous.append(card.id)
			"series_03":
				if (number <= 28 and number != 20) or number == 60:
					previous.append(card.id)
			"series_04":
				if number <= 30 and number != 15:
					previous.append(card.id)
	for start in range(0, previous.size(), Booster.PACK_SIZE):
		var seed_id := store.new_receipt_id()
		_expect(store.commit(seed_id, previous.slice(start, start + Booster.PACK_SIZE)) == OK
				and store.mark_presented(seed_id) == OK, "Prior collection should load.")
	var ids: Array[String] = ["sv8-156", "sv8-175", "sv8-83", "sv8-243", "sv8-58"]
	var key := store.new_receipt_id()
	_expect(store.commit(key, ids) == OK and store.receipt_awards(key).size() == 7, "Expected seven new goals.")
	var opening := Opening.instantiate()
	opening.collection_directory = directory
	root.add_child(opening)
	var album := opening.get_node("%OpenPackCollectionView") as Control
	var panel := album.get_node("%RegistrationRewards") as Control
	var done := album.get_node("%Done") as Button
	var ok := panel.get_node("%ProgressDone") as Button
	for attempt in 2:
		opening.open()
		opening.call("_reset_reveal")
		opening.call("_start_registration", Booster.cards_from_receipt(ids))
		(album.get_node("%RegistrationSkip") as Button).pressed.emit()
		_expect(done.visible and not panel.visible and not store.resume_receipt().is_empty(),
				"Skipping the album must still wait for Continue.")
		done.pressed.emit()
		done.pressed.emit()
		var mission := panel.get_node("RegistrationMission") as Control
		_expect(mission.is_visible_in_tree() and not ok.is_visible_in_tree() and not done.visible,
				"Only the mission should be active after Continue.")
		_expect(mission.get("_cards") == ["sv8-243", "sv8-58", "sv8-243", "sv8-156", "sv8-175", "sv8-83", "sv8-58"],
				"Every goal shows a newly registered member of its own group.")
		if attempt == 0:
			(mission.find_child("MissionTasks", true, false) as Button).pressed.emit()
			_expect(panel.get_node("%ProgressItems").get_child_count() == 7, "Task details must retain every goal.")
			ok.pressed.emit()
		else:
			(mission.find_child("MissionSkip", true, false) as Button).pressed.emit()
		await process_frame
		var grid := panel.find_child("RewardGrid", true, false)
		_expect(grid.get_child_count() == 4 and grid.get_child(3).get("_amount") == 4
				and grid.get_child(0).get("_item") != grid.get_child(1).get("_item"),
				"Group four identical stamps and preserve each unique cover.")
		_expect(ok.text == Text.get_ui_text(&"collection.progress.ok") and not store.resume_receipt().is_empty(),
				"Items remain pending until OK.")
		if attempt == 0:
			opening.close()
			await process_frame
			_expect(store.resume_receipt().id == key, "Leaving before OK retains the receipt.")
	# Simulate a failed marker write without modifying or deleting the real fixture.
	opening.set("_receipt_id", "absent")
	ok.pressed.emit()
	_expect(done.visible and opening.get_node("%PackSaveError").visible and not store.resume_receipt().is_empty(),
			"A failed acknowledgement should remain retryable.")
	opening.set("_receipt_id", key)
	done.pressed.emit()
	_expect(store.resume_receipt().is_empty() and store.progress_snapshot().total == 70,
			"A successful retry only acknowledges the original receipt.")
	var stamp: Dictionary = store.receipt_awards(key)[2].duplicate()
	var different_tier := stamp.duplicate()
	different_tier.tier = 1
	panel.call("present_awards", [stamp, different_tier, stamp], true)
	await process_frame
	var stamps := panel.find_child("RewardGrid", true, false)
	_expect(stamps.get_child_count() == 2 and stamps.get_child(0).get("_amount") == 2
			and stamps.get_child(1).get("_amount") == 1,
			"Only stamps of the same rarity may share one quantity.")
	opening.close()
	opening.queue_free()
	await create_timer(0.55).timeout
	print("Two covers, rarity stamp, four row stamps, dismissal, replay and retry: %d failure(s)." % _failures)
	quit(int(_failures != 0))
