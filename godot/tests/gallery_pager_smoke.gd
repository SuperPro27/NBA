extends SceneTree
var failures := 0


func _initialize() -> void:
	await process_frame
	var page = preload("res://game/ui/screens/collection_backpack_screen.tscn").instantiate()
	root.add_child(page)
	page.open(preload("res://tests/tmp_paths.gd").workspace().path_join("pager-empty"))
	page.get_node("%CatalogMode").button_pressed = true
	await create_timer(0.32).timeout
	await _edge_reveal(page)
	await _exercise(page)
	page.free()
	await process_frame
	print("Gallery pager failures: ", failures)
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _edge_point(page: Control) -> Vector2:
	var scroll: Control = page.get_node("%BackpackScroll")
	var rect := scroll.get_global_rect()
	return Vector2(rect.end.x + 45.0, rect.get_center().y)


func _edge_reveal(page: Control) -> void:
	var pager: Control = page.get_node("%JumpControls")
	var scroll: ScrollContainer = page.get_node("%BackpackScroll")
	var center := scroll.get_global_rect().get_center()
	var edge := _edge_point(page)
	_motion(center, false)
	await create_timer(1.26).timeout
	_check(pager.modulate.a == 0.0, "Initially hidden away from right edge")
	_motion(edge, false)
	await process_frame
	_check(pager.modulate.a > 0.99, "Hover reveals a hidden pager without scrolling")
	await create_timer(1.26).timeout
	_check(pager.modulate.a > 0.99, "Stationary hover keeps pager visible")
	_motion(center, false)
	await create_timer(1.26).timeout
	_check(pager.modulate.a == 0.0, "Leaving the edge fades the pager")
	var start: Vector2 = pager.get_child(1).get_global_rect().get_center()
	_touch(start, true)
	await process_frame
	await process_frame
	_check(pager.modulate.a > 0.99, "First contact reveals hidden pager")
	await create_timer(1.26).timeout
	_check(pager.modulate.a > 0.99, "Held touch keeps pager visible")
	_touch(start, false)
	await create_timer(1.26).timeout
	_check(scroll.scroll_vertical == 0 and pager.modulate.a == 0.0, "Revealing the pager does not page")
	_touch(edge, true)
	await process_frame
	await process_frame
	_check(pager.modulate.a > 0.99, "Touch in the gutter reveals the pager away from its thumb")
	_touch(edge, false, true)
	await create_timer(1.26).timeout
	_check(pager.modulate.a == 0.0, "Canceled touch releases the edge")
	page.get_node("%BackpackHelp").pressed.emit()
	_motion(edge, false)
	await process_frame
	_check(pager.modulate.a == 0.0, "No hover through help overlay")
	page._close_modal()
	await create_timer(0.3).timeout


func _exercise(page: Control) -> void:
	var scroll: ScrollContainer = page.get_node("%BackpackScroll")
	var bar := scroll.get_v_scroll_bar()
	var pager: Control = page.get_node("%JumpControls")
	bar.value = 0.32 * (bar.max_value - bar.page)
	await create_timer(0.15).timeout
	_check(pager.is_visible_in_tree() and pager.modulate.a > 0.9, "Visible drag target")
	var start: Vector2 = pager.get_child(1).get_global_rect().get_center()
	var delta := Vector2(-170, 370)
	_mouse(start, true)
	await create_timer(1.24).timeout
	_check(pager.modulate.a > 0.9, "Held thumb stays visible")
	_motion(start + delta)
	await process_frame
	await process_frame
	var moved := bar.value / (bar.max_value - bar.page)
	_check(moved > 0.4 and absf(pager.get_child(1).get_global_rect().get_center().y - start.y - delta.y) < 3,
			"Grab position follows pointer off the edge")
	_motion(start + Vector2(0, 110))
	await process_frame
	await process_frame
	var released := bar.value
	var reversed := bar.value / (bar.max_value - bar.page)
	_check(reversed < moved and reversed > 0.33, "Reverse while held")
	_mouse(start + Vector2(0, 110), false)
	await create_timer(0.31).timeout
	_check(absf(bar.value - released) < 2 and not page.get_node("%BackpackModal").visible,
			"Release on moving arrow does not page or open a card")
	bar.value = 0.48 * (bar.max_value - bar.page)
	await create_timer(0.08).timeout
	start = pager.get_child(0).get_global_rect().get_center()
	_touch(start, true)
	_drag(start + Vector2(0, 3000))
	await create_timer(0.08).timeout
	_check(absf(bar.value - (bar.max_value - bar.page)) < 2, "Touch clamps to bottom")
	_touch(pager.get_global_rect().get_center(), true, false, 2)
	_drag(start, 2)
	_touch(start, false, false, 2)
	_check(absf(bar.value - (bar.max_value - bar.page)) < 2, "Second finger cannot take over")
	_drag(start - Vector2(0, 3000))
	await create_timer(0.08).timeout
	_check(bar.ratio < 0.001, "Touch clamps to top")
	_touch(start, false, true)
	bar.value = 0.45 * (bar.max_value - bar.page)
	await create_timer(0.10).timeout
	var down := minf(bar.max_value - bar.page, bar.value + roundf(scroll.size.y * 0.82))
	start = pager.get_child(1).get_global_rect().get_center()
	_mouse(start, true)
	_mouse(start, false)
	await create_timer(0.32).timeout
	_check(absf(bar.value - down) < 2, "Click pages down once")
	var up := maxf(0, down - roundf(scroll.size.y * 0.82))
	start = pager.get_child(0).get_global_rect().get_center()
	_touch(start, true)
	_touch(start, false)
	await create_timer(0.32).timeout
	_check(absf(bar.value - up) < 2, "Tap pages up once after cancel")
	scroll.scroll_vertical = 0
	await create_timer(0.12).timeout
	start = pager.get_child(1).get_global_rect().get_center()
	_mouse(start, true)
	_motion(start + Vector2(0, 320))
	await create_timer(0.12).timeout
	_check(absf(pager.get_child(1).get_global_rect().get_center().y - start.y - 320) < 3,
			"Folding header does not pull thumb away from pointer")
	_mouse(start + Vector2(0, 320), false)


func _mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)


func _motion(at: Vector2, held := true) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)


func _touch(at: Vector2, down: bool, canceled := false, finger := 1) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	event.canceled = canceled
	root.push_input(event, true)


func _drag(at: Vector2, finger := 1) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at
	root.push_input(event, true)
