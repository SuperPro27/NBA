extends Control

signal type_requested(type: String)
signal automatic_changed(enabled: bool)
signal close_requested

const Visuals := preload("res://game/ui/components/deck_visuals.gd")
const Badge := preload("res://game/ui/components/deck_energy_badge.gd")
const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const Rules := preload("res://game/cards/collection_deck_rules.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const SWITCHES := preload("res://assets/ui/atlases/ccg_settings_switches.png")
const TYPES := Rules.ENERGY_TYPES

var _safe_area := Rect2()
var _selection: Array[String] = []
var _automatic := true
var _type_buttons: Array[Button] = []
var _switch_textures: Dictionary = {}

@onready var _panel: PanelContainer = %EnergyPanel
@onready var _scrim: ColorRect = %EnergyScrim
@onready var _scroll: ScrollContainer = %EnergyScroll
@onready var _automatic_button: CheckButton = %EnergyAuto
@onready var _close_button: Button = %EnergyClose


func _ready() -> void:
	%EnergyTitle.text = TextCatalog.get_ui_text(&"collection.deck.energy_title")
	%EnergySubtitle.text = TextCatalog.get_ui_text(&"collection.deck.energy_subtitle")
	%EnergyLimit.text = TextCatalog.get_ui_text(&"collection.deck.energy_limit")
	%EnergyAutoHint.text = TextCatalog.get_ui_text(&"collection.deck.energy_automatic_hint")
	_automatic_button.text = TextCatalog.get_ui_text(&"collection.deck.energy_automatic")
	_close_button.accessibility_name = TextCatalog.get_ui_text(&"collection.showcase.close")
	_type_buttons.assign(%EnergyChoices.get_children())
	for index in range(_type_buttons.size()):
		var button := _type_buttons[index]
		var type := TYPES[index]
		button.text = TextCatalog.get_ui_text(StringName("collection.type." + type))
		button.pressed.connect(_request_type.bind(type, button))
		Interaction.bind_reference_press(button)
		var badge := Badge.make_badge(type, 64.0)
		button.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_KEEP_SIZE)
		badge.offset_left = 18.0
		badge.offset_right = 82.0
	var focus_order: Array[BaseButton] = []
	focus_order.assign(_type_buttons)
	focus_order.append_array([_automatic_button, _close_button])
	for index in range(focus_order.size()):
		var button := focus_order[index]
		button.focus_previous = button.get_path_to(focus_order[posmod(index - 1, focus_order.size())])
		button.focus_next = button.get_path_to(focus_order[(index + 1) % focus_order.size()])
	_automatic_button.toggled.connect(_request_automatic)
	_close_button.pressed.connect(close_requested.emit)
	Interaction.bind_reference_press(_automatic_button)
	Interaction.bind_reference_press(_close_button)
	_scrim.gui_input.connect(_on_scrim_input)
	resized.connect(_layout_panel)
	theme_changed.connect(_refresh_theme, CONNECT_DEFERRED)
	_refresh_theme()
	dismiss()


func open(types: Array[String], automatic: bool, safe_area: Rect2) -> void:
	update_selection(types, automatic)
	set_safe_area(safe_area)
	show()
	_scroll.scroll_vertical = 0
	_close_button.grab_focus()
	Interaction.animate_reference_overlay(_panel, _scrim, true, 0.02)


func update_selection(types: Array[String], automatic: bool) -> void:
	_selection.assign(types)
	_automatic = automatic
	for index in range(_type_buttons.size()):
		_type_buttons[index].set_pressed_no_signal(TYPES[index] in _selection)
	_automatic_button.set_pressed_no_signal(_automatic)


func set_safe_area(safe_area: Rect2) -> void:
	_safe_area = safe_area
	_layout_panel()


func dismiss() -> void:
	hide()


func _layout_panel() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	var safe := _safe_area.intersection(bounds) if _safe_area.has_area() else bounds
	if not safe.has_area():
		return
	var width := minf(safe.size.x, 1125.0)
	var height := minf(safe.size.y, maxf(1050.0, safe.size.y * (1798.0 / 2436.0)))
	_panel.size = Vector2(width, height)
	_panel.position = Vector2(safe.get_center().x - width * 0.5, safe.end.y - height).round()


func _request_type(type: String, button: Button) -> void:
	button.set_pressed_no_signal(type in _selection)
	type_requested.emit(type)


func _request_automatic(enabled: bool) -> void:
	_automatic_button.set_pressed_no_signal(_automatic)
	automatic_changed.emit(enabled)


func _on_scrim_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	if (mouse != null and mouse.button_index == MOUSE_BUTTON_LEFT and not mouse.pressed) \
			or (touch != null and not touch.pressed):
		_scrim.accept_event()
		close_requested.emit()


func _refresh_theme() -> void:
	var normal := get_theme_stylebox(&"normal", &"Button")
	var light := normal is StyleBoxFlat
	for button in _type_buttons:
		Visuals.attribute(button)
	_automatic_button.add_theme_icon_override(&"unchecked", _switch_texture(0 if light else 2))
	_automatic_button.add_theme_icon_override(&"checked", _switch_texture(1 if light else 3))
	_automatic_button.add_theme_color_override(&"button_unchecked_color", Color.WHITE)
	_automatic_button.add_theme_color_override(&"button_checked_color", Color.WHITE)
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		var original := get_theme_stylebox(state, &"Button") as StyleBoxFlat
		var circle: StyleBoxFlat
		if original != null:
			circle = original.duplicate() as StyleBoxFlat
		else:
			var ink := get_theme_color(&"font_color", &"Button")
			circle = StyleBoxFlat.new()
			circle.bg_color = Color.BLACK.lerp(ink, 0.22 if state == &"normal" else 0.36)
			circle.border_color = ink.darkened(0.28)
			circle.set_border_width_all(3)
			circle.draw_center = state != &"focus"
		circle.set_corner_radius_all(66)
		_close_button.add_theme_stylebox_override(state, circle)
	_close_button.add_theme_font_size_override(&"font_size", get_theme_font_size(&"font_size", &"PageTitle"))


func _switch_texture(index: int) -> Texture2D:
	if not _switch_textures.has(index):
		var image := SWITCHES.get_image().get_region(Rect2i(index * 112, 0, 112, 64))
		image.resize(182, 100, Image.INTERPOLATE_LANCZOS)
		_switch_textures[index] = ImageTexture.create_from_image(image)
	return _switch_textures[index]
