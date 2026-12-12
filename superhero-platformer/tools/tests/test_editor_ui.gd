extends GameTest
## The level editor's screen, driven with real input through the GUI (mouse
## clicks and drags, keys): picking from the palette, painting, undo and redo,
## placing an enemy and putting an item in it, the inspector, the rectangle
## tool, help, the window's scale, playing and coming back (by key, by the pause
## menu's BACK TO EDITOR, from here), the save left alone, the file browser
## (save as, open, rename, delete) and the unsaved-changes prompt, export, the
## title screen's LEVEL EDITOR, and leaving for the title.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_editor_ui.gd

const LEVELS_DIR := "user://test_editor_levels"
const EXPORT_ID := "_test_editor_ui_export"

var editor: LevelEditor
var state: Node
var _before := {}
var _scale_before := {}
var _waiting := ""
var _wait_until := 0


func _initialize() -> void:
	keep_saves_safe(self)
	LevelFiles.dir_override = LEVELS_DIR
	_clear_dir(LEVELS_DIR)
	LevelEditor.prefs_path = "user://test_level_editor.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LevelEditor.prefs_path))
	var w: Window = root
	_scale_before = {"mode": w.content_scale_mode, "size": w.content_scale_size, "aspect": w.content_scale_aspect}
	editor = load("res://src/editor/level_editor.tscn").instantiate()
	root.add_child(editor)
	current_scene = editor


func _find_level_nodes() -> void:
	pass


static func _clear_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir:
		for f in dir.get_files():
			dir.remove(f)


# ---------------------------------------------------------------------------
# input
# ---------------------------------------------------------------------------
func send(event: InputEvent) -> void:
	root.push_input(event, true)


func click_at(at: Vector2, button := MOUSE_BUTTON_LEFT, pressed := true, mods := {}) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT and pressed else 0
	e.alt_pressed = mods.get("alt", false)
	send(e)


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	move_to(at)
	click_at(at, button, true)
	click_at(at, button, false)


func move_to(at: Vector2, held := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.button_mask = held
	send(e)


func click_control(control: Control) -> void:
	click(control.get_global_rect().get_center())


func key(code: Key, mods := {}) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		e.ctrl_pressed = mods.get("ctrl", false)
		e.shift_pressed = mods.get("shift", false)
		send(e)


## Where a level cell is on screen.
func cell_point(cell: Vector2i) -> Vector2:
	return editor.canvas.get_global_rect().position + editor.canvas.world_to_local(Vector2(cell * 8) + Vector2(4, 4))


func find(path: String) -> Node:
	return editor.find_child(path, true, false)


func dialog_button(label: String) -> Button:
	return editor.find_child("Dialog_" + label, true, false) as Button


# ---------------------------------------------------------------------------
func step(f: int) -> bool:
	match f:
		2:
			state = root.get_node(^"GameState")
			var w: Window = root
			check("the editor draws the window at full size", w.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
				and w.content_scale_size.y >= 600, str(w.content_scale_size))
			check("a new level has ground, a start and a goal", editor.doc.level.tiles.size() > 0
				and not editor.doc.level.start_object().is_empty() and editor.doc.level.objects_of("goal").size() == 1)
			check("and nothing to complain about", editor.problems.is_empty(), str(editor.problems))
			editor.canvas.zoom = 2.0
			editor.canvas.look_at_point(Vector2(30 * 8, 20 * 8))
		4:
			# ---- the palette -------------------------------------------------
			click_control(find("Cat_Hazards"))
			check("clicking a category shows it", editor.category == "Hazards" and find("Slot_spikes") != null)
		5:
			click_control(find("Slot_spikes"))
			check("clicking a palette slot picks the brush", editor.brush == "spikes")
			check("palette slots have tooltips", (find("Slot_spikes") as Control).tooltip_text.begins_with("Spikes"))
			# ---- painting with the mouse --------------------------------------
			var a := cell_point(Vector2i(20, 25))
			var b := cell_point(Vector2i(26, 25))
			move_to(a)
			click_at(a, MOUSE_BUTTON_LEFT, true)
			for i in range(1, 7):
				move_to(a.lerp(b, i / 6.0), MOUSE_BUTTON_MASK_LEFT)
			click_at(b, MOUSE_BUTTON_LEFT, false)
			var painted := range(20, 27).all(func(x: int) -> bool: return editor.doc.level.hazards.has(Vector2i(x, 25)))
			check("dragging paints every cell on the way", painted and editor.doc.level.hazards.size() == 7, str(editor.doc.level.hazards.keys()))
			key(KEY_Z, {"ctrl": true})
			check("Ctrl+Z undoes the whole stroke", editor.doc.level.hazards.is_empty())
			click_control(find("Redo"))
			check("the Redo button brings it back", editor.doc.level.hazards.size() == 7)
			click(cell_point(Vector2i(23, 25)), MOUSE_BUTTON_RIGHT)
			check("the right button erases", not editor.doc.level.hazards.has(Vector2i(23, 25)) and editor.doc.level.hazards.size() == 6)
		6:
			# ---- an enemy, and an item into it --------------------------------
			key(KEY_4)
			check("number keys pick a category", editor.category == "Enemies")
		7:
			click_control(find("Slot_walker"))
			click(cell_point(Vector2i(40, 25)))
			var walkers := editor.doc.level.objects_of("walker")
			check("a click puts the enemy on that cell", walkers.size() == 1 and walkers[0]["cell"] == Vector2i(40, 25))
			click_control(find("Cat_Items"))
		8:
			check("and opens it in the inspector", editor.selected_uid == editor.doc.level.objects_of("walker")[0]["uid"] and find("Field_carries") != null)
			click_control(find("Slot_health_large"))
			var walkers := editor.doc.level.objects_of("walker")
			var walker: Dictionary = walkers[0]
			var r := EditorIcons.object_rect("walker")
			var on_it := editor.canvas.get_global_rect().position + editor.canvas.world_to_local(EditorCatalog.object_position(walker) + r.get_center())
			click(on_it)
			check("clicking the enemy with an item puts it inside", EditorCatalog.prop(editor.doc.level.object_by_uid(walker["uid"]), "carries") == "health_large")
			check("not a pickup beside it", editor.doc.level.objects_of("health_large").is_empty())
		9:
			var opt := find("Field_carries") as OptionButton
			check("the inspector shows what it carries", opt != null and opt.get_item_text(opt.selected) == "Large health",
				opt.get_item_text(opt.selected) if opt else "none")
			opt.select(0)
			opt.item_selected.emit(0)
			check("and can clear it", String(EditorCatalog.prop(editor.doc.level.objects_of("walker")[0], "carries")) == "")
			# ---- select and delete ---------------------------------------------
			key(KEY_V)
			check("V is the select tool", editor.tool == "select")
			var w: Dictionary = editor.doc.level.objects_of("walker")[0]
			var at := editor.canvas.get_global_rect().position + editor.canvas.world_to_local(EditorCatalog.object_position(w) + Vector2(0, -4))
			move_to(at)
			click_at(at, MOUSE_BUTTON_LEFT, true)
			var to := at + Vector2(8 * editor.canvas.zoom * 3, 0)
			move_to(to, MOUSE_BUTTON_MASK_LEFT)
			click_at(to, MOUSE_BUTTON_LEFT, false)
			check("dragging a thing moves it", editor.doc.level.objects_of("walker")[0]["cell"] == Vector2i(43, 25),
				str(editor.doc.level.objects_of("walker")[0]["cell"]))
			key(KEY_DELETE)
			check("Delete removes the selection", editor.doc.level.objects_of("walker").is_empty())
			key(KEY_Z, {"ctrl": true})
			check("and undo puts it back", editor.doc.level.objects_of("walker").size() == 1)
		10:
			# ---- the rectangle tool ------------------------------------------
			key(KEY_1)
		11:
			click_control(find("Slot_solid"))
			key(KEY_R)
			var a := cell_point(Vector2i(10, 5))
			var b := cell_point(Vector2i(14, 7))
			move_to(a)
			click_at(a, MOUSE_BUTTON_LEFT, true)
			move_to(b, MOUSE_BUTTON_MASK_LEFT)
			click_at(b, MOUSE_BUTTON_LEFT, false)
			var filled := 0
			for x in range(10, 15):
				for y in range(5, 8):
					if editor.doc.level.tiles.has(Vector2i(x, y)):
						filled += 1
			check("a rectangle drag fills the box", filled == 15, str(filled))
			move_to(a)
			click_at(a, MOUSE_BUTTON_RIGHT, true)
			move_to(cell_point(Vector2i(12, 7)))
			click_at(cell_point(Vector2i(12, 7)), MOUSE_BUTTON_RIGHT, false)
			check("a right-drag erases one", not editor.doc.level.tiles.has(Vector2i(11, 6)) and editor.doc.level.tiles.has(Vector2i(14, 6)))
			key(KEY_B)
			# ---- help ------------------------------------------------------------
			key(KEY_F1)
			check("F1 shows the controls", find("HelpOverlay").visible)
			check("and doesn't grant every upgrade (GameState's debug F1)", state.unlocked.is_empty())
			key(KEY_F1)
			check("and hides them", not find("HelpOverlay").visible)
		14:
			# ---- play ------------------------------------------------------------
			state.lives = 2
			state.letters.assign(["A"])
			_before = state.snapshot()
			key(KEY_F5)
		16:
			var level := current_scene
			check("F5 plays the level", level != editor and level != null and level.is_in_group(&"level")
				and not editor.is_inside_tree())
			var w: Window = root
			check("the playtest draws like the game", w.content_scale_mode == _scale_before["mode"]
				and w.content_scale_size == _scale_before["size"], str(w.content_scale_size))
			player = level.get_node_or_null(^"Player") as CharacterBody2D
			check("the hero is at the start", player and player.global_position.distance_to(
				EditorCatalog.object_position(editor.doc.level.start_object())) < 2.0)
		20:
			# The pause menu: BACK TO EDITOR, not TITLE SCREEN.
			key(KEY_ESCAPE)
		22:
			var menu := current_scene.get_node(^"PauseMenu")
			var kinds: Array = menu.rows.map(func(r: Dictionary) -> String: return r["kind"])
			check("the pause menu offers BACK TO EDITOR, and not the title or quit", menu.is_open and kinds.has("editor")
				and not kinds.has("title") and not kinds.has("quit"), str(kinds))
			var i: int = kinds.find("editor")
			click(Vector2(menu.PANEL.position.x + 40.0, menu.row_y(i) - 3.0))
		24:
			check("choosing it comes back to the editor", current_scene == editor and editor.is_inside_tree() and not paused)
			check("with the editor's scale back", root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
			check("and the level as it was", editor.doc.level.objects_of("walker").size() == 1 and editor.doc.can_undo())
			check("the save untouched", state.snapshot() == _before)
		25:
			# Play from here: the cell under the mouse.
			move_to(cell_point(Vector2i(40, 10)))
			key(KEY_F6)
		27:
			player = current_scene.get_node_or_null(^"Player") as CharacterBody2D
			check("F6 plays from the mouse, on the floor below it", player != null and current_scene != editor
				and absf(player.global_position.x - (40 * 8 + 4)) < 1.0 and absf(player.global_position.y - 26 * 8) < 1.0,
				str(player.global_position) if player else "none")
			key(KEY_TAB)
		29:
			check("Tab comes back", current_scene == editor and editor.last_result.get("reason") == "key")
			check("the save still untouched", state.snapshot() == _before)
			# ---- files -----------------------------------------------------------
			editor.doc.set_meta_value("name", "UI Test")
			key(KEY_S, {"ctrl": true})
			check("saving a new level asks for a name", editor.dialog_open() and find("FileName") != null)
		30:
			(find("FileName") as LineEdit).text = "UI Test"
			click_control(dialog_button("Save_as"))
			check("save as writes the file", FileAccess.file_exists(LEVELS_DIR + "/ui_test.json") and not editor.doc.dirty
				and editor.file_path == LEVELS_DIR + "/ui_test.json", editor.file_path)
			click_control(find("Cat_Gizmos"))
		31:
			click_control(find("Slot_hook"))
			click(cell_point(Vector2i(30, 12)))
			check("a change marks it unsaved", editor.doc.dirty)
			key(KEY_N, {"ctrl": true})
			check("new asks about unsaved changes", editor.dialog_open() and dialog_button("Cancel") != null)
		32:
			click_control(dialog_button("Cancel"))
			check("cancel keeps the level", not editor.dialog_open() and editor.doc.level.objects_of("hook").size() == 1)
			key(KEY_S, {"ctrl": true})
			check("Ctrl+S saves to its file", not editor.doc.dirty and not editor.dialog_open())
			editor.doc.place("hook", Vector2i(31, 12))
			key(KEY_O, {"ctrl": true})
			check("open asks about unsaved changes first", editor.dialog_open() and dialog_button("Don't_save") != null)
		33:
			click_control(dialog_button("Don't_save"))
			check("then shows the levels", editor.dialog_open() and find("LevelList") != null)
		34:
			var list := find("LevelList") as ItemList
			check("the browser lists the level", list.item_count == 1 and list.get_item_text(0).begins_with("UI Test"))
			list.select(0)
			list.item_selected.emit(0)
			click_control(dialog_button("Open"))
			check("opening it loads what was saved", not editor.dialog_open() and editor.doc.level.objects_of("hook").size() == 1
				and editor.doc.level.name == "UI Test" and not editor.doc.dirty)
			editor.open_browser("open")
		35:
			var list := find("LevelList") as ItemList
			list.select(0)
			list.item_selected.emit(0)
			(find("FileName") as LineEdit).text = "Renamed Test"
			click_control(dialog_button("Rename"))
			check("rename moves the file", FileAccess.file_exists(LEVELS_DIR + "/renamed_test.json")
				and not FileAccess.file_exists(LEVELS_DIR + "/ui_test.json") and editor.file_path.ends_with("renamed_test.json"))
		36:
			var list := find("LevelList") as ItemList
			list.select(0)
			list.item_selected.emit(0)
			click_control(dialog_button("Delete"))
			check("delete asks first", editor.dialog_open() and FileAccess.file_exists(LEVELS_DIR + "/renamed_test.json"))
		37:
			click_control(dialog_button("Delete"))
			check("and then deletes", not FileAccess.file_exists(LEVELS_DIR + "/renamed_test.json"))
		38:
			key(KEY_ESCAPE)
			check("Escape closes the browser", not editor.dialog_open())
			var backups := DirAccess.get_files_at(LevelFiles.BACKUP_DIR)
			check("each playtest left a backup", backups.size() > 0)
			# ---- export --------------------------------------------------------------
			editor.doc.set_meta_value("id", EXPORT_ID)
			var path := LevelFiles.stage_path(EXPORT_ID)
			check("export writes a stage scene", editor.export_stage() == OK and ResourceLoader.exists(path))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			# ---- the title screen ------------------------------------------------------
			var title: Node = load("res://src/ui/title_screen.tscn").instantiate()
			title.rebuild()
			check("the title offers LEVEL EDITOR in a debug build", title.options.has("LEVEL EDITOR") == OS.is_debug_build()
				and title.has_level_editor() == OS.is_debug_build())
			title.free()
			# ---- leaving ----------------------------------------------------------------
			editor.doc.dirty = false
			editor.exit_to_title()
		80:
			check("leaving goes back to the title", current_scene != null and current_scene.scene_file_path == "res://src/ui/title_screen.tscn",
				current_scene.scene_file_path if current_scene else "none")
			check("with the game's own scale", root.content_scale_mode == _scale_before["mode"]
				and root.content_scale_size == _scale_before["size"])
			_clear_dir(LEVELS_DIR)
			return true
	return false
