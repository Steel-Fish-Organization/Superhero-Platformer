extends SceneTree
## Re-exports every editor level that's a stage: each res://levels/editor/*.json
## that has been exported before (its levels/<id>.tscn exists) or was put on a
## route is compiled again to levels/<id>.tscn.
##
##     godot --headless --path . --script tools/export_editor_levels.gd
##
## The JSON is the master copy of those stages (the five prototype stages
## included; their old generators are retired). Run this after changing the
## compiler or a scene the stages use, and tools/tests/test_stages.gd says
## whether any stage scene is out of date. The level editor's File menu has
## the same command.


func _initialize() -> void:
	var lines := LevelFiles.export_all()
	for line in lines:
		print(line)
	if lines.is_empty():
		print("No editor levels to export in %s." % LevelFiles.PROJECT_DIR)
	quit(0 if lines.all(func(l: String) -> bool: return l.contains(": ok")) else 1)
