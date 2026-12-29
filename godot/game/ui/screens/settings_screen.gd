extends Control

signal back_requested

const TextCatalog := preload("res://game/core/text_catalog.gd")
const Preferences := preload("res://game/core/app_settings.gd")
const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const Appearance := preload("res://game/ui/components/settings_appearance.gd")
const CHANNEL_NAMES: Array[StringName] = [&"settings.audio.music", &"settings.audio.sfx"]
const SHORT_NAMES: Array[StringName] = [&"settings.audio.bgm_short", &"settings.audio.se_short"]
const QUALITY_NAMES := [&"settings.display.low", &"settings.display.medium", &"settings.display.high"]
const LanguagePicker := preload("res://game/ui/components/collection_modal.gd")
const LANGUAGE_NAMES := [&"settings.system.chinese", &"settings.system.en"]
const CANVAS_WIDTH := 1125.0

var _positions: Dictionary[CheckButton, float] = {}
var _motions: Dictionary[CheckButton, Tween] = {}
var _skin: Appearance
var _closing := false
var _hint_fade: Tween
var _pointer_down := false
var _dragging := false
var _origin := Vector2.ZERO
var _velocity := 0.0
var _drag_button: BaseButton
var _last_motion := 0
var _header_drag := false
var _pull_motion: Tween

@onready var _channels: Array[PanelContainer] = [%Music, %SoundEffects]
@onready var _settings := get_node("/root/AppSettings") as Preferences
@onready var _vibration: CheckButton = %Vibration
@onready var _qualities: Array[Button] = [%QualityLow, %QualityMedium, %QualityHigh]
@onready var _limits: Array[Button] = [%Fps30, %Fps60]
@onready var _themes: Array[Button] = [%LightTheme, %DarkTheme]
@onready var _sheet: Control = $Sheet
@onready var _scroll: ScrollContainer = $Sheet/Scroll
@onready var _hint: Panel = $Sheet/ScrollHint
@onready var _header: Panel = $Sheet/Header
@onready var _back: Button = %Back
@onready var _language_picker: LanguagePicker = %LanguagePicker
@onready var _language: Button = %Language


func _ready() -> void:
	%SettingsTitle.text = TextCatalog.get_ui_text(&"main.nav.settings")
	%AudioTitle.text = TextCatalog.get_ui_text(&"settings.audio.title")
	%SystemTitle.text = TextCatalog.get_ui_text(&"settings.system.title")
	%QualityTitle.text = TextCatalog.get_ui_text(&"settings.display.quality")
	%FpsTitle.text = TextCatalog.get_ui_text(&"settings.display.fps")
	%FpsNote.text = TextCatalog.get_ui_text(&"settings.display.explain")
	%HapticsTitle.text = TextCatalog.get_ui_text(&"settings.system.haptics")
	%HapticsLabel.text = TextCatalog.get_ui_text(&"settings.system.touch")
	%LanguageTitle.text = TextCatalog.get_ui_text(&"settings.system.language")
	%LanguageNote.text = TextCatalog.get_ui_text(&"settings.system.language_note")
	_language.text = _language_name(TextCatalog.LOCALES.find(_settings.preferred_locale))
	_language.pressed.connect(_show_languages)
	_language_picker.choice_selected.connect(_choose_language)
	%ThemeTitle.text = TextCatalog.get_ui_text(&"settings.system.theme")
	%ResetAudio.text = TextCatalog.get_ui_text(&"settings.audio.reset_label")
	%ResetAudio.accessibility_name = TextCatalog.get_ui_text(&"settings.audio.reset")
	%LightTheme.text = TextCatalog.get_ui_text(&"settings.theme.light")
	%DarkTheme.text = TextCatalog.get_ui_text(&"settings.theme.dark")
	_vibration.accessibility_name = %HapticsLabel.text
	_vibration.set_pressed_no_signal(_settings.vibration_enabled)
	_vibration.toggled.connect(_settings.set_vibration)
	_bind_switch(_vibration)
	for channel in _channels.size():
		_bind_channel(channel)
	for index in _qualities.size():
		_qualities[index].text = TextCatalog.get_ui_text(QUALITY_NAMES[index])
		_qualities[index].pressed.connect(_settings.set_quality.bind(index))
	for index in _limits.size():
		var fps: int = Preferences.FPS_LIMITS[index]
		_limits[index].text = TextCatalog.get_ui_text(&"settings.display.limit") % fps
		_limits[index].pressed.connect(_settings.set_fps_limit.bind(fps))
	for index in _themes.size():
		_themes[index].pressed.connect(_settings.set_theme_mode.bind(index))
	%ResetAudio.pressed.connect(_settings.reset_audio)
	_back.accessibility_name = TextCatalog.get_ui_text(&"openpack.back")
	_back.pressed.connect(request_back)
	for button: Button in _qualities + _limits + _themes + [%ResetAudio, _language, _back]:
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Interaction.bind_reference_press(button)
		button.draw.connect(_draw_button.bind(button))
	_settings.audio_changed.connect(_refresh_audio)
	_settings.display_changed.connect(_refresh_display)
	_settings.theme_changed.connect(_refresh_theme)
	_scroll.get_v_scroll_bar().value_changed.connect(_show_scroll_position)
	_header.gui_input.connect(_pull_header)
	visibility_changed.connect(_on_visibility)
	resized.connect(_layout)
	_refresh_audio()
	_refresh_display()
	_refresh_theme()
	_on_visibility()


func _language_name(index: int) -> String:
	return TextCatalog.get_ui_text(LANGUAGE_NAMES[index])


func _show_languages() -> void:
	set_process(false)
	_cancel_drag()
	var names: Array[String] = []
	for i in LANGUAGE_NAMES.size():
		names.append(_language_name(i))
	var current := TextCatalog.LOCALES.find(_settings.preferred_locale)
	_language_picker.present_choices(%LanguageTitle.text, names, current, _back.accessibility_name,
		_sheet, _language, [], "", true, Rect2(), Vector2(100, 36))
	var panel := _language_picker.get_node("%Panel") as PanelContainer
	panel.add_theme_stylebox_override(&"panel", _skin.panel(60))
	var title := _language_picker.get_node("%Title") as Label
	title.add_theme_font_size_override(&"font_size", 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var note := _language_picker.get_node("%Message") as Label
	note.text = %LanguageNote.text
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.show()
	# Leave the option shadows inside the modal's clipped scroll viewport.
	var padding := _language_picker.get_node("%ChoiceInsets") as MarginContainer
	padding.add_theme_constant_override(&"margin_left", 32)
	padding.add_theme_constant_override(&"margin_right", 32)
	padding.add_theme_constant_override(&"margin_top", 24)
	padding.add_theme_constant_override(&"margin_bottom", 42)
	var options := _language_picker.get_node("%Choices") as GridContainer
	for choice: Button in options.get_children():
		choice.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_skin.pill(choice)
		choice.draw.connect(_skin.radio.bind(choice))
	var cancel := _language_picker.get_node("%Cancel") as Button
	cancel.size_flags_horizontal = SIZE_SHRINK_CENTER
	cancel.custom_minimum_size = Vector2(320, 96)
	_skin.pill(cancel)
	(_language_picker.get_node("%Actions") as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER


func _choose_language(index: int) -> void:
	_settings.set_preferred_locale(TextCatalog.LOCALES[index])
	_language.text = _language_name(index)


func _bind_channel(channel: int) -> void:
	var row := _channels[channel]
	var title := row.get_node("Layout/Header/ChannelName") as Label
	var toggle := row.get_node("Layout/Header/Enabled") as CheckButton
	var slider := row.get_node("Layout/Level/Volume") as HSlider
	var percent := row.get_node("Layout/Header/Percent") as Label
	title.text = TextCatalog.get_ui_text(SHORT_NAMES[channel])
	toggle.accessibility_name = TextCatalog.get_ui_text(CHANNEL_NAMES[channel])
	slider.accessibility_name = toggle.accessibility_name
	toggle.set_pressed_no_signal(_settings.audio_enabled(channel))
	_bind_switch(toggle)
	toggle.toggled.connect(_apply_audio_row.bind(channel))
	slider.value_changed.connect(_apply_audio_row.bind(channel))
	slider.drag_started.connect(percent.show)
	slider.drag_ended.connect(_finish_drag.bind(percent))
	slider.draw.connect(_draw_slider.bind(slider))
	# Native HSlider owns hit testing, keyboard movement and the accessible value.
	var empty := StyleBoxEmpty.new()
	for key in [&"slider", &"grabber_area", &"grabber_area_highlight"]:
		slider.add_theme_stylebox_override(key, empty)
	var d := int(Appearance.THUMB_RADIUS * 2.0)
	var icon := ImageTexture.create_from_image(Image.create_empty(d, d, false, Image.FORMAT_RGBA8))
	for key in [&"grabber", &"grabber_highlight"]:
		slider.add_theme_icon_override(key, icon)


func _apply_audio_row(_input: Variant, channel: Preferences.Channel) -> void:
	var toggle := _channels[channel].get_node("Layout/Header/Enabled") as CheckButton
	var slider := _channels[channel].get_node("Layout/Level/Volume") as HSlider
	_settings.set_audio(channel, toggle.button_pressed, slider.value / 100.0)


func _refresh_audio() -> void:
	for channel in _channels.size():
		var row := _channels[channel]
		var toggle := row.get_node("Layout/Header/Enabled") as CheckButton
		var slider := row.get_node("Layout/Level/Volume") as HSlider
		var percent := row.get_node("Layout/Header/Percent") as Label
		if toggle.button_pressed != _settings.audio_enabled(channel):
			toggle.set_pressed_no_signal(_settings.audio_enabled(channel))
			_slide_switch(toggle.button_pressed, toggle)
		slider.set_value_no_signal(roundi(_settings.audio_volume(channel) * 100.0))
		percent.text = TextCatalog.get_ui_text(&"settings.audio.percent") % int(slider.value)


func _finish_drag(changed: bool, percent: Label) -> void:
	percent.hide()
	if changed:
		_settings.play_ui_feedback()


func _refresh_display() -> void:
	for i in _qualities.size():
		_qualities[i].set_pressed_no_signal(_settings.quality == i)
	for i in _limits.size():
		_limits[i].set_pressed_no_signal(_settings.fps_limit == Preferences.FPS_LIMITS[i])


func _refresh_theme() -> void:
	for i in _themes.size():
		_themes[i].set_pressed_no_signal(_settings.theme_mode == i)
	_skin = Appearance.new(_settings.theme_mode == Preferences.ThemeMode.LIGHT)
	$Backdrop.texture = _skin.backdrop()
	var paper := _skin.surface(_skin.base, 72)
	paper.corner_radius_bottom_left = 0
	paper.corner_radius_bottom_right = 0
	$Sheet/Surface.add_theme_stylebox_override(&"panel", paper)
	var cap := _skin.surface(_skin.paper, 72, 30, 15)
	cap.corner_radius_bottom_left = 0
	cap.corner_radius_bottom_right = 0
	cap.shadow_color.a = 0.17
	_header.add_theme_stylebox_override(&"panel", cap)
	$Sheet/Header/Grip.add_theme_stylebox_override(&"panel", _skin.surface(Color(_skin.rim, 0.8), 6))
	var bottom := Color("#c8e3f1") if _skin.light else Color("#253543")
	$Sheet/FooterFade.texture = _skin.fade(Color(bottom, 0.0), Color(bottom, 0.40))
	_hint.add_theme_stylebox_override(&"panel", _skin.surface(Color(_skin.muted, 0.32), 5))
	%AudioPanel.add_theme_stylebox_override(&"panel", _skin.panel(36))
	%SystemPanel.add_theme_stylebox_override(&"panel", _skin.panel(60))
	var shadow := Color(_skin.rim, 0.22)
	var shade := _skin.fade(shadow, Color(shadow, 0))
	for child in %SystemPanel.get_node("SystemRows").get_children():
		if child is TextureRect:
			child.texture = shade
	for label: Label in _sheet.find_children("*", "Label", true, false):
		label.add_theme_color_override(&"font_color", _skin.muted if label in [%FpsNote, %LanguageNote] else _skin.ink)
	for label in [%AudioTitle, %SystemTitle]:
		var inset := StyleBoxEmpty.new()
		inset.content_margin_left = 14
		label.add_theme_stylebox_override(&"normal", inset)
	for button: Button in _qualities + _limits + _themes + [%ResetAudio, _language, _back]:
		_skin.pill(button)
	for row in _channels:
		row.add_theme_stylebox_override(&"panel", _skin.well())
		(row.get_node("Layout/Level/Volume") as HSlider).queue_redraw()
	for toggle in _positions:
		toggle.queue_redraw()


func _draw_slider(slider: HSlider) -> void:
	_skin.volume(slider)


func _draw_button(button: Button) -> void:
	if button == _back:
		_skin.return_arrow(button)
	elif button == _language:
		var tip := Vector2(button.size.x - 36.0, button.size.y * 0.5)
		button.draw_polyline(PackedVector2Array([tip - Vector2(20, 20), tip, tip + Vector2(-20, 20)]),
			_skin.muted, 4.0, true)
	elif button.toggle_mode:
		_skin.radio(button)


func _bind_switch(toggle: CheckButton) -> void:
	# Keep CheckButton input, focus and accessibility, but slide the thumb independently.
	toggle.add_theme_color_override(&"button_unchecked_color", Color.TRANSPARENT)
	toggle.add_theme_color_override(&"button_checked_color", Color.TRANSPARENT)
	for state in [&"normal", &"pressed", &"hover", &"hover_pressed"]:
		toggle.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	toggle.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_positions[toggle] = float(toggle.button_pressed)
	toggle.draw.connect(_draw_switch.bind(toggle))
	toggle.toggled.connect(_slide_switch.bind(toggle))
	Interaction.bind_reference_press(toggle)


func _slide_switch(enabled: bool, toggle: CheckButton) -> void:
	if _motions.has(toggle) and _motions[toggle].is_valid():
		_motions[toggle].kill()
	var tween := toggle.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motions[toggle] = tween
	tween.tween_method(_move_thumb.bind(toggle), _positions[toggle], float(enabled), 0.14)


func _move_thumb(position_ratio: float, toggle: CheckButton) -> void:
	_positions[toggle] = position_ratio
	toggle.queue_redraw()


func _draw_switch(toggle: CheckButton) -> void:
	_skin.toggle(toggle, _positions[toggle], toggle != _vibration)


func _layout() -> void:
	if not is_node_ready() or size.x <= 0.0 or size.y <= 0.0:
		return
	var safe := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var display := DisplayServer.get_display_safe_area()
		if display.has_area():
			var rect := safe.intersection(get_screen_transform().affine_inverse() * Rect2(display))
			if rect.has_area():
				safe = rect
	var ratio := minf(safe.size.x / CANVAS_WIDTH, safe.size.y / 1400.0)
	var top := maxf(110.0 * ratio, safe.position.y)
	_sheet.scale = Vector2.ONE * ratio
	_sheet.position = Vector2(safe.get_center().x - CANVAS_WIDTH * ratio * 0.5, top)
	_sheet.size = Vector2(CANVAS_WIDTH, (size.y - top) / ratio)
	var clearance := maxf(52.0, (size.y - safe.end.y) / ratio + 12.0)
	_back.offset_bottom = -clearance
	_back.offset_top = -clearance - 132.0
	$Sheet/Scroll/Margins.add_theme_constant_override(&"margin_bottom", roundi(clearance + 198.0))


func _on_visibility() -> void:
	var active := is_visible_in_tree()
	set_process_input(active)
	set_process(false)
	_velocity = 0
	_header_drag = false
	if _pull_motion != null:
		_pull_motion.kill()
	_closing = false
	_cancel_drag()
	Interaction.cancel_overlay_motion(_sheet)
	if not active:
		_language_picker.dismiss()
		return
	_layout()
	_scroll.scroll_vertical = 0
	_hint.hide()
	_sheet.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED
	Interaction.animate_reference_overlay(_sheet, null, true, 0.0)


func request_back() -> void:
	if _language_picker.visible:
		_language_picker.cancel()
		return
	if _closing or not is_visible_in_tree():
		return
	_closing = true
	_sheet.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	Interaction.animate_reference_overlay_exit(_sheet, null, back_requested.emit)


func _show_scroll_position(value: float) -> void:
	var bar := _scroll.get_v_scroll_bar()
	if bar.max_value <= bar.page or not is_visible_in_tree():
		return
	var height := _scroll.size.y - 28.0
	_hint.size = Vector2(8, maxf(58, height * bar.page / bar.max_value))
	_hint.position = Vector2(CANVAS_WIDTH - 18.0, _scroll.position.y + 14.0 + height * value / bar.max_value)
	_hint.show()
	_hint.modulate.a = 1.0
	if _hint_fade != null:
		_hint_fade.kill()
	_hint_fade = create_tween()
	_hint_fade.tween_property(_hint, ^"modulate:a", 0.0, 0.22).set_delay(0.32)


func _pull_header(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_header_drag = true
			if _pull_motion != null:
				_pull_motion.kill()
			Interaction.cancel_overlay_motion(_sheet)
			_sheet.modulate.a = 1.0
			_origin = event.global_position
		elif _header_drag:
			_header_drag = false
			if _sheet.offset_transform_position.y > _sheet.size.y * 0.13:
				request_back()
			else:
				_pull_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				_pull_motion.tween_property(_sheet, ^"offset_transform_position", Vector2.ZERO, 0.18)
	elif event is InputEventMouseMotion and _header_drag:
		_sheet.offset_transform_position.y = maxf(0, event.global_position.y - _origin.y) / _sheet.scale.y


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _language_picker.visible:
		return
	if _closing:
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if not (event is InputEventKey and event.ctrl_pressed):
			request_back()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_drag(event.position)
		else:
			_end_drag()
	elif event is InputEventMouseMotion and _pointer_down:
		_drag(event)


func _begin_drag(point: Vector2) -> void:
	set_process(false)
	_velocity = 0
	if not _scroll.get_global_rect().has_point(point) or _back.get_global_rect().has_point(point):
		return
	# Native touch scrolling already cancels pressed buttons on mobile.
	if DisplayServer.is_touchscreen_available():
		return
	for row in _channels:
		if (row.get_node("Layout/Level/Volume") as HSlider).get_global_rect().has_point(point):
			return
	_pointer_down = true
	_origin = point
	_last_motion = Time.get_ticks_msec()
	for button: BaseButton in _scroll.find_children("*", "BaseButton", true, false):
		if button.get_global_rect().has_point(point):
			_drag_button = button
			break


func _drag(event: InputEventMouseMotion) -> void:
	if not _dragging:
		if absf(event.position.y - _origin.y) < 12 * _sheet.scale.y:
			return
		_dragging = true
		if _drag_button != null:
			_drag_button.disabled = true
	var now := Time.get_ticks_msec()
	var distance := -event.relative.y / _sheet.scale.y
	_scroll.scroll_vertical += roundi(distance)
	_velocity = lerpf(_velocity, distance * 1000 / maxf(8, now - _last_motion), 0.45)
	_last_motion = now


func _end_drag() -> void:
	if _dragging and Time.get_ticks_msec() - _last_motion < 90:
		set_process(true)
	_cancel_drag()


func _cancel_drag() -> void:
	if _drag_button != null and _dragging:
		_drag_button.set_deferred("disabled", false)
	_drag_button = null
	_pointer_down = false
	_dragging = false


func _process(delta: float) -> void:
	var old := _scroll.scroll_vertical
	_scroll.scroll_vertical += roundi(_velocity * delta)
	_velocity *= exp(-6.5 * delta)
	if old == _scroll.scroll_vertical or absf(_velocity) < 20:
		set_process(false)
