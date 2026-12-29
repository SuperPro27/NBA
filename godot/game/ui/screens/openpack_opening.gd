extends Control
## Godot scene handoff translated from Luango/openpack's index.html.

signal closed

enum Phase { PICKING, HANDOFF, TEARING, OPENING, REVEAL, REGISTERING, COLLECTION, BATCH_TRANSITION, BATCH_RESULTS }

const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const CardArtwork := preload("res://game/cards/openpack_card_artwork.gd")
const CollectionStore := preload("res://game/cards/openpack_collection_store.gd")
const CollectionView := preload("res://game/ui/components/openpack_collection_view.gd")
const Carousel := preload("res://game/ui/components/openpack_carousel.gd")
const Reveal := preload("res://game/ui/components/openpack_reveal.gd")
const Pouch := preload("res://game/ui/components/openpack_pouch.gd")
const BatchResults := preload("res://game/ui/components/openpack_batch_results.gd")
const PACK_ART := preload("res://assets/ui/openpack/pack.webp")
const PICK_MUSIC := preload("res://assets/audio/music/openpack/bgm-moonlit-drift.mp3")
const OPEN_MUSIC := preload("res://assets/audio/music/openpack/bgm-starlight-symphony.mp3")
const GRAB := preload("res://assets/audio/sfx/openpack/grab-1.wav")
const RIP := preload("res://assets/audio/sfx/pack_opening/reference_tear_drag.wav")
const SNAP := preload("res://assets/audio/sfx/pack_opening/reference_tear_release.wav")
const RESEAL := preload("res://assets/audio/sfx/openpack/reseal.wav")
const MIX_REFERENCE_DB := linear_to_db(0.85)
const DESIGN_SIZE := Vector2(1125.0, 2436.0)
const CONTENT_WIDTH := 1000.0
const MAX_PORTRAIT_ASPECT := 9.0 / 16.0
const VERTICAL_MARGIN := 48.0
const HEADER_HEIGHT := 120.0
const HEADER_GAP := 24.0
const CLOSEUP_WIDTH_FRACTION := 0.905
const CLOSEUP_MAX_HEIGHT_FRACTION := 0.86
const CLOSEUP_BOTTOM_CROP := 0.15
const PICKER_ICON_BUTTON := &"PickerIconButton"
const PICKER_THEME := preload("res://assets/ui/themes/openpack_theme.tres")
const BATCH_CARD_GAP := 0.90
const BATCH_RESULTS_GAP := 1.14

@export var collection_directory := "user://openpack_collection"

@export_group("选包进场")
## 关闭时，首次进入选包即可操作转盘。
@export var picker_intro_enabled := true
## 相邻两包开始飞入的时间间隔。
@export_range(0.02, 0.60, 0.01, "suffix:s") var picker_intro_pack_interval := Carousel.DEFAULT_INTRO_PACK_INTERVAL
## 单包从画外飞到转盘的时间。
@export_range(0.08, 2.00, 0.01, "suffix:s") var picker_intro_flight_duration := Carousel.DEFAULT_INTRO_FLIGHT_DURATION
## 最后一包到位后，转盘减速停稳的时间。
@export_range(0.00, 1.60, 0.01, "suffix:s") var picker_intro_settle_duration := Carousel.DEFAULT_INTRO_SETTLE_DURATION

@onready var _stage: Control = %PackStage
@onready var _pouch: Pouch = %OpenPackPouch
@onready var _album: CollectionView = %OpenPackCollectionView
@onready var _batch_results: BatchResults = %OpenPackBatchResults
@onready var _save_error: Label = %PackSaveError
@onready var _background: ColorRect = %OpenPackBackground
@onready var _picker_backdrop: ColorRect = %PickerBackdrop
@onready var _picker_controls: Control = %PickerControls
@onready var _picker_hint: Label = %PickerHint
@onready var _picker_skip: Button = %PickerSkip
@onready var _open_batch: Button = %OpenBatch
@onready var _batch_controls: Control = %BatchRevealControls
@onready var _batch_skip: Button = %BatchRevealSkip
@onready var _batch_label: Label = %BatchPackLabel
@onready var _batch_pill: PanelContainer = %BatchPackPill
@onready var _batch_wash: ColorRect = %BatchResultsWash
@onready var _header: HBoxContainer = %PackHeader
@onready var _back: Button = %PackBack
@onready var _music: AudioStreamPlayer = %PackMusic
@onready var _rip: AudioStreamPlayer = %PackRip

var _carousel: Carousel
var _reveal: Reveal
var _card_artwork: CardArtwork
var _collection_store: CollectionStore
var _registration: Dictionary = {}
var _receipt_id := ""
var _batch_ids: Array[Array] = []
var _batch_index := 0
var _batch_transition: Tween
var _batch_label_motion: Tween
var _phase := Phase.PICKING
var _tier := 0
var _first_picker := true
var _has_torn := false
var _sound_index := 0
var _foley: Array[AudioStreamPlayer] = []
var _picker_fade: Tween
var _result_fade: Tween
var _light_theme := false


func _ready() -> void:
	_card_artwork = CardArtwork.new()
	_card_artwork.name = "OpenPackCardArtwork"
	add_child(_card_artwork)
	_album.set_card_artwork(_card_artwork)
	_back.tooltip_text = TextCatalog.get_ui_text(&"openpack.back")
	_back.accessibility_name = _back.tooltip_text
	_back.theme_type_variation = PICKER_ICON_BUTTON
	_back.text = ""
	_back.icon = get_theme_icon(&"back", PICKER_ICON_BUTTON)
	_save_error.text = TextCatalog.get_ui_text(&"openpack.album.save_failed")
	_picker_hint.text = "\u3000" + TextCatalog.get_ui_text(&"openpack.pick_hint")
	_picker_skip.tooltip_text = TextCatalog.get_ui_text(&"openpack.skip")
	_picker_skip.accessibility_name = _picker_skip.tooltip_text
	_picker_skip.icon = PackControls.skip_icon()
	_open_batch.text = TextCatalog.get_ui_text(&"openpack.batch.open") % CollectionStore.BATCH_PACK_COUNT
	_batch_skip.tooltip_text = TextCatalog.get_ui_text(&"openpack.batch.skip")
	_batch_skip.accessibility_name = _batch_skip.tooltip_text
	for button: Button in [_picker_skip, _open_batch, _back, _batch_skip]:
		Interaction.bind_reference_press(button)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for index in range(3):
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		add_child(player)
		_foley.append(player)
	_rip.stream = RIP
	_back.pressed.connect(_navigate_back)
	_picker_skip.pressed.connect(_skip_picker)
	_open_batch.pressed.connect(_select_batch)
	_batch_skip.pressed.connect(_skip_batch)
	_batch_results.continue_requested.connect(_register_batch)
	resized.connect(_layout)
	(_picker_backdrop.material as ShaderMaterial).set_shader_parameter(
		&"mobile_amount", 1.0 if OS.has_feature("mobile") else 0.0)
	_pouch.grabbed.connect(_on_grabbed)
	_pouch.rip_progress.connect(_on_rip_progress)
	_pouch.tear_released.connect(_on_released)
	_pouch.reveal_requested.connect(_on_reveal)
	_album.registration_catalog_shown.connect(_on_registration_catalog_shown)
	_album.registration_finished.connect(_on_registration_finished)
	_album.continue_requested.connect(_resume_or_pick)
	_layout()


func open(batch := false) -> void:
	_open_packs(CollectionStore.BATCH_PACK_COUNT if batch else 0)


func open_ten() -> void:
	_open_packs(CollectionStore.TEN_PACK_COUNT)


func _open_packs(batch_count: int) -> void:
	show()
	if _carousel == null:
		_make_components()
	elif _result_fade != null:
		_reset_reveal()
	_collection_store = CollectionStore.new(collection_directory)
	_resume_or_pick(batch_count)


func set_light_theme(light: bool, skin: Theme) -> void:
	_light_theme = light
	if light:
		theme = PICKER_THEME
	else:
		var dark := PICKER_THEME.duplicate() as Theme
		for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
			dark.set_stylebox(state, PICKER_ICON_BUTTON, skin.get_stylebox(state, &"Button"))
		var foreground := skin.get_color(&"font_color", &"Button")
		for state: StringName in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color",
				&"icon_hover_pressed_color", &"icon_focus_color"]:
			dark.set_color(state, PICKER_ICON_BUTTON, foreground)
		theme = dark
	(_background.material as ShaderMaterial).set_shader_parameter(&"light_theme", light)
	(_picker_backdrop.material as ShaderMaterial).set_shader_parameter(&"dark_theme", not light)
	_picker_hint.add_theme_color_override(&"font_color", Color("#3d5973") if light else Color("#c7dce9"))
	_album.set_light_theme(light)
	_album.set_progress_theme(skin)
	_batch_results.set_light_theme(light, skin)
	for button: Button in [_back, _picker_skip, _batch_skip]:
		PackControls.circle(button, light)
	PackControls.pill(_open_batch, light)
	var tag := PackControls.badge(false)
	tag.set_corner_radius_all(34)
	tag.bg_color.a = 0.74
	_batch_pill.add_theme_stylebox_override(&"panel", tag)
	_batch_label.add_theme_color_override(&"font_color", Color.WHITE)
	_batch_wash.color = Color("#eaf5f8") if light else Color("#253541")
	if _reveal != null:
		_reveal.set_light_theme(light)


func set_transfer_icons(icons: Array[Texture2D]) -> void:
	_album.transfer_icons = icons


func open_collection() -> void:
	_reset_batch()
	_reset_reveal()
	_collection_store = CollectionStore.new(collection_directory)
	_phase = Phase.COLLECTION
	_back.show()
	_receipt_id = ""
	_set_picker_backdrop(false)
	_picker_controls.hide()
	_save_error.hide()
	show()
	_layout()
	_album.browse(_collection_store.owned_counts())


func close() -> void:
	hide()
	_reset_batch()
	_set_picker_backdrop(false)
	_picker_controls.hide()
	_stop_audio()
	_album.reset()
	_save_error.hide()
	_pouch.reset()
	_reset_reveal()
	if _carousel != null:
		_carousel.hide()
	closed.emit()


func _navigate_back() -> void:
	if not _album.close_card_detail():
		close()


func _make_components() -> void:
	_reveal = Reveal.new()
	_reveal.name = "OpenPackReveal"
	_reveal.card_artwork = _card_artwork
	_stage.add_child(_reveal)
	_reveal.set_light_theme(_light_theme)
	_stage.move_child(_reveal, _pouch.get_index())
	_reveal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reveal.collect_requested.connect(_on_collect_requested)
	_reveal.first_card_settled.connect(_on_first_card_settled)
	_reveal.pack_revealed.connect(_on_batch_pack_revealed)
	_reveal.haul_shown.connect(_on_haul_shown)
	_carousel = Carousel.new()
	_carousel.name = "OpenPackCarousel"
	_carousel.draw_backdrop = false
	# Keep input and tear coordinates in the safe column. Only the carousel art bleeds past it.
	add_child(_carousel)
	move_child(_carousel, _stage.get_index() + 1)
	_carousel.intro_finished.connect(_picker_hint.show)
	_carousel.selection_started.connect(_picker_controls.hide)
	_carousel.landed.connect(_on_land)
	_carousel.selected.connect(_on_selected)
	_layout()


func _resume_or_pick(batch_count := 0) -> void:
	var receipt := _collection_store.resume_receipt()
	if receipt.is_empty():
		_show_picker(batch_count)
		return
	_stop_audio()
	_reset_batch()
	_album.reset()
	_save_error.hide()
	_pouch.reset()
	_carousel.hide()
	_set_picker_backdrop(false)
	_picker_controls.hide()
	_receipt_id = str(receipt["id"])
	_registration = _collection_store.registration_snapshot(_receipt_id)
	_play_music(OPEN_MUSIC)
	if receipt.has("packs"):
		_batch_ids.assign(receipt.packs)
		_batch_index = int(receipt.viewed_packs)
		if _batch_index < _batch_ids.size():
			_show_batch_pack()
		else:
			_show_batch_results()
		return
	_reveal.prepare_pack(Booster.cards_from_receipt(receipt["card_ids"]))
	_phase = Phase.REVEAL
	_back.show()
	_layout()
	_reveal.show_cards(_registration.before)


func _show_picker(batch_count := 0) -> void:
	_stop_audio()
	_reset_batch()
	_album.reset()
	_save_error.hide()
	_pouch.reset()
	_receipt_id = ""
	_phase = Phase.PICKING
	_back.show()
	_layout()
	_tier = _reveal.prepare_pack()
	if batch_count > 0:
		_prepare_batch(batch_count)
		_on_selected()
		return
	_set_picker_backdrop(true)
	_carousel.show()
	_carousel.configure_intro(picker_intro_pack_interval, picker_intro_flight_duration, picker_intro_settle_duration)
	var animate_intro := _first_picker and picker_intro_enabled
	_carousel.reset(animate_intro)
	_picker_hint.visible = not animate_intro
	_picker_controls.show()
	_first_picker = false
	_play_music(PICK_MUSIC)


func _skip_picker() -> void:
	if _phase == Phase.PICKING and _picker_controls.is_visible_in_tree():
		_on_selected()


func _select_batch() -> void:
	if _phase != Phase.PICKING or not _picker_controls.is_visible_in_tree():
		return
	_prepare_batch()
	if not _carousel.select_focused():
		_on_selected()


func _prepare_batch(pack_count := CollectionStore.BATCH_PACK_COUNT) -> void:
	_batch_ids.append(_ids_for(_reveal.get_cards()))
	for index in range(1, pack_count):
		_batch_ids.append(_ids_for(Booster.build_booster()))


func _ids_for(cards: Array[Dictionary]) -> Array[String]:
	var ids: Array[String] = []
	for card in cards:
		ids.append(str(card.id))
	return ids


func _on_land() -> void:
	if not visible or _phase != Phase.PICKING:
		return
	_picker_controls.hide()
	_phase = Phase.HANDOFF
	_stage.clip_contents = false
	_back.hide()
	_receipt_id = _collection_store.new_receipt_id()
	var light_background: bool = (_background.material as ShaderMaterial).get_shader_parameter(&"light_theme") == true
	_pouch.set_guide_light_theme(light_background)
	_pouch.arm(_tier, not _has_torn)
	_pouch.set_batch_size(_batch_ids.size())
	_picker_fade = create_tween()
	var fade := _picker_fade.tween_property(_picker_backdrop, "modulate:a", 0.0, Carousel.DISSOLVE_TIME)
	fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_play_music(OPEN_MUSIC)


func _on_selected() -> void:
	if not visible:
		return
	if _phase == Phase.PICKING:
		_on_land()
	if _phase != Phase.HANDOFF:
		return
	_set_picker_backdrop(false)
	_carousel.hide()
	_phase = Phase.TEARING
	_pouch.enable_tear()


func _on_grabbed() -> void:
	_save_error.hide()
	_reveal.peek_cards(_pouch.pack_rect)
	_play_foley(GRAB, -2.0)


func _on_rip_progress(strength: float) -> void:
	if strength <= 0.0:
		_rip.stop()
		return
	_rip.volume_db = MIX_REFERENCE_DB + lerpf(-6.0, -1.0, strength)
	if not _rip.playing:
		_rip.play()


func _on_released(success: bool, strength: float) -> void:
	_rip.stop()
	if success:
		if _phase != Phase.TEARING:
			return
		var cards := _reveal.get_cards()
		var saved := _collection_store.commit(_receipt_id, _ids_for(cards)) if _batch_ids.is_empty() \
			else _collection_store.commit_batch(_receipt_id, _batch_ids)
		if saved != OK:
			_reveal.prepare_pack(cards)
			_pouch.arm(_tier, false)
			_pouch.set_batch_size(_batch_ids.size())
			_pouch.enable_tear()
			_save_error.text = TextCatalog.get_ui_text(&"openpack.album.save_failed")
			_save_error.show()
			return
		_registration = _collection_store.registration_snapshot(_receipt_id)
		_phase = Phase.OPENING
		_has_torn = true
		_play_foley(SNAP, lerpf(-3.0, -1.0, strength))
		get_node("/root/AppSettings").vibrate(18, 0.35)
	else:
		_play_foley(RESEAL, -11.0)


func _on_reveal() -> void:
	if visible and _phase == Phase.OPENING:
		_stage.clip_contents = true
		if _batch_ids.is_empty():
			_phase = Phase.REVEAL
			_reveal.show_cards(_registration.before, _pouch.open_mouth_position())
		else:
			_show_batch_pack(true)


func _on_collect_requested() -> void:
	if _phase != Phase.REVEAL or _receipt_id.is_empty() or not _batch_ids.is_empty():
		return
	_start_registration(_reveal.get_cards())


func _start_registration(cards: Array[Dictionary]) -> void:
	_phase = Phase.REGISTERING
	_layout()
	_batch_controls.hide()
	_stop_batch_transition()
	_batch_wash.hide()
	if _reveal.visible:
		_result_fade = create_tween()
		_result_fade.tween_property(_reveal, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_SINE)
		_result_fade.tween_callback(_finish_result_fade)
	_album.register_pack(cards, _registration.before, _registration.after,
		_registration.awards, _registration.milestones)


func _show_batch_pack(reuse_preview := false) -> void:
	_phase = Phase.REVEAL
	if not reuse_preview:
		_reveal.prepare_pack(Booster.cards_from_receipt(_batch_ids[_batch_index]))
	var seen: Dictionary = _registration.before.duplicate()
	for index in _batch_index:
		for id: String in _batch_ids[index]:
			seen[id] = int(seen.get(id, 0)) + 1
	_batch_controls.show()
	_batch_pill.hide()
	_batch_label.text = TextCatalog.get_ui_text(&"openpack.batch.index") % (_batch_index + 1)
	_layout()
	_reveal.show_cards(seen, Vector2.INF, true)


func _on_first_card_settled() -> void:
	if _phase != Phase.REVEAL:
		return
	_back.show()
	_batch_controls.show()
	if _batch_ids.is_empty():
		return
	_batch_pill.show()
	_batch_pill.modulate.a = 0.0
	_batch_pill.offset_transform_enabled = true
	_batch_pill.offset_transform_visual_only = true
	_batch_pill.offset_transform_position = Vector2(-35, 0)
	_batch_label_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_batch_label_motion.tween_property(_batch_pill, ^"offset_transform_position", Vector2.ZERO, 0.20)
	_batch_label_motion.tween_property(_batch_pill, ^"modulate:a", 1.0, 0.18)
	_batch_label_motion.chain().tween_interval(0.72)
	_batch_label_motion.chain().tween_property(_batch_pill, ^"modulate:a", 0.0, 0.18)
	_batch_label_motion.chain().tween_callback(_batch_pill.hide)


func _on_batch_pack_revealed() -> void:
	if _phase != Phase.REVEAL or _batch_ids.is_empty():
		return
	_phase = Phase.BATCH_TRANSITION
	_batch_index += 1
	_save_batch_checkpoint()
	_hide_batch_label()
	_batch_transition = create_tween()
	if _batch_index < _batch_ids.size():
		_batch_transition.tween_interval(BATCH_CARD_GAP)
		_batch_transition.tween_callback(_show_batch_pack)
	else:
		_batch_controls.hide()
		_back.hide()
		_batch_wash.show()
		_batch_wash.modulate.a = 0.0
		_batch_transition.tween_interval(0.30)
		_batch_transition.tween_property(_batch_wash, ^"modulate:a", 1.0, 0.33).set_trans(Tween.TRANS_SINE)
		_batch_transition.tween_interval(BATCH_RESULTS_GAP - 0.63)
		_batch_transition.tween_callback(_show_batch_results)


func _on_haul_shown() -> void:
	if _phase != Phase.REVEAL or not _batch_ids.is_empty():
		return
	_batch_controls.hide()
	_batch_wash.show()
	_batch_wash.modulate.a = 0.0
	_batch_transition = create_tween()
	_batch_transition.tween_property(_batch_wash, ^"modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_SINE)


func _skip_batch() -> void:
	if _phase not in [Phase.REVEAL, Phase.BATCH_TRANSITION] or not _batch_controls.is_visible_in_tree():
		return
	if _batch_ids.is_empty():
		_reveal.skip_to_haul()
		return
	_batch_index = _batch_ids.size()
	_save_batch_checkpoint()
	_show_batch_results()


func _save_batch_checkpoint() -> void:
	if _collection_store.mark_batch_viewed(_receipt_id, _batch_index) != OK:
		_save_error.text = TextCatalog.get_ui_text(&"openpack.batch.resume_failed")
		_save_error.show()


func _show_batch_results() -> void:
	_stop_batch_transition()
	_hide_batch_label()
	_phase = Phase.BATCH_RESULTS
	_back.hide()
	_batch_controls.hide()
	_reset_reveal()
	_layout()
	var cards: Array[Array] = []
	for ids in _batch_ids:
		cards.append(Booster.cards_from_receipt(ids))
	_batch_results.present(cards, _registration.before)
	_batch_results.modulate.a = 0.0
	_batch_transition = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	_batch_transition.tween_property(_batch_results, ^"modulate:a", 1.0, 0.24)
	if _batch_wash.visible:
		_batch_transition.tween_property(_batch_wash, ^"modulate:a", 0.0, 0.24)
		_batch_transition.chain().tween_callback(_batch_wash.hide)


func _register_batch() -> void:
	if _phase != Phase.BATCH_RESULTS:
		return
	_stop_batch_transition()
	_batch_results.reset()
	_batch_wash.hide()
	var cards: Array[Dictionary] = []
	for ids in _batch_ids:
		cards.append_array(Booster.cards_from_receipt(ids))
	_start_registration(cards)


func _hide_batch_label() -> void:
	if _batch_label_motion != null:
		_batch_label_motion.kill()
		_batch_label_motion = null
	_batch_pill.hide()


func _stop_batch_transition() -> void:
	if _batch_transition != null:
		_batch_transition.kill()
		_batch_transition = null


func _reset_batch() -> void:
	_stage.clip_contents = true
	_stop_batch_transition()
	_hide_batch_label()
	_batch_wash.hide()
	_batch_controls.hide()
	_batch_results.reset()
	_batch_ids.clear()
	_batch_index = 0


func _finish_result_fade() -> void:
	_result_fade = null
	_reset_reveal()


func _reset_reveal() -> void:
	if _result_fade != null:
		_result_fade.kill()
		_result_fade = null
	if _reveal != null:
		_reveal.reset()
		_reveal.modulate.a = 1.0


func _on_registration_catalog_shown() -> void:
	if _phase == Phase.REGISTERING:
		_back.hide()
		_layout()


func _on_registration_finished() -> void:
	if _phase != Phase.REGISTERING:
		return
	if _result_fade != null:
		_reset_reveal()
	if _collection_store.mark_presented(_receipt_id) != OK:
		_save_error.text = TextCatalog.get_ui_text(&"openpack.album.save_failed")
		_save_error.show()
		_album.retry_confirmation()
		return
	_phase = Phase.COLLECTION


func _layout() -> void:
	var screen := size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	var safe := _safe_rect(screen)
	var units := minf(1.0, minf(screen.x / DESIGN_SIZE.x, screen.y / DESIGN_SIZE.y))
	var header_top := safe.position.y + VERTICAL_MARGIN * units
	var header_minimum := maxf(_header.get_combined_minimum_size().y, _back.get_combined_minimum_size().y)
	var header_height := maxf(HEADER_HEIGHT * units, header_minimum)
	var registration_page := not _back.visible and _phase in [Phase.REGISTERING, Phase.COLLECTION, Phase.BATCH_RESULTS]
	var stage_top := header_top if registration_page else header_top + header_height + HEADER_GAP * units
	var stage_height := maxf(0.0, safe.end.y - VERTICAL_MARGIN * units - stage_top)
	var width := minf(minf(CONTENT_WIDTH * units, safe.size.x), stage_height * MAX_PORTRAIT_ASPECT)
	var left := safe.get_center().x - width * 0.5
	var stage_rect := Rect2(left, stage_top, width, stage_height)
	_header.position = Vector2(left, header_top)
	_header.size = Vector2(width, header_height)
	_picker_controls.position = Vector2(left, safe.position.y)
	_picker_controls.size = Vector2(width, safe.size.y - VERTICAL_MARGIN * units)
	_batch_controls.position = stage_rect.position
	_batch_controls.size = stage_rect.size
	if _stage.get_rect() != stage_rect:
		_pouch.cancel_drag()
		_stage.position = stage_rect.position
		_stage.size = stage_rect.size
	if _carousel != null:
		_carousel.position = stage_rect.position
		_carousel.size = stage_rect.size
		_carousel.set_side_margin(minf(maxf(left, screen.x - stage_rect.end.x), width * 0.25))
	var background := _background.material as ShaderMaterial
	background.set_shader_parameter(&"viewport_size", screen)
	background.set_shader_parameter(&"registration_header", _phase == Phase.COLLECTION or (
		registration_page and _phase == Phase.REGISTERING))
	background.set_shader_parameter(&"results", _phase == Phase.BATCH_RESULTS)
	background.set_shader_parameter(&"transferring", _phase == Phase.REGISTERING and _back.visible)
	(_picker_backdrop.material as ShaderMaterial).set_shader_parameter(&"view_aspect", screen.x / screen.y)
	_layout_pouch(stage_rect.size)


func _safe_rect(screen: Vector2) -> Rect2:
	var screen_rect := Rect2(Vector2.ZERO, screen)
	if not OS.has_feature("mobile"):
		return screen_rect
	var display_safe := DisplayServer.get_display_safe_area()
	if not display_safe.has_area():
		return screen_rect
	var to_local := get_screen_transform().affine_inverse()
	var safe_begin := to_local * Vector2(display_safe.position)
	var safe_end := to_local * Vector2(display_safe.end)
	var clipped := screen_rect.intersection(Rect2(safe_begin, safe_end - safe_begin))
	return clipped if clipped.has_area() else screen_rect


func _layout_pouch(stage_size: Vector2) -> void:
	if stage_size.x <= 0.0 or stage_size.y <= 0.0:
		return
	var aspect := float(PACK_ART.get_height()) / PACK_ART.get_width()
	var box_width := minf(stage_size.x * CLOSEUP_WIDTH_FRACTION, stage_size.y * CLOSEUP_MAX_HEIGHT_FRACTION / aspect)
	var box_size := Vector2(box_width, box_width * aspect)
	var top := stage_size.y - box_size.y * (1.0 - CLOSEUP_BOTTOM_CROP)
	_pouch.pack_rect = Rect2(Vector2((stage_size.x - box_size.x) * 0.5, top), box_size)
	_pouch.queue_redraw()
	if _carousel != null:
		_carousel.handoff_rect = _pouch.pack_rect
	if _reveal != null and _reveal.visible and _phase in [Phase.TEARING, Phase.OPENING]:
		_reveal.peek_cards(_pouch.pack_rect)


func _set_picker_backdrop(enabled: bool) -> void:
	if _picker_fade != null:
		_picker_fade.kill()
		_picker_fade = null
	_picker_backdrop.modulate.a = 1.0
	_picker_backdrop.visible = enabled


func _play_music(stream: AudioStreamMP3) -> void:
	var loop := stream.duplicate() as AudioStreamMP3
	loop.loop = true
	_music.stream = loop
	_music.volume_db = MIX_REFERENCE_DB - 9.0
	_music.play()


func _play_foley(stream: AudioStream, volume_offset: float) -> void:
	var player := _foley[_sound_index]
	_sound_index = (_sound_index + 1) % _foley.size()
	player.stream = stream
	player.volume_db = MIX_REFERENCE_DB + volume_offset
	player.play()


func _stop_audio() -> void:
	_music.stop()
	_rip.stop()
	for player in _foley:
		player.stop()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		_navigate_back()
		get_viewport().set_input_as_handled()
