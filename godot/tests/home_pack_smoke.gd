extends SceneTree
## 在隔离目录中验证主页操作和开包记录。

const Main := preload("res://game/main.tscn")
const Store := preload("res://game/cards/openpack_collection_store.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const Text := preload("res://game/core/text_catalog.gd")
const Reveal := preload("res://game/ui/components/openpack_reveal.gd")
const Preferences := preload("res://game/core/app_settings.gd")

var _view: SubViewport
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	root.add_child(_view)
	var completed: Variant = await _exercise()
	_view.queue_free()
	# 等待视口销毁及音频线程释放最后一个播放实例。
	await create_timer(0.25).timeout
	await process_frame
	if completed != true:
		_expect(false, "The Home test stopped before the final check.")
	print("Home layout, input, resume and collection: %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _exercise() -> bool:
	var directory := preload("res://tests/tmp_paths.gd").workspace().path_join("home-pack-" + Store.new().new_receipt_id())
	var store := Store.new(directory)
	_view.size = Vector2i(1125, 2436)
	var main := Main.instantiate()
	var opening := main.find_child("PackOpeningScreen") as Control
	opening.set("collection_directory", directory)
	opening.set("picker_intro_enabled", false)
	_view.add_child(main)
	var home := main.find_child("HomePage") as Control
	var image := home.find_child("PackImage") as Control
	var entry := home.find_child("Packs") as Button
	var collection := home.find_child("HomeCollection") as Button
	var catalog := home.find_child("HomeCatalog") as Label
	var lifetime := home.find_child("HomeLifetime") as Label
	var meter := home.find_child("HomeCatalogShortcut") as Button
	var sheet := home.find_child("HomePackSheet") as Control
	var pack_group := home.find_child("HomeBatch") as Button
	_expect(pack_group.text == Text.get_ui_text(&"main.home.open_quantity") % 10, "Home must offer ten packs.")
	var bar := main.find_child("Navigation") as Control
	var prefs := root.get_node("AppSettings") as Preferences
	for mode in [Preferences.ThemeMode.LIGHT, Preferences.ThemeMode.DARK]:
		prefs.theme_mode = mode
		prefs.theme_changed.emit()
		for dimensions in [Vector2i(1370, 2436), Vector2i(1125, 2500), Vector2i(1125, 2436)]:
			_view.size = dimensions
			await process_frame
			await process_frame
			var screen := Rect2(Vector2.ZERO, Vector2(_view.size))
			for item: Control in [image, entry, pack_group, collection, meter, bar]:
				if item == null:
					return false
				var bounds := item.get_global_rect()
				_expect(item.is_visible_in_tree() and bounds.has_area() and screen.encloses(bounds),
					"%s must fit inside %s" % [item.name, dimensions])
				if item != bar:
					_expect(not bounds.intersects(bar.get_global_rect()), "%s overlaps navigation" % item.name)
			_expect(not entry.get_global_rect().intersects(collection.get_global_rect()),
				"Home actions need separate hit areas.")
			# The detailed lifetime and distinct counters live in the top meter's sheet.
			_click(meter.get_global_rect().get_center())
			await process_frame
			await process_frame
			_expect(sheet.is_visible_in_tree(), "The visible progress meter must open its sheet.")
			for label: Label in [catalog, lifetime]:
				_expect(label.is_visible_in_tree() and label.size.y > 0 and screen.encloses(label.get_global_rect()),
					"%s must be readable on the progress sheet at %s" % [label.name, dimensions])
			sheet.call("dismiss")
			await process_frame
	var capacity := int(store.progress_snapshot().catalog_size)
	var open_text := Text.get_ui_text(&"main.home.open_pack")
	var catalog_format := Text.get_ui_text(&"collection.progress.catalog_count")
	var lifetime_format := Text.get_ui_text(&"collection.progress.lifetime")
	_expect(entry.text == open_text and catalog.text == catalog_format % [0, capacity]
			and lifetime.text == lifetime_format % 0, "A fresh collection starts empty and offers a new pack.")

	var center := image.get_global_rect().get_center()
	_touch(center, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.relative = Vector2(120, 32)
	drag.position = center + drag.relative
	_view.push_input(drag, true)
	_touch(center, false)
	_touch(center, true)
	_touch(center, false, true)
	_touch(center, true)
	_touch(center, true, false, 2)
	_touch(center, false, false, 2)
	_touch(center, false)
	_click(image.get_global_rect().position + Vector2(12, 12))
	_click(center, InputEvent.DEVICE_ID_EMULATION)
	await process_frame
	_expect(home.is_visible_in_tree() and not opening.visible,
		"Drags, cancellations, multi-touch, empty space and emulated mouse events must not open a pack.")
	_touch(center, true)
	_touch(center, false)
	await process_frame
	_expect(opening.is_visible_in_tree() and not home.is_visible_in_tree() and store.owned_counts().is_empty(),
		"A real tap enters the picker without granting cards.")

	# Simulate a saved pack while away from Home. One ID occurs twice.
	var cards: Array[String] = []
	for index in [0, 1, 1, 2, 3]:
		cards.append(str(Booster.POOL.data[index].id))
	var receipt := store.new_receipt_id()
	if not _expect(store.commit(receipt, cards) == OK, "The isolated five-card fixture must be writable."):
		return false
	var counts := store.owned_counts()
	opening.call("close")
	await process_frame
	var deadline := Time.get_ticks_msec() + 1800
	while lifetime.text != lifetime_format % 5 and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(entry.has_focus() and entry.text == Text.get_ui_text(&"openpack.album.continue"),
		"Closing restores focus and offers to resume the unfinished pack.")
	_expect(catalog.text == catalog_format % [4, capacity] and lifetime.text == lifetime_format % 5,
		"The duplicate counts once in the catalog but twice in lifetime copies.")
	_click(image.get_global_rect().get_center())
	await process_frame
	var reveal := opening.find_child("OpenPackReveal", true, false) as Reveal
	if not _expect(reveal != null and reveal.is_visible_in_tree(), "A mouse click resumes the saved reveal."):
		return false
	var resumed := reveal.get_cards().map(func(card: Dictionary) -> String: return str(card.id))
	_expect(resumed == cards and store.owned_counts() == counts and store.resume_receipt().get("id") == receipt,
		"Resuming keeps the same ordered cards, receipt and inventory.")
	_expect(store.mark_presented(receipt) == OK, "The fixture can be acknowledged.")
	opening.call("close")
	await process_frame
	await process_frame
	_expect(entry.text == open_text, "After acknowledgement the primary action returns to opening a pack.")
	_click(entry.get_global_rect().get_center())
	await process_frame
	_expect(opening.is_visible_in_tree() and store.owned_counts() == counts, "The original button still works.")
	opening.call("close")
	await process_frame
	await process_frame
	_click(collection.get_global_rect().get_center())
	await process_frame
	_expect((main.find_child("CollectionBackpack") as Control).is_visible_in_tree()
			and (main.find_child("GalleryTab") as Button).button_pressed and not home.is_visible_in_tree(),
		"The collection shortcut selects the gallery and opens the backpack.")
	return true


func _touch(point: Vector2, pressed: bool, canceled := false, finger := 1) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	_view.push_input(event, true)


func _click(point: Vector2, device := 0) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.device = device
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		_view.push_input(event, true)


func _expect(ok: bool, message: String) -> bool:
	if not ok:
		_failures += 1
		push_error(message)
	return ok
