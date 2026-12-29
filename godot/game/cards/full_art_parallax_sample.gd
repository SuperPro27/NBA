extends RefCounted

const DepthViewport := preload("res://game/cards/card_depth_viewport.gd")
const ArtworkWindows := preload("res://game/cards/poke_holo_windows.gd")
const DIRECTORY := "res://assets/cards/illustrations/full_art_parallax_v2"
const MORPEKO := "SWSHP SWSH012"
const MORPEKO_FACE := "res://assets/cards/illustrations/m0_poke_holo/swshp_swsh012.png"
const MORPEKO_LAYERS := "res://assets/cards/illustrations/m0_poke_holo_parallax/"
const FOIL := "res://assets/cards/shared/m0_poke_holo/"
const PAINT_WINDOW := Rect2(0.028, 0.025, 0.944, 0.947)
const PADDED_LAYER := Rect2(-0.125, -0.125, 1.25, 1.25)
const CARD_NAMES: Dictionary[String, String] = {
	"SM10 33": "Squirtle",
	"SM115 7": "Charmander",
	"SM35 1": "Bulbasaur",
	"SWSH12 127": "Togedemaru",
	"SWSH12 85": "Dedenne",
	"SWSH12 116": "Morpeko",
	"PGO 24": "Articuno",
	"PGO 29": "Zapdos",
	"PGO 12": "Moltres",
	"SWSHP SWSH012": "Morpeko",
	"SWSH45 60": "Professor's Research",
	"SWSHP SWSH127": "Eevee",
	"SWSH4 9": "Celebi",
	"SWSH4 50": "Raikou",
	"SWSH4 82": "Zacian",
	"PGO 11": "Radiant Charizard",
	"SWSH12 59": "Radiant Alakazam",
	"SWSH12 120": "Radiant Jirachi",
	"SWSH11TG TG03": "Charizard",
	"SWSH11TG TG05": "Pikachu",
	"SWSH12TG TG02": "Milotic",
	"SWSH7 110": "Rayquaza V",
	"SWSH12 138": "Lugia V",
	"PGO 49": "Dragonite V",
	"SWSH8 250": "Mew V",
	"SWSH3 183": "Scizor V",
	"SWSH12 176": "Unown V",
	"SWSHP SWSH179": "Flareon V",
	"SWSHP SWSH181": "Vaporeon V",
	"SWSHP SWSH183": "Jolteon V",
	"SWSH7 29": "Gyarados VMAX",
	"SWSH45 51": "Ditto VMAX",
	"SWSH9 29": "Kingler VMAX",
	"SWSH8 270": "Espeon VMAX",
	"SWSH8 271": "Gengar VMAX",
	"SWSH7 215": "Umbreon VMAX",
	"PGO 31": "Mewtwo VSTAR",
	"SWSHP SWSH214": "Lucario VSTAR",
	"SWSH9 18": "Charizard VSTAR",
	"SWSH6 196": "Peonia",
	"SWSH9 167": "Barry",
	"SWSH1 200": "Marnie",
	"SWSH4 188": "Pikachu VMAX",
	"SWSH12 197": "Alolan Vulpix VSTAR",
	"SWSH10 204": "Irida",
	"SWSH2 209": "Twin Energy",
	"SWSH9 186": "Ultra Ball",
	"SWSH10 213": "Path to the Peak",
	"SWSH9TG TG16": "Mimikyu V",
	"SWSH9TG TG18": "Single Strike Urshifu V",
	"SWSH11TG TG16": "Pikachu V",
	"SWSH45SV SV093": "Minccino",
	"SWSH45SV SV094": "Cinccino",
	"SWSH45SV SV110": "Lapras V",
	"OGS-021": "Lux",
}
const SOURCE_SIZE := Vector2i(734, 1024)
const INK_REGIONS: Array[Rect2i] = [
	Rect2i(137, 37, 201, 50), Rect2i(562, 46, 78, 43),
	Rect2i(228, 635, 259, 44), Rect2i(629, 635, 56, 43),
	Rect2i(53, 684, 647, 57), Rect2i(42, 922, 654, 69),
]

static var _print_textures: Array[Texture2D] = []


class Artwork:
	var card_number := ""
	var face: Texture2D
	var window := Rect2()
	var layers: Array[Texture2D] = []
	var layout: Array[Rect2] = []
	var keepout := Rect2()
	var print_mask: Texture2D
	var cosmos := false
	var morpeko_print := false


static func directory_for(card_number: String) -> String:
	var card_name: String = CARD_NAMES.get(card_number, "")
	if card_name.is_empty():
		return ""
	var name_stem := card_name.to_lower().replace("'", "").replace(" ", "_")
	var number_stem := card_number.to_lower().replace(" ", "_").replace("-", "_")
	return DIRECTORY.path_join(name_stem + "_" + number_stem)


static func has_authored_layers(card_number: String) -> bool:
	var folder := directory_for(card_number)
	return not folder.is_empty() and ResourceLoader.exists(folder.path_join("background.png"), "Texture2D") \
		and ResourceLoader.exists(folder.path_join("subject.png"), "Texture2D")


# Registered plates keep the original sample window in both views.
static func has_print_aligned_plate(card_number: String) -> bool:
	return card_number in ["SWSHP SWSH183", "SWSHP SWSH179"] and has_authored_layers(card_number) \
		and ResourceLoader.exists(directory_for(card_number).path_join("registration.svg"), "Texture2D") \
		and ResourceLoader.exists(directory_for(card_number).path_join("print_mask.png"), "Texture2D")


static func select_artwork(card_number: String, art: Artwork) -> Artwork:
	if art.face == null:
		return null
	art.card_number = card_number
	var folder := directory_for(card_number)
	var background := _load_texture(folder.path_join("background.png")) if not folder.is_empty() else null
	var subject := _load_texture(folder.path_join("subject.png")) if background != null else null
	if subject != null:
		# Keep the separate balls of yarn when switching to the free-turn viewer.
		var yarn := art.layers[2] if card_number == "SWSHP SWSH179" and art.layers.size() > 2 else null
		art.layers = [background, subject]
		art.layout = [PADDED_LAYER, PADDED_LAYER]
		var foreground := yarn if yarn != null else _load_texture(folder.path_join("foreground.png"))
		if foreground != null:
			art.layers.append(foreground)
			art.layout.append(PADDED_LAYER)
		var print_mask := _load_texture(folder.path_join("print_mask.png"))
		if print_mask != null:
			if not has_print_aligned_plate(card_number) or not art.window.has_area():
				art.window = PAINT_WINDOW
			art.keepout = Rect2()
			art.print_mask = print_mask
	elif card_number == MORPEKO and art.layers.size() == 3:
		_select_morpeko_artwork(art, background)
	return null if art.layers.is_empty() else art


static func load_morpeko() -> Artwork:
	var art := Artwork.new()
	art.face = _load_texture(MORPEKO_FACE)
	art.window = ArtworkWindows.for_card(MORPEKO, 3, PAINT_WINDOW)
	art.cosmos = true
	for filename in ["background.png", "subject.png", "foreground.png"]:
		var layer := _load_texture(MORPEKO_LAYERS.path_join(filename))
		if layer == null:
			art.layers.clear()
			break
		art.layers.append(layer)
	return select_artwork(MORPEKO, art)


static func configure(viewport: DepthViewport, art: Artwork, depth: Vector3) -> void:
	viewport.configure(art.face, art.window, art.layers, art.layout, depth, art.keepout,
		art.print_mask, 0.16 if art.morpeko_print else 0.0)
	if art.morpeko_print:
		viewport.add_front_underprint(Color("#282f20"))
	if art.cosmos:
		viewport.set_cosmos_textures(_load_texture(FOIL + "cosmos_bottom.png"),
			_load_texture(FOIL + "cosmos_middle_trans.png"), _load_texture(FOIL + "cosmos_top_trans.png"))
		viewport.set_cosmos(true)


static func _select_morpeko_artwork(art: Artwork, background: Texture2D) -> void:
	if _print_textures.is_empty():
		_print_textures = _make_print_textures(art.face)
	art.face = _print_textures[0]
	art.print_mask = _print_textures[1]
	art.window = PAINT_WINDOW
	art.morpeko_print = true
	var background_rect := Rect2(-1.38, -1.45, 3.76, 4.02)
	if background == null:
		background = art.layers[0]
		background_rect = Rect2(-1.45, -0.40, 3.90, 1.80)
	# The vertical forest and the legacy landscape sprites use different crops.
	art.layers = [background, art.layers[1], art.layers[2]]
	art.layout = [background_rect, Rect2(-0.34, 0.056, 1.71, 0.77), Rect2(-0.57, 0.064, 2.11, 0.94)]


static func _make_print_textures(texture: Texture2D) -> Array[Texture2D]:
	var source := texture.get_image()
	if source.is_compressed():
		source.decompress()
	if source.get_size() != SOURCE_SIZE:
		source.resize(SOURCE_SIZE.x, SOURCE_SIZE.y, Image.INTERPOLATE_LANCZOS)
	# The mesh already cuts the rounded corners. Fill the source PNG's transparent rounded edge with paper color.
	var printed := Image.create_empty(SOURCE_SIZE.x, SOURCE_SIZE.y, false, source.get_format())
	var paper := source.get_pixel(60, 12)
	paper.a = 1.0
	printed.fill(paper)
	printed.blend_rect(source, Rect2i(Vector2i.ZERO, SOURCE_SIZE), Vector2i.ZERO)
	var coverage := Image.create_empty(SOURCE_SIZE.x, SOURCE_SIZE.y, false, Image.FORMAT_R8)
	var mask := Image.create_empty(SOURCE_SIZE.x, SOURCE_SIZE.y, false, Image.FORMAT_R8)
	mask.fill_rect(Rect2i(19, 43, 107, 35), Color.WHITE)
	mask.fill_rect(Rect2i(17, 878, 696, 37), Color.WHITE)
	for icon in [Vector3i(671, 63, 30), Vector3i(73, 655, 22), Vector3i(116, 655, 22), Vector3i(158, 655, 22)]:
		for y in range(-icon.z, icon.z + 1):
			for x in range(-icon.z, icon.z + 1):
				if x * x + y * y <= icon.z * icon.z:
					mask.set_pixel(icon.x + x, icon.y + y, Color.WHITE)
	for region in INK_REGIONS:
		for y in range(region.position.y, region.end.y):
			for x in range(region.position.x, region.end.x):
				var shade := source.get_pixel(x, y).get_luminance()
				coverage.set_pixel(x, y, Color(1.0 - smoothstep(0.14, 0.46, shade), 0, 0))
	for region in INK_REGIONS:
		var outlined := region.grow(1)
		for y in range(outlined.position.y, outlined.end.y):
			for x in range(outlined.position.x, outlined.end.x):
				var ink := coverage.get_pixel(x, y).r
				var neighbor := maxf(maxf(coverage.get_pixel(x - 1, y).r, coverage.get_pixel(x + 1, y).r),
					maxf(coverage.get_pixel(x, y - 1).r, coverage.get_pixel(x, y + 1).r))
				if mask.get_pixel(x, y).r < 0.5 and maxf(ink, neighbor * 0.85) > 0.58:
					mask.set_pixel(x, y, Color.WHITE)
					printed.set_pixel(x, y, Color("#242632").lerp(Color("#fff6db"), ink))
	return [ImageTexture.create_from_image(printed), ImageTexture.create_from_image(mask)]


static func _load_texture(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path, "Texture2D") else null
