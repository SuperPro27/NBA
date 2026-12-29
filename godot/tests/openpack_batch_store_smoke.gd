extends SceneTree
## Regression test for the three-pack receipt and its independently saved viewing progress.

const Store := preload("res://game/cards/openpack_collection_store.gd")
const BOOSTER := preload("res://game/cards/openpack_booster.gd")

var _failures := 0
var _scratch := preload("res://tests/tmp_paths.gd").workspace().path_join(
	"openpack-batch-store-" + Crypto.new().generate_random_bytes(8).hex_encode())


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var probe := Store.new(_scratch)
	if not _expect(probe.has_method(&"commit_batch") and probe.has_method(&"mark_batch_viewed"),
			"OpenPack receipts must expose batch commit and resumable viewing."):
		quit(1)
		return
	_check_atomic_batch()
	_check_viewing_checkpoints()
	_check_lifetime_rewards()
	_check_mixed_receipt_order()
	print("OpenPack batch receipt: %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _check_atomic_batch() -> void:
	var directory := _scratch.path_join("atomic")
	DirAccess.make_dir_recursive_absolute(directory)
	var store: Variant = Store.new(directory)
	var packs := _sample_packs()
	var flat: Array[String] = []
	for pack: Array in packs:
		flat.append_array(pack)

	var staged := directory.path_join("batch.json.tmp-interrupted")
	_write_text(staged, JSON.stringify({"version": 3, "id": "batch", "sequence": 1,
		"packs": packs, "award_ids": []}))
	_expect(store.resume_receipt().is_empty() and store.owned_counts().is_empty(),
		"An unpublished batch grants zero of its fifteen cards.")
	var destination := directory.path_join("batch.json")
	DirAccess.make_dir_absolute(destination)
	_expect(store.commit_batch("batch", packs) != OK and store.owned_counts().is_empty(),
		"A blocked final path cannot grant a partial batch.")
	DirAccess.remove_absolute(destination)

	var redivided := [flat.slice(0, 4), flat.slice(4, 10), flat.slice(10, 15)]
	var unknown := packs.duplicate(true)
	unknown[2][4] = "unknown"
	_expect(store.commit_batch("two", packs.slice(0, 2)) == ERR_INVALID_PARAMETER
		and store.commit_batch("bad-boundaries", redivided) == ERR_INVALID_PARAMETER
		and store.commit_batch("bad-card", unknown) == ERR_INVALID_PARAMETER,
		"Strict batch validation checks three groups of five known card IDs.")
	_expect(store.commit_batch("batch", packs) == OK and store.commit_batch("batch", packs) == OK,
		"The same complete ordered batch publishes once and retries successfully.")
	var receipt: Dictionary = Store.new(directory).resume_receipt()
	_expect(receipt.get("id") == "batch" and receipt.get("packs", []) == packs
		and receipt.get("card_ids", []) == flat and receipt.get("viewed_packs") == 0,
		"Resume restores the original ordered pack boundaries and concatenated cards.")
	var persisted: Variant = JSON.parse_string(FileAccess.get_file_as_string(destination))
	_expect(persisted is Dictionary and int(persisted.get("version", 0)) == 3
		and persisted.get("packs") == packs and not persisted.has("card_ids"),
		"One V3 file persists the canonical batch payload.")
	_expect(store.owned_counts().get("sv8-1") == 4 and store.progress_snapshot().total == 15,
		"Copies repeated within or across packs remain in inventory after retries.")
	var reordered := [packs[1], packs[0], packs[2]]
	var swapped_cards := packs.duplicate(true)
	swapped_cards[0][1] = packs[0][2]
	swapped_cards[0][2] = packs[0][1]
	var single: Array[String] = []
	single.assign(packs[0])
	_expect(store.commit_batch("batch", reordered) == ERR_ALREADY_EXISTS
		and store.commit_batch("batch", swapped_cards) == ERR_ALREADY_EXISTS
		and store.commit("batch", single) == ERR_ALREADY_EXISTS,
		"An existing ID rejects a different pack order, card order, or single-pack shape.")


func _check_viewing_checkpoints() -> void:
	var directory := _scratch.path_join("viewing")
	var store: Variant = Store.new(directory)
	var packs := _sample_packs()
	_expect(store.mark_batch_viewed("absent", 1) == ERR_FILE_NOT_FOUND
		and store.mark_batch_viewed("absent", -1) == ERR_INVALID_PARAMETER
		and store.mark_batch_viewed("absent", 4) == ERR_INVALID_PARAMETER,
		"Checkpoints require a saved batch and a count from zero to three.")
	_expect(store.commit_batch("checkpoint", packs) == OK and store.mark_batch_viewed("checkpoint", 0) == OK
		and store.mark_batch_viewed("checkpoint", 1) == OK and store.mark_batch_viewed("checkpoint", 1) == OK,
		"Repeated viewing acknowledgments are idempotent.")
	var blocked_marker := directory.path_join("checkpoint.viewed-2")
	DirAccess.make_dir_absolute(blocked_marker)
	_expect(store.mark_batch_viewed("checkpoint", 2) != OK, "An unwritable checkpoint fails independently.")
	var reopened: Variant = Store.new(directory)
	_expect(reopened.resume_receipt().get("viewed_packs") == 1 and reopened.progress_snapshot().total == 15,
		"Checkpoint write failure preserves the original batch and last saved viewing count.")
	_expect(reopened.mark_batch_viewed("checkpoint", 3) == OK
		and reopened.mark_batch_viewed("checkpoint", 2) == OK
		and Store.new(directory).resume_receipt().get("viewed_packs") == 3,
		"Skipping to the end and stale lower writes never regress the viewing count.")
	_expect(reopened.mark_presented("checkpoint") == OK and Store.new(directory).resume_receipt().is_empty(),
		"Only the independent presented marker removes the completed batch from resume.")


func _check_lifetime_rewards() -> void:
	for target: int in [50, 100]:
		var directory := _scratch.path_join("threshold-%d" % target)
		var store: Variant = Store.new(directory)
		var single: Array[String] = ["sv8-1", "sv8-1", "sv8-1", "sv8-1", "sv8-1"]
		for index in range(0, target - 10, BOOSTER.PACK_SIZE):
			_expect(store.commit("seed-%03d" % index, single) == OK, "A seed single pack saves.")
		var repeated := [single, single, single]
		_expect(store.commit_batch("crossing", repeated) == OK
			and store.commit_batch("crossing", repeated) == OK
			and store.commit_batch("later", repeated) == OK, "Pure duplicate batches are valid.")
		var snapshot: Dictionary = store.registration_snapshot("crossing")
		var after: Dictionary = snapshot.get("after", {})
		var before: Dictionary = snapshot.get("before", {})
		var key := "total:%d" % target
		_expect(before.get("sv8-1") == target - 10 and after.get("sv8-1") == target + 5
			and _award_count(snapshot.get("awards", []), key) == 1
			and _award_count(store.receipt_awards("later"), key) == 0,
			"The %d-copy milestone belongs to one whole batch, even without new slots." % target)


func _check_mixed_receipt_order() -> void:
	var directory := _scratch.path_join("mixed")
	DirAccess.make_dir_recursive_absolute(directory)
	var old_ids: Array[String] = ["sv8-34", "sv8-34", "sv8-34", "sv8-34", "sv8-34"]
	_write_text(directory.path_join("legacy.json"),
		JSON.stringify({"version": 1, "id": "legacy", "card_ids": old_ids}) + "\n")
	var store: Variant = Store.new(directory)
	var first: Array[String] = ["sv8-28", "sv8-29", "sv8-30", "sv8-31", "sv8-32"]
	var later: Array[String] = ["sv8-33", "sv8-35", "sv8-36", "sv8-37", "sv8-38"]
	_expect(store.commit("legacy", old_ids) == OK and store.commit("z-single-first", first) == OK
		and store.commit_batch("m-batch", _sample_packs()) == OK and store.commit("a-single-last", later) == OK,
		"The store can read V1 and commit ordered V2 and V3 receipts together.")
	_expect(store.commit_batch("z-single-first", _sample_packs()) == ERR_ALREADY_EXISTS
		and store.mark_batch_viewed("z-single-first", 1) == ERR_INVALID_PARAMETER,
		"Single-pack IDs cannot accept a batch payload or a viewing checkpoint.")
	_expect(store.resume_receipt() == {"id": "legacy", "card_ids": old_ids}
		and store.mark_presented("legacy") == OK
		and store.resume_receipt() == {"id": "z-single-first", "card_ids": first}
		and store.mark_presented("z-single-first") == OK,
		"V1 and V2 retain their exact public resume shape.")
	var snapshot: Dictionary = store.registration_snapshot("m-batch")
	var before: Dictionary = snapshot.get("before", {})
	var after: Dictionary = snapshot.get("after", {})
	_expect(before.has("sv8-34") and before.has("sv8-28") and not before.has("sv8-1")
		and after.has("sv8-1") and not after.has("sv8-33"),
		"The batch snapshot uses actual commit order and excludes later receipts.")
	var first_seen: Dictionary = store.collection_snapshot().first_seen
	_expect(int(first_seen.get("sv8-28", -1)) < int(first_seen.get("sv8-1", -1))
		and int(first_seen.get("sv8-1", -1)) < int(first_seen.get("sv8-33", -1)),
		"First-seen sequence follows actual submission order across receipt versions.")
	_expect(store.resume_receipt().get("id") == "m-batch" and store.mark_presented("m-batch") == OK
		and store.resume_receipt() == {"id": "a-single-last", "card_ids": later},
		"Reverse-lexical IDs resume in committed sequence.")


func _sample_packs() -> Array:
	return [
		["sv8-1", "sv8-2", "sv8-3", "sv8-4", "sv8-5"],
		["sv8-1", "sv8-6", "sv8-7", "sv8-8", "sv8-9"],
		["sv8-1", "sv8-1", "sv8-10", "sv8-11", "sv8-12"],
	]


func _award_count(awards: Array, key: String) -> int:
	var count := 0
	for award: Dictionary in awards:
		count += int(award.get("id") == key)
	return count


func _write_text(path: String, body: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if _expect(file != null, "Test fixture can be written."):
		file.store_string(body)
		file.close()


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		push_error(message)
	return condition
