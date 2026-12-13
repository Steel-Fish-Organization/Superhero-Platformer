extends SceneTree
## Converts a hand-made level scene's tiles from the old 8 px grid to the
## 16 px one, in place, with the rules the level editor uses for old level
## files (src/editor/migrate_8px.gd): each 2 x 2 block of old cells becomes one
## cell. Nodes keep their pixel positions -- the world is the same size.
##
##     godot --headless --path . --script tools/convert_scene_16px.gd -- res://levels/x.tscn
##
## Only for scenes with no generator or editor file behind them (the generated
## levels are rebuilt by their generators; the stages by the editor). Run it
## once per scene: a second run would shrink the tiles again.
##
## WARNING: this OVERWRITES the scene.


func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.is_empty():
		print("Give the scenes to convert after --")
		quit(1)
		return
	for path in paths:
		_convert(path)
	quit()


func _convert(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		print("%s: can't load" % path)
		return
	var root := packed.instantiate()
	var layers := 0
	for node in root.find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		var cells := {}
		for cell in layer.get_used_cells():
			var t := layer.get_cell_atlas_coords(cell)
			cells["%d,%d" % [cell.x, cell.y]] = [t.x, t.y]
		var converted: Dictionary
		if layer.collision_enabled:
			converted = EditorMigration._tiles(cells)
		else:
			converted = EditorMigration._any_of(cells)
		layer.clear()
		for cell in converted:
			layer.set_cell(cell, 0, converted[cell])
		layers += 1
	var out := PackedScene.new()
	var err := out.pack(root)
	if err == OK:
		err = ResourceSaver.save(out, path)
	print("%s: %d layers, %s" % [path, layers, error_string(err)])
	root.free()
