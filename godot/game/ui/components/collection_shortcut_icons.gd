extends RefCounted
## Top-row symbols use the same 100-unit drawing area and the same recessed ink.

const PATHS := [
	"""<g transform="matrix(1 .055 0 1 0 -2.5)">
	<path d="M12 19 L21 10 Q23 8 27 8 H83 Q90 8 90 15 V77 Q90 82 85 82 H80" stroke-width="4.8"/>
	<rect x="12" y="17" width="68" height="74" rx="4" stroke-width="4.8"/>
	<rect x="26" y="31" width="40" height="46" rx="6" stroke-width="6.4"/>
	<rect x="35" y="41" width="22" height="13" rx="1" stroke-width="2.8"/></g>""",
	"""<g transform="matrix(1 .055 0 1 0 -2.5)">
	<path d="M81 62 L93 80 L81 94 L68 94 L81 83 Z" fill="url(#ink)" stroke="none"/>
	<rect x="15" y="9" width="66" height="81" rx="7" stroke-width="6.5"/>
	<rect x="28" y="27" width="40" height="46" rx="6" stroke-width="6.5"/>
	<rect x="37" y="37" width="22" height="13" rx="1" stroke-width="2.8"/>
	<g fill="url(#ink)" stroke="none"><circle cx="25" cy="20" r="2.6"/><circle cx="71" cy="20" r="2.6"/>
	<circle cx="25" cy="80" r="2.6"/><circle cx="71" cy="80" r="2.6"/></g></g>""",
	"""<path d="M17 17 L29 7 L85 12 V79 L74 90 L17 85 Z" stroke-width="6.5"/>
	<path d="M17 19 L72 24 L85 12 M72 24 L72 89 M17 51 L33 52 M56 54 L72 55 L85 44" stroke-width="4"/>
	<circle cx="44" cy="53" r="10" stroke-width="4.7"/>""",
	"""<rect x="11" y="49" width="36" height="42" rx="5.5" stroke-width="6.4"/>
	<rect x="19" y="57" width="20" height="13" rx="1" stroke-width="2.8"/>
	<circle cx="73" cy="28" r="18" stroke-width="5.8"/>
	<path d="M24 47 Q28 29 44 23 M80 48 Q80 72 60 78" stroke-width="5"/>
	<path fill="url(#ink)" stroke="none" d="M38 16 L50 20 L43 32 Z M58 69 L55 82 L68 85 Z"/>""",
]

var _textures: Array[Texture2D] = []
var _light := true


func icon(index: int, light: bool) -> Texture2D:
	if _textures.is_empty() or _light != light:
		_light = light
		_textures.clear()
		_textures.resize(PATHS.size())
	if _textures[index] == null:
		var source := """<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100">
		<defs><linearGradient id="ink" gradientUnits="userSpaceOnUse" x1="42" y1="5" x2="54" y2="91">
		<stop stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient></defs>
		<g stroke="url(#ink)" fill="none" stroke-linejoin="round">%s</g></svg>""" % [
			"#91a4bc" if light else "#eefbff", "#384358" if light else "#92a9c4", PATHS[index]]
		var image := Image.new()
		if image.load_svg_from_string(source, 2.0) == OK:
			_textures[index] = ImageTexture.create_from_image(image)
	return _textures[index]
