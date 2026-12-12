extends GameTest
## Every stage on both routes is sound, and every stage that lives as editor
## JSON is exported up to date.
##
## For each stage in prototype_graph.tres and stage_graph.tres: its scene
## loads; the hero's PlayerSpawn is inside a room; it can be finished (a
## StageGoal, or a boss arena's Exit); it has a RescueTracker; and every
## outcome leads to a stage whose scene exists, or ends the run.
##
## For each editor level that's a stage (levels/editor/*.json, exported, see
## LevelFiles.stage_levels()): compiling it again gives the same tiles and the
## same nodes, in the same places with the same settings, as the .tscn on disk.
## A stale export fails here: run tools/export_editor_levels.gd (or File >
## Re-export all stages in the level editor). The five prototype stages also
## import back from their scenes to the same stage.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_stages.gd

const GRAPHS := {"prototype": "res://src/core/prototype_graph.tres", "full": "res://src/core/stage_graph.tres"}
const PROTOTYPE_STAGES := ["foundry", "rooftops", "transit", "undercity", "power_plant"]
const SCREEN := Vector2(432, 240)


func _initialize() -> void:
	keep_saves_safe(self)


func _find_level_nodes() -> void:
	pass


func step(f: int) -> bool:
	if f != 2:
		return false
	var seen := {}
	for key in GRAPHS:
		var graph := load(GRAPHS[key]) as StageGraph
		check("%s route: it loads and starts at a stage on it" % key, graph != null and graph.has_stage(graph.first_stage))
		if graph == null:
			continue
		for id: StringName in graph.stages:
			for code in ["H", "N", "D"]:
				var to: StringName = graph.next_stage(id, code)
				check("%s route: %s's %s outcome leads somewhere real" % [key, id, code],
					to == &"" or (graph.has_stage(to) and ResourceLoader.exists(graph.scene_path(to))), String(to))
			if seen.has(id):
				continue
			seen[id] = true
			_stage(graph.scene_path(id), id)
	for entry in LevelFiles.stage_levels():
		var level: EditorLevel = entry["level"]
		var compiler := LevelCompiler.new()
		var built := compiler.compile(level)
		compiler._own(built, built)
		var on_disk := (ResourceLoader.load(entry["scene"], "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		var diff := EditorImporter.differences(EditorImporter.signature(on_disk), EditorImporter.signature(built), 6)
		check("%s: the exported scene is up to date with %s" % [level.id, String(entry["path"]).get_file()], diff.is_empty(),
			"re-export with tools/export_editor_levels.gd:\n    " + "\n    ".join(diff))
		check("%s: and builds without a warning" % level.id, compiler.warnings.is_empty(), str(compiler.warnings))
		built.free()
		on_disk.free()
	for id in PROTOTYPE_STAGES:
		var path := "res://levels/editor/%s.json" % id
		check("%s is kept as editor JSON" % id, FileAccess.file_exists(path))
		var json := EditorLevel.load_file(path)
		var again: EditorLevel = EditorImporter.import_scene("res://levels/%s.tscn" % id)["level"]
		if json and again:
			var one := LevelCompiler.new().compile(json)
			var two := LevelCompiler.new().compile(again)
			LevelCompiler.new()._own(one, one)
			LevelCompiler.new()._own(two, two)
			var diff := EditorImporter.differences(EditorImporter.signature(one), EditorImporter.signature(two), 6)
			check("%s imports back to the same stage" % id, diff.is_empty() and again.stage == json.stage, "
    ".join(diff))
			one.free()
			two.free()
		var gen := FileAccess.get_file_as_string("res://tools/gen_%s.gd" % id)
		check("%s's generator is retired" % id, gen.contains("RETIRED") and gen.contains("--force"))
	return true


func _stage(path: String, id: StringName) -> void:
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check("%s: the scene loads" % id, packed != null, path)
	if packed == null:
		return
	var root := packed.instantiate()
	var spawn := root.get_node_or_null(^"PlayerSpawn") as Node2D
	var rooms: Array[Rect2] = []
	var rooms_node := root.get_node_or_null(^"Rooms")
	if rooms_node:
		for room in rooms_node.get_children():
			rooms.append(Rect2((room as Node2D).position, Vector2(room.get(&"screens")) * SCREEN))
	check("%s: PlayerSpawn is inside a room" % id, spawn != null
		and rooms.any(func(r: Rect2) -> bool: return r.has_point(spawn.position + Vector2(0, -4))))
	var finish := false
	for node in root.find_children("*", "", true, false):
		if node.scene_file_path == "res://src/level/stage_goal.tscn":
			finish = true
	check("%s: it can be finished (a goal, or a boss arena's exit)" % id, finish)
	var tracker := root.get_node_or_null(^"RescueTracker")
	check("%s: it has a RescueTracker" % id, tracker != null and tracker.get_script() != null
		and (tracker.get_script() as Script).resource_path == "res://src/rescue/rescue_tracker.gd")
	root.free()
