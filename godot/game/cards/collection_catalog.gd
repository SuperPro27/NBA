extends RefCounted

const Booster := preload("res://game/cards/openpack_booster.gd")
const INDEX_PATH := "res://data/cards/collection_series.json"


static func read() -> Dictionary:
	var resource := load(INDEX_PATH) as JSON if ResourceLoader.exists(INDEX_PATH, "JSON") else null
	var index: Dictionary = resource.data if resource != null and resource.data is Dictionary else {}
	var entries: Dictionary = index.get("cards", {})
	var catalog: Array[Dictionary] = []
	for card in Booster.collection_cards():
		var row := card.duplicate()
		row.merge(entries.get(str(row.get("id", "")), {}), true)
		catalog.append(row)
	return {"series": index.get("series", []), "cards": catalog}
