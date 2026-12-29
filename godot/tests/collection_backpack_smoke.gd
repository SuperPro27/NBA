extends SceneTree

const Main := preload("res://game/main.tscn")
const Catalog := preload("res://game/cards/collection_catalog.gd")
const CardPreview := preload("res://game/cards/card_preview.gd")
const Receipts := preload("res://game/cards/openpack_collection_store.gd")
const Workspaces := preload("res://game/cards/collection_workspaces.gd")
const HD_SIZE := Vector2(733, 1024)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var catalog := Catalog.read()
	var cards: Array[Dictionary] = catalog.cards
	if not _check(cards.size() == 252 and catalog.series.size() == 4, "All original cards map to four series"):
		return
	for series: Dictionary in catalog.series:
		var section := cards.filter(func(card: Dictionary) -> bool: return card.series_id == series.id)
		var numbers := section.map(func(card: Dictionary) -> int: return int(card.series_number))
		numbers.sort()
		if not _check(section.size() == 63 and numbers == range(1, 64), "Series has 63 unique numbered slots"):
			return
	var viewport := SubViewport.new()
	var capture := "--capture" in OS.get_cmdline_user_args()
	viewport.size = Vector2i(450, 974) if capture else Vector2i(1125, 2436)
	viewport.size_2d_override = Vector2i(1125, 2436)
	viewport.size_2d_override_stretch = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var main := Main.instantiate()
	viewport.add_child(main)
	await process_frame
	var fixture_root := OS.get_environment("CCG_CAPTURE_DIR")
	if fixture_root.is_empty():
		fixture_root = preload("res://tests/tmp_paths.gd").workspace()
	var directory := fixture_root.path_join("card-binder-fixture-" + Workspaces.new_id())
	var store := Receipts.new(directory)
	var ids: Array[String] = ["sv8-1", "sv8-1", "sv8-2", "sv8-4", "sv8-5"]
	if not _check(store.commit(store.new_receipt_id(), ids) == OK, "Write a legacy five-card receipt"):
		return
	for start in range(9, 39, 5):
		var additional: Array[String] = []
		for number in range(start, start + 5):
			additional.append("sv8-%d" % number)
		if not _check(store.commit(store.new_receipt_id(), additional) == OK, "Populate enough cards to scroll"):
			return
	main.find_child("PackOpeningScreen").collection_directory = directory
	if not _check_unreadable_workspaces(directory + "_workspace"):
		return
	_press(main, "GalleryTab")
	await create_timer(0.25).timeout
	var backpack := main.find_child("CollectionBackpack") as Control
	var scroll := backpack.find_child("BackpackScroll") as ScrollContainer
	if not _check(backpack.visible and backpack.get("_owned") == store.owned_counts(),
			"The Gallery tab opens the backpack directly on the saved inventory"):
		return
	var title := backpack.find_child("BackpackTitle") as Label
	var header := title.get_parent() as Control
	var help := backpack.find_child("BackpackHelp") as Button
	if not _check(backpack.find_child("BackpackBack") == null and help.is_visible_in_tree()
			and is_equal_approx(title.get_global_rect().get_center().x, header.get_global_rect().get_center().x),
			"The top-level backpack has a centered title and help without a back button"):
		return
	var drawer := backpack.find_child("DrawerContent") as VBoxContainer
	var modal := backpack.find_child("BackpackModal") as Control
	_click(viewport, help)
	await create_timer(0.25).timeout
	var help_close := drawer.get_child(-1) as Button
	if not _check(modal.visible and modal.get_global_rect().encloses(help_close.get_global_rect()),
			"The help drawer fits its wrapped description and keeps the close button in view"):
		return
	_click(viewport, help_close)
	await create_timer(0.23).timeout
	if not _check(not modal.visible and help.has_focus(), "Clicking Close returns focus to the backpack help button"):
		return
	var grid: Control = backpack.get("_grids")[0]
	if not _check(grid.get("_columns") == 3 and grid.get_child_count() < store.owned_counts().size(),
			"Owned view uses three columns and only instantiates visible rows"):
		return
	if not await _check_zoom(viewport, backpack, scroll, grid):
		return
	if capture:
		await _capture(viewport, "backpack-owned")
	var sort := backpack.find_child("BackpackSort") as Button
	sort.button_down.emit()
	await create_timer(0.10).timeout
	if not _check(sort.offset_transform_scale.x < 0.99, "Button press animates the inner transform"):
		return
	sort.button_up.emit()
	sort.pressed.emit()
	await create_timer(0.26).timeout
	if capture:
		await _capture(viewport, "backpack-sort")
	(drawer.get_child(5) as Button).pressed.emit()
	await create_timer(0.25).timeout
	if not _check(backpack.get("_sort") == 4 and backpack.get("_visible_ids")[0] == "sv8-1",
			"Quantity sort puts the duplicated card first"):
		return
	scroll.scroll_vertical = 560
	await process_frame
	var old_position := scroll.scroll_vertical
	var mode := backpack.find_child("CatalogMode") as CheckButton
	mode.button_pressed = true
	await create_timer(0.23).timeout
	if not _check(backpack.get("_section_headers").size() == 4, "Catalog exposes four collapsible sections"):
		return
	var numbered_grid: Control = backpack.get("_grids")[0]
	if not _check(numbered_grid.get("_cards").size() == 63 and numbered_grid.get("_columns") == 5,
			"Catalog renders five columns and keeps all 63 slots"):
		return
	if capture:
		await _capture(viewport, "backpack-catalog")
	var heading: Button = backpack.get("_section_headers")[0]
	var next_grid: Control = backpack.get("_grids")[1]
	var summary := heading.get_node("SeriesProgress") as Button
	var owned := store.owned_counts()
	var unique := 0
	for card: Dictionary in numbered_grid.get("_cards"):
		unique += int(owned.has(card.id))
	if not _check((summary.get_node("SeriesCount") as Label).text == "%d/63" % unique,
			"Series counters count each printing once, even with duplicate receipts"):
		return
	var heading_y := heading.global_position.y
	heading.pressed.emit()
	await create_timer(0.23).timeout
	if not _check(backpack.get("_grids").size() == 3 and backpack.get("_grids")[0] == next_grid
			and backpack.get("_section_headers")[0] == heading and is_equal_approx(heading.global_position.y, heading_y)
			and not heading.get_meta(&"expanded"), "Collapsing keeps adjacent grids and the heading in place"):
		return
	_click(viewport, summary)
	await create_timer(0.27).timeout
	var progress := backpack.find_child("CollectionProgressPanel") as Control
	if not _check(progress.visible, "The counters open progress even on a collapsed heading"):
		return
	_click(viewport, progress.find_child("ProgressDone") as Button)
	await create_timer(0.28).timeout
	if not _check(not progress.visible and not heading.get_meta(&"expanded"),
			"Closing progress preserves the collapsed section"):
		return
	mode.button_pressed = false
	await create_timer(0.24).timeout
	if not _check(scroll.scroll_vertical == old_position, "Switching back restores the owned scroll anchor"):
		return
	_press(main, "CardFaceTab")
	_press(main, "GalleryTab")
	await create_timer(0.24).timeout
	if not _check(backpack.visible and scroll.scroll_vertical == old_position and backpack.get("_sort") == 4,
			"Switching bottom tabs preserves backpack scroll and sort"):
		return
	_press(backpack, "BackpackSearch")
	var input := drawer.find_children("*", "LineEdit", false, false)[0] as LineEdit
	input.text = str(cards[0].name)
	input.text_submitted.emit(input.text)
	await create_timer(0.25).timeout
	var visible: Array = backpack.get("_visible_ids")
	if not _check(visible.has("sv8-1") and visible.size() < 5, "Search filters the real owned card names"):
		return
	var visible_grid: Control = backpack.get("_grids")[0]
	var tiles: Dictionary = visible_grid.get("_active")
	var first_tile := tiles[0] as Button
	var grid_face := (first_tile.get_node("Face") as TextureRect).texture
	var detail_preview := backpack.get_node("%BackpackCardPreview") as CardPreview
	first_tile.pressed.emit()
	if not _check(backpack.get("_detail_id") == "sv8-1" and grid_face.get_size() == Vector2(368, 514)
			and detail_preview.card_face.get_size() == HD_SIZE,
			"The owned tile opens its original-resolution face before the first frame"):
		return
	for step in 4:
		var expected := "sv8-2" if step % 2 == 0 else "sv8-1"
		_press(backpack, "DetailNext" if step % 2 == 0 else "DetailPrevious")
		var face := detail_preview.card_face
		if not _check(backpack.get("_detail_id") == expected and face.get_size() == HD_SIZE
				and face.resource_path.ends_with("/hires/" + expected + ".png"),
				"Each immediate flip loads the matching full-resolution printing"):
			return
	await create_timer(0.25).timeout
	_press(backpack, "DetailFavorite")
	_press(backpack, "DetailEffect")
	var preferences := Workspaces.load_items(directory + "_workspace", "preferences")
	if not _check(preferences[0].favorites == ["sv8-1"] and preferences[0].effects == ["sv8-1"],
			"Favorites and foil choices persist independently of ownership"):
		return
	_press(backpack, "DetailClose")
	await create_timer(0.25).timeout
	if not _check(not backpack.find_child("BackpackModal").visible and store.owned_counts()["sv8-1"] == 2,
			"Closing details preserves the receipt quantities"):
		return
	var shortcuts := backpack.find_child("BackpackShortcuts") as HBoxContainer
	(shortcuts.get_child(2) as Button).pressed.emit()
	await process_frame
	var deck := main.find_child("CollectionDeckScreen", true, false) as Control
	if not _check(deck != null and deck.visible and not backpack.visible,
			"Deck shortcut opens the real editor on its list"):
		return
	var navigation := main.find_child("Navigation") as Control
	var navigation_items := navigation.get_node("Items") as Control
	if not _check(navigation.is_visible_in_tree() and navigation.get_parent() == deck.get_parent()
			and viewport.get_visible_rect().encloses(navigation.get_global_rect()),
			"The collection editor lists share the functional global bottom navigation"):
		return
	_press(deck, "NewDeck")
	if not _check(navigation_items.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED,
			"An open creation menu prevents interaction with the navigation behind it"):
		return
	var deck_modal := deck.get_node("%DeckModal")
	deck_modal.cancel()
	if deck_modal.visible:
		var timeout := create_timer(0.65)
		while deck_modal.visible and timeout.time_left > 0.0:
			await process_frame
	if not _check(navigation_items.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_INHERITED,
			"Closing the creation menu restores bottom navigation input"):
		return
	deck.close()
	await process_frame
	if not _check(backpack.visible and backpack.get("_query") == str(cards[0].name).to_lower(),
			"Closing the deck editor restores the filtered backpack"):
		return
	for slot in [0, 1]:
		(shortcuts.get_child(slot) as Button).pressed.emit()
		await process_frame
		var showcase := main.find_child("CollectionShowcaseScreen", true, false) as Control
		var expected := "albums" if slot == 0 else "boards"
		if not _check(showcase != null and showcase.visible and showcase.get("_kind") == expected
				and showcase.get("_owned") == store.owned_counts() and not backpack.visible
				and navigation.is_visible_in_tree() and navigation.get_parent() == showcase.get_parent(),
				"The %s shortcut opens its real screen with the same ownership" % expected):
			return
		_press(showcase, "ShowcaseCreateTile")
		if not _check(not navigation.is_visible_in_tree(), "The global bar hides in the %s subpage" % expected):
			return
		_press(showcase, "Back")
		if not _check(navigation.is_visible_in_tree(), "Returning to the %s list brings back the global bar" % expected):
			return
		showcase.close()
		await process_frame
		if not _check(backpack.visible and backpack.get("_query") == str(cards[0].name).to_lower(),
				"Closing the %s screen restores the backpack filters" % expected):
			return
	(shortcuts.get_child(2) as Button).pressed.emit()
	await process_frame
	_press(main, "SettingsTab")
	if not _check(not deck.visible and not backpack.visible and main.find_child("SettingsPage").visible,
			"The bottom navigation can open another main page directly from a workspace list"):
		return
	print("Four-set backpack, HD detail navigation, old receipts, virtualization, sorting, searching, favorites, foil and all three editors verified.")
	quit()


func _check_zoom(viewport: SubViewport, backpack: Control, scroll: ScrollContainer, grid: Control) -> bool:
	var shape := grid.get_global_rect().intersection(scroll.get_global_rect())
	var point := shape.position + Vector2(shape.size.x * 0.42, shape.size.y * 0.38)
	var wheel := InputEventMouseButton.new()
	wheel.position = point
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	viewport.push_input(wheel, true)
	await process_frame
	await process_frame
	if not _check(grid.get("_columns") == 5 and backpack.get("_grids")[0] == grid,
			"Wheel zoom reflows the existing virtual grid to five columns"):
		return false
	viewport.push_input(wheel, true)
	await process_frame
	await process_frame
	if not _check(grid.get("_columns") == 11, "Another wheel step fits eleven cards across"):
		return false
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	viewport.push_input(wheel, true)
	viewport.push_input(wheel, true)
	await create_timer(0.27).timeout
	if not _check(grid.get("_columns") == 3, "Two quick reverse steps restore the large grid"):
		return false
	if grid.modulate.a < 1.0:
		var timeout := create_timer(1.5)
		while grid.modulate.a < 1.0 and timeout.time_left > 0.0:
			await process_frame
	return _check(is_equal_approx(grid.modulate.a, 1.0), "Interrupted flips leave the visible grid fully restored")


func _check_unreadable_workspaces(directory: String) -> bool:
	var folder := directory.path_join("invalid-files")
	if not _check(DirAccess.make_dir_recursive_absolute(folder) == OK, "Create isolated invalid-save fixtures"):
		return false
	var cases := {
		"boards": '{"version":2,"items":[{"id":"newer"}]}',
		"decks": '{"version":1,"items":[{"id":"keep"}]',
		"albums": '{"version":1,"items":[{"id":"keep"},42]}',
	}
	var replacement: Array[Dictionary] = [{"id": "replacement"}]
	for kind: String in cases:
		var path := folder.path_join(kind + ".json")
		var old_contents: String = cases[kind]
		var file := FileAccess.open(path, FileAccess.WRITE)
		if not _check(file != null, "Write invalid %s fixture" % kind):
			return false
		file.store_string(old_contents)
		file.close()
		if not _check(Workspaces.save_items(folder, kind, replacement) == ERR_FILE_CORRUPT
				and FileAccess.get_file_as_string(path) == old_contents,
				"Unreadable %s records remain intact" % kind):
			return false
	return true


func _press(node: Node, name: String) -> void:
	(node.find_child(name, true, false) as Button).pressed.emit()


func _click(viewport: SubViewport, button: Button) -> void:
	var center := button.get_global_rect().get_center()
	var event := InputEventMouseButton.new()
	event.position = center
	event.global_position = center
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	viewport.push_input(event, true)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	viewport.push_input(release, true)


func _capture(viewport: SubViewport, name: String) -> void:
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("CCG_CAPTURE_DIR")
	if output.is_empty():
		output = preload("res://tests/tmp_paths.gd").workspace("render").path_join("card-binder-research")
	DirAccess.make_dir_recursive_absolute(output)
	_check(viewport.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK,
			"Capture " + name)


func _check(value: bool, description: String) -> bool:
	if not value:
		push_error(description)
		quit(1)
	return value
