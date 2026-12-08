extends MenuScreen
## The last page of a run, after the ending cutscene: which ending it was, the
## stages that led there, and whether there's another to find. Closes the run,
## so the title screen offers a new one.
##
## Loaded by SceneRouter.finish_cutscene() once the ending has been read.

const NAMES := {"H": "HERO", "N": "NEUTRAL", "D": "DARK"}

var code := "H"
## ["FOUNDRY DISTRICT", "H"] per stage finished.
var route: Array = []
var other_left := true


func _ready() -> void:
	options = ["TITLE SCREEN"]
	first_row_y = 200.0
	var state := get_node_or_null(^"/root/GameState")
	if state:
		# Read the run before closing it, which forgets it.
		code = state.ending_code()
		for i in state.path_stages.size():
			route.append([state.graph.display_name(state.path_stages[i]), state.path_history[i]])
		if state.run_is_over():
			state.finish_run()
		other_left = state.endings_seen.size() < 2
	super()


func _on_chosen(_index: int) -> bool:
	var router := get_node_or_null(^"/root/SceneRouter")
	if router == null:
		return false
	router.goto_title()
	return true


func _draw() -> void:
	var colours := {"H": HERO, "N": TEXT, "D": DARK}
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.06), true)
	draw_centred("THE END", 56, 20, TEXT)
	draw_centred("%s ENDING" % NAMES[code], 78, 12, colours[code])
	for i in route.size():
		draw_centred("%s  -  %s" % [route[i][0], NAMES[route[i][1]]], 108 + i * 14, 8, colours[route[i][1]])
	draw_centred("thanks for playing" if not other_left else "another path ends differently", 172, 8, DIM.lightened(0.25))
	draw_options()
