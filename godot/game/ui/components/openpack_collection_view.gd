extends Control

signal registration_finished
signal continue_requested
signal registration_catalog_shown
signal completion_started(kind: String, ids: Array, label: String)

enum State { BROWSING, TRANSFERRING, WAITING_FOR_SWIPE, REGISTERING, SHOWING_REGISTRATION_TOTAL, COMPLETE, SHOWING_REWARDS, CELEBRATING, RETRY_CONFIRMATION }
enum CatalogGroup { STANDARD, SPECIAL, GOLD }

const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const Catalog := preload("res://game/cards/collection_catalog.gd")
const Completions := preload("res://game/cards/registration_completions.gd")
const GroupCue := preload("res://game/ui/components/registration_group_cue.gd")
const Celebration := preload("res://game/ui/components/registration_celebration.gd")
const RegistrationTotal := preload("res://game/ui/components/registration_total.gd")
const CardArtwork := preload("res://game/cards/openpack_card_artwork.gd")
const CardPreview := preload("res://game/cards/card_preview.gd")
const CardStyle := preload("res://game/ui/components/openpack_card_style.gd")
const Inspection := preload("res://game/ui/components/openpack_card_inspection.gd")
const RegistrationPreview := preload("res://game/ui/components/openpack_registration_preview.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const ProgressPanel := preload("res://game/ui/components/collection_progress_panel.gd")
const ProgressTrack := preload("res://game/ui/components/collection_progress_track.gd")
const CARD_BACK := preload("res://assets/cards/backs/openpack.jpg")
const SLOT_RECESS_SHADER := preload("res://assets/vfx/pack_opening/openpack_album_slot.gdshader")
const CARD_ASPECT := 63.0 / 88.0
const NO_POINTER := -2
const MOUSE_POINTER := -1
const TRANSFER_DELAY := 0.26
const TRANSFER_STAGGER := 0.13
const TRANSFER_DURATION := 0.67
const SLOT_SETTLE_SECONDS := 0.16
const SLOT_ENTRY_SECONDS := 0.14
const SLOT_GLINT_SECONDS := 0.28
const SLOT_REST_SECONDS := 0.035

@onready var _catalog: VBoxContainer = %Catalog
@onready var _series_header: VBoxContainer = %SeriesHeader
@onready var _series_stats: HBoxContainer = %SeriesStats
@onready var _scroll: ScrollContainer = %Cards
@onready var _grid: GridContainer = %Slots
@onready var _progress: Label = %Progress
@onready var _done: Button = %Done
@onready var _continue_glow: Panel = %ContinueGlow
@onready var _welcome: Control = %Registration
@onready var _prompt: PanelContainer = %RegistrationPrompt
@onready var _featured: RegistrationPreview = %RegistrationCard
@onready var _incoming: TextureRect = %IncomingCard
@onready var _slot_glint: ColorRect = %SlotGlint
@onready var _transfer: Control = %Transfer
@onready var _transfer_cards: Control = %TransferCards
@onready var _destination: PanelContainer = %AlbumDestination
@onready var _lifetime: PanelContainer = %LifetimeReadout
@onready var _lifetime_track: ProgressTrack = %LifetimeMilestones
@onready var _rewards: ProgressPanel = %RegistrationRewards
@onready var _registration_total: RegistrationTotal = %RegistrationTotal
@onready var _registration_total_progress: ProgressBar = %RegistrationTotalProgress
@onready var _skip: Button = %RegistrationSkip
@onready var _detail: ColorRect = %CardDetail
@onready var _enlarged_card: CardPreview = %EnlargedCard

var _state := State.BROWSING
var _slots: Dictionary[String, Button] = {}
var _card_data: Dictionary[String, Dictionary] = {}
var _textures: Dictionary[String, Texture2D] = {}
var _counts: Dictionary = {}
var _final_counts: Dictionary = {}
var _pending: Array[String] = []
var _next := 0
var _registered_before := 0
var _lifetime_before := 0
var _lifetime_after := 0
var _milestones: Array = []
var _awards: Array = []
var _award_cards: Array[String] = []
var _completions := Completions.new()
var _cue := GroupCue.new()
var _celebration := Celebration.new()
var _standard_total := 0
var _pointer := NO_POINTER
var _press := Vector2.ZERO
var _dragging_horizontally := false
var _started_swipe := false
var _featured_rest := Vector2.ZERO
var _transition: Tween
var transfer_icons: Array[Texture2D] = []
var _swipe_cue := Line2D.new()
var _cue_motion: Tween
var _skip_rest := 0.0
var _detail_source: Button
var _card_artwork: CardArtwork
var _light_theme := false
var _prompt_surface: StyleBoxFlat
var _slot_surface := StyleBoxFlat.new()
var _slot_highlight := StyleBoxFlat.new()
var _empty_slot := StyleBoxEmpty.new()
var _slot_recess := ShaderMaterial.new()
var _glow_surface := StyleBoxFlat.new()
var _continue_surface := StyleBoxFlat.new()
var _continue_hover := StyleBoxFlat.new()
var _continue_pressed := StyleBoxFlat.new()
var _continue_focus := StyleBoxFlat.new()


func _ready() -> void:
	%Title.text = TextCatalog.get_ui_text(&"openpack.album.title")
	_series_header.accessibility_name = %Title.text
	_set_stat_label(_progress, &"openpack.album.standard_cards")
	_set_stat_label(%SpecialCount, &"openpack.album.special_cards")
	_set_stat_label(%GoldCount, &"openpack.album.gold_cards")
	%Instruction.text = TextCatalog.get_ui_text(&"openpack.album.prompt")
	%LifetimeTitle.text = TextCatalog.get_ui_text(&"openpack.album.lifetime")
	%RegistrationTotalTitle.text = TextCatalog.get_ui_text(&"openpack.album.registration_total")
	_registration_total_progress.accessibility_name = %RegistrationTotalTitle.text
	_done.text = TextCatalog.get_ui_text(&"openpack.album.continue")
	_skip.tooltip_text = TextCatalog.get_ui_text(&"openpack.skip")
	_skip.accessibility_name = _skip.tooltip_text
	_skip.icon = PackControls.skip_icon()
	_skip_rest = _skip.offset_bottom
	_transfer.draw.connect(_draw_transfer_bar)
	_destination.offset_transform_enabled = true
	_destination.offset_transform_visual_only = true
	_destination.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_swipe_cue.points = PackedVector2Array([Vector2(-24, 10), Vector2(0, -10), Vector2(24, 10)])
	_swipe_cue.width = 7.0
	_swipe_cue.joint_mode = Line2D.LINE_JOINT_ROUND
	_swipe_cue.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_swipe_cue.end_cap_mode = Line2D.LINE_CAP_ROUND
	_swipe_cue.antialiased = true
	_welcome.add_child(_swipe_cue)
	_welcome.visibility_changed.connect(_sync_swipe_cue)
	_prompt_surface = _prompt.get_theme_stylebox(&"panel").duplicate() as StyleBoxFlat
	_prompt.add_theme_stylebox_override(&"panel", _prompt_surface)
	_lifetime.add_theme_stylebox_override(&"panel", _prompt_surface)
	_cue.name = "RegistrationGroupCue"
	add_child(_cue)
	move_child(_cue, _registration_total.get_index())
	_celebration.name = "RegistrationCelebration"
	add_child(_celebration)
	_celebration.confirmed.connect(_show_next_finale)
	_done.pressed.connect(_continue_registration)
	_skip.pressed.connect(_complete_registration)
	Interaction.bind_reference_press(_skip)
	Interaction.bind_reference_press(_done)
	_rewards.dismissed.connect(_items_confirmed)
	_detail.gui_input.connect(_on_detail_input)
	resized.connect(_layout)
	mouse_exited.connect(func() -> void:
		if _pointer == NO_POINTER:
			_featured.release_pose())
	for surface in [_slot_surface, _slot_highlight]:
		surface.set_border_width_all(2)
		surface.set_corner_radius_all(13)
	_slot_recess.shader = SLOT_RECESS_SHADER
	_glow_surface.set_corner_radius_all(67)
	_glow_surface.shadow_size = 34
	_glow_surface.shadow_offset = Vector2(0.0, 12.0)
	_continue_glow.add_theme_stylebox_override(&"panel", _glow_surface)
	for surface in [_continue_surface, _continue_hover, _continue_pressed, _continue_focus]:
		surface.set_corner_radius_all(61)
		surface.set_border_width_all(6)
	_continue_focus.set_border_width_all(2)
	_continue_focus.draw_center = false
	_done.add_theme_stylebox_override(&"normal", _continue_surface)
	_done.add_theme_stylebox_override(&"hover", _continue_hover)
	_done.add_theme_stylebox_override(&"pressed", _continue_pressed)
	_done.add_theme_stylebox_override(&"focus", _continue_focus)
	set_light_theme(false)
	set_process_input(false)
	hide()


func reset() -> void:
	_stop_transition()
	_celebration.dismiss()
	_completions.at_slot.clear()
	_completions.finales.clear()
	_rewards.dismiss()
	_awards.clear()
	_award_cards.clear()
	_milestones.clear()
	_release_pointer()
	close_card_detail(false)
	_state = State.BROWSING
	_pending.clear()
	_clear_transfer()
	_registration_total.hide()
	_catalog.modulate.a = 1.0
	_series_stats.modulate.a = 1.0
	_incoming.hide()
	_incoming.texture = null
	_slot_glint.hide()
	_welcome.hide()
	_welcome.modulate.a = 1.0
	_featured.clear_cards()
	_done.hide()
	_skip.hide()
	_set_catalog_interactive(true)
	hide()


func browse(owned: Dictionary) -> void:
	reset()
	_build_slots()
	_refresh_counts(owned)
	_catalog.show()
	show()
	_layout()


func set_card_artwork(artwork: CardArtwork) -> void:
	_card_artwork = artwork
	_card_artwork.face_ready.connect(_on_face_ready)


func set_progress_theme(skin: Theme) -> void:
	_rewards.theme = skin
	_lifetime_track.theme = skin


func set_light_theme(light: bool) -> void:
	PackControls.circle(_skip, light)
	_transfer.queue_redraw()
	_light_theme = light
	_slot_surface.bg_color = Color("#f8fbfc") if light else Color("#242a37")
	_slot_surface.border_color = Color("#b8cbd2") if light else Color("#40515d")
	_slot_highlight.bg_color = _slot_surface.bg_color
	_slot_highlight.border_color = Color("#3a8592") if light else Color("#83bcc8")
	_prompt_surface.bg_color = Color("#f2f7fc") if light else Color("#202f41")
	_prompt_surface.border_color = Color("#d3e0ec") if light else Color("#4a6e87")
	_prompt_surface.shadow_color = Color(0.16, 0.32, 0.49, 0.17) if light else Color(0.032, 0.076, 0.13, 0.30)
	var text_color := Color("#354e64") if light else Color("#d4e6f3")
	var count_color := Color("#203c57") if light else Color("#ecfaff")
	%Title.add_theme_color_override(&"font_color", text_color)
	for label in [_progress, %SpecialCount, %GoldCount]:
		label.add_theme_color_override(&"font_color", count_color)
	var pill := (_progress.get_parent() as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
	pill.bg_color = _prompt_surface.bg_color.lerp(_prompt_surface.border_color, 0.18)
	pill.border_color = _prompt_surface.border_color
	var well := _prompt_surface.bg_color.lerp(_prompt_surface.border_color, 0.49 if light else 0.11)
	_slot_recess.set_shader_parameter(&"well_color", well)
	_slot_recess.set_shader_parameter(&"shadow_color", Color("#cddaea") if light else well.darkened(0.38))
	_slot_recess.set_shader_parameter(&"rim_color", Color("#fbfdff") if light else well.lightened(0.11))
	var cyan_rim := Color("#88d6e7") if light else Color("#6eacbf")
	_glow_surface.bg_color = Color("#f7fcff") if light else Color("#3a5970")
	_glow_surface.shadow_color = Color(0.29, 0.54, 0.73, 0.39) if light else Color(0.29, 0.62, 0.77, 0.29)
	_continue_surface.bg_color = _prompt_surface.bg_color
	_continue_surface.border_color = cyan_rim
	_continue_hover.bg_color = _prompt_surface.bg_color.lightened(0.07)
	_continue_hover.border_color = cyan_rim.lightened(0.22)
	_continue_pressed.bg_color = _prompt_surface.bg_color.lerp(_prompt_surface.border_color, 0.36)
	_continue_pressed.border_color = cyan_rim.darkened(0.15)
	_continue_focus.border_color = cyan_rim.lightened(0.27)
	for style: StringName in [&"font_color", &"font_focus_color", &"font_hover_color", &"font_pressed_color"]:
		_done.add_theme_color_override(style, count_color)
	%Instruction.add_theme_color_override(&"font_color", text_color)
	%LifetimeTitle.add_theme_color_override(&"font_color", text_color)
	%LifetimeCount.add_theme_color_override(&"font_color", count_color)
	_registration_total.set_light_theme(light)
	_detail.color = Color(0.91, 0.95, 0.97, 0.96) if light else Color(0.045, 0.052, 0.072, 0.94)
	for slot in _slots.values():
		var number := slot.get_node("Number") as Label
		number.add_theme_color_override(&"font_color", _slot_number_color())


func _slot_number_color() -> Color:
	return Color("#a2bbd7") if _light_theme else Color("#8b9aa6")


func _set_stat_label(label: Label, key: StringName) -> void:
	var caption := TextCatalog.get_ui_text(key)
	label.accessibility_name = caption
	(label.get_parent() as PanelContainer).tooltip_text = caption


func close_card_detail(restore_focus := true) -> bool:
	if not _detail.visible:
		return false
	_detail.hide()
	_enlarged_card.set_sample(null, Rect2())
	_set_catalog_interactive(true)
	if restore_focus and _detail_source != null:
		_detail_source.grab_focus()
	_detail_source = null
	return true


func _show_card_detail(id: String) -> void:
	if _state not in [State.BROWSING, State.COMPLETE] or _detail.visible or not _counts.has(id):
		return
	_detail_source = _slots[id]
	CardStyle.apply(_enlarged_card, _large_art_for(id), Booster.tier_of(_card_data[id]))
	_set_catalog_interactive(false)
	_detail.show()
	_detail.grab_focus()


func _on_face_ready(id: String, texture: Texture2D) -> void:
	if _detail.visible and _detail_source == _slots.get(id):
		CardStyle.apply(_enlarged_card, texture, Booster.tier_of(_card_data[id]))
	elif _state == State.WAITING_FOR_SWIPE:
		_featured.update_face(id, texture)
	elif _state == State.REGISTERING and _incoming.visible and _next < _pending.size() and _pending[_next] == id:
		_incoming.texture = texture


func _set_catalog_interactive(enabled: bool) -> void:
	_catalog.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if enabled else Control.MOUSE_BEHAVIOR_DISABLED
	_catalog.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if enabled else Control.FOCUS_BEHAVIOR_DISABLED


func _on_detail_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) \
			or (event is InputEventScreenTouch and event.pressed and not event.canceled):
		_detail.accept_event()
		close_card_detail()


func register_pack(cards: Array[Dictionary], previously_owned: Dictionary, now_owned: Dictionary,
		awards: Array = [], milestones: Array = []) -> void:
	browse(previously_owned)
	_registered_before = _registered_count(previously_owned)
	_lifetime_before = _copy_count(previously_owned)
	_lifetime_after = _copy_count(now_owned)
	_awards = awards.duplicate()
	_milestones = milestones.duplicate()
	_final_counts = now_owned.duplicate()
	for card in cards:
		var id := str(card.get("id", ""))
		if _slots.has(id) and not _pending.has(id) and int(previously_owned.get(id, 0)) <= 0:
			_pending.append(id)
	_pending.sort_custom(func(a: String, b: String) -> bool:
		return _slots[a].get_index() < _slots[b].get_index()
	)
	# The showcase card must belong to the awarded row, rarity or series.
	for goal: Dictionary in _awards:
		var chosen := str(cards.back().id) if not cards.is_empty() else ""
		for id: String in _pending:
			var card := _card_data[id]
			if not str(goal.series_id).is_empty() and card.series_id != goal.series_id:
				continue
			if goal.kind == "row" and (int(card.series_number) < goal.first_slot or int(card.series_number) > goal.last_slot):
				continue
			if goal.kind == "rarity" and Booster.tier_of(card) != goal.tier:
				continue
			chosen = id
		_award_cards.append(chosen)
	_completions.build(_card_data, _grid.columns, previously_owned, _pending, _awards, %Title.text)
	_next = 0
	_scroll.scroll_vertical = 0
	_catalog.hide()
	_skip.show()
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	_start_transfer(cards.size())


func _sync_swipe_cue() -> void:
	if _cue_motion != null:
		_cue_motion.kill()
		_cue_motion = null
	if not _welcome.is_visible_in_tree():
		return
	_cue_motion = create_tween().set_loops()
	_cue_motion.tween_method(_update_swipe_cue, 0.0, 1.0, 0.92)
	_cue_motion.tween_interval(0.12)


func _update_swipe_cue(phase: float) -> void:
	_swipe_cue.position = size * Vector2(0.5, 0.242) - Vector2(0, 41.0 * phase)
	_swipe_cue.modulate.a = sin(PI * phase) * 0.94 if _pointer == NO_POINTER else 0.0


func _draw_transfer_bar() -> void:
	# Echo the actual menu artwork during the flight. The album mark receives the cards.
	if transfer_icons.is_empty():
		return
	var center := _destination.get_rect().get_center()
	var ink := Color("#57718b") if _light_theme else Color("#d5e6f6")
	_transfer.draw_style_box(_prompt_surface, Rect2(0, center.y - 66, size.x, 132))
	var spacing := size.x / transfer_icons.size()
	for index in transfer_icons.size():
		var x := spacing * (index + 0.5)
		if absf(x - center.x) > spacing * 0.5:
			_transfer.draw_texture_rect(transfer_icons[index], Rect2(x - 31, center.y - 31, 62, 62), false, ink)


func _start_transfer(card_count: int) -> void:
	_state = State.TRANSFERRING
	_transfer.show()
	_transfer.modulate.a = 0.0
	_skip.offset_top = _skip_rest - _skip.size.y - 154.0
	_skip.offset_bottom = _skip_rest - 154.0
	_transition = create_tween().set_parallel(true)
	_transition.tween_property(_transfer, "modulate:a", 1.0, 0.17)
	for index in card_count:
		var card := TextureRect.new()
		card.texture = CARD_BACK
		card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.hide()
		_transfer_cards.add_child(card)
		_transition.tween_method(_move_card_back.bind(card, index), 0.0, 1.0, TRANSFER_DURATION) \
			.set_delay(TRANSFER_DELAY + TRANSFER_STAGGER * index)
	_transition.tween_callback(_show_lifetime).set_delay(
		TRANSFER_DELAY + TRANSFER_DURATION + TRANSFER_STAGGER * maxi(0, card_count - 1))


func _move_card_back(progress: float, card: TextureRect, index: int) -> void:
	var end := _destination.get_rect().get_center()
	var start := size * Vector2(0.5 + 0.018 * sin(index * 1.25), 0.36 + 0.018 * cos(index * 0.85))
	var bend := Vector2(start.x + size.x * 0.045, size.y * 0.63)
	var travel := ease(progress, 1.45)
	var center := start.lerp(bend, travel).lerp(bend.lerp(end, travel), travel)
	var swell := smoothstep(0.0, 0.50, progress) * (1.0 - smoothstep(0.50, 1.0, progress))
	var width := minf(size.x * 0.20, size.y * 0.19 * CARD_ASPECT) * (0.54 + 0.49 * swell - 0.19 * travel)
	if progress >= 0.83:
		_destination.offset_transform_scale = Vector2.ONE * (1.0 + 0.14 * sin(PI * (progress - 0.83) / 0.17))
	card.size = Vector2(width, width / CARD_ASPECT)
	card.position = center - card.size * 0.5
	card.modulate.a = smoothstep(0.0, 0.17, progress) * (1.0 - smoothstep(0.88, 1.0, progress))
	card.visible = progress < 1.0


func _show_lifetime() -> void:
	var crossed: Array[int] = []
	for entry: Dictionary in _awards:
		if entry.kind == "total":
			crossed.append(int(entry.target))
	var roll := not crossed.is_empty()
	var initial := _lifetime_before if roll else _lifetime_after
	_lifetime_track.configure(initial, _milestones, crossed)
	_lifetime_track.visible = not _milestones.is_empty()
	_set_lifetime_value(initial)
	_lifetime.show()
	_layout_lifetime()
	_lifetime.modulate.a = 0.0
	_lifetime.scale = Vector2.ONE * 0.9
	_transition = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_transition.tween_property(_lifetime, "scale", Vector2.ONE, 0.21)
	_transition.tween_property(_lifetime, "modulate:a", 1.0, 0.16)
	if roll:
		_transition.chain().tween_method(_set_lifetime_value, float(initial), float(_lifetime_after), 0.37)
	_transition.chain().tween_interval(0.83)
	_transition.chain().tween_property(_lifetime, "modulate:a", 0.0, 0.16)
	_transition.chain().tween_callback(_wait_for_swipe)


func _copy_count(owned: Dictionary) -> int:
	var total := 0
	for copies: Variant in owned.values():
		total += int(copies)
	return total


func _set_lifetime_value(value: float) -> void:
	%LifetimeCount.text = TextCatalog.get_ui_text(&"openpack.album.lifetime_count") % roundi(value)
	_lifetime_track.value = value


func _layout_lifetime() -> void:
	var center := _destination.get_rect().get_center().x
	var width := minf(490.0, size.x * 0.55)
	_lifetime.size = Vector2(width, _lifetime.get_combined_minimum_size().y)
	_lifetime.position = Vector2(center - _lifetime.size.x * 0.5,
		_destination.position.y - _lifetime.size.y - 22.0)
	_lifetime.pivot_offset = Vector2(_lifetime.size.x * 0.5, _lifetime.size.y)


func _wait_for_swipe() -> void:
	_clear_transfer()
	if _pending.is_empty():
		_complete_registration()
		return
	_state = State.WAITING_FOR_SWIPE
	var cards: Array[Dictionary] = []
	var faces: Array[Texture2D] = []
	for index in _pending.size():
		var id := _pending[index]
		cards.append(_card_data[id])
		faces.append(_large_art_for(id) if index == 0 else _art_for(id))
	_featured.show_cards(cards, faces)
	_update_swipe_cue(0.0)
	_welcome.show()
	_welcome.modulate.a = 0.0
	_transition = create_tween()
	_transition.tween_property(_welcome, "modulate:a", 1.0, 0.16)


func _clear_transfer() -> void:
	_transfer.hide()
	_destination.offset_transform_scale = Vector2.ONE
	_skip.offset_bottom = _skip_rest
	_skip.offset_top = _skip_rest - _skip.custom_minimum_size.y
	_lifetime.hide()
	for card in _transfer_cards.get_children():
		_transfer_cards.remove_child(card)
		card.queue_free()


func _build_slots() -> void:
	if not _slots.is_empty():
		return
	var cards: Array[Dictionary] = Catalog.read().cards
	if not cards.is_empty():
		var first := cards[0]
		var series_key := StringName("openpack.album.series." + str(first.get("setId", "")))
		var title := TextCatalog.get_ui_text(series_key)
		%Title.text = str(first.get("set", %Title.text)) if title.begins_with("$") else title
	for card in cards:
		var id := str(card["id"])
		var slot := Button.new()
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.add_theme_stylebox_override(&"normal", _slot_surface)
		slot.add_theme_stylebox_override(&"disabled", _empty_slot)
		slot.add_theme_stylebox_override(&"hover", _slot_highlight)
		slot.add_theme_stylebox_override(&"pressed", _slot_highlight)
		slot.pressed.connect(_show_card_detail.bind(id))
		_grid.add_child(slot)
		var recess := ColorRect.new()
		recess.name = "Recess"
		recess.mouse_filter = Control.MOUSE_FILTER_IGNORE
		recess.material = _slot_recess
		slot.add_child(recess)
		recess.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var number := Label.new()
		number.name = "Number"
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var code := str(card.get("number", ""))
		number.text = "%03d" % code.to_int() if code.is_valid_int() else code
		number.theme_type_variation = &"OpenPackTitle"
		number.add_theme_font_size_override(&"font_size", 61)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.add_theme_color_override(&"font_color", _slot_number_color())
		slot.add_child(number)
		number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var face := TextureRect.new()
		face.name = "Face"
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(face)
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.offset_left = 3.0
		face.offset_top = 3.0
		face.offset_right = -3.0
		face.offset_bottom = -3.0
		_slots[id] = slot
		_card_data[id] = card
		if _catalog_group(card) == CatalogGroup.STANDARD:
			_standard_total += 1


func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var gaps := _grid.get_theme_constant(&"h_separation") * (_grid.columns - 1)
	var tile_width := floorf(maxf(1.0, size.x - 28.0 - gaps) / _grid.columns)
	for slot in _slots.values():
		slot.custom_minimum_size = Vector2(tile_width, floorf(tile_width / CARD_ASPECT))
	var width := minf(size.x * 0.93, size.y * 0.44)
	if _state == State.WAITING_FOR_SWIPE:
		if not _featured.position.is_equal_approx(_featured_rest):
			_stop_transition()
		_release_pointer()
		_featured.reset_pose()
	_featured.size = Vector2(width, width / CARD_ASPECT) / RegistrationPreview.CARD_FILL
	_featured_rest = size * Vector2(0.5, 0.557) - _featured.size * 0.5
	_featured.position = _featured_rest
	if _lifetime.visible:
		_layout_lifetime()
	var zoom_width := minf(size.x * 0.96, size.y * 0.80 * CARD_ASPECT)
	_enlarged_card.size = Vector2(zoom_width, zoom_width / CARD_ASPECT)
	_enlarged_card.position = (size - _enlarged_card.size) * 0.5
	if _state == State.REGISTERING:
		_stop_transition()
		_incoming.hide()
		_slot_glint.hide()
		_update_progress()
		_queue_slot(0.13)


func _art_for(id: String) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = Booster.load_card_face(_card_data[id])
	return _textures[id]


func _large_art_for(id: String) -> Texture2D:
	if _card_artwork != null:
		var cached := _card_artwork.get_cached_face(id)
		if cached != null:
			return cached
		_card_artwork.request_face(_card_data[id])
	return Booster.load_card_face(_card_data[id], true)


func _refresh_counts(owned: Dictionary) -> void:
	_counts = owned.duplicate()
	for id: String in _slots:
		_update_slot(id)
	_update_progress()


func _update_slot(id: String) -> void:
	var count := int(_counts.get(id, 0))
	var slot := _slots[id]
	slot.disabled = count == 0
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE if slot.disabled else Control.MOUSE_FILTER_STOP
	slot.focus_mode = Control.FOCUS_NONE if slot.disabled else Control.FOCUS_ALL
	var face := slot.get_node("Face") as TextureRect
	(slot.get_node("Recess") as ColorRect).visible = count == 0
	(slot.get_node("Number") as Label).visible = count == 0
	face.texture = _art_for(id) if count > 0 else null
	face.modulate = Color.WHITE
	# The registration grid shows one unobstructed face per printing.
	slot.accessibility_name = str(_card_data[id].get("name", ""))
	if count > 1:
		slot.accessibility_name += " " + (TextCatalog.get_ui_text(&"openpack.album.copies") % count)


func _update_progress() -> void:
	var groups := PackedInt32Array([0, 0, 0])
	for id: String in _counts:
		if _card_data.has(id) and int(_counts[id]) > 0:
			groups[_catalog_group(_card_data[id])] += 1
	_progress.text = TextCatalog.get_ui_text(&"openpack.album.progress") % [groups[CatalogGroup.STANDARD], _standard_total]
	%SpecialCount.text = TextCatalog.get_ui_text(&"openpack.album.special_progress") % groups[CatalogGroup.SPECIAL]
	%GoldCount.text = TextCatalog.get_ui_text(&"openpack.album.gold_progress") % groups[CatalogGroup.GOLD]


func _catalog_group(card: Dictionary) -> CatalogGroup:
	if Completions.is_standard(card):
		return CatalogGroup.STANDARD
	return CatalogGroup.GOLD if Booster.tier_of(card) >= 8 else CatalogGroup.SPECIAL


func _registered_count(owned: Dictionary) -> int:
	var registered := 0
	for id: String in owned:
		if _slots.has(id) and int(owned[id]) > 0:
			registered += 1
	return registered


func _gui_input(event: InputEvent) -> void:
	if _state != State.WAITING_FOR_SWIPE or _pointer != NO_POINTER:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_begin_swipe(event.index, event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		_begin_swipe(MOUSE_POINTER, event.position)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_featured.hover_pose(event.position)
	elif event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"ui_up"):
		_start_registration()
		accept_event()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and event.index == _pointer:
		_move_swipe(make_input_local(event).position)
	elif event is InputEventScreenTouch and event.index == _pointer and (not event.pressed or event.canceled):
		_end_swipe(make_input_local(event).position, event.canceled)
	elif _pointer == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion:
			_move_swipe(make_input_local(event).position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_end_swipe(make_input_local(event).position, event.canceled)
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _begin_swipe(pointer: int, at: Vector2) -> void:
	if not _featured.get_face_rect().has_point(at):
		return
	_stop_transition()
	_welcome.modulate.a = 1.0
	_pointer = pointer
	_press = at
	_featured.drag_pose(at, at, false)
	set_process_input(true)
	accept_event()


func _move_swipe(at: Vector2) -> void:
	var delta := at - _press
	var upward := -delta.y > absf(delta.x)
	# Keep the initial gesture intent when a horizontal drag curves upward.
	if not _started_swipe and not _dragging_horizontally and delta.length() > _featured.get_face_rect().size.x * 0.028:
		_started_swipe = upward
		_dragging_horizontally = not upward
	if upward and not _dragging_horizontally:
		_featured.position = _featured_rest + Vector2(0.0, delta.y)
		_featured.release_pose()
	else:
		_featured.position = _featured_rest + Vector2(Inspection.rub_travel(delta.x, size.x), 0.0)
		_featured.drag_pose(at, _press, _dragging_horizontally)


func _end_swipe(at: Vector2, canceled: bool) -> void:
	if not canceled:
		_move_swipe(at)
	var can_register := not canceled and not _dragging_horizontally
	_release_pointer()
	var delta := at - _press
	if can_register and -delta.y >= _featured.get_face_rect().size.y * 0.15 and -delta.y > absf(delta.x):
		_start_registration()
	elif not _featured.position.is_equal_approx(_featured_rest):
		_transition = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_transition.tween_property(_featured, "position", _featured_rest, 0.18)


func _start_registration() -> void:
	_state = State.REGISTERING
	_release_pointer()
	_stop_transition()
	_welcome.hide()
	_featured.clear_cards()
	_set_catalog_interactive(false)
	_show_registration_catalog()
	_queue_slot(0.18)


func _show_registration_catalog() -> void:
	if not _catalog.visible:
		_catalog.show()
		registration_catalog_shown.emit()
		if _state == State.REGISTERING:
			Interaction.animate_in(_catalog, 0.18)


func _queue_slot(delay: float) -> void:
	_stop_transition()
	_transition = create_tween()
	_transition.tween_interval(delay)
	# A resize can interrupt the glint just after the card was committed.
	# Resume any cues that have not started yet before scrolling away.
	if _next > 0:
		_transition.tween_callback(_play_group.bind(_pending[_next - 1]))
	else:
		_transition.tween_callback(_scroll_to_slot)


func _scroll_to_slot() -> void:
	if _next == _pending.size():
		_show_registration_total()
		return
	var slot := _slots[_pending[_next]]
	var top := float(_scroll.scroll_vertical)
	var visible_height := _scroll.size.y
	var target := top
	if slot.position.y < top + 28.0 or slot.position.y + slot.size.y > top + visible_height - 28.0:
		var scroll_bar := _scroll.get_v_scroll_bar()
		target = clampf(slot.position.y - (visible_height - slot.size.y) * 0.57,
			0.0, maxf(0.0, scroll_bar.max_value - scroll_bar.page))
	_transition = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var distance := absf(target - top)
	if distance > 4.0:
		var scroll_time := lerpf(0.24, 0.48, smoothstep(0.0, visible_height * 2.0, distance))
		_transition.tween_property(_scroll, "scroll_vertical", roundi(target), scroll_time)
	_transition.tween_interval(SLOT_SETTLE_SECONDS)
	_transition.tween_callback(_fly_to_slot)


func _fly_to_slot() -> void:
	var id := _pending[_next]
	var slot := _slots[id].get_node("Face") as TextureRect
	var to_local := get_global_transform().affine_inverse()
	var target := to_local * slot.get_global_rect()
	var viewport := to_local * _scroll.get_global_rect()
	var rise := minf(target.size.y * 0.78, maxf(0.0, viewport.end.y - target.end.y))
	_incoming.texture = _large_art_for(id)
	_incoming.size = target.size
	_incoming.position = target.position + Vector2(0.0, rise)
	_incoming.modulate.a = 0.0
	_incoming.show()
	_transition = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_transition.tween_property(_incoming, "position", target.position, SLOT_ENTRY_SECONDS)
	_transition.tween_property(_incoming, "modulate:a", 1.0, 0.055)
	_transition.chain().tween_callback(_place_card.bind(id))


func _place_card(id: String) -> void:
	_incoming.hide()
	_incoming.texture = null
	_counts[id] = _final_counts[id]
	_update_slot(id)
	_next += 1
	var face := _slots[id].get_node("Face") as TextureRect
	var target := get_global_transform().affine_inverse() * face.get_global_rect()
	# The display fits the image inside the slot, so measure the rendered face rather than the slot.
	var texture_size := face.texture.get_size()
	var card_size := texture_size * minf(target.size.x / texture_size.x, target.size.y / texture_size.y)
	var height := maxf(1.0, card_size.y)
	_slot_glint.size = card_size * 1.46
	_slot_glint.position = target.get_center() - _slot_glint.size * 0.5
	var material := _slot_glint.material as ShaderMaterial
	material.set_shader_parameter(&"card_half_size", card_size / (2.0 * height))
	material.set_shader_parameter(&"quad_size", _slot_glint.size / height)
	material.set_shader_parameter(&"phase", 0.0)
	material.set_shader_parameter(&"strength", minf(1.0, 0.73 + Booster.tier_of(_card_data[id]) * 0.07))
	_slot_glint.show()
	_transition = create_tween()
	_transition.tween_property(material, "shader_parameter/phase", 1.0, SLOT_GLINT_SECONDS)
	_transition.tween_callback(_slot_glint.hide)
	_transition.tween_interval(SLOT_REST_SECONDS)
	_transition.tween_callback(_update_progress)
	_transition.tween_callback(_play_group.bind(id))


func _play_group(id: String) -> void:
	var events: Array = _completions.at_slot.get(id, [])
	if events.is_empty():
		_scroll_to_slot()
		return
	var event: Dictionary = events.pop_front()
	_transition = _cue.present(event, id, _slots, _scroll, _light_theme, _play_group.bind(id))
	completion_started.emit(event.kind, event.ids, event.label)


func _show_registration_total() -> void:
	var registered_after := _registered_count(_final_counts)
	if registered_after <= _registered_before:
		_complete_registration()
		return
	_state = State.SHOWING_REGISTRATION_TOTAL
	_transition = _registration_total.present(_registered_before, registered_after, _slots.size(),
		_catalog, _series_stats, _show_next_finale)


func _show_next_finale() -> void:
	if _state not in [State.SHOWING_REGISTRATION_TOTAL, State.CELEBRATING]:
		return
	_registration_total.hide()
	_celebration.dismiss()
	if _completions.finales.is_empty():
		_complete_registration()
		return
	_state = State.CELEBRATING
	_skip.hide()
	var event: Dictionary = _completions.finales.pop_front()
	_celebration.present(TextCatalog.get_ui_text(&"openpack.album.congrats"), event.label, _light_theme,
		event.title, event.kind)
	completion_started.emit(event.kind, event.ids, event.label)


func _complete_registration() -> void:
	if _state not in [State.TRANSFERRING, State.WAITING_FOR_SWIPE, State.REGISTERING,
			State.SHOWING_REGISTRATION_TOTAL, State.CELEBRATING]:
		return
	_stop_transition()
	_release_pointer()
	_clear_transfer()
	_registration_total.hide()
	_catalog.modulate.a = 1.0
	_series_stats.modulate.a = 1.0
	_welcome.hide()
	_featured.clear_cards()
	_incoming.hide()
	_incoming.texture = null
	_slot_glint.hide()
	_skip.hide()
	_show_registration_catalog()
	_refresh_counts(_final_counts)
	_state = State.COMPLETE
	_set_catalog_interactive(true)
	_done.show()
	_done.grab_focus()
	if _awards.is_empty():
		registration_finished.emit()


func retry_confirmation() -> void:
	_state = State.RETRY_CONFIRMATION
	_done.show()
	_done.grab_focus()


func _continue_registration() -> void:
	if _state == State.RETRY_CONFIRMATION:
		_state = State.COMPLETE
		registration_finished.emit()
	if _state != State.COMPLETE or _detail.visible:
		return
	if _awards.is_empty():
		continue_requested.emit()
		return
	_state = State.SHOWING_REWARDS
	_done.hide()
	_set_catalog_interactive(false)
	_rewards.present_awards(_awards, false, _award_cards)


func _items_confirmed() -> void:
	if _state != State.SHOWING_REWARDS:
		return
	_awards.clear()
	_award_cards.clear()
	_state = State.COMPLETE
	_set_catalog_interactive(true)
	registration_finished.emit()
	# The owner switches to RETRY_CONFIRMATION if the marker write fails.
	if _state == State.COMPLETE:
		continue_requested.emit()


func _stop_transition() -> void:
	_cue.dismiss()
	if _transition != null:
		_transition.kill()
		_transition = null


func _release_pointer() -> void:
	_pointer = NO_POINTER
	_dragging_horizontally = false
	_started_swipe = false
	_featured.release_pose()
	set_process_input(false)


func _notification(what: int) -> void:
	if what not in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		return
	if _pointer != NO_POINTER:
		_end_swipe(_press, true)
	elif _state == State.WAITING_FOR_SWIPE:
		_featured.release_pose()
