extends Control

signal closed
signal workspace_chrome_changed(show_navigation: bool, navigation_enabled: bool)

const Booster := preload("res://game/cards/openpack_booster.gd")
const CardPreview := preload("res://game/cards/card_preview.gd")
const CardPreviewScene := preload("res://game/cards/card_preview.tscn")
const CardStyle := preload("res://game/ui/components/openpack_card_style.gd")
const ShowcaseSkin := preload("res://game/ui/components/collection_showcase_skin.gd")
const Studio := preload("res://assets/vfx/collection_showcase_studio.gdshader")
const Flair := preload("res://game/ui/components/collection_flair_sheet.gd")
const Frame := preload("res://game/ui/components/collection_showcase_frame.gd")
const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const Modal := preload("res://game/ui/components/collection_modal.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const Workspaces := preload("res://game/cards/collection_workspaces.gd")

enum Page { LIST, EDIT, TEMPLATES, PICKER, PREVIEW, CARD }
const ALBUM_CAPACITY := 30
const BOARD_LIST_CAPACITY := 15
const DESIGN_HEIGHT := 2436.0
const DESIGN_WIDTH := 1125.0
const CONTENT_WIDTH := 1029.0
const EDITOR_SLOT_HEIGHT := 454.0
const EDITOR_ACTION_HEIGHT := 130.0
const BOARD_FRAME_SIZE := Vector2(964.0, 1242.0)
const EFFECT_SHEET_BOUNDS := Rect2(0.0, 0.509, 1.0, 0.478)
const TITLE_LENGTH := 36

@onready var _background: ColorRect = %Backdrop
@onready var _back: Button = %Back
@onready var _header: HBoxContainer = %Header
@onready var _heading: Label = %Heading
@onready var _header_actions: HBoxContainer = %HeaderActions
@onready var _safe_area: MarginContainer = %SafeArea
@onready var _picker_tools: VBoxContainer = %PickerTools
@onready var _scroll: ScrollContainer = %Scroll
@onready var _body: VBoxContainer = %Body
@onready var _actions: HBoxContainer = %Actions
@onready var _footer: VBoxContainer = %Footer
@onready var _list_footer_reserve: Control = %ListFooterReserve
@onready var _status: Label = %Status
@onready var _modal: Modal = %ShowcaseModal
@onready var _cover_overlay: Control = %CoverOverlay
@onready var _cover_panel: Control = %CoverPanel
@onready var _cover_grid: GridContainer = %CoverGrid
@onready var _cover_heading: Label = %CoverHeading
@onready var _cover_close: Button = %CoverClose
@onready var _preview_edit: Button = %ShowcasePreviewEdit
@onready var _effect_preview: ColorRect = %EffectPreview

@onready var _spectrum: TextureRect = %Spectrum
@onready var _veil: Button = %ShowcaseVeil
@onready var _top: Button = %ShowcaseReturnTop
@onready var _immersive: Button = %IllustrationHint

var _skin := ShowcaseSkin.new()
var _controls_hidden := false
var _studio := ShaderMaterial.new()
var _jump: Tween
var _kind := "albums"
var _directory := ""
var _catalog: Array[Dictionary] = []
var _cards: Dictionary = {}
var _owned: Dictionary = {}
var _faces: Dictionary = {}
var _available_templates: Array[String] = []
var _items: Array[Dictionary] = []
var _draft: Dictionary = {}
var _preview_item: Dictionary = {}
var _edit_index := -1
var _delete_id := ""
var _pending_effect_slot := -1
var _editor_return := Page.LIST
var _managing_list := false
var _active_slot := 0
var _page := Page.LIST
var _scroll_offsets: Dictionary = {}
var _pending_template := ""
var _template_warning: Label
var _template_apply: Button
var _template_buttons: Dictionary = {}
var _cover_closing := false
var _pick_cover := false
var _pick_bulk := false
var _picked_cover := ""
var _picked_slots: Array[String] = []
var _picker_controls: Dictionary = {}
var _picker_grid: GridContainer
var _picker_empty: Label
var _picker_progress: Label
var _picker_apply: Button
var _detail_card := ""
var _detail_effect := false
var _detail_back := Page.PREVIEW


func _ready() -> void:
	_back.pressed.connect(_go_back)
	Interaction.bind_reference_press(_back)
	_cover_close.pressed.connect(_dismiss_album_templates)
	Interaction.bind_reference_press(_cover_close)
	_preview_edit.pressed.connect(_edit_preview)
	Interaction.bind_reference_press(_preview_edit)
	_modal.confirmed.connect(_delete_confirmed)
	_modal.choice_selected.connect(_apply_board_effect)
	_modal.cancelled.connect(_clear_modal_intent)
	_modal.visibility_changed.connect(_emit_workspace_chrome)
	_scroll.get_v_scroll_bar().value_changed.connect(_refresh_picker_art.unbind(1))
	_scroll.resized.connect(_refresh_picker_art)
	resized.connect(_update_layout_geometry)
	_studio.shader = Studio
	_veil.pressed.connect(_hide_controls)
	_immersive.pressed.connect(_hide_controls)
	_top.pressed.connect(_jump_to_top)
	for button in [_veil, _immersive, _top]:
		Interaction.bind_reference_press(button)
	_scroll.get_v_scroll_bar().value_changed.connect(_update_jump.unbind(1))
	_scroll.scroll_started.connect(_stop_jump)
	var ribbon := GradientTexture1D.new()
	ribbon.gradient = Gradient.new()
	for i in ShowcaseSkin.RAINBOW.size():
		var t := float(i) / (ShowcaseSkin.RAINBOW.size() - 1)
		if i == 0 or i == ShowcaseSkin.RAINBOW.size() - 1:
			ribbon.gradient.set_color(0 if i == 0 else ribbon.gradient.get_point_count() - 1, ShowcaseSkin.RAINBOW[i])
		else:
			ribbon.gradient.add_point(t, ShowcaseSkin.RAINBOW[i])
	_spectrum.texture = ribbon
	_cover_panel.set_meta(ShowcaseSkin.ROLE, "sheet")
	_skin.style_button(_back, "back")
	_skin.style_button(_cover_close, "close")
	_skin.style_button(_preview_edit, "pill")
	_skin.style_button(_veil, "pill")
	_skin.style_button(_top, "top")
	_skin.style_button(_immersive, "index")
	_refresh_background()
	hide()


func open(catalog: Array[Dictionary], owned: Dictionary, storage_directory: String, kind: String,
		unlocked_templates: Array[String] = []) -> void:
	if kind != "albums" and kind != "boards":
		push_error("Unsupported showcase kind: %s" % kind)
		return
	_kind = kind
	_available_templates = Frame.available_templates(kind, unlocked_templates)
	_directory = storage_directory
	_catalog = catalog.duplicate()
	_owned = owned.duplicate()
	_cards.clear()
	_faces.clear()
	for card in _catalog:
		var id := String(card.get("id", ""))
		if not id.is_empty():
			_cards[id] = card
	_items = Workspaces.load_items(_directory, _kind)
	for index in _items.size():
		_items[index] = _normalize(_items[index])
	_draft.clear()
	_preview_item.clear()
	_managing_list = false
	_edit_index = -1
	_clear_modal_intent()
	_scroll_offsets.clear()
	_page = Page.LIST
	show()
	_render()
	Interaction.animate_in(_safe_area, 0.18)
	_back.grab_focus()
	_emit_workspace_chrome()


func close() -> void:
	if not visible:
		return
	_stop_jump()
	_modal.dismiss()
	_dismiss_album_templates(false)
	_clear_modal_intent()
	hide()
	_emit_workspace_chrome()
	_clear(_body)
	_clear(_actions)
	_clear(_header_actions)
	_clear(_picker_tools)
	_picker_controls.clear()
	_picker_apply = null
	_template_buttons.clear()
	_catalog = []
	_cards.clear()
	_owned.clear()
	_faces.clear()
	_items.clear()
	_available_templates.clear()
	_draft.clear()
	_preview_item.clear()
	_picked_slots.clear()
	closed.emit()


func _normalize(item: Dictionary) -> Dictionary:
	var normalized := item.duplicate(true)
	var template := String(item.get("template", ""))
	if not Frame.is_template_for_kind(template, _kind):
		template = _available_templates[0]
	normalized["template"] = template
	var stored_slots: Array = item.get("slots", []) if item.get("slots", []) is Array else []
	var stored_effects: Array = item.get("effects", []) if item.get("effects", []) is Array else []
	var layout := ""
	if not _is_album() and Frame.is_reward_template(template):
		layout = String(item.get("board_layout", ""))
		if not Frame.BOARD_TEMPLATES.has(layout):
			layout = Frame.BOARD_TEMPLATES[clampi(stored_slots.size() - 1, 0, Frame.BOARD_TEMPLATES.size() - 1)]
		normalized["board_layout"] = layout
	else:
		normalized.erase("board_layout")
	var capacity := Frame.capacity(template, layout)
	var slots: Array[String] = []
	slots.resize(capacity)
	var effects: Array[bool] = []
	effects.resize(capacity)
	for index in mini(capacity, stored_slots.size()):
		if stored_slots[index] is String:
			slots[index] = stored_slots[index]
	for index in mini(capacity, stored_effects.size()):
		effects[index] = stored_effects[index] is bool and bool(stored_effects[index])
	normalized["slots"] = slots
	normalized["effects"] = effects
	normalized["cover"] = String(item.get("cover", "")) if item.get("cover", "") is String else ""
	if not normalized.get("title") is String or String(normalized["title"]).strip_edges().is_empty():
		normalized["title"] = _text("default_album" if _is_album() else "default_board")
	return normalized


func _is_album() -> bool:
	return _kind == "albums"


func _current_board_layout() -> String:
	return Frame.layout_template(String(_draft.get("template", "")), String(_draft.get("board_layout", "")))


func _text(key: String, fields: Dictionary = {}) -> String:
	return TextCatalog.get_ui_text(StringName("collection.showcase." + key)).format(fields)


func _go_back() -> void:
	if _controls_hidden:
		_restore_controls()
		return
	if _cover_overlay.visible:
		_dismiss_album_templates()
		return
	match _page:
		Page.LIST:
			close()
		Page.EDIT:
			_draft = {}
			_set_page(_editor_return)
		Page.TEMPLATES:
			if String(_draft.get("template", "")).is_empty():
				_draft = {}
				_set_page(Page.LIST)
			else:
				_set_page(Page.EDIT)
		Page.PICKER:
			_return_to_editor_from_picker()
		Page.PREVIEW:
			_preview_item = {}
			_set_page(Page.LIST)
		Page.CARD:
			_set_page(_detail_back)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _modal.visible:
			_modal.cancel()
		else:
			_go_back()


func _set_page(next: Page, focus_name := "") -> void:
	_stop_jump()
	_scroll_offsets[_page] = _scroll.scroll_vertical
	_page = next
	_render()
	Interaction.animate_in(_safe_area, 0.17 if next == Page.PREVIEW else 0.12)
	_emit_workspace_chrome()
	if not focus_name.is_empty():
		_focus_named.call_deferred(focus_name)


func _emit_workspace_chrome() -> void:
	var show_navigation := visible and _page == Page.LIST
	workspace_chrome_changed.emit(show_navigation, show_navigation and not _modal.visible)


func _render() -> void:
	_restore_controls()
	_status.hide()
	_clear(_body)
	_clear(_actions)
	_clear(_header_actions)
	_clear(_picker_tools)
	_picker_tools.hide()
	_picker_controls.clear()
	_template_buttons.clear()
	_template_apply = null
	_template_warning = null
	_preview_edit.hide()
	_back.visible = _page in [Page.LIST, Page.TEMPLATES, Page.PICKER]
	_back.text = _text("back")
	_back.accessibility_name = _back.text
	_cover_close.accessibility_name = _text("close")
	_top.accessibility_name = _text("top")
	_top.tooltip_text = _top.accessibility_name
	_header.visible = _page != Page.PREVIEW
	_spectrum.visible = _page in [Page.LIST, Page.TEMPLATES, Page.PICKER]
	_veil.visible = _page == Page.PREVIEW and _is_album()
	_veil.text = _text("hide_controls")
	_immersive.visible = _page == Page.PREVIEW
	_immersive.accessibility_name = _veil.text
	_immersive.tooltip_text = _veil.text
	_top.hide()
	_safe_area.get_node("Shell").add_theme_constant_override(&"separation",
		-149 if _page == Page.PREVIEW and _is_album() else 24)
	_heading.visible = _page != Page.EDIT
	_heading.add_theme_font_size_override(&"font_size", 54 if size.x > 800 else 42)
	_heading.add_theme_color_override(&"font_color", _skin.ink)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _page == Page.PICKER else HORIZONTAL_ALIGNMENT_LEFT
	_list_footer_reserve.visible = _page == Page.LIST
	var album_preview := _page == Page.PREVIEW and _is_album()
	var body_gap := 48 if _page == Page.LIST else 24
	_body.add_theme_constant_override(&"separation", 0 if album_preview else body_gap)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_update_layout_geometry()
	match _page:
		Page.LIST:
			_render_list()
		Page.EDIT:
			_render_editor()
		Page.TEMPLATES:
			_render_templates()
		Page.PICKER:
			_render_picker()
		Page.PREVIEW:
			_render_preview()
		Page.CARD:
			_render_card_detail()
	_paint_stage()
	_actions.visible = _actions.get_child_count() > 0
	_header_actions.visible = _header_actions.get_child_count() > 0
	_header_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _page == Page.EDIT else Control.SIZE_FILL
	_restore_scroll.call_deferred(_page, int(_scroll_offsets.get(_page, 0)))
	_update_layout_geometry()


func _update_layout_geometry() -> void:
	var compact := size.y < 1480.0
	var standard_side := minf(48.0, size.x * 0.043)
	var album_preview := _page == Page.PREVIEW and _is_album()
	var side := 0.0 if album_preview else standard_side
	var top := 50.0 if _page == Page.PICKER else 62.0
	var bottom := 45.0
	if _page == Page.PREVIEW:
		top = 0.0
	if compact:
		top *= 0.6
		bottom *= 0.6
	if OS.has_feature("mobile"):
		var safe_rect := DisplayServer.get_display_safe_area()
		if safe_rect.has_area():
			var local := get_screen_transform().affine_inverse()
			var start := local * Vector2(safe_rect.position)
			var finish := local * Vector2(safe_rect.end)
			side = maxf(side, maxf(start.x, size.x - finish.x))
			top = maxf(top, start.y)
			bottom = maxf(bottom, size.y - finish.y)
	var page_width := DESIGN_WIDTH if album_preview else CONTENT_WIDTH
	var centered_side := maxf(side, (size.x - page_width) * 0.5)
	for edge in [&"margin_left", &"margin_right"]:
		_safe_area.add_theme_constant_override(edge, roundi(centered_side))
	_safe_area.add_theme_constant_override(&"margin_top", roundi(top))
	_safe_area.add_theme_constant_override(&"margin_bottom", roundi(bottom))
	var header_height := 140.0 if _page in [Page.LIST, Page.TEMPLATES] else 88.0
	_header.custom_minimum_size.y = header_height * (0.68 if compact else 1.0)
	_back.custom_minimum_size = Vector2(96, 96) if compact else Vector2(132, 130)
	_spectrum.offset_top = top + _header.custom_minimum_size.y + (72 if _page == Page.PICKER and not _pick_cover else 10)
	_spectrum.offset_bottom = _spectrum.offset_top + 9.0
	_footer.add_theme_constant_override(&"separation", 22 if compact else 44)
	_actions.add_theme_constant_override(&"separation", 24 if compact else 46)
	_list_footer_reserve.custom_minimum_size.y = 52.0 if compact else 80.0
	var header_side := minf(standard_side + centered_side, size.x * 0.45) if album_preview else centered_side
	_preview_edit.offset_right = -header_side
	_preview_edit.offset_left = -header_side - minf(274.0, _content_width() * 0.52)
	_preview_edit.offset_top = maxf(top, 48.0 if compact else 71.0)
	_preview_edit.offset_bottom = _preview_edit.offset_top + 72.0
	_immersive.position = Vector2(header_side, _preview_edit.offset_top)
	_veil.offset_right = -header_side
	_veil.offset_left = _veil.offset_right - minf(274.0, size.x * 0.30)
	_veil.offset_bottom = -bottom - 26.0
	_veil.offset_top = _veil.offset_bottom - 76.0
	_top.offset_right = -standard_side
	_top.offset_left = _top.offset_right - _back.custom_minimum_size.x
	_top.offset_bottom = -bottom
	_top.offset_top = _top.offset_bottom - _back.custom_minimum_size.y
	_cover_panel.offset_left = centered_side - side
	_cover_panel.offset_right = side - centered_side
	_cover_panel.offset_bottom = -maxf(0.0, bottom - 16.0)
	_update_scaled_sizes(_body)
	if _cover_overlay.visible:
		_update_scaled_sizes(_cover_grid)
	var cover_button := _body.find_child("ShowcaseCoverTemplate", true, false) as Button
	if cover_button != null:
		_layout_cover_width(cover_button)
	var title_field := _body.find_child("ShowcaseTitle", true, false) as LineEdit
	if title_field != null:
		title_field.custom_minimum_size.x = minf(894.0, _content_width())
	if _actions.get_child_count() == 1 and _page in [Page.PICKER, Page.TEMPLATES]:
		(_actions.get_child(0) as Control).custom_minimum_size.x = minf(493.0, _content_width())
	var pick_cards := _header_actions.get_node_or_null("ShowcaseAddCards") as Button
	if pick_cards != null:
		pick_cards.custom_minimum_size.x = minf(295.0, _content_width() * 0.32)
	var privacy := _header_actions.get_node_or_null("ShowcasePrivacy") as Button
	if privacy != null:
		privacy.custom_minimum_size.x = minf(326.0, _content_width() * 0.30)
		privacy.add_theme_font_size_override(&"font_size", 29 if compact else 35)
		pick_cards.add_theme_font_size_override(&"font_size", 28 if compact else 40)
	var change := _body.find_child("ShowcaseChangeCover", true, false) as Button
	if change != null:
		for button: Button in change.get_parent().get_children():
			button.add_theme_font_size_override(&"font_size", 26 if compact else 32)
			button.custom_minimum_size.y = 56 if compact else 72
	var remove := _header_actions.get_node_or_null("ShowcaseDelete") as Button
	if remove != null:
		remove.custom_minimum_size.x = minf(140.0, _content_width() * 0.20)


func _restore_scroll(expected: Page, offset: int) -> void:
	if visible and _page == expected:
		_scroll.scroll_vertical = offset
		_update_jump()


func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _render_list() -> void:
	_heading.text = _text(_kind)
	var edit := _button("edit", _toggle_manage, 72.0)
	edit.name = "ShowcaseManageList"
	edit.custom_minimum_size.x = minf(274.0, _content_width() * 0.30)
	if _managing_list:
		edit.text = _text("cancel")
		_skin.style_button(edit, "primary")
		edit.add_theme_font_size_override(&"font_size", 35)
	edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	edit.toggle_mode = true
	edit.set_pressed_no_signal(_managing_list)
	_header_actions.add_child(edit)
	var help := _button("local_only", _show_help, 104.0)
	help.text = TextCatalog.get_ui_text(&"collection.backpack.help")
	help.custom_minimum_size.x = 104
	help.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skin.style_button(help, "help")
	_header_actions.add_child(help)
	var counter := PanelContainer.new()
	counter.set_meta(ShowcaseSkin.ROLE, "sheet")
	counter.add_theme_stylebox_override(&"panel", ShowcaseSkin.box(_skin.paper, 30, 27))
	counter.custom_minimum_size.y = 126.0
	var total := _text("album_total" if _is_album() else "board_total", {
		"count": _items.size(), "capacity": BOARD_LIST_CAPACITY})
	var info := _label(total, &"SecondaryLabel")
	info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 25)
	line.add_child(_spacer(0.0))
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override(&"font_size", 39)
	line.add_child(info)
	var local := _button("local_only", _show_help, 72.0)
	local.size_flags_horizontal = Control.SIZE_SHRINK_END
	local.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	local.custom_minimum_size.x = minf(244.0, _content_width() * 0.30)
	line.add_child(local)
	line.add_child(_spacer(0.0))
	counter.add_child(line)
	_body.add_child(counter)
	var grid := _grid()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 42)
	_body.add_child(grid)
	var create_tile := VBoxContainer.new()
	create_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(create_tile)
	var create := _button("new_album" if _is_album() else "new_board", _edit_item.bind(-1))
	_scale_on_resize(create, Vector2(0, 638))
	create.name = "ShowcaseCreateTile"
	create.accessibility_name = create.text
	var caption := _label(create.text, &"SecondaryLabel")
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	create.text = "+"
	_skin.style_button(create, "create")
	create.disabled = not _is_album() and _items.size() >= BOARD_LIST_CAPACITY
	create_tile.add_child(create)
	create_tile.add_child(caption)
	if _items.is_empty():
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(spacer)
	for index in _items.size():
		grid.add_child(_make_list_item(_items[index], index))


func _show_help() -> void:
	var help := _text("album_help" if _is_album() else "board_help")
	_modal.present_confirmation(_text(_kind), help, _text("close"), "", _safe_area)
	_modal.get_node("%Confirm").hide()


func _toggle_manage() -> void:
	_managing_list = not _managing_list
	_scroll_offsets[Page.LIST] = _scroll.scroll_vertical
	_render()
	_focus_named.call_deferred("ShowcaseManageList")


func _make_list_item(item: Dictionary, index: int) -> VBoxContainer:
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override(&"separation", 9)
	var handler := _edit_item.bind(index) if _managing_list else _open_preview.bind(item)
	var open_tile := _button("edit" if _managing_list else "preview", handler)
	_scale_on_resize(open_tile, Vector2(0, 638))
	_skin.style_button(open_tile, "saved")
	open_tile.name = "ShowcaseSavedTile%d" % index
	open_tile.accessibility_name = String(item["title"])
	open_tile.text = ""
	fields.add_child(open_tile)
	var thumbnail := _make_album_cover(item, false) if _is_album() else _make_board(item, 238.0, false, false)
	open_tile.add_child(thumbnail)
	_anchor(thumbnail, Rect2(0.16, 0.13, 0.68, 0.67) if _is_album() else Rect2(0.19, 0.065, 0.59, 0.79))
	if not _is_album():
		thumbnail.rotation = 0.108
		thumbnail.anchor_left += 0.05
		thumbnail.anchor_right += 0.05
	var name := _label(String(item["title"]))
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fields.add_child(name)
	var count := _label(_item_description(item), &"SecondaryLabel")
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fields.add_child(count)
	var faces := HBoxContainer.new()
	faces.add_theme_constant_override(&"separation", 8)
	faces.alignment = BoxContainer.ALIGNMENT_END
	for id: String in item["slots"]:
		if _cards.has(id):
			var face := _texture(_face(id))
			_scale_on_resize(face, Vector2(106, 148))
			faces.add_child(face)
		if faces.get_child_count() == 3:
			break
	if faces.get_child_count() > 0:
		open_tile.add_child(faces)
		_anchor(faces, Rect2(0.06, 0.696, 0.88, 0.24))
	else:
		faces.free()
	return fields


func _item_description(item: Dictionary) -> String:
	var slots: Array[String] = item["slots"]
	return _text("cards_count", {"count": _filled(slots), "capacity": slots.size()})


func _edit_item(index: int) -> void:
	_edit_index = index
	_editor_return = _page if _page == Page.PREVIEW else Page.LIST
	_active_slot = 0
	_scroll_offsets.erase(Page.EDIT)
	_scroll_offsets.erase(Page.TEMPLATES)
	if index >= 0:
		_draft = _items[index].duplicate(true)
	else:
		_draft = _normalize({
			"id": Workspaces.new_id(),
			"title": _text("default_album" if _is_album() else "default_board"),
		})
		if not _is_album():
			_draft["template"] = ""
			_open_templates()
			return
	_set_page(Page.EDIT)


func _render_editor() -> void:
	var local := _button("local_only", _show_help, 72.0)
	local.name = "ShowcasePrivacy"
	local.custom_minimum_size.x = minf(326.0, _content_width() * 0.33)
	local.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	local.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skin.style_button(local, "lock")
	_header_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_actions.add_child(local)
	var space := _spacer(0.0)
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_actions.add_child(space)
	var slots: Array[String] = _draft["slots"]
	var target := slots.find("") if _is_album() else _active_slot
	var place := _button("choose_card", _begin_picker.bind(target), 72.0)
	_skin.style_button(place, "counter")
	place.name = "ShowcaseAddCards"
	place.text = _item_description(_draft) + " +"
	place.accessibility_name = _text("choose_card") + " " + _item_description(_draft)
	place.custom_minimum_size.x = minf(295.0, _content_width() * 0.32)
	place.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	place.disabled = target < 0
	if _edit_index >= 0:
		var remove := _button("delete", _request_delete.bind(_edit_index), 72.0)
		remove.name = "ShowcaseDelete"
		remove.add_theme_font_size_override(&"font_size", 31)
		remove.custom_minimum_size.x = minf(140.0, _content_width() * 0.27)
		remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_header_actions.add_child(remove)
	_header_actions.add_child(place)
	if _is_album():
		_render_album_cover()
		_body.add_child(_spacer(4.0))
		_body.add_child(_title_field())
		_render_album_editor()
	else:
		_render_board_editor()
	_action("cancel", _go_back).custom_minimum_size.y = EDITOR_ACTION_HEIGHT
	var save := _action("save", _save_draft)
	save.custom_minimum_size.y = EDITOR_ACTION_HEIGHT
	if _filled(_draft["slots"]) == 0:
		save.disabled = true
		save.tooltip_text = _text("needs_card")


func _title_field() -> LineEdit:
	var name_edit := _line_edit(_text("default_album" if _is_album() else "default_board"))
	name_edit.name = "ShowcaseTitle"
	name_edit.accessibility_name = _text("name")
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.add_theme_font_size_override(&"font_size", 42)
	name_edit.text = String(_draft["title"])
	name_edit.max_length = TITLE_LENGTH
	name_edit.text_changed.connect(_update_title)
	name_edit.custom_minimum_size = Vector2(minf(894.0, _content_width()), 102.0)
	name_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return name_edit


func _template_button() -> Button:
	var template_button := _button("choose_template", _open_templates, 82.0)
	template_button.text = "%s · %s" % [_text("template"), _text(String(_draft["template"]))]
	return template_button


func _update_title(value: String) -> void:
	_draft["title"] = value


func _render_album_cover() -> void:
	var row := Control.new()
	_scale_on_resize(row, Vector2(0, 501))
	var template := _template_button()
	_skin.style_button(template, "blank")
	template.name = "ShowcaseCoverTemplate"
	template.custom_minimum_size = Vector2.ZERO
	template.accessibility_name = template.text
	template.tooltip_text = template.text
	template.text = ""
	var cover := _make_album_cover(_draft, true)
	cover.custom_minimum_size = Vector2.ZERO
	template.add_child(cover)
	_anchor(cover, Rect2(0.0, 0.0, 1.0, 1.0))
	row.add_child(template)
	_anchor(template, Rect2(0.5, 0.0, 0.0, 1.0))
	_layout_cover_width(template)
	var cover_controls := VBoxContainer.new()
	cover_controls.alignment = BoxContainer.ALIGNMENT_END
	var change_cover := _button("change_cover", _begin_picker.bind(-1), 72.0)
	change_cover.name = "ShowcaseChangeCover"
	change_cover.add_theme_font_size_override(&"font_size", 32)
	cover_controls.add_child(change_cover)
	if not String(_draft["cover"]).is_empty():
		cover_controls.add_child(_button("clear_cover", _clear_cover, 72.0))
	row.add_child(cover_controls)
	_anchor(cover_controls, Rect2(0.71, 0.1, 0.29, 0.9))
	cover_controls.offset_left = 10.0
	_body.add_child(row)


func _layout_cover_width(template: Button) -> void:
	var cover_width := 386.0 * _stage_scale()
	template.offset_left = -cover_width * 0.5
	template.offset_right = cover_width * 0.5


func _render_album_editor() -> void:
	_body.add_child(_spacer(8.0))
	if _active_slot < ALBUM_CAPACITY and not String(_draft["slots"][_active_slot]).is_empty():
		var order := HBoxContainer.new()
		order.add_theme_constant_override(&"separation", 12)
		var earlier := _button("move_left", _move_album_card.bind(-1), 82.0)
		earlier.disabled = _active_slot == 0
		var later := _button("move_right", _move_album_card.bind(1), 82.0)
		later.disabled = _active_slot == ALBUM_CAPACITY - 1
		order.add_child(earlier)
		order.add_child(later)
		_body.add_child(order)
	_album_grid(_draft["slots"], true)


func _clear_cover() -> void:
	_draft["cover"] = ""
	_refresh_editor("ShowcaseChangeCover")


func _move_album_card(step: int) -> void:
	var slots: Array[String] = _draft["slots"]
	var target := _active_slot + step
	if target < 0 or target >= slots.size():
		return
	var current := slots[_active_slot]
	slots[_active_slot] = slots[target]
	slots[target] = current
	_active_slot = target
	_refresh_editor("ShowcaseSlot%d" % (_active_slot + 1))


func _refresh_editor(focus_name: String) -> void:
	_scroll_offsets[Page.EDIT] = _scroll.scroll_vertical
	_render()
	_focus_named.call_deferred(focus_name)


func _focus_named(control_name: String) -> void:
	if not is_visible_in_tree() or _modal.visible or _cover_overlay.visible:
		return
	var target := find_child(control_name, true, false) as Control
	if target is BaseButton and (target as BaseButton).disabled:
		return
	if is_instance_valid(target) and target.is_visible_in_tree() \
			and target.get_focus_mode_with_override() != Control.FOCUS_NONE:
		target.grab_focus()


func _render_board_editor() -> void:
	var tools := Control.new()
	_scale_on_resize(tools, Vector2(0, 417))
	_body.add_child(tools)
	var template := _template_button()
	tools.add_child(template)
	_anchor(template, Rect2(0, 0.045, 0.47, 0.20))
	var title := _title_field()
	title.visible = false
	tools.add_child(title)
	_anchor(title, Rect2(0.055, 0.47, 0.89, 0.28))
	var pencil := _button("name", _toggle_title.bind(title), 80.0)
	_skin.style_button(pencil, "pencil")
	tools.add_child(pencil)
	_anchor(pencil, Rect2(0.91, 0.04, 0.09, 0.22))
	_body.add_child(_make_board_stage(_draft, true))


func _toggle_title(title: LineEdit) -> void:
	title.visible = not title.visible
	if title.visible:
		title.grab_focus()
		title.select_all()


func _activate_board_slot(index: int) -> void:
	_active_slot = index
	if String(_draft["slots"][index]).is_empty():
		_begin_picker(index)
	else:
		_refresh_editor("ShowcaseSlot%d" % (index + 1))


func _clear_board_slot() -> void:
	_draft["slots"][_active_slot] = ""
	_draft["effects"][_active_slot] = false
	_refresh_editor("ShowcaseSlot%d" % (_active_slot + 1))


func _request_board_effect(slot: int, source: Control) -> void:
	var id: String = _draft["slots"][slot]
	if not _cards.has(id):
		return
	_pending_effect_slot = slot
	var choices: Array[String] = [_text("effect_none"), _text("effect_native")]
	var disabled: Array[int] = []
	var available := _can_foil(id)
	if not available:
		disabled.append(1)
	var current := int(available and bool(_draft["effects"][slot]))
	_clear(_effect_preview)
	_effect_preview.color = _background.color
	_effect_preview.show()
	var card := _make_dynamic_card(id, current == 1)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effect_preview.add_child(card)
	# CardPreview leaves a margin around the actual face.
	var card_bounds := Rect2(0.297, 0.136, 0.406, 0.255)
	var outer_size := card_bounds.size / CardPreview.CARD_FILL
	_anchor(card, Rect2(card_bounds.get_center() - outer_size * 0.5, outer_size))
	_modal.present_choices(_text("card_effect"), choices, current, _text("close"), _safe_area,
		source, disabled, TextCatalog.get_ui_text(&"collection.backpack.apply"), true, EFFECT_SHEET_BOUNDS,
		Vector2(174.0, 24.0), Vector2(134.0, 131.0), Vector2(493.0, 129.0), Vector2(310.0, 302.0))
	Flair.style(_modal, _effect_preview, card, Booster.tier_of(_cards[id]), false, _card_name(id))


func _apply_board_effect(index: int) -> void:
	var slot := _pending_effect_slot
	_clear_modal_intent()
	if _page != Page.EDIT or slot < 0 or slot >= _draft["slots"].size():
		return
	_draft["effects"][slot] = index == 1 and _can_foil(String(_draft["slots"][slot]))
	_refresh_editor("ShowcaseEffect%d" % (slot + 1))



func _open_templates() -> void:
	if _is_album():
		_present_album_templates()
		return
	var saved_template := String(_draft.get("template", ""))
	_pending_template = saved_template if saved_template in _available_templates else ""
	_set_page(Page.TEMPLATES)


func _present_album_templates() -> void:
	_clear(_cover_grid)
	_cover_heading.text = _text("set_cover")
	_cover_heading.add_theme_font_size_override(&"font_size", 51)
	_cover_close.text = _text("close")
	for template in _available_templates:
		var tile := _button(template, _set_album_cover_template.bind(template))
		_scale_on_resize(tile, Vector2(0, 408))
		tile.tooltip_text = tile.text
		tile.accessibility_name = tile.text
		tile.text = ""
		tile.toggle_mode = true
		var selected: bool = template == String(_draft["template"])
		tile.set_pressed_no_signal(selected)
		_cover_grid.add_child(tile)
		_skin.style_button(tile, "blank")
		var surface := _new_frame(template, 0.0)
		_bind_cover_art(surface, template, false)
		tile.add_child(surface)
		_anchor(surface, Rect2(0.025, 0.025, 0.95, 0.95))
		var caption := _label(_text(template), &"NavCurrentLabel")
		caption.visible = not Frame.COVER_ART.has(template)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_color_override(&"font_color", Color(0.98, 0.99, 1.0))
		tile.add_child(caption)
		_anchor(caption, Rect2(0.05, 0.77, 0.90, 0.21))
		if selected:
			var selected_mark := _label("✓", &"NavCurrentLabel")
			selected_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			selected_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			selected_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var plate := PanelContainer.new()
			plate.theme_type_variation = &"NavCurrentPanel"
			plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			plate.add_child(selected_mark)
			tile.add_child(plate)
			_anchor(plate, Rect2(0.78, 0.025, 0.19, 0.20))
	_safe_area.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_safe_area.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_cover_overlay.show()
	Interaction.animate_reference_overlay(_cover_panel, _cover_overlay as ColorRect, true, 0.075, 0.26)
	_cover_close.grab_focus()


func _set_album_cover_template(template: String) -> void:
	if _cover_closing or not _cover_overlay.visible or template not in _available_templates:
		return
	_draft["template"] = template
	_dismiss_album_templates()
	_refresh_editor("ShowcaseCoverTemplate")


func _dismiss_album_templates(restore_focus := true) -> void:
	if not _cover_overlay.visible:
		return
	if restore_focus:
		if _cover_closing:
			return
		_cover_closing = true
		Interaction.animate_reference_overlay_exit(_cover_panel, _cover_overlay as ColorRect, _finish_cover_close.bind(true))
	else:
		Interaction.cancel_overlay_motion(_cover_panel)
		_finish_cover_close(false)


func _finish_cover_close(restore_focus: bool) -> void:
	_cover_closing = false
	_cover_overlay.hide()
	_safe_area.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_safe_area.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if restore_focus:
		_focus_named("ShowcaseCoverTemplate")


func _render_templates() -> void:
	_heading.text = _text("choose_template")
	_body.add_child(_spacer(54.0))
	var grid := _grid()
	grid.columns = 2
	grid.add_theme_constant_override(&"v_separation", 86)
	_body.add_child(grid)
	for template in _available_templates:
		var choice := VBoxContainer.new()
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.add_theme_constant_override(&"separation", 6)
		var swatch := _board_sample(template)
		_scale_on_resize(swatch, Vector2(288, 502))
		swatch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		choice.add_child(swatch)
		var tap_swatch := _button(template, _select_template.bind(template), 0.0)
		tap_swatch.tooltip_text = tap_swatch.text
		tap_swatch.text = ""
		_skin.style_button(tap_swatch, "blank")
		tap_swatch.flat = true
		tap_swatch.focus_mode = Control.FOCUS_NONE
		swatch.add_child(tap_swatch)
		_anchor(tap_swatch, Rect2(0.0, 0.0, 1.0, 1.0))
		var mark := _selection_shade(tap_swatch, Rect2(0.0, 0.0, 1.0, 1.0))
		var check := _selection_label(mark)
		check.text = "✓"
		check.add_theme_font_size_override(&"font_size", 108)
		var select := _button(template, _select_template.bind(template), 72.0)
		_skin.style_button(select, "text")
		select.set_meta(&"selection_mark", mark)
		select.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_scale_on_resize(select, Vector2(288, 72))
		select.toggle_mode = true
		choice.add_child(select)
		_template_buttons[template] = select
		grid.add_child(choice)
	_template_warning = _label(_text("template_reduced"), &"StageHint")
	_body.add_child(_template_warning)
	_template_apply = _single_footer_action("use_template", _apply_template)
	_sync_template_selection()


func _board_sample(template: String) -> Control:
	var preview := _new_frame(template, 0.0, _current_board_layout())
	if Frame.is_reward_template(template):
		return preview
	var sample := ColorRect.new()
	sample.mouse_filter = MOUSE_FILTER_IGNORE
	var room := ShaderMaterial.new()
	room.shader = Studio
	room.set_shader_parameter("thumbnail", true)
	room.set_shader_parameter("tint", Frame.palette(template)[1])
	sample.material = room
	preview.acrylic = true
	sample.add_child(preview)
	_anchor(preview, Rect2(0.073, 0.205, 0.854, 0.552))
	return sample


func _select_template(template: String) -> void:
	if template not in _available_templates:
		return
	_pending_template = template
	_sync_template_selection()


func _sync_template_selection() -> void:
	for template: String in _template_buttons:
		var button: Button = _template_buttons[template]
		var active := template == _pending_template
		button.set_pressed_no_signal(active)
		var mark := button.get_meta(&"selection_mark") as ColorRect
		_show_selection(mark, active)
		button.accessibility_name = "%s  ·  %s" % [_text(template), _text("selected")] if active else _text(template)
	_template_apply.disabled = _pending_template.is_empty()
	_template_apply.tooltip_text = _text("require_template") if _template_apply.disabled else ""
	var slots: Array[String] = _draft["slots"]
	var removed := false
	for i in range(Frame.capacity(_pending_template, _current_board_layout()), slots.size()):
		if not slots[i].is_empty():
			removed = true
			break
	_template_warning.visible = not _pending_template.is_empty() and removed


func _apply_template() -> void:
	if _pending_template not in _available_templates:
		return
	if Frame.is_reward_template(_pending_template):
		_draft["board_layout"] = Frame.layout_template(_pending_template, _current_board_layout())
	_draft["template"] = _pending_template
	_draft = _normalize(_draft)
	_active_slot = clampi(_active_slot, 0, _draft["slots"].size() - 1)
	_set_page(Page.EDIT)


func _begin_picker(slot: int) -> void:
	_pick_cover = slot < 0
	_pick_bulk = not _pick_cover and _is_album() and String(_draft["slots"][slot]).is_empty()
	if not _pick_cover:
		_active_slot = slot
	_picked_cover = String(_draft["cover"])
	var slots: Array[String] = _draft["slots"]
	_picked_slots = slots.duplicate()
	_scroll_offsets.erase(Page.PICKER)
	_set_page(Page.PICKER)


func _render_picker() -> void:
	_heading.text = _text("change_cover" if _pick_cover else ("pick_album" if _is_album() else "pick_board"))
	_picker_progress = _label("", &"SecondaryLabel")
	_picker_progress.visible = not _pick_cover
	_picker_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_picker_progress.custom_minimum_size.y = 56.0
	_picker_tools.add_child(_picker_progress)
	var search := _line_edit(_text("search_cards"))
	search.name = "ShowcaseCardSearch"
	search.custom_minimum_size.y = 124.0
	search.text_changed.connect(_fill_picker)
	_picker_tools.add_child(search)
	_picker_tools.show()
	_picker_empty = _label("", &"StageHint")
	_body.add_child(_spacer(0.0))
	_body.add_child(_picker_empty)
	_picker_grid = _grid()
	_picker_grid.resized.connect(_refresh_picker_art)
	_body.add_child(_picker_grid)
	_picker_apply = _single_footer_action("apply_cards", _commit_picker)
	_fill_picker("")


func _fill_picker(value: String) -> void:
	var query := value.strip_edges().to_lower()
	_picker_controls.clear()
	_clear(_picker_grid)
	for card in _catalog:
		var id := String(card.get("id", ""))
		if id.is_empty() or int(_owned.get(id, 0)) < 1 or _picker_controls.has(id):
			continue
		var search_data := ("%s %s %s" % [_card_name(id), card.get("number", ""), id]).to_lower()
		if query.is_empty() or query in search_data:
			_picker_grid.add_child(_make_pick_tile(id))
	_picker_empty.text = _text("no_owned_cards" if query.is_empty() else "no_matching_cards")
	_picker_empty.visible = _picker_controls.is_empty()
	_refresh_picker()
	_refresh_picker_art.call_deferred()


func _selection_shade(parent: Control, bounds: Rect2) -> ColorRect:
	var shade := ColorRect.new()
	shade.color = Color(0.10, 0.15, 0.21, 0.57)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.hide()
	parent.add_child(shade)
	_anchor(shade, bounds)
	return shade


func _selection_label(shade: ColorRect) -> Label:
	var label := _label("", &"PageTitle")
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_color_override(&"font_color", Color.WHITE)
	shade.add_child(label)
	_anchor(label, Rect2(0.0, 0.0, 1.0, 1.0))
	return label


func _show_selection(shade: ColorRect, active: bool) -> void:
	if active and not shade.visible:
		Interaction.animate_in(shade, 0.10)
	shade.visible = active


func _make_pick_tile(id: String) -> VBoxContainer:
	var tile := VBoxContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var face := _card_button(id, _select_card.bind(id), null, false)
	_scale_on_resize(face, Vector2(0, EDITOR_SLOT_HEIGHT))
	var image := _texture(null)
	_skin.style_button(face, "blank")
	face.add_child(image)
	_anchor(image, Rect2(0.025, 0.018, 0.95, 0.964))
	tile.add_child(face)
	var badge := _selection_shade(face, Rect2(0.025, 0.018, 0.95, 0.964))
	var counter := _selection_label(badge)
	var controls := {"counter": counter, "face": face, "image": image, "badge": badge}
	if not _pick_cover:
		var stepper := HBoxContainer.new()
		stepper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var minus := _button("minus", _decrease_pick.bind(id), 78.0)
		minus.tooltip_text = minus.text
		minus.accessibility_name = minus.text + " " + _card_name(id)
		minus.text = "−"
		var plus := _button("plus", _increase_pick.bind(id), 78.0)
		plus.tooltip_text = plus.text
		plus.accessibility_name = plus.text + " " + _card_name(id)
		plus.text = "+"
		minus.add_theme_color_override(&"font_color", Color("#c6607e"))
		for control in [minus, plus]:
			control.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			control.custom_minimum_size.x = 78.0
		stepper.add_child(minus)
		var space := Control.new()
		space.mouse_filter = Control.MOUSE_FILTER_IGNORE
		space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stepper.add_child(space)
		stepper.add_child(plus)
		face.add_child(stepper)
		_anchor(stepper, Rect2(0.0, 0.0, 1.0, 0.16))
		controls["stepper"] = stepper
		controls["minus"] = minus
		controls["plus"] = plus
	_picker_controls[id] = controls
	return tile


func _refresh_picker() -> void:
	if _pick_cover:
		_picker_apply.disabled = _picked_cover == _draft["cover"]
	else:
		_picker_progress.text = _text("cards_count", {
			"count": _filled(_picked_slots),
			"capacity": _picked_slots.size(),
		})
		_picker_apply.disabled = _picked_slots == _draft["slots"]
	var counts: Dictionary = {}
	for id in _picked_slots:
		if not id.is_empty():
			counts[id] = int(counts.get(id, 0)) + 1
	var has_space := _picked_slots.has("")
	for id: String in _picker_controls:
		var controls: Dictionary = _picker_controls[id]
		var owned := int(_owned.get(id, 0))
		var placed := int(counts.get(id, 0))
		var chosen := id == _picked_cover if _pick_cover else (placed > 0 if _pick_bulk else id == _picked_slots[_active_slot])
		controls["face"].set_pressed_no_signal(chosen)
		controls["face"].tooltip_text = _text("card_quantities", {
			"selected": int(chosen) if _pick_cover else placed, "owned": owned})
		_show_selection(controls["badge"], chosen if _pick_cover else placed > 0)
		controls["counter"].text = "✓" if _pick_cover else "%d/%d" % [placed, owned]
		if not _pick_cover:
			controls["stepper"].visible = placed > 0
			controls["minus"].disabled = placed == 0 if _is_album() else not chosen
			controls["plus"].disabled = (
				placed >= owned or not has_space if _is_album() else chosen or placed >= owned)
			controls["plus"].visible = not controls["plus"].disabled
			controls["minus"].visible = not controls["minus"].disabled


func _refresh_picker_art() -> void:
	if not visible or _page != Page.PICKER:
		return
	var visible_area := _scroll.get_global_rect().grow(340.0)
	for id: String in _picker_controls:
		var image: TextureRect = _picker_controls[id]["image"]
		if visible_area.intersects(image.get_global_rect()):
			if image.texture == null:
				image.texture = Booster.load_card_face(_cards[id])
		else:
			image.texture = null


func _select_card(id: String) -> void:
	if int(_owned.get(id, 0)) < 1:
		return
	if _pick_cover:
		_picked_cover = id
	elif _pick_bulk:
		_increase_pick(id)
		return
	elif _picked_slots[_active_slot] == id or _picked_slots.count(id) < int(_owned[id]):
		_picked_slots[_active_slot] = id
	_refresh_picker()


func _increase_pick(id: String) -> void:
	if not _is_album():
		_select_card(id)
		return
	if _picked_slots.count(id) >= int(_owned.get(id, 0)):
		return
	for offset in _picked_slots.size():
		var index := (_active_slot + offset) % _picked_slots.size()
		if _picked_slots[index].is_empty():
			_picked_slots[index] = id
			_refresh_picker()
			return


func _decrease_pick(id: String) -> void:
	var index := _active_slot
	if _is_album() and _picked_slots[index] != id:
		index = _picked_slots.rfind(id)
	if index >= 0 and _picked_slots[index] == id:
		_picked_slots[index] = ""
		_refresh_picker()


func _commit_picker() -> void:
	if _pick_cover:
		_draft["cover"] = _picked_cover
	else:
		var old_slots: Array[String] = _draft["slots"]
		for i in _picked_slots.size():
			if old_slots[i] != _picked_slots[i]:
				_draft["effects"][i] = false
		_draft["slots"] = _picked_slots.duplicate()
	_return_to_editor_from_picker()


func _return_to_editor_from_picker() -> void:
	var focus_name := "ShowcaseChangeCover" if _pick_cover else "ShowcaseSlot%d" % (_active_slot + 1)
	_set_page(Page.EDIT, focus_name)


func _save_draft() -> void:
	if _filled(_draft["slots"]) == 0:
		return
	if not _is_album() and _edit_index < 0 and _items.size() >= BOARD_LIST_CAPACITY:
		_status.text = _text("save_failed")
		_status.show()
		return
	_draft["title"] = String(_draft["title"]).strip_edges().left(TITLE_LENGTH)
	var item := _normalize(_draft)
	var next := _items.duplicate(true)
	if _edit_index < 0:
		next.append(item)
	else:
		next[_edit_index] = item
	if not _persist(next):
		return
	_draft = {}
	_open_preview(item)


func _request_delete(index: int) -> void:
	if index < 0 or index >= _items.size():
		return
	var target := _items[index]
	_delete_id = String(target.get("id", ""))
	_modal.present_confirmation(_text("delete_title"), _text("delete_prompt", {"title": target["title"]}),
		_text("cancel"), _text("delete"), _safe_area, _header_actions.get_node_or_null("ShowcaseDelete") as Control)


func _delete_confirmed() -> void:
	var index := _item_index(_delete_id)
	_delete_id = ""
	if index < 0:
		return
	var next := _items.duplicate(true)
	next.remove_at(index)
	if _persist(next):
		_draft = {}
		_preview_item = {}
		_set_page(Page.LIST)


func _clear_modal_intent() -> void:
	_delete_id = ""
	_pending_effect_slot = -1
	_effect_preview.hide()
	_clear(_effect_preview)


func _item_index(id: String) -> int:
	if not id.is_empty():
		for index in _items.size():
			if String(_items[index].get("id", "")) == id:
				return index
	return -1


func _persist(items: Array[Dictionary]) -> bool:
	if Workspaces.save_items(_directory, _kind, items) != OK:
		_status.text = _text("save_failed")
		_status.show()
		return false
	_items = items
	return true


func _open_preview(item: Dictionary) -> void:
	_preview_item = item.duplicate(true)
	_scroll_offsets.erase(Page.PREVIEW)
	_set_page(Page.PREVIEW)


func _render_preview() -> void:
	var index := _item_index(String(_preview_item.get("id", "")))
	_preview_edit.text = _text("edit")
	_preview_edit.visible = index >= 0
	var ids: Array[String] = _preview_item["slots"]
	if _is_album():
		var cover := _make_album_cover(_preview_item, true)
		_scale_on_resize(cover, Vector2(0, 1470))
		_body.add_child(cover)
		var title := _label(String(_preview_item["title"]), &"PageTitle")
		title.add_theme_font_size_override(&"font_size", 51)
		title.add_theme_color_override(&"font_color", Color.WHITE)
		title.custom_minimum_size.y = 128.0
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var band := PanelContainer.new()
		var paper := ShowcaseSkin.box(Color(Frame.palette(String(_preview_item["template"]))[0]).darkened(0.12), 0)
		paper.content_margin_left = 48
		paper.content_margin_right = 48
		band.add_theme_stylebox_override(&"panel", paper)
		band.add_child(title)
		_body.add_child(band)
		_body.add_child(_spacer(48.0))
		_album_grid(ids, false)
		_body.add_child(_spacer(208))
	else:
		var gap := _spacer(0.0)
		_scale_on_resize(gap, Vector2(0, 593))
		_body.add_child(gap)
		_body.add_child(_make_board_stage(_preview_item, false))
	_close_preview_action()


func _edit_preview() -> void:
	var index := _item_index(String(_preview_item.get("id", "")))
	if index >= 0:
		_edit_item(index)


func _show_card_detail(id: String, effect: bool) -> void:
	if not _cards.has(id):
		return
	_detail_card = id
	_detail_effect = effect
	_detail_back = _page
	_scroll_offsets.erase(Page.CARD)
	_set_page(Page.CARD)


func _render_card_detail() -> void:
	_heading.text = _card_name(_detail_card)
	var card := _make_dynamic_card(_detail_card, _detail_effect)
	card.custom_minimum_size.y = 1430.0
	_body.add_child(card)
	_close_preview_action()


func _album_grid(ids: Array[String], editing: bool) -> void:
	var grid := _grid()
	if editing:
		_body.add_child(grid)
	else:
		var inset := _album_preview_inset()
		inset.add_child(grid)
	for i in ids.size():
		var id := ids[i]
		if not editing and id.is_empty():
			continue
		var caption := _text("slot", {"slot": i + 1})
		var entry := VBoxContainer.new()
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_theme_constant_override(&"separation", 7)
		grid.add_child(entry)
		var handler: Callable
		if editing:
			handler = _begin_picker.bind(i)
		elif not id.is_empty():
			handler = _show_card_detail.bind(id, true)
		var button := _card_button(id, handler, _face(id))
		_scale_on_resize(button, Vector2(0, EDITOR_SLOT_HEIGHT))
		button.name = "ShowcaseSlot%d" % (i + 1)
		button.tooltip_text = caption + (": " + _card_name(id) if _cards.has(id) else "")
		button.accessibility_name = button.tooltip_text
		button.set_pressed_no_signal(editing and not id.is_empty() and i == _active_slot)
		entry.add_child(button)
		if editing and _cards.has(id):
			var detail := _button("card_preview", _show_card_detail.bind(id, true), 0.0)
			detail.tooltip_text = detail.text
			_skin.style_button(detail, "effect")
			button.add_child(detail)
			_anchor(detail, Rect2(0.61, 0.813, 0.39, 0.185))


func _album_preview_inset() -> MarginContainer:
	var inset := MarginContainer.new()
	inset.add_theme_constant_override(&"margin_left", 48)
	inset.add_theme_constant_override(&"margin_right", 48)
	_body.add_child(inset)
	return inset


func _make_album_cover(item: Dictionary, full_size: bool) -> Control:
	var template := String(item["template"])
	var frame := _new_frame(template, 0.0)
	var id := String(item["cover"])
	if _cards.has(id):
		var face := _texture(_face(id, full_size))
		frame.add_child(face)
		_anchor(face, Rect2(0.035, 0.023, 0.93, 0.954))
	elif Frame.COVER_ART.has(template):
		_bind_cover_art(frame, template, full_size)
	else:
		var name := _label(_text(template))
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name.add_theme_color_override(&"font_color", Color(0.98, 0.99, 1.0))
		name.add_theme_font_size_override(&"font_size", 31)
		frame.add_child(name)
		_anchor(name, Rect2(0.10, 0.10, 0.80, 0.80))
	return frame


func _bind_cover_art(frame: Frame, template: String, full_size: bool) -> void:
	if not Frame.COVER_ART.has(template):
		return
	var id: String = Frame.COVER_ART[template][0]
	if _cards.has(id):
		frame.binder_art = _face(id, full_size)
		frame.queue_redraw()


func _make_board(item: Dictionary, height: float, editing: bool, animate: bool) -> Control:
	var template := String(item["template"])
	var layout := Frame.layout_template(template, String(item.get("board_layout", "")))
	var frame := _new_frame(template, height, layout)
	frame.selected_index = _active_slot if editing else -1
	frame.acrylic = not Frame.is_reward_template(template)
	var bounds := Frame.slot_bounds(template, layout)
	var ids: Array[String] = item["slots"]
	for i in mini(ids.size(), bounds.size()):
		var area: Rect2 = bounds[i]
		if layout != "board_solo":
			area = Frame.fitted_slot(area, BOARD_FRAME_SIZE) if editing else area.grow(-0.021)
		elif editing or animate:
			area = Rect2(0.126, 0.105, 0.748, 0.788) if editing else Rect2(0.076, 0.041, 0.848, 0.918)
		var id := ids[i]
		var use_effect := bool(item["effects"][i]) and _can_foil(id)
		var view: Control
		if editing:
			var button := _card_button(id, _activate_board_slot.bind(i), _face(id, true))
			if id.is_empty():
				_skin.style_button(button, "empty_well")
			button.name = "ShowcaseSlot%d" % (i + 1)
			button.tooltip_text = _text("slot", {"slot": i + 1})
			button.accessibility_name = button.tooltip_text + (" " + _card_name(id) if _cards.has(id) else "")
			button.set_pressed_no_signal(i == _active_slot)
			if _cards.has(id) and _active_slot == i:
				var clear := _button("remove_card", _clear_board_slot, 0.0)
				_skin.style_button(clear, "remove")
				clear.tooltip_text = clear.accessibility_name
				button.add_child(clear)
				_anchor(clear, Rect2(1.0, 0, 0, 0))
				clear.offset_left = -66
				clear.offset_right = 13
				clear.offset_top = -13
				clear.offset_bottom = 66
			view = button
		elif _cards.has(id) and animate:
			view = _make_board_display_card(id, use_effect)
		elif _cards.has(id):
			view = _texture(_face(id))
		else:
			continue
		frame.add_child(view)
		_anchor(view, area)
		if editing and _cards.has(id):
			var effect := Button.new()
			effect.name = "ShowcaseEffect%d" % (i + 1)
			effect.text = "✦"
			effect.tooltip_text = "%s · %s" % [_text("card_effect"), _text("effect_native" if use_effect else "effect_none")]
			effect.accessibility_name = effect.tooltip_text
			_skin.style_button(effect, "effect")
			effect.clip_text = true
			effect.pressed.connect(_request_board_effect.bind(i, effect))
			Interaction.bind_reference_press(effect)
			frame.add_child(effect)
			var width := minf(area.size.x - 0.056, 0.134)
			var inset := 0.021 if layout == "board_solo" else 0.0
			_anchor(effect, Rect2(area.end.x - width - inset, area.end.y - 0.062, width, 0.065))
	return frame


func _make_board_stage(item: Dictionary, editing: bool) -> Control:
	var frame := _make_board(item, 0.0, editing, not editing)
	frame.name = "ShowcaseBoardFrame"
	_scale_on_resize(frame, BOARD_FRAME_SIZE)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return frame


func _make_board_display_card(id: String, effect: bool) -> AspectRatioContainer:
	var slot := AspectRatioContainer.new()
	slot.ratio = CardPreview.SLOT_ASPECT
	slot.stretch_mode = AspectRatioContainer.STRETCH_FIT
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if effect:
		var preview := _make_dynamic_card(id, true)
		slot.add_child(preview)
		# Leave the card itself free to tilt on touch. The corner opens its detail.
		var detail := _button("card_preview", _show_card_detail.bind(id, true), 0.0)
		detail.name = "ShowcaseDetailCorner"
		detail.tooltip_text = detail.text
		_skin.style_button(detail, "effect")
		preview.add_child(detail)
		_anchor(detail, Rect2(0.955, 0.93, 0, 0))
		detail.offset_left = -98
		detail.offset_top = -72
	else:
		var face_holder := _button("card_preview", _show_card_detail.bind(id, false), 0.0)
		face_holder.name = "ShowcaseViewCard"
		face_holder.accessibility_name = face_holder.text + " " + _card_name(id)
		face_holder.tooltip_text = face_holder.accessibility_name
		face_holder.text = ""
		_skin.style_button(face_holder, "blank")
		var face := _texture(_face(id, true))
		face_holder.add_child(face)
		var inset := (1.0 - CardPreview.CARD_FILL) * 0.5
		_anchor(face, Rect2(inset, inset, CardPreview.CARD_FILL, CardPreview.CARD_FILL))
		slot.add_child(face_holder)
	return slot


func _new_frame(template: String, height: float, layout: String = "") -> Frame:
	return Frame.make_preview(template, Vector2(0.0, height), layout) as Frame


func _make_dynamic_card(id: String, effect: bool) -> CardPreview:
	var preview := CardPreviewScene.instantiate() as CardPreview
	preview.limit_to_texture_resolution = false
	var tier := Booster.tier_of(_cards[id]) if effect else 0
	preview.ready.connect(CardStyle.apply.bind(preview, _face(id, true), tier))
	return preview


func _can_foil(id: String) -> bool:
	return _cards.has(id) and Booster.tier_of(_cards[id]) >= 2


func _card_name(id: String) -> String:
	return String(_cards[id].get("name", id)) if _cards.has(id) else id


func _face(id: String, full_size := false) -> Texture2D:
	if full_size and _cards.has(id):
		return Booster.load_card_face(_cards[id], true)
	if not _faces.has(id) and _cards.has(id):
		_faces[id] = Booster.load_card_face(_cards[id])
	return _faces.get(id) as Texture2D


func _filled(ids: Array[String]) -> int:
	return ids.size() - ids.count("")


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 16)
	grid.add_theme_constant_override(&"v_separation", 16)
	return grid


func _content_width() -> float:
	var available := size.x - _safe_area.get_theme_constant(&"margin_left") - _safe_area.get_theme_constant(&"margin_right")
	return minf(CONTENT_WIDTH, maxf(available, 0.0))


func _stage_scale() -> float:
	return minf(_content_width() / CONTENT_WIDTH, size.y / DESIGN_HEIGHT)


func _scale_on_resize(control: Control, design_size: Vector2) -> void:
	control.set_meta(&"showcase_design_size", design_size)
	control.custom_minimum_size = _stage_scale() * design_size


func _update_scaled_sizes(parent: Control) -> void:
	var ratio := _stage_scale()
	for child: Control in parent.find_children("*", "Control", true, false):
		if child.has_meta(&"showcase_design_size"):
			var design_size: Vector2 = child.get_meta(&"showcase_design_size")
			child.custom_minimum_size = ratio * design_size


func _spacer(height: float) -> Control:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size.y = height
	return gap


func _texture(face: Texture2D) -> TextureRect:
	var image := TextureRect.new()
	image.texture = face
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image


func _card_button(id: String, press: Callable, face: Texture2D, show_empty := true) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.clip_text = true
	button.tooltip_text = _card_name(id) if _cards.has(id) else _text("empty_slot")
	button.accessibility_name = button.tooltip_text
	if press.is_valid():
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(press)
		Interaction.bind_reference_press(button)
	else:
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
	if face != null:
		var image := _texture(face)
		button.add_child(image)
		_anchor(image, Rect2(0.004, 0.004, 0.992, 0.992))
		_skin.style_button(button, "blank")
	elif show_empty:
		button.text = "+" if press.is_valid() else ""
		_skin.style_button(button, "slot")
	return button


func _anchor(control: Control, bounds: Rect2) -> void:
	control.anchor_left = bounds.position.x
	control.anchor_top = bounds.position.y
	control.anchor_right = bounds.end.x
	control.anchor_bottom = bounds.end.y
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0


func _label(value: String, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = value
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _line_edit(hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = 90.0
	field.placeholder_text = hint
	_skin.field(field)
	return field


func _button(key: String, press: Callable, height := 104.0) -> Button:
	var button := Button.new()
	button.text = _text(key)
	button.clip_text = true
	button.custom_minimum_size.y = height
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(press)
	_skin.style_button(button, "pill")
	Interaction.bind_reference_press(button)
	return button


func _action(key: String, press: Callable) -> Button:
	var button := _button(key, press)
	_skin.style_button(button, "primary" if key in ["save", "use_template", "apply_cards"] else "action")
	_actions.add_child(button)
	return button


func _single_footer_action(key: String, press: Callable) -> Button:
	var button := _action(key, press)
	button.custom_minimum_size = Vector2(minf(493.0, _content_width()), 126.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return button


func _close_preview_action() -> void:
	var button := _single_footer_action("close", _go_back)
	_skin.style_button(button, "close")
	button.custom_minimum_size = Vector2(132.0, 130.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_refresh_background()


func _refresh_background() -> void:
	var ink := get_theme_color(&"font_color", &"Label")
	_skin.palette(ink.get_luminance() < 0.51)
	_skin.apply(self)
	_heading.add_theme_color_override(&"font_color", _skin.ink)
	_paint_stage()
	if visible:
		_update_layout_geometry()


func _paint_stage() -> void:
	var show_board := not _is_album() and _page in [Page.EDIT, Page.PREVIEW]
	var item := _draft if _page == Page.EDIT else _preview_item
	_background.material = null
	_background.color = Color("#e8f1fa") if _skin.light else Color("#202e40")
	if item.is_empty():
		return
	var palette := Frame.palette(String(item["template"]))
	var base: Color = palette[0]
	var accent: Color = palette[1]
	if show_board:
		_studio.set_shader_parameter(&"tint", accent)
		_studio.set_shader_parameter(&"dark", 0.0 if _skin.light else 1.0)
		_background.material = _studio
	elif _page == Page.PREVIEW and _is_album():
		_background.color = base.lerp(accent, 0.36 if _skin.light else 0.17)


func _hide_controls() -> void:
	if _page != Page.PREVIEW:
		return
	_controls_hidden = true
	_preview_edit.hide()
	_immersive.hide()
	_veil.hide()
	for detail: Control in _body.find_children("ShowcaseDetailCorner", "Control", true, false):
		detail.hide()
	_footer.modulate.a = 0.0
	_footer.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_footer.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	accessibility_name = _text("show_controls")


func _restore_controls() -> void:
	if not _controls_hidden:
		return
	_controls_hidden = false
	accessibility_name = ""
	for detail: Control in _body.find_children("ShowcaseDetailCorner", "Control", true, false):
		detail.show()
	_footer.modulate.a = 1.0
	_footer.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_footer.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_veil.visible = _page == Page.PREVIEW and _is_album()
	_immersive.visible = _page == Page.PREVIEW
	_preview_edit.visible = _page == Page.PREVIEW


func _input(event: InputEvent) -> void:
	if not _controls_hidden or not is_visible_in_tree():
		return
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) \
			or (event is InputEventScreenTouch and event.pressed) or event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_restore_controls()


func _update_jump() -> void:
	_top.visible = _page in [Page.TEMPLATES, Page.PICKER] and _scroll.scroll_vertical > 60


func _jump_to_top() -> void:
	_stop_jump()
	_jump = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_jump.tween_property(_scroll, ^"scroll_vertical", 0, 0.24)


func _stop_jump() -> void:
	if is_instance_valid(_jump):
		_jump.kill()
	_jump = null
