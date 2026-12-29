extends Control

const CARDS := [
	["PG", "控球后卫", "组织", 8],
	["SG", "得分后卫", "投篮", 9],
	["SF", "小前锋", "突破", 8],
	["PF", "大前锋", "篮板", 9],
	["C", "中锋", "封盖", 9],
]
const ORANGE := Color("#ff8847")
const MINT := Color("#60e8c3")
const INK := Color("#101827")

var deck: Array = []
var hand := HBoxContainer.new()
var count := Label.new()
var draw_button := Button.new()
var reset_button := Button.new()


func _ready() -> void:
	var background := ColorRect.new()
	background.color = INK
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 32)
	center.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	header.add_child(_label("NBA  /  CCG", 34, ORANGE))
	count.size_flags_horizontal = SIZE_EXPAND_FILL
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.add_theme_font_size_override("font_size", 22)
	header.add_child(count)
	hand.custom_minimum_size = Vector2(1080, 300)
	hand.alignment = BoxContainer.ALIGNMENT_CENTER
	hand.add_theme_constant_override("separation", 20)
	column.add_child(hand)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 20)
	column.add_child(actions)
	draw_button.text = "抽牌"
	reset_button.text = "重新洗牌"
	for button in [draw_button, reset_button]:
		button.custom_minimum_size = Vector2(180, 56)
		button.add_theme_font_size_override("font_size", 22)
		actions.add_child(button)
	draw_button.pressed.connect(draw_card)
	reset_button.pressed.connect(reset_deck)
	reset_deck()


func reset_deck() -> void:
	for child in hand.get_children():
		hand.remove_child(child)
		child.queue_free()
	deck = CARDS.duplicate()
	deck.shuffle()
	for i in range(3):
		draw_card()


func draw_card() -> void:
	if deck.is_empty():
		return
	var card: Array = deck.pop_back()
	var accent := MINT if card[0] in ["PF", "C"] else ORANGE
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(200, 300)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#202e46")
	style.border_color = accent
	style.border_width_top = 6
	style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 16)
	body.add_child(_label(card[0], 64, accent))
	body.add_child(_label(card[1], 26, Color.WHITE))
	body.add_child(_label("%s   %d" % [card[2], card[3]], 20, accent))
	panel.add_child(body)
	hand.add_child(panel)
	count.text = "牌库  %d    /    手牌  %d" % [deck.size(), hand.get_child_count()]
	draw_button.disabled = deck.is_empty()


func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
