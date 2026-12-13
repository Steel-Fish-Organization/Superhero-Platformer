extends SceneTree
## Rewrites level editor files from the old 8 px grid (versions 1 and 2) as
## version 3, the 16 px grid, with the same conversion the editor does when it
## opens one (src/editor/migrate_8px.gd). Files already on version 3 are left
## alone.
##
##     godot --headless --path . --script tools/upgrade_editor_levels.gd
##     godot --headless --path . --script tools/upgrade_editor_levels.gd -- res://levels/editor/x.json
##
## With no files given it does every .json in res://levels/editor/. Converted
## levels still want checking by eye in the editor: see docs/level-editor.md.
##
## WARNING: this OVERWRITES the files it converts.


func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.is_empty():
		for file in DirAccess.get_files_at("res://levels/editor"):
			if file.ends_with(".json"):
				paths.append("res://levels/editor/" + file)
	for path in paths:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (parsed is Dictionary):
			print("%s: not a level file" % path)
			continue
		if int(parsed.get("version", 0)) >= 3:
			print("%s: already 16 px" % path)
			continue
		var errors := []
		var level := EditorLevel.load_file(path, errors)
		if level == null:
			print("%s: %s" % [path, ", ".join(errors)])
			continue
		print("%s: %s" % [path, error_string(level.save(path))])
	quit()
