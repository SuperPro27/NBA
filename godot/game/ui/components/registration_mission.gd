extends Control
## One receipt may finish several goals. This layer only plays the reveals.
## The skip button goes to the complete item summary, never to the store.
signal skipped
signal details_requested

const Motion := preload("res://game/ui/components/collection_interaction.gd")
const Buttons := preload("res://game/ui/components/pack_controls.gd")
const Texts := preload("res://game/core/text_catalog.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const CARD_BACK := preload("res://assets/cards/backs/openpack.jpg")
const FRAME := preload("res://assets/vfx/pack_opening/registration_mission.gdshader")
const FONT := preload("res://assets/ui/fonts/noto_sans_sc_variable.ttf")
const BOARD := Vector2(1088,1776)
const DESIGN := Vector2(1216,2688)

var _panel := Panel.new()
var _material := ShaderMaterial.new()
var _title := Label.new()
var _badge := Label.new()
var _task := Button.new()
var _task_label := Label.new()
var _skip := Button.new()
var _face := TextureRect.new()
var _aura := Panel.new()
var _shine := StyleBoxFlat.new()
var _cards: Array[String] = []
var _titles: Array[String] = []
var _front: Texture2D
var _motion: Tween
var _index := 0
var _light := true


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_force_pass_scroll_events = false
	add_child(_panel)
	_panel.name = "MissionBoard"
	_panel.size = BOARD
	_panel.pivot_offset = BOARD * 0.5
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color("#849dbe", 0.28)
	shadow.set_corner_radius_all(80)
	shadow.shadow_size = 44
	shadow.shadow_offset = Vector2(12, 16)
	shadow.shadow_color = Color("#45699c", 0.24)
	_panel.add_theme_stylebox_override(&"panel", shadow)
	var frame := ColorRect.new()
	_material.shader = FRAME
	frame.material = _material
	_add(frame, "MissionFrame", Rect2(Vector2.ZERO,BOARD))
	_add(_title, "MissionTitle", Rect2(84,72,920,276))
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.max_lines_visible = 2
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_font(_title, 43, 540)
	_add(_aura, "Aura", Rect2(397,742,294,406))
	_shine.bg_color = Color.WHITE
	_shine.set_corner_radius_all(14)
	_shine.shadow_size = 32
	_aura.add_theme_stylebox_override(&"panel", _shine)
	_add(_face, "MissionCard", Rect2(400,745,288,400))
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_add(_badge, "Achieved", Rect2(432,-39,224,78))
	_badge.text = Texts.get_ui_text(&"collection.progress.achieved")
	_font(_badge, 44, 750)
	_badge.add_theme_color_override(&"font_color", Color.WHITE)
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color("#00b8db")
	pill.set_corner_radius_all(40)
	pill.shadow_size = 24
	pill.shadow_offset = Vector2(0,8)
	pill.shadow_color = Color("#00b8db", 0.38)
	_badge.add_theme_stylebox_override(&"normal", pill)
	_add(_task, "MissionTasks", Rect2(937,1638,150,150))
	_task.mouse_filter = MOUSE_FILTER_STOP
	_task.draw.connect(_draw_clipboard)
	_add(_task_label, "TasksLabel", Rect2(890,1775,244,54))
	_task_label.text = Texts.get_ui_text(&"collection.progress.tasks")
	_font(_task_label, 30, 520)
	_task.accessibility_name = _task_label.text
	_task.pressed.connect(func() -> void: details_requested.emit())
	add_child(_skip)
	_skip.name = "MissionSkip"
	_skip.size = Vector2(144,144)
	_skip.icon = Buttons.skip_icon()
	_skip.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip.accessibility_name = Texts.get_ui_text(&"openpack.skip")
	_skip.pressed.connect(_advance)
	for button: Button in [_skip, _task]:
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Motion.bind_reference_press(button)
	resized.connect(_fit)
	_fit()
	hide()


func _add(control: Control, node_name: String, rect: Rect2) -> void:
	control.name = node_name
	control.mouse_filter = MOUSE_FILTER_IGNORE
	_panel.add_child(control)
	control.position = rect.position
	control.size = rect.size
	control.pivot_offset = rect.size * 0.5


func _font(label: Label, points: int, weight: int) -> void:
	var face := FontVariation.new()
	face.base_font = FONT
	face.variation_opentype = {2003265652: float(weight)}
	label.add_theme_font_override(&"font", face)
	label.add_theme_font_size_override(&"font_size", points)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _draw_clipboard() -> void:
	var ink := Color("#697993") if _light else Color("#d6e5f5")
	_task.draw_rect(Rect2(44,37,64,78),ink,false,6.0,true)
	_task.draw_rect(Rect2(58,34,36,12),ink)
	for dy in [63,79,95]:
		_task.draw_line(Vector2(56,dy),Vector2(71,dy),ink,4.0,true)
	_task.draw_polyline(PackedVector2Array([Vector2(80,76),Vector2(87,83),Vector2(99,69)]),ink,5.0,true)


func _fit() -> void:
	var safe := Rect2(Vector2.ZERO,size)
	if OS.has_feature("mobile"):
		var rect := Rect2(DisplayServer.get_display_safe_area())
		var clipped := safe.intersection(get_screen_transform().affine_inverse() * rect)
		if clipped.has_area():
			safe = clipped
	var unit := minf(safe.size.x / DESIGN.x, safe.size.y / DESIGN.y)
	_panel.position = safe.get_center() - BOARD * 0.5 - Vector2(0, 74.0 * unit)
	_panel.scale = Vector2.ONE * unit
	_skip.scale = Vector2.ONE * unit
	_skip.position = safe.end - Vector2(196,196) * unit
	_skip.position.x = minf(_skip.position.x,safe.get_center().x + 412.0 * unit)


func present(titles: Array[String], cards: Array[String], light: bool) -> void:
	dismiss()
	_titles = titles
	_cards = cards
	_index = 0
	_light = light
	_material.set_shader_parameter(&"dark", not light)
	for label: Label in [_title, _task_label]:
		label.add_theme_color_override(&"font_color", Color("#354258") if light else Color("#eef5ff"))
	Buttons.circle(_skip, light)
	Buttons.circle(_task, light)
	show()
	_fit()
	_skip.grab_focus()
	_play()


func _play() -> void:
	_title.text = _titles[_index]
	_front = Booster.load_card_face({"id": _cards[_index]})
	if DisplayServer.get_name() == "headless":
		_animate(1.17)
		return
	_animate(0.0)
	_motion = create_tween()
	_motion.tween_method(_animate, 0.0, 1.34, 1.34)
	_motion.tween_callback(_next)


func _animate(t: float) -> void:
	_panel.modulate.a = smoothstep(0.0,0.12,t) * (1.0-smoothstep(1.22,1.34,t))
	var turn := smoothstep(0.17,0.34,t)
	var flash := smoothstep(0.33,0.45,t)*(1.0-smoothstep(0.46,0.88,t))
	_face.texture = CARD_BACK if turn < 0.5 else _front
	_face.scale = Vector2(absf(cos(PI * turn)),1.0) * (1.0+0.055*flash)
	_aura.scale = _face.scale * (1.0 + 0.13*flash)
	_shine.shadow_color = Color.WHITE.lerp(Color("#42658f",0.52),1.0-flash)
	_shine.shadow_offset = Vector2(12,10)*(1.0-flash)
	_shine.bg_color = Color(1,1,1,flash)
	_material.set_shader_parameter(&"reached",smoothstep(0.47,0.56,t))
	_material.set_shader_parameter(&"sweep",smoothstep(0.54,1.17,t))
	_badge.modulate.a = smoothstep(0.53,0.60,t)
	_badge.scale = Vector2.ONE * (0.65 + 0.35*smoothstep(0.53,0.62,t) + 0.075*(1.0-smoothstep(0.62,0.73,t)))


func _next() -> void:
	_index += 1
	if _index < _titles.size():
		_play()
	else:
		_advance()


func _advance() -> void:
	if visible:
		dismiss()
		skipped.emit()


func dismiss() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	hide()
	_face.texture = null
	_front = null
