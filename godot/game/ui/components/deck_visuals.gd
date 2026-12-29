extends RefCounted
## Decorative layers only. The card art remains a regular TextureRect using the catalog.
const Controls := preload("res://game/ui/components/pack_controls.gd")
const INK := Color("#4a5973")


static func light(control: Control) -> bool:
	return control.get_theme_stylebox(&"normal", &"Button") is StyleBoxFlat


static func draw_box(face: TextureRect, tint: Color) -> void:
	var box := face.get_node_or_null("DeckCase") as Control
	if box == null:
		box = Control.new()
		box.name = "DeckCase"
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.show_behind_parent = true
		box.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		face.add_child(box)
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.draw.connect(_case.bind(box))
	box.set_meta(&"tint", tint)
	box.queue_redraw()


# The display card stays at 180 x 252. The pocket, seam and floor shadow
# extend beyond that rectangle, without changing the layout or the hit area.
const CASE_ART := """<svg xmlns="http://www.w3.org/2000/svg" width="360" height="364">
<defs>
 <linearGradient id="cast" x2=".12" y1="1" y2="0">
  <stop stop-color="#405679" stop-opacity=".36"/>
  <stop offset=".55" stop-color="#526d97" stop-opacity=".17"/>
  <stop offset="1" stop-color="#6782a7" stop-opacity="0"/>
 </linearGradient>
 <radialGradient id="contact">
  <stop stop-color="#293d61" stop-opacity=".38"/>
  <stop offset="1" stop-color="#30476c" stop-opacity="0"/>
 </radialGradient>
 <linearGradient id="shell" x2=".5" y2="1">
  <stop stop-color="#f2f8ff"/><stop offset=".8" stop-color="#e3edf9"/>
  <stop offset="1" stop-color="#d7e4f4"/>
 </linearGradient>
 <linearGradient id="flank" x2=".92" y2=".28">
  <stop stop-color="#9dafcb"/><stop offset=".16" stop-color="#b2c4de"/>
  <stop offset="1" stop-color="#a2b6d5"/>
 </linearGradient>
 <linearGradient id="cap" x2="1" y2=".22">
  <stop stop-color="#{light}"/><stop offset=".09" stop-color="#{tint}"/>
  <stop offset=".86" stop-color="#{front}"/><stop offset="1" stop-color="#{fold}"/>
 </linearGradient>
 <linearGradient id="side" x2=".93" y2=".17">
  <stop stop-color="#{deep}"/><stop offset=".65" stop-color="#{shade}"/>
  <stop offset="1" stop-color="#{deep}"/>
 </linearGradient>
 <linearGradient id="rim" x2=".68" y2="1">
  <stop stop-color="#fff"/><stop offset=".65" stop-color="#e9ebf4"/><stop offset="1" stop-color="#c6cddb"/>
 </linearGradient>
 <linearGradient id="well" x2="0" y2="1">
  <stop stop-color="#a4a1b8"/><stop offset=".045" stop-color="#d7d4e7"/>
  <stop offset=".72" stop-color="#c8cce2"/><stop offset="1" stop-color="#c3cbe3"/>
 </linearGradient>
 <linearGradient id="metal" x2=".87" y2=".49">
  <stop stop-color="#8da2b9"/><stop offset=".36" stop-color="#fff"/>
  <stop offset=".57" stop-color="#a5b4cc"/><stop offset="1" stop-color="#e2efff"/>
 </linearGradient>
</defs>
<g transform="translate(130 193)">
 <ellipse cx="38" cy="145" rx="166" ry="20" fill="url(#contact)"/>
 <path d="M-117 154L-19 78L223 83L114 162Q109 165 101 164Z" fill="url(#cast)"/>
 <path d="M-114 154L-103 148L106 156L160 122L152 131L111 160Q108 163 102 162Z"
  fill="#415675" opacity=".18"/>
 <path d="M100 -36L157 -62V119Q157 124 152 128L107 157L100 143Z" fill="url(#flank)"/>
 <path d="M-108 -45H108V150Q108 158 100 158L-101 150Q-108 150 -108 143Z" fill="url(#shell)"/>
 <path d="M-107 69V143Q-107 149 -101 149L100 157" fill="none" stroke="white" stroke-opacity=".45" stroke-width="2"/>
 <path d="M108 -20V151Q108 156 103 157" fill="none" stroke="#fff" stroke-opacity=".30" stroke-width="2"/>
 <path d="M-108 -24L108 -17L157 -39V-13L108 10L-108 2Z" fill="#6b7b94"/>
 <path d="M108 -17L157 -39V-13L108 10Z" fill="#475b77"/>
 <path d="M-108 -10L108 -2L157 -24V-18L108 5L-108 -3Z" fill="#303f5a" opacity=".17"/>
 <path d="M-108 -9V-155Q-108 -161 -102 -163L-55 -182Q-51 -184 -43 -184L150 -176Q157 -176 157 -169V-23L108 -1Z"
  fill="#{top}"/>
 <path d="M107 -155L153 -175Q157 -174 157 -168V-23L107 0Z" fill="url(#side)"/>
 <path d="M-108 -9V-155Q-108 -162 -101 -162L101 -155Q108 -155 108 -148V0Z"
  fill="url(#cap)"/>
 <path d="M-107 -13V-155Q-107 -162 -100 -161L101 -154Q107 -154 107 -148V-2"
  stroke="#fff" stroke-opacity=".23" stroke-width="2" fill="none"/>
 <path d="M106 -153L151 -173" stroke="#fff" stroke-opacity=".14" stroke-width="2"/>
 <path d="M-107 -7L107 1" stroke="#e9faff" stroke-opacity=".26" stroke-width="1.5"/>
 <g transform="rotate(14 132 -11)">
  <ellipse cx="133" cy="-9" rx="18" ry="32" fill="#283751" opacity=".41"/>
  <ellipse cx="132" cy="-12" rx="17.5" ry="31" fill="url(#metal)"/>
  <ellipse cx="132" cy="-12" rx="14.5" ry="27.5" fill="#{deep}"/>
  <ellipse cx="132" cy="-11" rx="13.5" ry="25.4" fill="url(#cap)"/>
  <path d="M132 -32Q134 -16 143 -12Q134 -8 132 8Q130 -8 121 -12Q130 -16 132 -32Z" fill="#{ink}"/>
  <path d="M120 -22Q123 -35 131 -36" stroke="#fff" stroke-width="2" stroke-linecap="round"
   fill="none" stroke-opacity=".67"/>
 </g>
 <rect x="-96" y="-132" width="194" height="269" rx="9" fill="#475878" opacity=".14"/>
 <rect x="-97" y="-134" width="194" height="268" rx="8" fill="url(#rim)"/>
 <rect x="-91" y="-128" width="182" height="256" rx="4" fill="url(#well)"/>
 <path d="M-89 125V-123Q-89 -126 -85 -126H89" fill="none" stroke="#4a4669" stroke-opacity=".24" stroke-width="4"/>
 <path d="M-94 125V-125Q-94 -132 -87 -132H81" fill="none" stroke="#fff" stroke-opacity=".84" stroke-width="3"/>
</g>
</svg>"""


static func _case(box: Control) -> void:
	var tint: Color = box.get_meta(&"tint")
	var scale := minf(box.size.x / 180.0, box.size.y / 252.0)
	if scale <= 0.0:
		return
	var rect := Rect2(box.size * 0.5 - Vector2(130, 193) * scale, Vector2(360, 364) * scale)
	var texture := _illustration(CASE_ART, tint)
	if texture:
		box.draw_texture_rect(texture, rect, false)


static func banner(surface: Control, tint: Color, full_width := false) -> void:
	var paint := _banner.bind(surface, full_width)
	if not surface.draw.is_connected(paint):
		surface.draw.connect(paint)
	surface.set_meta(&"tint", tint)
	surface.queue_redraw()


static func _banner(surface: Control, full_width: bool) -> void:
	var tint: Color = surface.get_meta(&"tint")
	var width := surface.size.x
	var height := 624.0 if full_width else surface.size.y * 0.26
	if width < 1.0 or height < 1.0:
		return
	var bright := tint.lightened(0.55) if light(surface) else tint.darkened(0.40)
	var deep := tint.lightened(0.12) if light(surface) else tint.darkened(0.54)
	var radius := 30.0
	var rise := height * 0.32 if full_width else height * 0.46
	if full_width:
		surface.draw_polygon([Vector2.ZERO, Vector2(width, 0), Vector2(width, height - rise), Vector2(0, height)],
			[bright, deep, deep, bright])
		return
	var points := PackedVector2Array([Vector2(0, height)])
	var colors := PackedColorArray([bright])
	for side in [0, 1]:
		var center := Vector2(radius if side == 0 else width - radius, radius)
		for step in range(9):
			var angle: float = PI + PI * 0.5 * (side + step / 8.0)
			var point := center + Vector2.from_angle(angle) * radius
			points.append(point)
			colors.append(bright.lerp(deep, point.x / width))
	points.append(Vector2(width, height - rise))
	colors.append(deep)
	surface.draw_polygon(points, colors)



static func button_tile(button: Button, pale: bool, inset := false, radius := 32) -> void:
	if inset:
		button.set_meta(&"inset_radius", radius)
	Controls.circle(button, pale)
	for state in [&"normal", &"hover", &"focus", &"pressed", &"disabled"]:
		var box := button.get_theme_stylebox(state) as StyleBoxFlat
		box.set_corner_radius_all(radius)
		if inset and state != &"focus":
			box.shadow_size = 0
			box.bg_color = Color("#e7eff8") if pale else Color("#1a2a3d")
			if state == &"hover" or state == &"pressed":
				box.bg_color = box.bg_color.darkened(0.05)
			box.set_border_width_all(3)
			box.border_color = Color("#becfe3", 0.48)


static func attribute(button: Button) -> void:
	Controls.circle(button, light(button))
	var pressed := button.get_theme_stylebox(&"pressed") as StyleBoxFlat
	pressed.bg_color = INK if light(button) else Color("#25718b")
	button.add_theme_stylebox_override(&"hover_pressed", pressed)
	button.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	button.add_theme_color_override(&"font_hover_pressed_color", Color.WHITE)
	button.add_theme_color_override(&"font_disabled_color", Color("#8798ad"))


static func draw_plus(surface: Control, shorten := false) -> void:
	var midpoint := surface.size * 0.5
	if shorten:
		midpoint.y -= 35.0
	var arm := minf(50.0, surface.size.x * 0.145)
	var stroke := maxf(3.0, arm * 0.14)
	var ink := Color("#abc0d7") if light(surface) else Color("#6b829e")
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		surface.draw_line(midpoint - axis * arm, midpoint + axis * arm, ink, stroke, true)


static func back_arrow(button: Button) -> void:
	var ink := button.get_theme_color(&"font_color")
	var center := button.size * 0.5
	button.draw_set_transform(center, 0.0, Vector2.ONE * minf(center.x, center.y) / 68.0)
	button.draw_arc(Vector2(13, -9), 19.0, -PI * 0.5, PI * 0.5, 28, ink, 5.0, true)
	button.draw_line(Vector2(13, -28), Vector2(-4, -28), ink, 5.0, true)
	button.draw_line(Vector2(14, 10), Vector2(-31, 10), ink, 5.0, true)
	button.draw_polyline([Vector2(-11, -10), Vector2(-32, 10), Vector2(-11, 30)], ink, 5.0, true)
	button.draw_set_transform(Vector2.ZERO)


static func paint_swatch(sample: Panel, tint: Color, piece: int) -> void:
	var paint := _swatch.bind(sample, piece)
	if not sample.draw.is_connected(paint):
		sample.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		sample.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sample.draw.connect(paint)
	sample.set_meta(&"tint", tint)
	sample.queue_redraw()


# The rim and face share the same four style colors as the case. The
# sleeve and mat sit at a slight angle, like loose objects on the tray.
const ACCESSORY := """<svg xmlns="http://www.w3.org/2000/svg" width="224" height="224">
<defs>
 <linearGradient id="lacquer" x2=".86" y2=".87">
  <stop stop-color="#{shine}"/><stop offset=".27" stop-color="#{tint}"/>
  <stop offset=".55" stop-color="#{fold}"/><stop offset="1" stop-color="#{deep}"/>
 </linearGradient>
 <linearGradient id="trim" x2=".86" y2=".53">
  <stop stop-color="#{tint}"/><stop offset=".24" stop-color="#fff"/><stop offset=".52" stop-color="#{light}"/>
  <stop offset=".75" stop-color="#{shine}"/><stop offset="1" stop-color="#{shade}"/>
 </linearGradient>
 <linearGradient id="glint" x2=".9" y2=".6">
  <stop stop-color="#fff" stop-opacity="0"/><stop offset=".33" stop-color="#fff" stop-opacity=".28"/>
  <stop offset=".46" stop-color="#fff" stop-opacity="0"/><stop offset=".70" stop-color="#fff" stop-opacity="0"/>
  <stop offset=".8" stop-color="#fff" stop-opacity=".17"/><stop offset="1" stop-color="#fff" stop-opacity="0"/>
 </linearGradient>
</defs>
"""
const COIN := """
 <circle cx="119" cy="120" r="102" fill="#253956" opacity=".08"/>
 <circle cx="117" cy="118" r="99" fill="#253956" opacity=".16"/>
 <circle cx="112" cy="115" r="98" fill="#{ink}"/>
 <circle cx="112" cy="109" r="97" fill="url(#trim)" stroke="#{ink}" stroke-width="4"/>
 <circle cx="112" cy="109" r="85" fill="url(#lacquer)" stroke="#{ink}" stroke-width="5"/>
 <circle cx="112" cy="109" r="71" fill="none" stroke="url(#trim)" stroke-width="4"/>
 <circle cx="112" cy="109" r="64" fill="#{ink}" opacity=".53"/>
 <path d="M28 89Q44 31 102 23" stroke="#fff" opacity=".78" stroke-width="4" fill="none" stroke-linecap="round"/>
"""
const SLEEVE := """
<g transform="rotate(4 112 112)">
 <rect x="46" y="17" width="148" height="205" rx="9" fill="#273f5e" opacity=".10"/>
 <rect x="44" y="15" width="146" height="204" rx="9" fill="#273f5e" opacity=".18"/>
 <rect x="42" y="12" width="140" height="198" rx="7" fill="url(#lacquer)" stroke="#{deep}" stroke-width="4"/>
 <rect x="50" y="20" width="124" height="182" rx="5" fill="none" stroke="url(#trim)" stroke-width="4"/>
 <path d="M112 23L173 109L112 201L51 109Z" fill="#{shade}" stroke="#{shine}" stroke-width="3"/>
 <path d="M55 35H72M152 35H169M55 187H72M152 187H169" stroke="#{shine}" stroke-width="4"/>
 <circle cx="112" cy="109" r="52" fill="#{deep}"/>
"""
const MAT := """
<g transform="rotate(4 112 112)">
 <rect x="21" y="21" width="192" height="192" rx="19" fill="#273f5e" opacity=".10"/>
 <rect x="19" y="18" width="192" height="192" rx="18" fill="#273f5e" opacity=".18"/>
 <rect x="16" y="13" width="191" height="191" rx="17" fill="url(#lacquer)" stroke="#{deep}" stroke-width="4"/>
 <rect x="24" y="21" width="175" height="175" rx="10" fill="none" stroke="url(#trim)" stroke-width="4"/>
 <path d="M111 22L199 108L111 195L25 108Z" fill="#{fold}" stroke="#{shine}" stroke-width="3"/>
 <path d="M52 23L197 166M24 49L172 195M172 23L24 166M199 49L52 195" stroke="#{shine}" opacity=".49" stroke-width="3"/>
 <circle cx="112" cy="109" r="55" fill="#{deep}" stroke="url(#trim)" stroke-width="4"/>
"""
const BADGE := """
 <path d="M112 53Q121 99 156 109Q121 120 112 165Q103 120 68 109Q103 99 112 53Z"
  fill="url(#trim)" stroke="#{shine}" stroke-width="3"/>
 <path d="M112 55V109H71Q103 99 112 55Z" fill="#fff" opacity=".84"/>
 <path d="M112 109H153Q121 120 112 163Z" fill="#{tint}" opacity=".67"/>
"""


static func _swatch(sample: Panel, piece: int) -> void:
	var tint: Color = sample.get_meta(&"tint")
	var side := minf(sample.size.x * (1.28 if piece == 0 else 1.0), sample.size.y)
	if side <= 0.0:
		return
	var body: String = [SLEEVE, COIN, MAT][piece]
	var finish := '<circle cx="112" cy="109" r="94" fill="url(#glint)"/>'
	if piece != 1:
		var width := 136 if piece == 0 else 186
		finish = '<rect x="%d" y="16" width="%d" height="186" rx="9" fill="url(#glint)"/></g>' % [
			112 - (width >> 1), width]
	var texture := _illustration(ACCESSORY + body + BADGE + finish + "</svg>", tint)
	if texture:
		var extent := Vector2.ONE * side * 1.08
		sample.draw_texture_rect(texture, Rect2((sample.size - extent) * 0.5, extent), false)


# Reuse the small set of illustrations across all deck list entries. Mipmaps
# keep the lid seams and the metallic edges smooth on small phone previews.
static var _art: Dictionary[String, Texture2D] = {}


static func _illustration(source: String, tint: Color) -> Texture2D:
	var key := "%s:%s" % [source.hash(), tint.to_html(false)]
	if not _art.has(key):
		var svg := source.format({
			"tint": tint.to_html(false), "light": tint.lightened(0.16).to_html(false),
			"front": tint.darkened(0.05).to_html(false), "fold": tint.darkened(0.14).to_html(false),
			"top": tint.darkened(0.19).to_html(false), "shade": tint.darkened(0.29).to_html(false),
			"deep": tint.darkened(0.40).to_html(false), "ink": tint.darkened(0.82).to_html(false),
			"shine": tint.lightened(0.79).to_html(false),
		})
		var image := Image.new()
		if image.load_svg_from_string(svg, 1.5) != OK:
			push_error("Deck illustration could not be rasterized.")
			return null
		image.fix_alpha_edges()
		image.generate_mipmaps()
		_art[key] = ImageTexture.create_from_image(image)
	return _art[key]


static func selection(button: Button) -> void:
	var size := button.size
	if not button.button_pressed or size.x <= 0:
		return
	var border := INK if light(button) else Color("#96dcf3")
	var check := Vector2(size.x - 34, 32)
	var frame := StyleBoxFlat.new()
	frame.set_corner_radius_all(42)
	frame.draw_center = false
	frame.set_border_width_all(10)
	frame.border_color = border
	button.draw_style_box(frame, Rect2(Vector2.ZERO, size))
	button.draw_circle(check, 27, border, true, -1.0, true)
	button.draw_polyline([check + Vector2(-13, 1), check + Vector2(-3, 11), check + Vector2(13, -9)],
		Color.WHITE if light(button) else INK, 4.5, true)


static func spectrum(header: Control) -> void:
	var colors := [Color("#64b2ef"), Color("#40dfc1"), Color("#f2ee73"), Color("#ffbd80"), Color("#ed93bc")]
	var x := -header.position.x - header.get_parent_control().position.x
	var spacing := (header.size.x - x * 2.0) / float(colors.size() - 1)
	var y := header.size.y + 12.0
	for i in range(colors.size() - 1):
		header.draw_polygon([Vector2(x, y), Vector2(x + spacing, y), Vector2(x + spacing, y + 8), Vector2(x, y + 8)],
			[colors[i], colors[i + 1], colors[i + 1], colors[i]])
		x += spacing

static func counter(label: Label) -> void:
	var margin := StyleBoxEmpty.new()
	margin.content_margin_left = 60.0
	label.add_theme_stylebox_override(&"normal", margin)
	label.draw.connect(_counter_icon.bind(label))


static func _counter_icon(label: Label) -> void:
	var ink := label.get_theme_color(&"font_color")
	label.draw_set_transform(Vector2(24.0, label.size.y * 0.5))
	label.draw_polyline([Vector2(-15, 14), Vector2(-21, 14), Vector2(-21, -22),
		Vector2(9, -22), Vector2(9, -17)], ink, 3.0, true)
	label.draw_rect(Rect2(-12, -13, 30, 36), ink, false, 3.0, true)
	label.draw_rect(Rect2(-6, -6, 18, 13), ink, false, 2.0, true)
	label.draw_set_transform(Vector2.ZERO)

static func sheet(light_mode: bool) -> StyleBoxFlat:
	var panel := StyleBoxFlat.new()
	panel.set_corner_radius_all(54)
	panel.corner_detail = 14
	panel.bg_color = Color("#edf4fc", 0.985) if light_mode else Color("#253647", 0.985)
	panel.set_content_margin_all(32.0)
	panel.shadow_size = 38
	panel.shadow_offset = Vector2(5.0, 15.0)
	panel.shadow_color = Color("#253856", 0.28) if light_mode else Color(Color.BLACK, 0.36)
	return panel


static func menu_entry(option: Button, create: bool) -> void:
	var pale := light(option)
	if not create:
		option.alignment = HORIZONTAL_ALIGNMENT_CENTER
		attribute(option)
		return
	option.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for state in [&"normal", &"hover", &"focus", &"pressed"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(32)
		box.content_margin_left = 28.0
		box.content_margin_right = 104.0
		box.bg_color = Color(INK if pale else Color.WHITE, 0.0 if state == &"normal" else 0.10)
		if state == &"focus":
			box.draw_center = false
			box.set_border_width_all(3)
			box.border_color = Color("#6ea9cc")
		option.add_theme_stylebox_override(state, box)
	var draw_icon := _menu_glyph.bind(option)
	if not option.draw.is_connected(draw_icon):
		option.draw.connect(draw_icon)


static func _menu_glyph(button: Button) -> void:
	var ink := button.get_theme_color(&"font_color")
	button.draw_set_transform(Vector2(button.size.x - 54.0, button.size.y * 0.5))
	match button.get_index():
		0:
			button.draw_rect(Rect2(-23, -18, 40, 43), ink, false, 3.0, true)
			button.draw_polyline([Vector2(-23, -18), Vector2(-12, -26), Vector2(26, -26),
				Vector2(26, 18), Vector2(17, 25)], ink, 3, true)
			button.draw_line(Vector2(17, -18), Vector2(26, -26), ink, 3, true)
			button.draw_line(Vector2(-13, 4), Vector2(8, 4), ink, 3, true)
			button.draw_line(Vector2(-3, -7), Vector2(-3, 15), ink, 3, true)
		1:
			button.draw_rect(Rect2(-20, -22, 40, 45), ink, false, 3.0, true)
			button.draw_rect(Rect2(-12, -14, 24, 15), ink, false, 3.0, true)
			button.draw_line(Vector2(-12, 10), Vector2(12, 10), ink, 3.0, true)
		_:
			button.draw_rect(Rect2(-24, -25, 36, 43), ink, false, 3.0, true)
			button.draw_polyline([Vector2(13, -15), Vector2(23, -15), Vector2(23, 26),
				Vector2(-12, 26), Vector2(-12, 18)], ink, 3.0, true)
	button.draw_set_transform(Vector2.ZERO)
