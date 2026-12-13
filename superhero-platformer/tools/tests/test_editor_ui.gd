extends GameTest
## The level editor's screen, driven with real input through the GUI (mouse
## clicks and drags, keys): picking from the palette, painting, undo and redo,
## placing an enemy and putting an item in it, the inspector, the rectangle
## tool, rooms (drawing them by dragging, the + tabs, split, join, delete),
## help, the window's scale, playing and coming back (by key, by the pause
## menu's BACK TO EDITOR, from here), the save left alone, the file browser
## (save as, open, rename, delete) and the unsaved-changes prompt, export, the
## stage panel (a way in, where it leads, Export & add to route, the replace
## warning, a broken route refused), importing a stage, the title screen's LEVEL EDITOR, and leaving for the title.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_editor_ui.gd

const LEVELS_DIR := "user://test_editor_levels"
const EXPORT_ID := "_test_editor_ui_export"
const ROUTE_ID := "zz_test_ui_route"
const ROUTE_COPY := "user://test_editor_ui/prototype_graph.tres"

var editor: LevelEditor
var state: Node
var _before := {}
var _scale_before := {}
var _waiting := ""
var _wait_until := 0
var _rooms_before := ""
var _route_written := ""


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
	return editor.canvas.get_global_rect().position + editor.canvas.world_to_local(Grid.centre(cell))


## A level point on screen.
func world_point(world: Vector2) -> Vector2:
	return editor.canvas.get_global_rect().position + editor.canvas.world_to_local(world)


## A left-button drag, in steps.
func drag(from: Vector2, to: Vector2) -> void:
	move_to(from)
	click_at(from, MOUSE_BUTTON_LEFT, true)
	for i in range(1, 9):
		move_to(from.lerp(to, i / 8.0), MOUSE_BUTTON_MASK_LEFT)
	click_at(to, MOUSE_BUTTON_LEFT, false)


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
			check("the editor opens at its default zoom", editor.canvas.zoom == LevelCanvas.DEFAULT_ZOOM)
			editor.canvas.zoom = 2.0
			editor.canvas.look_at_point(Vector2(15 * 16, 10 * 16))
		4:
			# ---- the palette -------------------------------------------------
			click_control(find("Cat_Hazards"))
			check("clicking a category shows it", editor.category == "Hazards" and find("Slot_spikes") != null)
		5:
			click_control(find("Slot_spikes"))
			check("clicking a palette slot picks the brush", editor.brush == "spikes")
			check("palette slots have tooltips", (find("Slot_spikes") as Control).tooltip_text.begins_with("Spikes"))
			# ---- painting with the mouse --------------------------------------
			var a := cell_point(Vector2i(10, 12))
			var b := cell_point(Vector2i(16, 12))
			move_to(a)
			click_at(a, MOUSE_BUTTON_LEFT, true)
			for i in range(1, 7):
				move_to(a.lerp(b, i / 6.0), MOUSE_BUTTON_MASK_LEFT)
			click_at(b, MOUSE_BUTTON_LEFT, false)
			var painted := range(10, 17).all(func(x: int) -> bool: return editor.doc.level.hazards.has(Vector2i(x, 12)))
			check("dragging paints every cell on the way", painted and editor.doc.level.hazards.size() == 7, str(editor.doc.level.hazards.keys()))
			key(KEY_Z, {"ctrl": true})
			check("Ctrl+Z undoes the whole stroke", editor.doc.level.hazards.is_empty())
			click_control(find("Redo"))
			check("the Redo button brings it back", editor.doc.level.hazards.size() == 7)
			click(cell_point(Vector2i(13, 12)), MOUSE_BUTTON_RIGHT)
			check("the right button erases", not editor.doc.level.hazards.has(Vector2i(13, 12)) and editor.doc.level.hazards.size() == 6)
		6:
			# ---- an enemy, and an item into it --------------------------------
			key(KEY_4)
			check("number keys pick a category", editor.category == "Enemies")
		7:
			click_control(find("Slot_walker"))
			click(cell_point(Vector2i(20, 12)))
			var walkers := editor.doc.level.objects_of("walker")
			check("a click puts the enemy on that cell", walkers.size() == 1 and walkers[0]["cell"] == Vector2i(20, 12))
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
			var to := at + Vector2(Grid.T * editor.canvas.zoom * 3, 0)
			move_to(to, MOUSE_BUTTON_MASK_LEFT)
			click_at(to, MOUSE_BUTTON_LEFT, false)
			check("dragging a thing moves it, a 16 px cell at a time", editor.doc.level.objects_of("walker")[0]["cell"] == Vector2i(23, 12),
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
			var a := cell_point(Vector2i(5, 3))
			var b := cell_point(Vector2i(9, 5))
			move_to(a)
			click_at(a, MOUSE_BUTTON_LEFT, true)
			move_to(b, MOUSE_BUTTON_MASK_LEFT)
			click_at(b, MOUSE_BUTTON_LEFT, false)
			var filled := 0
			for x in range(5, 10):
				for y in range(3, 6):
					if editor.doc.level.tiles.has(Vector2i(x, y)):
						filled += 1
			check("a rectangle drag fills the box", filled == 15, str(filled))
			move_to(a)
			click_at(a, MOUSE_BUTTON_RIGHT, true)
			move_to(cell_point(Vector2i(7, 5)))
			click_at(cell_point(Vector2i(7, 5)), MOUSE_BUTTON_RIGHT, false)
			check("a right-drag erases one", not editor.doc.level.tiles.has(Vector2i(6, 4)) and editor.doc.level.tiles.has(Vector2i(9, 4)))
			key(KEY_B)
			# ---- help ------------------------------------------------------------
			key(KEY_F1)
			check("F1 shows the controls", find("HelpOverlay").visible)
			check("and doesn't grant every upgrade (GameState's debug F1)", state.unlocked.is_empty())
			key(KEY_F1)
			check("and hides them", not find("HelpOverlay").visible)
		12:
			# ---- rooms -------------------------------------------------------------
			_rooms_before = JSON.stringify(editor.doc.level.to_dict())
			editor.canvas.zoom = 0.25
			editor.canvas.look_at_point(Vector2(1.5 * 432, 120))
			key(KEY_M)
			check("M is the rooms tool, with its hint in the status bar", editor.tool == "rooms"
				and (find("Status") as Label).text.contains("drag across screens"), (find("Status") as Label).text)
			check("every screen is in an automatic room to start with", editor.doc.level.rooms.is_empty()
				and editor.canvas.rooms().size() == 1 and editor.canvas.rooms()[0]["kind"] == "auto")
			# What the user tried: a drag inside one screen.
			drag(world_point(Vector2(40, 40)), world_point(Vector2(300, 180)))
			var rooms := editor.canvas.rooms()
			check("a drag inside a screen makes a one-screen room", editor.doc.level.rooms.size() == 1
				and EditorLevel.room_of_screen(rooms, Vector2i(0, 0))["kind"] == "drawn"
				and EditorLevel.room_of_screen(rooms, Vector2i(0, 0))["screens"] == Vector2i.ONE
				and EditorLevel.room_of_screen(rooms, Vector2i(1, 0))["kind"] == "auto", str(rooms))
			check("and selects it", editor.selected_room == Vector2i(0, 0))
			# A drag across screens.
			drag(world_point(Vector2(200, 100)), world_point(Vector2(600, 140)))
			rooms = editor.canvas.rooms()
			check("a drag across screens draws a room over them", editor.doc.level.rooms.size() == 1 and rooms.size() == 1
				and rooms[0]["kind"] == "drawn" and rooms[0]["screens"] == Vector2i(2, 1), str(editor.doc.level.rooms))
			# A drag down and a little sideways keeps to one axis, and grows the level downward.
			drag(world_point(Vector2(560, 100)), world_point(Vector2(640, 380)))
			rooms = editor.canvas.rooms()
			check("a drag down past the bottom draws a column and grows the level", editor.doc.level.size == Vector2i(2, 2)
				and EditorLevel.room_of_screen(rooms, Vector2i(1, 1))["screens"] == Vector2i(1, 2)
				and EditorLevel.room_of_screen(rooms, Vector2i(0, 0))["screens"] == Vector2i(1, 1), str(editor.doc.level.rooms))
		13:
			check("the inspector shows the selected room, with Delete", find("Room_Delete") != null
				and editor.selected_room_info().get("screens") == Vector2i(1, 2))
			# The + tab on the right adds a column.
			var tab: Rect2 = editor.canvas.room_handles()["right"]
			var at := editor.canvas.get_global_rect().position + editor.canvas.world_to_local(tab.get_center())
			move_to(at)
			check("hovering a + tab lights it", editor.room_handle == "right")
			click(at)
			check("clicking the + tab adds a column of screens", editor.doc.level.size == Vector2i(3, 2))
			# Splitting at an inner edge, then joining back.
			var room := EditorLevel.room_of_screen(editor.canvas.rooms(), Vector2i(1, 0))
			click(world_point(Vector2(432 * 1.5, 240)))
			check("clicking an edge inside a room splits it", EditorLevel.room_of_screen(editor.canvas.rooms(), Vector2i(1, 0))["screens"] == Vector2i.ONE
				and EditorLevel.room_of_screen(editor.canvas.rooms(), Vector2i(1, 1))["screens"] == Vector2i.ONE, str(room))
			click(world_point(Vector2(432 * 1.5, 240)))
			check("and clicking it again joins them", EditorLevel.room_of_screen(editor.canvas.rooms(), Vector2i(1, 0))["screens"] == Vector2i(1, 2))
			# Right-click deletes.
			click(world_point(Vector2(432 * 1.5, 300)), MOUSE_BUTTON_RIGHT)
			check("right-clicking a room deletes it", EditorLevel.room_of_screen(editor.canvas.rooms(), Vector2i(1, 1)).is_empty()
				and editor.doc.level.rooms.size() == 1)
			click(world_point(Vector2(432 * 0.5, 120)))
			key(KEY_DELETE)
			check("Delete deletes the selected room", editor.doc.level.rooms.is_empty())
			# Back to the level as it was, a step at a time.
			for i in 20:
				if JSON.stringify(editor.doc.level.to_dict()) == _rooms_before:
					break
				key(KEY_Z, {"ctrl": true})
			check("undo takes every room edit back", JSON.stringify(editor.doc.level.to_dict()) == _rooms_before)
			key(KEY_B)
			editor.canvas.zoom = 2.0
			editor.canvas.look_at_point(Vector2(15 * 16, 10 * 16))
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
			move_to(cell_point(Vector2i(20, 5)))
			key(KEY_F6)
		27:
			player = current_scene.get_node_or_null(^"Player") as CharacterBody2D
			check("F6 plays from the mouse, on the floor below it", player != null and current_scene != editor
				and absf(player.global_position.x - (20 * 16 + 8)) < 1.0 and absf(player.global_position.y - 13 * 16) < 1.0,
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
			click(cell_point(Vector2i(15, 6)))
			check("a change marks it unsaved", editor.doc.dirty)
			key(KEY_N, {"ctrl": true})
			check("new asks about unsaved changes", editor.dialog_open() and dialog_button("Cancel") != null)
		32:
			click_control(dialog_button("Cancel"))
			check("cancel keeps the level", not editor.dialog_open() and editor.doc.level.objects_of("hook").size() == 1)
			key(KEY_S, {"ctrl": true})
			check("Ctrl+S saves to its file", not editor.doc.dirty and not editor.dialog_open())
			editor.doc.place("hook", Vector2i(16, 6))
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
		39:
			# ---- the stage panel: putting the level in the game ------------------------
			DirAccess.make_dir_recursive_absolute("user://test_editor_ui")
			ResourceSaver.save(EditorRoute.load_graph("prototype"), ROUTE_COPY)
			EditorRoute.graph_override = {"prototype": ROUTE_COPY}
			editor.doc.set_meta_value("id", ROUTE_ID)
			editor.doc.set_meta_value("name", "Route Test")
			click_control(find("StagePanel"))
			check("Stage opens the stage panel, with the route drawn", editor.dialog_open() and find("RouteDiagram") != null
				and find("StageId") != null and (find("StageId") as LineEdit).text == ROUTE_ID)
			check("a new stage says so", (find("StageIdStatus") as Label).text.begins_with("A new stage"))
			check("its buttons have tooltips", dialog_button("Export_&_add_to_route").tooltip_text != ""
				and dialog_button("Play_in_run").tooltip_text != "" and find("StageAddFrom").tooltip_text != "")
		40:
			click_control(find("StageAddFrom"))
		41:
			var pick := find("StageFromStage0") as OptionButton
			check("adding a way in offers the route's stages", pick != null and pick.item_count >= 5)
			for i in pick.item_count:
				if pick.get_item_text(i).contains("(transit)"):
					pick.select(i)
					pick.item_selected.emit(i)
			for code in ["H", "N", "D"]:
				var next := find("StageNext_" + code) as OptionButton
				for i in next.item_count:
					if next.get_item_text(i).contains("(power_plant)"):
						next.select(i)
						next.item_selected.emit(i)
			check("the settings go into the level", editor.doc.level.stage.get("from") == [["transit", "N"]]
				and editor.doc.level.stage["next"]["D"] == "power_plant", str(editor.doc.level.stage))
			check("and the route with it in has nothing wrong", editor.stage_preview()["problems"].is_empty(), str(editor.stage_preview()["problems"]))
			click_control(dialog_button("Export_&_add_to_route"))
			var written := EditorRoute.load_graph("prototype")
			check("Export & add to route writes the scene", ResourceLoader.exists(LevelFiles.stage_path(ROUTE_ID)))
			check("and puts it on the route", written.has_stage(StringName(ROUTE_ID)) and written.next_stage(&"transit", "N") == StringName(ROUTE_ID)
				and written.next_stage(StringName(ROUTE_ID), "H") == &"power_plant" and written.display_name(StringName(ROUTE_ID)) == "ROUTE TEST")
			check("keeping every other stage", written.stages.size() == 6 and written.next_stage(&"foundry", "D") == &"undercity")
			check("and the panel shows it's there", editor.dialog_open() and (find("StageIdStatus") as Label).text.begins_with("On this route"))
		42:
			# A stage that's already on the route, put there by another level: ask
			# first. (The test stage, never a real one: answering wrong would write it.)
			editor.close_dialog(false)
			var other := editor.doc.level.stage.duplicate(true)
			other.erase("placed")
			editor.doc.set_stage(other)
			editor.open_stage_panel()
		43:
			check("an id already on the route warns it'll be replaced", (find("StageIdStatus") as Label).text.begins_with("Already on this route"))
			_route_written = FileAccess.get_file_as_string(ROUTE_COPY)
			click_control(dialog_button("Export_&_add_to_route"))
			check("and exporting asks before replacing it", editor.dialog_open() and dialog_button("Replace") != null)
			click_control(dialog_button("Cancel"))
			check("cancel replaces nothing", FileAccess.get_file_as_string(ROUTE_COPY) == _route_written
				and editor.dialog_open() and find("RouteDiagram") != null)
		44:
			# A route that would be left broken isn't written.
			editor.close_dialog(false)
			editor.doc.set_meta_value("id", ROUTE_ID + "_b")
			editor.open_stage_panel()
			editor._stage_edit["next"]["H"] = "nowhere"
			var before := FileAccess.get_file_as_string(ROUTE_COPY)
			var stopped := editor.export_and_add_to_route()
			check("a broken route is refused, and nothing written", not stopped.is_empty()
				and FileAccess.get_file_as_string(ROUTE_COPY) == before and not ResourceLoader.exists(LevelFiles.stage_path(ROUTE_ID + "_b")))
			editor.close_dialog(false)
			check("the real route is untouched", not load(EditorRoute.GRAPHS["prototype"]).has_stage(StringName(ROUTE_ID)))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(LevelFiles.stage_path(ROUTE_ID)))
			EditorRoute.graph_override = {}
		45:
			# ---- importing a stage ------------------------------------------------
			editor.doc.dirty = false
			editor._on_file_menu(7)
		46:
			var list := find("StageList") as ItemList
			var at := -1
			for i in list.item_count:
				if list.get_item_text(i).begins_with("res://levels/foundry.tscn"):
					at = i
			check("File > Import stage lists the stage scenes", editor.dialog_open() and at >= 0 and list.item_count >= 5)
			list.select(at)
			click_control(dialog_button("Import"))
			var level := editor.doc.level
			check("importing opens the stage as an editor level", level.id == "foundry" and level.tiles.size() > 250
				and level.rooms.size() == 4 and level.rooms[0]["name"] == "RoomA" and editor.file_path == "" and editor.doc.dirty)
			check("keeping its things' names, its boss and its route", level.objects.any(func(o: Dictionary) -> bool: return o["props"].get("node_name", "") == "Walker1")
				and not level.objects_of("hive_guard").is_empty() and level.stage.get("next", {}).get("N") == "transit")
			check("and says how it went", editor.dialog_open() and find("ImportReport") != null)
			editor.close_dialog(false)
			editor.doc.dirty = false
		47:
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
