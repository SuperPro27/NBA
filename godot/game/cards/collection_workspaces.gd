extends RefCounted
## Versioned local drafts and display items, independent of the append-only opening receipts.

const VERSION := 1
const KINDS := ["decks", "albums", "boards", "preferences"]


static func load_items(directory: String, kind: String) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	if kind not in KINDS:
		return items
	var path := directory.path_join(kind + ".json")
	var error := _read_items(path, items)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("Could not read collection records at %s: %s" % [path, error_string(error)])
		items.clear()
	return items


static func _read_items(path: String, items: Array[Dictionary]) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return ERR_FILE_CORRUPT
	var data: Variant = json.data
	if not data is Dictionary or data.get("version") != VERSION or not data.get("items") is Array:
		return ERR_FILE_CORRUPT
	for item: Variant in data["items"]:
		if not item is Dictionary:
			return ERR_FILE_CORRUPT
		items.append(item)
	return OK


static func save_items(directory: String, kind: String, items: Array[Dictionary]) -> Error:
	if kind not in KINDS or directory.is_empty():
		return ERR_INVALID_PARAMETER
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		return error
	var path := directory.path_join(kind + ".json")
	var existing: Array[Dictionary] = []
	error = _read_items(path, existing)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		return error
	var pending := "%s.%s.tmp" % [path, new_id()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version": VERSION, "items": items}) + "\n")
	file.flush()
	error = file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(pending, path)
	if error != OK:
		DirAccess.remove_absolute(pending)
	return error


static func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()
