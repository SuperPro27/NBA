extends Control

enum LayerMode { NONE, DEPTH, FULL_FOIL }
enum Page { HOME, GALLERY, CARD_FACE, BATTLE, SETTINGS }

const TextCatalog := preload("res://game/core/text_catalog.gd")
const Preferences := preload("res://game/core/app_settings.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const CollectionStore := preload("res://game/cards/openpack_collection_store.gd")
const HomeNavIcon := preload("res://game/ui/components/home_nav_icon.gd")
const HomePackPage := preload("res://game/ui/components/home_pack_page.gd")
const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const NAV_LABELS: Array[StringName] = [
	&"main.nav.home", &"main.nav.gallery", &"main.nav.card_face", &"main.nav.battle", &"main.nav.settings",
]
const LIGHT_THEME := preload("res://assets/ui/themes/ccg_theme_light.tres")
const DARK_THEME := preload("res://assets/ui/themes/ccg_theme.tres")
const NAV_SYMBOLS := preload("res://assets/ui/atlases/ccg_main_nav_symbols.png")
const CONTROL_SYMBOLS := preload("res://assets/ui/atlases/ccg_control_symbols.png")
const NAV_ICON_ATLASES: Array[Texture2D] = [NAV_SYMBOLS, CONTROL_SYMBOLS, CONTROL_SYMBOLS, CONTROL_SYMBOLS, NAV_SYMBOLS]
const NAV_ICON_OFFSETS: Array[int] = [0, 64, 0, 128, 128]
const MAX_CONTENT_WIDTH := 1000.0
const WORKSPACE_NAV_WIDTH := 1125.0
const MAX_MENU_HEIGHT_RATIO := 0.58
const CARD_DIRECTORY := "res://assets/cards/illustrations/m0_poke_holo/"
const FOIL_DIRECTORY := "res://assets/cards/shared/m0_poke_holo/"
const PARALLAX_DIRECTORY := "res://assets/cards/illustrations/m0_poke_holo_parallax/"
const DEPTH_SAMPLE_DATA := PARALLAX_DIRECTORY + "samples.json"
const MORPEKO := "SWSHP SWSH012"
const LUX := "OGS-021"
const LUX_TIER := 18
const COSMOS_TIER := 3
const SURFACE_COSMOS_ID := 100
const CARD_PREVIEW := preload("res://game/cards/card_preview.gd")
const FULL_ART_SAMPLE := preload("res://game/cards/full_art_parallax_sample.gd")
const FULL_ART_PROTOTYPE := preload("res://game/ui/components/full_art_parallax_prototype.gd")
const BACKPACK := preload("res://game/ui/screens/collection_backpack_screen.gd")
const DECK_EDITOR := preload("res://game/ui/screens/collection_deck_screen.tscn")
const SHOWCASE_EDITOR := preload("res://game/ui/screens/collection_showcase_screen.tscn")
const LUX_FACE := "res://assets/cards/illustrations/m0_lux/ogs_021.png"
const LUX_MASK := "res://assets/cards/shared/m0_lux/ogs_021_sweep_mask.png"
const LUX_EFFECTS: Array[String] = ["白光", "金闪", "彩虹"]
const PADDED_LAYER_RECT := Rect2(-0.125, -0.125, 1.25, 1.25)
const MORPEKO_LAYOUT: Array[Rect2] = [PADDED_LAYER_RECT, PADDED_LAYER_RECT, PADDED_LAYER_RECT]
const MORPEKO_DEPTH := Vector3(-0.022, 0.04, 0.10)
const MORPEKO_SPATIAL_DEPTH := Vector3(-0.18, 0.13, -0.045)
const MORPEKO_FACE_MASK := Vector4(0.555, 0.255, 0.19, 0.080)
const SAMPLE_SPATIAL_DEPTH := Vector3(-0.070, 0.045, 0.02)
const PARALLAX_CARDS := {
	MORPEKO: {
		"background": PARALLAX_DIRECTORY + "background.png",
		"subject": PARALLAX_DIRECTORY + "subject.png",
		"foreground": PARALLAX_DIRECTORY + "foreground.png",
		"layout": MORPEKO_LAYOUT,
		"depth": MORPEKO_DEPTH,
	},
}
const ARTWORK_WINDOWS = preload("res://game/cards/poke_holo_windows.gd")
const SHINY_V := "SWSH45SV SV110"
const BASIC_ART := Rect2(0.085, 0.103, 0.83, 0.369)
const FULL_ART := Rect2(0.048, 0.081, 0.904, 0.81)
const V_ART := Rect2(0.073, 0.102, 0.854, 0.563)
const GOLD_ART := Rect2(0.064, 0.148, 0.872, 0.584)
const REVERSE_BRIGHTNESS := {"SWSH12 127": 0.60, "SWSH12 85": 0.55, "SWSH12 116": 0.80}
# The Radiant gradient uses the original type color as its far-end stop in sRGB.
const RADIANT_GLOW: Dictionary[String, Vector3] = {
	"PGO 11": Vector3(0.9221, 0.35753, 0.2579),
	"SWSH12 59": Vector3(0.67548, 0.3196, 0.8404),
	"SWSH12 120": Vector3(0.64, 0.752, 0.76),
}
const SHOWCASE := [
	["普通 / 非普通", ["SM10 33", "SM115 7", "SM35 1"], Vector4(0, 0.00, 0.00, 1.0), BASIC_ART],
	["反闪", ["SWSH12 127", "SWSH12 85", "SWSH12 116"], Vector4(1, 0.57, 0.25, 1.0), BASIC_ART],
	["条纹闪", ["PGO 24", "PGO 29", "PGO 12"], Vector4(2, 0.67, 0.27, 1.0), BASIC_ART],
	["星空闪", [MORPEKO, "SWSH45 60", "SWSHP SWSH127"], Vector4(3, 0.90, 0.15, 1.0), BASIC_ART],
	["瑰丽闪", ["SWSH4 9", "SWSH4 50", "SWSH4 82"], Vector4(4, 0.83, 0.31, 1.0), BASIC_ART],
	["辉光格纹", ["PGO 11", "SWSH12 59", "SWSH12 120"], Vector4(5, 0.70, 0.24, 1.0), BASIC_ART],
	["画廊闪", ["SWSH11TG TG03", "SWSH11TG TG05", "SWSH12TG TG02"], Vector4(6, 0.66, 0.32, 1.0), FULL_ART],
	["V", ["SWSH7 110", "SWSH12 138", "PGO 49"], Vector4(7, 0.68, 0.42, 1.0), V_ART],
	["V 全图", ["SWSH8 250", "SWSH3 183", "SWSH12 176"], Vector4(8, 0.73, 0.30, 1.0), FULL_ART],
	["V 异画", ["SWSHP SWSH179", "SWSHP SWSH181", "SWSHP SWSH183"], Vector4(9, 0.71, 0.28, 1.2), FULL_ART],
	["VMAX", ["SWSH7 29", "SWSH45 51", "SWSH9 29"], Vector4(10, 0.68, 0.14, 1.3), FULL_ART],
	["VMAX 异画 / 彩虹", ["SWSH8 270", "SWSH8 271", "SWSH7 215"], Vector4(11, 0.81, 0.29, 1.1), FULL_ART],
	["VSTAR", ["PGO 31", "SWSHP SWSH214", "SWSH9 18"], Vector4(12, 0.50, 0.24, 1.1), FULL_ART],
	["训练家全图闪", ["SWSH6 196", "SWSH9 167", "SWSH1 200"], Vector4(13, 0.53, 0.22, 0.95), FULL_ART],
	["彩虹稀有", ["SWSH4 188", "SWSH12 197", "SWSH10 204"], Vector4(14, 0.80, 0.30, 1.25), FULL_ART],
	["秘藏金卡", ["SWSH2 209", "SWSH9 186", "SWSH10 213"], Vector4(15, 0.84, 0.38, 1.0), GOLD_ART],
	["画廊 V / VMAX", ["SWSH9TG TG16", "SWSH9TG TG18", "SWSH11TG TG16"], Vector4(16, 0.71, 0.33, 1.0), FULL_ART],
	["异色闪", ["SWSH45SV SV093", "SWSH45SV SV094", "SWSH45SV SV110"], Vector4(17, 0.67, 0.23, 1.0), BASIC_ART],
]

@onready var _rarity_selector: OptionButton = %RaritySelector
@onready var _effect_selector: OptionButton = %EffectSelector
@onready var _parallax_selector: OptionButton = %ParallaxSelector
@onready var _perspective_tuning: HBoxContainer = %PerspectiveTuning
@onready var _tilt_strength_slider: HSlider = %TiltStrengthSlider
@onready var _perspective_fov_slider: HSlider = %PerspectiveFovSlider
@onready var _response_speed_slider: HSlider = %ResponseSpeedSlider
@onready var _preview = %CardPreview
@onready var _samples: HBoxContainer = %Samples
@onready var _hint: Label = %Hint
@onready var _layout: VBoxContainer = $Layout
@onready var _settings := get_node("/root/AppSettings") as Preferences
@onready var _navigation: PanelContainer = $Layout/Navigation
@onready var _nav_items: HBoxContainer = $Layout/Navigation/Items
@onready var _home_page: HomePackPage = %HomePage
@onready var _card_face_page: Control = %CardFacePage
@onready var _pending_page: Control = %PendingPage
@onready var _settings_page: Control = %SettingsPage
@onready var _background: TextureRect = $Background
@onready var _dark_background := _background.texture
@onready var _pack_opening = %PackOpeningScreen
@onready var _backpack: BACKPACK = %CollectionBackpack
@onready var _full_art_action: Button = %FullArtAction
@onready var _full_art_preview: FULL_ART_PROTOTYPE = %FullArtParallaxPrototype
@onready var _design_insets := Vector4(_layout.offset_left, _layout.offset_top, -_layout.offset_right, -_layout.offset_bottom)
@onready var _cosmos_bottom := _load_texture(FOIL_DIRECTORY.path_join("cosmos_bottom.png"))
@onready var _cosmos_middle := _load_texture(FOIL_DIRECTORY.path_join("cosmos_middle_trans.png"))
@onready var _cosmos_top := _load_texture(FOIL_DIRECTORY.path_join("cosmos_top_trans.png"))
@onready var _grain := _load_texture(FOIL_DIRECTORY.path_join("grain.webp"))
@onready var _glitter := _load_texture(FOIL_DIRECTORY.path_join("glitter.png"))

var _tier := -1
var _sample := 0
var _layer_mode := LayerMode.NONE
var _parallax_textures: Array[Texture2D] = []
var _parallax_layout: Array[Rect2] = []
var _parallax_depth := Vector3.ZERO
var _parallax_face_mask := Vector4.ZERO
var _parallax_window := Rect2()
var _parallax_keepout := Rect2()
var _parallax_print_mask: Texture2D
var _depth_sample_data: Dictionary = {}
var _return_focus: Button
var _page := Page.HOME
var _previous_page := -1
var _settings_origin := Page.HOME
var _home_rect := Rect2()
var _home_nav_empty := StyleBoxEmpty.new()
var _deck_editor: Control
var _showcase_editor: Control
var _workspace_editor: Control


func _ready() -> void:
	_settings.theme_changed.connect(_apply_theme)
	_apply_theme()
	_configure_navigation()
	_settings_page.connect(&"back_requested", _leave_settings)
	_backpack.set_content_insets(Vector4.ZERO)
	$Layout/Pages.resized.connect(_fit_backpack)
	_backpack.workspace_requested.connect(_open_collection_workspace)
	_backpack.modal_changed.connect(_set_backpack_modal)
	_configure_home()
	%PendingTitle.text = TextCatalog.get_ui_text(NAV_LABELS[Page.BATTLE])
	%PendingMessage.text = TextCatalog.get_ui_text(&"main.battle.pending")
	_full_art_action.text = TextCatalog.get_ui_text(&"parallax.full_art.open")
	if FileAccess.file_exists(DEPTH_SAMPLE_DATA):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEPTH_SAMPLE_DATA))
		if data is Dictionary:
			_depth_sample_data = data
	for index in range(SHOWCASE.size()):
		var title: String = SHOWCASE[index][0]
		_rarity_selector.add_item(title)
		_effect_selector.add_item("普通高光" if index == 0 else title)
	_rarity_selector.add_item("拉克丝")
	_rarity_selector.item_selected.connect(_select_rarity)
	_effect_selector.item_selected.connect(_select_effect)
	_parallax_selector.item_selected.connect(_select_parallax)
	for slider in [_tilt_strength_slider, _perspective_fov_slider, _response_speed_slider]:
		slider.value_changed.connect(_apply_preview_perspective.unbind(1))
	for index in range(_samples.get_child_count()):
		var button := _samples.get_child(index) as Button
		button.pressed.connect(_select_sample.bind(index))
	resized.connect(_update_layout_insets)
	_update_layout_insets.call_deferred()
	_select_rarity(3)
	_select_page(Page.HOME)


func _configure_home() -> void:
	_home_page.open_requested.connect(_open_card_packs)
	_home_page.gallery_requested.connect(_select_page.bind(Page.GALLERY))
	_home_page.back_requested.connect(_leave_home)
	%PackImage.activated.connect(_settings.play_ui_feedback)
	_home_page.visibility_changed.connect(_sync_home_background)
	_navigation.item_rect_changed.connect(_position_home_nav)
	_navigation.draw.connect(_draw_collection_bar)
	_sync_home_background()
	_refresh_home()


func _sync_home_background() -> void:
	%HomeBackdrop.visible = _home_page.is_visible_in_tree()


func _refresh_home() -> void:
	var store := CollectionStore.new(_pack_opening.collection_directory)
	_home_page.refresh(store.home_snapshot())


func _leave_home() -> void:
	if _previous_page >= 0:
		_select_page(_previous_page)
	else:
		_home_page.show_packs()


func _configure_navigation() -> void:
	var symbols: Array[Texture2D] = []
	for index in _nav_items.get_child_count():
		var tab := _nav_items.get_child(index) as Button
		var caption := tab.get_node("Contents/Caption") as Label
		var icon := tab.get_node("Contents/Icon") as TextureRect
		caption.text = TextCatalog.get_ui_text(NAV_LABELS[index])
		tab.accessibility_name = caption.text
		var texture := AtlasTexture.new()
		texture.atlas = NAV_ICON_ATLASES[index]
		texture.region = Rect2(NAV_ICON_OFFSETS[index], 0, 64, 64)
		texture.filter_clip = true
		icon.texture = texture
		symbols.append(texture)
		var glyph := HomeNavIcon.new()
		glyph.name = "HomeGlyph"
		tab.add_child(glyph)
		glyph.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		Interaction.bind_reference_press(tab)
		tab.pressed.connect(_select_page.bind(index))
	_pack_opening.set_transfer_icons(symbols)


func _leave_settings() -> void:
	if _page == Page.SETTINGS:
		_select_page(_settings_origin)


func _select_page(index: int) -> void:
	if index == Page.SETTINGS and _page != Page.SETTINGS:
		_settings_origin = _page
	if index == Page.HOME and _page not in [Page.HOME, Page.SETTINGS]:
		_previous_page = _page
	_page = index
	if is_instance_valid(_workspace_editor):
		_workspace_editor.close()
	if index == Page.GALLERY:
		if not _backpack.visible:
			_backpack.open(_pack_opening.collection_directory)
	elif _backpack.visible:
		_backpack.suspend()
	_home_page.visible = index == Page.HOME
	_card_face_page.visible = index == Page.CARD_FACE
	_pending_page.visible = index == Page.BATTLE
	_navigation.visible = index != Page.SETTINGS
	_settings_page.visible = index == Page.SETTINGS
	for tab_index in _nav_items.get_child_count():
		var tab := _nav_items.get_child(tab_index) as Button
		tab.set_pressed_no_signal(tab_index == index)
	_update_navigation_skin()
	var active_tab := _nav_items.get_child(index) as Button
	if index != Page.SETTINGS:
		active_tab.grab_focus()


func _apply_theme() -> void:
	var light := _settings.theme_mode == Preferences.ThemeMode.LIGHT
	theme = LIGHT_THEME if light else DARK_THEME
	if light:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color("#fbfaf7"), Color("#eaf2f5")])
		var background := _dark_background.duplicate() as GradientTexture2D
		background.gradient = gradient
		_background.texture = background
	else:
		_background.texture = _dark_background
	RenderingServer.set_default_clear_color(Color("#f7fafb") if light else Color("#393c41"))
	_update_navigation_skin()
	_pack_opening.set_light_theme(light, theme)
	var sky := %HomeBackdrop.material as ShaderMaterial
	sky.set_shader_parameter(&"dark_theme", not light)
	_home_page.set_light_theme(light)


func _update_navigation_skin() -> void:
	var light := _settings.theme_mode == Preferences.ThemeMode.LIGHT
	var icon_bar := _page in [Page.HOME, Page.GALLERY]
	_navigation.queue_redraw()
	var bar := StyleBoxFlat.new()
	bar.bg_color = Color("#ecf4fc", 0.91) if light else Color("#233441", 0.95)
	bar.set_corner_radius_all(42)
	bar.shadow_size = 19
	bar.shadow_color = Color("#3c5373", 0.13)
	_navigation.add_theme_stylebox_override(&"panel", _home_nav_empty if icon_bar else bar)
	_position_home_nav()
	var active_surface := StyleBoxFlat.new()
	active_surface.bg_color = Color("#d5e9f5") if light else Color("#354e61")
	active_surface.set_corner_radius_all(42)
	var focus := active_surface.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = Color("#70cde6", 0.8)
	focus.set_border_width_all(3)
	for child in _nav_items.get_children():
		var tab := child as Button
		var caption := tab.get_node("Contents/Caption") as Label
		var icon := tab.get_node("Contents/Icon") as TextureRect
		var glyph := tab.get_node_or_null("HomeGlyph") as HomeNavIcon
		if glyph != null:
			glyph.visible = icon_bar
			glyph.configure(tab.get_index(), tab.button_pressed, light)
		tab.get_node("Contents").visible = not icon_bar
		tab.tooltip_text = caption.text if icon_bar else ""
		if icon_bar:
			for state in [&"normal", &"focus", &"hover", &"pressed", &"hover_pressed"]:
				tab.add_theme_stylebox_override(state, _home_nav_empty)
			continue
		tab.add_theme_stylebox_override(&"focus", focus)
		tab.add_theme_stylebox_override(&"hover", active_surface)
		tab.add_theme_stylebox_override(&"pressed", active_surface)
		tab.add_theme_stylebox_override(&"hover_pressed", active_surface)
		caption.theme_type_variation = &"NavCurrentLabel" if tab.button_pressed else &"NavLabel"
		icon.modulate = caption.get_theme_color(&"font_color")


func _select_rarity(index: int) -> void:
	if index == _tier:
		return
	_update_surface_cosmos_option(false)
	if _tier == LUX_TIER:
		for _label in LUX_EFFECTS:
			_effect_selector.remove_item(LUX_TIER)
	_tier = index
	_rarity_selector.select(index)
	var is_lux := _tier == LUX_TIER
	var sample_labels: Array = LUX_EFFECTS if is_lux else SHOWCASE[_tier][1]
	_sample = 0 if is_lux else mini(_sample, sample_labels.size() - 1)
	for sample_index in range(_samples.get_child_count()):
		var button := _samples.get_child(sample_index) as Button
		button.visible = sample_index < sample_labels.size()
		button.set_pressed_no_signal(sample_index == _sample)
		if button.visible:
			button.text = sample_labels[sample_index]
	if is_lux:
		for label in LUX_EFFECTS:
			_effect_selector.add_item(label)
	_show_sample()
	_apply_preview_perspective()


func _apply_preview_perspective() -> void:
	var strength := _tilt_strength_slider.value
	var fov := roundi(_perspective_fov_slider.value)
	var speed := roundi(_response_speed_slider.value)
	%TiltStrengthCaption.text = "倾斜幅度 %.2f" % strength
	%PerspectiveFovCaption.text = "视场角 %d°" % fov
	%ResponseSpeedCaption.text = "响应速度 %d" % speed
	var is_lux := _tier == LUX_TIER
	var tune_flat_projection := is_lux and _layer_mode == LayerMode.NONE
	_perspective_tuning.visible = is_lux
	(_tilt_strength_slider.get_parent() as Control).visible = tune_flat_projection
	(_perspective_fov_slider.get_parent() as Control).visible = tune_flat_projection
	_preview.set_preview_perspective(fov if tune_flat_projection else 0.0, strength,
		speed if is_lux else CARD_PREVIEW.RESPONSE_SPEED)


func _select_sample(index: int) -> void:
	if index == _sample and _tier != LUX_TIER:
		return
	_sample = index
	var button := _samples.get_child(index) as Button
	button.button_pressed = true
	if _tier == LUX_TIER:
		_select_effect(LUX_TIER + index)
	else:
		_show_sample()


func _show_sample() -> void:
	_update_surface_cosmos_option(false)
	var card_number := _current_card()
	var is_lux := card_number == LUX
	var stem := card_number.to_lower().replace(" ", "_")
	var texture := _load_texture(LUX_FACE if is_lux else CARD_DIRECTORY.path_join(stem + ".png"))
	var window: Rect2 = FULL_ART if is_lux else ARTWORK_WINDOWS.for_card(card_number, _tier, SHOWCASE[_tier][3])
	var mask_filename := "morpeko_012_mask.webp" if card_number == MORPEKO else stem + "_mask.webp"
	var mask := _load_texture(LUX_MASK if is_lux else FOIL_DIRECTORY.path_join(mask_filename))
	var foil := null if is_lux else _load_texture(FOIL_DIRECTORY.path_join(stem + "_foil.webp"))
	_preview.set_reference_textures(foil, mask, _grain, _glitter)
	if _tier == 3:
		_preview.set_cosmos_layers(_cosmos_bottom, _cosmos_middle, _cosmos_top, mask)
	else:
		_preview.set_cosmos_layers(null, null, null, null)
	_preview.set_sample(texture, window)
	if RADIANT_GLOW.has(card_number):
		_preview.set_radiant_glow(RADIANT_GLOW[card_number])
	_update_parallax_options(card_number, texture != null)
	_full_art_action.visible = texture != null
	_full_art_action.disabled = _parallax_textures.is_empty() and not FULL_ART_SAMPLE.has_authored_layers(card_number)
	_select_effect(LUX_TIER + _sample if is_lux else _tier)
	_hint.text = "移动鼠标或拖动卡面" if texture else "缺少本地样卡 %s" % card_number


func _update_parallax_options(card_number: String, has_face: bool) -> void:
	_parallax_textures.clear()
	_parallax_layout.clear()
	if has_face:
		_load_depth_layers(card_number)
	_parallax_selector.clear()
	_parallax_selector.add_item("无分层")
	if not _parallax_textures.is_empty():
		_parallax_selector.add_item("真 3D 分层")
		if _tier != 0:
			_parallax_selector.add_item("3D 全闪膜")
	_layer_mode = LayerMode.NONE
	_parallax_selector.select(_layer_mode)
	_parallax_selector.disabled = _parallax_selector.item_count == 1
	_parallax_selector.theme_type_variation = &""


func _load_depth_layers(card_number: String) -> void:
	var paths: Array[String] = []
	_parallax_window = _preview.artwork_window
	_parallax_keepout = Rect2()
	_parallax_print_mask = null
	if card_number == MORPEKO:
		var original: Dictionary = PARALLAX_CARDS[MORPEKO]
		paths.assign([original.background, original.subject, original.foreground])
		_parallax_depth = MORPEKO_SPATIAL_DEPTH
		_parallax_face_mask = MORPEKO_FACE_MASK
	else:
		var stem := card_number.to_lower().replace(" ", "_")
		var sample: Dictionary = _depth_sample_data.get(stem, {})
		if sample.is_empty():
			return
		var directory := PARALLAX_DIRECTORY.path_join(stem)
		if FULL_ART_SAMPLE.has_print_aligned_plate(card_number):
			directory = FULL_ART_SAMPLE.directory_for(card_number)
		if sample.get("print_mask", false):
			_parallax_print_mask = _load_texture(directory.path_join("print_mask.png"))
			if _parallax_print_mask == null:
				return
		paths.assign([directory.path_join("background.png"), directory.path_join("subject.png")])
		if sample.get("foreground", false):
			# The aligned Flareon plate uses the original independent yarn cutout.
			paths.append(PARALLAX_DIRECTORY.path_join(stem).path_join("foreground.png"))
		_parallax_depth = SAMPLE_SPATIAL_DEPTH
		if sample.has("depth"):
			var depth: Array = sample.depth
			_parallax_depth = Vector3(depth[0], depth[1], depth[2])
		var face: Array = sample.get("face", [0.0, 0.0, 0.0, 0.0])
		_parallax_face_mask = Vector4(face[0], face[1], face[2], face[3])
		if sample.has("window"):
			_parallax_window = _rect_from_uv_bounds(sample.window)
		if sample.has("keepout"):
			_parallax_keepout = _rect_from_uv_bounds(sample.keepout)
	for path in paths:
		var texture := _load_texture(path)
		if texture == null:
			_parallax_textures.clear()
			_parallax_layout.clear()
			return
		_parallax_textures.append(texture)
		_parallax_layout.append(PADDED_LAYER_RECT)


func _rect_from_uv_bounds(bounds: Array) -> Rect2:
	return Rect2(bounds[0], bounds[1], bounds[2] - bounds[0], bounds[3] - bounds[1])


func _select_parallax(index: int) -> void:
	if index < 0 or index >= _parallax_selector.item_count:
		return
	var was_3d := _layer_mode != LayerMode.NONE
	_layer_mode = index as LayerMode
	var is_3d := _layer_mode != LayerMode.NONE
	_parallax_selector.select(index)
	_parallax_selector.theme_type_variation = &"ActiveLayerSelector" if is_3d else &""
	if not is_3d or not was_3d:
		_preview.set_sample(_preview.card_face, _preview.artwork_window)
	if is_3d and not was_3d:
		# Registered art handles its own reveal on the paper plane.
		var feather := _current_card() != MORPEKO and not FULL_ART_SAMPLE.has_print_aligned_plate(_current_card())
		_preview.set_depth_layers(_parallax_textures, _parallax_layout, _parallax_depth,
			_parallax_face_mask, feather, _parallax_window, _parallax_keepout, _parallax_print_mask)
	_apply_preview_perspective()
	_update_surface_cosmos_option(_layer_mode == LayerMode.DEPTH and _current_card() == MORPEKO)
	var effect := _effect_selector.selected
	if _layer_mode == LayerMode.FULL_FOIL:
		if _tier != LUX_TIER:
			effect = _tier
		elif effect < LUX_TIER:
			effect = LUX_TIER + _sample
	_select_effect(effect)


func _current_card() -> String:
	return LUX if _tier == LUX_TIER else SHOWCASE[_tier][1][_sample]


func _select_effect(index: int) -> void:
	if index < 0 or index >= _effect_selector.item_count:
		return
	_effect_selector.select(index)
	var surface_cosmos := _effect_selector.get_item_id(index) == SURFACE_COSMOS_ID
	var is_lux_effect := index >= LUX_TIER and _tier == LUX_TIER
	var depth_foil := CARD_PREVIEW.DepthFoil.BACKGROUND
	if surface_cosmos:
		depth_foil = CARD_PREVIEW.DepthFoil.ARTWORK
	elif _layer_mode == LayerMode.FULL_FOIL and (index == _tier or is_lux_effect):
		depth_foil = CARD_PREVIEW.DepthFoil.FULL_FACE
	var style_index := COSMOS_TIER if surface_cosmos else index
	var card_number := _current_card()
	var is_native := is_lux_effect or style_index == _tier
	var profile: Vector4 = Vector4(style_index, 1.0, 1.0, 1.0) if is_lux_effect else SHOWCASE[style_index][2]
	_preview.set_foil_profile(profile, not is_native, depth_foil)
	_preview.set_lighting_layer_weights(Vector3.ONE)
	if is_native and index == 1:
		_preview.set_reverse_brightness(REVERSE_BRIGHTNESS.get(card_number, 0.55))
	var variant := 2 if card_number == SHINY_V else 0
	_preview.set_reference_style(is_native, variant, ARTWORK_WINDOWS.layout_for_card(card_number))


func _update_surface_cosmos_option(available: bool) -> void:
	var index := _effect_selector.get_item_index(SURFACE_COSMOS_ID)
	if available and index < 0:
		_effect_selector.add_item("卡面星空闪", SURFACE_COSMOS_ID)
	elif not available and index >= 0:
		var was_selected := _effect_selector.selected == index
		_effect_selector.remove_item(index)
		if was_selected:
			_effect_selector.select(COSMOS_TIER)


func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	return null


func _open_card_packs(count := 1) -> void:
	if not _home_page.is_visible_in_tree() or _pack_opening.visible:
		return
	_return_focus = %Packs
	_layout.hide()
	if count == CollectionStore.TEN_PACK_COUNT:
		_pack_opening.open_ten()
	else:
		_pack_opening.open(count == CollectionStore.BATCH_PACK_COUNT)
	if DisplayServer.get_name() != "headless":
		Interaction.animate_in(_pack_opening, 0.15)


func _open_collection_workspace(kind: String, cards: Array[Dictionary], owned: Dictionary, directory: String) -> void:
	if kind == "decks":
		if _deck_editor == null:
			_deck_editor = DECK_EDITOR.instantiate() as Control
			add_child(_deck_editor)
			_deck_editor.closed.connect(_resume_backpack)
			_deck_editor.workspace_chrome_changed.connect(_set_workspace_chrome)
		_workspace_editor = _deck_editor
		_layout.hide()
		_backpack.hide()
		_deck_editor.open(cards, owned, directory)
	elif kind == "albums" or kind == "boards":
		if _showcase_editor == null:
			_showcase_editor = SHOWCASE_EDITOR.instantiate() as Control
			add_child(_showcase_editor)
			_showcase_editor.closed.connect(_resume_backpack)
			_showcase_editor.workspace_chrome_changed.connect(_set_workspace_chrome)
		_workspace_editor = _showcase_editor
		_layout.hide()
		_backpack.hide()
		_showcase_editor.open(cards, owned, directory, kind, _backpack.unlocked_templates())


func _resume_backpack() -> void:
	_workspace_editor = null
	_set_workspace_chrome(false, true)
	_layout.show()
	_backpack.resume()


func _set_workspace_chrome(show_navigation: bool, navigation_enabled: bool) -> void:
	if show_navigation:
		if _navigation.get_parent() != self:
			_navigation.reparent(self, false)
			move_child(_navigation, -1)
			_navigation.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_layout_workspace_navigation()
	elif _navigation.get_parent() == self:
		_navigation.reparent(_layout, false)
	_set_backpack_modal(not navigation_enabled and show_navigation)
	_position_home_nav()


func _layout_workspace_navigation() -> void:
	if _navigation.get_parent() != self:
		return
	var safe := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var display_area := DisplayServer.get_display_safe_area()
		if display_area.has_area():
			var to_local := get_screen_transform().affine_inverse()
			var a := to_local * Vector2(display_area.position)
			var b := to_local * Vector2(display_area.end)
			var clipped := safe.intersection(Rect2(a, b - a))
			if clipped.has_area():
				safe = clipped
	_navigation.size = Vector2(minf(safe.size.x, WORKSPACE_NAV_WIDTH), _navigation.get_combined_minimum_size().y)
	_navigation.position = Vector2(safe.get_center().x - _navigation.size.x * 0.5, safe.end.y - _navigation.size.y)


func _set_backpack_modal(active: bool) -> void:
	_nav_items.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if active else Control.MOUSE_BEHAVIOR_INHERITED
	_nav_items.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if active else Control.FOCUS_BEHAVIOR_INHERITED


func _open_full_art() -> void:
	if not _full_art_action.is_visible_in_tree() or _full_art_action.disabled:
		return
	var art := FULL_ART_SAMPLE.Artwork.new()
	art.face = _preview.card_face
	art.window = _parallax_window
	art.layers = _parallax_textures
	art.layout = _parallax_layout
	art.keepout = _parallax_keepout
	art.print_mask = _parallax_print_mask
	art.cosmos = _tier == COSMOS_TIER
	if _full_art_preview.open(FULL_ART_SAMPLE.select_artwork(_current_card(), art)):
		_return_focus = _full_art_action
		_layout.hide()


func _return_to_page() -> void:
	_layout.show()
	if _return_focus == %Packs:
		_refresh_home()
		if DisplayServer.get_name() != "headless":
			Interaction.animate_in(_layout, 0.25)
			Interaction.animate_in(%HomeBackdrop, 0.25)
	if _return_focus != null:
		_return_focus.grab_focus()
		_return_focus = null


func _draw_collection_bar() -> void:
	if _page != Page.GALLERY or not _home_rect.has_area():
		return
	var light := _settings.theme_mode == Preferences.ThemeMode.LIGHT
	var edge := _home_rect.position.y + _home_rect.size.y * 0.9423
	var origin := get_global_transform().origin - _navigation.get_global_transform().origin
	var band := Rect2(origin + Vector2(0.0, edge), Vector2(size.x, size.y - edge))
	_navigation.draw_rect(band, Color("#e4eef6") if light else Color("#233441"))
	_navigation.draw_line(band.position, band.position + Vector2(size.x, 0), Color(1, 1, 1, 0.18), 2.0)


func _position_home_nav() -> void:
	var active := _page in [Page.HOME, Page.GALLERY] and _home_rect.has_area()
	_nav_items.offset_transform_enabled = active
	if not active or _navigation.size.x < 1.0 or _navigation.size.y < 1.0:
		return
	# Transform the shared button hit areas together with the icons.
	_nav_items.offset_transform_visual_only = false
	_nav_items.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	var expected := _home_rect.size * Vector2(0.9334, 0.0577)
	_nav_items.offset_transform_scale = expected / _navigation.size
	var target := _home_rect.position + _home_rect.size * Vector2(0.5, 0.97115)
	# Workspace lists temporarily parent the same bar outside Layout.
	var center := _navigation.get_global_rect().get_center() - get_global_transform().origin
	_navigation.queue_redraw()
	_nav_items.offset_transform_position = target - center
	var glyph_size := 93.0 * minf(_home_rect.size.x / 1216.0, _home_rect.size.y / 2688.0)
	for child in _nav_items.get_children():
		var glyph := child.get_node_or_null("HomeGlyph") as Control
		if glyph != null:
			glyph.size = Vector2.ONE * glyph_size / _nav_items.offset_transform_scale
			glyph.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
			# The original five buttons keep their equal widths and focus gaps.
			glyph.position.x += (2 - child.get_index()) * _nav_items.get_theme_constant(&"separation") / 5.0


func _fit_backpack() -> void:
	# The shared VBox still reserves its original navigation margins for the
	# preview and battle screens. Extend the gallery up to its icon strip.
	if not _home_rect.has_area():
		return
	var pages := $Layout/Pages as Control
	var bottom := _home_rect.position.y + _home_rect.size.y * 0.9423
	_backpack.offset_bottom = roundf(bottom - _layout.position.y - pages.get_rect().end.y)
	var extra := clampf((_home_rect.size.x * 0.914 - pages.size.x) * 0.5, 0.0, 14.0)
	_backpack.offset_left = -extra
	_backpack.offset_right = extra


func _update_layout_insets() -> void:
	(%HomeBackdrop.material as ShaderMaterial).set_shader_parameter(&"view_aspect", size.x / maxf(1.0, size.y))
	var safe := Vector4.ZERO
	if OS.has_feature("mobile"):
		var safe_area := DisplayServer.get_display_safe_area()
		if safe_area.has_area():
			var to_gallery := get_screen_transform().affine_inverse()
			var safe_start := to_gallery * Vector2(safe_area.position)
			var safe_end := to_gallery * Vector2(safe_area.end)
			safe = Vector4(safe_start.x, safe_start.y, size.x - safe_end.x, size.y - safe_end.y).max(Vector4.ZERO)
	var insets := _design_insets.max(safe)
	var available_width := size.x - insets.x - insets.z
	var extra_side_margin := maxf(0.0, available_width - MAX_CONTENT_WIDTH) * 0.5
	insets.x += extra_side_margin
	insets.z += extra_side_margin
	_layout.offset_left = insets.x
	_layout.offset_top = insets.y
	_layout.offset_right = -insets.z
	_layout.offset_bottom = -insets.w
	# Keep the main content insets unchanged on all other pages.
	var usable := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	var home_width := minf(usable.x, minf(1370.0, usable.y * 0.60))
	_home_rect = Rect2(safe.x + (usable.x - home_width) * 0.5, safe.y, home_width, usable.y)
	_home_page.position = _home_rect.position - _layout.position
	_home_page.size = _home_rect.size
	_fit_backpack()
	(%HomeBackdrop.material as ShaderMaterial).set_shader_parameter(&"nav_start",
		(_home_rect.position.y + usable.y * 0.9423) / maxf(1.0, size.y))
	_position_home_nav()
	_layout_workspace_navigation()
	_full_art_preview.set_content_insets(insets)
	var menu_width := maxi(1, floori(minf(available_width, MAX_CONTENT_WIDTH)))
	var menu_height := maxi(1, floori((size.y - insets.y - insets.w) * MAX_MENU_HEIGHT_RATIO))
	var menu_max_size := Vector2i(menu_width, menu_height)
	_rarity_selector.get_popup().max_size = menu_max_size
	_effect_selector.get_popup().max_size = menu_max_size
	_parallax_selector.get_popup().max_size = menu_max_size
