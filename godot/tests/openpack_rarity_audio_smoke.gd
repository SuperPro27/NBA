extends SceneTree

const Reveal := preload("res://game/ui/components/openpack_reveal.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for profile: Array in [
		["Common", [0.0], ["badge_diamond"]],
		["Uncommon", [0.0, 0.100], ["badge_diamond", "badge_diamond"]],
		["Rare", [0.0, 0.084, 0.168], ["badge_diamond", "badge_diamond", "badge_diamond"]],
		["Special Illustration Rare", [0.0, 0.084], ["badge_star", "badge_star_finish"]],
		["Hyper Rare", [0.0, 0.084, 0.168, 0.252], ["badge_star", "badge_star", "badge_star", "badge_star_finish"]],
	]:
		if not await _check_profile(profile[0], profile[1], profile[2]):
			quit(1)
			return
	var reveal := _show_badge("Special Illustration Rare")
	reveal._advance()
	var cue_keys := reveal._audio.keys()
	await create_timer(0.03).timeout
	reveal.reset()
	reveal.queue_free()
	if not _check(cue_keys == ["flick-1"], "Advancing before any mark must play only the slide sound."):
		quit(1)
		return
	await create_timer(0.10).timeout
	print("Reference rarity sounds verified at every badge onset, including skipped and obscured marks.")
	quit()


func _check_profile(rarity: String, beats: Array, clips: Array) -> bool:
	var reveal := _show_badge(rarity)
	reveal._stack_amount = 1.0
	reveal._update_rarity_badge(0.40)
	if not _check(reveal._audio.is_empty(), "Inspecting the tilted stack must defer invisible badge sounds."):
		reveal.free()
		return false
	reveal._stack_amount = 0.0
	for mark in beats.size():
		var onset := float(beats[mark])
		reveal._update_rarity_badge(onset - reveal._badge_elapsed - 0.001)
		if not _check(reveal._badge_marks_played == mark, "%s mark %d played before its onset." % [rarity, mark]):
			reveal.free()
			return false
		reveal._update_rarity_badge(0.002)
		var player := reveal._audio.get(clips[mark]) as AudioStreamPlayer
		if not _check(reveal._badge_marks_played == mark + 1 and player != null and player.playing
				and player.stream.resource_path.contains("/reference_rarity_"),
				"%s mark %d must play its reference sample at the same clock boundary." % [rarity, mark]):
			reveal.free()
			return false
	reveal._update_rarity_badge(0.80)
	var played := reveal._badge_marks_played
	await create_timer(0.03).timeout
	reveal.reset()
	var still_playing := false
	for player: AudioStreamPlayer in reveal._audio.values():
		still_playing = still_playing or player.playing
	reveal.queue_free()
	return _check(played == beats.size() and not still_playing, "Badge notes should play once and stop when the reveal resets.")


func _show_badge(rarity: String) -> Reveal:
	var reveal := Reveal.new()
	root.add_child(reveal)
	reveal.prepare_pack([{"id": "rarity-test", "rarity": rarity}])
	reveal._activate_card(0)
	return reveal


func _check(result: bool, message: String) -> bool:
	if not result:
		push_error(message)
	return result
