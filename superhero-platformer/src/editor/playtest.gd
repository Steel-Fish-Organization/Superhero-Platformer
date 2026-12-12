class_name EditorPlaytest
extends Node
## Runs a level editor playtest and brings you back.
##
## The editor is taken out of the tree (not freed: everything you had, the
## view, the selection, the undo history, waits for you) and the compiled level
## goes in as the current scene, so it runs exactly as a stage does. GameState
## is snapshotted first and put back after, with autosave off in between, so a
## playtest never changes the player's save: caches, letters, records, lives,
## the run, the special weapon all come back as they were.
##
## Back to the editor: F5 or Tab, BACK TO EDITOR on the pause menu, reaching
## the goal (after the result has shown), or running out of lives. Dev keys
## that would route to another stage or touch the save (F1-F4, F6-F8) do
## nothing while testing.

signal finished(result: Dictionary)

const RETURN_KEYS: Array[Key] = [KEY_F5, KEY_TAB]
const SWALLOWED_KEYS: Array[Key] = [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F6, KEY_F7, KEY_F8]
## How long the result stays up after the goal before going back.
const RESULT_TIME := 2.2

var editor: Node
var level: Node2D
## Why it ended: {"reason": "key" / "menu" / "goal" / "out_of_lives" / "left",
## and for a goal "outcome" (code) and "outcome_name"}.
var result := {}

var _snapshot := {}
var _ending := false


## Swaps the editor out and the level in. `options`: infinite_lives (bool),
## arrive_as ("", "H", "N", "D"), upgrades ("save", "none", "all").
func begin(the_editor: Node, the_level: Node2D, options := {}) -> void:
	editor = the_editor
	level = the_level
	name = "EditorPlaytest"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"editor_playtest")
	var tree := editor.get_tree()
	if get_parent() == null:
		tree.root.add_child(self)

	var state := tree.root.get_node_or_null(^"GameState")
	if state:
		_snapshot = state.snapshot()
		state.autosave = false
		state.arrived_as = String(options.get("arrive_as", ""))
		match String(options.get("upgrades", "save")):
			"none":
				state.unlocked.clear()
			"all":
				state.grant_all()
		state.lives = state.START_LIVES
	if &"infinite_lives" in level:
		level.set(&"infinite_lives", bool(options.get("infinite_lives", true)))

	editor.get_parent().remove_child(editor)
	tree.root.add_child(level)
	tree.current_scene = level
	tree.paused = false
	level.tree_exiting.connect(_on_level_gone)
	if level.has_signal(&"out_of_lives"):
		level.connect(&"out_of_lives", _on_out_of_lives)
	for goal in tree.get_nodes_in_group(&"stage_goal"):
		if level.is_ancestor_of(goal):
			goal.set(&"auto_advance", false)
			goal.connect(&"stage_finished", _on_goal)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode in RETURN_KEYS or key.physical_keycode in RETURN_KEYS:
		get_viewport().set_input_as_handled()
		back("key")
	elif key.keycode in SWALLOWED_KEYS or key.physical_keycode in SWALLOWED_KEYS:
		get_viewport().set_input_as_handled()


func _on_goal(code: String, outcome_name: String) -> void:
	result = {"reason": "goal", "outcome": code, "outcome_name": outcome_name}
	var tracker := level.get_node_or_null(^"RescueTracker")
	if tracker and &"saved" in tracker:
		result["saved"] = tracker.get(&"saved")
		result["total"] = tracker.get(&"total")
	get_tree().create_timer(RESULT_TIME, true).timeout.connect(back.bind("goal"))


func _on_out_of_lives() -> void:
	get_tree().create_timer(1.0, true).timeout.connect(back.bind("out_of_lives"))


## Ends the playtest and puts the editor back where it was.
func back(reason := "key") -> void:
	if _ending or not is_inside_tree():
		return
	_ending = true
	if not result.has("reason") or reason != "goal":
		result["reason"] = reason
	var tree := get_tree()
	tree.paused = false
	if is_instance_valid(level):
		level.tree_exiting.disconnect(_on_level_gone)
		if level.get_parent():
			level.get_parent().remove_child(level)
		level.queue_free()
	_restore_state()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(editor):
		tree.root.add_child(editor)
		tree.current_scene = editor
		if editor.has_method(&"on_playtest_returned"):
			editor.call(&"on_playtest_returned", result)
	finished.emit(result)
	queue_free()


## The level went away without us: something changed the scene (a dev key, the
## router). Put the save back and let the editor go with it.
func _on_level_gone() -> void:
	if _ending:
		return
	_ending = true
	result["reason"] = "left"
	_restore_state()
	if is_instance_valid(editor):
		editor.queue_free()
	finished.emit(result)
	queue_free()


func _restore_state() -> void:
	var state := get_node_or_null(^"/root/GameState")
	if state and not _snapshot.is_empty():
		state.restore(_snapshot)
		_snapshot = {}


func is_active() -> bool:
	return not _ending
