extends Control

signal closed
signal workspace_chrome_changed(show_navigation: bool, navigation_enabled: bool)

enum Page { LIST, EDITOR, PICKER, APPEARANCE }
enum Sort { NUMBER, NAME, TYPE, RARITY, COPIES }
enum Menu { NONE, CREATE, DUPLICATE, SORT, SCALE, DELETE, FEATURED_ORDER }

const Booster := preload("res://game/cards/openpack_booster.gd")
const Rules := preload("res://game/cards/collection_deck_rules.gd")
const Workspaces := preload("res://game/cards/collection_workspaces.gd")
const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const EditorSkin := preload("res://game/ui/components/deck_editor_skin.gd")
const Visuals := preload("res://game/ui/components/deck_visuals.gd")
const Controls := preload("res://game/ui/components/pack_controls.gd")
const EnergyBadge := preload("res://game/ui/components/deck_energy_badge.gd")

const KIND := "decks"
const DECK_CAPACITY := 30
const CARD_ASPECT := 63.0 / 88.0
const MAX_CONTENT_WIDTH := 1030.0
const CREATE_MENU_RECT := Rect2(0.055, 0.421, 0.891, 0.263)
const SORT_MENU_RECT := Rect2(0.0, 0.388, 1.0, 0.612)
const STYLE_IDS := ["plain", "lagoon", "amber", "plum"]
const STYLE_COLORS := [Color("#788a94"), Color("#4d9892"), Color("#bf8650"), Color("#8e719e")]
const PIECES := ["sleeve", "coin", "mat"]
const PICKED_WIDTHS := [344.0, 205.0, 96.0]
const CARD_MASK := Color(0.12, 0.18, 0.26, 0.50)
const PICKER_SCALES: Array[String] = ["100%", "50%", "25%"]
const SORT_KEYS := [&"sort_number", &"sort_name", &"sort_type", &"sort_rarity", &"sort_copies"]

@onready var _insets: MarginContainer = %Insets
@onready var _heading: Label = %Heading
@onready var _status: Label = %Status
@onready var _list_view: VBoxContainer = %ListView
@onready var _editor_view: VBoxContainer = %EditorView
@onready var _picker_view: VBoxContainer = %PickerView
@onready var _appearance_view: VBoxContainer = %AppearanceView
@onready var _appearance_overlay: Control = %AppearanceOverlay
@onready var _appearance_panel: PanelContainer = %AppearancePanel
@onready var _deck_list: GridContainer = %DeckList
@onready var _manage: Button = %ManageDecks
@onready var _deck_name: LineEdit = %DeckName
@onready var _editor_count: Label = %EditorCount
@onready var _overview_grid: GridContainer = %OverviewGrid
@onready var _overview_scroll: ScrollContainer = %OverviewScroll
@onready var _search: LineEdit = %SearchOwned
@onready var _sort_button: Button = %PickerSort
@onready var _scale_button: Button = %PickerScale
@onready var _remove_preview: Panel = %RemovePreview
@onready var _remove_button: Button = %RemoveCard
@onready var _picker_count: Label = %PickerCount
@onready var _picked_scroll: ScrollContainer = %PickedScroll
@onready var _picked_cards: GridContainer = %PickedCards
@onready var _owned_scroll: ScrollContainer = %OwnedScroll
@onready var _owned_grid: GridContainer = %OwnedCards
@onready var _columns_button: Button = %OwnedColumns
@onready var _main_card: Button = %MainCard
@onready var _energy_settings = %EnergySettings
@onready var _energy_panel: Control = _energy_settings.get_node("%EnergyPanel")
@onready var _energy_scrim: ColorRect = _energy_settings.get_node("%EnergyScrim")
@onready var _style_options: Array[Button] = [%SleeveStyle, %CoinStyle, %MatStyle]
@onready var _swatches: Array[Panel] = [%SleeveSwatch, %CoinSwatch, %MatSwatch]
@onready var _hero_swatches: Array[Panel] = [%HeroSleeve, %HeroCoin, %HeroMat]
@onready var _modal = %DeckModal
@onready var _auto_modal: Control = %AutoBuildModal
@onready var _auto_panel: PanelContainer = %AutoPanel
@onready var _auto_questions: VBoxContainer = %AutoQuestions
@onready var _auto_attributes: GridContainer = %AutoAttributes
@onready var _auto_okay: Button = %AutoOkay
@onready var _style_chooser: Control = %StyleChooser
@onready var _style_panel: PanelContainer = %StylePanel
@onready var _featured_scrim_material: Material = %StyleScrim.material
@onready var _style_grid: GridContainer = %StyleChoices
@onready var _style_scroll: ScrollContainer = %StyleScroll
@onready var _style_tabs: Array[Button] = [%StyleSleeveTab, %StyleCoinTab, %StyleMatTab]

var _page := Page.LIST
var _directory := ""
var _catalog: Dictionary = {}
var _ids: Array[String] = []
var _owned: Dictionary = {}
var _decks: Array[Dictionary] = []
var _draft: Dictionary = {}
var _managing := false
var _menu := Menu.NONE
var _accessory := 0
var _main_choices: Array[String] = []
var _rank_target := ""
var _picker_cards: Dictionary = {}
var _appearance: Dictionary = {}
var _appearance_return: Control
var _closing_sheet := false
var _delete_id := ""
var _filters := ""
var _sort := Sort.NUMBER
var _columns := 3
var _picker_scale := 1
var _remove_id := ""
var _remove_tile: Button
var _attributes: Array[String] = []
var _auto_from_theme := false
var _attribute_buttons: Dictionary = {}
var _owned_controls: Dictionary = {}
var _art: Dictionary = {}
var _safe_area := Rect2()


func _ready() -> void:
	for node: Button in [%Back, %ListBack, %PickerBack, %NewDeck, _manage, %OpenAppearance, %HeroFeatured, %HeroEnergy,
			%EditCards, %CancelDeck, %SaveDeck, %ClearCards, %OpenAutoBuild, _sort_button, %PickerOkay,
			%AppearanceCancel, %AppearanceOkay, %OwnedSearchToggle,
			%AutoCancel, _auto_okay, %StyleDefault, %AppearanceEnergy]:
		var key := node.text.trim_prefix("$")
		node.text = TextCatalog.get_ui_text(StringName(key))
		Interaction.bind_reference_press(node)
	for node: Label in [%NewDeckCaption, %EmptyDraft, %FeaturedEmpty, %MainCaption, %ElementCaption, %SleeveCaption,
			%CoinCaption, %MatCaption, %AutoInstructions]:
		node.text = TextCatalog.get_ui_text(StringName(node.text.trim_prefix("$")))
	%Back.accessibility_name = %Back.text + " · " + _t(&"editor_title")
	%Back.tooltip_text = %Back.text
	%Back.text = _t(&"editor_title")
	%Back.draw.connect(EditorSkin.arrow.bind(%Back))
	%OpenAppearance.accessibility_name = _t(&"appearance")
	%OpenAppearance.tooltip_text = _t(&"appearance")
	for button: Button in [%ListBack, %PickerBack]:
		button.accessibility_name = button.text
		button.tooltip_text = button.text
		button.text = ""
		button.draw.connect(Visuals.back_arrow.bind(button))
	%Header.draw.connect(func() -> void:
		if _page == Page.LIST:
			Visuals.spectrum(%Header)
	)
	for label: Label in [%DeckTally, _picker_count]:
		Visuals.counter(label)
	%NewDeck.draw.connect(Visuals.draw_plus.bind(%NewDeck, true))
	%DeckHero.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	%HeroEnergy.draw.connect(EditorSkin.hero.bind(%HeroEnergy, %HeroEnergyBadges, true))
	%HeroFeatured.draw.connect(EditorSkin.hero.bind(%HeroFeatured, %HeroFeaturedCards))
	%HeroAccessories.draw.connect(EditorSkin.hero.bind(%HeroAccessories))
	%EditorCards.draw.connect(EditorSkin.count_strip.bind(%EditorCards))
	%EditorCountGap.draw.connect(EditorSkin.divider.bind(%EditorCountGap))
	%EditorFade.draw.connect(EditorSkin.footer.bind(%EditorFade))
	_deck_name.draw.connect(EditorSkin.name_details.bind(_deck_name))
	_deck_name.focus_entered.connect(_set_name_focus.bind(true))
	_deck_name.focus_exited.connect(_set_name_focus.bind(false))
	%HeroAccessories.accessibility_name = _t(&"appearance")
	%HeroAccessories.pressed.connect(_open_accessories)
	Interaction.bind_reference_press(%HeroAccessories)
	%AppearanceTopGap.text = _t(&"appearance")
	_hero_caption(%HeroEnergy, _t(&"energy_title"))
	_hero_caption(%HeroAccessories, _t(&"appearance"))
	_hero_caption(%HeroFeatured, _t(&"main_card"))
	%Back.pressed.connect(_back)
	%ListBack.pressed.connect(_back)
	%PickerBack.pressed.connect(_back)
	_deck_name.accessibility_name = _t(&"name")
	%NewDeck.accessibility_name = %NewDeck.text
	%NewDeck.text = ""
	%NewDeck.pressed.connect(_open_create_menu)
	_manage.pressed.connect(_toggle_manage)
	%EditCards.pressed.connect(_open_picker)
	%OpenAppearance.pressed.connect(_open_appearance)
	%HeroFeatured.pressed.connect(_open_featured)
	%HeroEnergy.pressed.connect(_open_energy_from_editor)
	%AppearanceEnergy.pressed.connect(_open_energy_settings)
	_energy_settings.type_requested.connect(_toggle_energy_type)
	_energy_settings.automatic_changed.connect(_set_automatic_energy)
	_energy_settings.close_requested.connect(_close_energy_settings)
	%SaveDeck.pressed.connect(_save_deck)
	%CancelDeck.pressed.connect(_show_list)
	%PickerOkay.pressed.connect(_confirm_cards)
	%AppearanceOkay.pressed.connect(_confirm_appearance)
	%AppearanceCancel.pressed.connect(_leave_appearance)
	%StyleClose.accessibility_name = TextCatalog.get_ui_text(&"collection.showcase.close")
	%StyleClose.pressed.connect(_close_style_sheet)
	%StyleScrim.gui_input.connect(_on_style_scrim_input)
	%StyleDefault.pressed.connect(_select_accessory.bind(0))
	Interaction.bind_reference_press(%StyleClose)
	%ClearCards.text = "−  " + %ClearCards.text
	%ClearCards.pressed.connect(_clear_cards)
	%OpenAutoBuild.pressed.connect(_show_auto_options.bind(false))
	%AutoTrigger.pressed.connect(_show_auto_options.bind(false))
	%AutoTrigger.accessibility_name = _t(&"auto")
	Interaction.bind_reference_press(%AutoTrigger)
	_columns_button.pressed.connect(_toggle_columns)
	Interaction.bind_reference_press(_columns_button)
	_deck_name.placeholder_text = _t(&"default_name")
	_deck_name.text_changed.connect(_change_name)
	_search.placeholder_text = _t(&"search")
	_search.text_changed.connect(_search_owned)
	%OwnedSearchToggle.toggled.connect(_toggle_owned_search)
	_sort_button.pressed.connect(_open_sort_menu)
	_scale_button.pressed.connect(_open_scale_menu)
	Interaction.bind_reference_press(_scale_button)
	for button: Button in [%ZoomOut, %ZoomIn]:
		var step := 1 if button == %ZoomOut else -1
		button.draw.connect(_draw_zoom.bind(button, step))
		button.pressed.connect(_zoom_step.bind(step))
		Interaction.bind_reference_press(button)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#596d88")
	frame.set_corner_radius_all(36)
	frame.shadow_color = Color(0.12, 0.18, 0.26, 0.24)
	frame.shadow_size = 18
	_remove_preview.add_theme_stylebox_override(&"panel", frame)
	_remove_button.text = "−  " + _t(&"remove")
	_remove_button.pressed.connect(_remove_picked)
	Interaction.bind_reference_press(_remove_button)
	_picked_scroll.get_h_scroll_bar().value_changed.connect(func(_value: float) -> void: _hide_removal())
	_picked_scroll.resized.connect(_hide_removal)
	_main_card.pressed.connect(_open_main_menu)
	Interaction.bind_reference_press(_main_card)
	for index in range(PIECES.size()):
		_style_options[index].pressed.connect(_open_style_menu.bind(index))
		Interaction.bind_reference_press(_style_options[index])
		_style_tabs[index].text = _t(StringName(PIECES[index]))
		_style_tabs[index].pressed.connect(_render_style_sheet.bind(index))
		Interaction.bind_reference_press(_style_tabs[index])
	_modal.confirmed.connect(_delete_deck)
	_modal.cancelled.connect(_cancel_modal)
	_modal.choice_selected.connect(_select_menu)
	%AutoCancel.pressed.connect(_close_auto_options)
	_auto_okay.pressed.connect(_apply_auto_build)
	_auto_questions.minimum_size_changed.connect(_layout_auto_panel)
	_auto_panel.minimum_size_changed.connect(_layout_auto_panel)
	_style_scroll.resized.connect(_measure_style_grid)
	_modal.visibility_changed.connect(_emit_workspace_chrome)
	_auto_modal.visibility_changed.connect(_emit_workspace_chrome)
	resized.connect(_layout)
	_refresh_field_theme()
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_refresh_field_theme()


func _refresh_field_theme() -> void:
	var ink := get_theme_color(&"font_color", &"Label")
	var hint := get_theme_color(&"font_color", &"SecondaryLabel")
	var light := Visuals.light(self)
	var modal_panel := _modal.get_node("%Panel") as PanelContainer
	modal_panel.add_theme_stylebox_override(&"panel", Visuals.sheet(light))
	(_modal.get_node("%Title") as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _modal.visible and _menu != Menu.DELETE:
		_style_menu_choices(_menu)
	_auto_panel.add_theme_stylebox_override(&"panel", Visuals.sheet(light))
	Controls.circle(_modal.get_node("%Cancel"), light)
	var confirm := _modal.get_node("%Confirm") as Button
	Controls.circle(confirm, light)
	_tint_removal(confirm)
	for button: Button in [%ListBack, %PickerBack, _manage, %OpenAppearance, %EditCards,
			%ClearCards, %OpenAutoBuild, _scale_button, _columns_button, %OwnedSearchToggle, _sort_button,
			%AppearanceCancel, %AutoCancel, %StyleDefault, _remove_button]:
		Controls.circle(button, light)
	for button: Button in [%PickerOkay, %AppearanceOkay, _auto_okay]:
		Controls.pill(button, light, true)
	for button: Button in [%HeroEnergy, %HeroFeatured, %HeroAccessories]:
		EditorSkin.well(button, light, true)
	for button: Button in [%AppearanceEnergy, _main_card,
			%SleeveStyle, %CoinStyle, %MatStyle]:
		Visuals.button_tile(button, light)
	Visuals.button_tile(%NewDeck, light, true, 40)
	for tile in _deck_list.get_children():
		if tile is VBoxContainer and tile.get_child_count() > 0:
			Visuals.button_tile(tile.get_child(0), light)
			var actions := tile.get_node_or_null("ManageActions") as HBoxContainer
			if actions != null:
				for action: Button in actions.get_children():
					Controls.circle(action, light)
					if action.name == &"DeleteDeck":
						_tint_removal(action)
	for tile: Button in _overview_grid.get_children():
		if not tile.flat:
			EditorSkin.well(tile, light)
	for grid: GridContainer in [_picked_cards, _style_grid]:
		for tile in grid.get_children():
			if tile.has_meta(&"inset_radius"):
				Visuals.button_tile(tile, light, true, tile.get_meta(&"inset_radius"))
	for tab in _style_tabs:
		Visuals.attribute(tab)
	for button: Button in _attribute_buttons.values():
		Visuals.attribute(button)
	_tint_removal(%ClearCards)
	_tint_removal(_remove_button)
	for controls: Dictionary in _owned_controls.values():
		_tint_removal(controls.minus)
	for field: LineEdit in [_deck_name, _search]:
		field.add_theme_stylebox_override(&"normal", get_theme_stylebox(&"normal", &"OptionButton"))
		field.add_theme_stylebox_override(&"focus", get_theme_stylebox(&"focus", &"Button"))
		field.add_theme_color_override(&"font_color", ink)
		field.add_theme_color_override(&"caret_color", ink)
		field.add_theme_color_override(&"font_placeholder_color", hint)
	EditorSkin.back(%Back, light)
	EditorSkin.name_field(_deck_name, light)
	EditorSkin.scrollbar(_overview_scroll.get_v_scroll_bar(), light)
	EditorSkin.actions(%SaveDeck, %CancelDeck, light)
	_editor_count.add_theme_font_size_override(&"font_size", 44)
	var count_ink := Color("#394b65") if light else Color("#eff7ff")
	_editor_count.add_theme_color_override(&"font_color", count_ink)
	_editor_count.add_theme_color_override(&"font_outline_color", count_ink)
	_editor_count.add_theme_constant_override(&"outline_size", 2)
	for button: Button in [%OpenAppearance, %EditCards]:
		button.add_theme_font_size_override(&"font_size", 33)


func _set_name_focus(focused: bool) -> void:
	_deck_name.clear_button_enabled = focused
	_deck_name.queue_redraw()


func _tint_removal(button: Button) -> void:
	var light := get_theme_stylebox(&"normal", &"Button") is StyleBoxFlat
	var ink := Color("#c03d48") if light else Color("#ffacb2")
	for state: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		button.add_theme_color_override(state, ink)


func open(catalog: Array[Dictionary], owned: Dictionary, storage_directory: String) -> void:
	_catalog.clear()
	_ids.clear()
	_art.clear()
	_owned = owned.duplicate()
	_directory = storage_directory
	for card in catalog:
		var id := str(card.get("id", ""))
		if not id.is_empty() and not _catalog.has(id):
			_catalog[id] = card
			_ids.append(id)
	_ids.sort_custom(_number_before)
	_managing = false
	_decks = Workspaces.load_items(_directory, KIND)
	for deck in _decks:
		var saved: Variant = deck.get("cards", {})
		var counts := {}
		if saved is Dictionary:
			for id in saved:
				var count: Variant = saved[id]
				if (count is int or count is float) and count > 0.0 and count <= Rules.MAX_CARDS:
					counts[str(id)] = int(count)
		deck["cards"] = counts
	_show_list()
	show()
	_emit_workspace_chrome()
	_layout()
	Interaction.animate_in(self)


func close() -> void:
	if not visible:
		return
	_modal.dismiss()
	_cancel_modal()
	_close_auto_options()
	_close_energy_settings(false)
	_close_style_sheet(false)
	_hide_removal()
	_draft.clear()
	_picker_cards.clear()
	_appearance.clear()
	_appearance_return = null
	hide()
	closed.emit()


func _back() -> void:
	if _remove_preview.visible:
		_hide_removal()
		return
	if _modal.visible:
		_modal.cancel()
		return
	if _energy_settings.visible:
		_close_energy_settings()
		return
	if _style_chooser.visible:
		_close_style_sheet()
		return
	if _auto_modal.visible:
		_close_auto_options()
		return
	match _page:
		Page.LIST:
			close()
		Page.EDITOR:
			_show_list()
		Page.PICKER:
			_show_editor()
		Page.APPEARANCE:
			_leave_appearance()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


func _set_page(page: Page, title: StringName) -> void:
	_hide_removal()
	var previous := _page
	_page = page
	%HeroTint.visible = page == Page.EDITOR or page == Page.APPEARANCE
	%Header.queue_redraw()
	if previous != page and page != Page.APPEARANCE and previous != Page.APPEARANCE and visible:
		Interaction.animate_in(_insets, 0.15)
		if page == Page.EDITOR:
			Interaction.animate_in(%HeroTint, 0.15)
	_heading.visible = page == Page.LIST
	%Header.visible = page != Page.PICKER
	_list_view.visible = page == Page.LIST
	%Back.visible = page != Page.LIST
	_manage.visible = page == Page.LIST
	%HeaderTrailing.visible = page == Page.LIST
	_editor_view.visible = page == Page.EDITOR or page == Page.APPEARANCE
	_picker_view.visible = page == Page.PICKER
	_appearance_overlay.visible = page == Page.APPEARANCE
	_insets.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if page == Page.APPEARANCE \
		else Control.MOUSE_BEHAVIOR_INHERITED
	_insets.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if page == Page.APPEARANCE \
		else Control.FOCUS_BEHAVIOR_INHERITED
	_heading.text = _t(&"editor_title" if page == Page.APPEARANCE else title)
	_set_status("")
	_layout()
	_emit_workspace_chrome()


func _emit_workspace_chrome() -> void:
	if visible:
		workspace_chrome_changed.emit(_page == Page.LIST, not _modal.visible and not _auto_modal.visible)


func _show_list() -> void:
	_set_page(Page.LIST, &"title")
	_draft = {}
	%DeckTally.text = "%d/%d" % [_decks.size(), DECK_CAPACITY]
	var at_capacity := _decks.size() >= DECK_CAPACITY
	%NewDeck.disabled = at_capacity
	_manage.disabled = _decks.is_empty()
	_managing = _managing and not _decks.is_empty()
	_manage.set_pressed_no_signal(_managing)
	_clear_children(_deck_list, %NewDeck)
	if _decks.is_empty():
		var space := Control.new()
		space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		space.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_deck_list.add_child(space)
	for index in range(_decks.size()):
		_deck_list.add_child(_deck_tile(index, at_capacity))


func _deck_tile(index: int, at_capacity: bool) -> VBoxContainer:
	var deck := _decks[index]
	var tile := VBoxContainer.new()
	tile.name = "SavedDeck%d" % index
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_constant_override(&"separation", 8)
	var name := str(deck.get("name", _t(&"default_name")))
	var cover := _action("", _edit_deck.bind(index), 682.0)
	cover.accessibility_name = name
	cover.tooltip_text = name
	tile.add_child(cover)
	Visuals.button_tile(cover, Visuals.light(self))
	var tint := _case_color(deck)
	Visuals.banner(cover, tint)
	var code := Label.new()
	code.text = "%02d" % (index + 1)
	code.add_theme_font_size_override(&"font_size", 126)
	code.add_theme_color_override(&"font_color", Color.WHITE)
	code.add_theme_color_override(&"font_shadow_color", Color("#385274", 0.26))
	code.add_theme_constant_override(&"shadow_offset_y", 3)
	code.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(code)
	code.position = Vector2(24, -13)
	var art := _face_rect(_representative_id(deck))
	cover.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	art.offset_left = -115.0
	art.offset_right = 65.0
	art.offset_top = 177.0
	art.offset_bottom = 429.0
	Visuals.draw_box(art, tint)
	var caption := Label.new()
	caption.text = name
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_left = 16.0
	caption.offset_right = -16.0
	caption.offset_top = -184.0
	caption.offset_bottom = -75.0
	var count := Label.new()
	count.text = _count_text(Rules.size(deck.get("cards", {})))
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.theme_type_variation = &"SecondaryLabel"
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(count)
	count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	count.offset_top = -76.0
	count.offset_bottom = -14.0
	if _managing:
		var controls := HBoxContainer.new()
		controls.name = "ManageActions"
		controls.add_theme_constant_override(&"separation", 12)
		tile.add_child(controls)
		var duplicate := _action(_t(&"duplicate"), _duplicate_deck.bind(index), 94.0)
		Controls.circle(duplicate, Visuals.light(self))
		duplicate.disabled = at_capacity
		controls.add_child(duplicate)
		var delete := _action(_t(&"delete"), _request_delete.bind(index), 94.0)
		Controls.circle(delete, Visuals.light(self))
		_tint_removal(delete)
		delete.name = "DeleteDeck"
		controls.add_child(delete)
	return tile


func _toggle_manage() -> void:
	_managing = not _managing
	_show_list()


func _open_create_menu() -> void:
	var choices: Array[String] = [_t(&"new"), _t(&"theme_title")]
	if not _decks.is_empty():
		choices.append(_t(&"duplicate"))
	_open_menu(Menu.CREATE, "", choices, -1, %NewDeck)


func _open_menu(menu: Menu, title: String, options: Array[String], selected: int,
		source: Control, bottom := false) -> void:
	_hide_removal()
	_menu = menu
	var disabled: Array[int] = []
	var geometry := Rect2()
	var rows := Vector2(90, 16)
	var cancel_size := Vector2.ZERO
	if menu == Menu.CREATE:
		geometry = CREATE_MENU_RECT
		rows = Vector2(129, 0)
		cancel_size = Vector2(420, 110)
	elif menu == Menu.SORT:
		geometry = SORT_MENU_RECT
		rows = Vector2(114, 24)
		cancel_size = Vector2(139, 137)
	_modal.present_choices(title, options, selected, _t(&"cancel"), _insets, source,
		disabled, "", bottom, geometry, rows, cancel_size)
	_style_menu_choices(menu)


func _style_menu_choices(menu: Menu) -> void:
	var choices := _modal.get_node("%Choices") as GridContainer
	for choice: Button in choices.get_children():
		Visuals.menu_entry(choice, menu == Menu.CREATE)
	var cancel := _modal.get_node("%Cancel") as Button
	cancel.accessibility_name = _t(&"cancel")
	if menu == Menu.SORT:
		cancel.text = "×"
		cancel.add_theme_font_size_override(&"font_size", get_theme_font_size(&"font_size", &"PageTitle"))
	else:
		cancel.remove_theme_font_size_override(&"font_size")


func _select_menu(index: int) -> void:
	var current := _menu
	_menu = Menu.NONE
	match current:
		Menu.CREATE:
			match index:
				0: _new_deck()
				1: _show_auto_options(true)
				2: _open_duplicate_menu()
		Menu.DUPLICATE:
			_duplicate_deck(index)
		Menu.SORT:
			_sort_owned(index)
		Menu.SCALE:
			_resize_picked(index)
		Menu.FEATURED_ORDER:
			_reorder_featured(index)


func _open_duplicate_menu() -> void:
	var options: Array[String] = []
	for item in _decks:
		options.append(str(item.get("name", _t(&"default_name"))))
	_open_menu(Menu.DUPLICATE, _t(&"duplicate"), options, -1, %NewDeck, true)


func _cancel_modal() -> void:
	_menu = Menu.NONE
	_delete_id = ""
	_rank_target = ""
	%RankBackdrop.hide()


func _new_deck(cards: Dictionary = {}, name := "") -> void:
	_draft = {"id": Workspaces.new_id(), "name": _t(&"default_name") if name.is_empty() else name, "cards": cards,
		"main_card_ids": [], "energy_auto": true, "sleeve": STYLE_IDS[0], "coin": STYLE_IDS[0], "mat": STYLE_IDS[0]}
	_overview_scroll.scroll_vertical = 0
	_show_editor()


func _edit_deck(index: int) -> void:
	_draft = _decks[index].duplicate(true)
	_overview_scroll.scroll_vertical = 0
	_show_editor()


func _duplicate_deck(index: int) -> void:
	_draft = _decks[index].duplicate(true)
	_draft["id"] = Workspaces.new_id()
	_draft["name"] = _format(&"copy_name", [str(_draft.get("name", _t(&"default_name")))]).left(_deck_name.max_length)
	_overview_scroll.scroll_vertical = 0
	_show_editor()


func _hero_caption(button: Button, text: String) -> void:
	var caption := Label.new()
	caption.theme_type_variation = &"FieldCaption"
	caption.text = text
	caption.add_theme_font_size_override(&"font_size", 26)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	caption.offset_top = 4.0
	caption.offset_bottom = 44.0


func _case_color(deck: Dictionary) -> Color:
	var style := STYLE_IDS.find(str(deck.get("sleeve", "")))
	if style > 0:
		return STYLE_COLORS[style]
	var types := Rules.resolved_energy_types(deck, _catalog)
	if not types.is_empty():
		var base: Color = EnergyBadge.Badge.COLORS.get(types[0], STYLE_COLORS[0])
		return Color.from_hsv(base.h, maxf(0.4, base.s), maxf(0.73, base.v))
	return Color("#42bc76")


func _show_editor() -> void:
	_set_page(Page.EDITOR, &"editor_title")
	var cards: Dictionary = _draft.get("cards", {})
	_deck_name.text = str(_draft.get("name", ""))
	_editor_count.text = _count_text(Rules.size(cards))
	var tint := _case_color(_draft)
	Visuals.banner(%HeroTint, tint, true)
	Visuals.draw_box(%Representative, tint)
	%Representative.texture = _texture(_representative_id(_draft), true)
	_update_energy_preview(%HeroEnergy, %HeroEnergyBadges, Rules.resolved_energy_types(_draft, _catalog), 72.0)
	_update_featured_preview(%HeroFeatured, %HeroFeaturedCards, Rules.featured_ids(_draft, _catalog))
	for index in range(PIECES.size()):
		var piece: String = PIECES[index]
		var style := maxi(0, STYLE_IDS.find(str(_draft.get(piece, ""))))
		_paint_swatch(_hero_swatches[index], style, index)
	_clear_children(_overview_grid)
	for id in _ordered_cards(cards):
		for copy in range(int(cards[id])):
			_overview_grid.add_child(_overview_tile(id))
	for slot in range(_overview_grid.get_child_count(), Rules.MAX_CARDS):
		_overview_grid.add_child(_overview_tile(""))
	_measure_grid(_overview_grid, _overview_scroll, false)


func _change_name(value: String) -> void:
	_draft["name"] = value


func _save_deck() -> void:
	var name := _deck_name.text.strip_edges()
	if name.is_empty():
		_set_status(_t(&"name_required"))
		_deck_name.grab_focus()
		return
	var problem := Rules.validation_error(_draft.get("cards", {}), _owned, _catalog)
	if not problem.is_empty():
		_set_status(TextCatalog.get_ui_text(problem))
		return
	var item := _draft.duplicate(true)
	item["name"] = name
	_normalize_deck_preferences(item)
	var next: Array[Dictionary] = _decks.duplicate(true)
	var index := _index_for(str(item["id"]))
	if index < 0:
		if next.size() >= DECK_CAPACITY:
			_set_status(_t(&"save_failed"))
			return
		next.append(item)
	else:
		next[index] = item
	if Workspaces.save_items(_directory, KIND, next) != OK:
		_set_status(_t(&"save_failed"))
		return
	_decks = next
	_show_list()
	_set_status(_t(&"saved"))


func _request_delete(index: int, source: Control = null) -> void:
	_delete_id = str(_decks[index].get("id", ""))
	_menu = Menu.DELETE
	var message := _format(&"confirm_delete", [str(_decks[index].get("name", ""))])
	_modal.get_node("%Cancel").remove_theme_font_size_override(&"font_size")
	_modal.present_confirmation(_t(&"delete"), message, _t(&"cancel"), _t(&"delete"), _insets, source)


func _delete_deck() -> void:
	var index := _index_for(_delete_id)
	_cancel_modal()
	if index < 0:
		return
	var next: Array[Dictionary] = _decks.duplicate(true)
	next.remove_at(index)
	if Workspaces.save_items(_directory, KIND, next) != OK:
		_set_status(_t(&"save_failed"))
		return
	_decks = next
	_show_list()
	if not _manage.disabled:
		_manage.grab_focus()
	else:
		%NewDeck.grab_focus()


func _index_for(id: String) -> int:
	for index in range(_decks.size()):
		if str(_decks[index].get("id", "")) == id:
			return index
	return -1


func _open_picker() -> void:
	_picker_cards = (_draft.get("cards", {}) as Dictionary).duplicate()
	_set_page(Page.PICKER, &"picker_title")
	_update_sort_tooltip()
	_columns_button.text = _format(&"columns", [_columns])
	_search.text = _filters
	_owned_grid.columns = _columns
	_rebuild_owned()
	_refresh_picked()


func _confirm_cards() -> void:
	_draft["cards"] = _picker_cards.duplicate()
	_normalize_deck_preferences(_draft)
	_show_editor()


func _clear_cards() -> void:
	_picker_cards.clear()
	_set_status("")
	_refresh_picked()


func _change_card(id: String, amount: int) -> void:
	var count := int(_picker_cards.get(id, 0))
	if amount > 0:
		var problem := Rules.add_error(id, _picker_cards, _owned, _catalog)
		if not problem.is_empty():
			_set_status(TextCatalog.get_ui_text(problem))
			return
	count += amount
	if count <= 0:
		_picker_cards.erase(id)
	else:
		_picker_cards[id] = count
	_set_status("")
	_refresh_picked(id if amount > 0 else "")


func _draw_zoom(button: Button, step: int) -> void:
	var ink := button.get_theme_color(&"font_color")
	var divider := button.size.x - 2.0 if step > 0 else 2.0
	button.draw_line(Vector2(divider, 14.0), Vector2(divider, button.size.y - 14.0), Color(ink, 0.25), 2.0)
	if button.disabled:
		ink.a = 0.33
	var center := button.size * 0.5 - Vector2(4, 4)
	button.draw_arc(center, 17.0, 0.0, TAU, 32, ink, 3.5, true)
	button.draw_line(center + Vector2(12, 12), center + Vector2(26, 26), ink, 4.0, true)
	button.draw_line(center - Vector2(10, 0), center + Vector2(10, 0), ink, 3.5, true)
	if step < 0:
		button.draw_line(center - Vector2(0, 10), center + Vector2(0, 10), ink, 3.5, true)


func _zoom_step(step: int) -> void:
	_resize_picked(clampi(_picker_scale + step, 0, PICKER_SCALES.size() - 1))


func _resize_picked(index: int) -> void:
	if _picker_scale == index:
		return
	# Keep the same card near the center while the row count changes.
	var old_pitch := float(PICKED_WIDTHS[_picker_scale]) + _picked_cards.get_theme_constant(&"h_separation")
	var half := _picked_scroll.size.x * 0.5
	var center := (float(_picked_scroll.scroll_horizontal) + half) / old_pitch
	if not _picker_cards.is_empty():
		center = minf(center, float(Rules.size(_picker_cards)) - 0.5)
	_picker_scale = index
	_refresh_picked()
	var pitch := float(PICKED_WIDTHS[index]) + _picked_cards.get_theme_constant(&"h_separation")
	_picked_scroll.set_deferred("scroll_horizontal", maxi(0, roundi(center * pitch - half)))
	Interaction.animate_in(_picked_cards, 0.10)


func _show_removal(id: String, tile: Button) -> void:
	if _remove_tile == tile:
		_remove_picked()
		return
	_hide_removal()
	_remove_id = id
	_remove_tile = tile
	var extent := tile.size * 1.08
	_remove_preview.size = Vector2(maxf(258.0, extent.x + 50.0), extent.y + 82.0)
	var center := tile.get_global_rect().get_center() - global_position
	var x := clampf(center.x - _remove_preview.size.x * 0.5, 0.0, size.x - _remove_preview.size.x)
	_remove_preview.position = Vector2(x, center.y - _remove_preview.size.y * 0.5 - 12.0)
	%RemoveFace.texture = _texture(id)
	%RemoveFace.size = extent
	%RemoveFace.position = (_remove_preview.size - extent) * 0.5 + Vector2(0, 20)
	_remove_button.accessibility_name = tile.accessibility_name
	_remove_preview.show()
	_remove_button.grab_focus()
	Interaction.animate_in(_remove_preview, 0.075)
	if _owned_controls.has(id):
		var shade: ColorRect = _owned_controls[id].shade
		_owned_scroll.ensure_control_visible(shade)
		shade.color = Color(0.04, 0.76, 0.74, 0.52)
		shade.create_tween().tween_property(shade, ^"color", CARD_MASK, 0.40)


func _remove_picked() -> void:
	if not _remove_id.is_empty():
		_change_card(_remove_id, -1)


func _hide_removal() -> void:
	_remove_preview.hide()
	_remove_id = ""
	_remove_tile = null


func _input(event: InputEvent) -> void:
	if not _remove_preview.visible:
		return
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		if not _remove_button.get_global_rect().has_point(event.position) \
				and not _remove_tile.get_global_rect().has_point(event.position):
			_hide_removal()


func _open_scale_menu() -> void:
	_open_menu(Menu.SCALE, _scale_button.text, PICKER_SCALES, _picker_scale, _scale_button)


func _refresh_picked(added_id := "") -> void:
	_hide_removal()
	_scale_button.text = PICKER_SCALES[_picker_scale]
	%ZoomIn.disabled = _picker_scale == 0
	%ZoomOut.disabled = _picker_scale == PICKER_SCALES.size() - 1
	%ZoomIn.accessibility_name = "+ " + PICKER_SCALES[maxi(0, _picker_scale - 1)]
	%ZoomOut.accessibility_name = "− " + PICKER_SCALES[mini(PICKER_SCALES.size() - 1, _picker_scale + 1)]
	_picker_count.text = _count_text(Rules.size(_picker_cards))
	%ClearCards.disabled = _picker_cards.is_empty()
	var width: float = PICKED_WIDTHS[_picker_scale]
	var rows := 1 if _picker_scale == 0 else 2
	_picked_cards.add_theme_constant_override(&"h_separation", 6 if _picker_scale == 2 else 14)
	var spacing := float(_picked_cards.get_theme_constant(&"v_separation"))
	_picked_cards.columns = floori(float(Rules.MAX_CARDS) / float(rows))
	var tile_height := ceilf(width / CARD_ASPECT)
	# At 100% a single centered row occupies the same tray as two 50% rows.
	var tray_width: float = PICKED_WIDTHS[maxi(1, _picker_scale)]
	_picked_scroll.custom_minimum_size.y = 2.0 * ceilf(tray_width / CARD_ASPECT) + spacing + 18.0
	var prior_scroll := _picked_scroll.scroll_horizontal
	_clear_children(_picked_cards)
	for id in _ordered_cards(_picker_cards):
		for copy in range(int(_picker_cards[id])):
			var tile := Button.new()
			tile.pressed.connect(_show_removal.bind(id, tile))
			Interaction.bind_reference_press(tile)
			tile.custom_minimum_size = Vector2(width, tile_height)
			tile.tooltip_text = _t(&"remove") + " " + _card_name(id)
			tile.accessibility_name = tile.tooltip_text
			_picked_cards.add_child(tile)
			var face := _face_rect(id)
			tile.add_child(face)
			face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			face.offset_left = 3.0
			face.offset_top = 3.0
			face.offset_right = -3.0
			face.offset_bottom = -3.0
			if id == added_id and copy == int(_picker_cards[id]) - 1:
				Interaction.animate_in(tile, 0.085)
				_reveal_added_card.call_deferred(weakref(tile))
	for slot in range(maxi(0, Rules.MAX_CARDS - Rules.size(_picker_cards))):
		var placeholder := Button.new()
		placeholder.custom_minimum_size = Vector2(width, tile_height)
		placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		placeholder.focus_mode = Control.FOCUS_NONE
		Visuals.button_tile(placeholder, Visuals.light(self), true, 12)
		placeholder.draw.connect(Visuals.draw_plus.bind(placeholder))
		_picked_cards.add_child(placeholder)
	if added_id.is_empty():
		_picked_scroll.set_deferred("scroll_horizontal", prior_scroll)
	_refresh_owned_controls()


func _reveal_added_card(reference: WeakRef) -> void:
	# Several taps in one frame can rebuild the entire tray before layout runs.
	var tile := reference.get_ref() as Control
	if tile != null and tile.get_parent() == _picked_cards:
		_picked_scroll.ensure_control_visible(tile)


func _search_owned(text: String) -> void:
	_filters = text
	_owned_scroll.scroll_vertical = 0
	_rebuild_owned()


func _toggle_owned_search(enabled: bool) -> void:
	_search.visible = enabled
	%OwnedSearchSpacer.visible = not enabled
	if enabled:
		_search.grab_focus()


func _sort_owned(index: int) -> void:
	_sort = index as Sort
	_update_sort_tooltip()
	_owned_scroll.scroll_vertical = 0
	_rebuild_owned()


func _update_sort_tooltip() -> void:
	_sort_button.tooltip_text = _t(SORT_KEYS[_sort])


func _open_sort_menu() -> void:
	var options: Array[String] = []
	for key in SORT_KEYS:
		options.append(_t(key))
	_open_menu(Menu.SORT, _sort_button.text, options, _sort, _sort_button, true)


func _toggle_columns() -> void:
	_columns = 5 if _columns == 3 else 3
	_columns_button.text = _format(&"columns", [_columns])
	_owned_grid.columns = _columns
	_measure_grid(_owned_grid, _owned_scroll, true)


func _rebuild_owned() -> void:
	_hide_removal()
	_owned_controls.clear()
	_clear_children(_owned_grid)
	var badge := StyleBoxFlat.new()
	badge.bg_color = Color("#485c73")
	badge.corner_radius_top_right = 32
	badge.corner_radius_bottom_left = 12
	var ids: Array[String] = []
	var query := _filters.strip_edges().to_lower()
	for id in _ids:
		var number := str(_catalog[id].get("number", ""))
		if int(_owned.get(id, 0)) > 0 and (query.is_empty() or query in _card_name(id).to_lower()
				or query in number.to_lower() or query in id.to_lower()):
			ids.append(id)
	ids.sort_custom(_owned_before)
	for id in ids:
		var tile := Control.new()
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_owned_grid.add_child(tile)
		var full_tile := _action("", _change_card.bind(id, 1), 0.0)
		full_tile.accessibility_name = _t(&"add") + " " + _card_name(id)
		tile.add_child(full_tile)
		full_tile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var face := _face_rect(id)
		full_tile.add_child(face)
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var count := Label.new()
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count.theme_type_variation = &"SecondaryLabel"
		count.add_theme_color_override(&"font_color", Color.WHITE)
		count.add_theme_stylebox_override(&"normal", badge)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		full_tile.add_child(count)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		count.offset_top = -50.0
		count.offset_right = 144.0
		var shade := ColorRect.new()
		shade.color = CARD_MASK
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		full_tile.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var ratio := Label.new()
		ratio.theme_type_variation = &"PageTitle"
		ratio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ratio.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ratio.add_theme_color_override(&"font_color", Color.WHITE)
		ratio.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ratio.clip_text = true
		shade.add_child(ratio)
		ratio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var minus := _owned_step(tile, id, -1)
		var plus := _owned_step(tile, id, 1)
		_owned_controls[id] = { "minus": minus, "plus": plus, "count": count, "full": full_tile,
			"shade": shade, "ratio": ratio }
	%NoOwned.text = _t(&"no_results") if not query.is_empty() else _t(&"no_owned")
	%NoOwned.visible = ids.is_empty()
	_refresh_owned_controls()
	_measure_grid(_owned_grid, _owned_scroll, true)


func _owned_step(tile: Control, id: String, step: int) -> Button:
	var button := _action("−" if step < 0 else "+", _change_card.bind(id, step), 72.0)
	button.tooltip_text = _t(&"remove" if step < 0 else &"add") + " " + _card_name(id)
	button.accessibility_name = button.tooltip_text
	if step < 0:
		_tint_removal(button)
	var round_close := _energy_settings.get_node("%EnergyClose") as Button
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		button.add_theme_stylebox_override(state, round_close.get_theme_stylebox(state))
	button.add_theme_font_size_override(&"font_size", get_theme_font_size(&"font_size", &"SecondaryLabel"))
	tile.add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT if step < 0 else Control.PRESET_TOP_RIGHT)
	button.offset_left = 0.0 if step < 0 else -72.0
	button.offset_right = 72.0 if step < 0 else 0.0
	button.offset_bottom = 72.0
	return button


func _refresh_owned_controls() -> void:
	for id: String in _owned_controls:
		var controls: Dictionary = _owned_controls[id]
		var count := int(_picker_cards.get(id, 0))
		var problem := Rules.add_error(id, _picker_cards, _owned, _catalog)
		var hint := _t(&"add") + " " + _card_name(id) if problem.is_empty() else TextCatalog.get_ui_text(problem)
		controls.minus.visible = count > 0
		controls.plus.visible = count > 0 and problem.is_empty()
		controls.count.visible = count == 0
		controls.count.text = str(_owned[id])
		controls.full.disabled = not problem.is_empty()
		controls.full.tooltip_text = hint
		controls.shade.visible = count > 0
		controls.ratio.text = "%d/%d" % [count, int(_owned[id])]


func _show_auto_options(from_theme: bool) -> void:
	_hide_removal()
	_auto_from_theme = from_theme
	_attributes.clear()
	_attribute_buttons.clear()
	_clear_children(_auto_attributes)
	var types: Array[String] = []
	for id in _ids:
		var type := str(_catalog[id].get("card_type", "")).strip_edges().to_lower()
		if int(_owned.get(id, 0)) > 0 and not type.is_empty() and type not in types and type not in Rules.SUPPORT_TYPES:
			types.append(type)
	if types.is_empty():
		_set_status(_t(&"no_attributes"))
		return
	# Match the Energy sheet's pairings and keep any non-Energy card types available.
	var ordered: Array[String] = []
	for energy in Rules.ENERGY_TYPES:
		if energy in types:
			ordered.append(energy)
	for type in types:
		if type not in ordered:
			ordered.append(type)
	%AutoTitle.text = _t(&"theme_title" if from_theme else &"auto")
	%AutoInstructions.text = _t(&"theme_help" if from_theme else &"auto_help")
	for type in ordered:
		var button := Button.new()
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(0, 86)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text = _type_name(type)
		button.toggled.connect(func(enabled: bool) -> void: _toggle_attribute(type, enabled))
		Interaction.bind_reference_press(button)
		_auto_attributes.add_child(button)
		Visuals.attribute(button)
		var badge := EnergyBadge.make_badge(type, 64.0)
		button.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_KEEP_SIZE)
		badge.offset_left = 18.0
		badge.offset_right = 82.0
		_attribute_buttons[type] = button
	_refresh_attribute_buttons()
	_insets.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_insets.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_auto_modal.show()
	%AutoScroll.scroll_vertical = 0
	_layout_auto_panel()
	Interaction.animate_reference_overlay(_auto_panel, %AutoScrim, false, 0.14)
	(_auto_attributes.get_child(0) as Button).grab_focus()


func _close_auto_options() -> void:
	if not _auto_modal.visible:
		return
	_auto_modal.hide()
	_insets.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_insets.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	var source: Button = %NewDeck if _auto_from_theme else %AutoTrigger
	source.grab_focus()


func _toggle_attribute(type: String, enabled: bool) -> void:
	if not _attribute_buttons.has(type):
		return
	if enabled and type not in _attributes and _attributes.size() < 2:
		_attributes.append(type)
	elif not enabled:
		_attributes.erase(type)
	_refresh_attribute_buttons()


func _refresh_attribute_buttons() -> void:
	for type: String in _attribute_buttons:
		var button: Button = _attribute_buttons[type]
		button.set_pressed_no_signal(type in _attributes)
		button.disabled = _attributes.size() >= 2 and type not in _attributes
	_auto_okay.disabled = _attributes.is_empty()


func _apply_auto_build() -> void:
	if _attributes.is_empty():
		return
	_close_auto_options()
	if _auto_from_theme:
		var names := PackedStringArray()
		for type in _attributes:
			names.append(_type_name(type))
		var cards := Rules.fill({}, _attributes, _ids, _owned, _catalog)
		var total := Rules.size(cards)
		_new_deck(cards, _format(&"theme_name", [" / ".join(names)]))
		%EditCards.grab_focus()
		_set_status(_format(&"auto_result", [total, total, Rules.MAX_CARDS]))
		return
	var before := Rules.size(_picker_cards)
	_picker_cards = Rules.fill(_picker_cards, _attributes, _ids, _owned, _catalog)
	var total := Rules.size(_picker_cards)
	_refresh_picked()
	_set_status(_format(&"auto_result", [total - before, total, Rules.MAX_CARDS]))


func _type_name(type: String) -> String:
	var name := TextCatalog.get_ui_text(StringName("collection.type." + type))
	return type.capitalize() if name.begins_with("$") else name


func _open_appearance(origin: Control = null) -> void:
	_appearance_return = origin if origin != null else %OpenAppearance
	_appearance = {
		"main_card_ids": Rules.featured_ids(_draft, _catalog),
		"energy_auto": Rules.automatic_energy_enabled(_draft),
	}
	if _draft.has("energy_types"):
		_appearance["energy_types"] = Rules.manual_energy_types(_draft["energy_types"])
	_main_choices = _ordered_cards(_draft.get("cards", {}))
	_set_page(Page.APPEARANCE, &"appearance")
	_set_appearance_surfaces_visible(true)
	for index in range(PIECES.size()):
		var piece: String = PIECES[index]
		var style := maxi(0, STYLE_IDS.find(str(_draft.get(piece, ""))))
		_choose_style(style, index)
	_refresh_appearance_featured()
	_refresh_appearance_energy()
	Interaction.animate_reference_overlay(_appearance_panel, %AppearanceScrim, false, 0.04)


func _open_accessories() -> void:
	_open_appearance(%HeroAccessories)
	_open_style_menu(0)


func _open_featured() -> void:
	_open_appearance(%HeroFeatured)
	_open_main_menu()


func _open_energy_from_editor() -> void:
	_open_appearance(%HeroEnergy)
	_open_energy_settings()


func _appearance_deck() -> Dictionary:
	var display := _appearance.duplicate()
	display["cards"] = _draft.get("cards", {})
	return display


func _refresh_appearance_featured() -> void:
	_update_featured_preview(_main_card, %AppearanceFeaturedCards, _appearance["main_card_ids"])
	Visuals.draw_box(%AppearanceCard, _case_color(_appearance_deck()))
	%AppearanceCard.texture = _texture(_representative_id(_appearance_deck()), true)


func _update_featured_preview(button: Button, row: HBoxContainer, ids: Array[String]) -> void:
	_clear_children(row)
	button.text = _t(&"automatic") if button == _main_card and ids.is_empty() else ""
	button.queue_redraw()
	var names := PackedStringArray()
	for index in ids.size():
		var id := ids[index]
		var height := (186.0 if index == 0 else 145.0) if button == _main_card else (141.0 if index == 0 else 130.0)
		var card := _face_rect(id, Vector2(0, height))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_SHRINK_END if button == _main_card else Control.SIZE_SHRINK_CENTER
		card.size_flags_stretch_ratio = 1.27 if index == 0 else 1.0
		row.add_child(card)
		names.append(_card_name(id))
	button.accessibility_name = _t(&"main_card") + " · " + (_t(&"automatic") if ids.is_empty() else " / ".join(names))
	button.tooltip_text = button.accessibility_name


func _update_energy_preview(button: Button, row: HBoxContainer, types: Array[String], diameter: float) -> void:
	_clear_children(row)
	button.text = _t(&"energy_empty") if button == %AppearanceEnergy and types.is_empty() else ""
	button.queue_redraw()
	var names := PackedStringArray()
	for type in types:
		row.add_child(EnergyBadge.make_badge(type, diameter))
		names.append(_type_name(type))
	_resize_energy_badges(row, diameter)
	button.accessibility_name = _t(&"energy_title") + " · " + (_t(&"energy_empty") if types.is_empty() else " / ".join(names))
	button.tooltip_text = button.accessibility_name


func _resize_energy_badges(row: HBoxContainer, diameter: float) -> void:
	var scaled := diameter * clampf(_safe_area.size.x / 1125.0, 0.42, 1.0)
	for badge: Control in row.get_children():
		badge.custom_minimum_size = Vector2.ONE * scaled


func _refresh_appearance_energy() -> void:
	var types := Rules.resolved_energy_types(_appearance_deck(), _catalog)
	Visuals.draw_box(%AppearanceCard, _case_color(_appearance_deck()))
	_update_energy_preview(%AppearanceEnergy, %AppearanceEnergyBadges, types, 118.0)
	if _energy_settings.visible:
		_energy_settings.update_selection(types, bool(_appearance["energy_auto"]))


func _open_energy_settings() -> void:
	_block_appearance_for_sheet(true)
	_energy_settings.open(Rules.resolved_energy_types(_appearance_deck(), _catalog),
		bool(_appearance["energy_auto"]), _safe_area)


func _toggle_energy_type(type: String) -> void:
	var types := Rules.resolved_energy_types(_appearance_deck(), _catalog)
	if type in types:
		types.erase(type)
	elif types.size() < Rules.MAX_ENERGY_TYPES and type in Rules.ENERGY_TYPES:
		types.append(type)
	else:
		_energy_settings.update_selection(types, bool(_appearance["energy_auto"]))
		return
	_appearance["energy_auto"] = false
	_appearance["energy_types"] = types
	_refresh_appearance_energy()


func _set_automatic_energy(enabled: bool) -> void:
	if not enabled and not _appearance.has("energy_types"):
		_appearance["energy_types"] = Rules.resolved_energy_types(_appearance_deck(), _catalog)
	_appearance["energy_auto"] = enabled
	_refresh_appearance_energy()


func _set_appearance_surfaces_visible(shown: bool) -> void:
	_appearance_panel.visible = shown
	%AppearanceScrim.visible = shown


func _block_appearance_for_sheet(hide_surfaces: bool) -> void:
	_appearance_overlay.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_appearance_overlay.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_set_appearance_surfaces_visible(not hide_surfaces)


func _open_main_menu() -> void:
	_open_style_sheet(-1)


func _main_caption(id: String) -> String:
	return _card_name(id) + "  ·  " + str(_catalog[id].get("number", ""))


func _open_style_menu(piece: int) -> void:
	_open_style_sheet(piece)


func _open_style_sheet(piece: int) -> void:
	_block_appearance_for_sheet(piece < 0)
	%StyleScrim.material = _featured_scrim_material
	_style_chooser.show()
	_render_style_sheet(piece)
	Interaction.animate_reference_overlay(_style_panel, %StyleScrim, true, 0.02)
	%StyleClose.grab_focus()


func _render_style_sheet(piece: int) -> void:
	_accessory = piece
	var featured := piece < 0
	%StyleTitle.text = _t(&"featured_title" if featured else &"appearance")
	%StyleTitle.theme_type_variation = &"PageTitle"
	%StyleTitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if featured else HORIZONTAL_ALIGNMENT_LEFT
	%FeaturedHint.visible = featured
	%FeaturedEmpty.visible = featured and _main_choices.is_empty()
	%FeaturedBottomGap.visible = featured
	%StyleTabs.visible = not featured
	%StyleDefault.visible = not featured
	_update_style_close_skin()
	for i in range(_style_tabs.size()):
		_style_tabs[i].set_pressed_no_signal(i == piece)
	_clear_children(_style_grid)
	if featured:
		for id in _main_choices:
			if _catalog.has(id):
				_style_grid.add_child(_featured_tile(id))
	else:
		for index in range(STYLE_IDS.size()):
			var choice := _action("", _select_accessory.bind(index), 120.0)
			choice.toggle_mode = true
			choice.tooltip_text = _t(StringName(STYLE_IDS[index]))
			choice.accessibility_name = choice.tooltip_text
			_style_grid.add_child(choice)
			Visuals.button_tile(choice, Visuals.light(self), true, 42)
			choice.draw.connect(Visuals.selection.bind(choice))
			var sample := Panel.new()
			sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
			choice.add_child(sample)
			sample.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			sample.offset_left = 45.0
			sample.offset_right = -45.0
			sample.offset_top = 48.0
			sample.offset_bottom = -48.0
			_paint_swatch(sample, index, piece)
	_style_scroll.scroll_vertical = 0
	_layout_style_sheet()
	_measure_style_grid.call_deferred()
	if featured:
		_mark_featured_choices()
	else:
		_mark_accessory_choice()


func _update_style_close_skin() -> void:
	var button: Button = %StyleClose
	var round_close := _energy_settings.get_node("%EnergyClose") as Button
	button.custom_minimum_size = Vector2(132, 132)
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		button.add_theme_stylebox_override(state, round_close.get_theme_stylebox(state))
	button.add_theme_font_size_override(&"font_size", round_close.get_theme_font_size(&"font_size"))


func _featured_tile(id: String) -> Button:
	var choice := _action("", _toggle_featured.bind(id), 120.0)
	choice.set_meta(&"card_id", id)
	choice.tooltip_text = _main_caption(id)
	choice.accessibility_name = choice.tooltip_text
	var card := _face_rect(id)
	choice.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.name = "SelectedShade"
	shade.color = Color(0.12, 0.18, 0.26, 0.38)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	choice.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mark := _action("", _open_featured_rank.bind(id, choice), 0.0)
	mark.name = "SelectedMark"
	choice.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#485c73")
	background.set_corner_radius_all(70)
	var highlight := background.duplicate() as StyleBoxFlat
	highlight.bg_color = background.bg_color.lightened(0.16)
	for style in [&"normal", &"hover", &"pressed"]:
		mark.add_theme_stylebox_override(style, background if style == &"normal" else highlight)
	for state in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		mark.add_theme_color_override(state, Color.WHITE)
	mark.add_theme_font_size_override(&"font_size", get_theme_font_size(&"font_size", &"PageTitle"))
	return choice


func _toggle_featured(id: String) -> void:
	var selected: Array[String] = _appearance["main_card_ids"]
	if id in selected:
		selected.erase(id)
	elif selected.size() < Rules.MAX_FEATURED_CARDS:
		selected.append(id)
	_mark_featured_choices()
	_refresh_appearance_featured()


func _mark_featured_choices() -> void:
	var selected: Array[String] = _appearance["main_card_ids"]
	%FeaturedHint.text = _format(&"featured_help", [selected.size(), Rules.MAX_FEATURED_CARDS])
	for item: Button in _style_grid.get_children():
		var id: String = item.get_meta(&"card_id")
		var rank := selected.find(id)
		var mark := item.get_node("SelectedMark") as Button
		var secondary := item.get_node("SelectedShade") as ColorRect
		secondary.visible = rank >= 0
		mark.visible = rank >= 0
		mark.text = str(rank + 1) if rank >= 0 else ""
		mark.accessibility_name = _format(&"featured_rank_name", [rank + 1, _card_name(id)]) if rank >= 0 else ""
		mark.tooltip_text = _t(&"featured_order")


func _open_featured_rank(id: String, tile: Button) -> void:
	var selected: Array[String] = _appearance["main_card_ids"]
	var position := selected.find(id)
	if position < 0:
		return
	_rank_target = id
	_menu = Menu.FEATURED_ORDER
	var choices: Array[String] = []
	for index in selected.size():
		choices.append(_format(&"featured_position", [index + 1]))
	choices.append(_t(&"featured_remove"))
	%RankBackdrop.show()
	_modal.present_choices(_t(&"featured_order"), choices, position, _t(&"cancel"), _style_chooser,
		tile.get_node("SelectedMark") as Button)
	_style_menu_choices(Menu.FEATURED_ORDER)


func _reorder_featured(index: int) -> void:
	%RankBackdrop.hide()
	var id := _rank_target
	_rank_target = ""
	var selected: Array[String] = _appearance["main_card_ids"]
	var position := selected.find(id)
	if position < 0 or index < 0 or index > selected.size():
		return
	var removed := index == selected.size()
	selected.remove_at(position)
	if not removed:
		selected.insert(index, id)
	_mark_featured_choices()
	_refresh_appearance_featured()
	if removed:
		for tile: Button in _style_grid.get_children():
			if tile.get_meta(&"card_id") == id:
				tile.grab_focus()
				break


func _select_accessory(index: int) -> void:
	_choose_style(index, _accessory)
	_mark_accessory_choice()


func _mark_accessory_choice() -> void:
	var selected := STYLE_IDS.find(str(_appearance[PIECES[_accessory]]))
	for item: Button in _style_grid.get_children():
		item.set_pressed_no_signal(item.get_index() == selected)


func _on_style_scrim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed \
			or event is InputEventScreenTouch and not event.pressed and not event.canceled:
		%StyleScrim.accept_event()
		_close_style_sheet()


func _close_style_sheet(animated := true) -> void:
	var source := _main_card if _accessory < 0 else _style_options[_accessory]
	_close_appearance_sheet(_style_chooser, _style_panel, %StyleScrim, source, animated)


func _close_energy_settings(animated := true) -> void:
	_close_appearance_sheet(_energy_settings, _energy_panel, _energy_scrim, %AppearanceEnergy, animated)


func _close_appearance_sheet(sheet: Control, panel: Control, scrim: ColorRect, source: Button, animated: bool) -> void:
	if not sheet.visible:
		return
	if not animated:
		Interaction.cancel_overlay_motion(panel)
		_finish_appearance_sheet(sheet, source, false)
	elif not _closing_sheet:
		_closing_sheet = true
		sheet.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		sheet.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		Interaction.animate_reference_overlay_exit(panel, scrim, _finish_appearance_sheet.bind(sheet, source, true))


func _finish_appearance_sheet(sheet: Control, source: Button, restore_focus: bool) -> void:
	if sheet == _energy_settings:
		_energy_settings.dismiss()
	else:
		sheet.hide()
	sheet.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	sheet.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_closing_sheet = false
	_set_appearance_surfaces_visible(true)
	_appearance_overlay.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_appearance_overlay.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if restore_focus and source.is_visible_in_tree():
		source.grab_focus()


func _choose_style(index: int, piece: int) -> void:
	_appearance[PIECES[piece]] = STYLE_IDS[index]
	_paint_swatch(_swatches[piece], index, piece)
	_style_options[piece].accessibility_name = _swatches[piece].tooltip_text
	_style_options[piece].tooltip_text = _swatches[piece].tooltip_text
	if piece == 0:
		Visuals.draw_box(%AppearanceCard, _case_color(_appearance_deck()))


func _paint_swatch(swatch: Panel, index: int, piece: int) -> void:
	Visuals.paint_swatch(swatch, STYLE_COLORS[index], piece)
	swatch.tooltip_text = _t(StringName(PIECES[piece])) + " · " + _t(StringName(STYLE_IDS[index]))


func _confirm_appearance() -> void:
	_draft.merge(_appearance, true)
	_normalize_deck_preferences(_draft)
	_leave_appearance()


func _leave_appearance() -> void:
	var origin := _appearance_return
	_appearance_return = null
	_appearance.clear()
	_show_editor()
	if is_instance_valid(origin) and origin.is_visible_in_tree():
		origin.grab_focus()


func _representative_id(deck: Dictionary) -> String:
	var cards: Dictionary = deck.get("cards", {})
	var chosen := Rules.featured_ids(deck, _catalog)
	if not chosen.is_empty():
		return chosen[0]
	for id in _ordered_cards(cards):
		if _catalog.has(id):
			return id
	return ""


func _normalize_deck_preferences(deck: Dictionary) -> void:
	var chosen := Rules.featured_ids(deck, _catalog)
	deck["main_card_ids"] = chosen
	deck["main_card_id"] = chosen[0] if not chosen.is_empty() else ""
	var automatic := Rules.automatic_energy_enabled(deck)
	deck["energy_auto"] = automatic
	if deck.has("energy_types") or not automatic:
		deck["energy_types"] = Rules.manual_energy_types(deck.get("energy_types", []))


func _ordered_cards(cards: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for id in cards:
		if int(cards[id]) > 0:
			ids.append(str(id))
	ids.sort_custom(_number_before)
	return ids


func _number_before(a: String, b: String) -> bool:
	var first: Dictionary = _catalog.get(a, {})
	var second: Dictionary = _catalog.get(b, {})
	var group := str(first.get("series_id", "")).naturalnocasecmp_to(str(second.get("series_id", "")))
	if group != 0:
		return group < 0
	var number := str(first.get("series_number", first.get("number", a))).naturalnocasecmp_to(
		str(second.get("series_number", second.get("number", b))))
	return a.naturalnocasecmp_to(b) < 0 if number == 0 else number < 0


func _owned_before(a: String, b: String) -> bool:
	var order := 0
	match _sort:
		Sort.NAME:
			order = _card_name(a).naturalnocasecmp_to(_card_name(b))
		Sort.TYPE:
			order = str(_catalog[a].get("card_type", "")).naturalnocasecmp_to(str(_catalog[b].get("card_type", "")))
		Sort.RARITY:
			order = Booster.tier_of(_catalog[b]) - Booster.tier_of(_catalog[a])
		Sort.COPIES:
			order = int(_owned[b]) - int(_owned[a])
	return _number_before(a, b) if order == 0 else order < 0


func _card_name(id: String) -> String:
	return str((_catalog.get(id, {}) as Dictionary).get("name", id))


func _texture(id: String, full_size := false) -> Texture2D:
	if id.is_empty():
		return null
	if full_size:
		return Booster.load_card_face(_catalog.get(id, {"id": id}), true)
	if not _art.has(id):
		_art[id] = Booster.load_card_face(_catalog.get(id, {"id": id}))
	return _art[id]


func _face_rect(id: String, minimum := Vector2.ZERO) -> TextureRect:
	var face := TextureRect.new()
	face.texture = _texture(id)
	face.custom_minimum_size = minimum
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return face


func _overview_tile(id: String) -> Button:
	var tile := _action("", _open_picker, 0.0)
	var empty := id.is_empty()
	tile.tooltip_text = %EmptyDraft.text if empty else _card_name(id) + " · " + _t(&"edit_cards")
	tile.accessibility_name = tile.tooltip_text
	if empty:
		EditorSkin.well(tile, Visuals.light(self))
		tile.draw.connect(EditorSkin.slot.bind(tile))
	else:
		tile.flat = true
		var art := _face_rect(id)
		tile.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return tile


func _action(title: String, callback: Callable, height := 102.0) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0.0, height)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.text = title
	button.pressed.connect(callback)
	Interaction.bind_reference_press(button)
	return button


func _layout() -> void:
	var safe := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var display_safe := DisplayServer.get_display_safe_area()
		if display_safe.has_area():
			var to_local := get_screen_transform().affine_inverse()
			var start := to_local * Vector2(display_safe.position)
			var end := to_local * Vector2(display_safe.end)
			var clipped := safe.intersection(Rect2(start, end - start))
			if clipped.has_area():
				safe = clipped
	_safe_area = safe
	var gutter := maxf(safe.size.x * (18.0 / 420.0), (safe.size.x - MAX_CONTENT_WIDTH) * 0.5)
	var editor := _editor_view.visible
	var top := {Page.LIST: 86.0, Page.EDITOR: 72.0, Page.PICKER: 62.0, Page.APPEARANCE: 72.0}
	var footer := 184.0 if _page == Page.LIST else 44.0
	var height_scale := clampf(safe.size.y / 2436.0, 0.66, 1.0)
	%Header.custom_minimum_size.y = 72.0 if editor else 112.0
	%Content.add_theme_constant_override(&"separation", roundi(36.0 * height_scale) if editor else 22)
	if editor:
		# The scrollable tray extends underneath fixed actions. Its tail keeps the last row reachable.
		footer = 0.0
		var lift := roundf(48.0 * height_scale)
		%EditorActions.offset_top = -132.0 - lift
		%EditorActions.offset_bottom = -lift
		# Intercept gaps and the bottom margin without obscuring the exposed card row.
		%EditorFooterShield.offset_top = %EditorActions.offset_top
		%OverviewTail.custom_minimum_size.y = 166.0 + lift
		%Identity.add_theme_constant_override(&"separation", roundi(26.0 * height_scale))
		%EditorCountGap.custom_minimum_size.y = 78.0 * height_scale
	_insets.add_theme_constant_override(&"margin_left", roundi(safe.position.x + gutter))
	_insets.add_theme_constant_override(&"margin_right", roundi(size.x - safe.end.x + gutter))
	_insets.add_theme_constant_override(&"margin_top", roundi(safe.position.y + float(top[_page]) * height_scale))
	_insets.add_theme_constant_override(&"margin_bottom", roundi(size.y - safe.end.y + footer * height_scale))
	_layout_auto_panel()
	if _appearance_overlay.visible:
		var width := minf(1125.0, safe.size.x)
		var panel_scale := width / 1125.0
		%AppearanceEdgeLeft.custom_minimum_size.x = 44.0 * panel_scale
		%AppearanceEdgeRight.custom_minimum_size.x = 44.0 * panel_scale
		%AppearanceCenterGap.custom_minimum_size.x = 51.0 * panel_scale
		%AppearanceTopGap.custom_minimum_size.y = 120.0 * height_scale
		_appearance_panel.position = Vector2(safe.get_center().x - width * 0.5, safe.position.y).round()
		_appearance_panel.size = Vector2(width, minf(1420.0, safe.size.y * 0.78))
	_resize_energy_badges(%HeroEnergyBadges, 72.0)
	_resize_energy_badges(%AppearanceEnergyBadges, 118.0)
	if _energy_settings.visible:
		_energy_settings.set_safe_area(safe)
	_layout_style_sheet()
	_measure_grid.call_deferred(_overview_grid, _overview_scroll, false)
	_measure_grid.call_deferred(_owned_grid, _owned_scroll, true)


func _layout_auto_panel() -> void:
	if not _auto_modal.visible or not _safe_area.has_area():
		return
	var width := minf(MAX_CONTENT_WIDTH, _safe_area.size.x * (384.0 / 420.0))
	var height := minf(1412.0, _safe_area.size.y * (538.0 / 928.0))
	var spacing_scale := clampf(_safe_area.size.y / 2436.0, 0.36, 1.0)
	%AutoIntroGap.custom_minimum_size.y = 110.0 * spacing_scale
	%AutoTypesGap.custom_minimum_size.y = 117.0 * spacing_scale
	_auto_panel.size = Vector2(width, height)
	_auto_panel.position = (_safe_area.get_center() - _auto_panel.size * 0.5).round()


func _layout_style_sheet() -> void:
	if not _style_chooser.visible or not _safe_area.has_area():
		return
	var top := 186.0 / 928.0 if _accessory < 0 else 46.0 / 928.0
	var width := minf(1125.0, _safe_area.size.x)
	var y := _safe_area.position.y + _safe_area.size.y * top
	%StyleHead.custom_minimum_size.y = 184.0 * clampf(_safe_area.size.y / 2436.0, 0.70, 1.0) \
		if _accessory < 0 else 146.0
	_style_panel.position = Vector2(_safe_area.get_center().x - width * 0.5, y).round()
	_style_panel.size = Vector2(width, _safe_area.end.y - y)


func _measure_style_grid() -> void:
	if not _style_chooser.visible:
		return
	var gaps := _style_grid.get_theme_constant(&"h_separation") * 2
	var scrollbar := _style_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var width := floorf(maxf(90.0, _style_scroll.size.x - gaps - scrollbar) / 3.0)
	for choice: Control in _style_grid.get_children():
		choice.custom_minimum_size = Vector2(width, ceilf(width / CARD_ASPECT) if _accessory < 0 else width)
		if _accessory < 0:
			var mark := choice.get_node("SelectedMark") as Button
			var half := minf(67.0, width * 0.2)
			mark.offset_left = -half
			mark.offset_top = -half
			mark.offset_right = half
			mark.offset_bottom = half


func _measure_grid(grid: GridContainer, scroll: ScrollContainer, controls: bool) -> void:
	var available := scroll.size.x
	if available <= 40.0:
		available = maxf(240.0, minf(size.x, MAX_CONTENT_WIDTH) - 56.0)
	var gap := float(grid.get_theme_constant(&"h_separation")) * float(grid.columns - 1)
	var scrollbar := scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var width := floorf(maxf(1.0, available - gap - scrollbar) / grid.columns)
	for tile: Control in grid.get_children():
		tile.custom_minimum_size = Vector2(width, ceilf(width / CARD_ASPECT))
	if controls:
		for entry: Dictionary in _owned_controls.values():
			var digits := maxi(3, entry.ratio.text.length())
			var font_size := mini(get_theme_font_size(&"font_size", &"PageTitle"), floori(width * 1.44 / digits))
			entry.ratio.add_theme_font_size_override(&"font_size", font_size)


func _set_status(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


func _count_text(count: int) -> String:
	return "%d/%d" % [count, Rules.MAX_CARDS]


func _t(key: StringName) -> String:
	return TextCatalog.get_ui_text(StringName("collection.deck." + String(key)))


func _format(key: StringName, args: Array) -> String:
	var template := _t(key)
	return template if template.begins_with("$") else template % args


func _clear_children(parent: Node, keep: Node = null) -> void:
	for child in parent.get_children():
		if child == keep:
			continue
		parent.remove_child(child)
		child.queue_free()
