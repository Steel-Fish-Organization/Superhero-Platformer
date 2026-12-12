class_name LevelFiles
extends RefCounted
## Where editor levels live, and the file chores: list, save, rename, delete,
## back up.
##
## Run from the Godot editor, levels are saved inside the project at
## res://levels/editor/, so they can be committed. In an exported build res://
## is read-only, so they go to user://levels/. Backups (one per level, written
## before every playtest) always go to user://level_editor_backups/.

const PROJECT_DIR := "res://levels/editor"
const USER_DIR := "user://levels"
const BACKUP_DIR := "user://level_editor_backups"
const STAGE_DIR := "res://levels"

## Tests point this somewhere else.
static var dir_override := ""


static func levels_dir() -> String:
	if dir_override != "":
		return dir_override
	return PROJECT_DIR if OS.has_feature("editor") else USER_DIR


## Export to a stage scene only makes sense where res:// can be written.
static func can_export() -> bool:
	return OS.has_feature("editor")


static func path_for(file_name: String) -> String:
	return "%s/%s.json" % [levels_dir(), EditorLevel.sanitize_id(file_name)]


## Every level in the folder: [{"file": "my_level", "path", "name", "modified"}],
## newest first.
static func list_levels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dir := DirAccess.open(levels_dir())
	if dir == null:
		return out
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var path := "%s/%s" % [levels_dir(), file]
		var name := file.get_basename()
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			name = String((parsed as Dictionary).get("name", name))
		out.append({"file": file.get_basename(), "path": path, "name": name,
			"modified": FileAccess.get_modified_time(path)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["modified"] > b["modified"])
	return out


static func exists(file_name: String) -> bool:
	return FileAccess.file_exists(path_for(file_name))


static func rename(path: String, new_file: String) -> String:
	var target := path_for(new_file)
	if target == path:
		return path
	if FileAccess.file_exists(target):
		return ""
	if DirAccess.rename_absolute(path, target) != OK:
		return ""
	return target


static func delete(path: String) -> bool:
	return DirAccess.remove_absolute(path) == OK


static func backup(level: EditorLevel, file_name: String) -> String:
	var path := "%s/%s.json" % [BACKUP_DIR, EditorLevel.sanitize_id(file_name if file_name != "" else level.id)]
	return path if level.save(path) == OK else ""


static func stage_path(id: String) -> String:
	return "%s/%s.tscn" % [STAGE_DIR, EditorLevel.sanitize_id(id)]


## The editor levels that are stages: their JSON is in the project's level
## folder and they've been exported before (levels/<id>.tscn is there) or put
## on a route. [{"path": json path, "level": EditorLevel, "scene": tscn path}]
static func stage_levels(dir_path := PROJECT_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for file in DirAccess.get_files_at(dir_path):
		if not file.ends_with(".json"):
			continue
		var path := "%s/%s" % [dir_path, file]
		var level := EditorLevel.load_file(path)
		if level == null:
			continue
		var scene := stage_path(level.id)
		if FileAccess.file_exists(scene) or String(level.stage.get("placed", "")) != "":
			out.append({"path": path, "level": level, "scene": scene})
	return out


## Compiles every stage level (see stage_levels()) to its scene. Returns a
## line per level: what was written, or what went wrong.
static func export_all(dir_path := PROJECT_DIR) -> Array[String]:
	var lines: Array[String] = []
	for entry in stage_levels(dir_path):
		var compiler := LevelCompiler.new()
		var err := compiler.export_scene(entry["level"], entry["scene"])
		var line := "%s -> %s: %s" % [String(entry["path"]).get_file(), entry["scene"], "ok" if err == OK else error_string(err)]
		if not compiler.warnings.is_empty():
			line += "  (" + "; ".join(compiler.warnings) + ")"
		lines.append(line)
	return lines
