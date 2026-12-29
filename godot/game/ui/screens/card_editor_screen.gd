@tool
extends Control

const EDITOR_VIEWPORT := preload("res://game/cards/card_editor_viewport.gd")
const EXPERIMENT_FOIL := preload("res://game/cards/editor_experiment_foil.gd")
const WINDOW_CARD := preload("res://game/cards/card01.gd")
const CINEMA := preload("res://game/cards/card03.gd")
const GALLERY := preload("res://game/ui/screens/card_gallery.gd")
const FULL_ART_SAMPLE := preload("res://game/cards/full_art_parallax_sample.gd")

const RARITY_LABELS := ["普通", "稀有", "史诗", "传说"]
const BLEND_LABELS := ["正常 (Normal)", "叠加提亮 (Add)", "滤色 (Screen)", "正片叠底 (Multiply)"]
const DEFAULT_PACK_PATH := "user://card_editor_pack.json"
const EXPORT_DIR := "user://card_editor_exports"

@onready var _card_list: ItemList = %CardList
@onready var _rarity_opt: OptionButton = %RarityOpt
@onready var _frame_opt: OptionButton = %FrameOpt
@onready var _layer_rows: VBoxContainer = %LayerRows
@onready var _render_mode_opt: OptionButton = %RenderModeOpt
@onready var _auto_spin: CheckButton = %AutoSpinCheck
@onready var _zoom_slider: HSlider = %ZoomSlider
@onready var _checkerboard: TextureRect = %Checkerboard
@onready var _editor_view: TextureRect = %EditorCardView
@onready var _foil_preview = %FoilCardPreview
@onready var _inspector_box: VBoxContainer = %InspectorBox
@onready var _inspector_scroll: ScrollContainer = _inspector_box.get_parent()
@onready var _inspector_width := _inspector_scroll.custom_minimum_size.x
@onready var _status_label: Label = %StatusLabel

var _viewport: EDITOR_VIEWPORT
var _experiment_foil: EXPERIMENT_FOIL
var _pack: Dictionary = {}
var _active_card_idx := 0
var _active_target := -1 # -1 = 卡面, >=0 = 图层索引
var _textures: Dictionary = {}
var _angles := Vector2(0.0, 0.0)
var _dragging := false
var _last_mouse := Vector2.ZERO
var _anim_time := 0.0
var _file_dialog: FileDialog
var _file_callback: Callable
var _effect_menu: PopupMenu
var _menu_fx_target: Dictionary
var _menu_layer_target: Dictionary
var _compose_expanded := false
var _text_viewports: Array[SubViewport] = []


func _ready() -> void:
	if not Engine.is_editor_hint() and get_tree().current_scene == self and DisplayServer.get_name() != "headless":
		get_window().size = Vector2i(1440, 880)
		get_window().title = "Prismwright · CCG 卡牌编辑器"

	_checkerboard.texture = _make_checkerboard_texture()

	_viewport = EDITOR_VIEWPORT.new()
	add_child(_viewport)
	_editor_view.texture = _viewport.get_texture()

	for r in RARITY_LABELS:
		_rarity_opt.add_item(r)
	_frame_opt.add_item("原样")
	_frame_opt.add_item("蓝银情报框")
	_render_mode_opt.add_item("真 3D 编辑器 (多层 + Prismwright 效果栈)")
	_render_mode_opt.add_item("宝可梦 19 种闪卡预设预览")

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	add_child(_file_dialog)
	_file_dialog.file_selected.connect(_on_file_picked)
	_file_dialog.dir_selected.connect(_on_dir_picked)

	_effect_menu = PopupMenu.new()
	add_child(_effect_menu)
	_effect_menu.id_pressed.connect(_on_effect_menu_selected)

	%AddCardBtn.pressed.connect(_add_new_card)
	%DelCardBtn.pressed.connect(_delete_active_card)
	%AddTextLayerBtn.pressed.connect(_add_text_layer)
	%AddLayerBtn.pressed.connect(_add_new_layer)
	%ToggleLayerVisBtn.pressed.connect(_toggle_active_visibility)
	%LayerUpBtn.pressed.connect(_move_layer.bind(-1))
	%LayerDownBtn.pressed.connect(_move_layer.bind(1))
	%DelLayerBtn.pressed.connect(_delete_active_layer)
	%SavePackBtn.pressed.connect(_save_pack)
	%LoadPackBtn.pressed.connect(_open_pack_dialog)
	%ImportParallaxBtn.pressed.connect(_import_parallax_dir_dialog)
	%FrontBtn.pressed.connect(func(): _set_angles(Vector2.ZERO))
	%BackBtn.pressed.connect(func(): _set_angles(Vector2(180.0, 0.0)))
	%ExportPngBtn.pressed.connect(_export_png)
	%ExportSeqBtn.pressed.connect(_export_turntable_sequence)

	_card_list.item_selected.connect(_select_card)
	_rarity_opt.item_selected.connect(_on_rarity_changed)
	_frame_opt.item_selected.connect(_on_frame_changed)
	_render_mode_opt.item_selected.connect(_on_render_mode_changed)
	_zoom_slider.value_changed.connect(func(_v): _fit_viewport())
	_editor_view.gui_input.connect(_on_canvas_input)
	_editor_view.resized.connect(_fit_viewport)
	resized.connect(_fit_experiment_inspector)

	_init_default_pack()
	var initial_card := _prepare_flareon_experiment()
	if _pack.get("name") == "CCG 默认编辑器系列":
		initial_card = CINEMA.prepare(_pack, initial_card, _default_effects(false, false))
		WINDOW_CARD.prepare(_pack, _default_effects(false, false))
	_refresh_card_list()
	_select_card(initial_card)
	_fit_viewport.call_deferred()


func _process(delta: float) -> void:
	if _render_mode_opt.selected != 0:
		return
	var card := _current_card()
	if card.is_empty():
		return
	_anim_time += delta
	var idle_spin := _auto_spin.button_pressed and not _dragging
	if idle_spin:
		_angles.x = sin(_anim_time * 0.9) * 18.0
		_angles.y = cos(_anim_time * 0.7) * 9.0
	_viewport.update_pose(_angles, float(card.get("depth_multiplier", 1.8)), _anim_time, delta, idle_spin)
	if _experiment_foil != null:
		_experiment_foil.update_pose(_angles)


func _prepare_flareon_experiment() -> int:
	var cards: Array = _pack["cards"]
	var source_path: String = _make_flareon_preset()["face_path"]
	var original: Dictionary = {}
	for card in cards:
		if not card is Dictionary:
			continue
		if card.get("flareon_experiment", false):
			return cards.find(card)
		if original.is_empty() and card.get("face_path") == source_path and not card.get("layers", []).is_empty():
			original = card
	# Only seed the default series once. Respect deletion and unrelated saved series.
	if original.is_empty() or _pack.get("flareon_experiment_added", false) or _pack.get("name") != "CCG 默认编辑器系列":
		return 0
	var experiment := original.duplicate(true)
	experiment["title"] = "Flareon V · 视差蒙版实验"
	experiment["flareon_experiment"] = true
	experiment["layer_gloss_weight"] = 0.12
	experiment["foil_mask_path"] = GALLERY.FOIL_DIRECTORY.path_join("swshp_swsh179_mask.webp")
	cards.append(experiment)
	_pack["flareon_experiment_added"] = true
	return cards.size() - 1


func _init_default_pack() -> void:
	if FileAccess.file_exists(DEFAULT_PACK_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFAULT_PACK_PATH))
		if parsed is Dictionary and parsed.has("cards") and parsed["cards"] is Array and not parsed["cards"].is_empty():
			_pack = parsed
			var updated := false
			for i in range(_pack["cards"].size()):
				var c = _pack["cards"][i]
				if c is Dictionary and bool(c.get("rarity_reveal", false)):
					var need_upgrade := str(c.get("face_path", "")).contains("morpeko")
					if not need_upgrade:
						var has_outfit := false
						for l in c.get("layers", []):
							if l is Dictionary and str(l.get("path", "")).contains("Mindscape_Sunbringer_Outfit"):
								has_outfit = true
								break
						need_upgrade = not has_outfit
					if need_upgrade:
						_pack["cards"][i] = _make_sunbringer_parallax_preset()
					updated = true
					break
			if not updated:
				_pack["cards"].append(_make_sunbringer_parallax_preset())
			return

	_pack = {
		"name": "CCG 默认编辑器系列",
		"cards": [
			_make_sunbringer_parallax_preset(),
			_make_flareon_preset(),
			_make_morpeko_preset(),
		],
	}


func _make_sunbringer_parallax_preset() -> Dictionary:
	var fx_face := _default_effects(false, true)
	fx_face["holo_grid"]["enabled"] = true
	fx_face["holo_grid"]["intensity"] = 0.45

	var fx_bg := _default_effects(true, false)
	fx_bg["gradient"]["intensity"] = 0.75

	var fx_outfit := _default_effects(false, true)
	fx_outfit["angle_reveal"] = {"enabled": false, "start_deg": 6.0, "end_deg": 22.0, "invert": false}

	var fx_fg := _default_effects(true, true)
	return {
		"title": "Sunbringer · 横版视差拆层 (Test)",
		"rarity": 3,
		"rarity_reveal": true,
		"foil_preset_idx": 9,
		"foil_strength": 0.85,
		"depth_multiplier": 2.6,
		"corner_radius": 0.027,
		"thickness": 0.014,
		"window": [0.0, 0.0, 1.0, 1.0],
		"face_path": "res://assets/cards/Test/Mindscape_Sunbringer_Full.webp",
		"back_path": "res://assets/cards/backs/openpack.jpg",
		"normal_path": "",
		"print_mask_path": "",
		"face_effects": fx_face,
		"layers": [
			{
				"name": "底衬 · 全息彩虹背景",
				"visible": true,
				"path": "res://assets/cards/illustrations/full_art_parallax_v2/morpeko_swshp_swsh012/background.png",
				"mask_path": "",
				"clip_parent_idx": -1,
				"padded_125": false,
				"z_depth": -0.050,
				"scale": 1.0,
				"offset_x": 0.0,
				"offset_y": 0.0,
				"opacity": 1.0,
				"blend_mode": 0,
				"contour": 0.0,
				"effects": fx_bg,
			},
			{
				"name": "差异服装层 · 外套/袖套 (Outfit)",
				"visible": true,
				"path": "res://assets/cards/Test/Mindscape_Sunbringer_Outfit.png",
				"mask_path": "",
				"clip_parent_idx": -1,
				"padded_125": false,
				"z_depth": 0.055,
				"scale": 1.0,
				"offset_x": 0.0,
				"offset_y": 0.0,
				"opacity": 1.0,
				"blend_mode": 0,
				"contour": 0.15,
				"effects": fx_outfit,
			},
			{
				"name": "前景遮挡物 (视差可移开)",
				"visible": true,
				"is_text": true,
				"text_content": "✦ SUNBRINGER ✦",
				"text_size": 52,
				"text_color": "#fff4d6",
				"text_outline": 10,
				"path": "",
				"mask_path": "",
				"clip_parent_idx": -1,
				"padded_125": false,
				"z_depth": 0.095,
				"scale": 0.88,
				"offset_x": 0.0,
				"offset_y": 0.04,
				"opacity": 0.96,
				"blend_mode": 0,
				"contour": 0.25,
				"effects": fx_fg,
			},
		],
	}


func _make_flareon_preset() -> Dictionary:
	return {
		"title": "Flareon V (SWSH179)",
		"rarity": 3,
		"foil_preset_idx": 9,
		"foil_strength": 0.75,
		"depth_multiplier": 2.2,
		"corner_radius": 0.027,
		"thickness": 0.014,
		"window": [0.04, 0.028, 0.919, 0.943],
		"face_path": "res://assets/cards/illustrations/m0_poke_holo/swshp_swsh179.png",
		"back_path": "res://assets/cards/backs/openpack.jpg",
		"normal_path": "",
		"print_mask_path": "res://assets/cards/illustrations/full_art_parallax_v2/flareon_v_swshp_swsh179/print_mask.png",
		"face_effects": _default_effects(false, true),
		"layers": [
			{
				"name": "背景 (Background)",
				"visible": true,
				"path": "res://assets/cards/illustrations/full_art_parallax_v2/flareon_v_swshp_swsh179/background.png",
				"mask_path": "",
				"padded_125": true,
				"z_depth": -0.08,
				"scale": 1.0,
				"offset_x": 0.0,
				"offset_y": 0.0,
				"opacity": 1.0,
				"blend_mode": 0,
				"contour": 0.0,
				"effects": _default_effects(true, false),
			},
			{
				"name": "主体 (Subject)",
				"visible": true,
				"path": "res://assets/cards/illustrations/full_art_parallax_v2/flareon_v_swshp_swsh179/subject.png",
				"mask_path": "",
				"padded_125": true,
				"z_depth": 0.055,
				"scale": 1.0,
				"offset_x": 0.0,
				"offset_y": 0.0,
				"opacity": 1.0,
				"blend_mode": 0,
				"contour": 0.18,
				"effects": _default_effects(false, true),
			},
		],
	}


func _make_morpeko_preset() -> Dictionary:
	return {
		"title": "Morpeko (SWSH012)",
		"rarity": 2,
		"foil_preset_idx": 3,
		"foil_strength": 0.90,
		"depth_multiplier": 1.8,
		"corner_radius": 0.027,
		"thickness": 0.014,
		"window": [0.028, 0.025, 0.944, 0.947],
		"face_path": "res://assets/cards/illustrations/m0_poke_holo/swshp_swsh012.png",
		"back_path": "res://assets/cards/backs/openpack.jpg",
		"normal_path": "",
		"print_mask_path": "",
		"face_effects": _default_effects(false, true),
		"layers": [
			{
				"name": "纵幅林地 (Background)",
				"visible": true,
				"path": "res://assets/cards/illustrations/full_art_parallax_v2/morpeko_swshp_swsh012/background.png",
				"mask_path": "",
				"padded_125": true,
				"z_depth": -0.09,
				"scale": 1.0,
				"offset_x": 0.0,
				"offset_y": 0.0,
				"opacity": 1.0,
				"blend_mode": 0,
				"contour": 0.0,
				"effects": _default_effects(true, false),
			},
		],
	}


func _default_effects(enable_grad: bool, enable_gloss: bool) -> Dictionary:
	return {
		"normal_strength": 0.65,
		"gradient": {
			"enabled": enable_grad,
			"mode": 0,
			"angle": 35.0,
			"scale": 2.4,
			"speed": 0.35,
			"intensity": 0.45,
			"stops": ["#ff409e", "#47d9ff", "#fae04d", "#8c59ff"],
		},
		"holo_grid": {
			"enabled": false,
			"density": 18.0,
			"angle": 25.0,
			"refraction": 0.35,
			"intensity": 0.50,
		},
		"moire": {
			"enabled": false,
			"freq": 42.0,
			"angle": 15.0,
			"intensity": 0.40,
		},
		"gloss": {
			"enabled": enable_gloss,
			"mode": 0,
			"count": 1.0,
			"spacing": 0.5,
			"width": 0.265,
			"angle": 27.0,
			"distortion": 0.0,
			"seed": 0.0,
			"intensity": 1.0,
			"as_mask": false,
			"offset_x": 0.0,
			"offset_y": 0.0,
			"feather": 1.0,
			"color": "#fff5e6",
		},
	}


func _current_card() -> Dictionary:
	var cards: Array = _pack.get("cards", [])
	if _active_card_idx < 0 or _active_card_idx >= cards.size():
		return {}
	return cards[_active_card_idx]


func _refresh_card_list() -> void:
	_card_list.clear()
	var cards: Array = _pack.get("cards", [])
	for i in range(cards.size()):
		var c: Dictionary = cards[i]
		var r_idx := clampi(int(c.get("rarity", 0)), 0, RARITY_LABELS.size() - 1)
		_card_list.add_item("%d. %s [%s]" % [i + 1, str(c.get("title", "未命名")), RARITY_LABELS[r_idx]])


func _select_card(idx: int) -> void:
	var cards: Array = _pack.get("cards", [])
	if cards.is_empty():
		return
	_active_card_idx = clampi(idx, 0, cards.size() - 1)
	_fit_experiment_inspector()
	_card_list.select(_active_card_idx)
	var card := _current_card()
	if card.has("cinema_neon"):
		CINEMA.upgrade(card)
	if card.has("cinema_neon") or card.has("window_film"):
		# Do not inherit a side-on view when switching from a turntable sample.
		if absf(_angles.x) > CINEMA.TILT_LIMIT.x or absf(_angles.y) > CINEMA.TILT_LIMIT.y:
			_angles = Vector2.ZERO
	_rarity_opt.select(clampi(int(card.get("rarity", 0)), 0, RARITY_LABELS.size() - 1))
	_frame_opt.select(int(card.get("frame_id", "") == EDITOR_VIEWPORT.INTEL_FRAME_ID))
	_active_target = -1
	_refresh_layer_list()
	_reload_card_textures()
	_rebuild_preview()
	_rebuild_inspector()


func _sorted_stack_entries(card: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = [{
		"target": -1,
		"z": float(card.get("face_z_depth", 0.0)),
		"name": str(card.get("face_name", "卡面 (Face)")),
		"visible": bool(card.get("face_visible", true)),
	}]
	var layers: Array = card.get("layers", [])
	for i in range(layers.size()):
		var l: Dictionary = layers[i]
		entries.append({
			"target": i,
			"z": float(l.get("z_depth", 0.0)),
			"name": str(l.get("name", "图层 %d" % (i + 1))),
			"visible": bool(l.get("visible", true)),
		})
	# PS 习惯：列表越靠上 Z 越靠前，越靠下 Z 越靠后
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["z"]), float(b["z"])):
			return float(a["z"]) > float(b["z"])
		return int(a["target"]) > int(b["target"])
	)
	return entries


func _refresh_layer_list() -> void:
	for child in _layer_rows.get_children():
		child.queue_free()

	var card := _current_card()
	if card.is_empty():
		return

	for item in _sorted_stack_entries(card):
		var title := "%s (Z=%.3f)" % [str(item["name"]), float(item["z"])]
		_add_layer_row(int(item["target"]), title, bool(item["visible"]))


func _add_layer_row(target_idx: int, title: String, is_vis: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)

	var eye := Button.new()
	eye.text = "👁" if is_vis else "—"
	eye.tooltip_text = "显示/隐藏"
	eye.custom_minimum_size = Vector2(30, 28)
	eye.modulate = Color.WHITE if is_vis else Color(0.55, 0.58, 0.65, 0.7)
	eye.pressed.connect(func():
		var card := _current_card()
		if card.is_empty():
			return
		if target_idx < 0:
			card["face_visible"] = not bool(card.get("face_visible", true))
		else:
			var layers: Array = card.get("layers", [])
			if target_idx < layers.size():
				layers[target_idx]["visible"] = not bool(layers[target_idx].get("visible", true))
		_refresh_layer_list()
		_rebuild_preview()
		_rebuild_inspector()
	)

	var sel := Button.new()
	sel.text = title
	sel.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sel.toggle_mode = true
	sel.button_pressed = (_active_target == target_idx)
	sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sel.clip_text = true
	sel.pressed.connect(func():
		_active_target = target_idx
		_refresh_layer_list()
		_rebuild_inspector()
	)

	row.add_child(eye)
	row.add_child(sel)
	_layer_rows.add_child(row)


func _reload_card_textures() -> void:
	_textures.clear()
	for vp in _text_viewports:
		if is_instance_valid(vp):
			vp.queue_free()
	_text_viewports.clear()

	var card := _current_card()
	if card.is_empty():
		return
	_textures["face"] = _load_tex(str(card.get("face_path", "")))
	_textures["back"] = _load_tex(str(card.get("back_path", "")))
	_textures["normal"] = _load_tex(str(card.get("normal_path", "")))
	_textures["print_mask"] = _load_tex(str(card.get("print_mask_path", "")))
	var layers: Array = card.get("layers", [])
	for i in range(layers.size()):
		var l: Dictionary = layers[i]
		if bool(l.get("is_text", false)):
			_textures["layer_%d" % i] = _render_text_layer_texture(l)
		else:
			_textures["layer_%d" % i] = _load_tex(str(l.get("path", "")))
		_textures["mask_%d" % i] = _load_tex(str(l.get("mask_path", "")))


func _render_text_layer_texture(layer: Dictionary) -> Texture2D:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.size = Vector2i(734, 1024)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var lbl := Label.new()
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = str(layer.get("text_content", "新文字"))
	lbl.add_theme_font_size_override(&"font_size", int(layer.get("text_size", 56)))
	lbl.add_theme_color_override(&"font_color", Color.from_string(str(layer.get("text_color", "#ffffff")), Color.WHITE))
	lbl.add_theme_constant_override(&"outline_size", int(layer.get("text_outline", 8)))
	lbl.add_theme_color_override(&"font_outline_color", Color.BLACK)
	vp.add_child(lbl)
	add_child(vp)
	_text_viewports.append(vp)
	return vp.get_texture()


func _load_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if path.begins_with("res://") and ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _rebuild_preview() -> void:
	var card := _current_card()
	if card.is_empty():
		return
	# 两种模式共享导出视口，切牌时一并替换上一张卡的底框和内容。
	_viewport.rebuild_card(card, _textures)
	_editor_view.material = null
	_experiment_foil = null
	if _render_mode_opt.selected == 0 or Engine.is_editor_hint():
		if _render_mode_opt.selected != 0:
			_status_label.text = "19 种宝可梦闪卡预设预览需独立运行场景 (F6)；编辑器主屏请使用「真 3D 编辑器」模式。"
		_editor_view.show()
		_foil_preview.hide()
		if card.get("flareon_experiment", false) and _render_mode_opt.selected == 0:
			_experiment_foil = EXPERIMENT_FOIL.new()
			_experiment_foil.configure(_viewport, _load_tex(card.get("foil_mask_path", "")))
			_editor_view.material = _experiment_foil
			_update_foil_profile(card)
			_experiment_foil.update_pose(_angles)
		_fit_viewport()
		_viewport.update_pose(_angles, float(card.get("depth_multiplier", 1.8)), _anim_time)
	else:
		_editor_view.hide()
		_foil_preview.show()
		var face_tex: Texture2D = _textures.get("face", null)
		var win_arr: Array = card.get("window", [0.04, 0.028, 0.919, 0.943])
		var win := Rect2(float(win_arr[0]), float(win_arr[1]), float(win_arr[2]), float(win_arr[3]))
		if card.get("frame_id", "") == EDITOR_VIEWPORT.INTEL_FRAME_ID:
			_viewport.fit_intel_front()
			face_tex = _viewport.get_texture()
			win = EDITOR_VIEWPORT.INTEL_WINDOW
		_foil_preview.set_sample(face_tex, win)
		_update_foil_profile(card)


func _update_foil_profile(card: Dictionary) -> void:
	var p_idx := clampi(int(card.get("foil_preset_idx", 9)), 0, GALLERY.SHOWCASE.size())
	var profile := Vector4(GALLERY.LUX_TIER, 0.8, 0.3, 1.0)
	if p_idx < GALLERY.SHOWCASE.size():
		profile = GALLERY.SHOWCASE[p_idx][2]
	profile.y = float(card.get("foil_strength", profile.y))
	if _experiment_foil != null:
		_experiment_foil.set_profile(profile)
	elif not Engine.is_editor_hint():
		_foil_preview.set_foil_profile(profile, false)


func _fit_experiment_inspector() -> void:
	# F6 inherits the phone canvas. Leave room for the lab controls at desktop scale.
	var card := _current_card()
	var lab := not Engine.is_editor_hint() and (card.has("cinema_neon") or bool(card.get("flareon_experiment", false)))
	_inspector_scroll.custom_minimum_size.x = maxf(_inspector_width, size.x * 0.28) if lab else _inspector_width


func _fit_viewport() -> void:
	if _viewport == null or not _editor_view.visible or _editor_view.size.x < 8.0 or _editor_view.size.y < 8.0:
		return
	_viewport.fit(Vector2i(_editor_view.size.round()), float(_zoom_slider.value))
	if _experiment_foil != null:
		_experiment_foil.fit(_viewport)


func _rebuild_inspector() -> void:
	for child in _inspector_box.get_children():
		child.queue_free()

	var card := _current_card()
	if card.is_empty():
		return

	if _render_mode_opt.selected == 1:
		_build_foil_preset_inspector(card)
		return

	if card.get("flareon_experiment", false):
		_build_foil_preset_inspector(card)
		_add_slider_row("图层光泽倍率", 0.0, 1.0, 0.01, float(card.get("layer_gloss_weight", 0.12)), func(v: float):
			card["layer_gloss_weight"] = v
			_rebuild_preview())
		_add_path_row("V 异画遮罩 α", card.get("foil_mask_path", ""), func(p: String):
			card["foil_mask_path"] = p
			_rebuild_preview()
			_rebuild_inspector())

	if card.has("cinema_neon"):
		_add_section_title("影院 · 背景与发梢")
		_add_slider_row("霓虹闪膜", 0.0, 1.5, 0.01, card["cinema_neon"], func(v: float):
			card["cinema_neon"] = v
			_viewport.set_cinema_motion(card))
		_add_slider_row("蕾丝闪膜", 0.0, 1.5, 0.01, card["cinema_silk"], func(v: float):
			card["cinema_silk"] = v
			_viewport.set_cinema_motion(card))
		_add_slider_row("发梢摆幅", 0.0, 2.0, 0.01, card["cinema_wind"], func(v: float):
			card["cinema_wind"] = v
			_viewport.set_cinema_motion(card))

	_add_section_title("卡面基础与 3D 参数")
	_add_text_row("卡牌名称", str(card.get("title", "")), func(v: String): card["title"] = v; _refresh_card_list())
	_add_path_row("卡面图", str(card.get("face_path", "")), func(p: String): card["face_path"] = p; _reload_card_textures(); _rebuild_preview())
	_add_path_row("卡背图", str(card.get("back_path", "")), func(p: String): card["back_path"] = p; _reload_card_textures(); _rebuild_preview())
	_add_path_row("法线图 (凹凸)", str(card.get("normal_path", "")), func(p: String): card["normal_path"] = p; _reload_card_textures(); _rebuild_preview())
	_add_path_row("印刷遮罩 (print_mask)", str(card.get("print_mask_path", "")), func(p: String): card["print_mask_path"] = p; _reload_card_textures(); _rebuild_preview())

	_add_slider_row("景深倍率", 0.0, 4.0, 0.05, float(card.get("depth_multiplier", 1.8)), func(v: float): card["depth_multiplier"] = v)
	_add_slider_row("卡身圆角", 0.0, 0.08, 0.002, float(card.get("corner_radius", 0.027)), func(v: float): card["corner_radius"] = v; _rebuild_preview())
	_add_slider_row("卡身厚度", 0.002, 0.05, 0.002, float(card.get("thickness", 0.014)), func(v: float): card["thickness"] = v; _rebuild_preview())

	var fx_target: Dictionary
	if _active_target >= 0 and _active_target < card.get("layers", []).size():
		var layer: Dictionary = card["layers"][_active_target]
		_add_section_title("当前图层: %s" % str(layer.get("name", "")))
		_add_text_row("图层名", str(layer.get("name", "")), func(v: String): layer["name"] = v; _refresh_layer_list())
		_add_option_row("混合模式", BLEND_LABELS, int(layer.get("blend_mode", 0)), func(i: int): layer["blend_mode"] = i; _rebuild_preview())

		var compose_btn := Button.new()
		compose_btn.text = ("▾ 合成" if _compose_expanded else "▸ 合成")
		compose_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		compose_btn.flat = true
		compose_btn.pressed.connect(func(): _compose_expanded = not _compose_expanded; _rebuild_inspector())
		_inspector_box.add_child(compose_btn)
		if _compose_expanded:
			_add_switch_row("显示图层", bool(layer.get("visible", true)), func(on: bool): layer["visible"] = on; _refresh_layer_list(); _rebuild_preview())
			_add_switch_row("125% 规范外扩", bool(layer.get("padded_125", true)), func(on: bool): layer["padded_125"] = on; _rebuild_preview())
			_add_slider_row("Z 深度", -0.20, 0.20, 0.005, float(layer.get("z_depth", 0.0)), func(v: float): layer["z_depth"] = v; _refresh_layer_list(); _rebuild_preview())
			_add_slider_row("缩放", 0.25, 2.5, 0.02, float(layer.get("scale", 1.0)), func(v: float): layer["scale"] = v; _rebuild_preview())
			_add_slider_row("偏移 X", -0.5, 0.5, 0.01, float(layer.get("offset_x", 0.0)), func(v: float): layer["offset_x"] = v; _rebuild_preview())
			_add_slider_row("偏移 Y", -0.5, 0.5, 0.01, float(layer.get("offset_y", 0.0)), func(v: float): layer["offset_y"] = v; _rebuild_preview())
			_add_slider_row("不透明度", 0.0, 1.0, 0.02, float(layer.get("opacity", 1.0)), func(v: float): layer["opacity"] = v; _rebuild_preview())
			_add_slider_row("轮廓光", 0.0, 1.0, 0.02, float(layer.get("contour", 0.0)), func(v: float): layer["contour"] = v; _rebuild_preview())

		_build_slot_inspector(layer["effects"], layer, true)
	else:
		_add_section_title("当前图层: %s" % str(card.get("face_name", "卡面 (Face)")))
		_add_text_row("图层名", str(card.get("face_name", "卡面 (Face)")), func(v: String): card["face_name"] = v; _refresh_layer_list())
		_add_option_row("混合模式", BLEND_LABELS, int(card.get("face_blend_mode", 0)), func(i: int): card["face_blend_mode"] = i; _rebuild_preview())

		var face_compose_btn := Button.new()
		face_compose_btn.text = ("▾ 合成" if _compose_expanded else "▸ 合成")
		face_compose_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		face_compose_btn.flat = true
		face_compose_btn.pressed.connect(func(): _compose_expanded = not _compose_expanded; _rebuild_inspector())
		_inspector_box.add_child(face_compose_btn)
		if _compose_expanded:
			_add_switch_row("显示图层", bool(card.get("face_visible", true)), func(on: bool): card["face_visible"] = on; _refresh_layer_list(); _rebuild_preview())
			_add_slider_row("Z 深度", -0.20, 0.20, 0.005, float(card.get("face_z_depth", 0.0)), func(v: float): card["face_z_depth"] = v; _refresh_layer_list(); _rebuild_preview())
			_add_slider_row("缩放", 0.25, 2.5, 0.02, float(card.get("face_scale", 1.0)), func(v: float): card["face_scale"] = v; _rebuild_preview())
			_add_slider_row("偏移 X", -0.5, 0.5, 0.01, float(card.get("face_offset_x", 0.0)), func(v: float): card["face_offset_x"] = v; _rebuild_preview())
			_add_slider_row("偏移 Y", -0.5, 0.5, 0.01, float(card.get("face_offset_y", 0.0)), func(v: float): card["face_offset_y"] = v; _rebuild_preview())
			_add_slider_row("不透明度", 0.0, 1.0, 0.02, float(card.get("face_opacity", 1.0)), func(v: float): card["face_opacity"] = v; _rebuild_preview())
			_add_slider_row("轮廓光", 0.0, 1.0, 0.02, float(card.get("face_contour", 0.0)), func(v: float): card["face_contour"] = v; _rebuild_preview())

		_build_slot_inspector(card["face_effects"], {}, false)


func _build_foil_preset_inspector(card: Dictionary) -> void:
	_add_section_title("宝可梦 19 种闪卡预设 (CardPreview)")
	var names: Array[String] = []
	for item in GALLERY.SHOWCASE:
		names.append(str(item[0]))
	names.append("拉克丝扫光")
	_add_option_row("闪卡预设", names, int(card.get("foil_preset_idx", 9)), func(i: int): card["foil_preset_idx"] = i; _update_foil_profile(card))
	_add_slider_row("闪膜强度", 0.0, 1.5, 0.02, float(card.get("foil_strength", 0.75)), func(v: float): card["foil_strength"] = v; _update_foil_profile(card))


func _build_slot_inspector(fx: Dictionary, layer: Dictionary, is_layer: bool) -> void:
	# 1. 内容槽（仅图层）
	if is_layer:
		_add_slot_header("内容", fx, layer, 0)
		if bool(layer.get("is_text", false)):
			_add_effect_bar("文字内容", true, func(_on): pass, func(): layer["is_text"] = false; _reload_card_textures(); _rebuild_preview(); _rebuild_inspector())
			_add_text_row("文本", str(layer.get("text_content", "")), func(v: String): layer["text_content"] = v; _reload_card_textures(); _rebuild_preview())
			_add_slider_row("字号", 16.0, 128.0, 2.0, float(layer.get("text_size", 56)), func(v: float): layer["text_size"] = int(v); _reload_card_textures(); _rebuild_preview())
			_add_slider_row("描边", 0.0, 20.0, 1.0, float(layer.get("text_outline", 8)), func(v: float): layer["text_outline"] = int(v); _reload_card_textures(); _rebuild_preview())
		elif not str(layer.get("path", "")).is_empty():
			_add_effect_bar("图片贴图", true, func(_on): pass, func(): layer["path"] = ""; _reload_card_textures(); _rebuild_preview(); _rebuild_inspector())
			_add_path_row("贴图路径", str(layer.get("path", "")), func(p: String): layer["path"] = p; _reload_card_textures(); _rebuild_preview())

	# 2. 相位槽（莫尔纹 / 全息网格）
	_add_slot_header("相位", fx, layer, 1)
	var grid: Dictionary = fx["holo_grid"]
	if bool(grid.get("enabled", false)):
		_add_effect_bar("全息网格 (HoloGrid)", true, func(on: bool): grid["enabled"] = on; _rebuild_preview(), func(): grid["enabled"] = false; _rebuild_preview(); _rebuild_inspector())
		_add_slider_row("网格密度", 4.0, 48.0, 1.0, float(grid.get("density", 18.0)), func(v: float): grid["density"] = v; _rebuild_preview())
		_add_slider_row("网格角度", -90.0, 90.0, 1.0, float(grid.get("angle", 25.0)), func(v: float): grid["angle"] = v; _rebuild_preview())
		_add_slider_row("折射偏移", 0.0, 1.0, 0.02, float(grid.get("refraction", 0.35)), func(v: float): grid["refraction"] = v; _rebuild_preview())
		_add_slider_row("网格强度", 0.0, 1.5, 0.02, float(grid.get("intensity", 0.50)), func(v: float): grid["intensity"] = v; _rebuild_preview())

	var moire: Dictionary = fx["moire"]
	if bool(moire.get("enabled", false)):
		_add_effect_bar("莫尔纹 (Moire)", true, func(on: bool): moire["enabled"] = on; _rebuild_preview(), func(): moire["enabled"] = false; _rebuild_preview(); _rebuild_inspector())
		_add_slider_row("条纹频率", 10.0, 90.0, 1.0, float(moire.get("freq", 42.0)), func(v: float): moire["freq"] = v; _rebuild_preview())
		_add_slider_row("条纹角度", -90.0, 90.0, 1.0, float(moire.get("angle", 15.0)), func(v: float): moire["angle"] = v; _rebuild_preview())
		_add_slider_row("莫尔纹强度", 0.0, 1.2, 0.02, float(moire.get("intensity", 0.40)), func(v: float): moire["intensity"] = v; _rebuild_preview())

	# 3. 颜色槽（渐变调色板 / 光泽光源）
	_add_slot_header("颜色", fx, layer, 2)
	var grad: Dictionary = fx["gradient"]
	if bool(grad.get("enabled", false)):
		_add_effect_bar("渐变调色板 (Gradient)", true, func(on: bool): grad["enabled"] = on; _rebuild_preview(), func(): grad["enabled"] = false; _rebuild_preview(); _rebuild_inspector())
		_add_option_row("渐变模式", ["平行光带", "旋涡/径向"], int(grad.get("mode", 0)), func(i: int): grad["mode"] = i; _rebuild_preview())
		_add_slider_row("角度", -180.0, 180.0, 1.0, float(grad.get("angle", 35.0)), func(v: float): grad["angle"] = v; _rebuild_preview())
		_add_slider_row("缩放密度", 0.4, 8.0, 0.1, float(grad.get("scale", 2.4)), func(v: float): grad["scale"] = v; _rebuild_preview())
		_add_slider_row("流速", -2.0, 2.0, 0.05, float(grad.get("speed", 0.35)), func(v: float): grad["speed"] = v; _rebuild_preview())
		_add_slider_row("强度", 0.0, 1.0, 0.02, float(grad.get("intensity", 0.45)), func(v: float): grad["intensity"] = v; _rebuild_preview())
		_add_color_stops_row(grad.get("stops", ["#ff409e", "#47d9ff", "#fae04d", "#8c59ff"]))

	var gloss: Dictionary = fx["gloss"]
	if bool(gloss.get("enabled", false)):
		_add_effect_bar("光泽 (Gloss)", true, func(on: bool): gloss["enabled"] = on; _rebuild_preview(), func(): gloss["enabled"] = false; _rebuild_preview(); _rebuild_inspector())
		_add_option_row("方向", ["平行", "径向"], int(gloss.get("mode", 0)), func(i: int): gloss["mode"] = i; _rebuild_preview())
		_add_slider_row("数量", 1.0, 10.0, 1.0, float(gloss.get("count", 1.0)), func(v: float): gloss["count"] = v; _rebuild_preview())
		_add_slider_row("间隔", 0.05, 2.0, 0.02, float(gloss.get("spacing", 0.5)), func(v: float): gloss["spacing"] = v; _rebuild_preview())
		_add_slider_row("宽度", 0.02, 1.0, 0.005, float(gloss.get("width", 0.265)), func(v: float): gloss["width"] = v; _rebuild_preview())
		_add_slider_row("角度", -180.0, 180.0, 1.0, float(gloss.get("angle", 27.0)), func(v: float): gloss["angle"] = v; _rebuild_preview())
		_add_slider_row("扭曲", -1.0, 1.0, 0.02, float(gloss.get("distortion", 0.0)), func(v: float): gloss["distortion"] = v; _rebuild_preview())
		_add_slider_row("扭曲种子", 0.0, 100.0, 1.0, float(gloss.get("seed", 0.0)), func(v: float): gloss["seed"] = v; _rebuild_preview())
		_add_slider_row("强度", 0.0, 2.0, 0.02, float(gloss.get("intensity", 1.0)), func(v: float): gloss["intensity"] = v; _rebuild_preview())
		_add_switch_row("作为蒙版", bool(gloss.get("as_mask", false)), func(on: bool): gloss["as_mask"] = on; _rebuild_preview())
		_add_slider_row("偏移 X", -1.0, 1.0, 0.01, float(gloss.get("offset_x", 0.0)), func(v: float): gloss["offset_x"] = v; _rebuild_preview())
		_add_slider_row("偏移 Y", -1.0, 1.0, 0.01, float(gloss.get("offset_y", 0.0)), func(v: float): gloss["offset_y"] = v; _rebuild_preview())
		_add_slider_row("羽化", 0.0, 1.0, 0.02, float(gloss.get("feather", 1.0)), func(v: float): gloss["feather"] = v; _rebuild_preview())

	# 4. 蒙版槽（蒙版预设 / 图蒙版 / 剪贴父图层）
	_add_slot_header("蒙版", fx, layer, 3)
	if not fx.has("mask_preset"):
		fx["mask_preset"] = {"enabled": false, "type": 0, "scale": 1.0, "feather": 0.25, "invert": false}
	var mp: Dictionary = fx["mask_preset"]
	if bool(mp.get("enabled", false)):
		_add_effect_bar("蒙版预设 (MaskPreset)", true, func(on: bool): mp["enabled"] = on; _rebuild_preview(), func(): mp["enabled"] = false; _rebuild_preview(); _rebuild_inspector())
		_add_option_row("预设形状", ["中心径向", "边框矩形", "斜向光栅", "棋盘格"], int(mp.get("type", 0)), func(i: int): mp["type"] = i; _rebuild_preview())
		_add_slider_row("蒙版缩放", 0.3, 3.0, 0.05, float(mp.get("scale", 1.0)), func(v: float): mp["scale"] = v; _rebuild_preview())
		_add_slider_row("边缘羽化", 0.01, 0.6, 0.02, float(mp.get("feather", 0.25)), func(v: float): mp["feather"] = v; _rebuild_preview())
		_add_switch_row("反转蒙版", bool(mp.get("invert", false)), func(on: bool): mp["invert"] = on; _rebuild_preview())

	if is_layer and not str(layer.get("mask_path", "")).is_empty():
		_add_effect_bar("图蒙版 (ImageMask)", true, func(_on): pass, func(): layer["mask_path"] = ""; _reload_card_textures(); _rebuild_preview(); _rebuild_inspector())
		_add_path_row("蒙版路径", str(layer.get("mask_path", "")), func(p: String): layer["mask_path"] = p; _reload_card_textures(); _rebuild_preview())

	if is_layer and int(layer.get("clip_parent_idx", -1)) >= 0:
		var card := _current_card()
		var clip_names := ["无"]
		for l_item in card.get("layers", []):
			clip_names.append(str(l_item.get("name", "图层")))
		_add_effect_bar("图层剪贴蒙版 (Clip)", true, func(_on): pass, func(): layer["clip_parent_idx"] = -1; _rebuild_preview(); _rebuild_inspector())
		_add_option_row("裁切目标", clip_names, int(layer.get("clip_parent_idx", -1)) + 1, func(idx: int): layer["clip_parent_idx"] = idx - 1; _rebuild_preview())

	if not fx.has("angle_reveal"):
		fx["angle_reveal"] = {"enabled": false, "start_deg": 4.0, "end_deg": 22.0, "invert": false}
	var ar: Dictionary = fx["angle_reveal"]
	if bool(ar.get("enabled", false)):
		_add_effect_bar("旋转透视 (AngleReveal)", true, func(on: bool): ar["enabled"] = on; _rebuild_preview(), func(): ar["enabled"] = false; _rebuild_preview(); _rebuild_inspector())
		_add_slider_row("起始倾角(°)", 0.0, 45.0, 0.5, float(ar.get("start_deg", 4.0)), func(v: float): ar["start_deg"] = v; _rebuild_preview())
		_add_slider_row("完全透出(°)", 2.0, 60.0, 0.5, float(ar.get("end_deg", 22.0)), func(v: float): ar["end_deg"] = v; _rebuild_preview())
		_add_switch_row("反转(正视隐藏)", bool(ar.get("invert", false)), func(on: bool): ar["invert"] = on; _rebuild_preview())


func _add_slot_header(slot_title: String, fx: Dictionary, layer: Dictionary, slot_id: int) -> void:
	var lbl := Label.new()
	lbl.text = slot_title
	lbl.add_theme_color_override(&"font_color", Color("#94a3b8"))
	_inspector_box.add_child(lbl)
	var btn := Button.new()
	btn.text = "+ 添加效果"
	btn.pressed.connect(func():
		_menu_fx_target = fx
		_menu_layer_target = layer
		_effect_menu.clear()
		if slot_id == 0:
			_effect_menu.add_item("图片贴图 (Image)", 10)
			_effect_menu.add_item("文字内容 (Text)", 11)
		elif slot_id == 1:
			_effect_menu.add_item("全息网格 (HoloGrid)", 20)
			_effect_menu.add_item("莫尔纹 (Moire)", 21)
		elif slot_id == 2:
			_effect_menu.add_item("渐变调色板 (Gradient)", 30)
			_effect_menu.add_item("光泽与光源 (Gloss)", 31)
		else:
			_effect_menu.add_item("蒙版预设 (MaskPreset)", 40)
			_effect_menu.add_item("旋转透视 (随倾角渐隐/显露)", 43)
			if not layer.is_empty():
				_effect_menu.add_item("图蒙版 (ImageMask)", 41)
				_effect_menu.add_item("图层剪贴蒙版 (跟随其他图层形状)", 42)
		_effect_menu.position = Vector2i(get_global_mouse_position())
		_effect_menu.popup()
	)
	_inspector_box.add_child(btn)


func _add_effect_bar(title: String, _enabled: bool, _on_toggle: Callable, on_remove: Callable) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = "▸ " + title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override(&"font_color", Color("#38bdf8"))
	var del_btn := Button.new()
	del_btn.text = "×"
	del_btn.pressed.connect(on_remove)
	row.add_child(lbl)
	row.add_child(del_btn)
	_inspector_box.add_child(row)


func _on_effect_menu_selected(id: int) -> void:
	match id:
		10:
			_menu_layer_target["is_text"] = false
			if str(_menu_layer_target.get("path", "")).is_empty():
				_menu_layer_target["path"] = ""
				_file_callback = func(p: String):
					_menu_layer_target["path"] = p
					_reload_card_textures()
					_rebuild_preview()
					_rebuild_inspector()
				_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
				_file_dialog.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; 图像文件"])
				_file_dialog.popup_centered(Vector2i(760, 520))
				return
		11:
			_menu_layer_target["is_text"] = true
			if str(_menu_layer_target.get("text_content", "")).is_empty():
				_menu_layer_target["text_content"] = "JOKER"
		20:
			_menu_fx_target["holo_grid"]["enabled"] = true
		21:
			_menu_fx_target["moire"]["enabled"] = true
		30:
			_menu_fx_target["gradient"]["enabled"] = true
		31:
			_menu_fx_target["gloss"]["enabled"] = true
		40:
			if not _menu_fx_target.has("mask_preset"):
				_menu_fx_target["mask_preset"] = {"enabled": true, "type": 0, "scale": 1.0, "feather": 0.25, "invert": false}
			else:
				_menu_fx_target["mask_preset"]["enabled"] = true
		41:
			_menu_layer_target["mask_path"] = str(_menu_layer_target.get("path", ""))
		42:
			_menu_layer_target["clip_parent_idx"] = 0
		43:
			if not _menu_fx_target.has("angle_reveal"):
				_menu_fx_target["angle_reveal"] = {"enabled": true, "start_deg": 4.0, "end_deg": 22.0, "invert": false}
			else:
				_menu_fx_target["angle_reveal"]["enabled"] = true
	_reload_card_textures()
	_rebuild_preview()
	_rebuild_inspector()


func _add_text_layer() -> void:
	var card := _current_card()
	if card.is_empty():
		return
	var layers: Array = card.get("layers", [])
	layers.append({
		"name": "文字 %d" % (layers.size() + 1),
		"visible": true,
		"is_text": true,
		"text_content": "JOKER",
		"text_size": 72,
		"text_color": "#ffffff",
		"text_outline": 8,
		"path": "",
		"mask_path": "",
		"clip_parent_idx": -1,
		"padded_125": false,
		"z_depth": 0.04,
		"scale": 1.0,
		"offset_x": 0.0,
		"offset_y": 0.0,
		"opacity": 1.0,
		"blend_mode": 0,
		"contour": 0.0,
		"effects": _default_effects(true, false),
	})
	_active_target = layers.size() - 1
	_refresh_layer_list()
	_reload_card_textures()
	_rebuild_preview()
	_rebuild_inspector()


func _add_section_title(text: String) -> void:
	var sep := HSeparator.new()
	_inspector_box.add_child(sep)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override(&"font_color", Color("#7dd3fc"))
	_inspector_box.add_child(lbl)


func _add_text_row(label_text: String, val: String, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	var edit := LineEdit.new()
	edit.text = val
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_submitted.connect(on_change)
	edit.focus_exited.connect(func(): on_change.call(edit.text))
	row.add_child(lbl)
	row.add_child(edit)
	_inspector_box.add_child(row)


func _add_path_row(label_text: String, val: String, on_pick: Callable) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	var edit := LineEdit.new()
	edit.text = val
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_submitted.connect(on_pick)
	var btn := Button.new()
	btn.text = "..."
	btn.pressed.connect(func():
		_file_callback = on_pick
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; 图像文件"])
		_file_dialog.popup_centered(Vector2i(760, 520))
	)
	var clr := Button.new()
	clr.text = "清"
	clr.pressed.connect(func(): edit.text = ""; on_pick.call(""))
	row.add_child(lbl)
	row.add_child(edit)
	row.add_child(btn)
	row.add_child(clr)
	_inspector_box.add_child(row)


func _add_switch_row(label_text: String, val: bool, on_toggle: Callable) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var chk := CheckButton.new()
	chk.button_pressed = val
	chk.toggled.connect(on_toggle)
	row.add_child(lbl)
	row.add_child(chk)
	_inspector_box.add_child(row)


func _add_option_row(label_text: String, options: Array, selected_idx: int, on_select: Callable) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for o in options:
		opt.add_item(str(o))
	opt.select(clampi(selected_idx, 0, options.size() - 1))
	opt.item_selected.connect(on_select)
	row.add_child(lbl)
	row.add_child(opt)
	_inspector_box.add_child(row)


func _add_slider_row(label_text: String, min_v: float, max_v: float, step_v: float, val: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = val
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var num := Label.new()
	num.text = "%.2f" % val
	num.custom_minimum_size = Vector2(46, 0)
	sl.value_changed.connect(func(v: float):
		num.text = "%.2f" % v
		on_change.call(v)
	)
	row.add_child(lbl)
	row.add_child(sl)
	row.add_child(num)
	_inspector_box.add_child(row)


func _add_color_stops_row(stops: Array) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = "调色板"
	lbl.custom_minimum_size = Vector2(96, 0)
	row.add_child(lbl)
	for i in range(4):
		var col_str := str(stops[i]) if i < stops.size() else "#ffffff"
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(42, 26)
		picker.color = Color.from_string(col_str, Color.WHITE)
		picker.color_changed.connect(func(c: Color):
			while stops.size() <= i:
				stops.append("#ffffff")
			stops[i] = "#" + c.to_html(false)
			_rebuild_preview()
		)
		row.add_child(picker)
	_inspector_box.add_child(row)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			_last_mouse = event.position
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_slider.value = minf(_zoom_slider.max_value, _zoom_slider.value + 0.05)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_slider.value = maxf(_zoom_slider.min_value, _zoom_slider.value - 0.05)
	elif event is InputEventMouseMotion and _dragging:
		var delta: Vector2 = event.position - _last_mouse
		_last_mouse = event.position
		var next := _angles + delta * Vector2(0.45, 0.35)
		if _current_card().has("cinema_neon") or _current_card().has("window_film"):
			# Front/back remain explicit button choices. Drag around that side only.
			var center := Vector2(180.0, 0.0) if _angles.x > 90.0 else Vector2.ZERO
			_angles = next.clamp(center - CINEMA.TILT_LIMIT, center + CINEMA.TILT_LIMIT)
		else:
			_angles.x = wrapf(next.x, -180.0, 180.0)
			_angles.y = clampf(next.y, -35.0, 35.0)


func _set_angles(target: Vector2) -> void:
	_auto_spin.button_pressed = false
	_angles = target
	var card := _current_card()
	if card.has("cinema_neon") or card.has("window_film"):
		# Only _process advances Card01's reveal clock, even with several input events per frame.
		var step := 0.0 if card.has("window_film") else -1.0
		_viewport.update_pose(_angles, float(card.get("depth_multiplier", 1.0)), _anim_time, step)


func _on_frame_changed(idx: int) -> void:
	var card := _current_card()
	if idx == 1:
		card["frame_id"] = EDITOR_VIEWPORT.INTEL_FRAME_ID
	else:
		card.erase("frame_id")
	_rebuild_preview()


func _on_rarity_changed(idx: int) -> void:
	var card := _current_card()
	if not card.is_empty():
		card["rarity"] = idx
		if bool(card.get("rarity_reveal", false)):
			_apply_rarity_reveal_rules(card, idx)
			_rebuild_preview()
			_rebuild_inspector()
		_refresh_card_list()


func _apply_rarity_reveal_rules(card: Dictionary, rarity: int) -> void:
	var layers: Array = card.get("layers", [])
	if layers.size() < 3:
		return
	var partial_fx: Dictionary = layers[1]["effects"]
	var default_fx: Dictionary = layers[2]["effects"]
	# 稀有度越高，旋转时能逐层透出越深层的图像，且触发倾角更灵敏
	match rarity:
		0: # 普通：不透视
			default_fx["angle_reveal"] = {"enabled": false, "start_deg": 4.0, "end_deg": 22.0, "invert": false}
			partial_fx["angle_reveal"] = {"enabled": false, "start_deg": 10.0, "end_deg": 26.0, "invert": false}
		1: # 稀有：旋转露出第二层 (Partial)
			default_fx["angle_reveal"] = {"enabled": true, "start_deg": 8.0, "end_deg": 24.0, "invert": false}
			partial_fx["angle_reveal"] = {"enabled": false, "start_deg": 12.0, "end_deg": 26.0, "invert": false}
		2: # 史诗：逐层露出底层 (Full)
			default_fx["angle_reveal"] = {"enabled": true, "start_deg": 5.0, "end_deg": 15.0, "invert": false}
			partial_fx["angle_reveal"] = {"enabled": true, "start_deg": 14.0, "end_deg": 26.0, "invert": false}
		_: # 传说：低倾角快速逐层透视
			default_fx["angle_reveal"] = {"enabled": true, "start_deg": 3.0, "end_deg": 11.0, "invert": false}
			partial_fx["angle_reveal"] = {"enabled": true, "start_deg": 9.0, "end_deg": 19.0, "invert": false}


func _on_render_mode_changed(_idx: int) -> void:
	_rebuild_preview()
	_rebuild_inspector()


func _add_new_card() -> void:
	var cards: Array = _pack.get("cards", [])
	var new_card := _make_flareon_preset()
	new_card["title"] = "新建卡牌 %d" % (cards.size() + 1)
	new_card["window"] = [0.0, 0.0, 1.0, 1.0]
	new_card["layers"] = []
	new_card["print_mask_path"] = ""
	new_card["face_effects"] = _default_effects(false, false)
	cards.append(new_card)
	_refresh_card_list()
	_select_card(cards.size() - 1)


func _delete_active_card() -> void:
	var cards: Array = _pack.get("cards", [])
	if cards.size() <= 1:
		_status_label.text = "至少保留一张卡牌。"
		return
	cards.remove_at(_active_card_idx)
	_refresh_card_list()
	_select_card(maxi(0, _active_card_idx - 1))


func _add_new_layer() -> void:
	var card := _current_card()
	if card.is_empty():
		return
	var layers: Array = card.get("layers", [])
	layers.append({
		"name": "新图层 %d" % (layers.size() + 1),
		"visible": true,
		"path": "",
		"mask_path": "",
		"padded_125": false,
		"z_depth": 0.02,
		"scale": 1.0,
		"offset_x": 0.0,
		"offset_y": 0.0,
		"opacity": 1.0,
		"blend_mode": 0,
		"contour": 0.0,
		"effects": _default_effects(false, false),
	})
	_active_target = layers.size() - 1
	_refresh_layer_list()
	_rebuild_inspector()


func _toggle_active_visibility() -> void:
	var card := _current_card()
	if card.is_empty():
		return
	if _active_target < 0:
		card["face_visible"] = not bool(card.get("face_visible", true))
	else:
		var layers: Array = card.get("layers", [])
		if _active_target < layers.size():
			layers[_active_target]["visible"] = not bool(layers[_active_target].get("visible", true))
	_refresh_layer_list()
	_rebuild_preview()
	_rebuild_inspector()


func _set_item_z(card: Dictionary, target: int, z_val: float) -> void:
	if target < 0:
		card["face_z_depth"] = z_val
	else:
		var layers: Array = card.get("layers", [])
		if target < layers.size():
			layers[target]["z_depth"] = z_val


func _move_layer(step: int) -> void:
	var card := _current_card()
	if card.is_empty():
		return
	var entries := _sorted_stack_entries(card)
	var cur_pos := -1
	for i in range(entries.size()):
		if int(entries[i]["target"]) == _active_target:
			cur_pos = i
			break
	if cur_pos < 0:
		return
	var next_pos := cur_pos + step
	if next_pos < 0 or next_pos >= entries.size():
		return

	var cur_target := int(entries[cur_pos]["target"])
	var next_target := int(entries[next_pos]["target"])
	var cur_z := float(entries[cur_pos]["z"])
	var next_z := float(entries[next_pos]["z"])
	if is_equal_approx(cur_z, next_z):
		cur_z += (0.010 if step < 0 else -0.010)
	else:
		_set_item_z(card, cur_target, next_z)
		_set_item_z(card, next_target, cur_z)
		_refresh_layer_list()
		_rebuild_preview()
		_rebuild_inspector()
		return

	_set_item_z(card, cur_target, cur_z)
	_refresh_layer_list()
	_rebuild_preview()
	_rebuild_inspector()


func _delete_active_layer() -> void:
	var card := _current_card()
	var layers: Array = card.get("layers", [])
	if _active_target < 0 or _active_target >= layers.size():
		return
	layers.remove_at(_active_target)
	_active_target = -1
	_refresh_layer_list()
	_reload_card_textures()
	_rebuild_preview()
	_rebuild_inspector()


func _import_parallax_dir_dialog() -> void:
	_file_callback = _import_parallax_dir
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_file_dialog.current_dir = ProjectSettings.globalize_path("res://assets/cards/illustrations/full_art_parallax_v2")
	_file_dialog.popup_centered(Vector2i(760, 520))


func _import_parallax_dir(dir_path: String) -> void:
	var card := _current_card()
	if card.is_empty():
		return
	var layers: Array = []
	var bg := dir_path.path_join("background.png")
	if FileAccess.file_exists(bg):
		layers.append({
			"name": "背景 (Background)", "visible": true, "path": bg, "mask_path": "",
			"padded_125": true, "z_depth": -0.08, "scale": 1.0, "offset_x": 0.0, "offset_y": 0.0,
			"opacity": 1.0, "blend_mode": 0, "contour": 0.0, "effects": _default_effects(true, false),
		})
	var subj := dir_path.path_join("subject.png")
	if FileAccess.file_exists(subj):
		layers.append({
			"name": "主体 (Subject)", "visible": true, "path": subj, "mask_path": "",
			"padded_125": true, "z_depth": 0.055, "scale": 1.0, "offset_x": 0.0, "offset_y": 0.0,
			"opacity": 1.0, "blend_mode": 0, "contour": 0.18, "effects": _default_effects(false, true),
		})
	var fg := dir_path.path_join("foreground.png")
	if FileAccess.file_exists(fg):
		layers.append({
			"name": "近景 (Foreground)", "visible": true, "path": fg, "mask_path": "",
			"padded_125": true, "z_depth": 0.09, "scale": 1.0, "offset_x": 0.0, "offset_y": 0.0,
			"opacity": 1.0, "blend_mode": 0, "contour": 0.15, "effects": _default_effects(false, false),
		})
	card["layers"] = layers
	var pm := dir_path.path_join("print_mask.png")
	if FileAccess.file_exists(pm):
		card["print_mask_path"] = pm
	card["title"] = dir_path.get_file()
	_refresh_card_list()
	_select_card(_active_card_idx)
	_status_label.text = "已导入视差目录: %s" % dir_path


func _save_pack() -> void:
	var file := FileAccess.open(DEFAULT_PACK_PATH, FileAccess.WRITE)
	if file == null:
		_status_label.text = "保存失败: 无法写入 %s" % DEFAULT_PACK_PATH
		return
	file.store_string(JSON.stringify(_pack, "\t"))
	_status_label.text = "系列工程已保存至 %s" % ProjectSettings.globalize_path(DEFAULT_PACK_PATH)


func _open_pack_dialog() -> void:
	_file_callback = func(p: String):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if parsed is Dictionary and parsed.has("cards"):
			_pack = parsed
			_refresh_card_list()
			_select_card(0)
			_status_label.text = "已加载系列工程: %s" % p
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = PackedStringArray(["*.json ; 系列工程 JSON"])
	_file_dialog.popup_centered(Vector2i(760, 520))


func _on_file_picked(path: String) -> void:
	if _file_callback.is_valid():
		_file_callback.call(path)


func _on_dir_picked(dir_path: String) -> void:
	if _file_callback.is_valid():
		_file_callback.call(dir_path)


func _export_png() -> void:
	DirAccess.make_dir_recursive_absolute(EXPORT_DIR)
	var out_path := EXPORT_DIR.path_join("card_%d.png" % Time.get_unix_time_from_system())
	var img := _viewport.get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		_status_label.text = "已导出高清 PNG: %s" % ProjectSettings.globalize_path(out_path)


func _export_turntable_sequence() -> void:
	var seq_dir := EXPORT_DIR.path_join("seq_%d" % Time.get_unix_time_from_system())
	DirAccess.make_dir_recursive_absolute(seq_dir)
	var card := _current_card()
	var depth_mult := float(card.get("depth_multiplier", 1.8))
	var frame_count := 24
	for i in range(frame_count):
		var t := float(i) / float(frame_count)
		var yaw := sin(t * TAU) * 18.0
		var pitch := cos(t * TAU) * 8.0
		_viewport.update_pose(Vector2(yaw, pitch), depth_mult, t * 2.0)
		await RenderingServer.frame_post_draw
		var img := _viewport.get_texture().get_image()
		if img != null:
			img.save_png(seq_dir.path_join("frame_%03d.png" % i))
	_status_label.text = "已导出 %d 帧序列图至: %s" % [frame_count, ProjectSettings.globalize_path(seq_dir)]


static func _make_checkerboard_texture() -> ImageTexture:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	var a := Color("#161920")
	var b := Color("#1e222b")
	for y in range(32):
		for x in range(32):
			var odd := ((x / 16) + (y / 16)) % 2 == 1
			img.set_pixel(x, y, b if odd else a)
	return ImageTexture.create_from_image(img)
