extends Control

signal modal_changed(active: bool)
signal workspace_requested(kind: String, cards: Array[Dictionary], owned: Dictionary, directory: String)

const TextCatalog := preload("res://game/core/text_catalog.gd")
const Catalog := preload("res://game/cards/collection_catalog.gd")
const ReceiptStore := preload("res://game/cards/openpack_collection_store.gd")
const Workspaces := preload("res://game/cards/collection_workspaces.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const ArtLoader := preload("res://game/cards/openpack_card_artwork.gd")
const CardStyle := preload("res://game/ui/components/openpack_card_style.gd")
const CardPreview := preload("res://game/cards/card_preview.gd")
const VirtualGrid := preload("res://game/ui/components/collection_virtual_grid.gd")
const BackpackScroll := preload("res://game/ui/components/collection_backpack_scroll.gd")
const Motion := preload("res://game/ui/components/collection_interaction.gd")
const ProgressPanel := preload("res://game/ui/components/collection_progress_panel.gd")
const EffectsPage := preload("res://game/ui/components/collection_effects_page.gd")
const BackpackHeader := preload("res://game/ui/components/collection_backpack_header.gd")
const SeriesHeader := preload("res://game/ui/components/collection_series_header.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const ProgressTrack := preload("res://game/ui/components/collection_progress_track.gd")
const SORT_KEYS: Array[String] = ["number", "type", "rarity", "acquired", "quantity", "series", "effect", "favorite"]
const TYPE_KEYS: Array[String] = ["grass", "fire", "water", "lightning", "psychic", "fighting",
	"darkness", "metal", "dragon", "colorless", "trainer", "energy"]
const SHORTCUTS := {"albums": "album", "boards": "board", "decks": "deck"}
const COLUMN_LEVELS := [3, 5, 11]
const NO_POINTER := -2
const MOUSE_POINTER := -1

@onready var _flair: EffectsPage = %EffectsPage
@onready var _layout: BackpackHeader = %BackpackLayout
@onready var _scroll: BackpackScroll = %BackpackScroll
@onready var _groups: VBoxContainer = %CardGroups
@onready var _mode: CheckButton = %CatalogMode
@onready var _all_slots: CheckButton = %ShowSlots
@onready var _jumps: VBoxContainer = %JumpControls
@onready var _sort_button: Button = %BackpackSort
@onready var _browsing: Control = _scroll.get_parent()
@onready var _modal: Control = %BackpackModal
@onready var _scrim: ColorRect = %Scrim
@onready var _drawer: PanelContainer = %Drawer
@onready var _drawer_content: VBoxContainer = %DrawerContent
@onready var _detail: PanelContainer = %BackpackDetail
@onready var _preview: CardPreview = %BackpackCardPreview
@onready var _progress_panel: ProgressPanel = %CollectionProgressPanel
@onready var _lifetime_track: ProgressTrack = %LifetimeProgressTrack

var _loader := ArtLoader.new()
var _cards: Array[Dictionary] = []
var _series: Array = []
var _by_id: Dictionary = {}
var _owned: Dictionary = {}
var _first_seen: Dictionary = {}
var _favorites: Array = []
var _effects: Array = []
var _workspace_directory := ""
var _store: ReceiptStore
var _progress: Dictionary = {}
var _legacy_notice := false
var _progress_source: Control
var _query := ""
var _type := ""
var _rarity := -1
var _series_filter := ""
var _sort := 0
var _descending := false
var _positions := [0, 0]
var _zoom_levels := [0, 1]
var _zoom_anchor: Dictionary = {}
var _zoom_motion: Tween
var _previewing_zoom := false
var _collapsed: Dictionary = {}
var _grids: Array[VirtualGrid] = []
var _series_grids: Dictionary[String, VirtualGrid] = {}
var _section_headers: Array[Button] = []
var _section_bodies: Dictionary[String, VBoxContainer] = {}
var _series_cards: Dictionary = {}
var _footer := Control.new()
var _edge := Control.new()
var _light := true
var _visible_ids: Array[String] = []
var _detail_ids: Array[String] = []
var _detail_id := ""
var _focus_return: Control
var _jump_fade: Tween
var _jump_motion: Tween
var _edge_pointers: Dictionary[int, bool] = {}
var _pager_pointer := NO_POINTER
var _pager_start := Vector2.ZERO
var _pager_top := 0.0
var _pager_ratio := 0.0
var _pager_dragging := false
var _transition: Tween
var _render_version := 0


func _ready() -> void:
	add_child(_loader)
	_loader.face_ready.connect(_on_face_ready)
	%BackpackTitle.text = _text("title")
	%BackpackHelp.text = _text("help")
	%BackpackSearch.text = _text("search")
	%DetailClose.text = _text("close")
	%DetailFavorite.text = _text("favorite")
	%DetailEffect.text = _text("effect")
	%CollectionProgressButton.text = ProgressPanel.caption("title")
	_bind(%CollectionProgressButton, _show_progress.bind(""))
	_progress_panel.dismissed.connect(_close_progress)
	_progress_panel.row_requested.connect(_locate_progress_row)
	%DetailPrevious.accessibility_name = _text("previous_card")
	%DetailNext.accessibility_name = _text("next_card")
	_mode.text = _text("catalog")
	_all_slots.text = _text("all_slots")
	_bind(%BackpackHelp, _show_help)
	_bind(%BackpackSearch, _show_search)
	_bind(_sort_button, _show_sort)
	_bind(%DetailClose, _close_modal)
	_bind(%DetailFavorite, _toggle_favorite)
	_bind(%DetailEffect, _toggle_effect)
	_bind(%DetailPrevious, _select_adjacent.bind(-1))
	_bind(%DetailNext, _select_adjacent.bind(1))
	for toggle in [_mode, _all_slots]:
		Motion.bind_reference_press(toggle)
	_mode.toggled.connect(_change_mode)
	_all_slots.toggled.connect(func(_pressed: bool) -> void: _render(_scroll.scroll_vertical, true))
	_scroll.get_v_scroll_bar().value_changed.connect(_on_scroll)
	_scroll.scroll_started.connect(_stop_jump)
	_scroll.resized.connect(_refresh_visible.call_deferred)
	_scroll.can_zoom = _zoom_allowed
	_scroll.zoom_requested.connect(_zoom_grid)
	_scroll.pinch_preview.connect(_preview_pinch)
	_scroll.pinch_finished.connect(_finish_pinch)
	_groups.offset_transform_enabled = true
	_groups.offset_transform_visual_only = true
	_scrim.gui_input.connect(_on_scrim_input)
	resized.connect(_fit_modal.call_deferred)
	get_viewport().size_changed.connect(_fit_modal.call_deferred)
	for kind: String in SHORTCUTS:
		_add_button(%BackpackShortcuts, _text(SHORTCUTS[kind]), _request_workspace.bind(kind), true, 104)
	_add_button(%BackpackShortcuts, _text("effects"), _show_effects, true, 104)
	_flair.back_requested.connect(_close_effects)
	_flair.help_requested.connect(_show_effects_help)
	_flair.modal_changed.connect(modal_changed.emit)
	_edge.mouse_filter = MOUSE_FILTER_IGNORE
	_edge.name = "ScrollFade"
	_browsing.add_child(_edge)
	_browsing.move_child(_edge, _scroll.get_index() + 1)
	_edge.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_edge.offset_top = -190
	_edge.draw.connect(_draw_scroll_fade)
	_jumps.add_theme_constant_override(&"separation", 0)
	_jumps.draw.connect(_draw_pager)
	for direction in [-1, 1]:
		var arrow := _add_button(_jumps, "", _jump.bind(direction), false, 84)
		arrow.accessibility_name = _text("jump_up" if direction == -1 else "jump_down")
		arrow.custom_minimum_size.x = 100
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			arrow.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		arrow.draw.connect(_draw_page_arrow.bind(arrow))
		arrow.focus_entered.connect(_show_jumps)
		arrow.button_down.connect(_show_jumps)
		arrow.gui_input.connect(_pager_input.bind(arrow))
	_hide_jumps()
	_footer.name = "SeriesFooter"
	_footer.custom_minimum_size.y = 166.0
	_footer.mouse_filter = MOUSE_FILTER_IGNORE
	_groups.get_parent().add_child(_footer)
	_sort_button.draw.connect(_draw_jump_icon)
	_layout.configure()
	theme_changed.connect(_refresh_palette, CONNECT_DEFERRED)


func open(receipt_directory: String) -> void:
	var directory := receipt_directory + "_workspace"
	if directory != _workspace_directory:
		_workspace_directory = directory
		_positions = [0, 0]
		_zoom_levels = [0, 1]
		_collapsed.clear()
		_query = ""
		_type = ""
		_series_filter = ""
		_rarity = -1
		_sort = 0
		_descending = false
		_mode.set_pressed_no_signal(false)
		_all_slots.set_pressed_no_signal(true)
	var data := Catalog.read()
	_cards.assign(data.cards)
	_series = data.series
	_by_id.clear()
	for card in _cards:
		_by_id[str(card.id)] = card
	_store = ReceiptStore.new(receipt_directory)
	var snapshot := _store.collection_snapshot()
	_progress = snapshot.progress
	_owned = snapshot.counts
	_first_seen = snapshot.first_seen
	var preferences := Workspaces.load_items(_workspace_directory, "preferences")
	var current: Dictionary = preferences[0] if not preferences.is_empty() else {}
	_favorites = current.get("favorites", [])
	_effects = current.get("effects", [])
	_all_slots.visible = _mode.button_pressed
	show()
	_render(_positions[int(_mode.button_pressed)], true)
	_present_legacy_awards.call_deferred()


func suspend() -> void:
	if _flair.visible:
		_close_effects()
	_positions[int(_mode.button_pressed)] = _scroll.scroll_vertical
	_clear_zoom()
	if _progress_panel.visible:
		_legacy_notice = false
		_progress_panel.dismiss()
		_close_progress()
	if _modal.visible:
		if _transition != null and _transition.is_valid():
			_transition.kill()
		_finish_modal_close()
	hide()


func resume() -> void:
	show()
	_refresh_visible.call_deferred()
	if is_instance_valid(_focus_return):
		_focus_return.grab_focus()
	_focus_return = null


func unlocked_templates() -> Array[String]:
	return _store.unlocked_templates() if _store != null else []


func _show_progress(series_id: String) -> void:
	_begin_progress()
	_progress_panel.present_progress(_progress, series_id)


func _present_legacy_awards() -> void:
	if not is_visible_in_tree() or _modal.visible or _progress_panel.visible:
		return
	var awards := _store.legacy_awards()
	if awards.is_empty():
		return
	_legacy_notice = true
	_begin_progress()
	_progress_panel.present_awards(awards, true)


func _begin_progress() -> void:
	_stop_jump()
	_hide_jumps()
	_scroll.reset_gesture()
	_progress_source = get_viewport().gui_get_focus_owner()
	_layout.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	modal_changed.emit(true)


func _close_progress() -> void:
	if _legacy_notice and _store.mark_legacy_awards_presented() != OK:
		push_warning("Could not confirm the collection backfill notice.")
	_legacy_notice = false
	_layout.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	modal_changed.emit(false)
	if is_instance_valid(_progress_source):
		_progress_source.grab_focus()
	_progress_source = null


func _locate_progress_row(series_id: String, first_slot: int) -> void:
	_query = ""
	_type = ""
	_rarity = -1
	_series_filter = ""
	_collapsed[series_id] = false
	_mode.set_pressed_no_signal(true)
	_all_slots.set_pressed_no_signal(true)
	_all_slots.show()
	_render(0)
	var version := _render_version
	await get_tree().process_frame
	await get_tree().process_frame
	if version != _render_version or not is_visible_in_tree() or not _series_grids.has(series_id):
		return
	var grid := _series_grids[series_id]
	var top := grid.get_global_rect().position.y - _scroll.get_global_rect().position.y
	_scroll.scroll_vertical += roundi(top + grid.offset_for_card(first_slot - 1))
	await get_tree().process_frame
	if version == _render_version:
		_refresh_visible()
		grid.materialize_card(first_slot - 1)


func set_content_insets(insets: Vector4) -> void:
	for body in [_layout, _flair]:
		body.offset_left = insets.x
		body.offset_top = insets.y
		body.offset_right = -insets.z
		body.offset_bottom = -insets.w
	_fit_modal()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed(&"ui_cancel"):
		return
	if _modal.visible:
		get_viewport().set_input_as_handled()
		_close_modal()
	elif _flair.visible:
		get_viewport().set_input_as_handled()
		_close_effects()


func _change_mode(catalog_mode: bool) -> void:
	_positions[int(not catalog_mode)] = _scroll.scroll_vertical
	_all_slots.visible = catalog_mode
	_render(_positions[int(catalog_mode)], true)


func _render(position: int, animate := false) -> void:
	_render_version += 1
	_clear_zoom()
	_clear(_groups)
	_grids.clear()
	_series_grids.clear()
	_section_headers.clear()
	_section_bodies.clear()
	_series_cards.clear()
	_visible_ids.clear()
	var total := int(_progress.get("total", 0))
	%OwnedTotal.text = str(total)
	%LifetimeProgressLabel.text = ProgressPanel.caption("lifetime") % total
	_lifetime_track.configure(total, _progress.get("milestones", []))
	var has_filters := not _query.is_empty() or not _type.is_empty() or _rarity >= 0 or not _series_filter.is_empty()
	%BackpackSearch.text = _text("search_active" if has_filters else "search")
	_update_catalog_chrome(has_filters)
	if _mode.button_pressed:
		_render_series()
	else:
		var visible := _owned_selection()
		if visible.is_empty():
			_groups.add_child(_label(_text("empty" if _owned.is_empty() else "no_matches"), true))
		else:
			_add_grid(_groups, visible, true)
	if animate:
		Motion.animate_in(_groups)
	_restore_scroll(position, _render_version)


func _draw() -> void:
	var frame := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	draw_rect(frame, Color("#e5eef6") if _light else Color("#182735"))


func _refresh_palette() -> void:
	if not is_inside_tree():
		return
	var light := get_theme_color(&"font_color", &"Label").get_luminance() < 0.4
	if light == _light:
		return
	_light = light
	_refresh_edges()
	queue_redraw()
	PackControls.circle(_sort_button, _light)
	_sort_button.queue_redraw()


func _refresh_edges() -> void:
	_edge.queue_redraw()
	_jumps.queue_redraw()
	for arrow: Button in _jumps.get_children():
		arrow.queue_redraw()


func _update_catalog_chrome(filtered: bool) -> void:
	var catalog := _mode.button_pressed
	_light = get_theme_color(&"font_color", &"Label").get_luminance() < 0.4
	queue_redraw()
	_groups.add_theme_constant_override(&"separation", 50 if catalog else 17)
	_layout.refresh(catalog, filtered)
	_scroll.get_v_scroll_bar().self_modulate.a = 0.12
	_refresh_edges()
	_sort_button.text = ""
	_sort_button.accessibility_name = _text("series_jump" if catalog else "sort")
	var order := TextCatalog.get_ui_text(StringName("collection.sort." + SORT_KEYS[_sort]))
	_sort_button.tooltip_text = _text("series_jump") if catalog else "%s  %s" % [order, "↓" if _descending else "↑"]
	_sort_button.accessibility_description = _sort_button.tooltip_text
	PackControls.circle(_sort_button, _light)
	_sort_button.queue_redraw()


func _draw_scroll_fade() -> void:
	var base := Color("#bed9ed") if _light else Color("#112333")
	var start := Color(base, 0.0)
	var end := Color(base, 0.79)
	var w := _edge.size.x
	var h := _edge.size.y
	if w > 0.0 and h > 0.0:
		_edge.draw_polygon([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)],
			[start, start, end, end])


func _draw_pager() -> void:
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#edf5fc", 0.95) if _light else Color("#304355", 0.95)
	surface.set_corner_radius_all(48)
	surface.shadow_size = 21
	surface.shadow_color = Color("#284365", 0.23)
	surface.shadow_offset = Vector2(-3, 9)
	_jumps.draw_style_box(surface, Rect2(Vector2.ZERO, _jumps.size))


func _draw_page_arrow(arrow: Button) -> void:
	var center := arrow.size * 0.5
	var direction := -1.0 if arrow.get_index() == 0 else 1.0
	center.y -= direction * 9
	var ink := Color("#8096ae") if _light else Color("#cedeed")
	if arrow.is_hovered() or arrow.button_pressed:
		ink = Color("#22b9ba")
	arrow.draw_polyline([center + Vector2(-16, -8 * direction), center + Vector2(0, 8 * direction),
		center + Vector2(16, -8 * direction)], ink, 5, true)


func _draw_jump_icon() -> void:
	var ink := Color("#40cfe1") if _light else Color("#85d8ee")
	_sort_button.draw_set_transform(_sort_button.size * 0.5)
	if _mode.button_pressed:
		_draw_catalog_icon(ink)
	else:
		_draw_sort_symbol(_sort_button, _sort, ink)
	var badge := Vector2(70, 0)
	_sort_button.draw_circle(badge, 23, Color("#52627b"), true, -1, true)
	var dir := -1.0 if _descending and not _mode.button_pressed else 1.0
	_sort_button.draw_line(badge + Vector2(0, 12 * dir), badge + Vector2(0, -10 * dir), Color.WHITE, 3, true)
	_sort_button.draw_polyline([badge + Vector2(-11, dir), badge + Vector2(0, -10 * dir),
		badge + Vector2(11, dir)], Color.WHITE, 3, true)


func _draw_sort_symbol(button: Button, index: int, ink: Color) -> void:
	match SORT_KEYS[index]:
		"number", "effect":
			button.draw_polyline([Vector2(-7,36), Vector2(-32,36), Vector2(-32,-39),
				Vector2(26,-39), Vector2(26,-5)], ink, 7, true)
			button.draw_rect(Rect2(-21, -26, 36, 26), ink, false, 5, true)
			if SORT_KEYS[index] == "number":
				for d in [10, 23]:
					button.draw_line(Vector2(5, d + 8), Vector2(36, d + 8), ink, 6, true)
					button.draw_line(Vector2(d + 7, 4), Vector2(d + 1, 43), ink, 6, true)
			else:
				button.draw_colored_polygon([Vector2(24,1), Vector2(30,16), Vector2(45,22),
					Vector2(30,27), Vector2(24,43), Vector2(18,27), Vector2(3,22), Vector2(18,16)], ink)
		"type":
			button.draw_arc(Vector2.ZERO, 38, 0, TAU, 48, ink, 6, true)
			var spokes := PackedVector2Array()
			for i in 12:
				spokes.append(Vector2.UP.rotated(TAU * i / 12.0) * (29 if i % 2 == 0 else 12))
			button.draw_colored_polygon(spokes, ink)
		"rarity":
			button.draw_polyline([Vector2(0,-38), Vector2(29,0), Vector2(0,38),
				Vector2(-29,0), Vector2(0,-38)], ink, 7, true)
		"acquired":
			button.draw_arc(Vector2.ZERO, 34, PI, TAU + 2.05, 46, ink, 6, true)
			button.draw_polyline([Vector2(-46,-9), Vector2(-34,3), Vector2(-22,-9)], ink, 5, true)
			button.draw_polyline([Vector2(0,-24), Vector2(0,0), Vector2(14,9)], ink, 6, true)
		"quantity":
			button.draw_rect(Rect2(-33,-39,56,70), ink, false, 6, true)
			button.draw_polyline([Vector2(34,-28), Vector2(34,41), Vector2(-20,41)], ink, 6, true)
			button.draw_rect(Rect2(-20,-25,30,18), ink, false, 5, true)
		"series", "favorite":
			button.draw_rect(Rect2(-28,-38,56,76), ink, false, 6, true)
			if SORT_KEYS[index] == "favorite":
				button.draw_polyline([Vector2(-13,-37),Vector2(-13,4),Vector2(0,-6),
					Vector2(13,4),Vector2(13,-37)], ink, 5, true)
			else:
				for y in [-23, -8, 7, 22]:
					button.draw_line(Vector2(-16, y), Vector2(16, y), ink, 5, true)


func _draw_catalog_icon(ink: Color) -> void:
	_sort_button.draw_rect(Rect2(-27, -32, 51, 72), ink, false, 5, true)
	_sort_button.draw_polyline(PackedVector2Array([Vector2(-27, -32), Vector2(-20, -43),
		Vector2(30, -36), Vector2(30, 30), Vector2(24, 40)]), ink, 4, true)
	_sort_button.draw_circle(Vector2(0, 4), 14, ink, false, 4, true)
	_sort_button.draw_line(Vector2(-25, 4), Vector2(-14, 4), ink, 4, true)
	_sort_button.draw_line(Vector2(14, 4), Vector2(24, 4), ink, 4, true)


func _render_series() -> void:
	for ordinal in _series.size():
		var section: Dictionary = _series[ordinal]
		var key := String(section.id)
		if not _series_filter.is_empty() and key != _series_filter:
			continue
		var list: Array[Dictionary] = []
		var total := 0
		var obtained := 0
		var special := 0
		for card in _cards:
			if card.get("series_id") != key:
				continue
			total += 1
			var count := int(_owned.get(card.id, 0))
			if count > 0:
				obtained += 1
				special += int(Booster.tier_of(card) >= 6)
			if _matches(card) and (_all_slots.button_pressed or count > 0):
				list.append(card)
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.series_number < b.series_number)
		var title := TextCatalog.get_ui_text(StringName(section.title_key))
		var summary := _text("series_progress") % [obtained, total, special]
		var header := SeriesHeader.new()
		_groups.add_child(header)
		header.configure(key, title, ordinal, obtained, total, special, summary,
			ProgressPanel.caption("title"), not _collapsed.get(key, false))
		header.pressed.connect(_toggle_series.bind(key))
		header.progress_requested.connect(_show_progress.bind(key))
		_section_headers.append(header)
		_series_cards[key] = list
		var body := VBoxContainer.new()
		_groups.add_child(body)
		_section_bodies[key] = body
	if _section_headers.is_empty():
		_groups.add_child(_label(_text("no_matches"), true))
	_sync_sections()


func _sync_sections() -> void:
	# Leave each header in place. Only the body of the changed section is mounted or removed.
	_grids.clear()
	_series_grids.clear()
	_visible_ids.clear()
	for header in _section_headers:
		var key := String(header.get_meta(&"series_id"))
		var body := _section_bodies[key]
		if _collapsed.get(key, false):
			body.hide()
			_clear(body)
			continue
		body.show()
		var list: Array[Dictionary] = _series_cards[key]
		if list.is_empty():
			if not body.get_child_count():
				body.add_child(_label(_text("no_matches"), true))
			continue
		var grid: VirtualGrid
		if not body.get_child_count():
			grid = _add_grid(body, list, false)
		else:
			grid = body.get_child(0) as VirtualGrid
			_index_grid(grid, list)
		_series_grids[key] = grid


func _add_grid(parent: Control, cards: Array[Dictionary], counts: bool) -> VirtualGrid:
	var grid := VirtualGrid.new()
	parent.add_child(grid)
	grid.configure(cards, _owned, _column_count(), counts)
	grid.card_pressed.connect(_open_detail)
	_index_grid(grid, cards)
	return grid


func _index_grid(grid: VirtualGrid, cards: Array[Dictionary]) -> void:
	_grids.append(grid)
	for card in cards:
		if int(_owned.get(card.id, 0)) > 0:
			_visible_ids.append(str(card.id))


func _column_count() -> int:
	return COLUMN_LEVELS[_zoom_levels[int(_mode.button_pressed)]]


func _zoom_allowed(point: Vector2) -> bool:
	if _modal.visible or _progress_panel.visible or _grids.is_empty():
		return false
	for control: Control in [_jumps, _sort_button, _scroll.get_v_scroll_bar()]:
		if control == _jumps and _jumps.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED:
			continue
		var local := control.get_global_transform_with_canvas().affine_inverse() * point
		if control.is_visible_in_tree() and Rect2(Vector2.ZERO, control.size).has_point(local):
			return false
	return true


func _zoom_grid(step: int, point: Vector2) -> void:
	_stop_jump()
	var mode := int(_mode.button_pressed)
	var level := clampi(_zoom_levels[mode] + step, 0, COLUMN_LEVELS.size() - 1)
	if level == _zoom_levels[mode]:
		return
	_stop_zoom_motion()
	if not _mode.button_pressed and _grids.size() == 1:
		var factor := _groups.offset_transform_scale
		var pivot := _groups.offset_transform_pivot_ratio * _groups.size
		var origin := _groups.global_position - _scroll.global_position + pivot
		var preview := Transform2D(0.0, factor, 0.0, origin * (Vector2.ONE - factor))
		_scroll.begin_reflow(_grids[0], _column_count(), preview)
	_groups.offset_transform_scale = Vector2.ONE
	if _zoom_anchor.is_empty():
		_zoom_anchor = _find_zoom_anchor(point)
	_zoom_levels[mode] = level
	_render_version += 1
	for grid in _grids:
		grid.set_columns(_column_count())
	_finish_zoom_layout(_render_version, point, step)


func _find_zoom_anchor(point: Vector2) -> Dictionary:
	var nearest := INF
	var anchor := {}
	for grid in _grids:
		var to_viewport := grid.get_global_transform_with_canvas()
		var local := to_viewport.affine_inverse() * point
		var index := grid.nearest_card(local)
		if index < 0:
			continue
		var bounds := grid.card_rect(index)
		var inside := local.clamp(bounds.position, bounds.end)
		var distance := local.distance_squared_to(inside)
		if distance < nearest:
			nearest = distance
			var fraction := (inside.y - bounds.position.y) / maxf(bounds.size.y, 1.0)
			anchor = {"grid": grid, "index": index, "fraction": fraction,
				"y": _scroll_y_at(to_viewport * inside)}
	return anchor


func _finish_zoom_layout(version: int, point: Vector2, step: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if version != _render_version or not is_visible_in_tree():
		return
	var anchor := _zoom_anchor
	_zoom_anchor = {}
	if not anchor.is_empty() and is_instance_valid(anchor.grid):
		var grid: VirtualGrid = anchor.grid
		var bounds := grid.card_rect(int(anchor.index))
		var at := grid.get_global_transform_with_canvas() * (bounds.position + Vector2(0, bounds.size.y * float(anchor.fraction)))
		_scroll.scroll_vertical += roundi(_scroll_y_at(at) - float(anchor.y))
	await get_tree().process_frame
	if version != _render_version or not is_visible_in_tree():
		return
	_refresh_visible()
	if not anchor.is_empty() and is_instance_valid(anchor.grid):
		(anchor.grid as VirtualGrid).materialize_card(int(anchor.index))
	if _scroll.play_reflow(_column_count()):
		return
	if not _previewing_zoom and _column_count() < COLUMN_LEVELS.back():
		_zoom_pivot(point)
		_groups.offset_transform_scale = Vector2.ONE * (1.07 if step > 0 else 0.94)
		_settle_zoom()


func _scroll_y_at(point: Vector2) -> float:
	return (_scroll.get_global_transform_with_canvas().affine_inverse() * point).y


func _preview_pinch(ratio: float, point: Vector2) -> void:
	if not _previewing_zoom:
		_hide_jumps()
	_previewing_zoom = true
	_stop_jump()
	_scroll.cancel_reflow()
	_stop_zoom_motion()
	_zoom_pivot(point)
	var scale_factor := clampf(lerpf(1.0, ratio, 0.78), 0.61, 1.32)
	_groups.offset_transform_scale = Vector2.ONE * scale_factor
	_refresh_visible()


func _finish_pinch() -> void:
	_previewing_zoom = false
	_settle_zoom()


func _zoom_pivot(point: Vector2) -> void:
	var local := _groups.get_global_transform_with_canvas().affine_inverse() * point
	_groups.offset_transform_pivot_ratio = (local / _groups.size.max(Vector2.ONE)).clamp(Vector2.ZERO, Vector2.ONE)


func _settle_zoom() -> void:
	_stop_zoom_motion()
	if _groups.offset_transform_scale.is_equal_approx(Vector2.ONE):
		return
	_zoom_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_zoom_motion.tween_property(_groups, ^"offset_transform_scale", Vector2.ONE, 0.14)
	_zoom_motion.tween_callback(_refresh_visible)


func _stop_zoom_motion() -> void:
	if _zoom_motion != null:
		_zoom_motion.kill()
		_zoom_motion = null


func _clear_zoom() -> void:
	_stop_jump()
	_hide_jumps()
	_scroll.reset_gesture()
	_stop_zoom_motion()
	_previewing_zoom = false
	_zoom_anchor.clear()
	_groups.offset_transform_scale = Vector2.ONE


func _restore_scroll(position: int, version: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if version == _render_version and is_visible_in_tree():
		_scroll.scroll_vertical = position
		_refresh_visible()


func _toggle_series(key: String) -> void:
	if _scroll.blocks_card_activation() or not _section_bodies.has(key):
		return
	var collapsed := not bool(_collapsed.get(key, false))
	_collapsed[key] = collapsed
	for header: SeriesHeader in _section_headers:
		if header.get_meta(&"series_id") == key:
			header.set_expanded(not collapsed)
			break
	_render_version += 1
	_clear_zoom()
	_sync_sections()
	_restore_scroll(_scroll.scroll_vertical, _render_version)


func _refresh_visible() -> void:
	if is_visible_in_tree():
		var bar := _scroll.get_v_scroll_bar()
		_jumps.visible = bar.max_value > bar.page
		if not _jumps.visible:
			_hide_jumps()
		var margin := clampf(get_viewport_rect().size.x - _browsing.get_global_rect().end.x, 0.0, 60.0)
		_jumps.position.x = _browsing.size.x + margin - _jumps.size.x
		_position_pager()
		var viewport := _scroll.get_global_rect()
		if _previewing_zoom and _groups.offset_transform_scale.x < 1.0:
			viewport = viewport.grow(viewport.size.y * 0.2)
		for grid in _grids:
			grid.refresh(viewport)


func _matches(card: Dictionary) -> bool:
	var matching_text := (_query.is_empty() or str(card.name).to_lower().contains(_query)
		or str(card.get("number", "")).contains(_query)
		or ("%03d" % int(card.get("series_number", 0))).contains(_query))
	if not matching_text:
		return false
	return ((_type.is_empty() or card.get("card_type") == _type)
		and (_rarity < 0 or Booster.tier_of(card) == _rarity)
		and (_series_filter.is_empty() or card.get("series_id") == _series_filter))


func _owned_selection() -> Array[Dictionary]:
	var visible: Array[Dictionary] = []
	for card in _cards:
		if int(_owned.get(card.id, 0)) <= 0 or not _matches(card):
			continue
		if SORT_KEYS[_sort] != "favorite" or str(card.id) in _favorites:
			visible.append(card)
	visible.sort_custom(_less_card)
	return visible


func _less_card(a: Dictionary, b: Dictionary) -> bool:
	var before: Variant = _sort_value(a)
	var after: Variant = _sort_value(b)
	if before == after:
		return _number_key(a) < _number_key(b)
	return before > after if _descending else before < after


func _number_key(card: Dictionary) -> String:
	return "%s/%04d/%s" % [str(card.get("series_id", "")), int(card.get("series_number", card.number)), card.id]


func _sort_value(card: Dictionary) -> Variant:
	match SORT_KEYS[_sort]:
		"type": return TYPE_KEYS.find(str(card.get("card_type", "")))
		"rarity": return Booster.tier_of(card)
		"acquired": return int(_first_seen.get(card.id, 0))
		"quantity": return int(_owned.get(card.id, 0))
		"series": return str(card.get("series_id", ""))
		"effect": return _effects.find(str(card.id))
		"favorite": return _favorites.find(str(card.id))
		_: return _number_key(card)


func _show_sort() -> void:
	if _mode.button_pressed:
		_open_drawer(_text("series_jump"), _sort_button)
		for section: Dictionary in _series:
			var choice := _add_button(_drawer_content, TextCatalog.get_ui_text(StringName(section.title_key)),
				_jump_to_series.bind(str(section.id)), false, 112)
			PackControls.pill(choice, _light)
	else:
		_open_drawer(_text("sort"), _sort_button)
		var row_height := clampf(_modal.size.y * 0.052, 84.0, 131.0)
		var selected := get_theme_stylebox(&"panel", &"NavCurrentPanel").duplicate() as StyleBoxFlat
		selected.bg_color = Color(0.286, 0.353, 0.451)
		selected.set_corner_radius_all(roundi(row_height * 0.5))
		selected.set_border_width_all(0)
		selected.content_margin_right = 96.0
		var empty := StyleBoxEmpty.new()
		empty.content_margin_right = 96.0
		for index in SORT_KEYS.size():
			var label := TextCatalog.get_ui_text(StringName("collection.sort." + SORT_KEYS[index]))
			var button := _add_button(_drawer_content,
				("%s   %s" % [label, "↓" if _descending else "↑"]) if index == _sort else label,
				_apply_sort.bind(index), false, row_height)
			button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			button.draw.connect(_draw_sort_row.bind(button, index))
			for state in [&"normal", &"pressed", &"hover", &"hover_pressed"]:
				button.add_theme_stylebox_override(state, selected if index == _sort else empty)
			if index == _sort:
				for color in [&"font_color", &"font_pressed_color", &"font_hover_color", &"font_focus_color"]:
					button.add_theme_color_override(color, Color.WHITE)
	_finish_drawer()


func _draw_sort_row(button: Button, index: int) -> void:
	button.draw_set_transform(Vector2(button.size.x - 52, button.size.y * 0.5), 0.0, Vector2.ONE * 0.56)
	_draw_sort_symbol(button, index, Color.WHITE if index == _sort else button.get_theme_color(&"font_color"))


func _apply_sort(index: int) -> void:
	_descending = not _descending if _sort == index else SORT_KEYS[index] in ["rarity", "quantity", "acquired", "effect"]
	_sort = index
	_render(0, true)
	_close_modal()


func _jump_to_series(key: String) -> void:
	_stop_jump()
	_collapsed[key] = false
	if not _section_bodies.has(key):
		_series_filter = key
		_render(0)
	else:
		_sync_sections()
	_close_modal()
	var version := _render_version
	await get_tree().process_frame
	await get_tree().process_frame
	if version != _render_version or not is_visible_in_tree():
		return
	for header: SeriesHeader in _section_headers:
		if header.get_meta(&"series_id") == key:
			header.set_expanded(true)
			var bar := _scroll.get_v_scroll_bar()
			var target := _scroll.scroll_vertical + header.global_position.y - _scroll.global_position.y
			_jump_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_jump_motion.tween_property(bar, ^"value", clampf(target, 0, maxf(0.0, bar.max_value - bar.page)), 0.26)
			return


func _on_scroll(_value: float) -> void:
	_refresh_visible.call_deferred()
	_show_jumps()


func _can_show_pager() -> bool:
	return _layout.is_visible_in_tree() and not _modal.visible and not _progress_panel.visible \
		and not _previewing_zoom and not _scroll.blocks_card_activation()


func _input(event: InputEvent) -> void:
	# Observe the full right edge without adding an input layer over the cards.
	if event.device == InputEvent.DEVICE_ID_EMULATION or not _jumps.visible or not _can_show_pager():
		return
	var pointer := MOUSE_POINTER
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		pointer = event.index
		if event is InputEventScreenTouch and (not event.pressed or event.canceled):
			_leave_edge(pointer)
			return
	elif not event is InputEventMouseMotion:
		return
	var at: Vector2 = _browsing.get_global_transform_with_canvas().affine_inverse() * event.position
	var edge := Rect2(_jumps.position.x - 32.0, 0, _jumps.size.x + 48.0, _browsing.size.y)
	if not edge.has_point(at):
		_leave_edge(pointer)
	elif not _edge_pointers.has(pointer):
		_edge_pointers[pointer] = true
		if event is InputEventScreenTouch:
			# Let the initial press hit its original target, never a hidden page arrow.
			_show_jumps.call_deferred()
		else:
			_show_jumps()


func _leave_edge(pointer: int) -> void:
	if _edge_pointers.erase(pointer) and _edge_pointers.is_empty():
		_show_jumps()


func _show_jumps() -> void:
	if not _can_show_pager() or not _jumps.visible:
		return
	if _jump_fade != null:
		_jump_fade.kill()
		_jump_fade = null
	_jumps.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_jumps.modulate.a = 1.0
	if _pager_pointer != NO_POINTER or not _edge_pointers.is_empty():
		return
	_jump_fade = create_tween()
	_jump_fade.tween_property(_jumps, ^"modulate:a", 0.0, 0.16).set_delay(1.0)
	_jump_fade.tween_callback(_hide_jumps)


func _hide_jumps() -> void:
	_edge_pointers.clear()
	_pager_pointer = NO_POINTER
	if _jump_fade != null:
		_jump_fade.kill()
		_jump_fade = null
	_jumps.modulate.a = 0.0
	_jumps.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED


func _pager_track() -> Vector2:
	# Freeze the top edge during a gesture, even as the header collapses.
	# Keep the lower edge above the sort button.
	var top := 0.0 if _pager_pointer == NO_POINTER else _pager_top - _browsing.position.y
	return Vector2(top, maxf(0.0, _scroll.size.y - _jumps.size.y - 192.0 - top))


func _position_pager() -> void:
	var track := _pager_track()
	_jumps.position.y = roundf(track.x + track.y * _scroll_fraction())


func _scroll_fraction() -> float:
	# Range.ratio includes the visible page, which also changes as the header folds.
	var bar := _scroll.get_v_scroll_bar()
	return bar.value / maxf(1.0, bar.max_value - bar.page)


func _pager_input(event: InputEvent, arrow: Button) -> void:
	var pointer := MOUSE_POINTER
	var motion := event is InputEventScreenDrag or event is InputEventMouseMotion
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		pointer = event.index
	elif event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
	elif not event is InputEventMouseMotion:
		return

	# Keep GUI capture on the original arrow. Consume pointer events before the
	# Button can page on release. Keyboard activation still uses pressed.
	arrow.accept_event()
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	# The thumb moves and the header folds, so measure in stable layout space.
	var point: Vector2 = _layout.get_global_transform().affine_inverse() * (arrow.get_global_transform() * event.position)
	if not motion and event.pressed and not event.canceled:
		if _pager_pointer != NO_POINTER:
			return
		_stop_jump()
		_scroll.scroll_vertical = _scroll.scroll_vertical
		_pager_pointer = pointer
		_pager_start = point
		_pager_top = _browsing.position.y
		_pager_ratio = _scroll_fraction()
		_pager_dragging = false
		_show_jumps()
	elif pointer == _pager_pointer:
		if motion:
			var delta := point.y - _pager_start.y
			if not _pager_dragging and absf(delta) < _scroll.scroll_deadzone:
				return
			_pager_dragging = true
			var bar := _scroll.get_v_scroll_bar()
			var fraction := clampf(_pager_ratio + delta / maxf(_pager_track().y, 1.0), 0.0, 1.0)
			bar.value = fraction * (bar.max_value - bar.page)
		else:
			_pager_pointer = NO_POINTER
			_position_pager()
			_show_jumps()
			if not _pager_dragging and not event.canceled and Rect2(Vector2.ZERO, arrow.size).has_point(event.position):
				arrow.pressed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_leave_edge(MOUSE_POINTER)
	if is_node_ready() and (what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,
			NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]
			or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree())):
		_hide_jumps()


func _stop_jump() -> void:
	if _pager_pointer != NO_POINTER:
		_hide_jumps()
	if _jump_motion != null:
		_jump_motion.kill()
		_jump_motion = null


func _jump(direction: int) -> void:
	_stop_jump()
	var scrollbar := _scroll.get_v_scroll_bar()
	var page := maxi(1, roundi(_scroll.size.y * 0.82))
	var target := clampf(scrollbar.value + page * direction, 0.0, scrollbar.max_value - scrollbar.page)
	_jump_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_jump_motion.tween_property(scrollbar, ^"value", target, 0.23)


func _show_search() -> void:
	_open_drawer(_text("search"), %BackpackSearch)
	var search := LineEdit.new()
	search.custom_minimum_size.y = 105
	search.placeholder_text = _text("search_prompt")
	search.text = _query
	search.clear_button_enabled = true
	search.add_theme_stylebox_override(&"normal", _search_field())
	search.add_theme_stylebox_override(&"focus", _search_field(true))
	search.add_theme_color_override(&"font_color", Color("#46596f") if _light else Color("#deebf9"))
	search.add_theme_color_override(&"font_placeholder_color", Color("#718499") if _light else Color("#94aec9"))
	search.add_theme_color_override(&"caret_color", Color("#26a3b6"))
	_drawer_content.add_child(search)
	var types := _filter_picker("type", _type)
	for key in TYPE_KEYS:
		_add_option(types, _type_label(key), key, _type)
	var tiers := _filter_picker("rarity", str(_rarity))
	for index in Booster.TIER_TEXT_KEYS.size():
		_add_option(tiers, TextCatalog.get_ui_text(Booster.TIER_TEXT_KEYS[index]), str(index), str(_rarity))
	var expansions := _filter_picker("series", _series_filter)
	for section: Dictionary in _series:
		_add_option(expansions, TextCatalog.get_ui_text(StringName(section.title_key)), str(section.id), _series_filter)
	var controls := HBoxContainer.new()
	_drawer_content.add_child(controls)
	var apply := func() -> void:
		_query = search.text.strip_edges().to_lower()
		_type = str(types.get_selected_metadata())
		_rarity = int(tiers.get_selected_metadata()) if tiers.selected > 0 else -1
		_series_filter = str(expansions.get_selected_metadata())
		_render(0, true)
		_close_modal()
	controls.add_theme_constant_override(&"separation", 32)
	var clear := _add_button(controls, _text("clear"), func() -> void:
		search.clear()
		types.select(0)
		tiers.select(0)
		expansions.select(0), true, 122)
	PackControls.pill(clear, _light)
	PackControls.pill(_add_button(controls, _text("apply"), apply, true, 122), _light, true)
	search.text_submitted.connect(func(_submitted: String) -> void: apply.call())
	_finish_drawer()
	search.grab_focus()


func _search_field(focused := false) -> StyleBoxFlat:
	var field := StyleBoxFlat.new()
	field.bg_color = Color("#f6fbff") if _light else Color("#364959")
	field.set_corner_radius_all(32)
	field.set_border_width_all(3 if focused else 2)
	field.border_color = Color("#57c6df") if focused else Color("#8ca3bb", 0.55)
	field.content_margin_left = 32
	field.content_margin_right = 32
	return field


func _filter_picker(key: String, current: String) -> OptionButton:
	_drawer_content.add_child(_label(_text(key)))
	var input := OptionButton.new()
	input.custom_minimum_size.y = 100
	input.fit_to_longest_item = false
	var field := _search_field()
	for state in [&"normal", &"hover", &"pressed"]:
		input.add_theme_stylebox_override(state, field)
	_drawer_content.add_child(input)
	_add_option(input, _text("all"), "", current)
	Motion.bind_reference_press(input)
	return input


func _add_option(input: OptionButton, label: String, key: String, current: String) -> void:
	input.add_item(label)
	var index := input.item_count - 1
	input.set_item_metadata(index, key)
	if key == current:
		input.select(index)


func _show_help() -> void:
	_open_drawer(_text("help"), %BackpackHelp)
	_drawer_content.add_child(_label(_text("help_body"), true))
	_finish_drawer()


func _show_effects() -> void:
	_clear_zoom()
	_layout.hide()
	_flair.open(_by_id, _owned, _effects, _save_effect)


func _show_effects_help() -> void:
	_open_drawer(_text("help"), %EffectsHelp)
	_drawer_content.add_child(_label(_text("effects_help"), true))
	_finish_drawer()


func _save_effect(id: String, enabled: bool) -> bool:
	if id not in _by_id or int(_owned.get(id, 0)) <= 0:
		return false
	return enabled == (id in _effects) or _save_pin(_effects, id)


func _close_effects() -> void:
	_flair.dismiss()
	_layout.show()
	Motion.animate_in(_layout, 0.15)
	if not _mode.button_pressed and SORT_KEYS[_sort] == "effect":
		_render(_scroll.scroll_vertical)
	else:
		_refresh_visible.call_deferred()
	(%BackpackShortcuts.get_child(3) as Button).grab_focus()


func _open_detail(id: String) -> void:
	if _scroll.blocks_card_activation() or not _by_id.has(id) or int(_owned.get(id, 0)) <= 0:
		return
	_detail_ids = _visible_ids.duplicate()
	if id not in _detail_ids:
		_detail_ids.assign([id])
	_present_modal(null)
	_drawer.hide()
	_detail.show()
	Motion.animate_in(_detail)
	_select_detail(id)
	%DetailClose.grab_focus()


func _select_detail(id: String) -> void:
	_detail_id = id
	var card: Dictionary = _by_id[id]
	%DetailTitle.text = str(card.name)
	var series_title := ""
	for section: Dictionary in _series:
		if section.id == card.get("series_id"):
			series_title = TextCatalog.get_ui_text(StringName(section.title_key))
			break
	%DetailInfo.text = _text("detail_info") % [series_title, int(card.get("series_number", 0)),
		_type_label(str(card.get("card_type", ""))), TextCatalog.get_ui_text(Booster.TIER_TEXT_KEYS[Booster.tier_of(card)]),
		int(_owned[id])]
	%DetailPrevious.disabled = _detail_ids.find(id) <= 0
	%DetailNext.disabled = _detail_ids.find(id) >= _detail_ids.size() - 1
	%DetailFavorite.set_pressed_no_signal(id in _favorites)
	%DetailEffect.set_pressed_no_signal(id in _effects)
	var face := _loader.get_cached_face(id)
	if face == null:
		face = Booster.load_card_face(card, true)
		_loader.request_face(card)
	_apply_face(face)


func _select_adjacent(direction: int) -> void:
	var index := _detail_ids.find(_detail_id) + direction
	if index >= 0 and index < _detail_ids.size():
		_select_detail(_detail_ids[index])
		Motion.animate_in(_preview)


func _apply_face(face: Texture2D) -> void:
	var tier := Booster.tier_of(_by_id[_detail_id])
	CardStyle.apply(_preview, face, tier)
	if _detail_id in _effects:
		_preview.set_foil_profile(Vector4(3, 0.56, 0.24, 1.0))
		_preview.set_lighting_layer_weights(Vector3(0.76, 0.60, 0.40))


func _on_face_ready(id: String, texture: Texture2D) -> void:
	if _detail.visible and _modal.visible and id == _detail_id:
		_apply_face(texture)


func _toggle_favorite() -> void:
	_toggle_pin(_favorites, %DetailFavorite)


func _toggle_effect() -> void:
	if _toggle_pin(_effects, %DetailEffect):
		_apply_face(_preview.card_face)


func _toggle_pin(values: Array, button: Button) -> bool:
	if _save_pin(values, _detail_id):
		return true
	button.set_pressed_no_signal(_detail_id in values)
	%DetailInfo.text = _text("write_error")
	return false


func _save_pin(values: Array, id: String) -> bool:
	var original := values.duplicate()
	if id in values:
		values.erase(id)
	else:
		values.append(id)
	var entries: Array[Dictionary] = [{"favorites": _favorites, "effects": _effects}]
	if Workspaces.save_items(_workspace_directory, "preferences", entries) == OK:
		return true
	values.assign(original)
	return false


func _open_drawer(title: String, source: Control) -> void:
	_present_modal(source, true)
	_detail.hide()
	_drawer.show()
	_clear(_drawer_content)
	var heading := _label(title)
	heading.theme_type_variation = &"PageTitle"
	heading.add_theme_font_size_override(&"font_size", 52)
	heading.custom_minimum_size.y = 100
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drawer_content.add_child(heading)


func _fit_modal() -> void:
	if not is_inside_tree() or not _modal.visible:
		return
	# The backpack is inset, but a sheet and its scrim cover the complete screen.
	var frame := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	_modal.position = frame.position
	_modal.size = frame.size
	_detail.position = _layout.position - frame.position
	_detail.size = _layout.size
	var safe_foot := 0.0
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		if safe.has_area():
			var bottom := _modal.get_screen_transform().affine_inverse() * Vector2(safe.end)
			safe_foot = maxf(0.0, frame.size.y - bottom.y)
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = Color("#edf5fa") if _light else Color("#243648")
	sheet.corner_radius_top_left = 66
	sheet.corner_radius_top_right = 66
	sheet.corner_detail = 16
	sheet.shadow_size = 26
	sheet.shadow_offset = Vector2(0, -6)
	sheet.shadow_color = Color("#385780", 0.20) if _light else Color(0, 0, 0, 0.24)
	sheet.content_margin_left = maxf(76.0, _detail.position.x)
	sheet.content_margin_right = maxf(76.0, frame.size.x - _detail.get_rect().end.x)
	sheet.content_margin_top = 26
	sheet.content_margin_bottom = maxf(48.0, safe_foot + 16)
	_drawer.add_theme_stylebox_override(&"panel", sheet)
	_drawer.offset_left = 0
	_drawer.offset_right = 0
	_drawer.offset_top = 0
	_drawer.offset_bottom = 0


func _finish_drawer() -> void:
	var close_button := _add_button(_drawer_content, "", _close_modal)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	PackControls.circle(close_button, _light)
	close_button.accessibility_name = _text("close")
	close_button.custom_minimum_size = Vector2(134, 134)
	close_button.draw.connect(_draw_modal_close.bind(close_button))
	# Wrapped help text has no width until the first layout pass. Let the panel
	# grow up from its bottom anchor once the text has been measured.
	_drawer.offset_top = -_drawer_content.get_combined_minimum_size().y if _focus_return == _sort_button else 0.0
	Motion.animate_reference_overlay(_drawer, _scrim, true, 0.0, 0.23)
	close_button.grab_focus()


func _draw_modal_close(button: Button) -> void:
	var center := button.size * 0.5
	for d in [Vector2(26, 26), Vector2(26, -26)]:
		button.draw_line(center - d, center + d, button.get_theme_color(&"font_color"), 6, true)


func _present_modal(source: Control, drawer := false) -> void:
	_stop_jump()
	_hide_jumps()
	_scroll.reset_gesture()
	if _transition != null and _transition.is_valid():
		_transition.kill()
	_focus_return = source
	_layout.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_flair.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_flair.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_modal.show()
	modal_changed.emit(true)
	_fit_modal()
	var material := _scrim.material as ShaderMaterial
	var light := get_theme_color(&"font_color", &"Label").get_luminance() < 0.40
	material.set_shader_parameter(&"tint", Color(0.55, 0.70, 0.74, 0.28) if light else Color(0.07, 0.11, 0.16, 0.46))
	if drawer:
		return
	material.set_shader_parameter(&"fade", 0.0)
	_transition = create_tween()
	_transition.tween_property(material, ^"shader_parameter/fade", 1.0, 0.18)


func _close_modal() -> void:
	if not _modal.visible or _modal.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED:
		return
	_modal.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_modal.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	if _transition != null and _transition.is_valid():
		_transition.kill()
	if _drawer.visible:
		Motion.animate_reference_overlay_exit(_drawer, _scrim, _finish_modal_close, false)
		return
	_transition = create_tween()
	_transition.tween_property(_scrim.material, ^"shader_parameter/fade", 0.0, 0.16)
	_transition.finished.connect(_finish_modal_close)


func _finish_modal_close() -> void:
	Motion.cancel_overlay_motion(_drawer)
	var last := _detail_id
	_modal.hide()
	_modal.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_modal.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	modal_changed.emit(false)
	_drawer.hide()
	_detail.hide()
	_detail_id = ""
	_preview.set_sample(null, Rect2())
	_layout.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_flair.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_flair.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if not last.is_empty() and not _mode.button_pressed and SORT_KEYS[_sort] in ["favorite", "effect"]:
		_render(_scroll.scroll_vertical)
	elif is_instance_valid(_focus_return):
		_focus_return.grab_focus()
	elif not last.is_empty():
		for grid in _grids:
			grid.focus_card(last)
	_focus_return = null


func _on_scrim_input(event: InputEvent) -> void:
	if ((event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
			or (event is InputEventScreenTouch and event.pressed and not event.canceled)):
		_scrim.accept_event()
		_close_modal()


func _request_workspace(kind: String) -> void:
	_focus_return = get_viewport().gui_get_focus_owner()
	workspace_requested.emit(kind, _cards, _owned, _workspace_directory)


func _add_button(parent: Control, caption: String, action: Callable, expand := false, height := 90.0) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = height
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if expand:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	_bind(button, action)
	return button


func _bind(button: BaseButton, action: Callable) -> void:
	Motion.bind_reference_press(button)
	button.pressed.connect(action)


func _label(caption: String, wrap := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.theme_type_variation = &"SecondaryLabel"
	label.custom_minimum_size.y = 54
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _type_label(key: String) -> String:
	return TextCatalog.get_ui_text(StringName("collection.type." + key)) if key in TYPE_KEYS else _text("unknown")


func _text(key: String) -> String:
	return TextCatalog.get_ui_text(StringName("collection.backpack." + key))
