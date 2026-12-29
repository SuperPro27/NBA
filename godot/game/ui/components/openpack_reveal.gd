extends Control

signal collect_requested
signal first_card_settled
signal haul_shown
signal pack_revealed

## OpenPack card rendering and effects with CCG's five-card opening flow.
const TextCatalog := preload("res://game/core/text_catalog.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
const CardArtwork := preload("res://game/cards/openpack_card_artwork.gd")
const CardPreview := preload("res://game/cards/card_preview.gd")
const Interaction := preload("res://game/ui/components/collection_interaction.gd")
const PackControls := preload("res://game/ui/components/pack_controls.gd")
const Inspection := preload("res://game/ui/components/openpack_card_inspection.gd")
const StackRenderer := preload("res://game/ui/components/openpack_stack_renderer.gd")
const CARD_SCENE := preload("res://game/cards/card_preview.tscn")
const CARD_ASPECT := 63.0 / 88.0
const CARD_FILL := Inspection.CARD_FILL
const CARD_SHADOW := Color("#496780", 0.095)
const GRID_SHADOW := Color("#436685", 0.18)
const FIRST_CARD_SECONDS := 0.61
const BATCH_EXIT_SECONDS := 0.23
const EXIT_SECONDS := 0.15
const HAUL_FADE_DELAY := 0.18
const HAUL_FADE_SECONDS := 0.22
const HINT_DELAY := 0.80
const HINT_PERIOD := 2.9
const HINT_STAGGER := 0.22
const HINT_DURATION := 0.40
const TURN_EXIT_SECONDS := 0.14
const NEXT_SETTLE_SECONDS := 0.16
const RETURN_SECONDS := 0.16
const SWIPE_THRESHOLD := 0.22
const TAP_SLOP := 7.0
const HOLD_SECONDS := 0.16
const BADGE_RADIUS := 22.0
const BADGE_STRIDE := 56.0
const BADGE_SHINE_SECONDS := 0.63
const BADGE_DELAY := 0.17
const TURN_BADGE_DELAY := 0.035
const BADGE_STAGGER := 0.084
const DOUBLE_DIAMOND_STAGGER := 0.100
const BADGE_COUNTS := [1, 2, 3, 4, 2, 3, 1, 2, 3, 4]
const STAR_BADGE_TIER := 6
const BADGE_CUES := {
	"badge_diamond": preload("res://assets/audio/sfx/pack_opening/reference_rarity_diamond.wav"),
	"badge_star": preload("res://assets/audio/sfx/pack_opening/reference_rarity_star.wav"),
	"badge_star_finish": preload("res://assets/audio/sfx/pack_opening/reference_rarity_star_finish.wav"),
}
const RARE_TIER := 4
const BURST_COUNT := [28, 46, 64, 86, 106, 126]
const FLASH_ALPHA := [0.32, 0.50, 0.62, 0.74, 0.85, 0.95]
const RAY_ALPHA := [0.0, 0.40, 0.55, 0.70, 0.85, 0.95]
const NO_POINTER := -2
const MOUSE_POINTER := -1

enum State { SEALED, PEEKING, REVEALING, ANTICIPATING, HAUL, COLLECTING }
enum Drag { TAP, RIGHT, INSPECT }

@export_group("Reveal Stack")
@export_range(18.0, 45.0, 0.5) var inspection_fov := Inspection.DEFAULT_FOV:
	set(value):
		inspection_fov = value
		for material in _materials:
			material.set_shader_parameter(&"reference_fov", value)
@export_range(0.40, 1.20, 0.01) var inspection_tilt_strength := Inspection.DEFAULT_TILT_STRENGTH:
	set(value):
		inspection_tilt_strength = value
		for material in _materials:
			material.set_shader_parameter(&"reference_tilt_strength", value)
## Thickness and spacing are measured against the normalized height of the card.
@export_range(0.012, 0.065, 0.001) var inspection_card_thickness := Inspection.DEFAULT_THICKNESS
@export_range(0.0, 0.048, 0.001) var inspection_card_spacing := Inspection.DEFAULT_SPACING

var card_artwork: CardArtwork

var _state := State.SEALED
var _continuous := false
var _first_settled := false
var _cards: Array[Dictionary] = []
var _new_card_badges: Dictionary[int, Label] = {}
var _haul_copies: Array[Label] = []
var _previews: Array[CardPreview] = []
var _materials: Array[ShaderMaterial] = []
var _audio: Dictionary = {}
var _sound_volume := 0.85
var _deck: Control
var _remaining_stack: StackRenderer
var _rarity_badge: Control
var _pointer_guide: Control
var _swipe_hint: Control
var _hint_time := 0.0
var _heading: HBoxContainer
var _divider: TextureRect
var _caption: Label
var _rarity_label: Label
var _stamp: Label
var _collect: Button
var _flash: ColorRect
var _glow: GradientTexture2D
var _silver: GradientTexture2D
var _prism: GradientTexture2D
var _pack_rect := Rect2()
var _card_size := Vector2.ZERO
var _center := Vector2.ZERO
var _units := 3.0
var _index := 0
var _peak_tier := 0
var _pointer := NO_POINTER
var _press_position := Vector2.ZERO
var _press_elapsed := 0.0
var _drag := Drag.TAP
var _tilt_goal := Vector2.ZERO
var _tilt := Vector2.ZERO
var _pointer_uv := Vector2(0.5, 0.5)
var _pointer_goal := Vector2(0.5, 0.5)
var _pointer_on_stage := Vector2.ZERO
var _light_amount := 0.0
var _light_goal := 0.0
var _stack_amount := 0.0
var _stack_goal := 0.0
var _stack_side := 1.0
var _badge_elapsed := 0.0
var _badge_marks_played := 0
var _cue_tier := 0
var _rare_glow := 0.0
var _effect_time := 0.0
var _particles: Array[Vector3] = []
var _layout_tween: Tween
var _phase_tween: Tween
var _effect_tween: Tween


func _ready() -> void:
	if card_artwork == null:
		card_artwork = CardArtwork.new()
		add_child(card_artwork)
	card_artwork.face_ready.connect(_on_face_ready)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_controls()
	resized.connect(_resize_controls)
	mouse_exited.connect(_end_hover)
	set_process(false)
	set_process_input(false)
	hide()


func prepare_pack(saved_cards: Array[Dictionary] = []) -> int:
	var prepared: Array[Dictionary] = saved_cards.duplicate(true)
	reset()
	_cards = Booster.build_booster() if prepared.is_empty() else prepared
	for card in _cards:
		_peak_tier = maxi(_peak_tier, Booster.tier_of(card))
	for index in _cards.size():
		var card := _cards[index]
		var preview: CardPreview = CARD_SCENE.instantiate()
		preview.name = "PulledCard%d" % (index + 1)
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.drop_shadow = CARD_SHADOW
		preview.hide()
		_deck.add_child(preview)
		_previews.append(preview)
		_materials.append((preview.get_node("Surface") as ColorRect).material as ShaderMaterial)
		var cached := card_artwork.get_cached_face(str(card.get("id", "")))
		_apply_face(index, cached if cached != null else Booster.load_card_face(card, true))
		card_artwork.request_face(card)
	_remaining_stack.track_cards(_cards, func(index: int) -> Texture2D: return _previews[index].card_face)
	return _peak_tier


func get_cards() -> Array[Dictionary]:
	return _cards.duplicate(true)


func peek_cards(pack_rect: Rect2) -> void:
	if _cards.is_empty():
		return
	_pack_rect = pack_rect
	if _state == State.SEALED:
		_state = State.PEEKING
		show()
	_resize_controls()


func show_cards(previously_owned: Dictionary = {}, mouth := Vector2.INF, continuous := false) -> void:
	if _cards.is_empty() or _state not in [State.SEALED, State.PEEKING]:
		return
	_continuous = continuous
	_prepare_badges(previously_owned)
	_state = State.PEEKING
	_resize_controls()
	_state = State.ANTICIPATING
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	show()
	grab_focus()
	set_process(true)
	_enter_first_card(mouth)
	queue_redraw()


func skip_to_haul() -> void:
	if _continuous or not _first_settled or _state not in [State.REVEALING, State.ANTICIPATING]:
		return
	# A turn or a final exit may still own the deck and have a callback pending.
	if _phase_tween != null:
		_phase_tween.kill()
	_release_capture()
	_clear_inspection()
	for value in _audio.values():
		(value as AudioStreamPlayer).stop()
	_show_haul()


func set_sound_volume(volume: float) -> void:
	_sound_volume = clampf(volume, 0.0, 1.0)
	for value in _audio.values():
		var cue := value as AudioStreamPlayer
		cue.volume_db = _cue_volume(float(cue.get_meta(&"base_gain", 0.0)))


func reset() -> void:
	if not is_node_ready():
		return
	for tween in [_layout_tween, _phase_tween, _effect_tween]:
		if tween != null:
			tween.kill()
	for value in _audio.values():
		(value as AudioStreamPlayer).stop()
	_rarity_badge.hide()
	if _rarity_badge.get_parent() != _deck:
		_rarity_badge.reparent(_deck, false)
	_clear_inspection()
	_new_card_badges.clear()
	_haul_copies.clear()
	_deck.modulate.a = 1.0
	for preview in _previews:
		_deck.remove_child(preview)
		preview.queue_free()
	_previews.clear()
	_materials.clear()
	_cards.clear()
	_pack_rect = Rect2()
	_state = State.SEALED
	_continuous = false
	_first_settled = false
	_hint_time = 0.0
	_swipe_hint.hide()
	_index = 0
	_peak_tier = 0
	_rare_glow = 0.0
	_effect_time = 0.0
	_particles.clear()
	_pointer = NO_POINTER
	_drag = Drag.TAP
	_press_elapsed = 0.0
	_badge_elapsed = 0.0
	_badge_marks_played = 0
	_heading.hide()
	_divider.hide()
	_stamp.hide()
	_collect.hide()
	Interaction.reset_press(_collect)
	_collect.disabled = false
	_flash.modulate.a = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	set_process_input(false)
	hide()
	queue_redraw()


func _build_controls() -> void:
	var ring := Gradient.new()
	ring.offsets = PackedFloat32Array([0.0, 0.38, 1.0])
	ring.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.48), Color(1, 1, 1, 0)])
	_glow = GradientTexture2D.new()
	_glow.gradient = ring
	_glow.width = 192
	_glow.height = 192
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_silver = _badge_finish(PackedColorArray([Color("#747580"), Color("#b0b2b5"), Color.WHITE,
		Color("#8c8b91"), Color("#e8e9ef"), Color.WHITE, Color("#717681")]))
	_prism = _badge_finish(PackedColorArray([Color("#ff733e"), Color("#ffec67"), Color("#ff4ae1"),
		Color("#b024da"), Color("#21e9fc"), Color("#33ef9e"), Color("#ffee72")]))
	_deck = Control.new()
	_deck.name = "Deck"
	_deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_deck)
	_remaining_stack = StackRenderer.new()
	_remaining_stack.name = "RemainingStack"
	_remaining_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck.add_child(_remaining_stack)
	_remaining_stack.hide()
	_rarity_badge = _make_drawing("RarityBadge", _draw_rarity_badge, _deck)
	_swipe_hint = _make_drawing("SwipeHint", _draw_swipe_hint, self)
	_pointer_guide = _make_drawing("PointerGuide", _draw_pointer_guide, self)

	_flash = ColorRect.new()
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.modulate.a = 0.0
	add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_heading = HBoxContainer.new()
	_heading.name = "HaulHeading"
	_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heading.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_heading)
	_heading.hide()
	_caption = _make_label(TextCatalog.get_ui_text(&"openpack.result"), _heading)
	_rarity_label = _make_label("", _heading)
	_rarity_label.theme_type_variation = &"OpenPackTitle"
	_divider = _make_divider()
	_stamp = _make_label("", self)
	_stamp.theme_type_variation = &"OpenPackTitle"
	_stamp.hide()

	_collect = Button.new()
	_collect.name = "Collect"
	_collect.text = TextCatalog.get_ui_text(&"openpack.collect")
	add_child(_collect)
	Interaction.bind_reference_press(_collect)
	_collect.pressed.connect(_collect_pack)
	set_light_theme(false)
	_collect.hide()


func _badge_finish(colors: PackedColorArray) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.width = 96
	texture.height = 96
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array([0.0, 0.24, 0.37, 0.53, 0.67, 0.79, 1.0])
	texture.gradient.colors = colors
	texture.fill_to = Vector2.ONE
	return texture


func _make_drawing(node_name: String, draw_content: Callable, parent: Control) -> Control:
	var canvas := Control.new()
	canvas.name = node_name
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(draw_content)
	parent.add_child(canvas)
	canvas.hide()
	return canvas


func set_light_theme(light: bool) -> void:
	PackControls.pill(_collect, light)
	_caption.add_theme_color_override(&"font_color", Color("#45616e") if light else Color("#9aa3b2"))
	var shadow := Color(1.0, 1.0, 1.0, 0.48) if light else Color("#24202c")
	for label in [_caption, _rarity_label, _stamp]:
		label.add_theme_color_override(&"font_shadow_color", shadow)


func _make_divider() -> TextureRect:
	var spectrum := Gradient.new()
	spectrum.offsets = PackedFloat32Array([0.0, 0.05, 0.30, 0.52, 0.80, 0.95, 1.0])
	spectrum.colors = PackedColorArray([Color("#ffa35e", 0.0), Color("#fa994d"), Color("#e375b8"),
		Color("#ad91f2"), Color("#6ebff5"), Color("#57e0d9"), Color("#57e0d9", 0.0)])
	var texture := GradientTexture1D.new()
	texture.gradient = spectrum
	var divider := TextureRect.new()
	divider.name = "HaulDivider"
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	divider.texture = texture
	add_child(divider)
	divider.hide()
	return divider


func _make_label(text: String, parent: Control) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override(&"shadow_offset_y", 2)
	parent.add_child(label)
	return label


func _prepare_badges(previously_owned: Dictionary) -> void:
	var seen := previously_owned.duplicate()
	for i in _cards.size():
		var id := str(_cards[i].get("id", ""))
		var copies := int(seen.get(id, 0)) + 1
		seen[id] = copies
		if not _continuous:
			var text := TextCatalog.get_ui_text(&"openpack.album.copies") % copies
			_haul_copies.append(_make_badge(i, "HaulCopies%d" % i, text, false))
		if not id.is_empty() and copies == 1:
			_new_card_badges[i] = _make_badge(i, "NewCardBadge", TextCatalog.get_ui_text(&"openpack.new_card"), true)


func _make_badge(index: int, node_name: String, text: String, fresh: bool) -> Label:
	var badge := Label.new()
	badge.name = node_name
	badge.text = text
	badge.theme_type_variation = &"OpenPackTitle"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_color_override(&"font_color", Color.WHITE)
	badge.add_theme_stylebox_override(&"normal", PackControls.badge(fresh))
	_previews[index].add_child(badge)
	badge.hide()
	return badge


func _resize_controls() -> void:
	if not is_instance_valid(_deck) or size.x <= 0.0 or size.y <= 0.0:
		return
	_units = minf(size.x / 375.0, size.y / 812.0)
	var width := minf(size.x * 0.80, size.y * 0.66 * CARD_ASPECT)
	_center = size * 0.5 - Vector2(0, 11.25 * _units)
	_card_size = Vector2(width, width / CARD_ASPECT) / CARD_FILL
	for preview in _previews:
		preview.size = _card_size
		preview.pivot_offset = _card_size * 0.5
	_fit_card_faces.call_deferred()
	var safe_bottom := 0.0
	var safe_top := 0.0
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		if safe.has_area():
			var to_local := get_screen_transform().affine_inverse()
			safe_top = maxf(0.0, (to_local * Vector2(safe.position)).y)
			safe_bottom = maxf(0.0, size.y - (to_local * Vector2(safe.end)).y)
	_caption.add_theme_font_size_override(&"font_size", roundi(16.0 * _units))
	_rarity_label.add_theme_font_size_override(&"font_size", roundi(16.0 * _units))
	_heading.add_theme_constant_override(&"separation", roundi(10.0 * _units))
	_heading.position = Vector2(0, safe_top)
	_heading.size = Vector2(size.x, 35.0 * _units)
	_divider.position = Vector2(0, safe_top + 39.0 * _units)
	_divider.size = Vector2(size.x, maxf(1.0, 2.5 * _units))
	_stamp.add_theme_font_size_override(&"font_size", roundi(22.0 * _units))
	var card_bottom := _center.y + _card_size.y * CARD_FILL * 0.5
	_stamp.position = Vector2(0, card_bottom + 10.0 * _units)
	_stamp.size = Vector2(size.x, 36.0 * _units)
	_collect.add_theme_font_size_override(&"font_size", roundi(15.0 * _units))
	_collect.size = Vector2(158, 44) * _units
	_collect.position = Vector2((size.x - _collect.size.x) * 0.5,
		size.y - safe_bottom - 12.0 * _units - _collect.size.y)
	if _state in [State.HAUL, State.COLLECTING]:
		_stop_layout_tween()
		_layout_haul()
	elif _state == State.REVEALING:
		_release_capture()
		_reset_tilt()
		_stop_layout_tween()
		_place_single(_index)
		_show_new_card_badge(_index)
		_layout_rarity_badge()
	elif _state == State.ANTICIPATING and _index + 1 < _previews.size() \
			and _previews[_index + 1].visible:
		_phase_tween.kill()
		_activate_card(_index + 1)
	queue_redraw()


func _fit_card_faces() -> void:
	# The reveal has a fixed viewport proportion, including with bundled thumbnails.
	for material in _materials:
		material.set_shader_parameter(&"card_fill", CARD_FILL)


func _show_new_card_badge(index: int, in_grid := false) -> void:
	var badge: Label = _new_card_badges.get(index)
	if badge == null:
		return
	badge.add_theme_font_size_override(&"font_size", roundi(15.0 * _units))
	badge.size = Vector2(53.0, 25.0) * _units
	var inverse_scale := 1.0 / _previews[index].scale.x
	badge.scale = Vector2.ONE * inverse_scale * (0.58 if in_grid else 1.0)
	var face_origin := _card_size * (1.0 - CARD_FILL) * 0.5
	badge.position = face_origin - Vector2.ONE * 2.0 * _units * inverse_scale
	badge.position.y -= badge.size.y * badge.scale.y
	badge.modulate.a = 1.0
	badge.show()


func _show_haul_copies(index: int) -> void:
	var badge := _haul_copies[index]
	var inverse_scale := 1.0 / _previews[index].scale.x
	badge.add_theme_font_size_override(&"font_size", roundi(11.0 * _units))
	badge.size = Vector2(54.0, 17.0) * _units
	badge.scale = Vector2.ONE * inverse_scale
	var bottom_left := _card_size * Vector2(1.0 - CARD_FILL, 1.0 + CARD_FILL) * 0.5
	badge.position = bottom_left + Vector2(-_units, _units - badge.size.y) * inverse_scale
	badge.show()


func _apply_face(index: int, texture: Texture2D) -> void:
	var tier := Booster.tier_of(_cards[index])
	Inspection.apply_style(_previews[index], _materials[index], texture, tier, inspection_fov, inspection_tilt_strength)
	if _state == State.REVEALING and index == _index:
		_write_tilt(_materials[index], _tilt, _pointer_uv, _light_amount)


func _on_face_ready(card_id: String, texture: Texture2D) -> void:
	if _state in [State.HAUL, State.COLLECTING]:
		return
	for index in _cards.size():
		if _cards[index].get("id") == card_id:
			_apply_face(index, texture)


func _rest_position() -> Vector2:
	return _center - _card_size * 0.5


func _place_single(index: int) -> void:
	for i in _previews.size():
		_previews[i].visible = i == index
		if i != index and _new_card_badges.has(i):
			_new_card_badges[i].hide()
	var card := _previews[index]
	_place_card(card, _rest_position())
	_deck.move_child(card, -1)


func _place_card(card: CardPreview, target: Vector2) -> void:
	card.position = target
	card.scale = Vector2.ONE
	card.rotation = 0.0
	card.modulate.a = 1.0


func _enter_first_card(mouth: Vector2) -> void:
	var from_pouch := _pack_rect.has_area() and mouth.is_finite()
	if not from_pouch and not _continuous:
		_land_first_card()
		return
	_place_single(0)
	var card := _previews[0]
	var fit := 1.0
	var entry_position := Vector2(_rest_position().x, size.y)
	if from_pouch:
		var face := _card_size * CARD_FILL
		fit = minf(1.0, minf(_pack_rect.size.x * 0.92 / face.x, _pack_rect.size.y * 0.78 / face.y))
		var center := mouth + Vector2(0.0, face.y * fit * 0.5 + _units * 3.0)
		entry_position = center - _card_size * 0.5
	var shadow: Vector4 = _materials[0].get_shader_parameter(&"drop_shadow")
	_slide_first_card(0.0, card, entry_position, fit, shadow)
	_cue_tier = _peak_tier
	_phase_tween = create_tween()
	_phase_tween.tween_method(_slide_first_card.bind(card, entry_position, fit, shadow), 0.0, 1.0, FIRST_CARD_SECONDS)
	_phase_tween.tween_callback(_land_first_card)


func _slide_first_card(progress: float, card: CardPreview, entry_position: Vector2, fit: float, shadow: Vector4) -> void:
	var lift := 1.0 - pow(1.0 - progress, 2.4)
	card.position = entry_position.lerp(_rest_position(), lift)
	card.scale = Vector2.ONE * lerpf(fit, 1.0, lift)
	shadow.w *= smoothstep(0.30, 0.92, progress)
	_materials[0].set_shader_parameter(&"drop_shadow", shadow)


func _land_first_card() -> void:
	_activate_card(0)
	_first_settled = true
	first_card_settled.emit()


func _stop_layout_tween() -> void:
	if _layout_tween != null:
		_layout_tween.kill()
		_layout_tween = null


func _advance() -> void:
	if _state != State.REVEALING or _pointer != NO_POINTER:
		return
	var departure_tilt := _tilt
	var stack_exposure := _stack_amount
	var pointer_y := _pointer_uv.y
	_rarity_badge.hide()
	_swipe_hint.hide()
	_state = State.ANTICIPATING
	_stop_layout_tween()
	_clear_hit()
	_clear_inspection()
	var outgoing := _previews[_index]
	var next := _index + 1
	var last_card := next == _cards.size()
	var batch_end := last_card and _continuous
	var exit_seconds := EXIT_SECONDS if last_card else TURN_EXIT_SECONDS
	var half_face := _card_size.x * CARD_FILL * 0.5
	var edge := size.x + half_face - outgoing.pivot_offset.x + 8.0 * _units
	var exit_position := Vector2(maxf(edge, outgoing.position.x), _rest_position().y)
	if batch_end:
		exit_seconds = BATCH_EXIT_SECONDS
		exit_position = Vector2(_rest_position().x, size.y + 8.0 * _units)
	_deck.move_child(outgoing, -1)
	_play_cue("flick-%d" % (_index % 4 + 1), -5.0)
	_phase_tween = create_tween().set_parallel(true)
	_phase_tween.tween_property(outgoing, "position", exit_position, exit_seconds) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN if batch_end else Tween.EASE_OUT)
	_phase_tween.tween_property(_materials[_index], "shader_parameter/hover_strength", 0.0, 0.08)
	var outgoing_badge: Label = _new_card_badges.get(_index)
	if outgoing_badge != null:
		_phase_tween.tween_property(outgoing_badge, "modulate:a", 0.0, 0.07)
	if last_card:
		if batch_end:
			_phase_tween.chain().tween_callback(_finish_pack_reveal)
		else:
			_phase_tween.chain().tween_interval(0.25)
			_phase_tween.chain().tween_callback(_show_haul)
		return

	var incoming := _previews[next]
	_place_card(incoming, _rest_position())
	incoming.show()
	_settle_incoming_card(0.0, next, departure_tilt, stack_exposure, pointer_y)
	_phase_tween.tween_method(_settle_incoming_card.bind(next, departure_tilt, stack_exposure, pointer_y),
		0.0, 1.0, NEXT_SETTLE_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_phase_tween.chain().tween_callback(_activate_card.bind(next))


func _finish_pack_reveal() -> void:
	hide()
	pack_revealed.emit()


func _settle_incoming_card(progress: float, index: int, start_tilt: Vector2, start_exposure: float, pointer_y: float) -> void:
	var tilt := start_tilt * (1.0 - progress)
	var exposure := start_exposure * (1.0 - progress)
	_write_tilt(_materials[index], tilt)
	_write_card_shadow(index, tilt, exposure)
	_remaining_stack.visible = exposure > 0.01 and absf(tilt.x) > 0.02
	if _remaining_stack.visible:
		_remaining_stack.show_pose(_previews[index], index, tilt, pointer_y, exposure)


func _activate_card(next: int) -> void:
	_index = next
	_state = State.REVEALING
	_place_single(_index)
	_show_new_card_badge(_index)
	if _new_card_badges.has(_index):
		_new_card_badges[_index].modulate.a = 0.0
	_cue_tier = Booster.tier_of(_cards[_index])
	_reset_tilt()
	_badge_elapsed = -(BADGE_DELAY if next == 0 else TURN_BADGE_DELAY)
	_badge_marks_played = 0
	_rarity_badge.reparent(_previews[_index], false)
	_rarity_badge.accessibility_name = TextCatalog.get_ui_text(Booster.TIER_TEXT_KEYS[_cue_tier])
	_rarity_badge.modulate.a = 1.0
	_layout_rarity_badge()
	_rarity_badge.show()
	if _cue_tier >= RARE_TIER:
		_show_hit(_cue_tier)
	queue_redraw()


func _show_hit(tier: int) -> void:
	var rule := tier - RARE_TIER
	_cue_tier = tier
	_rare_glow = float(RAY_ALPHA[rule]) * 0.56 + 0.22
	_effect_time = 0.0
	_particles.clear()
	for i in roundi(float(BURST_COUNT[rule]) * 0.45):
		_particles.append(Vector3(randf() * TAU, randf_range(0.25, 1.0), randf_range(0.5, 1.0)))
	_stamp.text = TextCatalog.get_ui_text(Booster.TIER_TEXT_KEYS[tier])
	_stamp.modulate = Color.WHITE
	_stamp.show()
	var color: Color = Booster.TIER_COLORS[tier]
	var flash_peak := float(FLASH_ALPHA[rule]) * 0.47
	_flash.color = Color.WHITE.lerp(color, 0.30)
	_effect_tween = create_tween().set_parallel(true)
	_effect_tween.tween_property(_flash, "modulate:a", flash_peak, 0.04)
	_effect_tween.tween_property(_flash, "modulate:a", 0.0, 0.27) \
		.from(flash_peak).set_delay(0.04).set_ease(Tween.EASE_OUT)
	_effect_tween.tween_property(self, "_rare_glow", 0.0, 0.56).set_delay(0.19)
	_effect_tween.tween_property(_stamp, "modulate:a", 0.0, 0.27).set_delay(0.68)


func _clear_hit() -> void:
	if _effect_tween != null:
		_effect_tween.kill()
	_rare_glow = 0.0
	_flash.modulate.a = 0.0
	_stamp.hide()
	_particles.clear()
	queue_redraw()


func _show_haul() -> void:
	_state = State.HAUL
	set_process(false)
	_rarity_badge.hide()
	_swipe_hint.hide()
	_clear_hit()
	haul_shown.emit()
	_cue_tier = _peak_tier
	_rarity_label.text = TextCatalog.get_ui_text(Booster.TIER_TEXT_KEYS[_cue_tier])
	for index in _cards.size():
		_apply_face(index, Booster.load_card_face(_cards[index]))
	_heading.show()
	_divider.show()
	_collect.show()
	_layout_haul(true)
	_play_cue("conclude", -4.0)


func _layout_haul(animate := false) -> void:
	if _previews.is_empty() or _card_size.x <= 0.0:
		return
	var row_count := 2 if _previews.size() > 3 else 1
	var gap := Vector2(16.0, 26.0) * _units
	var usable_width := size.x - 22.0 * _units
	var face_width := minf((usable_width - gap.x * 2.0) / 3.0,
		(size.y * 0.51 - gap.y * (row_count - 1)) * CARD_ASPECT / row_count)
	var face_height := face_width / CARD_ASPECT
	var grid_scale := Vector2.ONE * (face_width / (_card_size.x * CARD_FILL))
	var row_stride := face_height + gap.y
	if animate:
		_stop_layout_tween()
		_layout_tween = create_tween().set_parallel(true)
		_layout_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_collect.disabled = true
		_layout_tween.tween_callback(_enable_collect).set_delay(HAUL_FADE_DELAY)
	elif _state == State.HAUL and _collect.disabled:
		_enable_collect()
	for item: Control in [_deck, _heading, _divider, _collect]:
		item.modulate.a = 0.0 if animate else 1.0
		if animate:
			_layout_tween.tween_property(item, "modulate:a", 1.0, HAUL_FADE_SECONDS).set_delay(HAUL_FADE_DELAY)
	for i in _previews.size():
		var card := _previews[i]
		var row := 0 if i < 3 else 1
		var column := i - row * 3
		var columns := mini(_previews.size(), 3) if row == 0 else _previews.size() - 3
		var along := (column - (columns - 1) * 0.5) * (face_width + gap.x)
		var down := (row - (row_count - 1) * 0.5) * row_stride
		_place_card(card, _rest_position() + Vector2(along, down))
		card.scale = grid_scale
		card.show()
		_show_new_card_badge(i, true)
		_show_haul_copies(i)
		_write_tilt(_materials[i], Vector2.ZERO)
		Inspection.write_shadow(_materials[i], GRID_SHADOW, Vector2.ZERO, 0.0)
	queue_redraw()


func _enable_collect() -> void:
	_collect.disabled = false
	_collect.grab_focus()


func _collect_pack() -> void:
	if _state != State.HAUL or _collect.disabled:
		return
	_state = State.COLLECTING
	_collect.disabled = true
	collect_requested.emit()


func _gui_input(event: InputEvent) -> void:
	if _state != State.REVEALING:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_begin_pointer(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		_begin_pointer(MOUSE_POINTER, event.position)
	elif event is InputEventMouseMotion and _pointer == NO_POINTER \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		_update_hover(event.position)
	elif (event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"ui_right")) \
			and not event.is_echo() and _pointer == NO_POINTER:
		_advance()
		accept_event()


func _input(event: InputEvent) -> void:
	if _pointer == NO_POINTER:
		return
	if event is InputEventScreenDrag and event.index == _pointer:
		_move_pointer(make_input_local(event).position)
	elif event is InputEventScreenTouch and event.index == _pointer and (not event.pressed or event.canceled):
		_end_pointer(make_input_local(event).position, event.canceled)
	elif event is InputEventMouseMotion and _pointer == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION:
		_move_pointer(make_input_local(event).position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed and _pointer == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION:
		_end_pointer(make_input_local(event).position, false)
	else:
		return
	get_viewport().set_input_as_handled()


func _begin_pointer(pointer: int, point: Vector2) -> void:
	if _pointer != NO_POINTER or not _card_contains(_previews[_index], point):
		return
	_stop_layout_tween()
	_pointer = pointer
	_swipe_hint.hide()
	_press_position = point
	_press_elapsed = 0.0
	_drag = Drag.TAP
	_update_pressed_pose(point)
	set_process_input(true)
	accept_event()


func _move_pointer(point: Vector2) -> void:
	var delta := point - _press_position
	if _drag == Drag.TAP and delta.length() > TAP_SLOP * _units:
		_drag = Drag.RIGHT if _is_rightward(delta) else Drag.INSPECT
	if _drag != Drag.TAP:
		var card := _previews[_index]
		card.position = _rest_position() + Vector2(Inspection.rub_travel(delta.x, size.x), 0.0)
	_update_pressed_pose(point)


func _end_pointer(point: Vector2, canceled: bool) -> void:
	if not canceled:
		_move_pointer(point)
	var gesture := _drag
	var held := _press_elapsed >= HOLD_SECONDS
	var delta := point - _press_position
	_release_capture()
	if _state != State.REVEALING:
		return
	var tap := gesture == Drag.TAP and not held and _card_contains(_previews[_index], point)
	var swipe := gesture == Drag.RIGHT and _is_rightward(delta) \
		and delta.x >= _card_size.x * CARD_FILL * SWIPE_THRESHOLD
	if not canceled and (tap or swipe):
		_advance()
	else:
		_return_card()


func _is_rightward(delta: Vector2) -> bool:
	return delta.x > 0.0 and delta.x > absf(delta.y) * 1.10


func _release_capture() -> void:
	_pointer = NO_POINTER
	_drag = Drag.TAP
	_press_elapsed = 0.0
	_end_hover()
	set_process_input(false)


func _return_card() -> void:
	var card := _previews[_index]
	var rest := _rest_position()
	if card.position.is_equal_approx(rest):
		return
	_stop_layout_tween()
	_layout_tween = create_tween()
	_layout_tween.tween_property(card, "position", rest, RETURN_SECONDS) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _notification(what: int) -> void:
	if what not in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		return
	if _pointer != NO_POINTER:
		_end_pointer(_press_position, true)
	else:
		_end_hover()


func _card_contains(card: CardPreview, point: Vector2) -> bool:
	var local := card.get_transform().affine_inverse() * point
	var visible_size := card.size * CARD_FILL
	return Rect2((card.size - visible_size) * 0.5, visible_size).has_point(local)


func _update_hover(point: Vector2) -> void:
	if not _card_contains(_previews[_index], point):
		_end_hover()
		return
	_track_pointer(point, 0.55)
	_tilt_goal = Inspection.hover_tilt(_pointer_goal)
	_set_stack_goal(Inspection.hover_exposure(_tilt_goal))


func _update_pressed_pose(point: Vector2) -> void:
	_track_pointer(point, 0.86)
	_tilt_goal = Inspection.drag_tilt(point - _press_position, _card_size * CARD_FILL, _pointer_goal)
	_set_stack_goal(Inspection.drag_exposure(_tilt_goal) if _drag != Drag.TAP else 0.0)


func _track_pointer(point: Vector2, intensity: float) -> void:
	_pointer_on_stage = point
	var local := _previews[_index].get_transform().affine_inverse() * point
	_pointer_goal = Inspection.pointer_uv(local, _card_size)
	_light_goal = intensity
	_pointer_guide.show()


func _set_stack_goal(amount: float) -> void:
	_stack_goal = amount
	if _stack_goal <= 0.0:
		return
	if absf(_tilt_goal.x) > 0.05:
		_stack_side = signf(_tilt_goal.x)
	_remaining_stack.show()


func _end_hover() -> void:
	if _pointer != NO_POINTER:
		return
	_tilt_goal = Vector2.ZERO
	_pointer_goal = Vector2(0.5, 0.5)
	_light_goal = 0.0
	_stack_goal = 0.0


func _process(delta: float) -> void:
	if _state == State.REVEALING:
		_update_inspection(delta)
		_update_rarity_badge(delta)
		_update_swipe_hint(delta)
	if not _particles.is_empty():
		_effect_time += delta
		if _effect_time >= 0.86:
			_particles.clear()
		queue_redraw()


func _update_inspection(delta: float) -> void:
	if _pointer != NO_POINTER and _press_elapsed < HOLD_SECONDS:
		_press_elapsed += delta
	if _tilt == Vector2.ZERO and _tilt_goal == Vector2.ZERO \
			and not _remaining_stack.visible and not _pointer_guide.visible:
		return
	var pose_response := 1.0 - exp(-Inspection.POSE_SPEED * delta)
	var feedback_response := 1.0 - exp(-Inspection.FEEDBACK_SPEED * delta)
	_tilt = _tilt.lerp(_tilt_goal, pose_response)
	_pointer_uv = _pointer_uv.lerp(_pointer_goal, feedback_response)
	_light_amount = lerpf(_light_amount, _light_goal, feedback_response)
	_stack_amount = lerpf(_stack_amount, _stack_goal, feedback_response)
	if _tilt_goal == Vector2.ZERO and _tilt.length_squared() < 0.00001:
		_tilt = Vector2.ZERO
	if _light_goal == 0.0 and _light_amount < 0.01:
		_light_amount = 0.0
		_pointer_uv = Vector2(0.5, 0.5)
		_pointer_guide.hide()
	if _stack_goal == 0.0 and _stack_amount < 0.01:
		_stack_amount = 0.0
		_remaining_stack.hide()
	_write_tilt(_materials[_index], _tilt, _pointer_uv, _light_amount)
	_write_card_shadow(_index, _tilt, _stack_amount)
	if _pointer_guide.visible:
		_pointer_guide.queue_redraw()
	if _remaining_stack.visible:
		_remaining_stack.card_thickness = inspection_card_thickness
		_remaining_stack.card_spacing = inspection_card_spacing
		_remaining_stack.show_pose(_previews[_index], _index, _tilt, _pointer_uv.y, _stack_amount)


func _reset_tilt() -> void:
	_clear_inspection()
	_write_tilt(_materials[_index], Vector2.ZERO)
	_write_card_shadow(_index, Vector2.ZERO, 0.0)


func _clear_inspection() -> void:
	_tilt_goal = Vector2.ZERO
	_tilt = Vector2.ZERO
	_pointer_uv = Vector2(0.5, 0.5)
	_pointer_goal = _pointer_uv
	_light_amount = 0.0
	_light_goal = 0.0
	_stack_amount = 0.0
	_stack_goal = 0.0
	_stack_side = 1.0
	_remaining_stack.hide()
	_pointer_guide.hide()


func _write_tilt(material: ShaderMaterial, tilt: Vector2, pointer := Vector2(0.5, 0.5), light := 0.0) -> void:
	Inspection.write_pose(material, tilt, pointer, light)


func _write_card_shadow(index: int, tilt: Vector2, exposure: float) -> void:
	Inspection.write_shadow(_materials[index], _previews[index].drop_shadow, tilt, exposure)


func _layout_rarity_badge() -> void:
	var face := _card_size * CARD_FILL
	var face_origin := (_card_size - face) * 0.5
	var spacing := (int(BADGE_COUNTS[_cue_tier]) - 1) * BADGE_STRIDE
	_rarity_badge.position = face_origin + Vector2(face.x * 0.14 - BADGE_RADIUS * _units, face.y + 23.0 * _units)
	_rarity_badge.size = Vector2(spacing + BADGE_RADIUS * 2.0, BADGE_RADIUS * 2.0) * _units
	_rarity_badge.queue_redraw()


func _update_rarity_badge(delta: float) -> void:
	var inspection := maxf(_stack_amount, _tilt.length() * 0.66)
	var badge_opacity := 0.0 if _pointer != NO_POINTER else 1.0 - smoothstep(0.14, 0.49, inspection)
	_rarity_badge.modulate.a = lerpf(_rarity_badge.modulate.a, badge_opacity, 1.0 - exp(-20.0 * delta))
	var new_badge: Label = _new_card_badges.get(_index)
	if new_badge != null:
		new_badge.modulate.a = _rarity_badge.modulate.a * smoothstep(0.04, 0.14, _badge_elapsed)
	var marks := int(BADGE_COUNTS[_cue_tier])
	if _badge_elapsed >= _badge_mark_time(marks - 1) + BADGE_SHINE_SECONDS or _rarity_badge.modulate.a < 0.25:
		return
	_badge_elapsed += delta
	_rarity_badge.queue_redraw()
	while _badge_marks_played < marks and _badge_elapsed >= _badge_mark_time(_badge_marks_played):
		var cue := "badge_diamond"
		if _cue_tier >= STAR_BADGE_TIER:
			cue = "badge_star_finish" if _badge_marks_played == marks - 1 else "badge_star"
		_play_cue(cue, -4.0)
		_badge_marks_played += 1


func _badge_mark_time(mark: int) -> float:
	var stagger := DOUBLE_DIAMOND_STAGGER if _cue_tier < STAR_BADGE_TIER and BADGE_COUNTS[_cue_tier] == 2 else BADGE_STAGGER
	return mark * stagger


func _draw_rarity_badge() -> void:
	for mark in int(BADGE_COUNTS[_cue_tier]):
		var time := _badge_elapsed - _badge_mark_time(mark)
		if time > 0.0:
			var center := Vector2(BADGE_RADIUS + mark * BADGE_STRIDE, BADGE_RADIUS) * _units
			_draw_rarity_mark(center, time)


func _draw_rarity_mark(center: Vector2, time: float) -> void:
	var opacity := smoothstep(0.0, 0.055, time)
	var radius := BADGE_RADIUS * _units * lerpf(0.4, 1.0, smoothstep(0.0, 0.09, time))
	var flash := 1.0 - smoothstep(0.06, 0.24, time)
	var shape := _rarity_mark_points()
	var rim := PackedVector2Array()
	var face := PackedVector2Array()
	var uv := PackedVector2Array()
	for point in shape:
		rim.append(center + point * radius)
		face.append(center + point * radius * 0.74)
		uv.append(Vector2.ONE * 0.5 + point * 0.5)
	var edge := Color("#0c0d13").lerp(Color.WHITE, flash)
	_rarity_badge.draw_colored_polygon(rim, Color(edge, opacity))
	rim.append(rim[0])
	_rarity_badge.draw_polyline(rim, Color(edge, opacity), 1.6 * _units, true)
	var texture := _prism if _cue_tier >= STAR_BADGE_TIER else _silver
	_rarity_badge.draw_polygon(face, PackedColorArray([Color(Color.WHITE, opacity)]), uv, texture)
	if flash > 0.0:
		_rarity_badge.draw_colored_polygon(face, Color(Color.WHITE, flash * opacity))
	if time < BADGE_SHINE_SECONDS:
		_draw_badge_sparkles(center, radius, time)


func _draw_badge_sparkles(center: Vector2, radius: float, time: float) -> void:
	# A bright core opens into a few staggered glints, all timed from the same sound cue.
	var hot := smoothstep(0.02, 0.14, time) * (1.0 - smoothstep(0.15, 0.35, time))
	var halo := Vector2.ONE * radius * 3.2
	_rarity_badge.draw_texture_rect(_glow, Rect2(center - halo * 0.5, halo), false, Color(Color("#fff2bc"), hot))
	var gleam := _star_points(4, 0.15)
	for i in 8:
		var t := time - (i % 4) * 0.036
		var energy := smoothstep(0.06, 0.19, t) * (1.0 - smoothstep(0.24, 0.52, t))
		var extent := radius * (0.34 if i % 3 == 0 else 0.50) * energy
		# Below a pixel the inner vertices can coincide during triangulation.
		if extent < 1.0:
			continue
		var point := center + Vector2.from_angle(i * 2.4) * radius * lerpf(0.13, 1.42, smoothstep(0.0, 0.50, t))
		var glow := Vector2.ONE * extent * 3.4
		_rarity_badge.draw_texture_rect(_glow, Rect2(point - glow * 0.5, glow), false, Color(Color("#fff1c5"), 0.65 * energy))
		var sparkle := PackedVector2Array()
		for ray in gleam:
			sparkle.append(point + ray * extent)
		_rarity_badge.draw_colored_polygon(sparkle, Color(Color.WHITE, energy))


func _star_points(rays: int, inset: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in rays * 2:
		points.append(Vector2.from_angle(i * PI / rays) * (1.0 if i % 2 == 0 else inset))
	return points


func _rarity_mark_points() -> PackedVector2Array:
	if _cue_tier < RARE_TIER:
		return PackedVector2Array([Vector2.UP, Vector2(0.75, 0.0), Vector2.DOWN, Vector2(-0.75, 0.0)])
	if _cue_tier < STAR_BADGE_TIER:
		return PackedVector2Array([Vector2(-0.46, -0.79), Vector2(0.48, -0.86), Vector2(0.90, -0.19),
			Vector2(0.51, 0.77), Vector2(-0.48, 0.88), Vector2(-0.90, 0.14)])
	return _star_points(8, 0.56)


func _update_swipe_hint(delta: float) -> void:
	_hint_time = fmod(_hint_time + delta, HINT_PERIOD)
	var idle := _pointer == NO_POINTER and _stack_amount < 0.1
	_swipe_hint.visible = idle and _hint_time >= HINT_DELAY and _hint_time < HINT_DELAY + HINT_STAGGER + HINT_DURATION
	if _swipe_hint.visible:
		_swipe_hint.queue_redraw()


func _draw_swipe_hint() -> void:
	# Both sides pulse from the card toward the edge in two successive beats.
	var margin := (size.x - _card_size.x * CARD_FILL) * 0.5
	for beat in 2:
		var elapsed := _hint_time - HINT_DELAY - HINT_STAGGER * beat
		var opacity := smoothstep(0.0, 0.09, elapsed) * (1.0 - smoothstep(0.25, HINT_DURATION, elapsed))
		if opacity <= 0.0:
			continue
		var inset := margin * (0.74 if beat == 0 else 0.30)
		for side in [-1.0, 1.0]:
			var mid := _center + Vector2(side * (_center.x - inset), 0.0)
			var dx := Vector2(side * 5.6 * _units, 0.0)
			var dy := Vector2(0.0, 12.0 * _units)
			var points := PackedVector2Array([mid - dx - dy, mid + dx, mid - dx + dy])
			_swipe_hint.draw_polyline(points, Color(Color.WHITE, opacity * 0.83), 3.9 * _units, true)


func _draw_pointer_guide() -> void:
	Inspection.draw_guide(_pointer_guide, _pointer_on_stage, _light_amount, _units)


func _draw() -> void:
	if _state != State.REVEALING or (_rare_glow <= 0.0 and _particles.is_empty()):
		return
	var color: Color = Booster.TIER_COLORS[_cue_tier]
	var width := _card_size.x * CARD_FILL
	var halo := Vector2(size.x, minf(size.y, width * 2.0))
	draw_texture_rect(_glow, Rect2(_center - halo * 0.5, halo), false, Color(color, _rare_glow * 0.46))
	var rays := maxf(0.0, _rare_glow - 0.22)
	if rays > 0.0:
		for i in 12:
			var angle := i * TAU / 12.0 + _effect_time * 0.30
			var outer := width * 0.98
			var triangle := PackedVector2Array([
				_center,
				_center + Vector2.from_angle(angle - 0.05) * outer,
				_center + Vector2.from_angle(angle + 0.05) * outer,
			])
			draw_polygon(triangle, PackedColorArray([Color(color, rays * 0.20), Color(color, 0), Color(color, 0)]))
	var sparkle := 1.0 - clampf(_effect_time / 0.86, 0.0, 1.0)
	if sparkle <= 0.0:
		return
	for i in _particles.size():
		var particle := _particles[i]
		var travel := width * (0.26 + (1.0 - sparkle) * 0.75) * particle.y
		var point := _center + Vector2.from_angle(particle.x) * travel
		var tint := Color(color.lerp(Color.WHITE, 0.36), sparkle * 0.78)
		if i % 5 == 0:
			draw_line(point - Vector2(4.0, 0) * _units, point + Vector2(4.0, 0) * _units, tint, _units, true)
			draw_line(point - Vector2(0, 4.0) * _units, point + Vector2(0, 4.0) * _units, tint, _units, true)
		else:
			draw_circle(point, particle.z * 2.5 * _units, tint, true, -1.0, true)


func _play_cue(name: String, gain: float) -> void:
	var cue: AudioStreamPlayer = _audio.get(name)
	if cue == null:
		var stream := BADGE_CUES.get(name) as AudioStream
		if stream == null:
			var filename := "res://assets/audio/sfx/openpack/%s.wav" % name
			if not ResourceLoader.exists(filename, "AudioStream"):
				return
			stream = load(filename) as AudioStream
		cue = AudioStreamPlayer.new()
		cue.bus = &"SFX"
		cue.stream = stream
		cue.max_polyphony = 4 if BADGE_CUES.has(name) else 3
		add_child(cue)
		_audio[name] = cue
	cue.set_meta(&"base_gain", gain)
	cue.volume_db = _cue_volume(gain)
	cue.play()


func _cue_volume(gain: float) -> float:
	return -80.0 if _sound_volume == 0.0 else linear_to_db(_sound_volume) + gain
