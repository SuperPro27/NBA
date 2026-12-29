extends Control

signal dismissed
signal row_requested(series_id: String, first_slot: int)

const TextCatalog := preload("res://game/core/text_catalog.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const Motion := preload("res://game/ui/components/collection_interaction.gd")
const Track := preload("res://game/ui/components/collection_progress_track.gd")
const RewardTile := preload("res://game/ui/components/collection_reward_tile.gd")
const Mission := preload("res://game/ui/components/registration_mission.gd")
const SCRIM := preload("res://assets/vfx/collection_scrim.gdshader")
const ACTION := preload("res://assets/vfx/pack_opening/home_action.gdshader")

@onready var _shade: ColorRect = %Shade
@onready var _sheet: PanelContainer = %ProgressSheet
@onready var _ribbon: Control = %AwardRibbon
@onready var _heading: Label = %AwardHeading
@onready var _title: Label = %SheetTitle
@onready var _overview: Button = %SeriesOverview
@onready var _scroll: ScrollContainer = %ProgressScroll
@onready var _items: VBoxContainer = %ProgressItems
@onready var _done: Button = %ProgressDone

var _snapshot: Dictionary = {}
var _light := true
var _reveal: Tween
var _closing := false
var _mission: Mission
var _awards: Array = []
var _backfill := false
var _showing_goals := false


func _ready() -> void:
	top_level = true
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_force_pass_scroll_events = false
	_overview.text = caption("overview")
	_done.text = caption("done")
	_bind(_overview, _show_overview)
	_done.pressed.connect(_close)
	Motion.bind_reference_press(_done)
	resized.connect(_reflow)
	_items.minimum_size_changed.connect(_reflow.call_deferred)


static func caption(key: String) -> String:
	return TextCatalog.get_ui_text(StringName("collection.progress." + key))


func present_progress(snapshot: Dictionary, series_id := "") -> void:
	_snapshot = snapshot
	var scrim := ShaderMaterial.new()
	scrim.shader = SCRIM
	scrim.set_shader_parameter(&"tint", Color("#9eb3ca", 0.46) if get_theme_color(&"font_color", &"Label").get_luminance() < 0.40 else Color("#162131",0.66))
	_shade.material = scrim
	_apply_skin()
	for series: Dictionary in _snapshot.get("series", []):
		if series.id == series_id:
			_show_series(series)
			return
	_show_overview()


func present_awards(awards: Array, backfill := false, cards: Array[String] = []) -> void:
	if awards.is_empty():
		return
	dismiss()
	_shade.material = null
	_apply_skin()
	_awards = awards.duplicate()
	_backfill = backfill
	if backfill or cards.size() != awards.size():
		_show_items()
		return
	if _mission == null:
		_mission = Mission.new()
		_mission.name = "RegistrationMission"
		add_child(_mission)
		_mission.skipped.connect(_show_items)
		_mission.details_requested.connect(_show_goals)
	var titles: Array[String] = []
	for entry: Dictionary in _awards:
		titles.append(_award_name(entry, true))
	_sheet.hide()
	_shade.color = Color("#d2e1f1") if _light else Color("#1c2c3c")
	_shade.modulate.a = 1.0
	show()
	_mission.present(titles, cards, _light)
	if DisplayServer.get_name() != "headless":
		Motion.animate_in(self, 0.19)


func _show_goals() -> void:
	_mission.dismiss()
	_showing_goals = true
	_prepare(caption("all_goals") % _awards.size(), false)
	_title.add_theme_font_size_override(&"font_size", 45)
	_done.text = caption("show_items")
	_done.custom_minimum_size = Vector2(440, 118)
	_done.size_flags_horizontal = SIZE_SHRINK_CENTER
	PackControls.pill(_done, _light, true)
	for entry: Dictionary in _awards:
		var group := _panel_content(_items, _award_color(entry))
		_add_award_status(group, entry, true)
	_open()


func _show_items() -> void:
	_showing_goals = false
	_prepare(caption("awards"), false, true)
	var panel := _box(Color("#eff5fa") if _light else Color("#263646"), Color.TRANSPARENT, 68, 0)
	panel.corner_detail = 20
	panel.shadow_color = Color("#456294",0.29)
	panel.shadow_size = 48
	panel.shadow_offset = Vector2(17, 22)
	_sheet.add_theme_stylebox_override(&"panel",panel)
	var main: Dictionary = _awards[0]
	var category := _label(caption("backfill" if _backfill else "theme"), 38)
	category.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	category.custom_minimum_size.y = 77
	category.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	category.add_theme_color_override(&"font_color", _ink())
	_items.add_child(category)
	# Thin shadow below the heading, fading out at both ends.
	var divider := TextureRect.new()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("#5b7da4",0.18), Color("#5b7da4",0.0)])
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(0.5,0.0)
	fade.fill_to = Vector2(1.0,0.0)
	divider.texture = fade
	divider.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	divider.mouse_filter = MOUSE_FILTER_IGNORE
	category.add_child(divider)
	divider.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	divider.offset_left = 108
	divider.offset_right = -108
	divider.offset_bottom = 65
	var heading := _award_name(main, true)
	if _awards.size() > 1:
		heading = caption("more_goals") % [heading, _awards.size()]
	if _backfill:
		heading = caption("backfill_message") % _awards.size()
	var goal := _label(heading, 36, true)
	goal.name = "GoalSummary"
	goal.custom_minimum_size = Vector2(0,72)
	goal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.add_theme_color_override(&"font_color", _ink())
	var groove := _box(Color("#e4edf6") if _light else Color("#1d2d3d"), Color("#ffffff",0.57), 38, 3)
	groove.border_width_top = 6
	groove.border_color = Color("#c6d6e8",0.54) if _light else Color("#152231")
	groove.border_width_bottom = 0
	groove.content_margin_left = 23
	groove.content_margin_right = 23
	goal.add_theme_stylebox_override(&"normal", groove)
	_items.add_child(goal)
	# Keep distinct cosmetics separate. Only identical stamps share a quantity.
	var rewards := {}
	for entry: Dictionary in _awards:
		var key := str(entry.reward_key) + "/" + str(entry.template_id)
		if entry.kind == "rarity":
			key += "/" + str(entry.tier)
		if not rewards.has(key):
			rewards[key] = {"entry": entry, "count": 0}
		rewards[key].count += 1
	var grid := GridContainer.new()
	grid.name = "RewardGrid"
	grid.columns = 2 if rewards.size() == 4 else mini(3, rewards.size())
	grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	grid.add_theme_constant_override(&"h_separation", 48)
	grid.add_theme_constant_override(&"v_separation", 34)
	_items.add_child(grid)
	for reward: Dictionary in rewards.values():
		var tile := RewardTile.new()
		grid.add_child(tile)
		tile.configure(reward.entry, reward.count, _light)
		tile.tooltip_text = "%s ×%d" % [_reward_name(reward.entry),reward.count]
		tile.accessibility_name = tile.tooltip_text
	_items.add_theme_constant_override(&"separation", 46)
	_open()
	_play_award()


func _ink() -> Color:
	return Color("#354258") if _light else Color("#eef5ff")


func _play_award() -> void:
	_heading.modulate.a = 1.0
	_ribbon.modulate.a = 1.0
	_ribbon.offset_transform_scale = Vector2.ONE
	if DisplayServer.get_name() == "headless":
		return
	_sheet.offset_transform_scale = Vector2.ONE * 0.80
	_sheet.modulate.a = 0.0
	_ribbon.offset_transform_scale = Vector2(0.72, 1.0)
	_ribbon.modulate.a = 0.0
	_heading.modulate.a = 0.0
	_reveal = create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_reveal.tween_property(_sheet, ^"offset_transform_scale", Vector2.ONE, 0.15)
	_reveal.tween_property(_sheet, ^"modulate:a", 1.0, 0.12)
	_reveal.tween_property(_ribbon, ^"modulate:a", 1.0, 0.034).set_delay(0.17)
	_reveal.tween_property(_ribbon, ^"offset_transform_scale", Vector2.ONE, 0.13) \
		.set_trans(Tween.TRANS_BACK).set_delay(0.17)
	_reveal.tween_property(_heading, ^"modulate:a", 1.0, 0.117).set_delay(0.316)


func dismiss() -> void:
	Motion.cancel_overlay_motion(self)
	modulate.a = 1.0
	if _mission != null:
		_mission.dismiss()
	_showing_goals = false
	_awards.clear()
	_closing = false
	if _reveal != null:
		_reveal.kill()
		_reveal = null
	hide()


func _show_overview() -> void:
	_prepare(caption("title"), false)
	var totals: Array = _snapshot.get("milestones", [])
	if not totals.is_empty():
		var lifetime := _panel_content(_items, _teal(), true)
		var number := int(_snapshot.get("total", 0))
		lifetime.add_child(_label(caption("lifetime") % number, 45))
		_add_track(lifetime, number, totals)
		for entry: Dictionary in totals:
			_add_award_status(lifetime, entry)
	var heading := caption("catalog_count")
	_items.add_child(_label(heading % [int(_snapshot.get("registered", 0)), int(_snapshot.get("catalog_size", 0))], 36))
	for series: Dictionary in _snapshot.get("series", []):
		var section := _panel_content(_items, _teal())
		var series_button := _button("%s   %d/%d   ›" % [_series_name(series), series.current, series.target])
		section.add_child(series_button)
		_bind(series_button, _show_series.bind(series))
		_add_track(section, int(series.current), series.milestones)
	_open()


func _show_series(series: Dictionary) -> void:
	_prepare(_series_name(series), true)
	var section := _panel_content(_items, _teal(), true)
	section.add_child(_label(caption("series_count") % [series.current, series.target], 43))
	_add_track(section, int(series.current), series.milestones)
	for entry: Dictionary in series.milestones:
		_add_award_status(section, entry)
	_add_series_group(caption("rows"), series.rows, true)
	_add_series_group(caption("rarities"), series.rarities, false)
	_open()


func _add_series_group(title: String, entries: Array, rows: bool) -> void:
	var earned := 0
	for entry: Dictionary in entries:
		earned += int(entry.earned)
	var group := _panel_content(_items, _teal())
	group.add_child(_label("%s   %d/%d" % [title, earned, entries.size()], 39))
	for entry: Dictionary in entries:
		_add_award_status(group, entry)
		if rows:
			var status := group.get_child(-1) as HBoxContainer
			var locate := _button(caption("locate"))
			locate.custom_minimum_size = Vector2(119, 63)
			locate.add_theme_font_size_override(&"font_size", 28)
			locate.accessibility_name = "%s %s" % [caption("locate"), _award_name(entry)]
			status.add_child(locate)
			_bind(locate, _locate.bind(str(entry.series_id), int(entry.first_slot)))


func _add_award_status(parent: VBoxContainer, entry: Dictionary, include_series := false) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 14)
	parent.add_child(line)
	var title := _label("%s · %s" % [_award_name(entry, include_series), _reward_name(entry)], 31, true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(title)
	var attained := bool(entry.earned)
	var status := "✓  " + caption("earned") if attained else "%d/%d" % [int(entry.current), int(entry.target)]
	if attained and entry.kind in ["row", "rarity"]:
		status = "%s  %d/%d" % [status, entry.target, entry.target]
	var mark := _label(status, 28)
	mark.add_theme_color_override(&"font_color", _accent_ink(_award_color(entry)) if attained else _quiet_ink())
	line.add_child(mark)


func _add_track(parent: Control, count: int, milestones: Array) -> void:
	var track := Track.new()
	parent.add_child(track)
	track.configure(count, milestones)


func _award_name(entry: Dictionary, include_series := false) -> String:
	var kind := str(entry.kind)
	var name: String
	match kind:
		"row":
			name = caption("row_name") % [entry.first_slot, entry.last_slot]
		"rarity":
			name = TextCatalog.get_ui_text(Booster.TIER_TEXT_KEYS[int(entry.tier)])
		"complete":
			name = caption("complete")
		"total":
			name = caption("total_name") % int(entry.target)
		_:
			name = caption("stage_name") % int(entry.target)
	if include_series and not str(entry.series_title_key).is_empty():
		name = "%s · %s" % [TextCatalog.get_ui_text(StringName(entry.series_title_key)), name]
	return name


func _reward_name(entry: Dictionary) -> String:
	return TextCatalog.get_ui_text(StringName(entry.reward_key))


func _series_name(series: Dictionary) -> String:
	return TextCatalog.get_ui_text(StringName(series.title_key))


func _award_color(entry: Dictionary) -> Color:
	match str(entry.kind):
		"rarity":
			return Booster.TIER_COLORS[int(entry.tier)]
		"complete", "total":
			return Color("#e6b957")
	return _teal()


func _teal() -> Color:
	return Color("#55aeb5")


func _quiet_ink() -> Color:
	return Color("#536c76") if _light else Color("#b5c7d4")


func _accent_ink(accent: Color) -> Color:
	return accent.lerp(Color("#0c2c34"), 0.57) if _light else accent.lerp(Color.WHITE, 0.27)


func _apply_skin() -> void:
	_light = get_theme_color(&"font_color", &"Label").get_luminance() < 0.40
	var surface := _box(Color("#eef5fb") if _light else Color("#263440"), Color.TRANSPARENT, 58, 0)
	surface.shadow_color = Color("#456294", 0.29)
	surface.shadow_size = 36
	surface.shadow_offset.y = 12
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override(&"font_color", _ink())
	_title.add_theme_font_override(&"font", get_theme_font(&"font", &"PageTitle"))
	PackControls.pill(_overview, _light)
	_sheet.add_theme_stylebox_override(&"panel", surface)
	_shade.color = Color(0.10, 0.22, 0.27, 0.36) if _light else Color(0.03, 0.07, 0.11, 0.58)


func _box(fill: Color, border: Color, radius: int, stroke: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_corner_radius_all(radius)
	style.set_border_width_all(stroke)
	return style


func _panel_content(parent: Control, accent: Color, hero := false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var background := Color("#e4edf6") if _light else Color("#1c2d3b")
	var mix := 0.085 if hero else 0.025
	var style := _box(background.lerp(accent, mix), Color("#ffffff", 0.18), 32, 2)
	style.shadow_size = 8
	style.shadow_offset = Vector2(-3, -3)
	style.shadow_color = Color("#5576a1", 0.09)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 24 if hero else 17)
	panel.add_theme_stylebox_override(&"panel", style)
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 7)
	panel.add_child(content)
	return content


func _label(value: String, font_size: int, wrap := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override(&"font_size", font_size)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	PackControls.pill(button, _light)
	button.custom_minimum_size.y = 88
	button.add_theme_font_size_override(&"font_size", 36)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return button


func _bind(button: Button, action: Callable) -> void:
	button.pressed.connect(action)
	Motion.bind_press(button)


func _prepare(title: String, series_view: bool, awards := false) -> void:
	if _reveal != null:
		_reveal.kill()
		_reveal = null
	_closing = false
	_sheet.show()
	_sheet.modulate.a = 1.0
	_done.text = caption("ok" if awards else "done")
	_items.add_theme_constant_override(&"separation", 16)
	$ProgressSheet/Insets.add_theme_constant_override(&"margin_top", 23 if awards else 31)
	$ProgressSheet/Insets.add_theme_constant_override(&"margin_bottom", 48 if awards else 32)
	_sheet.clip_contents = false
	_sheet.offset_transform_scale = Vector2.ONE
	_shade.modulate.a = 1.0
	_title.get_parent().visible = not awards
	_items.alignment = BoxContainer.ALIGNMENT_CENTER if awards else BoxContainer.ALIGNMENT_BEGIN
	_items.size_flags_vertical = SIZE_EXPAND_FILL if awards else SIZE_FILL
	if awards:
		for item: Control in [_sheet, _ribbon]:
			item.offset_transform_enabled = true
			item.offset_transform_visual_only = true
			item.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
		_shade.color = Color("#d2e3f3") if _light else Color("#1c2c3c")
		_heading.text = title
		_done.custom_minimum_size = Vector2(442, 128)
		_done.size_flags_horizontal = SIZE_SHRINK_CENTER
		PackControls.pill(_done, _light, true)
		_done.add_theme_font_size_override(&"font_size", 45)
		var action := ShaderMaterial.new()
		action.shader = ACTION
		action.set_shader_parameter(&"item_confirmation", true)
		action.set_shader_parameter(&"dark_theme", not _light)
		_done.material = action
		for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			var surface := _done.get_theme_stylebox(state) as StyleBoxFlat
			surface.set_border_width_all(0)
			surface.shadow_offset = Vector2(0, 13)
			surface.shadow_size = 36 if state in [&"normal", &"hover"] else 0
			surface.corner_detail = 22
			_done.add_theme_color_override(&"font_color" if state == &"normal" else StringName("font_%s_color" % state),Color.WHITE)
	else:
		_done.material = null
		_done.add_theme_font_size_override(&"font_size", 42)
		_done.custom_minimum_size = Vector2(440, 118)
		_done.size_flags_horizontal = SIZE_SHRINK_CENTER
		PackControls.pill(_done, _light)
	_ribbon.visible = awards
	_title.add_theme_font_size_override(&"font_size", 52)
	_title.text = title
	_overview.visible = series_view
	for child in _items.get_children():
		_items.remove_child(child)
		child.queue_free()


func _open() -> void:
	show()
	_reflow()
	_scroll.set_deferred(&"scroll_vertical", 0)
	_done.grab_focus()


func _reflow() -> void:
	if not visible or not _sheet.visible or size.x <= 0.0 or size.y <= 0.0:
		return
	var safe := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var rect := Rect2(DisplayServer.get_display_safe_area())
		var clipped := safe.intersection(get_screen_transform().affine_inverse() * rect)
		if clipped.has_area():
			safe = clipped
	var width := minf(1028.0 if _ribbon.visible else 984.0, maxf(1.0, safe.size.x - 64.0))
	var height := _sheet.get_combined_minimum_size().y + _items.get_combined_minimum_size().y + 7.0
	if _ribbon.visible:
		height = maxf(height + 96.0, width)
	_sheet.size = Vector2(width, minf(height, maxf(1.0, safe.size.y - 88.0)))
	_sheet.position = (safe.get_center() - _sheet.size * 0.5).round()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if _closing or not visible:
		return
	if _mission != null and _mission.visible:
		_mission.dismiss()
		_show_items()
		return
	if _showing_goals:
		_show_items()
		return
	if _ribbon.visible and DisplayServer.get_name() != "headless":
		_closing = true
		if _reveal != null:
			_reveal.kill()
		_reveal = create_tween()
		_reveal.tween_interval(0.067)
		_reveal.tween_property(_sheet, ^"offset_transform_scale", Vector2.ONE * 0.90, 0.067) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_reveal.parallel().tween_property(_sheet, ^"modulate:a", 0.0, 0.067)
		_reveal.parallel().tween_property(_shade, ^"modulate:a", 0.0, 0.067)
		_reveal.finished.connect(_finish_close)
		return
	_finish_close()


func _finish_close() -> void:
	dismiss()
	dismissed.emit()


func _locate(series_id: String, first_slot: int) -> void:
	_close()
	row_requested.emit(series_id, first_slot)
