extends SceneTree
## Plays the prototype end to end, scene changes and all: title, new game, three
## stages, the ending, its card, and back to the title -- once down each branch,
## so every stage is loaded through the router. The second run leaves for the
## title at its last stage and continues.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/smoke_prototype.gd

const RUNS := [["H", "H", "N"], ["N", "N", "N"], ["D", "N", "H"]]
const WANT := [
	"TitleScreen", "Foundry", "GreyboxOutro:H", "Rooftops", "PowerPlant", "Ending:H", "EndingCard", "TitleScreen",
	"Foundry", "GreyboxOutro:N", "Transit", "PowerPlant", "TitleScreen", "PowerPlant", "Ending:D", "EndingCard", "TitleScreen",
	"Foundry", "GreyboxOutro:D", "Undercity", "PowerPlant", "Ending:H", "EndingCard", "TitleScreen",
]

var state: Node
var router: Node
var frame := 0
var seen: Array[String] = []
var last_scene: Node
var runs_done := 0
var left_for_title := false
var failures := 0


func _initialize() -> void:
	GameTest.keep_saves_safe(self)
	state = root.get_node(^"GameState")
	router = root.get_node(^"SceneRouter")


func check(name: String, ok: bool, detail := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + name + ("" if detail == "" else "   [%s]" % detail))
	if not ok:
		failures += 1


func _physics_process(_delta: float) -> bool:
	frame += 1
	if frame == 1:
		change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
		return false
	if frame > 12000:
		return finish()
	if frame < 5 or router.is_busy() or current_scene == null or current_scene == last_scene:
		return false
	last_scene = current_scene

	var scene := current_scene
	var label := String(scene.name)
	if scene is Cutscene:
		seen.append("%s:%s" % [label, scene.outcome_code])
		scene.skip()
		return false
	seen.append(label)
	match label:
		"TitleScreen":
			if runs_done == RUNS.size():
				return finish()
			scene.choose(0)       # CONTINUE when there's a run, or else NEW GAME
		"EndingCard":
			runs_done += 1
			scene.choose(0)
		_:
			if label == "PowerPlant" and runs_done == 1 and not left_for_title:
				left_for_title = true
				scene.pause_menu.open()
				scene.pause_menu.goto_title()
			else:
				finish_stage(scene)
	return false


func finish_stage(level: Node) -> void:
	var code: String = RUNS[runs_done][state.path_history.size()]
	if code == "H":
		level.tracker.saved = level.tracker.total
	elif code == "D":
		level.tracker.lost = level.tracker.total
	var goal := get_first_node_in_group(&"stage_goal")
	goal.result_time = 0.1
	goal._finish(level.player)


func finish() -> bool:
	print("  " + " -> ".join(seen))
	check("both runs play from title to title", seen == WANT, "" if seen == WANT else "wanted %s" % str(WANT))
	check("and both endings were seen", state.endings_seen == ["H", "D"], str(state.endings_seen))
	state.reset(true)
	print("\n%d failure(s)" % failures)
	return true
