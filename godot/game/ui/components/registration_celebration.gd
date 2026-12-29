extends Control
## The completion panel only displays a settled collection. Its owner handles rewards.

signal confirmed

const TextCatalog := preload("res://game/core/text_catalog.gd")
const Motion := preload("res://game/ui/components/collection_interaction.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const ART := preload("res://assets/ui/openpack/pack.webp")
const TYPEFACE := preload("res://assets/ui/fonts/noto_sans_sc_variable.ttf")
const SCRIM := preload("res://assets/vfx/collection_scrim.gdshader")
const SIDE := 1000.0

var _backdrop := ColorRect.new()
var _panel := Control.new()
var _pack := TextureRect.new()
var _seal := Control.new()
var _wordmark := Control.new()
var _title := Label.new()
var _message := Label.new()
var _ok := Button.new()
var _lettering := FontVariation.new()
var _beam := GradientTexture2D.new()
var _horizon := GradientTexture2D.new()
var _series := ""
var _kind := ""
var _light := true
var _motion: Tween


func _ready() -> void:
	hide()
	# PackStage clips to a narrower safe area. The modal and its scrim cover the viewport.
	top_level = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	_backdrop.name = "Haze"
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var haze := ShaderMaterial.new()
	haze.shader = SCRIM
	_backdrop.material = haze
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.name = "Panel"
	_panel.size = Vector2.ONE * SIDE
	_panel.pivot_offset = _panel.size * 0.5
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_panel.draw.connect(_draw_panel)
	_place(_pack, "Pack", Rect2(375, 92, 250, 416))
	_pack.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pack.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pack.texture = ART
	_place(_wordmark, "Series", Rect2(208, 422, 584, 136))
	_lettering.base_font = TYPEFACE
	_lettering.variation_opentype = {2003265652: 900.0}
	_lettering.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.10, 1.0), Vector2.ZERO)
	_wordmark.draw.connect(_draw_series)
	_place(_seal, "Seal", Rect2(720, 374, 236, 236))
	_seal.draw.connect(_draw_seal)
	_place(_title, "Title", Rect2(52, 593, 896, 62))
	_place(_message, "Message", Rect2(66, 655, 868, 122))
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var body := FontVariation.new()
	body.base_font = TYPEFACE
	body.variation_opentype = {2003265652: 540.0}
	for label in [_title, _message]:
		label.add_theme_font_override(&"font", body)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override(&"font_size", 41)
	_place(_ok, "Confirm", Rect2(285, 826, 430, 126))
	_ok.mouse_filter = Control.MOUSE_FILTER_STOP
	_ok.text = TextCatalog.get_ui_text(&"openpack.album.ok")
	_ok.add_theme_font_size_override(&"font_size", 45)
	Motion.bind_reference_press(_ok)
	_ok.pressed.connect(_confirm)
	resized.connect(_fit)
	_fit()


func _place(child: Control, node_name: String, rect: Rect2) -> void:
	child.name = node_name
	child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	child.position = rect.position
	child.size = rect.size
	child.pivot_offset = rect.size * 0.5
	_panel.add_child(child)


func _fit() -> void:
	_panel.scale = Vector2.ONE * minf(size.x * 0.914, size.y * 0.85) / SIDE
	_panel.position = (size - _panel.size) * 0.5


func present(title: String, message: String, light: bool, series: String, kind: String) -> void:
	dismiss()
	_light = light
	_title.text = title
	_message.text = message.replace("」", "」\n") if not message.contains("\n") else message
	_series = series
	_kind = kind
	_title.add_theme_color_override(&"font_color", Color("#34435a") if light else Color("#e5f3ff"))
	_message.add_theme_color_override(&"font_color", Color("#34435a") if light else Color("#e5f3ff"))
	var tint := Color(0.72, 0.83, 0.95, 0.46) if light else Color(0.04, 0.08, 0.16, 0.53)
	(_backdrop.material as ShaderMaterial).set_shader_parameter(&"tint", tint)
	PackControls.pill(_ok, light, true)
	_color_sky()
	_panel.queue_redraw()
	_seal.queue_redraw()
	_wordmark.queue_redraw()
	show()
	if get_viewport().gui_get_focus_owner() != null and is_visible_in_tree():
		_ok.grab_focus()
	_fit()
	if DisplayServer.get_name() == "headless":
		_reveal(1.0)
	else:
		_reveal(0.0)
		_motion = create_tween()
		_motion.tween_method(_reveal, 0.0, 0.54, 0.54)


func dismiss() -> void:
	if _motion != null and _motion.is_valid():
		_motion.kill()
	hide()


func _confirm() -> void:
	if is_visible_in_tree():
		dismiss()
		confirmed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"ui_accept")):
		get_viewport().set_input_as_handled()
		_confirm()


func _reveal(t: float) -> void:
	(_backdrop.material as ShaderMaterial).set_shader_parameter(&"fade", smoothstep(0.0, 0.14, t))
	_panel.modulate.a = smoothstep(0.02, 0.16, t)
	_pack.modulate.a = smoothstep(0.045, 0.18, t)
	_pack.position.y = 92.0 + 60.0 * (1.0 - smoothstep(0.04, 0.27, t))
	_wordmark.modulate.a = smoothstep(0.13, 0.26, t)
	_wordmark.position.y = 422.0 + 12.0 * (1.0 - smoothstep(0.12, 0.28, t))
	_seal.modulate.a = smoothstep(0.23, 0.32, t)
	_seal.scale = Vector2.ONE * (1.4 - 0.44 * smoothstep(0.23, 0.35, t) + 0.04 * smoothstep(0.35, 0.43, t))
	_ok.modulate.a = smoothstep(0.24, 0.46, t)


func _color_sky() -> void:
	_beam.width = 512
	_beam.height = 4
	_beam.gradient = Gradient.new()
	_beam.gradient.offsets = PackedFloat32Array([0, 0.32, 0.65, 1])
	var glow := Color.WHITE if _light else Color("#8ac4fa")
	_beam.gradient.colors = PackedColorArray([Color(glow, 0), Color(glow, 0.62), Color(glow, 0), Color(glow, 0)])
	var mist := Color("#c9dbee") if _light else Color("#304d68")
	_horizon.width = 4
	_horizon.height = 160
	_horizon.fill_to = Vector2.DOWN
	_horizon.gradient = Gradient.new()
	_horizon.gradient.colors = PackedColorArray([Color(mist, 0), Color(mist, 0.92)])


func _draw_panel() -> void:
	var base := StyleBoxFlat.new()
	base.bg_color = Color("#eef6fa") if _light else Color("#22374c")
	base.set_corner_radius_all(66)
	base.corner_detail = 24
	base.shadow_color = Color(0.14, 0.28, 0.45, 0.32) if _light else Color(0, 0, 0, 0.42)
	base.shadow_size = 44
	base.shadow_offset = Vector2(7, 18)
	_panel.draw_style_box(base, Rect2(0, 0, SIDE, SIDE))
	var sky := StyleBoxFlat.new()
	sky.bg_color = Color("#bfd3e7") if _light else Color("#344b6f")
	sky.corner_radius_top_left = 66
	sky.corner_radius_top_right = 66
	sky.corner_detail = 24
	_panel.draw_style_box(sky, Rect2(0, 0, SIDE, 500))
	_panel.draw_colored_polygon(PackedVector2Array([Vector2(0, 332), Vector2(1000, 154),
		Vector2(1000, 500), Vector2(0, 500)]), Color("#9ebcd8") if _light else Color("#415f84"))
	_panel.draw_colored_polygon(PackedVector2Array([Vector2(0, 390), Vector2(1000, 212),
		Vector2(1000, 500), Vector2(0, 500)]), base.bg_color)
	_panel.draw_texture_rect(_beam, Rect2(66, 0, 868, 500), false)
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = sky.bg_color
	shadow.shadow_size = 28
	shadow.shadow_color = Color(0.05, 0.2, 0.42, 0.32)
	_panel.draw_style_box(shadow, Rect2(382, 104, 236, 382))


func _draw_series() -> void:
	# The strip fades the end of the foil pack into the series mark.
	_wordmark.draw_texture_rect(_horizon, Rect2(-208, -20, SIDE, 98), false)
	if _series.is_empty():
		return
	var font_size := 82
	var width := _lettering.get_string_size(_series, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var k := minf(1.0, 392.0 / maxf(width, 1.0))
	_wordmark.draw_set_transform(_wordmark.size * 0.5, 0, Vector2.ONE * k)
	var baseline := Vector2(-width * 0.5 - 4, (_lettering.get_ascent(font_size) - _lettering.get_descent(font_size)) * 0.5)
	var edges := {22: Color("#261c42"), 16: Color("#ffd562"), 11: Color("#402879")}
	for stroke in edges:
		_wordmark.draw_string_outline(_lettering, baseline, _series, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, stroke, edges[stroke])
	_wordmark.draw_string(_lettering, baseline, _series, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#fffdf0"))


func _draw_seal() -> void:
	var center := _seal.size * 0.5
	var metal := Color("#abb9c7") if _light else Color("#87a5c2")
	if _kind == "complete":
		metal = Color("#d9ac4b")
	var enamel := Color("#fffefe") if _light else Color("#d6e6f4")
	_seal.draw_circle(center, 116, enamel, true, -1, true)
	_seal.draw_arc(center, 104, 0, TAU, 100, metal, 14, true)
	_seal.draw_arc(center, 89, 0, TAU, 96, metal, 3, true)
	for i in 12:
		var direction := Vector2.from_angle(i * TAU / 12.0)
		_seal.draw_line(center + direction * 70, center + direction * 90, Color(metal, 0.58), 7, true)
	_seal.draw_arc(center, 104, -2.42, -1.24, 48, Color(enamel, 0.58), 13, true)
	_seal.draw_set_transform(center, 0.23)
	if _kind != "standard":
		var star := PackedVector2Array()
		for i in 10:
			star.append(Vector2.from_angle(-PI * 0.5 + i * TAU / 10) * (64.0 if i % 2 == 0 else 32.0))
		_seal.draw_colored_polygon(star, metal)
		return
	var diamond := PackedVector2Array([Vector2(0, -61), Vector2(44, 0), Vector2(0, 61), Vector2(-44, 0), Vector2(0, -61)])
	_seal.draw_polyline(diamond, metal, 9, true)
	_seal.draw_colored_polygon(PackedVector2Array([Vector2(-44, 0), Vector2(26, -23),
		Vector2(44, 0), Vector2(0, 61)]), metal)
