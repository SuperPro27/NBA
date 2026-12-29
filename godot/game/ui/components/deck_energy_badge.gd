extends RefCounted


static func make_badge(type: String, diameter: float) -> Control:
	var badge := Badge.new()
	badge.energy_type = type
	badge.custom_minimum_size = Vector2.ONE * diameter
	badge.size = badge.custom_minimum_size
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return badge


class Badge extends Control:
	const COLORS := {
		"grass": Color("#477255"), "fire": Color("#a64833"),
		"water": Color("#376e9e"), "lightning": Color("#94701b"),
		"psychic": Color("#745099"), "fighting": Color("#975928"),
		"darkness": Color("#465463"), "metal": Color("#60717a"),
		"dragon": Color("#987622"), "colorless": Color("#787d8c"),
	}
	# COLORS remains the source for the deck case. The bead itself catches
	# more light, with a brighter hue at the base under the dark inlay.
	const GLASS := {
		"grass": ["#00864b", "#48d36b"], "fire": ["#cf1723", "#ff4442"],
		"water": ["#0078d3", "#02c9fa"], "lightning": ["#e7a900", "#ffe413"],
		"psychic": ["#6d378d", "#d77bc1"], "fighting": ["#b05612", "#fa9836"],
		"darkness": ["#055475", "#36a5b9"], "metal": ["#90918a", "#e8e8dd"],
		"dragon": ["#906322", "#eab841"], "colorless": ["#b8bcd1", "#f7f8ff"],
	}
	const SYMBOLS := {
		"grass": "M29 91C17 46 52 30 105 23C101 74 82 105 39 99L31 108L23 100L50 74L74 72L56 68L78 47Q81 41 75 44L54 62L51 45L48 68Z",
		"fire": "M63 116C24 115 11 83 24 53Q27 66 40 70C30 42 70 40 62 11Q92 27 86 61Q99 56 101 42C121 82 99 115 63 116Z M65 108Q88 105 84 84Q77 90 73 88Q77 73 63 65Q66 74 54 82Q46 89 43 81Q39 104 65 108Z",
		"water": "M64 13C55 36 25 56 25 80A39 35 0 0 0 103 80C103 57 74 37 64 13Z M40 78Q48 94 64 93Q70 95 64 101Q42 103 36 82Q35 76 40 78Z",
		"lightning": "M78 10L23 76L62 68L48 119L106 47L67 55Z",
		"psychic": "M106 53A44 44 0 1 0 106 76L94 72A32 32 0 1 1 94 56Z M64 45A19 19 0 1 0 64 83A19 19 0 1 0 64 45Z M108 55A9 9 0 1 0 108 73A9 9 0 1 0 108 55Z",
		"fighting": "M18 63L31 32L45 25L43 52L50 52L52 22L67 19L67 52L74 53L74 22L88 29L88 54L95 55L95 33L108 41L108 67L41 60L41 69L76 74L75 86L48 87L54 105L30 104Z M108 75L82 106H64L60 95L82 94L85 74Z",
		"darkness": "M92 23C146 57 104 126 48 110C5 98 5 45 35 24C8 85 122 85 92 23Z",
		"metal": "M35 22H93L115 64L93 106H35L13 64Z M64 43A21 21 0 1 0 64 85A21 21 0 1 0 64 43Z",
		"dragon": "M26 20L80 35L109 75L80 109L29 101L72 79L54 62L13 68L41 47Z M56 39L74 44L66 51Z",
		"colorless": "M64 10L76 43L110 37L88 64L110 91L76 85L64 118L52 85L18 91L40 64L18 37L52 43Z",
	}
	const ORB := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128">
<defs>
 <linearGradient id="body" x2=".18" y2="1">
  <stop stop-color="{top}"/><stop offset=".42" stop-color="{top}"/>
  <stop offset=".79" stop-color="{base}"/><stop offset="1" stop-color="{base}"/>
 </linearGradient>
 <radialGradient id="edge">
  <stop offset=".7" stop-color="{base}" stop-opacity="0"/>
  <stop offset=".94" stop-color="{base}" stop-opacity=".48"/>
  <stop offset="1" stop-color="#fff" stop-opacity=".34"/>
 </radialGradient>
 <radialGradient id="rim" cx=".46" cy=".34" r=".66">
  <stop offset=".71" stop-color="{base}" stop-opacity="0"/>
  <stop offset=".9" stop-color="{base}" stop-opacity=".12"/>
  <stop offset=".98" stop-color="#fff" stop-opacity=".36"/>
  <stop offset="1" stop-color="#fff" stop-opacity=".12"/>
 </radialGradient>
 <radialGradient id="shine" cx=".278" cy=".195" r=".43">
  <stop stop-color="#fff" stop-opacity=".96"/>
  <stop offset=".10" stop-color="#fff" stop-opacity=".85"/>
  <stop offset=".26" stop-color="#fff9e9" stop-opacity=".54"/>
  <stop offset=".62" stop-color="#fff4de" stop-opacity=".16"/>
  <stop offset="1" stop-color="#fff" stop-opacity="0"/>
 </radialGradient>
 <radialGradient id="bounce" cx=".50" cy="-.78" r="1.51">
  <stop offset=".83" stop-color="#fff" stop-opacity="0"/>
  <stop offset=".92" stop-color="#fff" stop-opacity=".15"/>
  <stop offset="1" stop-color="#fff" stop-opacity="0"/>
 </radialGradient>
 <linearGradient id="ink" x2=".32" y2="1">
  <stop stop-color="#171018"/><stop offset=".5" stop-color="#08050c"/>
  <stop offset="1" stop-color="#150e18"/>
 </linearGradient>
</defs>
<circle cx="64" cy="64" r="63" fill="url(#body)"/>
<circle cx="64" cy="64" r="63" fill="url(#edge)"/>
<circle cx="64" cy="64" r="63" fill="url(#rim)"/>
<path d="{symbol}" fill="url(#ink)" fill-rule="evenodd"/>
<circle cx="64" cy="64" r="63" fill="url(#bounce)"/>
<circle cx="64" cy="64" r="63" fill="url(#shine)"/>
</svg>"""

	static var _beads: Dictionary[String, Texture2D] = {}
	var energy_type: String:
		set(value):
			energy_type = value
			queue_redraw()


	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		resized.connect(queue_redraw)


	func _draw() -> void:
		var diameter := minf(size.x, size.y)
		if diameter <= 0.0:
			return
		var key := energy_type if COLORS.has(energy_type) else "metal"
		if not _beads.has(key):
			var colors: Array = GLASS[key]
			var svg := ORB.format({"top": colors[0], "base": colors[1], "symbol": SYMBOLS[key]})
			var image := Image.new()
			if image.load_svg_from_string(svg, 1.5) != OK:
				push_error("Could not rasterize energy badge " + key)
				return
			image.fix_alpha_edges()
			image.generate_mipmaps()
			_beads[key] = ImageTexture.create_from_image(image)
		var extent := Vector2.ONE * diameter
		draw_texture_rect(_beads[key], Rect2((size - extent) * 0.5, extent), false)
