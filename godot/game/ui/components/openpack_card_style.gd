extends RefCounted

const CardPreview := preload("res://game/cards/card_preview.gd")
const ART_WINDOW := Rect2(0.085, 0.103, 0.83, 0.37)
const FULL_ART := Rect2(0.045, 0.062, 0.91, 0.85)


static func apply(preview: CardPreview, face: Texture2D, tier: int) -> void:
	preview.set_sample(face, ART_WINDOW if tier < 5 else FULL_ART)
	preview.set_preview_perspective(38.0, 0.28)
	if tier < 2:
		preview.set_foil_profile(Vector4.ZERO)
		preview.set_lighting_layer_weights(Vector3.ZERO)
	elif tier == 2:
		preview.set_foil_profile(Vector4(1, 0.26, 0.20, 1))
		preview.set_lighting_layer_weights(Vector3(0.47, 0.32, 0.15))
	elif tier <= 4:
		preview.set_foil_profile(Vector4(3, 0.52, 0.22, 1))
		preview.set_lighting_layer_weights(Vector3(0.70, 0.55, 0.33))
	else:
		preview.set_foil_profile(Vector4(11 if tier <= 7 else 14, 0.60, 0.33, 1.12))
		preview.set_lighting_layer_weights(Vector3(0.75, 0.67, 0.43))
