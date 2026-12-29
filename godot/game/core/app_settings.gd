extends Node
## Local preferences shared by settings, audio playback and the mobile haptics.

signal theme_changed
signal audio_changed
signal display_changed

enum ThemeMode { LIGHT, DARK }
enum Channel { MUSIC, SFX }
enum Quality { LOW, MEDIUM, HIGH }

const TextCatalog := preload("res://game/core/text_catalog.gd")
const RENDER_SCALES := [0.65, 0.82, 1.0]
const FPS_LIMITS := [30, 60]

const BUSES: Array[StringName] = [&"Music", &"SFX"]
const AUDIO_SECTIONS: Array[String] = ["music", "sfx"]
const SETTINGS_PATH := "user://settings.cfg"
const UI_TAP := preload("res://assets/audio/sfx/openpack/pip.wav")
const FORMAT_VERSION := 1
const SAVE_DELAY := 0.25

var theme_mode := ThemeMode.LIGHT
var vibration_enabled := true
var preferred_locale := "zh_CN"
var quality := Quality.HIGH
var fps_limit := 60
var _volume: Array[float] = [1.0, 1.0]
var _enabled: Array[bool] = [true, true]
var _save_timer := Timer.new()
var _ui_tap := AudioStreamPlayer.new()
var _dirty := false


func _ready() -> void:
	_load_settings()
	TextCatalog.set_startup_locale(preferred_locale)
	_apply_audio()
	if DisplayServer.get_name() != "headless":
		_apply_frame_limit()
		_apply_quality(get_tree().root)
		get_tree().node_added.connect(_apply_quality)
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DELAY
	_save_timer.timeout.connect(_save_pending)
	add_child(_save_timer)
	_ui_tap.stream = UI_TAP
	_ui_tap.bus = BUSES[Channel.SFX]
	_ui_tap.volume_db = -11.0
	add_child(_ui_tap)


func audio_volume(channel: Channel) -> float:
	return _volume[channel]


func audio_enabled(channel: Channel) -> bool:
	return _enabled[channel]


func set_audio(channel: Channel, enabled: bool, volume: float) -> void:
	var level := clampf(volume, 0.0, 1.0)
	if _enabled[channel] == enabled and is_equal_approx(_volume[channel], level):
		return
	_enabled[channel] = enabled
	_volume[channel] = level
	_apply_audio()
	audio_changed.emit()
	_schedule_save()


func reset_audio() -> void:
	_enabled.assign([true, true])
	_volume.assign([1.0, 1.0])
	_apply_audio()
	audio_changed.emit()
	_schedule_save()


func set_theme_mode(mode: ThemeMode) -> void:
	if theme_mode == mode:
		return
	theme_mode = mode
	theme_changed.emit()
	_schedule_save()


func set_quality(level: Quality) -> void:
	if level < Quality.LOW or level > Quality.HIGH or level == quality:
		return
	quality = level
	if DisplayServer.get_name() != "headless":
		_apply_quality(get_tree().root)
		for viewport in get_tree().root.find_children("*", "SubViewport", true, false):
			_apply_quality(viewport)
	display_changed.emit()
	_schedule_save()


func _apply_quality(node: Node) -> void:
	# Scale only the 3D pass. Text, UI and card artwork retain their native resolution.
	if node is Viewport and not node.disable_3d:
		node.scaling_3d_scale = RENDER_SCALES[quality]


func set_fps_limit(limit: int) -> void:
	if limit not in FPS_LIMITS or limit == fps_limit:
		return
	fps_limit = limit
	_apply_frame_limit()
	display_changed.emit()
	_schedule_save()


func _apply_frame_limit() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for arg in OS.get_cmdline_args():
		if arg.get_slice("=", 0) in ["--fixed-fps", "--max-fps"]:
			return
	Engine.max_fps = fps_limit


func set_preferred_locale(locale: String) -> void:
	if locale not in TextCatalog.LOCALES or preferred_locale == locale:
		return
	preferred_locale = locale
	_schedule_save()


func set_vibration(enabled: bool) -> void:
	if vibration_enabled == enabled:
		return
	vibration_enabled = enabled
	_schedule_save()


func vibrate(duration_ms: int, amplitude: float = -1.0) -> void:
	if vibration_enabled and OS.has_feature("mobile"):
		Input.vibrate_handheld(duration_ms, amplitude)


func play_ui_feedback() -> void:
	if DisplayServer.get_name() != "headless" and audio_enabled(Channel.SFX) and audio_volume(Channel.SFX) > 0.0:
		_ui_tap.play()
	vibrate(12, 0.22)


func _apply_audio() -> void:
	for channel in BUSES.size():
		var bus := AudioServer.get_bus_index(BUSES[channel])
		if bus < 0:
			push_error("Missing configured audio bus: %s" % BUSES[channel])
			continue
		AudioServer.set_bus_mute(bus, not _enabled[channel] or _volume[channel] <= 0.0)
		AudioServer.set_bus_volume_linear(bus, maxf(_volume[channel], 0.001))


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK or config.get_value("format", "version", 0) != FORMAT_VERSION:
		return
	theme_mode = ThemeMode.DARK if config.get_value("display", "theme", "light") == "dark" else ThemeMode.LIGHT
	var level: Variant = config.get_value("display", "quality", Quality.HIGH)
	if level is int and level >= Quality.LOW and level <= Quality.HIGH:
		quality = level as Quality
	var limit: Variant = config.get_value("display", "fps_limit", 60)
	if limit is int and limit in FPS_LIMITS:
		fps_limit = limit
	var locale: Variant = config.get_value("system", "preferred_locale", "zh_CN")
	if locale is String and locale in TextCatalog.LOCALES:
		preferred_locale = locale
	var vibration: Variant = config.get_value("system", "vibration", true)
	vibration_enabled = vibration if vibration is bool else true
	for channel in AUDIO_SECTIONS.size():
		var group := AUDIO_SECTIONS[channel]
		var volume: Variant = config.get_value(group, "volume", 1.0)
		var enabled: Variant = config.get_value(group, "enabled", true)
		if (volume is float or volume is int) and is_finite(float(volume)):
			_volume[channel] = clampf(float(volume), 0.0, 1.0)
		_enabled[channel] = enabled if enabled is bool else true


func _schedule_save() -> void:
	_dirty = true
	_save_timer.start()


func _save_pending() -> void:
	if not _dirty:
		return
	var config := ConfigFile.new()
	config.set_value("format", "version", FORMAT_VERSION)
	config.set_value("display", "theme", "dark" if theme_mode == ThemeMode.DARK else "light")
	config.set_value("display", "quality", quality)
	config.set_value("display", "fps_limit", fps_limit)
	config.set_value("system", "vibration", vibration_enabled)
	config.set_value("system", "preferred_locale", preferred_locale)
	for channel in AUDIO_SECTIONS.size():
		config.set_value(AUDIO_SECTIONS[channel], "enabled", _enabled[channel])
		config.set_value(AUDIO_SECTIONS[channel], "volume", _volume[channel])
	var temporary := SETTINGS_PATH + ".tmp"
	var error := config.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, SETTINGS_PATH)
	if error == OK:
		_dirty = false
	else:
		push_warning("Could not save settings: %s" % error_string(error))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_pending()


func _exit_tree() -> void:
	_ui_tap.stop()
	_save_pending()
