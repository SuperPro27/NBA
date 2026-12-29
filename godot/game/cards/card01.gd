@tool
extends RefCounted

const DIR := "res://assets/cards/illustrations/card01/"
const SHADER := preload("res://game/cards/card01.gdshader")
enum Part { NONE, ROOM, DRAPES, PEOPLE, OUTFIT, GAZE, ARMS, HAIR, FRAME, GLASS, EARRINGS, COUNTER, ROSE, FORELOCK }
const FRAME_DEPTH := 0.036
const GLASS_DEPTH := 0.029


static func _add_gaze_layers(card: Dictionary, defaults: Dictionary) -> void:
	if card.get("gaze_added", false):
		for layer in card.layers:
			if layer.get("window_part") == Part.GAZE and layer.name == "双人 · 眼神":
				layer.name = "双人 · 闭眼微笑"
		return
	var layers: Array = card.layers
	for layer in layers:
		if layer.get("window_part") == Part.GAZE:
			layer.path = DIR + "front.jpg"
			layer.name = "双人 · 闭眼微笑"
		elif layer.get("window_part") == Part.OUTFIT and layer.name == "蕾丝 · 丝光":
			layer.name = "深蓝蕾丝 · 冷光"
	var arm_index := layers.find_custom(func(layer): return layer.get("window_part") == Part.ARMS)
	var fx := defaults.duplicate(true)
	fx.angle_reveal = {"enabled": true, "start_deg": 0.0, "end_deg": 18.0, "invert": true}
	layers.insert(arm_index if arm_index >= 0 else layers.size(), {
			"name": "酒红蕾丝 · 玫瑰金", "path": DIR + "slipped.png", "window_part": Part.ROSE,
			"z_depth": 0.0, "padded_125": false, "visible": true, "effects": fx})
	layers.append({"name": "脸侧长发", "path": DIR + "forelock.svg", "window_part": Part.FORELOCK,
			"z_depth": 0.005, "padded_125": false, "visible": true, "effects": defaults.duplicate(true)})
	card.gaze_added = true


static func prepare(pack: Dictionary, defaults: Dictionary) -> void:
	var earrings := {"name": "耳坠 · 星芒与银环", "path": DIR + "front.jpg", "window_part": Part.EARRINGS,
			"z_depth": 0.004, "padded_125": false, "visible": true, "effects": defaults.duplicate(true)}
	var counter := {"name": "台面 · 镜面反光", "path": DIR + "front.jpg", "window_part": Part.COUNTER,
			"z_depth": 0.022, "padded_125": false, "visible": true, "effects": defaults.duplicate(true)}
	for card in pack.cards:
		if card is Dictionary and card.has("window_film"):
			# Keep the original part IDs and editor adjustments of saved Card01 cards.
			if not card.get("earrings_added", false):
				if not card.layers.any(func(layer): return layer.get("window_part") == Part.EARRINGS):
					card.layers.append(earrings)
				card.earrings_added = true
			if not card.get("counter_added", false):
				for layer in card.layers:
					var part := int(layer.get("window_part", 0))
					if part in [Part.FRAME, Part.GLASS] and is_zero_approx(layer.get("z_depth", 0.0)):
						layer.z_depth = FRAME_DEPTH if part == Part.FRAME else GLASS_DEPTH
				if not card.layers.any(func(layer): return layer.get("window_part") == Part.COUNTER):
					card.layers.append(counter)
				card.counter_added = true
			_add_gaze_layers(card, defaults)
			return
	if pack.get("card01_added", false):
		return
	var layers := []
	for spec in [
		[Part.ROOM, "灯光 · 背景闪膜", "background.png", -0.072],
		[Part.DRAPES, "窗帘", "background.png", -0.046],
		[Part.PEOPLE, "双人 · 白衣", "front.jpg", 0.0],
		[Part.OUTFIT, "深蓝蕾丝 · 冷光", "slipped.png", 0.0],
		[Part.GAZE, "双人 · 闭眼微笑", "front.jpg", 0.0],
		[Part.ARMS, "手臂", "front.jpg", 0.0],
		[Part.HAIR, "发束", "front.jpg", 0.003],
		[Part.FRAME, "窗框 · 烤漆金属", "front.jpg", FRAME_DEPTH],
		[Part.GLASS, "玻璃 · 倒影与闪膜", "front.jpg", GLASS_DEPTH],
	]:
		var fx := defaults.duplicate(true)
		if spec[0] in [Part.OUTFIT, Part.GAZE]:
			fx.angle_reveal = {"enabled": true, "start_deg": 0.0, "end_deg": 18.0, "invert": true}
		layers.append({"name": spec[1], "path": DIR + spec[2], "window_part": spec[0],
				"z_depth": spec[3], "padded_125": false, "visible": true, "effects": fx})
	layers.append(earrings)
	layers.append(counter)
	pack.cards.append({
		"earrings_added": true, "counter_added": true,
		"title": "Card01", "rarity": 3, "window_film": 1.0, "depth_multiplier": 1.0,
		"window": [0, 0, 1, 1], "face_path": DIR + "front.jpg", "face_visible": false,
		"face_name": "原图对照", "back_path": "res://assets/cards/backs/openpack.jpg",
		"face_effects": defaults, "layers": layers,
	})
	_add_gaze_layers(pack.cards.back(), defaults)
	pack.card01_added = true


static func bind_part(mat: ShaderMaterial, part: int, card: Dictionary) -> void:
	mat.set_shader_parameter("cinema_part", part)
	mat.set_shader_parameter("window_film", card.window_film)
	var matte := {Part.PEOPLE: "people", Part.OUTFIT: "outfit", Part.GAZE: "smile", Part.ROSE: "rose",
		Part.ARMS: "arms", Part.HAIR: "hair", Part.GLASS: "silhouette", Part.EARRINGS: "earrings"}
	if matte.has(part):
		mat.set_shader_parameter("window_matte", load(DIR + matte[part] + ".svg"))
	if part in [Part.PEOPLE, Part.GAZE]:
		mat.set_shader_parameter("hair_underpaint", load(DIR + "hair_underpaint.svg"))
	if part == Part.GAZE:
		mat.set_shader_parameter("smile_art", load(DIR + "slipped.png"))
	if part == Part.PEOPLE:
		mat.set_shader_parameter("arm_underpaint", load(DIR + "arm_fill.svg"))
	if part == Part.FORELOCK:
		mat.set_shader_parameter("forelock_texture", load(DIR + "forelock.svg"))
	if part in [Part.PEOPLE, Part.ARMS]:
		mat.set_shader_parameter("jewel_fill", load(DIR + "earrings_fill.svg"))
	if part in [Part.FRAME, Part.GLASS]:
		mat.set_shader_parameter("opening_matte", load(DIR + "window_opening.svg"))
	# Occlude the glass reflection with the counter, then the metal lip.
	if part in [Part.GLASS, Part.COUNTER, Part.FRAME]:
		mat.set_meta("case_priority", {Part.GLASS: 120, Part.COUNTER: 121, Part.FRAME: 122}[part])


static func apply_zoom(mat: ShaderMaterial, zoom: float) -> void:
	if mat.has_meta("case_priority"):
		mat.render_priority = mat.get_meta("case_priority")
		zoom = 1.0
	mat.set_shader_parameter("art_zoom", zoom)


static func mesh(part: int, paper: Vector2) -> QuadMesh:
	var sheet := QuadMesh.new()
	sheet.size = paper
	if part == Part.COUNTER:
		sheet.subdivide_width = 31
		sheet.subdivide_depth = 7
	if part in [Part.ARMS, Part.HAIR, Part.PEOPLE, Part.OUTFIT, Part.ROSE, Part.DRAPES, Part.FORELOCK]:
		sheet.subdivide_width = 191 if part in [Part.ARMS, Part.HAIR] else 95
		sheet.subdivide_depth = 239 if part in [Part.ARMS, Part.HAIR] else 119
	return sheet


static func print_material() -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.albedo_texture = preload("res://assets/cards/frames/card01_all_star.svg")
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ink.render_priority = Material.RENDER_PRIORITY_MAX
	return ink
