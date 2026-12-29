@tool
extends EditorPlugin

const EDITOR_SCENE := preload("res://game/ui/screens/card_editor_screen.tscn")

var _editor_panel: Control


func _enter_tree() -> void:
	_editor_panel = EDITOR_SCENE.instantiate()
	_editor_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_editor_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	EditorInterface.get_editor_main_screen().add_child(_editor_panel)
	_make_visible(false)


func _exit_tree() -> void:
	if _editor_panel != null:
		_editor_panel.queue_free()
		_editor_panel = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if _editor_panel != null:
		_editor_panel.visible = visible


func _get_plugin_name() -> String:
	return "卡牌编辑器"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon(&"Node3D", &"EditorIcons")
