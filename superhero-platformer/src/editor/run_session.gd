class_name EditorRun
extends Node
## The level editor's Play in run: a real run that starts at the level being
## edited, as if you'd arrived along the route on the hero, neutral or dark
## path, and goes on through the stages after it.
##
## Everything is the game's own: SceneRouter loads the stage, the real Level
## spawns the hero, HUD and pause menu, the goal settles the outcome and the
## stage graph says where it leads. The level is compiled as it is in the
## editor (not exported) into a scene under user://editor_run/, and the run
## plays a copy of the route with this stage placed on it (EditorRoute.apply)
## and pointed at that scene (StageGraph.scene_overrides).
##
## The player's save is safe: GameState is snapshotted first and put back
## after, autosave is off, and the save path points at a scratch file while the
## run lasts. The editor waits out of the tree, as for a playtest.
##
## Back to the editor: BACK TO EDITOR on the pause menu (it finds this node in
## the "editor_playtest" group), F5 or Tab, or the run ending (the title screen
## comes up: after the ending, or quitting from the game over screen).

signal finished(result: Dictionary)

const RUN_DIR := "user://editor_run"
const RUN_SAVE := "user://editor_run/progress.json"
const RETURN_KEYS: Array[Key] = [KEY_F5, KEY_TAB]
const SWALLOWED_KEYS: Array[Key] = [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F6, KEY_F7, KEY_F8]
const TITLE_SCENE := "res://src/ui/title_screen.tscn"

var editor: Node
var stage_id: StringName
## The run's copy of the route.
var graph: StageGraph
## {"reason": "menu" / "key" / "title", "finished": [[stage, code]], "arrived": code}
var result := {}

var _snapshot := {}
var _saved_graph: StageGraph
var _saved_path := ""
var _scene_path := ""
var _ending := false


## Starts the run. `settings` are the level's route settings
## (EditorRoute.settings_for); `code` the path it arrives on: "H", "N" or "D".
## Returns "" or why it couldn't start.
func begin(the_editor: Node, level: EditorLevel, settings: Dictionary, code: String) -> String:
	editor = the_editor
	name = "EditorRun"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"editor_playtest")
	var tree := editor.get_tree()
	var state := tree.root.get_node_or_null(^"GameState")
	var router := tree.root.get_node_or_null(^"SceneRouter")
	if state == null or router == null:
		return "The game's autoloads aren't running."
	var base := EditorRoute.load_graph(String(settings.get("graph", "prototype")))
	if base == null:
		return "There's no stage graph to play."
	stage_id = StringName(level.id)
	# The level as it is now, as a scene of its own. A fresh file name each
	# time, so a cached copy from the last run can't stand in for it.
	_clear_run_files()
	DirAccess.make_dir_recursive_absolute(RUN_DIR)
	_scene_path = "%s/%s_%d.tscn" % [RUN_DIR, level.id, Time.get_ticks_usec()]
	var err := LevelCompiler.new().export_scene(level, _scene_path)
	if err != OK:
		return "Couldn't build the level (%s)." % error_string(err)
	var placed := EditorRoute.apply(base.stages, base.first_stage, stage_id, settings)
	graph = base.duplicate(true) as StageGraph
	graph.stages = placed["stages"]
	graph.first_stage = placed["first"]
	graph.scene_overrides = {stage_id: _scene_path}

	_snapshot = state.snapshot()
	_saved_graph = state.graph
	_saved_path = state.save_path
	state.save_path = RUN_SAVE
	state.autosave = false
	state.graph = graph
	# A run that came along the route to here, on the chosen path.
	var way := EditorRoute.path_to(graph.stages, graph.first_stage, stage_id, code)
	state.path_stages.clear()
	state.path_history.clear()
	if way.is_empty():
		# Nothing leads here on that path: arrive on it all the same.
		var before := EditorRoute.links_into(graph.stages, stage_id)
		state.path_stages.append(StringName(before[0][0]) if not before.is_empty() else graph.first_stage)
		state.path_history.append(code)
	else:
		for s in way["stages"]:
			state.path_stages.append(s)
		state.path_history.assign(way["history"])
	state.arrived_as = state.path_history[-1] if not state.path_history.is_empty() else ""
	state.run_active = true
	state.current_stage_id = stage_id
	state.set_special(null, 0)
	state.refill_lives()
	result = {"arrived": state.arrived_as, "finished": [], "path": way}
	state.stage_finished.connect(_on_stage_finished)
	router.transition_finished.connect(_on_transition_finished)

	# Out goes the editor; an empty scene stands in for the router to replace.
	var stand_in := Node.new()
	stand_in.name = "RunStart"
	if get_parent() == null:
		tree.root.add_child(self)
	editor.get_parent().remove_child(editor)
	tree.root.add_child(stand_in)
	tree.current_scene = stand_in
	tree.paused = false
	router.goto_stage(stage_id)
	return ""


func _on_stage_finished(id: StringName, code: String) -> void:
	result["finished"].append([String(id), code])


## The run's over when the title screen comes up.
func _on_transition_finished(target: String) -> void:
	if target == TITLE_SCENE:
		back("title")


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode in RETURN_KEYS or key.physical_keycode in RETURN_KEYS:
		get_viewport().set_input_as_handled()
		back("key")
	elif key.keycode in SWALLOWED_KEYS or key.physical_keycode in SWALLOWED_KEYS:
		get_viewport().set_input_as_handled()


## Ends the run and puts the editor (and the save) back as they were.
func back(reason := "key") -> void:
	if _ending or not is_inside_tree():
		return
	_ending = true
	result["reason"] = reason
	var tree := get_tree()
	var router := tree.root.get_node_or_null(^"SceneRouter")
	# Let a scene change that's under way land first, or it would land on top
	# of the editor.
	while router and router.is_busy():
		await router.transition_finished
	tree.paused = false
	var state := tree.root.get_node_or_null(^"GameState")
	if state:
		if state.stage_finished.is_connected(_on_stage_finished):
			state.stage_finished.disconnect(_on_stage_finished)
		state.restore(_snapshot)
		state.graph = _saved_graph
		state.save_path = _saved_path
	if router and router.transition_finished.is_connected(_on_transition_finished):
		router.transition_finished.disconnect(_on_transition_finished)
	var scene := tree.current_scene
	if scene and scene != editor:
		scene.get_parent().remove_child(scene)
		scene.queue_free()
	_clear_run_files()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(editor):
		tree.root.add_child(editor)
		tree.current_scene = editor
		if editor.has_method(&"on_run_returned"):
			editor.call(&"on_run_returned", result)
	finished.emit(result)
	queue_free()


func is_active() -> bool:
	return not _ending


static func _clear_run_files() -> void:
	var dir := DirAccess.open(RUN_DIR)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
