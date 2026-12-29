extends Control
## One timeline for the catalog fade, count, milestone and return to the grid.

const TextCatalog := preload("res://game/core/text_catalog.gd")
const TYPEFACE := preload("res://assets/ui/fonts/noto_sans_sc_variable.ttf")
const HAZE := preload("res://assets/vfx/collection_scrim.gdshader")
const COUNT_START := 0.413
const EXIT_TIME := 0.14

@onready var _page: Control = get_parent()
@onready var _panel: PanelContainer = %RegistrationTotalPanel
@onready var _mark: PanelContainer = %RegistrationTotalMark
@onready var _wordmark: Control = $RegistrationTotalPanel/Layout/Readout/Wordmark
@onready var _title: Label = %RegistrationTotalTitle
@onready var _count: Label = %RegistrationTotalCount
@onready var _progress: ProgressBar = %RegistrationTotalProgress
@onready var _badge: Label = $RegistrationTotalPanel/Layout/RegistrationMilestone

var _haze := ShaderMaterial.new()
var _glint := GradientTexture1D.new()
var _glint_phase := 1.0
var _fill := StyleBoxFlat.new()
var _lettering := FontVariation.new()
var _light := true
var _series := ""
var _series_revealed := false
var _milestone := 0
var _hit_time := 0.0


func _ready() -> void:
	_haze.shader = HAZE
	$Haze.material = _haze
	_lettering.base_font = TYPEFACE
	_lettering.variation_opentype = {2003265652: 900.0}
	_lettering.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.12, 1.0), Vector2.ZERO)
	_badge.add_theme_font_override(&"font", _lettering)
	var numbers := FontVariation.new()
	numbers.base_font = TYPEFACE
	numbers.variation_opentype = {2003265652: 760.0}
	_count.add_theme_font_override(&"font", numbers)
	_title.add_theme_font_override(&"font", get_theme_font(&"font", &"Button"))
	_glint.gradient = Gradient.new()
	var edge := Color(1, 1, 0.75, 0)
	_glint.gradient.colors = PackedColorArray([edge, Color("#ffffd9"), edge])
	_glint.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	_badge.draw.connect(_draw_glint)
	_wordmark.draw.connect(_draw_wordmark)
	_page.resized.connect(_fit)
	set_light_theme(get_theme_color(&"font_color", &"Label").get_luminance() < 0.4)


func set_light_theme(light: bool) -> void:
	_light = light
	_title.add_theme_color_override(&"font_color", Color("#40536c") if light else Color("#e1effc"))
	_count.add_theme_color_override(&"font_color", Color("#283c54") if light else Color("#f5fcff"))
	_badge.add_theme_color_override(&"font_color", Color("#485873") if light else Color("#fff3ba"))
	_haze.set_shader_parameter(&"tint", Color(0.65, 0.78, 0.94, 0.25) if light else Color(0.04, 0.09, 0.17, 0.29))
	_fit()


func _rounded(color: Color, radius: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_detail = 20
	box.set_corner_radius_all(roundi(radius))
	return box


func _fit() -> void:
	# The haze covers the viewport, but the readout follows the safe pack stage.
	var width := minf(_page.size.x * 0.998, minf(_page.size.y * 1.62, 1100.0))
	if width < 1.0:
		return
	var k := width / 1000.0
	_panel.offset_left = -width * 0.5
	_panel.offset_right = width * 0.5
	_panel.offset_top = -179.0 * k
	_panel.offset_bottom = 179.0 * k
	var paper := _rounded(Color("#f0f6fb") if _light else Color("#23384e"), 179 * k)
	paper.shadow_color = Color(0.19, 0.32, 0.56, 0.23) if _light else Color(0, 0, 0, 0.38)
	paper.shadow_offset = Vector2(5, 12) * k
	paper.shadow_size = roundi(37 * k)
	_panel.add_theme_stylebox_override(&"panel", paper)
	var cover := _rounded(Color("#4bc5eb"), 16 * k)
	cover.shadow_color = Color("#927bee")
	cover.shadow_offset = Vector2(10, -11) * k
	cover.shadow_size = maxi(1, roundi(3 * k))
	cover.border_color = Color("#e0fbff")
	cover.border_width_top = roundi(7 * k)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		cover.set_content_margin(side, 17 * k)
	_mark.add_theme_stylebox_override(&"panel", cover)
	var recess := _rounded(Color("#edf3fa") if _light else Color("#1a2e42"), 36 * k)
	recess.border_color = Color("#d5e0ed") if _light else Color("#13263b")
	recess.border_width_top = roundi(6 * k)
	recess.border_width_left = roundi(5 * k)
	recess.shadow_color = Color(1, 1, 1, 0.75 if _light else 0.12)
	recess.shadow_size = roundi(4 * k)
	recess.shadow_offset = Vector2(3, 4) * k
	_count.add_theme_stylebox_override(&"normal", recess)
	_progress.add_theme_stylebox_override(&"background", recess)
	_fill = _rounded(Color("#22dac5"), 23 * k)
	_progress.add_theme_stylebox_override(&"fill", _fill)
	var gold := _rounded(Color("#fffefa") if _light else Color("#293d50"), 53 * k)
	gold.set_border_width_all(maxi(2, roundi(10 * k)))
	gold.border_color = Color("#ebce28")
	gold.shadow_size = roundi(18 * k)
	gold.shadow_color = Color(0.21, 0.28, 0.44, 0.22)
	gold.shadow_offset = Vector2(0, 8) * k
	_badge.add_theme_stylebox_override(&"normal", gold)
	_title.add_theme_font_size_override(&"font_size", maxi(10, roundi(42 * k)))
	_count.add_theme_font_size_override(&"font_size", maxi(10, roundi(45 * k)))
	_badge.add_theme_font_size_override(&"font_size", maxi(12, roundi(52 * k)))
	_wordmark.queue_redraw()


func present(before: int, after: int, capacity: int, catalog: Control, stats: Control, done: Callable) -> Tween:
	_progress.max_value = capacity
	_series = %Title.text
	_series_revealed = false
	_wordmark.queue_redraw()
	_milestone = before - before % 10
	_badge.hide()
	var counting := clampf(float(after - before) * 0.034, 0.034, 0.58)
	var crosses_ten := after >= _milestone + 10
	var exit_at := COUNT_START + counting + (0.47 if crosses_ten else 0.68)
	var tick := _animate.bind(before, after, counting, exit_at, catalog, stats)
	show()
	tick.call(0.0)
	var tween := create_tween()
	tween.tween_method(tick, 0.0, exit_at + EXIT_TIME, exit_at + EXIT_TIME)
	tween.tween_callback(done)
	return tween


func _animate(seconds: float, before: int, after: int, counting: float, exit_at: float,
		catalog: Control, stats: Control) -> void:
	var enter := 1.0 - pow(1.0 - clampf(seconds / 0.16, 0.0, 1.0), 3.0)
	var leave := clampf((seconds - exit_at) / EXIT_TIME, 0.0, 1.0)
	var visibility := minf(enter, 1.0 - leave)
	_panel.offset_transform_scale = Vector2.ONE * (0.76 + 0.24 * enter - 0.32 * pow(leave, 3.0))
	_panel.modulate.a = smoothstep(0.0, 0.039, seconds) * (1.0 - smoothstep(0.65, 1.0, leave))
	_haze.set_shader_parameter(&"fade", visibility * 0.88)
	catalog.modulate.a = 1.0 - 0.57 * visibility
	stats.modulate.a = 1.0 - visibility
	if not _series_revealed and seconds >= 0.17:
		_series_revealed = true
		_wordmark.queue_redraw()
	var fraction := clampf((seconds - COUNT_START) / counting, 0.0, 1.0)
	var number := roundi(lerpf(before, after, fraction))
	_count.text = str(number)
	_progress.value = number
	_fill.bg_color = Color("#09d5b8").lerp(Color("#72e7d8"), smoothstep(0.1, 0.60, seconds - COUNT_START))
	if number >= _milestone + 10:
		_milestone = number - number % 10
		_hit_time = seconds
		var caption := TextCatalog.get_ui_text(&"openpack.album.registration_milestone")
		_badge.text = caption % _milestone if caption.contains("%d") else caption
		_glint_phase = 0.0
		_badge.show()
	if _badge.visible:
		var age := seconds - _hit_time
		var pop := 0.80 + 0.39 * smoothstep(0.0, 0.055, age) - 0.19 * smoothstep(0.055, 0.17, age)
		_badge.offset_transform_scale = Vector2.ONE * pop
		if _glint_phase < 1.0:
			_glint_phase = clampf((seconds - _hit_time) / 0.29, 0.0, 1.0)
			_badge.queue_redraw()


func _draw_glint() -> void:
	if _glint_phase >= 1.0:
		return
	var size_px := _badge.size
	var band := Vector2(size_px.x * 0.25, (_badge.get_theme_stylebox(&"normal") as StyleBoxFlat).border_width_top)
	var x := lerpf(size_px.y * 0.4, size_px.x - size_px.y * 0.4 - band.x, _glint_phase)
	var tint := Color(1, 1, 1, smoothstep(0.0, 0.15, _glint_phase) * (1.0 - smoothstep(0.85, 1.0, _glint_phase)))
	for y in [0.0, size_px.y - band.y]:
		_badge.draw_texture_rect(_glint, Rect2(Vector2(x, y), band), false, tint)


func _draw_wordmark() -> void:
	var center := _wordmark.size * 0.5
	if not _series_revealed or _series.is_empty():
		var side := _wordmark.size.y * 0.90
		var icon := $RegistrationTotalPanel/Layout/RegistrationTotalMark/Icon as TextureRect
		_wordmark.draw_texture_rect(icon.texture, Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side),
			false, Color("#d0deef") if _light else Color("#476583"))
		return
	var width := _lettering.get_string_size(_series, HORIZONTAL_ALIGNMENT_LEFT, -1, 68).x
	var unit := minf(_wordmark.size.y / 118.0, _wordmark.size.x / maxf(width + 44.0, 1.0))
	_wordmark.draw_set_transform(center, 0.0, Vector2.ONE * unit)
	var baseline := Vector2(-width * 0.5 - 3.0, (_lettering.get_ascent(68) - _lettering.get_descent(68)) * 0.5)
	_wordmark.draw_string_outline(_lettering, baseline + Vector2(1, 5), _series,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 68, 19, Color("#342963"))
	_wordmark.draw_string_outline(_lettering, baseline, _series,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 68, 15, Color("#f6d054"))
	_wordmark.draw_string_outline(_lettering, baseline, _series,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 68, 9, Color("#55429a"))
	_wordmark.draw_string(_lettering, baseline, _series, HORIZONTAL_ALIGNMENT_LEFT, -1, 68, Color("#fffbe1"))
