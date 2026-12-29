extends SceneTree

const Main := preload("res://game/main.tscn")
const CardPreview := preload("res://game/cards/card_preview.gd")
const Receipts := preload("res://game/cards/openpack_collection_store.gd")
const Workspaces := preload("res://game/cards/collection_workspaces.gd")
const Showcase := preload("res://game/ui/screens/collection_showcase_screen.gd")
const Motion := preload("res://game/ui/components/collection_interaction.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const ORIGINAL_SIZE := Vector2(733, 1024)
const THUMBNAIL_SIZE := Vector2(368, 514)

var _capture := "--capture" in OS.get_cmdline_user_args()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var profile := OS.get_temp_dir().path_join("ccg-qa-showcase-" + Workspaces.new_id())
	var receipt := Receipts.new(profile)
	if not _check(receipt.commit(receipt.new_receipt_id(), ["sv8-1", "sv8-1", "sv8-2", "sv8-4", "sv8-5"]) == OK,
			"Populate actual SV8 receipt."):
		return
	var owned := receipt.owned_counts()
	var archive := profile + "_workspace"
	var viewport := SubViewport.new()
	viewport.size = Vector2i(450, 974) if _capture else Vector2i(1125, 2436)
	viewport.size_2d_override = Vector2i(1125, 2436)
	viewport.size_2d_override_stretch = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var main := Main.instantiate()
	viewport.add_child(main)
	await process_frame
	main.find_child("PackOpeningScreen").collection_directory = profile
	(main.find_child("GalleryTab") as Button).pressed.emit()
	await create_timer(0.25).timeout
	var backpack := main.find_child("CollectionBackpack") as Control
	var shortcuts := backpack.find_child("BackpackShortcuts") as HBoxContainer
	(shortcuts.get_child(1) as Button).pressed.emit()
	await process_frame
	var screen := main.find_child("CollectionShowcaseScreen", true, false) as Showcase
	if not _check(screen != null and screen.visible and not backpack.visible, "Open board list from the real backpack."):
		return
	await process_frame
	var create_tile := screen.find_child("ShowcaseCreateTile", true, false) as Button
	if not _check(create_tile != null and create_tile.size.x > 0.0
			and create_tile.size.x < (create_tile.get_parent().get_parent() as Control).size.x * 0.6,
			"The empty list keeps the new-board tile in the first of two columns."):
		return
	if _capture:
		await snap(viewport, "board-list-calibrated")
	press_create_tile(screen)
	if not _check(screen.get("_page") == Showcase.Page.TEMPLATES and action(screen, "use_template").disabled, "New board must initially require a template."):
		return
	var templates: Dictionary = screen.get("_template_buttons")
	(templates["board_duo"] as Button).pressed.emit()
	if _capture:
		await snap(viewport, "board-templates-calibrated")
	press_action(screen, "use_template")
	await process_frame
	var one := screen.find_child("ShowcaseSlot1", true, false) as Button
	var two := screen.find_child("ShowcaseSlot2", true, false) as Button
	if not _check(one != null and two != null and not one.get_global_rect().intersects(two.get_global_rect())
			and action(screen, "save").disabled, "Two individually tappable slots and disabled empty-board save."):
		return
	one.pressed.emit()
	await process_frame
	if not _check(action(screen, "apply_cards").disabled and _picker_footer_aligned(screen),
			"Board picker waits for a change and retains fixed footer controls."):
		return
	var picker: Dictionary = screen.get("_picker_controls")
	if not _check(picker.size() == owned.size() and not picker.has("sv8-3"), "Picker contains only the owned printings."):
		return
	(picker["sv8-4"]["face"] as Button).pressed.emit()
	if _capture:
		await snap(viewport, "showcase-picker-calibrated")
	press_action(screen, "apply_cards")
	await process_frame
	var effect := screen.find_child("ShowcaseEffect1", true, false) as Button
	one = screen.find_child("ShowcaseSlot1", true, false) as Button
	if not _check(effect != null and one.get_global_rect().intersects(effect.get_global_rect()),
			"The effect entry is next to the assigned board card."):
		return
	effect.pressed.emit()
	var modal := screen.get_node("%ShowcaseModal") as Control
	var choices := modal.get_node("%Choices") as GridContainer
	var apply_effect := modal.get_node("%Confirm") as Button
	if not _check(modal.visible and not (choices.get_child(1) as Button).disabled and apply_effect.disabled,
			"The effect sheet shows the current mode and waits for a new selection."):
		return
	if _capture:
		await snap(viewport, "board-effects-calibrated")
	(choices.get_child(1) as Button).pressed.emit()
	if not _check(modal.visible and not apply_effect.disabled and not screen.get("_draft")["effects"][0],
			"Staging foil does not change the board before Apply."):
		return
	(modal.get_node("%Cancel") as Button).pressed.emit()
	await _wait_for_close(modal)
	if not _check(not modal.visible and not screen.get("_draft")["effects"][0],
			"Cancelling the effect sheet preserves no effect."):
		return
	effect.pressed.emit()
	(choices.get_child(1) as Button).pressed.emit()
	apply_effect.pressed.emit()
	await _wait_for_close(modal)
	await process_frame
	if not _check(viewport.gui_get_focus_owner() == screen.find_child("ShowcaseEffect1", true, false),
			"Applying foil returns focus to the rebuilt effect entry."):
		return
	(screen.find_child("ShowcaseSlot2", true, false) as Button).pressed.emit()
	picker = screen.get("_picker_controls")
	if not _check((picker["sv8-4"]["plus"] as Button).disabled, "One owned foil copy cannot occupy both slots."):
		return
	(picker["sv8-4"]["face"] as Button).pressed.emit()
	if not _check(screen.get("_picked_slots")[1] == "", "Clicking its face cannot bypass the owned-copy cap."):
		return
	(picker["sv8-1"]["face"] as Button).pressed.emit()
	(screen.get_node("%Back") as Button).pressed.emit()
	if not _check(screen.get("_draft")["slots"] == ["sv8-4", ""], "Picker cancel discards its tentative slot."):
		return
	(screen.find_child("ShowcaseSlot2", true, false) as Button).pressed.emit()
	picker = screen.get("_picker_controls")
	(picker["sv8-1"]["face"] as Button).pressed.emit()
	press_action(screen, "apply_cards")
	(screen.find_child("ShowcaseEffect2", true, false) as Button).pressed.emit()
	if not _check((choices.get_child(0) as Button).button_pressed and (choices.get_child(1) as Button).disabled
			and apply_effect.disabled, "A card without foil clearly shows None and disables unavailable actions."):
		return
	(modal.get_node("%Cancel") as Button).pressed.emit()
	await _wait_for_close(modal)
	var title := screen.find_child("ShowcaseTitle", true, false) as LineEdit
	title.text = "QA two-slot board"
	title.text_changed.emit(title.text)
	if not _check(screen.get("_draft")["slots"] == ["sv8-4", "sv8-1"] and screen.get("_draft")["effects"] == [true, false],
			"Both slots hold the chosen printings and only the first has a display effect."):
		return
	if _capture:
		await snap(viewport, "board-duo-editor")
	press_action(screen, "save")
	var saved := Workspaces.load_items(archive, "boards")
	if not _check(screen.get("_page") == Showcase.Page.PREVIEW and saved.size() == 1
			and saved[0]["template"] == "board_duo" and saved[0]["slots"] == ["sv8-4", "sv8-1"]
			and saved[0]["effects"] == [true, false] and receipt.owned_counts() == owned,
			"Save enters preview, persists ordered slots/effects and leaves owned counts unchanged."):
		return
	var frame := screen.find_child("ShowcaseBoardFrame", true, false)
	if not _check(frame.get_child_count() == 2 and frame.get_child(0) is AspectRatioContainer
			and frame.get_child(1) is AspectRatioContainer, "Both rendered slots fit the real card aspect ratio."):
		return
	var dynamic := frame.get_child(0).get_child(0) as CardPreview
	var still := frame.get_child(1).get_child(0) as Control
	if not _check(dynamic != null and dynamic.card_face != null and dynamic.card_face.get_size() == ORIGINAL_SIZE
			and dynamic.card_face.resource_path.ends_with("/hires/sv8-4.png")
			and _has_face(still, "sv8-1", ORIGINAL_SIZE),
			"Both the foil and still board slots should bind original-resolution art before rendering."):
		return
	await process_frame
	if not _check(dynamic != null and still.find_children("*", "TextureRect", true, false).size() == 1
			and absf(dynamic.size.x - dynamic.size.y * CardPreview.SLOT_ASPECT) < 1.0
			and dynamic.size.distance_to(still.size) < 1.0
			and not dynamic.get_global_rect().intersects(still.get_global_rect()),
			"Presentation draws two nonoverlapping slots with exactly one dynamic preview (%s and %s)." % [
				dynamic.get_global_rect() if dynamic != null else Rect2(), still.get_global_rect()]):
		return
	if _capture:
		await snap(viewport, "board-duo-presentation")
	viewport.size_2d_override = Vector2i(650, 1120)
	await process_frame
	await process_frame
	var compact_bounds := Rect2(Vector2.ZERO, Vector2(650, 1120))
	if not _check(compact_bounds.encloses(action(screen, "close").get_global_rect())
			and compact_bounds.encloses((screen.find_child("ShowcasePreviewEdit", true, false) as Button).get_global_rect())
			and (frame as Control).size.x < compact_bounds.size.x
			and not dynamic.get_global_rect().intersects(still.get_global_rect()),
			"A narrow, short resize retains reachable actions and scales the board without crossing slots."):
		return
	viewport.size_2d_override = Vector2i(1125, 2436)
	await process_frame
	(screen.find_child("ShowcasePreviewEdit", true, false) as Button).pressed.emit()
	press_action(screen, "cancel")
	if not _check(screen.get("_page") == Showcase.Page.PREVIEW and Workspaces.load_items(archive, "boards") == saved,
			"Cancelling the preview's Edit action restores the same saved presentation."):
		return
	press_action(screen, "close")
	if not _check(screen.get("_page") == Showcase.Page.LIST, "Closing preview returns to the saved board list."):
		return
	if not _check(_has_face(screen.find_child("ShowcaseSavedTile0", true, false), "sv8-4", THUMBNAIL_SIZE),
			"The saved board tile should use smaller card images."):
		return
	screen.call("_edit_item", 0)
	screen.call("_open_templates")
	(screen.get("_template_buttons")["board_solo"] as Button).pressed.emit()
	if not _check((screen.get("_template_warning") as Label).visible, "Reducing board slots warns before truncating."):
		return
	press_action(screen, "use_template")
	press_action(screen, "cancel")
	if not _check(Workspaces.load_items(archive, "boards") == saved, "Cancel after reducing template retains the saved duo."):
		return
	screen.call("_edit_item", 0)
	title = screen.find_child("ShowcaseTitle", true, false) as LineEdit
	title.text = "QA replaced title"
	title.text_changed.emit(title.text)
	press_action(screen, "save")
	if not _check(Workspaces.load_items(archive, "boards")[0]["title"] == "QA replaced title", "Overwrite existing board successfully."):
		return
	if not await _delete_only_target(screen, archive, "boards", shortcuts.get_child(1) as Button):
		return
	if not _check(backpack.visible and not screen.visible, "Actual board back button restores the backpack."):
		return
	(shortcuts.get_child(0) as Button).pressed.emit()
	await process_frame
	if not _check(screen.get("_kind") == "albums" and (screen.get("_items") as Array).is_empty(), "Albums remain separate."):
		return
	press_create_tile(screen)
	var empty_save := action(screen, "save")
	if not _check(empty_save != null and empty_save.disabled, "An album needs at least one card before it can be saved."):
		return
	press_action(screen, "cancel")
	if not _check(Workspaces.load_items(archive, "albums").is_empty(), "Cancelling a new empty album does not persist it."):
		return
	press_create_tile(screen)
	await process_frame
	if _capture:
		await snap(viewport, "album-editor-calibrated")
	var add_cards := screen.find_child("ShowcaseAddCards", true, false) as Button
	if not _check(add_cards != null and add_cards.get_global_rect().end.y
			< (screen.find_child("ShowcaseSlot1", true, false) as Button).get_global_rect().position.y,
			"The album add-cards control appears above the card grid."):
		return
	(screen.find_child("ShowcaseCoverTemplate", true, false) as Button).pressed.emit()
	if not _check(screen.get_node("%CoverOverlay").visible and (screen.get_node("%CoverGrid") as GridContainer).columns == 3,
			"Tapping the album cover opens the three-column template picker."):
		return
	if _capture:
		await snap(viewport, "album-covers-calibrated")
	(screen.get_node("%CoverGrid").get_child(2) as Button).pressed.emit()
	await _wait_for_close(screen.get_node("%CoverOverlay"))
	if not _check(not screen.get_node("%CoverOverlay").visible and screen.get("_draft")["template"] == "album_saffron",
			"Picking a cover design closes the sheet and edits the current draft."):
		return
	press_body_button(screen, "change_cover")
	picker = screen.get("_picker_controls")
	(picker["sv8-5"]["face"] as Button).pressed.emit()
	press_action(screen, "apply_cards")
	if not _check(_has_face(screen.find_child("ShowcaseCoverTemplate", true, false), "sv8-5", ORIGINAL_SIZE),
			"The large cover in the editor should show the selected original immediately."):
		return
	(screen.find_child("ShowcaseAddCards", true, false) as Button).pressed.emit()
	picker = screen.get("_picker_controls")
	(picker["sv8-1"]["face"] as Button).pressed.emit()
	(picker["sv8-4"]["face"] as Button).pressed.emit()
	press_action(screen, "apply_cards")
	press_body_button(screen, "move_right")
	press_action(screen, "save")
	var albums := Workspaces.load_items(archive, "albums")
	if not _check(screen.get("_page") == Showcase.Page.PREVIEW and albums.size() == 1
			and albums[0]["cover"] == "sv8-5" and albums[0]["slots"].size() == 30
			and albums[0]["slots"].slice(0, 2) == ["sv8-4", "sv8-1"] and receipt.owned_counts() == owned,
			"Album persists its cover and reordered slots independently of ownership."):
		return
	var body := screen.get_node("%Body")
	var first_album_slot := screen.find_child("ShowcaseSlot1", true, false) as Button
	if not _check(_has_face(body, "sv8-5", ORIGINAL_SIZE) and _has_face(first_album_slot, "sv8-4", THUMBNAIL_SIZE),
			"The opened album should bind its original cover while keeping each slot a thumbnail."):
		return
	first_album_slot.pressed.emit()
	var enlarged := body.get_child(0) as CardPreview
	if not _check(enlarged != null and enlarged.card_face != null and enlarged.card_face.get_size() == ORIGINAL_SIZE
			and enlarged.card_face.resource_path.ends_with("/hires/sv8-4.png"),
			"Opening an album slot should immediately use its original."):
		return
	press_action(screen, "close")
	if _capture:
		await snap(viewport, "album-presentation")
	if not await _delete_only_target(screen, archive, "albums", shortcuts.get_child(0) as Button):
		return
	# The last Back press starts visual and audio feedback on graphical builds.
	if DisplayServer.get_name() != "headless":
		await create_timer(Motion.TAP_DURATION + AudioServer.get_output_latency()).timeout
	print("Album and board verified: first-frame HD, list thumbnails, layout, picker, foil sheet, saved preview, cancel and deletion.")
	quit()


func _has_face(parent: Node, id: String, dimensions: Vector2) -> bool:
	if parent == null:
		return false
	for rect: TextureRect in parent.find_children("*", "TextureRect", true, false):
		var face := rect.texture
		if face != null and face.get_size() == dimensions and face.resource_path.get_file() == id + ".png":
			return true
	return false


func press_create_tile(screen: Showcase) -> void:
	var tile := screen.find_child("ShowcaseCreateTile", true, false) as Button
	if _check(tile != null and not tile.disabled and tile.get_index() == 0, "New item is the first grid tile."):
		tile.pressed.emit()


func _picker_footer_aligned(screen: Showcase) -> bool:
	var apply := action(screen, "apply_cards")
	var back := screen.get_node("%Back") as Button
	var scroll := screen.get_node("%Scroll") as ScrollContainer
	return back.visible and apply.get_global_rect().position.y >= scroll.get_global_rect().end.y \
		and back.get_global_rect().position.y >= apply.get_global_rect().end.y


func _wait_for_close(panel: Control) -> void:
	# The graphical runner animates dismissal. Keep the visibility assertions bounded.
	if panel.visible:
		var timeout := create_timer(0.65)
		while panel.visible and timeout.time_left > 0.0:
			await process_frame


func _delete_only_target(screen: Showcase, archive: String, kind: String, shortcut: Button) -> bool:
	press_action(screen, "close")
	(screen.get_node("%Back") as Button).pressed.emit()
	var items := Workspaces.load_items(archive, kind)
	var keeper := items[0].duplicate(true)
	keeper["id"] = Workspaces.new_id()
	keeper["title"] = "QA keep this item"
	items.append(keeper)
	if not _check(Workspaces.save_items(archive, kind, items) == OK, "Create a second saved record."):
		return false
	var path := archive.path_join(kind + ".json")
	var before := FileAccess.get_file_as_string(path)
	shortcut.pressed.emit()
	(screen.find_child("ShowcaseManageList", true, false) as Button).pressed.emit()
	(screen.find_child("ShowcaseSavedTile0", true, false) as Button).pressed.emit()
	var delete := screen.find_child("ShowcaseDelete", true, false) as Button
	var modal := screen.get_node("%ShowcaseModal") as Control
	delete.pressed.emit()
	if not _check(modal.visible and modal.get_parent() == screen and screen.find_children("*", "Window").is_empty(),
			"Deletion opens an in-viewport modal."):
		return false
	(modal.get_node("%Cancel") as Button).pressed.emit()
	await _wait_for_close(modal)
	if not _check(not modal.visible and FileAccess.get_file_as_string(path) == before
			and screen.get("_page") == Showcase.Page.EDIT, "Cancel leaves the saved bytes and current editor intact."):
		return false
	delete.pressed.emit()
	(modal.get_node("%Confirm") as Button).pressed.emit()
	await _wait_for_close(modal)
	var remaining := Workspaces.load_items(archive, kind)
	if not _check(not modal.visible and remaining.size() == 1 and remaining[0]["id"] == keeper["id"]
			and screen.get("_page") == Showcase.Page.LIST, "Confirmation deletes only the selected saved item."):
		return false
	(screen.get_node("%Back") as Button).pressed.emit()
	return true

func action(screen: Showcase, key: String) -> Button:
	var label := TextCatalog.get_ui_text(StringName("collection.showcase." + key))
	for child in screen.get_node("%Actions").get_children():
		if child is Button and child.text == label:
			return child
	return null

func press_action(screen: Showcase, key: String) -> void:
	var button := action(screen, key)
	if _check(button != null and not button.disabled, "Expected enabled showcase action " + key):
		button.pressed.emit()

func press_body_button(screen: Showcase, key: String) -> void:
	var label := TextCatalog.get_ui_text(StringName("collection.showcase." + key))
	for button: Button in screen.get_node("%Body").find_children("*", "Button", true, false):
		if button.text == label and not button.disabled:
			button.pressed.emit()
			return
	_check(false, "Expected enabled showcase button " + key)

func snap(viewport: SubViewport, name: String) -> void:
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("CCG_CAPTURE_DIR")
	if output.is_empty():
		output = preload("res://tests/tmp_paths.gd").workspace("render").path_join("card-binder-research")
	DirAccess.make_dir_recursive_absolute(output)
	var path := output.path_join(name + ".png")
	var image := viewport.get_texture().get_image()
	if image == null or image.save_png(path) != OK:
		_check(false, "Failed to capture " + name)

func _check(valid: bool, detail: String) -> bool:
	if not valid:
		push_error(detail)
		quit(1)
	return valid
