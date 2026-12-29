extends SceneTree

const SCENE := "res://game/ui/screens/collection_deck_screen.tscn"
const THEME := preload("res://assets/ui/themes/ccg_theme_light.tres")
const DARK_THEME := preload("res://assets/ui/themes/ccg_theme.tres")
const WORKSPACES := preload("res://game/cards/collection_workspaces.gd")
const BOOSTER := preload("res://game/cards/openpack_booster.gd")

var _screen: Control
var _directory: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := load(SCENE) as PackedScene if ResourceLoader.exists(SCENE) else null
	if not _check(scene != null, "The collection needs a local deck editor scene."):
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1125, 2436)
	root.add_child(viewport)
	_screen = scene.instantiate() as Control
	_screen.theme = DARK_THEME if "--dark" in OS.get_cmdline_user_args() else THEME
	viewport.add_child(_screen)
	_directory = preload("res://tests/tmp_paths.gd").workspace().path_join(
		"collection-deck-smoke-" + str(Time.get_ticks_usec()))
	var cards: Array[Dictionary] = [
		_card("grass-a", "Example", "Grass", "001"),
		_card("grass-b", "  EXAMPLE  ", "Grass", "002"),
		_card("grass-c", "Example", "Grass", "003"),
		_card("water-a", "Water example", "Water", "004"),
		_card("fire-a", "Fire example", "Fire", "005"),
		_card("unowned", "Unowned", "Fire", "006"),
	]
	var owned := {"grass-a": 1, "grass-b": 3, "grass-c": 2, "water-a": 1, "fire-a": 1}
	for n in range(20):
		var id := "extra-%02d" % n
		cards.append(_card(id, "Extra %02d" % n, "Grass", "%03d" % (n + 7)))
		owned[id] = 2
	_screen.call("open", cards, owned, _directory)
	await process_frame
	var deck_grid := _screen.get_node("%DeckList") as GridContainer
	var new_tile := _screen.get_node("%NewDeck") as Button
	if not _check(deck_grid.columns == 2 and deck_grid.get_child(0) == _screen.get_node("%NewDeck")
			and (_screen.get_node("%ListBack") as Button).is_visible_in_tree(),
			"The deck list should use two columns with a creation tile first and a bottom Back button."):
		return
	if not _check(new_tile.get_global_rect().position.y >= 350.0 and new_tile.size.y >= 600.0,
			"The creation tile should start below the title and deck tally and retain the tall video footprint."):
		return
	await _choose_create(viewport, 1)
	await process_frame
	await process_frame
	if not _check_auto_modal(viewport, "Theme deck"):
		return
	_screen.call("_toggle_attribute", "water", true)
	_click("AutoOkay")
	var themed: Dictionary = _screen.get("_draft")
	if not _check(themed.get("cards") == {"water-a": 1} and (_screen.get("_decks") as Array).is_empty(),
			"A theme should open an editable draft from the selected owned type without saving automatically."):
		return
	_click("CancelDeck")
	await _choose_create(viewport, 0)
	_click("EditCards")
	var owned_grid := _screen.get_node("%OwnedCards") as GridContainer
	var search := _screen.get_node("%SearchOwned") as LineEdit
	var toggle := _screen.get_node("%OwnedSearchToggle") as Button
	toggle.toggled.emit(true)
	if not _check(search.is_visible_in_tree(), "The rightmost picker button should expand search on its toolbar."):
		return
	search.text = "Extra 03"
	search.text_changed.emit(search.text)
	if not _check(owned_grid.columns == 3 and owned_grid.get_child_count() == 1,
			"The owned picker should search the owned list without changing the draft."):
		return
	search.text = ""
	search.text_changed.emit(search.text)
	toggle.toggled.emit(false)
	_click("OwnedColumns")
	if not _check(owned_grid.columns == 5 and owned_grid.get_child_count() == owned.size(),
			"The five-column picker should keep exactly the same owned cards."):
		return
	await process_frame
	await process_frame
	var owned_scroll := _screen.get_node("%OwnedScroll") as ScrollContainer
	if not _check(owned_grid.get_combined_minimum_size().x <= owned_scroll.size.x,
			"The five-column owned grid should stay within the portrait viewport."):
		return
	var sort_button := _screen.get_node("%PickerSort") as Button
	var okay := _screen.get_node("%PickerOkay") as Button
	if not _check(sort_button.get_global_rect().position.x > okay.get_global_rect().end.x
			and absf(okay.get_global_rect().get_center().x - viewport.size.x * 0.5) < 2.0,
			"The selection confirmation belongs in the middle with sorting at the right of the footer."):
		return
	_tap(viewport, sort_button)
	await process_frame
	await process_frame
	var modal := _screen.get_node("%DeckModal") as Control
	var modal_panel := modal.get_node("%Panel") as Control
	if not _check(modal.visible and modal_panel.get_global_rect().end.y > viewport.size.y * 0.9,
			"Sorting should present the shared choices sheet from the bottom."):
		return
	_tap(viewport, _choice(1))
	if not _check(not modal.visible and _screen.get("_sort") == 1, "Choosing Name should apply the sort and close its sheet."):
		return
	var selected_grid := _screen.get_node("%PickedCards") as GridContainer
	await _choose_scale(viewport, 0)
	var full_width := (selected_grid.get_child(0) as Control).custom_minimum_size.x
	await _choose_scale(viewport, 1)
	var half_width := (selected_grid.get_child(0) as Control).custom_minimum_size.x
	await _choose_scale(viewport, 2)
	var small_width := (selected_grid.get_child(0) as Control).custom_minimum_size.x
	if not _check(full_width > half_width and half_width > small_width and selected_grid.get_child_count() == 20,
			"The selected grid should resize without changing its twenty slots."):
		return
	_screen.call("_change_card", "fire-a", 1)
	_click("PickerBack")
	_click("EditCards")
	if not _check((_screen.get("_picker_cards") as Dictionary).is_empty(),
			"Cancel in the picker should leave the outer deck draft intact."):
		return
	_screen.call("_change_card", "grass-a", 1)
	_screen.call("_change_card", "grass-a", 1)
	_screen.call("_change_card", "grass-b", 1)
	_screen.call("_change_card", "grass-c", 1)
	_screen.call("_change_card", "unowned", 1)
	var picker: Dictionary = _screen.get("_picker_cards")
	if not _check(picker == {"grass-a": 1, "grass-b": 1},
			"Adding cards must honor each printing's held quantity and the shared normalized-name limit."):
		return
	_click("OpenAutoBuild")
	await process_frame
	await process_frame
	if not _check_auto_modal(viewport, "Auto-build"):
		return
	_screen.call("_toggle_attribute", "fire", true)
	_click("AutoCancel")
	if not _check(not (_screen.get_node("%AutoBuildModal") as Control).visible
			and _screen.get("_picker_cards") == picker
			and viewport.gui_get_focus_owner() == _screen.get_node("%AutoTrigger"),
			"Cancel should preserve the draft and return focus to the auto-build button."):
		return
	_click("OpenAutoBuild")
	_screen.call("_toggle_attribute", "grass", true)
	_screen.call("_toggle_attribute", "water", true)
	_screen.call("_toggle_attribute", "fire", true)
	if not _check((_screen.get("_attributes") as Array).size() == 2,
			"Auto-build should accept at most two attributes."):
		return
	_click("AutoOkay")
	picker = _screen.get("_picker_cards")
	var size := 0
	for count in picker.values():
		size += int(count)
	if not _check(size == 20 and picker.get("grass-a") == 1 and picker.get("grass-b") == 1 and picker.get("water-a") == 1
			and not picker.has("fire-a") and not picker.has("unowned"),
			"Auto-build should top up the current selection, keep existing cards and filter additions."):
		return
	var expected := picker.duplicate()
	_click("PickerOkay")
	_click("OpenAppearance")
	_click("MainCard")
	await create_timer(0.28).timeout
	var style_grid := _screen.get_node("%StyleChoices") as GridContainer
	for id in ["grass-a", "grass-b", "water-a", "extra-00"]:
		_tap(viewport, _featured_tile(style_grid, id))
	var appearance: Dictionary = _screen.get("_appearance")
	if not _check(appearance["main_card_ids"] == ["grass-a", "grass-b", "water-a"],
			"The first three distinct printings should be selected and the fourth should leave them intact."):
		return
	_tap(viewport, _featured_tile(style_grid, "water-a").get_node("SelectedMark") as Button)
	await process_frame
	await process_frame
	_tap(viewport, _choice(0))
	if not _check(appearance["main_card_ids"] == ["water-a", "grass-a", "grass-b"]
			and (_featured_tile(style_grid, "water-a").get_node("SelectedMark") as Button).text == "1",
			"Tapping a number can move that choice to first and update the visible order."):
		return
	_click("StyleClose")
	_click("AppearanceEnergy")
	await process_frame
	await process_frame
	var energy := _screen.get_node("%EnergySettings") as Control
	var automatic := energy.get_node("%EnergyAuto") as CheckButton
	if not _check(automatic.button_pressed and _energy_type(energy, "Grass").button_pressed
			and _energy_type(energy, "Water").button_pressed and not _energy_type(energy, "Fire").button_pressed,
			"A deck with grass and water cards should enter the Energy sheet in automatic mode."):
		return
	_tap(viewport, _energy_type(energy, "Fire"))
	_tap(viewport, _energy_type(energy, "Psychic"))
	if not _check(not automatic.button_pressed and appearance["energy_types"] == ["grass", "water", "fire"]
			and not _energy_type(energy, "Psychic").button_pressed,
			"Editing an automatic selection starts manual mode and caps the selection at three types."):
		return
	_tap(viewport, _energy_type(energy, "Grass"))
	_tap(viewport, _energy_type(energy, "Psychic"))
	_tap(viewport, automatic)
	if not _check(automatic.button_pressed and _energy_type(energy, "Grass").button_pressed
			and not _energy_type(energy, "Psychic").button_pressed,
			"Automatic Energy should use the current cards without overwriting the manual selection."):
		return
	_tap(viewport, automatic)
	if not _check(not automatic.button_pressed and _energy_type(energy, "Psychic").button_pressed
			and appearance["energy_types"] == ["water", "fire", "psychic"],
			"Switching back to manual mode should restore the set of previously selected types."):
		return
	_tap(viewport, energy.get_node("%EnergyClose") as Button)
	_click("CoinStyle")
	await create_timer(0.28).timeout
	_tap(viewport, style_grid.get_child(2) as Button)
	_click("StyleClose")
	_click("AppearanceOkay")
	(_screen.get_node("%DeckName") as LineEdit).text = "Smoke Deck"
	(_screen.get_node("%DeckName") as LineEdit).text_changed.emit("Smoke Deck")
	_click("SaveDeck")
	if not _check((_screen.get("_decks") as Array).size() == 1, "Save should publish one local deck."):
		return
	_screen.call("close")
	_screen.call("open", cards, owned, _directory)
	var decks: Array = _screen.get("_decks")
	if not _check(decks.size() == 1 and decks[0]["name"] == "Smoke Deck" and decks[0]["cards"] == expected
			and decks[0]["main_card_id"] == "water-a" and decks[0]["coin"] == "amber",
			"Reopening should load the same named deck with its saved printing counts and appearance."):
		return
	if not _check(decks[0].get("main_card_ids", []) == ["water-a", "grass-a", "grass-b"]
			and not decks[0].get("energy_auto", true) and decks[0].get("energy_types", []) == ["water", "fire", "psychic"],
			"Saving should persist the ordered representatives and the selected manual Energy types."):
		return
	_screen.call("_edit_deck", 0)
	_click("HeroFeatured")
	await process_frame
	await process_frame
	_tap(viewport, _featured_tile(style_grid, "grass-a"), Vector2(0.5, 0.18))
	_click("StyleClose")
	_click("AppearanceEnergy")
	await process_frame
	await process_frame
	_tap(viewport, automatic)
	_tap(viewport, energy.get_node("%EnergyClose") as Button)
	_click("AppearanceCancel")
	var settings: Dictionary = _screen.get("_draft")
	if not _check(settings["main_card_ids"] == decks[0]["main_card_ids"] and not settings["energy_auto"],
			"Cancelling the appearance should discard representative and Energy changes made in its sheets."):
		return
	_click("EditCards")
	_screen.call("_change_card", "water-a", -1)
	_click("PickerBack")
	if not _check(settings["main_card_ids"] == decks[0]["main_card_ids"],
			"Cancelling card changes should not prune the saved representative choices."):
		return
	_click("EditCards")
	_screen.call("_change_card", "water-a", -1)
	_click("PickerOkay")
	if not _check(settings["main_card_ids"] == ["grass-a", "grass-b"] and settings["main_card_id"] == "grass-a"
			and settings["energy_types"] == ["water", "fire", "psychic"],
			"Removing a card should prune its representative entry without changing manually assigned Energy."):
		return
	_click("CancelDeck")
	await _choose_create(viewport, 2)
	await process_frame
	await process_frame
	_tap(viewport, _choice(0))
	_click("CancelDeck")
	if not _check((_screen.get("_decks") as Array).size() == 1,
			"Cancel should discard an unsaved duplicate."):
		return
	_screen.call("_duplicate_deck", 0)
	_click("SaveDeck")
	decks = _screen.get("_decks")
	if not _check(decks.size() == 2 and decks[0]["id"] != decks[1]["id"],
			"A saved duplicate must have an independent local identity."):
		return
	if not _check(_delete_button(deck_grid) == null, "Delete belongs to the explicit management mode."):
		return
	_click("ManageDecks")
	await process_frame
	await process_frame
	var delete := _delete_button(deck_grid)
	_tap(viewport, delete)
	await process_frame
	await process_frame
	if not _check(decks.size() == 2 and modal.visible and viewport.get_visible_rect().encloses(modal_panel.get_global_rect()),
			"Selecting delete should keep both decks while showing a fully visible in-app confirmation."):
		return
	var cancel := modal.get_node("%Cancel") as Button
	_tap(viewport, cancel)
	if not _check(not modal.visible and (_screen.get("_decks") as Array).size() == 2
			and viewport.gui_get_focus_owner() == delete,
			"Cancel should leave both decks and return focus to the actual Delete button."):
		return
	_tap(viewport, delete)
	await process_frame
	await process_frame
	_tap(viewport, modal.get_node("%Confirm") as Button)
	if not _check((_screen.get("_decks") as Array).size() == 1, "Confirmation should delete only the chosen deck."):
		return
	await _choose_create(viewport, 0)
	var draft: Dictionary = _screen.get("_draft")
	var distinct := {}
	for card in cards:
		var id: String = card["id"]
		if owned.has(id):
			distinct[id] = 1
		if distinct.size() == 20:
			break
	draft["cards"] = distinct
	viewport.size = Vector2i(1125, 1512)
	await process_frame
	await process_frame
	_click("OpenAppearance")
	_click("MainCard")
	await create_timer(0.28).timeout
	var scroll := _screen.get_node("%StyleScroll") as ScrollContainer
	var style_panel := _screen.get_node("%StylePanel") as Control
	var close_style := _screen.get_node("%StyleClose") as Button
	if not _check(style_grid.columns == 3 and style_grid.get_child_count() == 20 and close_style.is_visible_in_tree()
			and viewport.get_visible_rect().encloses(style_panel.get_global_rect())
			and style_panel.get_global_rect().encloses(close_style.get_global_rect())
			and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
			"Twenty possible representatives must scroll while the close control stays in a short viewport."):
		return
	_screen.call("close")
	var legacy: Array[Dictionary] = [{"id": "legacy", "name": "Legacy", "cards": {"water-a": 1}, "main_card_id": "water-a"}]
	if not _check(WORKSPACES.save_items(_directory, "decks", legacy) == OK, "Write a workspaces v1 legacy fixture."):
		return
	_screen.call("open", cards, owned, _directory)
	_screen.call("_edit_deck", 0)
	_click("HeroFeatured")
	await process_frame
	await process_frame
	if not _check((_screen.get("_appearance") as Dictionary)["main_card_ids"] == ["water-a"]
			and (_featured_tile(style_grid, "water-a").get_node("SelectedMark") as Button).text == "1",
			"The legacy single representative must appear in the first slot before migration."):
		return
	_click("StyleClose")
	_click("AppearanceEnergy")
	await process_frame
	await process_frame
	var energy_panel := energy.get_node("%EnergyPanel") as Control
	var energy_close := energy.get_node("%EnergyClose") as Button
	if not _check(automatic.button_pressed and _energy_type(energy, "Water").button_pressed
			and viewport.get_visible_rect().encloses(energy_panel.get_global_rect())
			and energy_panel.get_global_rect().encloses(energy_close.get_global_rect()),
			"Old decks should default to automatic Energy with an accessible short-window close control."):
		return
	if not _check_card_art():
		return
	viewport.free()
	_cleanup()
	print("Deck editor: first-frame HD, list thumbnails, card limits, representatives, Energy, legacy migration and saved edits verified.")
	quit()


func _check_card_art() -> bool:
	_screen.call("close")
	var id := "sv8-83"
	var deck: Array[Dictionary] = [{"id": "art-fixture", "name": "HD art", "cards": {id: 1}, "main_card_id": id}]
	if not _check(WORKSPACES.save_items(_directory, "decks", deck) == OK, "Save a deck with a bundled printing."):
		return false
	var catalog := BOOSTER.cards_from_receipt([id])
	_screen.call("open", catalog, {id: 1}, _directory)
	var tile := _screen.get_node("%DeckList").get_child(1)
	var list_face := tile.find_children("*", "TextureRect", true, false).front() as TextureRect
	var thumbnail := BOOSTER.load_card_face(catalog[0])
	var original := BOOSTER.load_high_resolution_face(id)
	if not _check(original != null and original.get_size() == Vector2(733, 1024)
			and thumbnail.get_size() == Vector2(368, 514) and list_face.texture == thumbnail,
			"The saved deck list should use the matching thumbnail before the editor opens."):
		return false
	_screen.call("_edit_deck", 0)
	if not _check((_screen.get_node("%Representative") as TextureRect).texture == original,
			"The editor representative should use the known original on its first frame."):
		return false
	_click("OpenAppearance")
	if not _check((_screen.get_node("%AppearanceCard") as TextureRect).texture == original,
			"The appearance sheet should immediately show the same original printing."):
		return false
	_click("AppearanceCancel")
	_click("EditCards")
	var picker_tile := _screen.get_node("%OwnedCards").get_child(0)
	var picker_face := picker_tile.find_children("*", "TextureRect", true, false).front() as TextureRect
	return _check(picker_face.texture == thumbnail, "The card picker should keep the smaller texture.")


func _check_auto_modal(viewport: Viewport, name: String) -> bool:
	var modal := _screen.get_node_or_null("%AutoBuildModal") as Control
	var panel := _screen.get_node_or_null("%AutoPanel") as Control
	var okay := _screen.get_node_or_null("%AutoOkay") as Button
	var cancel := _screen.get_node_or_null("%AutoCancel") as Button
	if not _check(modal != null and modal.visible and panel != null and okay != null and cancel != null,
			"%s should show a themed panel and both action buttons." % name):
		return false
	var bounds := panel.get_global_rect()
	var view := viewport.get_visible_rect()
	return _check(view.encloses(bounds) and bounds.size.x >= view.size.x * 0.65
			and bounds.size.y < view.size.y * 0.8 and bounds.encloses(okay.get_global_rect())
			and bounds.encloses(cancel.get_global_rect()) and okay.disabled,
			"%s must fit the viewport, with a visible disabled confirmation before selection." % name)


func _card(id: String, card_name: String, attribute: String, number: String) -> Dictionary:
	return {
		"id": id, "name": card_name, "number": number, "rarity": "Common",
		"series_id": "smoke", "series_number": number, "card_type": attribute.to_lower(),
	}


func _click(name: String) -> void:
	(_screen.get_node("%" + name) as BaseButton).pressed.emit()


func _choice(index: int) -> Button:
	return _screen.get_node("%DeckModal").get_node("%Choices").get_child(index) as Button


func _featured_tile(grid: GridContainer, id: String) -> Button:
	for tile: Button in grid.get_children():
		if tile.get_meta(&"card_id", "") == id:
			return tile
	return null


func _energy_type(sheet: Control, type: String) -> Button:
	return sheet.get_node("%Energy" + type) as Button


func _choose_create(viewport: SubViewport, index: int) -> void:
	_click("NewDeck")
	await create_timer(0.28).timeout
	_tap(viewport, _choice(index))


func _choose_scale(viewport: SubViewport, index: int) -> void:
	_click("PickerScale")
	await create_timer(0.28).timeout
	_tap(viewport, _choice(index))


func _delete_button(grid: GridContainer) -> Button:
	return grid.get_node("SavedDeck0").find_child("DeleteDeck", true, false) as Button


func _tap(viewport: SubViewport, control: Control, fraction := Vector2(0.5, 0.5)) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = control.get_global_transform_with_canvas() * (control.size * fraction)
	event.global_position = event.position
	event.pressed = true
	viewport.push_input(event, true)
	var released := event.duplicate() as InputEventMouseButton
	released.pressed = false
	viewport.push_input(released, true)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		_cleanup()
		quit(1)
	return condition


func _cleanup() -> void:
	if _directory.is_empty() or not DirAccess.dir_exists_absolute(_directory):
		return
	for filename in DirAccess.get_files_at(_directory):
		DirAccess.remove_absolute(_directory.path_join(filename))
	DirAccess.remove_absolute(_directory)
