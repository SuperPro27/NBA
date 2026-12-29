extends RefCounted
## Calculates numbered collection goals from the catalog and a receipt-derived inventory.

const Booster := preload("res://game/cards/openpack_booster.gd")
const Catalog := preload("res://game/cards/collection_catalog.gd")

var _catalog: Array[Dictionary] = []
var _sections: Array[Dictionary] = []
var _members: Dictionary[String, Array] = {}
var _rules: Dictionary = {}


func _init() -> void:
	var data := Catalog.read()
	_catalog.assign(data.cards)
	_sections.assign(data.series)
	for section in _sections:
		_members[str(section.id)] = []
	for card in _catalog:
		var series_id := str(card.get("series_id", ""))
		if series_id in _members:
			_members[series_id].append(card)
	for cards: Array in _members.values():
		cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.series_number) < int(b.series_number))
	if ResourceLoader.exists(Catalog.INDEX_PATH, "JSON"):
		var resource := load(Catalog.INDEX_PATH) as JSON
		var progress: Variant = resource.data.get("progress", {}) if resource != null and resource.data is Dictionary else {}
		if progress is Dictionary and progress.get("version") == 1:
			_rules = progress


func has_rules() -> bool:
	return not _rules.is_empty()


func snapshot(owned: Dictionary) -> Dictionary:
	var total := 0
	for copies: Variant in owned.values():
		total += int(copies)
	var registered := 0
	for card in _catalog:
		registered += int(int(owned.get(card.id, 0)) > 0)
	var milestones: Array[Dictionary] = []
	for rule: Dictionary in _rules.get("total", []):
		var target := int(rule.target)
		milestones.append(_goal("total:%d" % target, "total", "", "", total, target, rule))
	var series: Array[Dictionary] = []
	for section in _sections:
		series.append(_series_snapshot(section, owned))
	return {"total": total, "registered": registered, "catalog_size": _catalog.size(),
		"milestones": milestones, "series": series}


static func earned(snapshot_data: Dictionary) -> Dictionary[String, Dictionary]:
	var result: Dictionary[String, Dictionary] = {}
	for goal: Dictionary in snapshot_data.milestones:
		if goal.earned:
			result[goal.id] = goal
	for series: Dictionary in snapshot_data.series:
		for group: Array in [series.milestones, series.rows, series.rarities]:
			for goal: Dictionary in group:
				if goal.earned:
					result[goal.id] = goal
	return result


static func sort_awards(awards: Array[Dictionary]) -> void:
	awards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.priority) != int(b.priority):
			return int(a.priority) > int(b.priority)
		return str(a.id) < str(b.id))


func _series_snapshot(section: Dictionary, owned: Dictionary) -> Dictionary:
	var series_id := str(section.id)
	var title := str(section.title_key)
	var cards := _members[series_id]
	var slots: Array[Dictionary] = []
	var rarities: Dictionary[int, Vector2i] = {}
	var current := 0
	for card: Dictionary in cards:
		var has_card := int(owned.get(card.id, 0)) > 0
		current += int(has_card)
		slots.append({"id": str(card.id), "number": int(card.series_number), "owned": has_card})
		var tier := Booster.tier_of(card)
		rarities[tier] = rarities.get(tier, Vector2i.ZERO) + Vector2i(int(has_card), 1)

	var milestones: Array[Dictionary] = []
	for rule: Dictionary in _rules.get("series", []):
		var target := int(rule.target)
		milestones.append(_goal("series:%s:%d" % [series_id, target], "series", series_id, title, current, target, rule))
	var complete: Dictionary = _rules.get("complete", {})
	if not complete.is_empty():
		milestones.append(_goal("complete:" + series_id, "complete", series_id, title, current, int(complete.target), complete))

	var rows: Array[Dictionary] = []
	var row_rule: Dictionary = _rules.get("row", {})
	var width := int(row_rule.get("target", 0))
	if width > 0:
		for offset in range(0, slots.size(), width):
			var entries := slots.slice(offset, offset + width)
			var first := int(entries.front().number)
			var last := int(entries.back().number)
			var collected := 0
			for slot in entries:
				collected += int(slot.owned)
			var goal := _goal("row:%s:%03d" % [series_id, first], "row", series_id, title,
				collected, entries.size(), row_rule)
			goal.merge({"first_slot": first, "last_slot": last, "slots": entries})
			rows.append(goal)

	var rarity_goals: Array[Dictionary] = []
	var rarity_rule: Dictionary = _rules.get("rarity", {})
	if not rarity_rule.is_empty():
		var tiers := rarities.keys()
		tiers.sort()
		for tier: int in tiers:
			var counts := rarities[tier]
			var goal := _goal("rarity:%s:%d" % [series_id, tier], "rarity", series_id, title,
				counts.x, counts.y, rarity_rule)
			goal["tier"] = tier
			rarity_goals.append(goal)
	return {"id": series_id, "title_key": title, "current": current, "target": cards.size(),
		"milestones": milestones, "rows": rows, "rarities": rarity_goals}


func _goal(id: String, kind: String, series_id: String, title: String, current: int,
		target: int, rule: Dictionary) -> Dictionary:
	var template_id := str(rule.get("template_id", "")).replace("{series}", series_id)
	return {"id": id, "kind": kind, "series_id": series_id, "series_title_key": title,
		"current": current, "target": target, "priority": int(rule.get("priority", 0)),
		"reward_key": str(rule.get("reward_key", "")), "template_id": template_id, "earned": target > 0 and current >= target}
