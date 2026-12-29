@tool
extends RefCounted

const DIR := "res://assets/cards/illustrations/card03/"
# These roles match the card03 shader. Layer order can change without changing roles.
enum Part { NONE, CINEMA, PEOPLE, LACE, TOP, SMILE, CURL, HANDS }
const BACK_Z := -0.148
const ARM_Z := 0.092
const ARM_NAME := "前臂、双手与电影票"
const TILT_LIMIT := Vector2(30.0, 14.0)


static func upgrade(card: Dictionary) -> void:
	var revision := int(card.get("cinema_revision", 1))
	if revision >= 3:
		return
	# Keep custom layers and hand-tuned values in existing local packs.
	for layer in card.get("layers", []):
		if layer.get("cinema_part") in [Part.TOP, Part.SMILE]:
			var reveal: Dictionary = layer.get("effects", {}).get("angle_reveal", {})
			if reveal.get("start_deg") == 7.0 and reveal.get("end_deg") == 16.0:
				reveal["start_deg"] = 0.0
				reveal["end_deg"] = 18.0
		if revision >= 2:
			continue
		match int(layer.get("cinema_part", 0)):
			Part.CINEMA:
				if is_equal_approx(layer.get("z_depth", 0.0), -0.052):
					layer["z_depth"] = BACK_Z
			Part.HANDS:
				if is_equal_approx(layer.get("z_depth", 0.0), 0.026):
					layer["z_depth"] = ARM_Z
				if layer.get("name") == "双手与电影票":
					layer["name"] = ARM_NAME
			Part.LACE:
				if layer.get("path") == DIR + "alternate.png":
					layer["path"] = DIR + "slipped.png"
	card["cinema_revision"] = 3


static func prepare(pack: Dictionary, fallback: int, defaults: Dictionary) -> int:
	var cards: Array = pack["cards"]
	for i in cards.size():
		if cards[i].has("cinema_neon"):
			upgrade(cards[i])
			return i
	if pack.get("card03_added", false):
		return fallback
	var layers := []
	for spec in [
		[Part.CINEMA, "影院 · 霓虹闪膜", "cinema.png", BACK_Z],
		[Part.PEOPLE, "双人 · 发梢", "front.jpg", 0.0],
		[Part.LACE, "蕾丝 · 丝光", "slipped.png", 0.0],
		[Part.TOP, "白衣 · 倾斜隐藏", "front.jpg", 0.0],
		[Part.SMILE, "微笑 · 倾斜显现", "alternate.png", 0.0],
		[Part.CURL, "前片刘海", "front.jpg", 0.018],
		[Part.HANDS, ARM_NAME, "front.jpg", ARM_Z],
	]:
		var effects := defaults.duplicate(true)
		if spec[0] == Part.TOP or spec[0] == Part.SMILE:
			effects["angle_reveal"] = {"enabled": true, "start_deg": 0.0, "end_deg": 18.0,
				"invert": spec[0] == Part.SMILE}
		layers.append({"name": spec[1], "path": DIR + spec[2], "cinema_part": spec[0],
			"z_depth": spec[3], "padded_125": spec[0] == Part.CINEMA,
			"visible": true, "effects": effects})
	cards.append({
		"title": "Card03 · 霓虹影院", "rarity": 3, "cinema_neon": 0.85, "cinema_wind": 1.0,
		"cinema_revision": 3, "cinema_silk": 0.85, "window": [0, 0, 1, 1], "depth_multiplier": 1.0,
		"face_path": DIR + "front.jpg", "face_visible": false, "face_name": "原图对照",
		"back_path": "res://assets/cards/backs/openpack.jpg", "face_effects": defaults,
		"layers": layers,
	})
	pack["card03_added"] = true
	return cards.size() - 1


# The editor plugin may start before Godot finishes the very first texture import.
static func art(file: String) -> Texture2D:
	var path := file if file.begins_with("res://") else DIR + file
	if ResourceLoader.exists(path, "Texture2D"):
		return load(path)
	return ImageTexture.create_from_image(Image.load_from_file(path))


static func bind_part(mat: ShaderMaterial, part: int) -> void:
	mat.set_shader_parameter("cinema_part", part)
	if part == Part.CINEMA:
		return
	var matte: String = {
		Part.PEOPLE: "people", Part.LACE: "torso", Part.TOP: "torso",
		Part.SMILE: "expression", Part.CURL: "foreground", Part.HANDS: "arms",
	}[part]
	mat.set_shader_parameter("cinema_matte", art(matte + ".svg"))
	if part == Part.PEOPLE or part == Part.TOP:
		mat.set_shader_parameter("cinema_fill", art("underpaint.png"))
		mat.set_shader_parameter("cinema_occlusion", art("arms.svg"))
		if part == Part.PEOPLE:
			mat.set_shader_parameter("cinema_fringe_fill", art("fringe_underpaint.svg"))
	elif part == Part.SMILE:
		mat.set_shader_parameter("cinema_fill", art("front.jpg"))
	elif part == Part.LACE:
		mat.set_shader_parameter("cinema_occlusion", art("underpaint.png"))


static func print_material() -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.albedo_texture = art("res://assets/cards/frames/card03_all_star.svg")
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ink.render_priority = Material.RENDER_PRIORITY_MAX
	return ink


static func flexible_paper(paper: Vector2) -> QuadMesh:
	var grid := QuadMesh.new()
	grid.size = paper
	grid.subdivide_width = 95
	grid.subdivide_depth = 119
	return grid
