extends SceneTree
## Headless regression for collection progress and the receipt-backed reward ledger.

const Store := preload("res://game/cards/openpack_collection_store.gd")
const Catalog := preload("res://game/cards/collection_catalog.gd")
const CompletionPlan := preload("res://game/cards/registration_completions.gd")
const Booster := preload("res://game/cards/openpack_booster.gd")
var _failures := 0
var _directory := preload("res://tests/tmp_paths.gd").workspace().path_join("collection-progress-model/progress-"
	+ Crypto.new().generate_random_bytes(6).hex_encode()).simplify_path()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var probe := Store.new(_directory)
	if not _check(probe.has_method(&"progress_snapshot") and probe.has_method(&"receipt_awards")
			and probe.has_method(&"legacy_awards") and probe.has_method(&"mark_legacy_awards_presented")
			and probe.has_method(&"unlocked_templates"), "Collection progress must expose five tracks and the durable award API."):
		quit(1)
		return
	_check_registration_groups()
	_check_final_slot()
	_check_copy_threshold()
	_check_commit_order()
	_check_write_recovery()
	_check_marker_namespace()
	_check_concurrent_commits()
	print("Collection progress model: %d failure(s)." % _failures)
	quit(1 if _failures else 0)

func _check_registration_groups() -> void:
	var cards: Dictionary[String, Dictionary] = {}
	var standard := {}
	var all := {}
	for card: Dictionary in Catalog.read().cards:
		cards[card.id] = card
		all[card.id] = 1
		if CompletionPlan.is_standard(card):
			standard[card.id] = 1
	var plan := CompletionPlan.new()
	var before := {}
	for number in [31, 32, 34, 35, 36, 37, 38, 40]:
		before["sv8-%d" % number] = 1
	plan.build(cards, 5, before, ["sv8-33", "sv8-39"], [], "sv8")
	_check(plan.at_slot.keys() == ["sv8-33", "sv8-39"] and plan.finales.is_empty(),
		"Two completed display rows must play at their own last missing slot, independent of binder awards.")
	_check(plan.at_slot.get("sv8-33", [{}])[0].get("ids", []) == cards.keys().slice(30, 35),
		"Completing 033 must light exactly 031 through 035 in the registration grid.")
	before.erase("sv8-34")
	plan.build(cards, 5, before, ["sv8-33"], [], "sv8")
	_check(plan.at_slot.is_empty(), "Partial groups cannot trigger a completion.")
	plan.build(cards, 5, {"sv8-251": 1}, ["sv8-252"], [], "sv8")
	_check(plan.at_slot.is_empty(), "The last two display slots do not form a five-card row.")
	standard.erase("sv8-33")
	plan.build(cards, 5, standard, ["sv8-33"], [], "sv8")
	var groups: Array = plan.at_slot.get("sv8-33", [])
	_check(groups.size() == 2 and groups[0].kind == "row" and groups[1].kind == "type"
		and plan.finales.size() == 1 and plan.finales[0].kind == "standard" and plan.finales[0].ids.size() == 191,
		"All standard cards unlock the diamond celebration even when the rarer cards are missing.")
	all.erase("sv8-33")
	plan.build(cards, 5, all, ["sv8-33"], [], "sv8")
	_check(plan.finales.size() == 1 and plan.finales[0].kind == "complete",
		"Closing both totals at once must not show two expansion celebrations.")
	plan.build(cards, 5, all, [], [], "sv8")
	_check(plan.at_slot.is_empty() and plan.finales.is_empty(), "Duplicates clear all cues from the previous pack.")

func _check_final_slot() -> void:
	var directory := _directory.path_join("complete")
	var ids := _catalog_ids()
	ids.erase("sv8-249")
	_seed_legacy(directory, ids)
	var store: Variant = Store.new(directory)
	var old: Array = store.legacy_awards()
	_check(_find(old, "total", "", 100).get("earned", false), "Existing V1 cards unlock and owe earned milestones.")
	var templates_before: Array = store.unlocked_templates()
	_check(not templates_before.is_empty(), "Legacy entitlements unlock before presentation runs.")
	_check(store.mark_legacy_awards_presented() == OK and store.mark_legacy_awards_presented() == OK
		and store.legacy_awards().is_empty() and store.unlocked_templates() == templates_before,
		"Legacy confirmation is durable and consumes presentation without removing entitlements.")
	var pack: Array[String] = ["sv8-1", "sv8-7", "sv8-8", "sv8-11", "sv8-249"]
	_check(store.commit("final-slot", pack) == OK, "Final-slot card pack commits.")
	var awards: Array = store.receipt_awards("final-slot")
	_check(awards.size() == 3, "Final Hyper must earn exactly last row, last rarity, and full series.")
	var row := _find(awards, "row", "series_01", 3)
	_check(row.get("first_slot", 0) == 61 and row.get("last_slot", 0) == 63 and row.get("slots", []).size() == 3
		and int(row.get("current", 0)) == 3, "Last row is defined by its three real numbered slots.")
	var rare := _find(awards, "rarity", "series_01", 1)
	_check(rare.get("tier", -1) == 9 and int(rare.get("current", 0)) == 1, "Single-card Hyper tier can complete once.")
	_check(not _find(awards, "complete", "series_01", 63).is_empty(), "Final series completion is a distinct reward.")
	var snapshot: Dictionary = store.progress_snapshot()
	_check(snapshot.total == 260 and snapshot.registered == 252 and snapshot.series[0].current == 63,
		"All 252 unique cards are registered once.")
	_check((snapshot.series[0].rows as Array).size() == 13, "A series has twelve five-card rows and one three-card row.")
	_check(store.commit("final-slot", pack) == OK and store.receipt_awards("final-slot") == awards,
		"Retry reuses the original durable award set.")
	pack[4] = "sv8-250"
	_check(store.commit("final-slot", pack) == ERR_ALREADY_EXISTS, "Identical receipt ID rejects different cards.")
	var reopened: Variant = Store.new(directory)
	_check(not reopened.resume_receipt().is_empty() and reopened.receipt_awards("final-slot") == awards
		and reopened.legacy_awards().is_empty(), "Restart restores pending pack and original reward set exactly once.")
	_check(reopened.mark_presented("final-slot") == OK and reopened.receipt_awards("final-slot") == awards,
		"Completing presentation retains earned rewards.")

func _check_copy_threshold() -> void:
	var directory := _directory.path_join("copies")
	var ids := _catalog_ids()
	_seed_legacy(directory, ids.slice(0, 95))
	var store: Variant = Store.new(directory)
	var duplicates: Array[String] = ["sv8-1", "sv8-1", "sv8-1", "sv8-1", "sv8-1"]
	_check(store.commit("duplicates", duplicates) == OK, "Repeated copies can commit.")
	_check(store.progress_snapshot().registered == 95 and store.progress_snapshot().total == 100
		and not _find(store.receipt_awards("duplicates"), "total", "", 100).is_empty(),
		"Crossing one hundred lifetime copies earns the milestone even with no new IDs.")
	var crossing: Array[String] = ["sv8-1", "sv8-1", "sv8-100", "sv8-100", "sv8-100"]
	_check(store.commit("crossing", crossing) == OK and store.progress_snapshot().registered == 96,
		"Multiple copies of the new ID add exactly one numbered slot.")
	_check(_find(store.receipt_awards("crossing"), "total", "", 100).is_empty(),
		"A later pack cannot repeat the lifetime milestone.")

func _check_commit_order() -> void:
	var directory := _directory.path_join("out-of-order")
	_seed_legacy(directory, _catalog_ids().slice(0, 40))
	var store: Variant = Store.new(directory)
	var first: Array[String] = ["sv8-1", "sv8-1", "sv8-49", "sv8-49", "sv8-49"]
	var second: Array[String] = ["sv8-1", "sv8-1", "sv8-50", "sv8-51", "sv8-51"]
	_check(store.commit("z-first-commit", first) == OK and store.commit("a-second-commit", second) == OK,
		"Reverse lexical order is accepted for valid receipts.")
	_check(_find(store.receipt_awards("z-first-commit"), "total", "", 50).is_empty()
		and not _find(store.receipt_awards("a-second-commit"), "total", "", 50).is_empty(),
		"The actual later commit owns the milestone.")
	var pending: Dictionary = store.registration_snapshot("z-first-commit")
	_check(pending.before.size() == 40 and pending.after.size() == 41
		and not pending.after.has("sv8-50") and pending.awards == store.receipt_awards("z-first-commit"),
		"An older pack plays with its own inventory before and after, even when a later pack is already saved.")
	var first_seen: Dictionary = store.collection_snapshot().first_seen
	_check(int(first_seen.get("sv8-49", -1)) >= 0 and int(first_seen.get("sv8-49", -1)) < int(first_seen.get("sv8-50", -1)),
		"True V2 commit order drives acquisition sequence even if receipt IDs are out of order.")
	_check(store.commit("z-first-commit", first) == OK
		and _find(store.receipt_awards("z-first-commit"), "total", "", 50).is_empty(),
		"Earlier receipt retries cannot steal the later reward.")

func _check_write_recovery() -> void:
	var directory := _directory.path_join("interrupted")
	_seed_legacy(directory, _catalog_ids().slice(0, 45))
	var store: Variant = Store.new(directory)
	var pack: Array[String] = ["sv8-1", "sv8-1", "sv8-1", "sv8-50", "sv8-50"]
	var fake_path := directory.path_join("interrupted.json.tmp-fixture")
	var fake := FileAccess.open(fake_path, FileAccess.WRITE)
	fake.store_string(JSON.stringify({"version": 2, "id": "interrupted", "card_ids": pack,
		"award_ids": ["total:50"]}) + "\n")
	fake.close()
	_check(store.progress_snapshot().registered == 45 and store.receipt_awards("interrupted").is_empty(),
		"An interrupted temporary receipt cannot grant cards or rewards.")
	_check(store.commit("interrupted", pack) == OK
		and not _find(store.receipt_awards("interrupted"), "total", "", 50).is_empty(),
		"Retry after interruption durably grants the new card and its award together.")

func _check_marker_namespace() -> void:
	var directory := _directory.path_join("markers")
	_seed_legacy(directory, _catalog_ids().slice(0, 50))
	var store: Variant = Store.new(directory)
	var pack: Array[String] = ["sv8-1", "sv8-1", "sv8-1", "sv8-1", "sv8-1"]
	_check(store.commit("legacy-progress-v1", pack) == OK and store.mark_legacy_awards_presented() == OK,
		"Legacy acknowledgment can coexist with a valid receipt ID.")
	_check(store.resume_receipt().get("id") == "legacy-progress-v1",
		"Acknowledging legacy rewards cannot acknowledge a pack with a colliding name.")

func _check_concurrent_commits() -> void:
	var directory := _directory.path_join("concurrent")
	_seed_legacy(directory, _catalog_ids().slice(0, 45))
	var store := Store.new(directory)
	var other := Store.new(directory)
	var pack: Array[String] = ["sv8-1", "sv8-1", "sv8-1", "sv8-1", "sv8-1"]
	var first := Thread.new()
	var second := Thread.new()
	var first_started := first.start(store.commit.bind("parallel-a", pack))
	var second_started := second.start(other.commit.bind("parallel-b", pack))
	var first_result: Variant = first.wait_to_finish() if first_started == OK else first_started
	var second_result: Variant = second.wait_to_finish() if second_started == OK else second_started
	_check(first_result == OK and second_result == OK and store.progress_snapshot().total == 55,
		"Two concurrent commits preserve all ten saved copies.")
	var a_earned := not _find(store.receipt_awards("parallel-a"), "total", "", 50).is_empty()
	var b_earned := not _find(store.receipt_awards("parallel-b"), "total", "", 50).is_empty()
	_check(a_earned != b_earned, "Exactly one concurrent commit can win the lifetime threshold.")

func _catalog_ids() -> Array[String]:
	var result: Array[String] = []
	for card: Dictionary in Booster.collection_cards():
		result.append(str(card.id))
	return result

func _seed_legacy(directory: String, ids: Array[String]) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	for offset in range(0, ids.size(), Booster.PACK_SIZE):
		var id := "legacy-%03d" % offset
		var pack := ids.slice(offset, offset + Booster.PACK_SIZE)
		while pack.size() < Booster.PACK_SIZE:
			pack.append(ids[0])
		var file := FileAccess.open(directory.path_join(id + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify({"version": 1, "id": id, "card_ids": pack}) + "\n")
		file.close()
		var shown := FileAccess.open(directory.path_join(id + ".presented"), FileAccess.WRITE)
		shown.store_string(id + "\n")
		shown.close()

func _find(awards: Array, kind: String, series: String, target: int) -> Dictionary:
	for award: Dictionary in awards:
		if award.kind == kind and award.series_id == series and int(award.target) == target:
			return award
	return {}

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		_failures += 1
	return condition
