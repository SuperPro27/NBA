extends RefCounted
## A registration can finish several groups. Queue each under the last newly placed
## member in grid order. These are presentation events, never additional grants.

const Booster := preload("res://game/cards/openpack_booster.gd")
const TextCatalog := preload("res://game/core/text_catalog.gd")

var at_slot: Dictionary[String, Array] = {}
var finales: Array[Dictionary] = []


static func is_standard(card: Dictionary) -> bool:
	return Booster.tier_of(card) <= 4 or str(card.get("rarity", "")).nocasecmp_to("ACE SPEC Rare") == 0


func build(cards: Dictionary[String, Dictionary], columns: int, before: Dictionary,
		pending: Array[String], awards: Array, title: String) -> void:
	at_slot.clear()
	finales.clear()
	if pending.is_empty():
		return
	var standard: Array[String] = []
	var types := {}
	var tiers := {}
	var sections := {}
	var added := {}
	for id in pending:
		added[id] = true
	# The registration grid uses pack numbers. Binder series_number has its own
	# order and can put these same five cards into several different sections.
	var ids := cards.keys()
	for id: String in ids:
		var card := cards[id]
		_append(sections, str(card.get("series_id", "")), id)
		if is_standard(card):
			standard.append(id)
			var category := str(card.get("card_type", ""))
			if not category.is_empty():
				_append(types, category, id)
		else:
			_append(tiers, Booster.tier_of(card), id)
	for first in range(0, ids.size() - columns + 1, columns):
		var row := ids.slice(first, first + columns)
		_queue_group(row, before, added, "row", TextCatalog.get_ui_text(&"openpack.album.row_complete"))
	for category: String in types:
		var key := &"openpack.album.group_complete" if category in ["trainer", "energy"] else &"openpack.album.type_complete"
		var name := TextCatalog.get_ui_text(StringName("collection.type." + category))
		_queue_group(types[category], before, added, "type", TextCatalog.get_ui_text(key) % name)
	for tier: int in tiers:
		var name := TextCatalog.get_ui_text(Booster.TIER_TEXT_KEYS[tier])
		_queue_group(tiers[tier], before, added, "rarity", TextCatalog.get_ui_text(&"openpack.album.group_complete") % name)
	for entry: Dictionary in awards:
		if entry.get("kind") != "complete":
			continue
		var members: Array = sections.get(entry.series_id, [])
		if not _last_added(members, before, added).is_empty():
			var name := TextCatalog.get_ui_text(StringName(entry.series_title_key))
			_finale("series", members, name, &"openpack.album.series_complete")
	if not _last_added(ids, before, added).is_empty():
		_finale("complete", ids, title, &"openpack.album.all_complete")
	elif not _last_added(standard, before, added).is_empty():
		_finale("standard", standard, title, &"openpack.album.standard_complete")


func _append(groups: Dictionary, group: Variant, id: String) -> void:
	if not groups.has(group):
		groups[group] = []
	groups[group].append(id)


func _last_added(members: Array, before: Dictionary, added: Dictionary) -> String:
	var last := ""
	for id: String in members:
		if int(before.get(id, 0)) > 0:
			continue
		if not added.has(id):
			return ""
		last = id
	return last


func _queue_group(members: Array, before: Dictionary, added: Dictionary, kind: String, label: String) -> void:
	var last := _last_added(members, before, added)
	if last.is_empty():
		return
	if not at_slot.has(last):
		at_slot[last] = []
	at_slot[last].append({"kind": kind, "ids": members, "label": label})


func _finale(kind: String, ids: Array, title: String, key: StringName) -> void:
	finales.append({"kind": kind, "ids": ids, "title": title, "label": TextCatalog.get_ui_text(key) % title})
