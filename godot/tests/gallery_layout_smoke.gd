extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Preferences := preload("res://game/core/app_settings.gd")
const VIEWPORT_SIZES: Array[Vector2i] = [
	Vector2i(1920, 2436),
	Vector2i(1370, 2436),
	Vector2i(1125, 2500),
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var preferences := root.get_node("AppSettings") as Preferences
	preferences.theme_mode = Preferences.ThemeMode.DARK
	var viewport := SubViewport.new()
	viewport.size = VIEWPORT_SIZES[0]
	root.add_child(viewport)
	var main := MAIN.instantiate()
	viewport.add_child(main)
	var gallery := main.find_child("StartupScreen") as Control
	var layout := gallery.get_node("Layout") as Control
	var tabs := gallery.get_node("Layout/Navigation/Items") as HBoxContainer
	if not _check((tabs.get_child(0) as Button).button_pressed and gallery.find_child("HomePage").visible,
			"The main menu should start on Home"):
		return
	(gallery.find_child("CardFaceTab") as Button).pressed.emit()
	var tuning := gallery.find_child("PerspectiveTuning") as HBoxContainer
	if not _check(tuning != null, "An inline perspective control row should be available for Lux"):
		return
	var frame := gallery.find_child("PreviewFrame") as Control
	var sliders: Array[HSlider] = [gallery.find_child("TiltStrengthSlider") as HSlider,
		gallery.find_child("PerspectiveFovSlider") as HSlider, gallery.find_child("ResponseSpeedSlider") as HSlider]
	if not _check(frame != null and tuning.get_parent() == frame.get_parent() and tuning.get_index() < frame.get_index(),
			"Perspective controls should be directly above the card frame"):
		return
	var slider_specs: Array[Vector3] = [Vector3(0.0, 0.75, 0.45), Vector3(45.0, 110.0, 90.0), Vector3(4.0, 30.0, 16.0)]
	for index in range(sliders.size()):
		var slider := sliders[index]
		var spec := slider_specs[index]
		if not _check(slider != null and tuning.is_ancestor_of(slider)
				and is_equal_approx(slider.min_value, spec.x) and is_equal_approx(slider.max_value, spec.y)
				and is_equal_approx(slider.value, spec.z), "Slider %d should have the published range and default" % index):
			return
	var mode := gallery.find_child("ParallaxSelector") as OptionButton
	if not _check(mode != null,
			"The third column should be a card-dependent parallax dropdown"):
		return
	var rarity := gallery.find_child("RaritySelector") as OptionButton
	var effect := gallery.find_child("EffectSelector") as OptionButton
	var samples := gallery.find_child("Samples") as HBoxContainer
	var selectors := gallery.find_child("Selectors") as HBoxContainer
	if not _check(rarity != null and effect != null and samples != null and selectors != null
			and rarity.get_parent().get_parent() == selectors and effect.get_parent().get_parent() == selectors
			and mode.get_parent().get_parent() == selectors,
			"All three selector columns should share the same horizontal row"):
		return
	for selector in [rarity, effect, mode]:
		var caption := selector.get_parent().get_node_or_null("Caption") as Label
		var expected := "卡图" if selector == rarity else ("表现" if selector == effect else "分层")
		if not _check(caption != null and caption.text == expected,
				"Each column should keep its own title. Expected: %s" % expected):
			return
	if not _check(gallery.find_child("ParallaxToggle") == null and gallery.find_child("ParallaxSamples") == null,
			"Only the shared sample row should remain"):
		return
	for viewport_size in VIEWPORT_SIZES:
		viewport.size = viewport_size
		_select(rarity, 0)
		await process_frame
		await process_frame
		var screen := Rect2(Vector2.ZERO, Vector2(viewport_size))
		if not _check(layout.size.x <= 1024.0 and absf(layout.get_global_rect().get_center().x - screen.get_center().x) < 1.0,
				"Gallery content should stay centered and limited to the reading column at %s" % viewport_size):
			return
		if not _check_controls(gallery, screen):
			return
		if not _check(not tuning.is_visible_in_tree(), "Perspective controls should stay hidden on ordinary cards"):
			return
		var ordinary_frame := frame.get_global_rect()
		if not _check(mode.item_count == 2 and mode.text == "无分层"
				and mode.get_item_text(1) == "真 3D 分层"
				and not effect.disabled and effect.item_count == 18 and effect.selected == 0,
				"An ordinary card should default to its native style and offer 3D layering without full foil"):
			return
		var ordinary_rects := [rarity.get_global_rect(), effect.get_global_rect(), mode.get_global_rect()]
		_select(effect, 1)
		await process_frame
		await process_frame
		if not _check(rarity.selected == 0 and effect.selected == 1 and mode.selected == 0
				and [rarity.get_global_rect(), effect.get_global_rect(), mode.get_global_rect()] == ordinary_rects,
				"A different effect should preserve the card selection and the layout at %s" % viewport_size):
			return
		_select(rarity, 3)
		samples.get_child(0).pressed.emit()
		if not _check(mode.item_count == 3 and mode.get_item_text(1) == "真 3D 分层"
				and mode.get_item_text(2) == "3D 全闪膜"
				and effect.selected == 3 and effect.text == "星空闪",
				"Morpeko should restore native Cosmos and list both 3D modes under layering"):
			return
		_select(mode, 1)
		await process_frame
		await process_frame
		if not _check_controls(gallery, screen):
			return
		if not _check([rarity.get_global_rect(), effect.get_global_rect(), mode.get_global_rect()] == ordinary_rects,
				"Changing the current art or layering must keep all three selector columns in place at %s" % viewport_size):
			return
		_select(rarity, 18)
		samples.get_child(0).pressed.emit()
		await process_frame
		await process_frame
		if not _check_controls(gallery, screen):
			return
		if not _check(rarity.text == "拉克丝" and effect.item_count == 21 and effect.selected == 18
				and effect.text == "白光" and mode.item_count == 3 and mode.text == "无分层"
				and mode.get_item_text(1) == "真 3D 分层" and mode.get_item_text(2) == "3D 全闪膜"
				and [rarity.get_global_rect(), effect.get_global_rect(), mode.get_global_rect()] == ordinary_rects,
				"The three Lux samples should retain the shared menu layout at %s" % viewport_size):
			return
		if not _check_tuning_row(tuning, frame, sliders, screen, ordinary_frame):
			return
		if viewport_size == VIEWPORT_SIZES.back() and not await _check_tuning_input(viewport, sliders):
			return
		_select(rarity, 3)
		samples.get_child(0).pressed.emit()
		_select(mode, 1)
		await process_frame
		await process_frame
	if not _check(not tuning.is_visible_in_tree(), "Returning to Morpeko should hide the Lux controls"):
		return
	if not _check_dark_contrast(rarity, &"normal", &"font_color"):
		return
	if not _check_dark_contrast(effect, &"normal", &"font_color"):
		return
	if not _check_dark_contrast(mode, &"normal", &"font_color"):
		return
	var active_surface := _sample_surface(mode.get_theme_stylebox(&"normal"))
	if not _check(active_surface.g - active_surface.r >= 0.10,
			"An enabled parallax preview should have a distinct blue-green surface"):
		return
	var toolbar := gallery.find_child("Tools") as PanelContainer
	var caption := rarity.get_parent().get_node("Caption") as Label
	var toolbar_style := toolbar.get_theme_stylebox(&"panel")
	var toolbar_color := _sample_surface(toolbar_style)
	if not _check_surface_contrast(toolbar_color,
			caption.get_theme_color(&"font_color"), "Toolbar"):
		return
	var menu := rarity.get_popup()
	var menu_color := _sample_surface(menu.get_theme_stylebox(&"panel"))
	if not _check_surface_contrast(menu_color,
			menu.get_theme_color(&"font_color"), "Dropdown menu"):
		return
	if not _check(menu_color.get_luminance() - toolbar_color.get_luminance() >= 0.025,
			"The opened menu should read as a separate, lighter layer over the toolbar (menu %.3f, toolbar %.3f)"
			% [menu_color.get_luminance(), toolbar_color.get_luminance()]):
		return
	var current_tab := gallery.find_child("CardFaceTab") as Button
	var tab_caption := current_tab.find_child("Caption") as Label
	if not _check_surface_contrast(_sample_surface(current_tab.get_theme_stylebox(&"pressed")),
			tab_caption.get_theme_color(&"font_color"), "Current tab"):
		return
	var stage := gallery.find_child("Content") as PanelContainer
	var stage_color := _sample_surface(stage.get_theme_stylebox(&"panel"))
	if not _check(stage_color.to_html(false) == "393c41",
			"The card viewing surface should use the requested charcoal background"):
		return
	var hint := gallery.find_child("Hint") as Label
	if not _check(_contrast_ratio(stage_color, hint.get_theme_color(&"font_color")) >= 4.5,
			"The viewing hint should remain readable on charcoal"):
		return
	var tray_color := _sample_surface(samples.get_parent().get_theme_stylebox(&"panel"))
	var sample_button := samples.get_child(0) as Button
	if not _check_surface_contrast(tray_color, sample_button.get_theme_color(&"font_color"), "Sample tray"):
		return
	var tray_light := _shade_difference(toolbar_style)
	var selector_light := _shade_difference(rarity.get_theme_stylebox(&"normal"))
	if not _check(tray_light > 0.01 and tray_light < 0.05 and selector_light < -0.01 and selector_light > -0.06,
			"The tray and selector should have restrained, opposite vertical lighting"):
		return
	if not await _check_navigation(gallery, tabs, rarity, mode):
		return
	viewport.free()
	print("Gallery layout, surface lighting, and control contrast verified.")
	quit()


func _check_navigation(gallery: Control, tabs: HBoxContainer, rarity: OptionButton, mode: OptionButton) -> bool:
	var labels := ["主页", "图鉴", "卡面", "对战", "设置"]
	var pages: Array[Control] = [gallery.find_child("HomePage"), gallery.find_child("CollectionBackpack"),
		gallery.find_child("CardFacePage"), gallery.find_child("PendingPage"), gallery.find_child("SettingsPage")]
	if not _check(tabs.get_child_count() == labels.size(), "Five main tabs should remain reachable"):
		return false
	var bar := tabs.get_parent() as Control
	var bounds := bar.get_global_rect()
	var widths: Array[float] = []
	var card := rarity.selected
	var layering := mode.selected
	for index in labels.size():
		var tab := tabs.get_child(index) as Button
		tab.pressed.emit()
		await process_frame
		var caption := tab.find_child("Caption") as Label
		var icon := tab.find_child("Icon") as TextureRect
		var selected := tabs.get_children().filter(func(button: Button) -> bool: return button.button_pressed)
		var visible := pages.filter(func(page: Control) -> bool: return page.is_visible_in_tree())
		if not _check(caption.text == labels[index] and tab.accessibility_name == caption.text and icon.texture != null
				and selected.size() == 1 and selected[0] == tab and (index == 4 or tab.has_focus())
				and visible.size() == 1 and visible[0] == pages[index]
				and (not bar.is_visible_in_tree() if index == 4 else (bar.is_visible_in_tree() and bar.get_global_rect().is_equal_approx(bounds))),
				"%s should select its page, hiding the fixed bar only in full-screen settings" % labels[index]):
			return false
		widths.append(tab.size.x)
		if index == 3 and not _check(gallery.find_child("PendingTitle").text == labels[index],
				"Battle should keep its own placeholder heading"):
			return false
		if index == 4 and not _check(gallery.find_child("SettingsTitle").text == labels[index],
				"Settings should keep its dedicated heading"):
			return false
	if not _check(widths.max() - widths.min() <= 1.0, "The five tabs should share the bottom bar evenly"):
		return false
	(gallery.find_child("CardFaceTab") as Button).pressed.emit()
	return _check(rarity.selected == card and mode.selected == layering,
		"Returning to the card-face preview should preserve its card and layered mode")


func _select(selector: OptionButton, index: int) -> void:
	selector.select(index)
	selector.item_selected.emit(index)


func _check_tuning_row(tuning: Control, frame: Control, sliders: Array[HSlider], screen: Rect2,
		ordinary_frame: Rect2) -> bool:
	var row := tuning.get_global_rect()
	var card := frame.get_global_rect()
	if not _check(tuning.is_visible_in_tree() and screen.encloses(row) and screen.encloses(card)
			and row.end.y <= card.position.y and card.size.y >= ordinary_frame.size.y * 0.8,
			"All three controls should fit above the card without covering or squeezing it at %s" % screen.size):
		return false
	var previous_end := row.position.x
	for slider in sliders:
		var bounds := slider.get_global_rect()
		if not _check(slider.is_visible_in_tree() and row.encloses(bounds)
				and bounds.position.x >= previous_end and bounds.size.x > 100.0 and bounds.size.y >= 90.0,
				"Slider %s should have a non-overlapping touch area inside the tuning row" % slider.name):
			return false
		previous_end = bounds.end.x
	return true


func _check_tuning_input(viewport: SubViewport, sliders: Array[HSlider]) -> bool:
	var strength := sliders[0]
	var track := strength.get_global_rect()
	var start := track.position + track.size * Vector2(0.58, 0.5)
	var finish := track.position + track.size * Vector2(0.87, 0.5)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = start
	press.pressed = true
	viewport.push_input(press, true)
	var before_drag := strength.value
	var drag := InputEventMouseMotion.new()
	drag.position = finish
	drag.relative = finish - start
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	viewport.push_input(drag, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = finish
	viewport.push_input(release, true)
	await process_frame
	if not _check(strength.value > before_drag + 0.05,
			"Dragging the actual tilt slider should increase its value (%.2f → %.2f)" % [before_drag, strength.value]):
		return false
	for slider in [sliders[1], sliders[2]]:
		slider.grab_focus()
		await process_frame
		var previous_value: float = slider.value
		var arrow := InputEventKey.new()
		arrow.keycode = KEY_RIGHT
		arrow.pressed = true
		viewport.push_input(arrow, true)
		var key_release := InputEventKey.new()
		key_release.keycode = KEY_RIGHT
		viewport.push_input(key_release, true)
		await process_frame
		if not _check(slider.value > previous_value,
				"The focused %s should accept a real right-arrow event" % slider.name):
			return false
	return true


func _check_controls(gallery: Control, screen: Rect2) -> bool:
	for name in ["Title", "RaritySelector", "EffectSelector", "ParallaxSelector", "CardPreview", "Samples", "Navigation"]:
		var control := gallery.find_child(name) as Control
		if not _check(control != null and control.is_visible_in_tree() and screen.encloses(control.get_global_rect()),
				"%s should remain visible inside %s" % [name, screen.size]):
			return false
		if control is BaseButton and not _check(control.size.y >= 132.0, "%s should have a comfortable touch target" % name):
			return false
	return true


func _check_dark_contrast(control: Control, box_name: StringName, text_key: StringName) -> bool:
	return _check_surface_contrast(_sample_surface(control.get_theme_stylebox(box_name)),
			control.get_theme_color(text_key), "%s (%s)" % [control.name, box_name])


func _check_surface_contrast(surface: Color, text_color: Color, name: String) -> bool:
	return _check(surface.a > 0.99 and surface.get_luminance() < 0.48
			and _contrast_ratio(surface, text_color) >= 4.5,
			"%s should have a dark surface and readable text" % name)


func _sample_surface(style: StyleBox, uv := Vector2(0.5, 0.5)) -> Color:
	if style is StyleBoxFlat:
		return (style as StyleBoxFlat).bg_color
	var textured := style as StyleBoxTexture
	if textured != null and textured.texture != null:
		var image := textured.texture.get_image()
		if image != null and not image.is_empty():
			return image.get_pixelv(Vector2i(uv * Vector2(image.get_size() - Vector2i.ONE)))
	return Color.TRANSPARENT


func _shade_difference(style: StyleBox) -> float:
	var upper := _sample_surface(style, Vector2(0.5, 0.28)).get_luminance()
	var lower := _sample_surface(style, Vector2(0.5, 0.74)).get_luminance()
	return upper - lower


func _contrast_ratio(first: Color, second: Color) -> float:
	var a := first.srgb_to_linear().get_luminance()
	var b := second.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition
