extends SceneTree


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var game = load("res://game/battle/nba_draw.tscn").instantiate()
	root.add_child(game)
	var passed: bool = game.hand.get_child_count() == 3 and game.deck.size() == 2
	for i in range(3):
		game.draw_button.pressed.emit()
	passed = passed and game.hand.get_child_count() == 5 and game.draw_button.disabled
	game.reset_button.pressed.emit()
	passed = passed and game.hand.get_child_count() == 3 and not game.draw_button.disabled
	print("CCG smoke test: ", passed)
	quit(0 if passed else 1)
