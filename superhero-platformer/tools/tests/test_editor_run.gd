extends GameTest
## The level editor's Play in run: a real run through SceneRouter starting at
## the level being edited, on the route as its Stage panel has it, arriving on
## a chosen path. The level plays as it is in the editor (unexported); its
## goal settles the outcome and the route carries on to the next real stage;
## BACK TO EDITOR on the pause menu comes back; a run that reaches the title
## comes back too. The player's save, the real route and GameState's own graph
## are all as they were afterwards.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_editor_run.gd

const RUN_ID := "zz_test_run"

var editor: LevelEditor
var state: Node
var router: Node
var _before := {}
var _before_file := ""
var _graph_before: StageGraph
var _at := 0
var _phase := ""


func _initialize() -> void:
	keep_saves_safe(self)
	LevelEditor.prefs_path = "user://test_editor_run.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LevelEditor.prefs_path))
	LevelFiles.dir_override = "user://test_editor_run_levels"
	editor = load("res://src/editor/level_editor.tscn").instantiate()
	root.add_child(editor)
	current_scene = editor


func _find_level_nodes() -> void:
	pass


## A one-screen level: floor, a start, a goal, someone to rescue (so the
## outcome isn't settled by an empty stage), and a walker only dark arrivals see.
func _level() -> EditorLevel:
	var level := EditorLevel.new()
	level.name = "Run Test"
	level.id = RUN_ID
	level.size = Vector2i(1, 1)
	var doc := EditorDocument.new(level)
	doc.fill_rect("ground", Rect2i(0, 24, 54, 6))
	doc.place("start", Vector2i(4, 23))
	doc.place("goal", Vector2i(40, 23))
	doc.place("walker", Vector2i(30, 23), {"paths": "D"})
	doc.place("hopper", Vector2i(32, 23), {"paths": "N"})
	level.stage = {"graph": "prototype", "name": "RUN TEST", "from": [["transit", "N"]],
		"next": {"H": "power_plant", "N": "power_plant", "D": "power_plant"}}
	return level


func step(f: int) -> bool:
	match f:
		2:
			state = root.get_node(^"GameState")
			router = root.get_node(^"SceneRouter")
			state.lives = 2
			state.letters.assign(["G"])
			state.unlocked.assign([&"air_dash"])
			state.save_path = "user://test_editor_run_progress.json"
			state.autosave = true
			state.save_game()
			_before = state.snapshot()
			_before_file = FileAccess.get_file_as_string(state.save_path)
			_graph_before = state.graph
			editor.doc.replace_level(_level())
			var why := editor.play_in_run("N")
			check("Play in run starts", why == "", why)
			check("the editor steps out", not editor.is_inside_tree())
			_phase = "arrive"
	match _phase:
		"arrive":
			var scene := current_scene
			if scene != null and scene.is_in_group(&"level") and scene.is_node_ready() and not router.is_busy():
				player = scene.get_node_or_null(^"Player") as CharacterBody2D
				check("the router loads the level as a real stage", scene.stage_id == StringName(RUN_ID)
					and scene.get_node_or_null(^"HUD") != null and player != null)
				check("arriving on the neutral path, after Midnight Transit", state.arrived_as == "N"
					and state.path_history == ["N", "N"] and state.path_stages == [&"foundry", &"transit"],
					"%s %s %s" % [state.arrived_as, state.path_history, state.path_stages])
				check("so the neutral population is there and the dark one isn't", scene.find_child("Hopper*", true, false) != null
					and scene.find_child("Walker*", true, false) == null)
				check("the run plays a copy of the route with the stage on it", state.graph != _graph_before
					and state.graph.next_stage(&"transit", "N") == StringName(RUN_ID)
					and not _graph_before.has_stage(StringName(RUN_ID)))
				check("autosave is off and the save path is a scratch one", not state.autosave and state.save_path != "user://test_editor_run_progress.json")
				var goal := scene.get_node(^"Goal1")
				player.global_position = goal.global_position + Vector2(0, -2)
				_phase = "goal"
				_at = f
			elif f > 300:
				check("the level loaded", false, str(current_scene))
				return true
		"goal":
			var scene := current_scene
			if scene != null and scene.is_in_group(&"level") and scene.stage_id == &"power_plant" and not router.is_busy():
				check("its goal counts the stage and the route goes on to the next stage", state.path_stages.has(StringName(RUN_ID))
					and state.arrived_as != "", "%s %s" % [state.path_stages, state.arrived_as])
				var menu := scene.get_node(^"PauseMenu")
				menu.open()
				check("the pause menu offers BACK TO EDITOR", menu.rows.any(func(r: Dictionary) -> bool: return r["kind"] == "editor"))
				menu.back_to_editor()
				_phase = "back"
				_at = f
			elif f > _at + 600:
				check("the route went on to the power plant", false, str(current_scene))
				return true
		"back":
			if current_scene == editor and editor.is_inside_tree():
				_check_restored("BACK TO EDITOR")
				check("the editor heard where the run went", (editor.last_result.get("finished", []) as Array).size() == 1
					and editor.last_result["finished"][0][0] == RUN_ID and editor.last_result.get("reason") == "menu", str(editor.last_result))
				# Again, arriving dark, and this time the run reaches the title.
				editor.play_in_run("D")
				_phase = "dark"
				_at = f
			elif f > _at + 200:
				check("back to the editor", false, str(current_scene))
				return true
		"dark":
			var scene := current_scene
			if scene != null and scene.is_in_group(&"level") and scene.is_node_ready() and not router.is_busy():
				check("arriving dark brings the dark population", state.arrived_as == "D"
					and scene.find_child("Walker*", true, false) != null and scene.find_child("Hopper*", true, false) == null)
				router.goto_title()
				_phase = "title"
				_at = f
			elif f > _at + 300:
				check("the dark run loaded", false, str(current_scene))
				return true
		"title":
			if current_scene == editor and editor.is_inside_tree() and not router.is_busy():
				_check_restored("the run reaching the title")
				check("no run files are left behind", DirAccess.get_files_at(EditorRun.RUN_DIR).is_empty())
				return true
			elif f > _at + 300:
				check("the title brings the editor back", false, str(current_scene))
				return true
	return false


func _check_restored(how: String) -> void:
	check("%s: the editor is the scene again" % how, current_scene == editor and not paused)
	check("%s: the save in memory is as it was" % how, state.snapshot() == _before, str(state.snapshot()))
	check("%s: the save on disk was never written" % how, FileAccess.get_file_as_string("user://test_editor_run_progress.json") == _before_file
		and state.save_path == "user://test_editor_run_progress.json")
	check("%s: GameState plays its own route again" % how, state.graph == _graph_before and not state.graph.has_stage(StringName(RUN_ID)))
