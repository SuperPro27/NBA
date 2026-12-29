extends RefCounted

const MAX_CARDS := 20
const NAME_LIMIT := 2
const SUPPORT_TYPES := ["trainer", "energy"]
const MAX_FEATURED_CARDS := 3
const MAX_ENERGY_TYPES := 3
const ENERGY_TYPES: Array[String] = ["grass", "fire", "water", "lightning", "psychic", "fighting", "darkness", "metal"]


static func featured_ids(deck: Dictionary, catalog: Dictionary) -> Array[String]:
	var selected: Array[String] = []
	var source: Variant = deck.get("main_card_ids", [deck.get("main_card_id", "")])
	var cards: Dictionary = deck.get("cards", {})
	if source is Array:
		for id: Variant in source:
			if id is String and catalog.has(id) and int(cards.get(id, 0)) > 0 and id not in selected:
				selected.append(id)
				if selected.size() == MAX_FEATURED_CARDS:
					break
	return selected


static func automatic_energy_enabled(deck: Dictionary) -> bool:
	var mode: Variant = deck.get("energy_auto", true)
	return bool(mode) if mode is bool else true


static func manual_energy_types(source: Variant) -> Array[String]:
	var selected: Array[String] = []
	if source is Array:
		for value: Variant in source:
			if not value is String:
				continue
			var type := String(value).strip_edges().to_lower()
			if type in ENERGY_TYPES and type not in selected:
				selected.append(type)
				if selected.size() == MAX_ENERGY_TYPES:
					break
	return selected


static func resolved_energy_types(deck: Dictionary, catalog: Dictionary) -> Array[String]:
	if not automatic_energy_enabled(deck):
		return manual_energy_types(deck.get("energy_types", []))
	var counts := {}
	var cards: Dictionary = deck.get("cards", {})
	for id: String in cards:
		var type := str((catalog.get(id, {}) as Dictionary).get("card_type", "")).strip_edges().to_lower()
		if type in ENERGY_TYPES and int(cards[id]) > 0:
			counts[type] = int(counts.get(type, 0)) + int(cards[id])
	var ranked: Array[String] = []
	for type in ENERGY_TYPES:
		if counts.has(type):
			ranked.append(type)
	ranked.sort_custom(func(a: String, b: String) -> bool:
		if counts[a] != counts[b]:
			return counts[a] > counts[b]
		return ENERGY_TYPES.find(a) < ENERGY_TYPES.find(b))
	if ranked.size() > MAX_ENERGY_TYPES:
		ranked.resize(MAX_ENERGY_TYPES)
	return ranked


static func size(cards: Dictionary) -> int:
	var total := 0
	for count in cards.values():
		total += int(count)
	return total


static func normalized_name(card: Dictionary) -> String:
	var name := str(card.get("name", "")).to_lower()
	for whitespace in ["\t", "\n", "\r", "\u00a0", "\u3000"]:
		name = name.replace(whitespace, " ")
	name = " ".join(name.split(" ", false))
	return str(card.get("id", "")) if name.is_empty() else name


static func add_error(id: String, cards: Dictionary, owned: Dictionary, catalog: Dictionary) -> StringName:
	if not catalog.has(id) or int(cards.get(id, 0)) >= int(owned.get(id, 0)):
		return &"collection.deck.limit_owned"
	if size(cards) >= MAX_CARDS:
		return &"collection.deck.limit_total"
	var name := normalized_name(catalog[id])
	var copies := 0
	for other_id: String in cards:
		if catalog.has(other_id) and normalized_name(catalog[other_id]) == name:
			copies += int(cards[other_id])
	if copies >= NAME_LIMIT:
		return &"collection.deck.limit_name"
	return &""


static func validation_error(cards: Dictionary, owned: Dictionary, catalog: Dictionary) -> StringName:
	var validated := {}
	for id: String in cards:
		for copy in range(int(cards[id])):
			var problem := add_error(id, validated, owned, catalog)
			if not problem.is_empty():
				return problem
			validated[id] = int(validated.get(id, 0)) + 1
	return &""


static func fill(cards: Dictionary, attributes: Array[String], ordered_ids: Array[String],
		owned: Dictionary, catalog: Dictionary) -> Dictionary:
	var result := cards.duplicate()
	var by_type := {}
	var support: Array[String] = []
	for attribute in attributes:
		by_type[attribute] = []
	for id in ordered_ids:
		var attribute := str(catalog[id].get("card_type", "")).to_lower()
		if by_type.has(attribute):
			(by_type[attribute] as Array).append(id)
		elif attribute in SUPPORT_TYPES:
			support.append(id)
	var candidates: Array[String] = []
	for index in range(ordered_ids.size()):
		var added := false
		for attribute in attributes:
			var group: Array = by_type[attribute]
			if index < group.size():
				candidates.append(group[index])
				added = true
		if not added:
			break
	candidates.append_array(support)
	for id in candidates:
		while add_error(id, result, owned, catalog).is_empty():
			result[id] = int(result.get(id, 0)) + 1
		if size(result) >= MAX_CARDS:
			break
	return result
