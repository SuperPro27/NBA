extends Control
## A shared scale for lifetime counts and series milestones.

var value := 0.0:
	set(next):
		value = next
		queue_redraw()

var _targets: Array[int] = []
var _highlight: Array[int] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 58.0


func configure(count: int, milestones: Array, highlight: Array[int] = []) -> void:
	_targets.clear()
	for milestone: Dictionary in milestones:
		_targets.append(int(milestone.target))
	_targets.sort()
	_highlight = highlight.duplicate()
	value = count


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()


func _draw() -> void:
	if _targets.is_empty():
		return
	var light := get_theme_color(&"font_color", &"Label").get_luminance() < 0.40
	var ink := Color("#46616c") if light else Color("#beced7")
	var teal := Color("#237d86") if light else Color("#88d5d9")
	var gold := Color("#996312") if light else Color("#ffd37e")
	var rail := Color("#cadbde") if light else Color("#566471")
	var start := Vector2(16.0, 15.0)
	var end := Vector2(maxf(start.x, size.x - 35.0), start.y)
	var maximum := float(_targets.back())
	draw_line(start, end, rail, 7.0, true)
	if value > 0:
		draw_line(start, start.lerp(end, clampf(value / maximum, 0, 1)), teal, 7.0, true)
	var font := get_theme_default_font()
	for target in _targets:
		var at := start.lerp(end, float(target) / maximum)
		var reached := value >= target - 0.001
		var marked := reached and target in _highlight
		if marked:
			draw_circle(at, 14.0, Color(gold, 0.26), true, -1.0, true)
		var color := gold if marked else (teal if reached else ink)
		draw_circle(at, 8.0 if marked else 6.0, color, true, -1.0, true)
		if not reached:
			draw_circle(at, 3.0, rail, true, -1.0, true)
		var caption := str(target)
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		draw_string(font, at + Vector2(-width * 0.5, 34.0), caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 27, color)
