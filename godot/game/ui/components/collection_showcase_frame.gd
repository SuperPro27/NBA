extends Control

const TEMPLATES := {
	"album_mycelium": [Color("#2c4c42"), Color("#6da78f"), 30],
	"album_tide": [Color("#274963"), Color("#73b7cc"), 30],
	"album_saffron": [Color("#603f33"), Color("#d1a166"), 30],
	"board_solo": [Color("#193949"), Color("#63a7ad"), 1],
	"board_duo": [Color("#2c304f"), Color("#8b98ca"), 2],
	"board_trio": [Color("#49314e"), Color("#c184ab"), 3],
}
const ALBUM_TEMPLATES: Array[String] = ["album_mycelium", "album_tide", "album_saffron"]
const BOARD_TEMPLATES: Array[String] = ["board_solo", "board_duo", "board_trio"]
const BOARD_SLOTS := {
	"board_solo": [Rect2(0.17, 0.10, 0.66, 0.81)],
	"board_duo": [Rect2(0.05, 0.17, 0.44, 0.66), Rect2(0.51, 0.17, 0.44, 0.66)],
	"board_trio": [
		Rect2(0.04, 0.31, 0.30, 0.56), Rect2(0.35, 0.12, 0.30, 0.63),
		Rect2(0.66, 0.31, 0.30, 0.56),
	],
}

enum Ornament { ARCHIVE, STAR_MAP, CANOPY, SUNRISE, TIDELINE, PRISM }

const REWARD_PALETTES := {
	Ornament.ARCHIVE: [Color("#303d2d"), Color("#d4bb79")],
	Ornament.STAR_MAP: [Color("#172b45"), Color("#91c4dc")],
	Ornament.CANOPY: [Color("#173d37"), Color("#83c7a1")],
	Ornament.SUNRISE: [Color("#542c35"), Color("#f3a278")],
	Ornament.TIDELINE: [Color("#203d54"), Color("#83cde5")],
	Ornament.PRISM: [Color("#3b2957"), Color("#c2a9e9")],
}
const REWARD_LOOKS := {
	"album_collector_50": Ornament.ARCHIVE,
	"board_collector_100": Ornament.STAR_MAP,
	"album_series_01": Ornament.CANOPY,
	"album_series_02": Ornament.SUNRISE,
	"album_series_03": Ornament.TIDELINE,
	"album_series_04": Ornament.PRISM,
	"board_series_01": Ornament.CANOPY,
	"board_series_02": Ornament.SUNRISE,
	"board_series_03": Ornament.TIDELINE,
	"board_series_04": Ornament.PRISM,
	"board_series_01_gold": Ornament.CANOPY,
	"board_series_02_gold": Ornament.SUNRISE,
	"board_series_03_gold": Ornament.TIDELINE,
	"board_series_04_gold": Ornament.PRISM,
}

# Existing SV8 illustrations are sampled only as binder artwork. A player-selected
# cover card always keeps its complete face and original aspect ratio.
const COVER_ART := {
	"album_mycelium": ["sv8-193", Rect2(0.320, 0.117, 0.484, 0.451)],
	"album_tide": ["sv8-199", Rect2(0.248, 0.125, 0.438, 0.408)],
	"album_saffron": ["sv8-203", Rect2(0.236, 0.105, 0.439, 0.408)],
}
var binder_art: Texture2D
var acrylic := false
var template_id := "":
	set(value):
		template_id = value
		queue_redraw()
var board_layout := "":
	set(value):
		board_layout = value
		queue_redraw()
var selected_index := -1:
	set(value):
		selected_index = value
		queue_redraw()


static func is_reward_template(template: String) -> bool:
	return REWARD_LOOKS.has(template)


static func is_template_for_kind(template: String, kind: String) -> bool:
	if not TEMPLATES.has(template) and not is_reward_template(template):
		return false
	match kind:
		"albums":
			return template.begins_with("album_")
		"boards":
			return template.begins_with("board_")
	return false


static func available_templates(kind: String, unlocked: Array[String]) -> Array[String]:
	var result: Array[String] = []
	match kind:
		"albums":
			result = ALBUM_TEMPLATES.duplicate()
		"boards":
			result = BOARD_TEMPLATES.duplicate()
	for id: String in REWARD_LOOKS:
		if id in unlocked and is_template_for_kind(id, kind):
			result.append(id)
	return result


static func layout_template(template: String, stored_layout: String = "") -> String:
	if not is_template_for_kind(template, "boards") or not is_reward_template(template):
		return template
	return stored_layout if BOARD_SLOTS.has(stored_layout) else BOARD_TEMPLATES[0]


static func capacity(template: String, stored_layout: String = "") -> int:
	var layout := layout_template(template, stored_layout)
	if TEMPLATES.has(layout):
		return int(TEMPLATES[layout][2])
	return 30 if is_template_for_kind(template, "albums") else 0


static func slot_bounds(template: String, stored_layout: String = "") -> Array:
	return BOARD_SLOTS.get(layout_template(template, stored_layout), [])


# Use one aspect-correct rectangle for the visible well, focus and remove button.
static func fitted_slot(slot: Rect2, frame_size: Vector2) -> Rect2:
	var width := slot.size.x - 0.042
	var height := width * frame_size.x / (frame_size.y * 0.716)
	var fitted := Vector2(width, height)
	return Rect2(slot.get_center() - fitted * 0.5, fitted)


static func make_preview(template: String, minimum_size: Vector2 = Vector2.ZERO,
		stored_layout: String = "") -> Control:
	var preview: Variant = new()
	preview.template_id = template
	preview.board_layout = stored_layout
	preview.custom_minimum_size = minimum_size
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return preview


func _ready() -> void:
	resized.connect(queue_redraw)


static func palette(template: String) -> Array:
	var ornament := int(REWARD_LOOKS.get(template, -1))
	return REWARD_PALETTES[ornament] if ornament >= 0 else TEMPLATES.get(template, TEMPLATES["board_solo"])


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	var ornament := int(REWARD_LOOKS.get(template_id, -1))
	var materials := palette(template_id)
	var base: Color = materials[0]
	var accent: Color = materials[1]
	var extent := minf(size.x, size.y)
	var margin := maxf(extent * 0.035, 2.0)
	var border := maxf(extent * 0.010, 1.0)
	var outside := Rect2(Vector2.ZERO, size)

	var gold := ornament >= 0 and template_id.ends_with("_gold")
	var rim := Color("#e9c476") if gold else accent
	if binder_art != null and COVER_ART.has(template_id):
		_draw_binder(extent)
		return
	if acrylic:
		_draw_acrylic(base, rim, outside, extent)
		return
	draw_rect(outside, base.darkened(0.39))
	draw_rect(outside.grow(-margin), base)
	draw_rect(outside.grow(-margin), rim, false, border * (1.50 if gold else 1.0))
	draw_rect(outside.grow(-margin * 1.54), rim.darkened(0.25), false, border * 0.5)
	if ornament >= 0:
		_draw_reward_ornament(ornament, outside, accent, rim, margin, border, gold)
	else:
		_draw_classic_ornament(extent, accent, margin, border)
	var slots := slot_bounds(template_id, board_layout)
	for i in slots.size():
		var bounds: Rect2 = slots[i]
		var area := Rect2(bounds.position * size, bounds.size * size)
		var line_color := rim.lightened(0.22) if i == selected_index else rim.darkened(0.37)
		draw_rect(area, Color(base.darkened(0.28), 0.63))
		draw_rect(area, line_color, false, border if i == selected_index else border * 0.5)


func _draw_classic_ornament(extent: float, accent: Color, margin: float, border: float) -> void:
	var center := size * 0.5
	var halo_radius := extent * 0.32
	var soft := Color(accent, 0.38)
	match template_id:
		"album_mycelium", "board_solo":
			for i in 3:
				draw_arc(center, halo_radius + i * margin * 1.25, 0.0, TAU, 64, soft, border, true)
		"album_tide", "board_duo":
			for i in 3:
				var shift := Vector2(0.12 + float(i) * 0.046, 0.27)
				draw_line(size * shift, size * (Vector2.ONE - shift), soft, border, true)
		_:
			var outside := Rect2(Vector2.ZERO, size)
			for i in 3:
				var inset := margin * (2.0 + float(i) * 1.4)
				var ring := outside.grow(-inset)
				draw_rect(ring, soft, false, border * 0.45)


func _draw_reward_ornament(ornament: int, outside: Rect2, accent: Color, rim: Color,
		margin: float, border: float, gold: bool) -> void:
	var center := outside.get_center()
	var thin := border * 0.7
	var soft := Color(accent, 0.42)
	match ornament:
		Ornament.ARCHIVE:
			draw_rect(outside.grow(-2.4 * margin), soft, false, thin)
			for side in [-1.0, 1.0]:
				var spine := Vector2(center.x + side * margin * 1.7, 3.2 * margin)
				draw_line(spine, Vector2(spine.x, size.y - spine.y), soft, thin, true)
			_draw_diamond(center, Vector2(margin * 3.5, margin * 4.8), accent, thin)
		Ornament.STAR_MAP:
			for radius in [4.2, 6.0, 8.2]:
				draw_arc(center, radius * margin, 0.0, TAU, 48, soft, thin, true)
			_draw_diamond(center, Vector2(margin * 8.3, margin * 6.8), soft, thin)
		Ornament.CANOPY:
			for x in [0.24, 0.50, 0.76]:
				var stem := size * Vector2(x, 0.58)
				var tip := size * Vector2(x, 0.24)
				draw_line(stem, tip, soft, thin, true)
				_draw_diamond(tip.lerp(stem, 0.48), Vector2(margin * 1.3, margin * 2.7), soft, thin)
		Ornament.SUNRISE:
			for ray in 5:
				var x := 0.13 + 0.10 * ray
				draw_line(size * Vector2(x, 0.80), size * Vector2(x + 0.32, 0.20), soft, thin, true)
		Ornament.TIDELINE:
			for i in 3:
				var radius := (6.4 + 1.1 * i) * margin
				draw_arc(center, radius, 0.13 * PI, 0.87 * PI, 48, soft, thin, true)
				draw_arc(center, radius, 1.13 * PI, 1.87 * PI, 48, soft, thin, true)
		Ornament.PRISM:
			for i in 3:
				var span := Vector2(0.16, 0.18) + Vector2(0.095, 0.085) * float(i)
				_draw_diamond(center, size * span, soft, thin)
	if gold:
		draw_rect(outside.grow(-2.1 * margin), Color(rim, 0.86), false, thin)
		for point in [Vector2(0.085, 0.085), Vector2(0.915, 0.085), Vector2(0.085, 0.915), Vector2(0.915, 0.915)]:
			_draw_diamond(size * point, Vector2.ONE * margin * 0.74, rim.lightened(0.24), thin)


func _draw_diamond(center: Vector2, radii: Vector2, ink: Color, width: float) -> void:
	var top := center - Vector2(0.0, radii.y)
	var left := center - Vector2(radii.x, 0.0)
	var right := center + Vector2(radii.x, 0.0)
	var bottom := center + Vector2(0.0, radii.y)
	draw_polyline(PackedVector2Array([top, right, bottom, left, top]), ink, width, true)


func _rounded(color: Color, radius: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(roundi(radius))
	box.corner_detail = 16
	return box


func _draw_binder(extent: float) -> void:
	var source: Rect2 = COVER_ART[template_id][1]
	var radius := extent * 0.054
	var paper := _rounded(Color("#cddbed"), radius)
	paper.shadow_size = roundi(extent * 0.084)
	paper.shadow_color = Color("#2e5077", 0.32)
	paper.shadow_offset = Vector2(1.0, 1.5) * extent * 0.025
	draw_style_box(paper, Rect2(Vector2.ZERO, size))
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for corner in 4:
		var start := Vector2.from_angle(corner * PI * 0.5)
		var direction := Vector2.from_angle((corner + 0.5) * PI * 0.5).sign()
		var center := size * 0.5 + direction * (size * 0.5 - Vector2.ONE * radius)
		for step in 9:
			var point := center + start.rotated(step * PI / 16.0) * radius
			points.append(point)
			uvs.append(source.position + point / size * source.size)
	draw_polygon(points, PackedColorArray([Color.WHITE]), uvs, binder_art)
	draw_line(Vector2(0.04, 0.03) * size, Vector2(0.04, 0.97) * size, Color(1,1,1,0.34), extent * 0.009, true)


func _draw_acrylic(base: Color, rim: Color, bounds: Rect2, extent: float) -> void:
	var metal := _rounded(Color(base.darkened(0.43), 0.39), extent * 0.047)
	metal.shadow_size = roundi(extent * 0.077)
	metal.shadow_offset = Vector2(0.011, 0.043) * extent
	metal.shadow_color = Color("#05111d", 0.53)
	draw_style_box(metal, bounds)
	var glass := _rounded(Color(base.lerp(Color("#9cacbd"), 0.53), 0.49), extent * 0.046)
	glass.border_color = Color("#e5f5ff", 0.88)
	glass.set_border_width_all(maxi(1, roundi(extent * 0.012)))
	draw_style_box(glass, bounds.grow(-extent * 0.003))
	var a := Color("#fbffff", 0.38)
	var b := Color(rim, 0.12)
	var c := Color("#0c1520", 0.82)
	var d := Color("#315675", 0.35)
	var pad := extent * 0.016
	var end := size - Vector2.ONE * pad
	draw_polygon(PackedVector2Array([Vector2(pad,pad),Vector2(end.x,pad),end,Vector2(pad,end.y)]),
		PackedColorArray([a,b,c,d]))
	var slots := slot_bounds(template_id, board_layout)
	for i in slots.size():
		var slot: Rect2 = slots[i]
		if slots.size() == 1:
			slot = Rect2(0.126, 0.105, 0.748, 0.788)
		else:
			slot = fitted_slot(slot, size)
		var well := _rounded(Color("#141b25", 0.91), extent * 0.019)
		if i == selected_index and slots.size() > 1:
			well.border_color = rim.lightened(0.32)
			well.set_border_width_all(maxi(1, roundi(extent * 0.008)))
		draw_style_box(well, Rect2(slot.position * size, slot.size * size))
	for offset in [0.0, 0.42]:
		var line := PackedVector2Array([Vector2(0.02,0.59+offset*0.85)*size, Vector2(0.6+offset*0.85,0.02)*size,
			Vector2(0.85+offset*0.25,0.02+offset*0.5)*size,Vector2(0.02+offset*0.35,0.84+offset*0.25)*size])
		draw_polygon(line, PackedColorArray([Color(1,1,1,0),Color(1,1,1,0.115),Color(1,1,1,0),Color(1,1,1,0.11)]))
	for x in [0.081, 0.919]:
		for y in [0.067, 0.933]:
			var p := Vector2(x, y) * size
			var radius := extent * 0.032
			draw_circle(p + Vector2(0.12, 0.28) * radius, radius * 1.1, Color("#061020", 0.77), true, -1, true)
			draw_circle(p, radius, Color("#d6e4ef"), true, -1, true)
			draw_circle(p + Vector2(0.08,0.10) * radius, radius * 0.89,
				Color("#eef5fc") if y < 0.5 else Color("#60778a"), true, -1, true)
			draw_arc(p, radius * 0.78, PI, 1.53 * PI, 16, Color.WHITE, radius * 0.14, true)
