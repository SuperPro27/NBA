extends RefCounted
## Keeps the ordered receipts of the OpenPack prototype and its presentation markers.

const Booster := preload("res://game/cards/openpack_booster.gd")
const Progress := preload("res://game/cards/collection_progress.gd")
const VERSION := 2
const BATCH_VERSION := 3
const BATCH_PACK_COUNT := 3
const TEN_PACK_VERSION := 4
const TEN_PACK_COUNT := 10
const LEGACY_VERSION := 1
const RECEIPT_EXTENSION := ".json"
const PRESENTED_EXTENSION := ".presented"
const LEGACY_AWARDS_MARKER := ".legacy-progress-v1.presented"
const LEGACY_AWARDS_MARKER_BODY := "legacy-progress-v1\n"
const MAX_RECEIPT_BYTES := 4096
const ID_CHARACTERS := "abcdefghijklmnopqrstuvwxyz0123456789-_"

static var _write_mutex := Mutex.new()

var _directory: String
var _pool_ids: Dictionary[String, bool] = {}
var _progress := Progress.new()


func _init(directory: String = "user://openpack_collection") -> void:
	_directory = directory
	var pool: Variant = Booster.POOL.data
	if pool is Array:
		for card in pool:
			if card is Dictionary and card.get("id") is String:
				_pool_ids[card["id"]] = true


func new_receipt_id() -> String:
	var timestamp := int(Time.get_unix_time_from_system() * 1000000.0)
	return "%020d-%s" % [timestamp, Crypto.new().generate_random_bytes(16).hex_encode()]


func commit(id: String, card_ids: Array[String]) -> Error:
	if not _valid_id(id) or not _valid_card_ids(card_ids):
		return ERR_INVALID_PARAMETER
	_write_mutex.lock()
	var result := _commit_locked(id, card_ids)
	_write_mutex.unlock()
	return result


func commit_batch(id: String, packs: Array) -> Error:
	if not _valid_id(id):
		return ERR_INVALID_PARAMETER
	var valid_packs := _validated_batch(packs)
	if valid_packs.is_empty():
		return ERR_INVALID_PARAMETER
	_write_mutex.lock()
	var result := _commit_locked(id, _flatten_packs(valid_packs), valid_packs)
	_write_mutex.unlock()
	return result


func _commit_locked(id: String, card_ids: Array[String], packs: Array[Array] = []) -> Error:
	var path := _directory.path_join(id + RECEIPT_EXTENSION)
	var is_batch := not packs.is_empty()
	if FileAccess.file_exists(path):
		var existing := _read_receipt(id)
		var matches: bool = existing.get("packs") == packs if is_batch \
			else not existing.has("packs") and existing.get("card_ids") == card_ids
		return OK if matches else ERR_ALREADY_EXISTS
	var data := {"version": LEGACY_VERSION, "id": id}
	if is_batch:
		data["packs"] = packs
	else:
		data["card_ids"] = card_ids
	if is_batch or _progress.has_rules():
		var receipts := _ordered_receipts()
		var sequence := 0
		var persisted := {}
		var counts := {}
		for receipt in receipts:
			sequence = maxi(sequence, int(receipt.sequence))
			for award_id: String in receipt.award_ids:
				persisted[award_id] = true
			_add_to_counts(counts, receipt.card_ids)
		var before := Progress.earned(_progress.snapshot(counts))
		_add_to_counts(counts, card_ids)
		var after := Progress.earned(_progress.snapshot(counts))
		var awards: Array[Dictionary] = []
		for award_id: String in after:
			if award_id not in before and award_id not in persisted:
				awards.append(after[award_id])
		Progress.sort_awards(awards)
		var award_ids: Array[String] = []
		for award in awards:
			award_ids.append(str(award.id))
		var version := VERSION
		if is_batch:
			version = TEN_PACK_VERSION if packs.size() == TEN_PACK_COUNT else BATCH_VERSION
		data.merge({"version": version,
			"sequence": sequence + 1, "award_ids": award_ids}, true)
	return _publish_file(path, JSON.stringify(data) + "\n")


func home_snapshot() -> Dictionary:
	var receipts := _ordered_receipts()
	var counts := {}
	for receipt in receipts:
		_add_to_counts(counts, receipt.card_ids)
	return {"progress": _progress.snapshot(counts), "pending": not _first_pending(receipts).is_empty()}


func resume_receipt() -> Dictionary:
	return _first_pending(_ordered_receipts())


func _first_pending(receipts: Array[Dictionary]) -> Dictionary:
	for receipt in receipts:
		var id := str(receipt.id)
		if not _file_matches(_directory.path_join(id + PRESENTED_EXTENSION), id + "\n"):
			var pending := {"id": id, "card_ids": receipt.card_ids}
			if receipt.has("packs"):
				pending["packs"] = receipt.packs
				pending["viewed_packs"] = _viewed_packs(id, receipt.packs.size())
			return pending
	return {}


func owned_counts(except_receipt: String = "") -> Dictionary:
	var counts := {}
	for receipt in _ordered_receipts():
		if receipt.id != except_receipt:
			_add_to_counts(counts, receipt.card_ids)
	return counts


func collection_snapshot() -> Dictionary:
	var counts := {}
	var first_seen := {}
	var sequence := 0
	for receipt in _ordered_receipts():
		for card_id: String in receipt["card_ids"]:
			counts[card_id] = int(counts.get(card_id, 0)) + 1
			if not first_seen.has(card_id):
				first_seen[card_id] = sequence
				sequence += 1
	return {"counts": counts, "first_seen": first_seen, "progress": _progress.snapshot(counts)}


func progress_snapshot() -> Dictionary:
	return _progress.snapshot(owned_counts())


## The durable award list remains available after presentation is acknowledged.
func receipt_awards(id: String) -> Array[Dictionary]:
	var awards: Array[Dictionary] = []
	awards.assign(registration_snapshot(id).get("awards", []))
	return awards


## New-card indicators and milestone playback use the inventory at this receipt.
func registration_snapshot(id: String) -> Dictionary:
	if not _valid_id(id):
		return {}
	var counts := {}
	for receipt in _ordered_receipts():
		if receipt.id == id:
			var before := counts.duplicate()
			_add_to_counts(counts, receipt.card_ids)
			var progress := _progress.snapshot(counts)
			return {"before": before, "after": counts, "milestones": progress.milestones,
				"awards": _resolve_awards(receipt.award_ids, Progress.earned(progress))}
		_add_to_counts(counts, receipt.card_ids)
	return {}


func legacy_awards() -> Array[Dictionary]:
	if _file_matches(_directory.path_join(LEGACY_AWARDS_MARKER), LEGACY_AWARDS_MARKER_BODY):
		return []
	var earned := _legacy_earned(_ordered_receipts())
	var awards: Array[Dictionary] = []
	awards.assign(earned.values())
	Progress.sort_awards(awards)
	return awards


func mark_legacy_awards_presented() -> Error:
	return _write_new(_directory.path_join(LEGACY_AWARDS_MARKER), LEGACY_AWARDS_MARKER_BODY)


func unlocked_templates() -> Array[String]:
	var receipts := _ordered_receipts()
	var legacy := _legacy_earned(receipts)
	var counts := {}
	var ids := {}
	for receipt in receipts:
		_add_to_counts(counts, receipt.card_ids)
		for award_id: String in receipt.award_ids:
			ids[award_id] = true
	var awards := _resolve_awards(ids.keys(), Progress.earned(_progress.snapshot(counts)))
	awards.append_array(legacy.values())
	var templates: Array[String] = []
	for award in awards:
		var template_id := str(award.template_id)
		if not template_id.is_empty() and template_id not in templates:
			templates.append(template_id)
	templates.sort()
	return templates


func _legacy_earned(receipts: Array[Dictionary]) -> Dictionary[String, Dictionary]:
	var counts := {}
	for receipt in receipts:
		if receipt.version == LEGACY_VERSION:
			_add_to_counts(counts, receipt.card_ids)
	var earned := Progress.earned(_progress.snapshot(counts))
	for receipt in receipts:
		for id: String in receipt.award_ids:
			earned.erase(id)
	return earned


func _resolve_awards(ids: Array, earned: Dictionary[String, Dictionary]) -> Array[Dictionary]:
	var awards: Array[Dictionary] = []
	for id: String in ids:
		if id in earned:
			awards.append(earned[id])
	Progress.sort_awards(awards)
	return awards


func _add_to_counts(counts: Dictionary, card_ids: Array[String]) -> void:
	for card_id in card_ids:
		counts[card_id] = int(counts.get(card_id, 0)) + 1


func mark_presented(id: String) -> Error:
	if not _valid_id(id):
		return ERR_INVALID_PARAMETER
	if _read_receipt(id).is_empty():
		return ERR_FILE_NOT_FOUND
	return _write_new(_directory.path_join(id + PRESENTED_EXTENSION), id + "\n")


## Each saved count is immutable. An interrupted write leaves the last good checkpoint available.
func mark_batch_viewed(id: String, count: int) -> Error:
	if not _valid_id(id) or count < 0 or count > TEN_PACK_COUNT:
		return ERR_INVALID_PARAMETER
	var receipt := _read_receipt(id)
	if receipt.is_empty():
		# A checkpoint above three is valid only for a committed ten-pack receipt.
		return ERR_INVALID_PARAMETER if count > BATCH_PACK_COUNT else ERR_FILE_NOT_FOUND
	if not receipt.has("packs") or count > receipt.packs.size():
		return ERR_INVALID_PARAMETER
	if count <= _viewed_packs(id, receipt.packs.size()):
		return OK
	return _write_new(_batch_viewed_path(id, count), id + "\n")


func _viewed_packs(id: String, pack_count: int) -> int:
	for count in range(pack_count, 0, -1):
		if _file_matches(_batch_viewed_path(id, count), id + "\n"):
			return count
	return 0


func _batch_viewed_path(id: String, count: int) -> String:
	return _directory.path_join("%s.viewed-%d" % [id, count])


func _ordered_receipts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var folder := DirAccess.open(_directory)
	if folder == null:
		return result
	for filename in folder.get_files():
		var id := filename.trim_suffix(RECEIPT_EXTENSION)
		if id != filename and _valid_id(id):
			var receipt := _read_receipt(id)
			if not receipt.is_empty():
				result.append(receipt)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.sequence) != int(b.sequence):
			return int(a.sequence) < int(b.sequence)
		return str(a.id) < str(b.id))
	return result


func _read_receipt(id: String) -> Dictionary:
	var file := FileAccess.open(_directory.path_join(id + RECEIPT_EXTENSION), FileAccess.READ)
	if file == null or file.get_length() > MAX_RECEIPT_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return {}
	var data: Variant = json.data
	if data is not Dictionary:
		return {}
	var version: Variant = data.get("version")
	var stored_id: Variant = data.get("id")
	if not (version is int or version is float) \
			or (version != LEGACY_VERSION and version != VERSION and version != BATCH_VERSION and version != TEN_PACK_VERSION) \
			or stored_id is not String or stored_id != id:
		return {}
	var card_ids: Array[String] = []
	var packs: Array[Array] = []
	if version == BATCH_VERSION or version == TEN_PACK_VERSION:
		packs = _validated_batch(data.get("packs"))
		var expected := TEN_PACK_COUNT if version == TEN_PACK_VERSION else BATCH_PACK_COUNT
		if packs.size() != expected:
			return {}
		card_ids = _flatten_packs(packs)
	else:
		var raw_ids: Variant = data.get("card_ids")
		if raw_ids is not Array or not _valid_card_ids(raw_ids):
			return {}
		card_ids.assign(raw_ids)
	var sequence := 0
	var award_ids: Array[String] = []
	if version != LEGACY_VERSION:
		var stored_sequence: Variant = data.get("sequence")
		var stored_awards: Variant = data.get("award_ids")
		if not (stored_sequence is int or stored_sequence is float) or stored_sequence < 1 \
				or float(stored_sequence) != floorf(float(stored_sequence)) or not stored_awards is Array:
			return {}
		sequence = int(stored_sequence)
		for award_id: Variant in stored_awards:
			if not award_id is String or award_id.is_empty() or award_id in award_ids:
				return {}
			award_ids.append(award_id)
	var receipt := {"id": id, "card_ids": card_ids, "version": int(version), "sequence": sequence, "award_ids": award_ids}
	if not packs.is_empty():
		receipt["packs"] = packs
	return receipt


func _validated_batch(raw_packs: Variant) -> Array[Array]:
	if raw_packs is not Array or raw_packs.size() not in [BATCH_PACK_COUNT, TEN_PACK_COUNT]:
		return []
	var packs: Array[Array] = []
	for raw_pack: Variant in raw_packs:
		if raw_pack is not Array or not _valid_card_ids(raw_pack):
			return []
		var card_ids: Array[String] = []
		card_ids.assign(raw_pack)
		packs.append(card_ids)
	return packs


func _flatten_packs(packs: Array[Array]) -> Array[String]:
	var card_ids: Array[String] = []
	for pack in packs:
		card_ids.append_array(pack)
	return card_ids


func _valid_card_ids(card_ids: Array) -> bool:
	if card_ids.size() != Booster.PACK_SIZE:
		return false
	for id in card_ids:
		if id is not String or not _pool_ids.has(id):
			return false
	return true


func _valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 80:
		return false
	for character in id:
		if not ID_CHARACTERS.contains(character):
			return false
	return true


func _write_new(path: String, body: String) -> Error:
	_write_mutex.lock()
	var result := _publish_file(path, body)
	_write_mutex.unlock()
	return result


func _publish_file(path: String, body: String) -> Error:
	if FileAccess.file_exists(path):
		return OK if _file_matches(path, body) else ERR_ALREADY_EXISTS
	if DirAccess.dir_exists_absolute(path):
		return ERR_ALREADY_EXISTS
	if not DirAccess.dir_exists_absolute(_directory):
		var directory_error := DirAccess.make_dir_recursive_absolute(_directory)
		if directory_error != OK:
			return directory_error
	var temporary_path := path + ".tmp-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var file := FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(body)
	file.close()
	var result := ERR_FILE_CANT_WRITE
	if written and _file_matches(temporary_path, body):
		result = DirAccess.rename_absolute(temporary_path, path)
	if result != OK:
		DirAccess.remove_absolute(temporary_path)
	return result


func _file_matches(path: String, expected: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_length() == expected.to_utf8_buffer().size() and file.get_as_text() == expected
