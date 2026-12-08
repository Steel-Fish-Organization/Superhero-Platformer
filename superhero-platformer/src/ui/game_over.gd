extends MenuScreen
## Out of lives. CONTINUE replays the stage you fell in from its start, with a
## full stock of lives -- the NES deal. RESTART RUN goes back to the first
## stage and forgets the path walked so far; upgrades, letters and tanks are
## permanent and stay either way. TITLE SCREEN leaves the run to be continued
## from there. QUIT GAME saves and closes the game.
##
## Loaded by Level.on_player_died through the SceneRouter.


func _ready() -> void:
	options = ["CONTINUE", "RESTART RUN", "TITLE SCREEN"]
	if Settings.can_quit():
		options.append("QUIT GAME")
	super()


func _on_chosen(index: int) -> bool:
	var state := get_node_or_null(^"/root/GameState")
	var router := get_node_or_null(^"/root/SceneRouter")
	if state == null or router == null:
		return false
	match options[index]:
		"CONTINUE":
			state.refill_lives()
			var stage: StringName = state.current_stage_id
			if stage == &"" and state.graph:
				stage = state.graph.first_stage
			router.goto_stage(stage)
		"RESTART RUN":
			state.start_new_run()
			router.goto_stage(state.current_stage_id)
		"TITLE SCREEN":
			router.goto_title()
		"QUIT GAME":
			state.quit_game()
	return true


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.06), true)
	draw_centred("GAME OVER", 92, 16, DARK)
	draw_options()
	draw_centred("upgrades, letters and tanks are kept", 224, 7, DIM)
