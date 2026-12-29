extends Control
## The plate, item and count scale together. Only the item depends on the
## unlocked appearance. Repeated stamps share one rasterized vector texture.

const Showcase := preload("res://game/ui/components/collection_showcase_frame.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const SIDE := 224.0

static var _textures: Dictionary[String, Texture2D] = {}
var _item: Texture2D
var _amount := 0
var _light := true


func _init() -> void:
	mouse_filter = MOUSE_FILTER_PASS
	custom_minimum_size = Vector2.ONE * SIDE
	resized.connect(queue_redraw)


func configure(entry: Dictionary, amount: int, light: bool) -> void:
	_amount = amount
	_light = light
	_item = _item_texture(entry)
	queue_redraw()


func _draw() -> void:
	var side := minf(size.x, size.y)
	if side <= 0.0:
		return
	draw_set_transform((size - Vector2.ONE * side) * 0.5, 0.0, Vector2.ONE * (side / SIDE))
	var plate := StyleBoxFlat.new()
	plate.set_corner_radius_all(42)
	plate.corner_detail = 18
	plate.bg_color = Color("#f5f9fc") if _light else Color("#34475b")
	plate.shadow_color = Color(0.18, 0.32, 0.53, 0.22) if _light else Color(0.02, 0.06, 0.11, 0.42)
	plate.shadow_size = 27
	plate.shadow_offset = Vector2(5, 10)
	plate.set_border_width_all(1)
	plate.border_color = Color(1, 1, 1, 0.44 if _light else 0.12)
	var rect := Rect2(0, 0, SIDE, SIDE)
	draw_style_box(plate, rect)
	if _item:
		draw_texture_rect(_item, rect, false)
	_draw_amount()


func _draw_amount() -> void:
	# The lower edge follows the plate's corner. A flat slant on the left
	# reserves the right-hand side for the number without covering the icon.
	var points := PackedVector2Array([Vector2(79, 224)])
	for i in 9:
		points.append(Vector2(106, 198) + Vector2.from_angle(PI * (1.1 + 0.4 * i / 8.0)) * 18.0)
	for i in 17:
		points.append(Vector2(182, 182) + Vector2.from_angle(lerpf(-0.04764, PI * 0.5, i / 16.0)) * 42.0)
	var colors := PackedColorArray()
	var left := Color("#e4e1f2") if _light else Color("#524c72")
	var right := Color("#cbdcf0") if _light else Color("#335275")
	for point in points:
		colors.append(Color(left.lerp(right, (point.x - 79) / 145.0), 0.96))
	draw_polygon(points, colors)
	draw_polyline_colors(points, colors, 1.0, true)
	var ink := Color("#364456") if _light else Color.WHITE
	var font := get_theme_font(&"font", &"PageTitle")
	var digits := str(_amount)
	var font_size := 31
	var width := font.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if width > 112:
		font_size = floori(font_size * 112 / width)
	var baseline := roundf(201 + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	draw_string(font, Vector2(88, baseline), digits, HORIZONTAL_ALIGNMENT_CENTER, 126, font_size, ink)


static func _item_texture(entry: Dictionary) -> Texture2D:
	var template := str(entry.get("template_id", ""))
	var sprite := STAMP
	var accent := Color("#2dcbcc")
	var base := Color("#155578")
	var trim := Color("#ffcf63")
	if Showcase.is_reward_template(template) or Showcase.TEMPLATES.has(template):
		var palette: Array = Showcase.TEMPLATES.get(template, [])
		if Showcase.is_reward_template(template):
			palette = Showcase.REWARD_PALETTES[Showcase.REWARD_LOOKS[template]]
		base = palette[0]
		accent = palette[1]
		trim = Color("#e9c476") if template.ends_with("_gold") else accent
		sprite = BOOK if template.begins_with("album_") else BOARD
	else:
		match str(entry.get("kind", "")):
			"rarity":
				var tier := clampi(int(entry.get("tier", 0)), 0, Booster.TIER_COLORS.size() - 1)
				accent = Booster.TIER_COLORS[tier]
				base = accent.lerp(Color("#241357"), 0.61)
				sprite = JEWEL
			"series", "total", "complete":
				accent = Color("#6994f4") if entry.kind == "series" else Color("#f59247")
				base = Color("#38417f") if entry.kind == "series" else Color("#a54333")
				sprite = CREST
	var key := "%d:%s:%s:%s" % [sprite.hash(), base.to_html(false),
		accent.to_html(false), trim.to_html(false)]
	if not _textures.has(key):
		var svg := (HEADER + sprite + "</svg>").format({
			"base": base.to_html(false), "edge": base.darkened(0.32).to_html(false),
			"accent": accent.to_html(false), "lit": accent.lightened(0.70).to_html(false),
			"trim": trim.to_html(false), "trimlight": trim.lightened(0.76).to_html(false),
			"trimdark": trim.lerp(base, 0.65).to_html(false),
		})
		var art := Image.new()
		if art.load_svg_from_string(svg, 2.0) != OK:
			push_error("Could not rasterize the collection reward icon.")
			return null
		art.fix_alpha_edges()
		art.generate_mipmaps()
		_textures[key] = ImageTexture.create_from_image(art)
	return _textures[key]


const HEADER := """<svg xmlns="http://www.w3.org/2000/svg" width="224" height="224">
<defs>
 <linearGradient id="face" x2=".88" y2="1">
  <stop stop-color="#{lit}"/><stop offset=".26" stop-color="#{accent}"/>
  <stop offset=".83" stop-color="#{base}"/><stop offset="1" stop-color="#{edge}"/>
 </linearGradient>
 <linearGradient id="foil" x2=".82" y2=".57">
  <stop stop-color="#{trim}"/><stop offset=".23" stop-color="#{trimlight}"/>
  <stop offset=".45" stop-color="#{trim}"/><stop offset=".65" stop-color="#{trimdark}"/>
  <stop offset=".86" stop-color="#{trimlight}"/><stop offset="1" stop-color="#{trim}"/>
 </linearGradient>
 <linearGradient id="gold" x2=".3" y2="1">
  <stop stop-color="#ffef95"/><stop offset=".33" stop-color="#fffcd9"/>
  <stop offset=".55" stop-color="#ffce56"/><stop offset=".9" stop-color="#ee8837"/>
  <stop offset="1" stop-color="#ffda72"/>
 </linearGradient>
 <linearGradient id="side">
  <stop stop-color="#{base}"/><stop offset=".14" stop-color="#{accent}"/>
  <stop offset=".28" stop-color="#{lit}"/><stop offset=".63" stop-color="#{accent}"/>
  <stop offset="1" stop-color="#{base}"/>
 </linearGradient>
 <radialGradient id="glass" cx=".30" cy=".21" r=".82">
  <stop stop-color="#{lit}"/><stop offset=".46" stop-color="#{accent}"/>
  <stop offset=".91" stop-color="#{base}"/><stop offset="1" stop-color="#{accent}"/>
 </radialGradient>
 <radialGradient id="shadow">
  <stop stop-color="#182854" stop-opacity=".42"/><stop offset="1" stop-color="#304a73" stop-opacity="0"/>
 </radialGradient>
</defs>
<ellipse cx="111" cy="169" rx="86" ry="23" fill="url(#shadow)"/>
"""

# A lacquered rubber stamp with a five-slot brass marking plate.
const STAMP := """
<g transform="translate(6 7) scale(.95) rotate(-17 108 111)">
 <rect x="38" y="143" width="149" height="32" rx="10" fill="#{edge}"/>
 <rect x="40" y="145" width="145" height="25" rx="8" fill="url(#side)"/>
 <rect x="31" y="118" width="161" height="40" rx="11" fill="#ad5929"/>
 <rect x="31" y="109" width="161" height="45" rx="11" fill="url(#gold)" stroke="#fff0a7" stroke-width="2"/>
 <path d="M33 126Q29 112 45 110L73 99H145L179 110Q188 110 190 126Z" fill="url(#foil)"/>
 <path d="M40 125H184" stroke="#fff7ca" stroke-width="3" stroke-linecap="round"/>
 <g fill="#9d501f" opacity=".72">
  <rect x="67" y="131" width="12" height="16" rx="3"/><rect x="86" y="131" width="12" height="16" rx="3"/>
  <rect x="105" y="131" width="12" height="16" rx="3"/><rect x="124" y="131" width="12" height="16" rx="3"/>
  <rect x="143" y="131" width="12" height="16" rx="3"/>
 </g>
 <ellipse cx="112" cy="111" rx="51" ry="8" fill="#985321" opacity=".56"/>
 <path d="M70 109Q70 97 79 96H143Q151 97 153 109Q111 120 70 109" fill="url(#side)"/>
 <path d="M79 99Q91 89 83 65H139Q131 88 144 99Q112 106 79 99" fill="url(#side)"/>
 <rect x="79" y="83" width="64" height="10" rx="5" fill="url(#gold)"/>
 <path d="M111 12C144 12 160 28 155 51C151 67 130 68 136 80H86C90 68 70 69 67 49C64 28 77 12 111 12Z"
  fill="url(#glass)" stroke="#{lit}" stroke-width="2"/>
 <path d="M78 43Q78 24 106 21" stroke="white" stroke-width="7" opacity=".87" fill="none" stroke-linecap="round"/>
 <path d="M148 45Q145 58 132 62" stroke="#{lit}" stroke-width="3" opacity=".65" fill="none" stroke-linecap="round"/>
 <ellipse cx="78" cy="54" rx="3" ry="3" fill="#fff" opacity=".75"/>
</g>
"""

const JEWEL := """
<g transform="translate(7 6) scale(.94) rotate(12 112 100)">
 <path d="M68 95L148 94L182 171L149 163L134 187L110 133L85 190L68 166L37 173Z" fill="url(#face)"/>
 <path d="M74 115L51 164M140 113L166 163" stroke="url(#gold)" stroke-width="5"/>
 <path d="M27 78L68 28H154L196 78L122 155Q111 166 99 155Z" fill="#bf6c2c"/>
 <path d="M24 70L68 20H154L198 70L119 149Q110 156 103 149Z" fill="url(#gold)" stroke="#fffacf" stroke-width="2"/>
 <path d="M37 70L73 29H150L185 70L111 140Z" fill="url(#face)" stroke="#e69946" stroke-width="3"/>
 <path d="M37 70L74 29L82 66L111 140Z" fill="#{accent}"/>
 <path d="M74 29L82 66L114 30Z" fill="#{lit}"/>
 <path d="M112 29L140 66L150 29Z" fill="#{accent}"/>
 <path d="M82 66L112 29L140 66Z" fill="white" opacity=".67"/>
 <path d="M37 70L82 66L74 29Z" fill="white" opacity=".33"/>
 <path d="M185 70L140 66L150 29Z" fill="#{lit}" opacity=".65"/>
 <path d="M185 70L140 66L111 140Z" fill="#{base}"/>
 <path d="M82 66H140L111 140Z" fill="#{accent}" opacity=".78"/>
 <path d="M37 70L82 66H140L185 70M82 66L111 140L140 66" stroke="white" stroke-width="2" fill="none" opacity=".64"/>
 <path d="M72 31Q74 54 94 56Q74 57 72 81Q69 59 49 56Q69 54 72 31" fill="white"/>
</g>
"""

const CREST := """
<g transform="translate(7 7) scale(.94) rotate(-9 108 100)">
 <path d="M112 93Q60 70 18 65Q20 94 43 105L30 104Q40 134 69 133L62 141Q83 154 109 143Q140 154 161 141L154 133Q183 134 193 104L180 105Q203 94 205 65Q159 70 112 93Z"
  fill="url(#gold)" stroke="#fff1ac" stroke-width="2"/>
 <path d="M48 40Q79 40 111 15Q144 40 176 40V95Q176 151 111 184Q48 151 48 95Z" fill="#ba672a"/>
 <path d="M45 34Q79 34 111 10Q144 34 179 34V89Q179 147 111 177Q45 147 45 89Z" fill="url(#gold)" stroke="#fffed0" stroke-width="2"/>
 <path d="M56 45Q88 43 111 24Q135 43 167 45V90Q167 137 111 164Q56 137 56 90Z" fill="url(#glass)" stroke="#db8936" stroke-width="3"/>
 <path d="M111 55L123 81L151 85L131 105L136 133L111 119L86 133L91 105L71 85L99 81Z" fill="#{edge}"/>
 <path d="M111 49L123 75L151 79L131 99L136 127L111 113L86 127L91 99L71 79L99 75Z"
  fill="url(#gold)" stroke="#fff8b0" stroke-width="3" stroke-linejoin="round"/>
 <path d="M71 79L111 91V49L99 75Z" fill="#fffeef"/>
 <path d="M111 91L136 127L131 99L151 79Z" fill="#f09724" opacity=".6"/>
 <path d="M62 52Q92 48 110 32" stroke="white" stroke-width="4" opacity=".7" stroke-linecap="round" fill="none"/>
</g>
"""

const BOOK := """
<g transform="translate(14 12) scale(.88) rotate(14 112 103)">
 <rect x="50" y="28" width="131" height="165" rx="11" fill="#{edge}"/>
 <rect x="57" y="28" width="120" height="160" rx="8" fill="#bad4e1"/>
 <rect x="55" y="24" width="119" height="161" rx="8" fill="#fffbea"/>
 <path d="M72 181H169V38" stroke="#e5c998" stroke-width="2" fill="none"/>
 <path d="M73 169H96V202L85 194L73 202Z" fill="url(#gold)"/>
 <rect x="42" y="15" width="128" height="161" rx="9" fill="url(#face)" stroke="#{base}" stroke-width="3"/>
 <rect x="47" y="20" width="118" height="151" rx="6" fill="none" stroke="url(#foil)" stroke-width="4"/>
 <rect x="43" y="14" width="22" height="163" rx="7" fill="url(#side)"/>
 <path d="M45 32H64M43 39H64M44 149H64M43 156H64" stroke="url(#gold)" stroke-width="4"/>
 <path d="M70 19V173" stroke="#{edge}" opacity=".65" stroke-width="3"/>
 <path d="M79 47V31H97M154 47V31H136M79 143V159H97M154 143V159H136"
  stroke="url(#gold)" stroke-width="3" fill="none"/>
 <path d="M117 46L151 95L117 144L83 95Z" fill="#{base}" stroke="url(#foil)" stroke-width="4"/>
 <path d="M117 58L142 95L117 132L92 95Z" fill="url(#face)"/>
 <path d="M117 67Q120 93 137 95Q120 97 117 123Q114 97 97 95Q114 93 117 67Z" fill="url(#gold)"/>
 <path d="M47 21H165L164 47L46 104Z" fill="white" opacity=".12"/>
 <path d="M45 52V25Q45 17 53 17H128" stroke="white" opacity=".68" stroke-width="3" stroke-linecap="round" fill="none"/>
</g>
"""

const BOARD := """
<g transform="translate(13 14) scale(.88) rotate(-11 112 104)">
 <path d="M124 74H147L208 177Q209 182 204 182H157Z" fill="url(#side)" stroke="#{edge}" stroke-width="3"/>
 <rect x="36" y="31" width="153" height="157" rx="16" fill="#{edge}"/>
 <rect x="31" y="23" width="153" height="157" rx="15" fill="url(#face)" stroke="url(#foil)" stroke-width="7"/>
 <rect x="39" y="31" width="137" height="141" rx="9" fill="none" stroke="#{lit}" stroke-width="2"/>
 <rect x="65" y="42" width="86" height="119" rx="7" fill="#{base}" stroke="#{edge}" stroke-width="3"/>
 <rect x="71" y="48" width="74" height="107" rx="5" fill="url(#face)" stroke="url(#foil)" stroke-width="4"/>
 <path d="M109 66L133 102L109 138L84 102Z" fill="#{base}" stroke="#{lit}" stroke-width="2"/>
 <path d="M109 77L120 104L109 128L97 104Z" fill="url(#foil)"/>
 <path d="M38 40Q38 29 51 29H154L38 125Z" fill="white" opacity=".26"/>
 <path d="M63 173L177 65V85L87 173Z" fill="white" opacity=".13"/>
 <path d="M32 77V38Q32 24 48 24H133" stroke="#fff" stroke-width="3" fill="none" opacity=".87"/>
 <g fill="url(#foil)" stroke="#{base}" stroke-width="2">
  <circle cx="49" cy="41" r="8"/><circle cx="166" cy="41" r="8"/>
  <circle cx="49" cy="161" r="8"/><circle cx="166" cy="161" r="8"/>
 </g>
 <path d="M169 6Q171 33 191 36Q171 38 169 65Q166 38 147 36Q166 33 169 6Z" fill="white"/>
</g>
"""
