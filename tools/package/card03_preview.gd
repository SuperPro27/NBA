extends ColorRect

const Cinema = preload("res://game/cards/card03.gd")
const WindowCard = preload("res://game/cards/card01.gd")
const Preview = preload("res://game/cards/card_editor_viewport.gd")

var preview := Preview.new()
var display := TextureRect.new()
var pack := {"cards": []}
var buttons: Array[Button] = []
var selected := -1
var angles := Vector2.ZERO
var finger := -1
var last := Vector2.ZERO
var elapsed := 0.0


func _ready() -> void:
	Cinema.prepare(pack, 0, {})
	WindowCard.prepare(pack, {})
	add_child(preview)
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.texture = preview.get_texture()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(display)
	var group := ButtonGroup.new()
	for i in pack.cards.size():
		var button := Button.new()
		button.text = str(i + 1)
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_select.bind(i))
		for active in [false, true]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color.WHITE if active else Color("1c1c20")
			style.set_corner_radius_all(1000)
			style.set_border_width_all(1)
			style.border_color = Color.WHITE if active else Color("68686e")
			for state in (["pressed", "hover_pressed"] if active else ["normal", "hover"]):
				button.add_theme_stylebox_override(state, style)
				var key := "font_color" if state == "normal" else "font_%s_color" % state
				button.add_theme_color_override(key, Color.BLACK if active else Color.WHITE)
		add_child(button)
		buttons.append(button)
	_select(0)
	resized.connect(_fit)
	_fit()


func _select(index: int) -> void:
	if selected == index:
		return
	selected = index
	buttons[index].button_pressed = true
	finger = -1
	angles = Vector2.ZERO
	var card: Dictionary = pack.cards[index]
	var textures := {"face": Cinema.art(card.face_path)}
	for i in card.layers.size():
		textures["layer_%d" % i] = Cinema.art(card.layers[i].path)
	preview.rebuild_card(card, textures)
	_fit()


func _fit() -> void:
	var unit := minf(size.x, size.y * 0.66)
	var h := roundf(unit * 0.14)
	display.size = Vector2(size.x, size.y - 2.0 * h)
	for i in buttons.size():
		var button := buttons[i]
		button.add_theme_font_size_override("font_size", roundi(h * 0.49))
		button.size = Vector2(h * 1.55, h)
		button.position = Vector2(size.x * 0.5 + (i - 0.5) * 1.86 * h - button.size.x * 0.5,
				display.size.y + 0.1 * h).round()
	# Leave space for the nearest corner at maximum two-axis tilt.
	var pixels := Vector2i(display.size * minf(1.0, 1200.0 / maxf(size.x, 1.0)))
	preview.fit(pixels, minf(1.0, 1.08 * pixels.aspect() / Preview.PREVIEW_FILL))


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and finger == -1 and display.get_rect().has_point(event.position):
			finger = event.index
			last = event.position
		elif not event.pressed and finger == event.index:
			finger = -1
	elif event is InputEventScreenDrag and finger == event.index:
		var movement: Vector2 = (event.position - last) / maxf(1.0, size.x)
		last = event.position
		var limit := Cinema.TILT_LIMIT
		angles = (angles + movement * Vector2(90, 70)).clamp(-limit, limit)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		finger = -1


func _process(delta: float) -> void:
	elapsed += delta
	preview.update_pose(angles, 1.0, elapsed, delta)
