extends RefCounted

enum Layout { BASIC, STAGE, TRAINER }

const CARD_LAYOUTS: Dictionary[String, int] = {
	"SWSH45 60": Layout.TRAINER,
	"SWSH11TG TG03": Layout.STAGE,
	"SWSH12TG TG02": Layout.STAGE,
	"SWSH6 196": Layout.TRAINER,
	"SWSH9 167": Layout.TRAINER,
	"SWSH1 200": Layout.TRAINER,
	"SWSH10 204": Layout.TRAINER,
	"SWSH9 186": Layout.TRAINER,
	"SWSH10 213": Layout.TRAINER,
	"SWSH45SV SV094": Layout.STAGE,
}

# Bounds are left, top, right, bottom in the original card texture's UVs.
const BASIC := Vector4(0.084, 0.101, 0.916, 0.469)
const GROUP_WINDOWS: Dictionary[int, Vector4] = {
	0: BASIC,
	1: BASIC,
	2: BASIC,
	3: BASIC,
	4: BASIC,
	5: BASIC,
	17: BASIC,
}

# Use the inscribed rectangle when logos, evolution badges, or text overlap the art.
const CARD_WINDOWS: Dictionary[String, Vector4] = {
	# Pokémon GO logos in the lower right of the illustration.
	"PGO 24": Vector4(0.084, 0.101, 0.916, 0.351),
	"PGO 29": Vector4(0.084, 0.101, 0.916, 0.343),
	"PGO 12": Vector4(0.084, 0.101, 0.916, 0.343),
	"PGO 11": Vector4(0.084, 0.101, 0.916, 0.360),
	# Standard Cosmos mask and the separate Trainer illustration frame.
	"SWSHP SWSH012": Vector4(0.080, 0.0985, 0.920, 0.4715),
	"SWSH45 60": Vector4(0.087, 0.147, 0.913, 0.517),
	# Trainer Gallery illustrations begin under the title or evolution badge.
	"SWSH11TG TG03": Vector4(0.052, 0.165, 0.948, 0.531),
	"SWSH11TG TG05": Vector4(0.052, 0.095, 0.948, 0.529),
	"SWSH12TG TG02": Vector4(0.052, 0.165, 0.948, 0.575),
	# The V frame has a diagonal upper-left edge. Stop before the first move.
	"SWSH7 110": Vector4(0.052, 0.215, 0.948, 0.601),
	"SWSH12 138": Vector4(0.052, 0.215, 0.948, 0.648),
	"PGO 49": Vector4(0.052, 0.215, 0.948, 0.677),
	"SWSH8 250": Vector4(0.052, 0.215, 0.948, 0.606),
	"SWSH3 183": Vector4(0.052, 0.215, 0.948, 0.655),
	"SWSH12 176": Vector4(0.052, 0.215, 0.948, 0.640),
	"SWSHP SWSH179": Vector4(0.052, 0.215, 0.948, 0.637),
	"SWSHP SWSH181": Vector4(0.052, 0.215, 0.948, 0.661),
	"SWSHP SWSH183": Vector4(0.052, 0.215, 0.948, 0.633),
	# VMAX and VSTAR cards have evolution badges and different move baselines.
	"SWSH7 29": Vector4(0.052, 0.170, 0.948, 0.700),
	"SWSH45 51": Vector4(0.052, 0.170, 0.948, 0.724),
	"SWSH9 29": Vector4(0.052, 0.170, 0.948, 0.605),
	"SWSH8 270": Vector4(0.052, 0.170, 0.948, 0.574),
	"SWSH8 271": Vector4(0.052, 0.170, 0.948, 0.632),
	"SWSH7 215": Vector4(0.052, 0.170, 0.948, 0.635),
	"PGO 31": Vector4(0.052, 0.169, 0.948, 0.530),
	"SWSHP SWSH214": Vector4(0.052, 0.169, 0.948, 0.530),
	"SWSH9 18": Vector4(0.052, 0.169, 0.948, 0.530),
	# Trainer and rainbow cards place rules directly over the full-bleed art.
	"SWSH6 196": Vector4(0.053, 0.146, 0.947, 0.645),
	"SWSH9 167": Vector4(0.053, 0.146, 0.947, 0.641),
	"SWSH1 200": Vector4(0.053, 0.146, 0.947, 0.620),
	"SWSH4 188": Vector4(0.052, 0.170, 0.948, 0.722),
	"SWSH12 197": Vector4(0.052, 0.170, 0.948, 0.428),
	"SWSH10 204": Vector4(0.053, 0.146, 0.947, 0.637),
	# Gold cards use a common title line but three different text positions.
	"SWSH2 209": Vector4(0.053, 0.148, 0.947, 0.715),
	"SWSH9 186": Vector4(0.053, 0.148, 0.947, 0.598),
	"SWSH10 213": Vector4(0.053, 0.148, 0.947, 0.636),
	"SWSH9TG TG16": Vector4(0.052, 0.215, 0.948, 0.550),
	"SWSH9TG TG18": Vector4(0.052, 0.215, 0.948, 0.590),
	"SWSH11TG TG16": Vector4(0.052, 0.215, 0.948, 0.628),
	# Cinccino has a Stage 1 badge. Lapras uses the angled V frame.
	"SWSH45SV SV094": Vector4(0.084, 0.161, 0.916, 0.469),
	"SWSH45SV SV110": Vector4(0.052, 0.215, 0.948, 0.634),
}


static func for_card(card_number: String, group: int, fallback: Rect2) -> Rect2:
	var bounds: Vector4 = CARD_WINDOWS.get(card_number, GROUP_WINDOWS.get(group, Vector4.ZERO))
	if bounds == Vector4.ZERO:
		return fallback
	return Rect2(bounds.x, bounds.y, bounds.z - bounds.x, bounds.w - bounds.y)


static func layout_for_card(card_number: String) -> int:
	return CARD_LAYOUTS.get(card_number, Layout.BASIC)
