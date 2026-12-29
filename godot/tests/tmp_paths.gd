extends RefCounted


static func workspace(category := "tests") -> String:
	var task := OS.get_environment("CCG_TMP_TASK")
	if task.is_empty():
		var root := ProjectSettings.globalize_path("res://../tmp").simplify_path()
		task = root.path_join(category).path_join("godot-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(task)
	return task
