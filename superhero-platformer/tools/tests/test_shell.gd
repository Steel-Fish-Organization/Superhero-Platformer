extends GameTest
## The shell around the stages: the prototype's route, which ending a run earns,
## where CONTINUE picks up, and what the title screen and ending card offer.
## Nothing here changes scenes; smoke_prototype.gd plays it through for real.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_shell.gd

var state: Node
var goal: Node


func setup() -> void:
	state = root.get_node_or_null(^"GameState")
	state.save_path = "user://test_shell.json"
	state.reset(true)
	goal = get_first_node_in_group(&"stage_goal")


## A fresh run finished with these outcomes, following the graph.
func play(codes: Array) -> void:
	state.start_new_run()
	for code in codes:
		state.record_outcome(state.resume_stage(), code)


func ending_after(codes: Array) -> String:
	play(codes)
	return state.ending_code()


func title() -> Control:
	var screen: Control = load("res://src/ui/title_screen.tscn").instantiate()
	root.add_child(screen)
	return screen


func step(f: int) -> bool:
	match f:
		# ---- the prototype's route -----------------------------------------
		2:
			var graph: StageGraph = state.graph
			check("the game boots to the title screen",
				ProjectSettings.get_setting("application/run/main_scene") == "res://src/ui/title_screen.tscn")
			check("the prototype is five stages", graph.all_ids().size() == 5, str(graph.all_ids()))
			check("the foundry first", graph.first_stage == &"foundry")
			check("which branches three ways", graph.next_stage(&"foundry", "H") == &"rooftops"
				and graph.next_stage(&"foundry", "N") == &"transit"
				and graph.next_stage(&"foundry", "D") == &"undercity")
			check("and every branch leads to the power plant",
				[&"rooftops", &"transit", &"undercity"].all(func(id: StringName) -> bool:
					return ["H", "N", "D"].all(func(code: String) -> bool: return graph.next_stage(id, code) == &"power_plant")))
			check("and the run ends after it, however it goes",
				[&"power_plant"].all(func(id: StringName) -> bool:
					return ["H", "N", "D"].all(func(code: String) -> bool: return graph.next_stage(id, code) == &"")))
			check("every stage exists", graph.all_ids().all(func(id: StringName) -> bool:
				return ResourceLoader.exists(graph.scene_path(id))))

		# ---- which ending ---------------------------------------------------
		4:
			var want := {
				"HH": "H", "HN": "H", "HD": "D",
				"NH": "H", "NN": "D", "ND": "D",
				"DH": "H", "DN": "D", "DD": "D",
			}
			for run in want:
				var got := ending_after(Array(run.split("")))
				check("%s then %s ends %s" % [run[0], run[1], want[run]], got == want[run], got)
			# A whole demo run is three stages: the last one that wasn't neutral decides.
			var three := {"HHH": "H", "HHN": "H", "HNN": "H", "DHN": "H", "HDN": "D", "NNN": "D", "HHD": "D"}
			for run in three:
				var got := ending_after(Array(run.split("")))
				check("a %s run ends %s" % [run, three[run]], got == three[run], got)

		# ---- where a run stands ----------------------------------------------
		6:
			state.reset()
			check("no run to continue at first", not state.run_active and not state.run_is_over())
			play([])
			check("a new run starts at the first stage", state.run_active and state.resume_stage() == &"foundry")
			play(["D"])
			check("continue goes on to the next stage", state.resume_stage() == &"undercity")
			check("and arrives on the path you earned", state.resume_run() == &"undercity" and state.arrived_as == "D")
			state.record_outcome(&"foundry", "H")
			check("replaying a stage rewinds the run to it", state.path_stages == [&"foundry"]
				and state.path_history == ["H"] and state.resume_stage() == &"rooftops", str(state.path_history))
			state.record_outcome(&"workshop", "D")
			check("a test room is no part of the run", state.path_stages == [&"foundry"])
			state.lives = 0
			state.resume_run()
			check("continuing refills your lives", state.lives == state.START_LIVES)
			play(["H", "N"])
			check("two stages in, the power plant is next", state.resume_stage() == &"power_plant")
			play(["H", "N", "H"])
			check("after the last stage only the ending is left", state.run_is_over() and state.resume_stage() == &"")

		# ---- it survives quitting ---------------------------------------------
		8:
			play(["N"])
			state.endings_seen.assign(["H"])
			state.save_game()
			state.reset()
			check("a run saves and loads", state.load_game() and state.run_active
				and state.resume_stage() == &"transit" and state.endings_seen == ["H"])
			# a save from before stages were noted beside outcomes
			var old := FileAccess.open(state.save_path, FileAccess.WRITE)
			old.store_string('{"version": 1, "path_history": ["D", "D"], "arrived_as": "D", "current_stage": "greybox", "unlocked": ["air_dash"], "letters": ["G"]}')
			old.close()
			check("an older save drops its run", state.load_game() and not state.run_active and state.path_history.is_empty())
			check("but keeps what was earned", state.has_upgrade(&"air_dash") and state.letters == ["G"])

		# ---- the title screen -------------------------------------------------
		10:
			state.reset(true)
			var screen := title()
			# Debug builds (every test run) add LEVEL EDITOR before QUIT GAME.
			check("a fresh save offers a new game, options, the level editor and quit", screen.options == ["NEW GAME", "OPTIONS", "LEVEL EDITOR", "QUIT GAME"], str(screen.options))
			screen.free()
			play(["H"])
			screen = title()
			check("a run under way adds continue, on top", screen.options == ["CONTINUE", "NEW GAME", "OPTIONS", "LEVEL EDITOR", "QUIT GAME"]
				and screen.cursor == 0)
			check("and says where it picks up", screen.hint() == "rooftops", screen.hint())
			screen.move_cursor(1)
			screen.choose(1)
			check("new game asks before dropping a run", screen.new_game_armed and not screen.leaving
				and state.path_history == ["H"])
			screen.move_cursor(0)
			check("moving away calls it off", not screen.new_game_armed)
			screen.size = Vector2(432, 240)
			# Five rows start a row higher (first_row_y 124) to clear the controls strip.
			check("the mouse finds rows", screen.row_at(Vector2(216, 121)) == 0
				and screen.row_at(Vector2(216, 153)) == 2 and screen.row_at(Vector2(216, 60)) == -1
				and screen.row_at(Vector2(20, 121)) == -1)
			screen.free()

		# ---- the ending card ----------------------------------------------------
		12:
			play(["D", "N", "H"])
			var card: Control = load("res://src/ui/ending_card.tscn").instantiate()
			root.add_child(card)
			check("the card names the ending", card.code == "H")
			check("and the route there", card.route == [["FOUNDRY DISTRICT", "D"], ["UNDERCITY", "N"], ["POWER PLANT", "H"]], str(card.route))
			check("the ending is remembered", state.endings_seen == ["H"])
			check("with one still to find", card.other_left)
			check("and the run is closed", not state.run_active and state.path_history.is_empty())
			card.free()

		# ---- the ending's scripts -------------------------------------------------
		14:
			var ending: Node = load(state.graph.ending).instantiate()
			for code in ["H", "D"]:
				var lines: Array = Cutscene.parse(ending.script_for(code))
				check("the %s ending has a script" % code, lines.size() > 0)
				check("and a face for everyone who speaks", lines.all(func(line: Dictionary) -> bool:
					return line["speaker"] == "" or ending.speaker_named(line["speaker"]) != null))
			ending.free()

		# ---- the exit of the last stage --------------------------------------------
		16:
			state.start_new_run()
			node("RescueTracker").stage_id = &"foundry"
			goal._finish(player)
			check("the first stage's exit leads on",
				goal.next_stage_id in [&"rooftops", &"transit", &"undercity"] and not goal.ends_run, str(goal.next_stage_id))
			goal.finished = false
			node("RescueTracker").stage_id = &"power_plant"
			goal._finish(player)
			check("the last stage's exit ends the run", goal.next_stage_id == &"" and goal.ends_run)
			goal.finished = false
			node("RescueTracker").stage_id = &"workshop"
			goal._finish(player)
			check("a test room's exit doesn't", not goal.ends_run)
			state.reset(true)
			return true
	return false
