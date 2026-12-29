extends RefCounted

const CHINESE := preload("res://localization/generated/ui_texts.zh_CN.tres")
const ENGLISH := preload("res://localization/generated/ui_texts.en.tres")
const LOCALES := ["zh_CN", "en"]

static var _active: Translation = CHINESE


# AppSettings selects the catalog once, before the first scene binds its labels.
static func set_startup_locale(locale: String) -> void:
	_active = ENGLISH if locale == "en" else CHINESE


static func get_ui_text(key: StringName) -> String:
	var message := _active.get_message(key)
	if message.is_empty() and _active != CHINESE:
		message = CHINESE.get_message(key)
	return "$" + String(key) if message.is_empty() else String(message)
