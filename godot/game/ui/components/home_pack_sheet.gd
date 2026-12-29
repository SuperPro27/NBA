extends Control
## Home overlays are read-only. Opening packs and navigating stay with the home screen.

signal action_requested(action: String)
signal dismissed

const TextCatalog := preload("res://game/core/text_catalog.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const Store := preload("res://game/cards/openpack_collection_store.gd")
const ProgressTrack := preload("res://game/ui/components/collection_progress_track.gd")
const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const PACK := preload("res://assets/ui/openpack/pack.webp")
const SCRIM := preload("res://assets/vfx/collection_scrim.gdshader")
const ACTION_SHADER := preload("res://assets/vfx/pack_opening/home_action.gdshader")
const TITLES := {
	"odds": &"main.home.odds", "help": &"main.home.help",
	"packs": &"main.home.packs", "progress": &"collection.progress.title",
}

var _scrim := ColorRect.new()
var _panel := PanelContainer.new()
var _title := Label.new()
var _scroll := ScrollContainer.new()
var _body := VBoxContainer.new()
var _details := VBoxContainer.new()
var _progress := VBoxContainer.new()
var _catalog := Label.new()
var _lifetime := Label.new()
var _track := ProgressTrack.new()
var _goals := VBoxContainer.new()
var _actions := HBoxContainer.new()
var _back := Button.new()
var _return_focus: Control
var _light := true
var _closing := false
var _kind := ""


func _init() -> void:
	top_level = true
	hide()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var blur := ShaderMaterial.new()
	blur.shader = SCRIM
	_scrim.material = blur
	_scrim.gui_input.connect(_on_scrim_input)
	add_child(_scrim)
	_scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_panel)
	_panel.mouse_filter = MOUSE_FILTER_STOP
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override(&"separation", 38)
	_panel.add_child(layout)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override(&"font", get_theme_font(&"font", &"PageTitle"))
	_title.add_theme_font_size_override(&"font_size", 52)
	layout.add_child(_title)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.scroll_deadzone = 12
	layout.add_child(_scroll)
	_body.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_body.add_child(_details)
	_body.add_child(_progress)
	# find_child() in the main scene follows the owned branch to both counters.
	for branch in [_panel, layout, _scroll, _body, _progress]:
		branch.owner = self
	_details.add_theme_constant_override(&"separation", 24)
	_progress.add_theme_constant_override(&"separation", 32)
	_goals.add_theme_constant_override(&"separation", 20)
	_setup_counter(_catalog, "HomeCatalog")
	_setup_counter(_lifetime, "HomeLifetime")
	_progress.add_child(_track)
	_progress.add_child(_goals)
	_actions.add_theme_constant_override(&"separation", 26)
	layout.add_child(_actions)
	_back.name = "Back"
	_back.custom_minimum_size = Vector2(126, 126)
	_back.size_flags_horizontal = SIZE_SHRINK_CENTER
	_back.icon = PackControls.FACE.get_icon(&"back", &"PickerIconButton")
	_back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_back.accessibility_name = TextCatalog.get_ui_text(&"openpack.back")
	_back.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	layout.add_child(_back)
	Interaction.bind_reference_press(_back)
	_back.pressed.connect(_request.bind(""))
	resized.connect(_reflow)
	_body.minimum_size_changed.connect(_reflow)
	_panel.minimum_size_changed.connect(_reflow)
	set_process_input(false)


func _setup_counter(label: Label, node_name: String) -> void:
	label.name = node_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress.add_child(label)
	label.owner = self
	label.unique_name_in_owner = true


func present(kind: String, series: String, progress: Dictionary, pending: bool, light: bool) -> void:
	if not TITLES.has(kind):
		return
	if not visible:
		_return_focus = get_viewport().gui_get_focus_owner()
	Interaction.cancel_overlay_motion(_panel)
	_closing = false
	_kind = kind
	_light = light
	_panel.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED
	_panel.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
	_clear(_details)
	_clear(_actions)
	_title.text = TextCatalog.get_ui_text(TITLES[kind])
	_title.add_theme_color_override(&"font_color", _ink())
	_panel.add_theme_stylebox_override(&"panel", _surface(true))
	var tint := Color("#b5d7ef", 0.46) if light else Color("#101a28", 0.62)
	(_scrim.material as ShaderMaterial).set_shader_parameter(&"tint", tint)
	PackControls.circle(_back, light)
	_details.visible = kind != "progress"
	_progress.visible = kind == "progress"
	match kind:
		"odds":
			_build_odds(series)
		"help":
			_build_help()
		"packs":
			_build_packs(series, pending)
		"progress":
			_action("gallery", TextCatalog.get_ui_text(&"main.home.to_gallery"))
	update_progress(progress)
	_actions.visible = _actions.get_child_count() > 0
	_link_focus()
	show()
	move_to_front()
	set_process_input(true)
	_scroll.scroll_vertical = 0
	_reflow()
	_back.grab_focus()
	Interaction.animate_reference_overlay(_panel, _scrim, true, 0.0)


func update_progress(progress: Dictionary) -> void:
	var total := int(progress.get("total", 0))
	_catalog.text = TextCatalog.get_ui_text(&"collection.progress.catalog_count") % [
		int(progress.get("registered", 0)), int(progress.get("catalog_size", 0))]
	_lifetime.text = TextCatalog.get_ui_text(&"collection.progress.lifetime") % total
	if _kind == "packs":
		(_details.get_node("Registered") as Label).text = _catalog.text
	if _kind != "progress":
		return
	_catalog.add_theme_color_override(&"font_color", _accent())
	_lifetime.add_theme_color_override(&"font_color", _ink())
	var milestones: Array = progress.get("milestones", [])
	_track.visible = not milestones.is_empty()
	_track.configure(total, milestones)
	_clear(_goals)
	for goal: Dictionary in milestones:
		var card := _card(_goals)
		var target := int(goal.target)
		var earned := bool(goal.get("earned", total >= target))
		var state := TextCatalog.get_ui_text(&"collection.progress.earned") if earned else "%d / %d" % [total, target]
		_row(card, TextCatalog.get_ui_text(&"collection.progress.total_name") % target, state)
		var reward := StringName(goal.get("reward_key", ""))
		if not reward.is_empty():
			_label(card, TextCatalog.get_ui_text(reward), 34)


func _build_packs(series: String, pending: bool) -> void:
	var cover := TextureRect.new()
	cover.texture = PACK
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cover.custom_minimum_size.y = 652
	cover.mouse_filter = MOUSE_FILTER_IGNORE
	_details.add_child(cover)
	_label(_details, series, 48, true)
	_label(_details, "", 38, true).name = "Registered"
	if pending:
		_action("single", TextCatalog.get_ui_text(&"main.home.resume"))
	else:
		_action("three", TextCatalog.get_ui_text(&"main.home.open_quantity") % Store.BATCH_PACK_COUNT)
		_action("single", TextCatalog.get_ui_text(&"main.home.open_pack"))


func _build_help() -> void:
	var steps := [&"main.home.help_pick", &"openpack.tear_guide",
		&"main.home.help_reveal", &"main.home.help_register"]
	for i in steps.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 28)
		_card(_details).add_child(row)
		var number := _label(row, "%02d" % (i + 1), 44)
		number.autowrap_mode = TextServer.AUTOWRAP_OFF
		number.add_theme_color_override(&"font_color", _accent())
		_label(row, TextCatalog.get_ui_text(steps[i]), 38).size_flags_horizontal = SIZE_EXPAND_FILL


# These are per-draw pool shares, before build_booster sorts the result by tier.
static func _draw_groups() -> Array[Dictionary]:
	var pool := Booster.collection_cards()
	if pool.is_empty():
		return []
	var low: Array[Dictionary] = []
	var mid: Array[Dictionary] = []
	var high: Array[Dictionary] = []
	for card in pool:
		var tier := Booster.tier_of(card)
		if tier <= 1:
			low.append(card)
		elif tier <= 3:
			mid.append(card)
		else:
			high.append(card)
	if low.is_empty():
		low = pool
	if mid.is_empty():
		mid = low
	if high.is_empty():
		high = mid
	return [
		{"cards": low, "draws": mini(Booster.PACK_SIZE - 2, low.size())},
		{"cards": mid, "draws": 1}, {"cards": high, "draws": 1},
	]


func _build_odds(series: String) -> void:
	_label(_details, series, 44, true)
	_label(_details, TextCatalog.get_ui_text(&"main.home.odds_rule"), 34)
	var groups := _draw_groups()
	for i in groups.size():
		var cards: Array = groups[i].cards
		var counts: Dictionary[int, int] = {}
		for card: Dictionary in cards:
			var tier := Booster.tier_of(card)
			counts[tier] = counts.get(tier, 0) + 1
		var box := _card(_details)
		var title := TextCatalog.get_ui_text(&"main.home.odds_group") % [i + 1, groups[i].draws]
		_label(box, title, 38).add_theme_color_override(&"font_color", _accent())
		for tier in Booster.TIER_TEXT_KEYS.size():
			if counts.has(tier):
				var rate := 100.0 * counts[tier] / cards.size()
				_row(box, TextCatalog.get_ui_text(Booster.TIER_TEXT_KEYS[tier]),
					TextCatalog.get_ui_text(&"main.home.odds_rate") % [counts[tier], rate])


func _row(parent: Control, caption: String, value: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 20)
	parent.add_child(line)
	_label(line, caption, 36).size_flags_horizontal = SIZE_EXPAND_FILL
	var amount := _label(line, value, 36)
	amount.autowrap_mode = TextServer.AUTOWRAP_OFF
	amount.add_theme_color_override(&"font_color", _accent())


func _action(action: String, caption: String) -> void:
	var button := Button.new()
	button.name = action.capitalize()
	button.text = caption
	button.custom_minimum_size.y = 126
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_actions.add_child(button)
	PackControls.pill(button, _light, true)
	var finish := ShaderMaterial.new()
	finish.shader = ACTION_SHADER
	finish.set_shader_parameter(&"dark_theme", not _light)
	button.material = finish
	for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	Interaction.bind_reference_press(button)
	button.pressed.connect(_request.bind(action))


func _link_focus() -> void:
	var buttons: Array[Button] = [_back]
	for button: Button in _actions.get_children():
		buttons.append(button)
	for i in buttons.size():
		var current := buttons[i]
		var previous := current.get_path_to(buttons[i - 1])
		var next := current.get_path_to(buttons[(i + 1) % buttons.size()])
		current.focus_previous = previous
		current.focus_next = next
		current.focus_neighbor_left = previous
		current.focus_neighbor_right = next
		current.focus_neighbor_top = previous
		current.focus_neighbor_bottom = next


func _label(parent: Control, caption: String, font_size: int, centered := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", _ink())
	parent.add_child(label)
	return label


func _card(parent: Control) -> VBoxContainer:
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override(&"panel", _surface(false))
	parent.add_child(tile)
	var items := VBoxContainer.new()
	items.add_theme_constant_override(&"separation", 14)
	tile.add_child(items)
	return items


func _surface(outer: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(64 if outer else 32)
	style.corner_detail = 16
	style.set_border_width_all(2)
	style.border_color = Color("#ffffff", 0.70 if _light else 0.12)
	style.bg_color = Color("#edf5fc", 0.98) if _light else Color("#263747", 0.99)
	var margin := 52.0 if outer else 30.0
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	style.content_margin_left = margin
	style.content_margin_right = margin
	if outer:
		style.shadow_size = 36
		style.shadow_color = Color("#345784", 0.26) if _light else Color(0, 0, 0, 0.32)
	else:
		style.bg_color = Color("#f6fbff") if _light else Color("#364959")
	return style


func _ink() -> Color:
	return Color("#354961") if _light else Color("#edf8ff")


func _accent() -> Color:
	return Color("#237d86") if _light else Color("#88d5d9")


func _reflow() -> void:
	if not visible or size.x <= 0.0 or size.y <= 0.0:
		return
	var area := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		if safe.has_area():
			var local := get_screen_transform().affine_inverse() * Rect2(safe)
			var clipped := area.intersection(local)
			if clipped.has_area():
				area = clipped
	var ratio := minf(1.0, minf(area.size.x / 1125.0, area.size.y / 1240.0))
	var desired := _panel.get_combined_minimum_size().y + _body.get_combined_minimum_size().y
	_panel.scale = Vector2.ONE * ratio
	_panel.size = Vector2(1036, minf(desired, area.size.y / ratio - 120.0))
	_panel.position = (area.end - Vector2((area.size.x + _panel.size.x * ratio) * 0.5,
		(_panel.size.y + 44.0) * ratio)).round()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventWithModifiers and event.ctrl_pressed:
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.keycode == KEY_CTRL:
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_request("")
	elif _closing:
		get_viewport().set_input_as_handled()


func _on_scrim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if not _panel.get_global_rect().has_point(event.global_position):
			_request("")


func _request(action: String) -> void:
	if _closing or not visible:
		return
	_closing = true
	_panel.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	_panel.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	Interaction.animate_reference_overlay_exit(_panel, _scrim, _finish.bind(action))


func _finish(action: String) -> void:
	dismiss()
	if not action.is_empty():
		action_requested.emit(action)


func dismiss() -> void:
	if not visible:
		return
	Interaction.cancel_overlay_motion(_panel)
	hide()
	set_process_input(false)
	_closing = false
	_kind = ""
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null
	dismissed.emit()


func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
