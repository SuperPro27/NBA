extends RefCounted

## Native port of OpenPack's booster.js and rarity.js at ac1688d5c273922b9ff60d653be2389ceac2086c.

const PACK_SIZE := 5
const POOL := preload("res://data/packs/openpack_pool.json")
const ART_DIRECTORY := "res://assets/cards/illustrations/openpack"
const HIRES_DIRECTORY := ART_DIRECTORY + "/hires"
const TIER_TEXT_KEYS: Array[StringName] = [
	&"openpack.rarity.common", &"openpack.rarity.uncommon", &"openpack.rarity.rare",
	&"openpack.rarity.holo", &"openpack.rarity.double_rare", &"openpack.rarity.ultra_rare",
	&"openpack.rarity.illustration", &"openpack.rarity.special_illustration",
	&"openpack.rarity.secret", &"openpack.rarity.hyper",
]
const TIER_COLORS := [
	Color("#aab3c2"), Color("#5fcf8e"), Color("#57a6ee"), Color("#3fd6c8"),
	Color("#f2c84b"), Color("#b072e6"), Color("#f59247"), Color("#ef5e92"),
	Color("#ff6fd8"), Color("#ffd24a"),
]

static var _pool: Array[Dictionary] = []
static var _cards_by_id: Dictionary[String, Dictionary] = {}


static func rarity_to_tier(rarity: String) -> int:
	var name := rarity.to_lower()
	if name.is_empty() or name == "promo" or name == "common":
		return 0
	if name == "uncommon":
		return 1
	if "hyper" in name:
		return 9
	if "secret" in name or "rainbow" in name:
		return 8
	if "special illustration" in name:
		return 7
	if "illustration" in name:
		return 6
	if "ultra" in name or "ace spec" in name or "amazing" in name or "radiant" in name:
		return 5
	if "double" in name:
		return 4
	if "holo" in name or "prism" in name or "shiny" in name or "break" in name:
		return 3
	return 2 if "rare" in name else 0


static func tier_of(card: Dictionary) -> int:
	return rarity_to_tier(str(card.get("rarity", "")))


static func collection_cards() -> Array[Dictionary]:
	var cards := _get_pool().duplicate()
	cards.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return str(first.get("number", "")).naturalnocasecmp_to(str(second.get("number", ""))) < 0
	)
	return cards


static func cards_from_receipt(ids: Array) -> Array[Dictionary]:
	_get_pool()
	var cards: Array[Dictionary] = []
	for id: String in ids:
		cards.append(_cards_by_id.get(id, {"id": id}))
	return cards


static func build_booster(rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	if rng == null:
		rng = RandomNumberGenerator.new()
	var pool := _get_pool()
	if pool.is_empty():
		return _mystery_pack()
	var lows: Array[Dictionary] = []
	var mids: Array[Dictionary] = []
	var hits: Array[Dictionary] = []
	for card in pool:
		var tier := tier_of(card)
		if tier <= 1:
			lows.append(card)
		elif tier <= 3:
			mids.append(card)
		else:
			hits.append(card)
	var base := pool if lows.is_empty() else lows
	var remaining := base.duplicate()
	var result: Array[Dictionary] = []
	while result.size() < PACK_SIZE - 2 and not remaining.is_empty():
		result.append(remaining.pop_at(rng.randi_range(0, remaining.size() - 1)))
	result.append(_pick(base if mids.is_empty() else mids, rng))
	var hit_pool := hits if not hits.is_empty() else (base if mids.is_empty() else mids)
	result.append(_pick(hit_pool, rng))
	result.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return tier_of(first) < tier_of(second)
	)
	return result


static func load_high_resolution_face(card_id: String) -> Texture2D:
	if card_id.is_empty():
		return null
	var path := HIRES_DIRECTORY.path_join(card_id + ".png")
	return load(path) as Texture2D if ResourceLoader.exists(path, "Texture2D") else null


static func load_card_face(card: Dictionary, full_size := false) -> Texture2D:
	var id := str(card.get("id", ""))
	if full_size:
		var original := load_high_resolution_face(id)
		if original != null:
			return original
	elif not id.is_empty():
		var path := ART_DIRECTORY.path_join(id + ".png")
		if ResourceLoader.exists(path, "Texture2D"):
			return load(path) as Texture2D
	# The offline placeholder is the same tier-colored question card as booster.js.
	var art := Image.new()
	var hex := (TIER_COLORS[tier_of(card)] as Color).to_html(false)
	var svg := (
		"<svg xmlns='http://www.w3.org/2000/svg' width='252' height='352'>"
		+ "<defs><linearGradient id='g' x1='0' y1='0' x2='1' y2='1'>"
		+ "<stop offset='0' stop-color='#%s'/><stop offset='1' stop-color='#11141b'/>" % hex
		+ "</linearGradient></defs><rect width='252' height='352' rx='14' fill='url(#g)'/>"
		+ "<text x='126' y='205' font-size='130' fill='white' text-anchor='middle'>?</text></svg>"
	)
	art.load_svg_from_string(svg)
	return ImageTexture.create_from_image(art)


static func _get_pool() -> Array[Dictionary]:
	if _pool.is_empty():
		var decoded: Variant = POOL.data
		if decoded is Array:
			for row in decoded:
				if row is Dictionary and not str(row.get("image", "")).is_empty():
					_pool.append(row)
					_cards_by_id[str(row["id"])] = row
	return _pool


static func _pick(pool: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	return pool[rng.randi_range(0, pool.size() - 1)]


static func _mystery_pack() -> Array[Dictionary]:
	var cards: Array[Dictionary] = []
	var rarities := ["Common", "Common", "Uncommon", "Holo Rare", "Special Illustration Rare"]
	for i in rarities.size():
		cards.append({
			"id": "mystery-%d" % i,
			"name": "Mystery Card",
			"number": str(i + 1),
			"rarity": rarities[i],
		})
	return cards
