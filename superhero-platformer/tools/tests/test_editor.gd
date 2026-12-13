extends GameTest
## The level editor's insides: the level file round trip, painting / erasing /
## rectangles / bucket fill / undo / redo, objects on their anchors, items put
## into enemies, rooms, and the compiler's output (tiles, rooms, hazards merged
## into strips, water and currents into rectangles, boss rooms wired up, the
## spawn and the goal). Then a compiled level is played for real: the hero
## spawns on the floor, walks to the goal and finishes, and a playtest leaves
## the save as it found it. Export writes a stage scene that loads and runs.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_editor.gd
##
## The editor's screen, driven with real input, is test_editor_ui.gd.

const EXPORT_PATH := "res://levels/_test_editor_export.tscn"

var state: Node
var played: Node2D
var goal: Node
var walk_started := -1
var export_root: Node2D


func _initialize() -> void:
	keep_saves_safe(self)


func _find_level_nodes() -> void:
	pass


## A small level to work with: two screens of floor on row 12 (y 192), the
## start, a goal.
static func sample() -> EditorLevel:
	var level := EditorLevel.new()
	level.name = "Test Level"
	level.id = "test_level"
	level.size = Vector2i(2, 1)
	var doc := EditorDocument.new(level)
	doc.fill_rect("ground", Rect2i(0, 12, 54, 3))
	doc.place("start", Vector2i(1, 11))
	doc.place("goal", Vector2i(30, 11))
	return level


func step(f: int) -> bool:
	match f:
		2:
			state = root.get_node(^"GameState")
			_data()
			_grid()
			_migration()
			_document()
			_objects()
			_rooms()
			_compiler()
			_boss_room()
			_route()
			_sample()
		3:
			_start_play()
		_:
			if f < 3 + 900:
				return _play(f)
			return true
	return false


static func is_script(node: Object, path: String) -> bool:
	return node != null and node.get_script() != null and (node.get_script() as Script).resource_path == path


# ---------------------------------------------------------------------------
func _data() -> void:
	var level := sample()
	level.theme = "fire"
	level.music = "res://assets/audio/music/stage.wav"
	level.hazards[Vector2i(10, 11)] = {"look": "spikes"}
	level.hazards[Vector2i(11, 11)] = {"look": "flame_jet", "on": 1.0, "off": 2.0}
	level.water[Vector2i(5, 5)] = true
	level.currents[Vector2i(6, 5)] = "up"
	level.add_object("walker", Vector2i(20, 11), {"carries": "health_large"})
	level.rooms.append({"cell": Vector2i(1, 0), "screens": Vector2i.ONE, "name": "RoomQ"})
	level.stage = {"graph": "prototype", "name": "TEST"}
	var text := JSON.stringify(level.to_dict())
	var back := EditorLevel.new()
	var problem := back.from_dict(JSON.parse_string(text))
	check("a level survives JSON", problem == "" and JSON.stringify(back.to_dict()) == text, problem)
	check("the file is JSON, a cell a line", JSON.parse_string(level.to_json()) is Dictionary
		and level.to_json().count("\n") < level.tiles.size() + 40)
	check("the file says its version", level.to_dict()["version"] == EditorLevel.VERSION)
	check("tiles are saved as [col, row] by \"x,y\"", level.to_dict()["tiles"]["3,12"] == [1, 0])
	check("a plain hazard is saved as its look", level.to_dict()["hazards"]["10,11"] == "spikes")
	check("a hazard with settings keeps them", back.hazards[Vector2i(11, 11)]["off"] == 2.0)
	check("a level saved now is on the 16 px grid", level.to_dict()["version"] == 3 and not back.converted_from_8px)
	var future := level.to_dict()
	future["version"] = 99
	check("a newer file is refused", EditorLevel.new().from_dict(future) != "")
	var old := {"version": 1, "name": "x", "rooms": "auto", "size": [3, 1]}
	check("the contract's \"rooms\": \"auto\" reads", EditorLevel.new().from_dict(old) == "")
	var path := "user://test_editor/roundtrip.json"
	check("save and load a file", level.save(path) == OK and EditorLevel.load_file(path) != null
		and EditorLevel.load_file(path).objects.size() == level.objects.size())
	check("ids are made safe for file names", EditorLevel.sanitize_id("My Level-2!") == "my_level_2")


## The 16 px grid: one size everywhere, a screen of 27 x 15, cells to pixels
## and back, a shutter one tile wide, and the editor opening at a size where a
## tile is easy to hit.
func _grid() -> void:
	check("a tile is 16 px and a screen 27 x 15 of them", Grid.T == 16 and EditorLevel.SCREEN == Vector2i(27, 15)
		and EditorLevel.SCREEN * Grid.T == Grid.SCREEN_PX and Grid.SCREEN_PX == Vector2i(432, 240))
	check("the editor, the compiler and the tileset agree", EditorCatalog.T == Grid.T and LevelCompiler.T == Grid.T
		and LevelCanvas.T == Grid.T and EditorCatalog.tileset().tile_size == Vector2i(16, 16))
	check("a level point falls in its 16 px cell", LevelCanvas.world_to_cell(Vector2(31.9, 16.0)) == Vector2i(1, 1)
		and LevelCanvas.world_to_cell(Vector2(-0.1, 47.9)) == Vector2i(-1, 2))
	check("anchors sit on 16 px cells", EditorCatalog.anchor_position("floor", Vector2i(2, 3)) == Vector2(40, 64)
		and EditorCatalog.anchor_position("ceiling", Vector2i(2, 3)) == Vector2(40, 48)
		and EditorCatalog.anchor_position("centre", Vector2i(2, 3)) == Vector2(40, 56))
	var level := EditorLevel.new()
	level.size = Vector2i(2, 1)
	check("a two-screen level is 54 x 15 tiles", level.size_in_tiles() == Vector2i(54, 15)
		and level.in_bounds(Vector2i(53, 14)) and not level.in_bounds(Vector2i(54, 0)) and not level.in_bounds(Vector2i(0, 15)))
	check("a cell's screen", EditorLevel.screen_of(Vector2i(26, 14)) == Vector2i(0, 0) and EditorLevel.screen_of(Vector2i(27, 15)) == Vector2i(1, 1))
	var doc := EditorDocument.new(level)
	doc.fill_rect("ground", Rect2i(0, 12, 54, 3))
	var shutter := doc.place("shutter", Vector2i(20, 11), {"height": 3})
	var root := LevelCompiler.new().compile(level)
	var door := root.get_node_or_null(^"Shutter1")
	check("a shutter is one tile wide and stands on its cell", door and door.get(&"size") == Vector2(16, 48)
		and door.position == Vector2(20 * 16, 9 * 16), str(door.position if door else "none"))
	check("and the editor draws it that wide", EditorIcons.object_rect("shutter", EditorCatalog.full_props(shutter)) == Rect2(-8, -48, 16, 48))
	root.free()
	var strip := (load(EditorCatalog.HAZARD_SCENE) as PackedScene).instantiate()
	check("hazard strips are a tile tall", strip.get(&"size").y == 16.0)
	strip.free()
	var canvas := LevelCanvas.new()
	check("the editor opens at 200%: a tile is 32 screen px, a screen 864 x 480", canvas.zoom == LevelCanvas.DEFAULT_ZOOM
		and LevelCanvas.DEFAULT_ZOOM * Grid.T == 32.0 and LevelCanvas.ZOOMS.has(LevelCanvas.DEFAULT_ZOOM))
	canvas.free()


## A level from the 8 px grid opens on the 16 px one: each 2 x 2 block of old
## cells is one new cell, gaps keep their width, things on the floor stay on
## it, and counts in tiles are halved.
func _migration() -> void:
	var v2 := {"version": 2, "name": "Old", "id": "old", "size": [1, 1], "tiles": {}, "hazards": {}, "water": [],
		"objects": [
			{"type": "start", "cell": [3, 25]},
			{"type": "walker", "cell": [20, 25], "props": {"carries": "tank"}},
			{"type": "civilian", "cell": [11, 19]},
			{"type": "hook", "cell": [40, 10]},
			{"type": "platform", "cell": [44, 12], "props": {"travel_x": 8, "travel_y": -5}},
			{"type": "gate", "cell": [50, 25], "props": {"height": 4}},
			{"type": "shutter", "cell": [52, 25], "props": {"height": 6}},
			{"type": "spring", "cell": [24, 25], "props": {"power": 12.0}},
		], "rooms": [{"cell": [0, 0], "screens": [1, 1], "name": "RoomA"}], "editor": {"camera": [200, 120], "zoom": 2.0}}
	# Ground with its lit top on row 26 (y 208), and a 32 px pit at 35..38
	# whose edges fall mid-block.
	for x in 54:
		if x >= 35 and x <= 38:
			continue
		for y in range(26, 30):
			v2["tiles"]["%d,%d" % [x, y]] = [1 if y == 26 else 0, 0]
	# A one-way at row 20 (y 160) under the civilian, a ladder at column 30
	# from row 18 down to the ground, spikes on the ground.
	for x in range(10, 14):
		v2["tiles"]["%d,20" % x] = [4, 0]
	for y in range(18, 26):
		v2["tiles"]["30,%d" % y] = [3 if y == 18 else 2, 0]
	v2["hazards"]["44,25"] = "spikes"
	v2["hazards"]["45,25"] = "spikes"
	for x in range(0, 6):
		for y in range(0, 4):
			v2["water"].append("%d,%d" % [x, y])
	var level := EditorLevel.new()
	check("an 8 px file opens", level.from_dict(v2) == "" and level.converted_from_8px)
	check("ground: a block of old cells is one cell, lit along the top", level.tiles.get(Vector2i(2, 13)) == Vector2i(1, 0)
		and level.tiles.get(Vector2i(2, 14)) == Vector2i(0, 0) and not level.tiles.has(Vector2i(2, 12)), str(level.tiles.get(Vector2i(2, 13))))
	check("a 32 px pit is still 32 px", not level.tiles.has(Vector2i(17, 13)) and not level.tiles.has(Vector2i(18, 13))
		and level.tiles.has(Vector2i(16, 13)) and level.tiles.has(Vector2i(19, 13)))
	check("a one-way and a ladder survive", level.tiles.get(Vector2i(5, 10), Vector2i(-1, -1)).x == EditorCatalog.ONEWAY
		and level.tiles.get(Vector2i(15, 9), Vector2i(-1, -1)).x == EditorCatalog.LADDER_TOP
		and level.tiles.get(Vector2i(15, 12), Vector2i(-1, -1)).x == EditorCatalog.LADDER)
	check("hazards and water come across", level.hazards.get(Vector2i(22, 12), {}).get("look", "") == "spikes"
		and level.water.size() == 6 and level.water.has(Vector2i(2, 1)))
	var by_type := {}
	for obj in level.objects:
		by_type[obj["type"]] = obj
	check("things on the floor stand on the new floor", by_type["start"]["cell"] == Vector2i(1, 12)
		and by_type["walker"]["cell"] == Vector2i(10, 12) and EditorCatalog.object_position(by_type["walker"]) == Vector2(168, 208))
	check("and on the one-way", by_type["civilian"]["cell"] == Vector2i(5, 9), str(by_type["civilian"]["cell"]))
	check("a hook keeps its exact place", EditorCatalog.object_position(by_type["hook"]) == Vector2(324, 80))
	check("tile counts are halved", by_type["platform"]["props"]["travel_x"] == 4 and by_type["platform"]["props"]["travel_y"] == -3
		and by_type["gate"]["props"]["height"] == 2 and by_type["shutter"]["props"]["height"] == 3
		and by_type["spring"]["props"]["power"] == 6.0)
	check("an item inside an enemy stays inside", by_type["walker"]["props"]["carries"] == "tank")
	check("rooms and the view are in screens and pixels, so they stay", level.rooms[0]["screens"] == Vector2i.ONE
		and level.view["camera"] == [200, 120])
	check("it saves on the 16 px grid", level.to_dict()["version"] == 3)
	var again := EditorLevel.new()
	again.from_dict(JSON.parse_string(JSON.stringify(level.to_dict())))
	check("and opens again as it was, not converted twice", not again.converted_from_8px and again.tiles == level.tiles)
	var problems := EditorValidator.check(level)
	check("the editor says to check it over", problems.any(func(p: Dictionary) -> bool: return String(p["text"]).contains("8 px")))


func _document() -> void:
	var doc := EditorDocument.new()
	doc.level.size = Vector2i(2, 1)
	doc.begin()
	for x in range(2, 8):
		doc.paint("ground", Vector2i(x, 10))
	doc.commit()
	check("painting ground lights its top edge", doc.level.tiles[Vector2i(4, 10)] == Vector2i(1, 0))
	doc.paint("ground", Vector2i(4, 9))
	check("ground painted on top takes the edge from the one below",
		doc.level.tiles[Vector2i(4, 9)] == Vector2i(1, 0) and doc.level.tiles[Vector2i(4, 10)] == Vector2i(0, 0))
	doc.erase_cell(Vector2i(4, 9))
	check("erasing it puts the edge back", doc.level.tiles[Vector2i(4, 10)] == Vector2i(1, 0))
	check("a stroke is one undo step", doc.undo() and doc.undo() and doc.undo() and doc.level.tiles.is_empty())
	check("and redo brings it back", doc.redo() and doc.level.tiles.size() == 6)
	doc.fill_rect("ladder", Rect2i(10, 5, 1, 4))
	check("a ladder gets its top rung", doc.level.tiles[Vector2i(10, 5)].x == EditorCatalog.LADDER_TOP
		and doc.level.tiles[Vector2i(10, 8)].x == EditorCatalog.LADDER)
	doc.fill_rect("bg", Rect2i(0, 0, 5, 5))
	check("a rectangle fills", doc.level.background.size() == 25)
	var filled := doc.bucket_fill("bg_alt", Vector2i(0, 0))
	check("bucket fill takes the connected area", filled == 25 and doc.level.background[Vector2i(4, 4)].x == EditorCatalog.BG_ALT)
	doc.fill_rect("solid", Rect2i(20, 0, 1, 15))
	var inside := doc.bucket_fill("solid_alt", Vector2i(21, 3))
	check("bucket fill stops at walls", inside == 33 * 15 and not doc.level.tiles.has(Vector2i(19, 3))
		and doc.level.tiles[Vector2i(53, 14)].x == EditorCatalog.SOLID_ALT, str(inside))
	doc.undo()
	doc.paint("spikes", Vector2i(30, 10))
	doc.paint("spikes", Vector2i(31, 10))
	check("hazards are cells", doc.level.hazards[Vector2i(31, 10)]["look"] == "spikes")
	doc.paint("ground", Vector2i(30, 10))
	check("a block replaces the hazard under it", not doc.level.hazards.has(Vector2i(30, 10)))
	doc.paint("flame_jet", Vector2i(32, 12))
	doc.paint("flame_jet", Vector2i(33, 12))
	check("a flame jet starts cycling", doc.level.hazards[Vector2i(32, 12)].get("on", 0.0) > 0.0)
	doc.set_hazard_props(doc.hazard_strip_cells(Vector2i(33, 12)), {"on": 0.5, "phase": 0.25})
	check("a strip's timing is set in one go", doc.level.hazards[Vector2i(32, 12)]["on"] == 0.5
		and doc.level.hazards[Vector2i(33, 12)]["phase"] == 0.25)
	doc.set_theme("ice")
	check("a theme switch moves tiles to its row", doc.level.tiles[Vector2i(4, 10)] == Vector2i(1, 4))
	doc.undo()
	check("and undoes in one step", doc.level.tiles[Vector2i(4, 10)] == Vector2i(1, 0) and doc.level.theme == "greybox")
	doc.place("walker", Vector2i(40, 10))
	check("resizing from the left shifts everything", doc.resize("left", 1) and doc.level.tiles.has(Vector2i(4 + 27, 10))
		and doc.level.objects[0]["cell"] == Vector2i(67, 10))
	doc.resize("right", -2)
	check("shrinking drops what falls off", doc.level.size.x == 1 and doc.level.objects.is_empty()
		and not doc.level.tiles.has(Vector2i(31, 10)))
	doc.undo()
	doc.undo()
	check("undo brings the screens back", doc.level.size.x == 2 and doc.level.objects.size() == 1)


func _objects() -> void:
	var doc := EditorDocument.new()
	doc.level.size = Vector2i(2, 1)
	var walker := doc.place("walker", Vector2i(6, 13))
	check("an enemy stands on its cell's floor", EditorCatalog.object_position(walker) == Vector2(104, 224))
	var hook := doc.place("hook", Vector2i(6, 5))
	check("a hook hangs from its cell's top", EditorCatalog.object_position(hook) == Vector2(104, 80))
	var bar := doc.place("fire_bar", Vector2i(6, 6))
	check("a fire bar turns round its cell's centre", EditorCatalog.object_position(bar) == Vector2(104, 104))
	check("the same thing twice on one cell is refused", doc.place("walker", Vector2i(6, 13)).is_empty())
	doc.place("start", Vector2i(2, 10))
	doc.place("start", Vector2i(5, 10))
	check("there's only ever one start", doc.level.objects_of("start").size() == 1 and doc.level.start_object()["cell"] == Vector2i(5, 10))
	check("an item goes inside an enemy", doc.put_item_in(walker["uid"], "health_large")
		and EditorCatalog.prop(doc.level.object_by_uid(walker["uid"]), "carries") == "health_large")
	check("another replaces it", doc.put_item_in(walker["uid"], "ricochet")
		and doc.level.object_by_uid(walker["uid"])["props"]["carries"] == "ricochet")
	check("a cache can't go inside", not doc.put_item_in(walker["uid"], "upgrade_cache"))
	check("nor an item into a hook", not doc.put_item_in(hook["uid"], "tank"))
	doc.set_prop(walker["uid"], "carries", "")
	check("clearing it leaves nothing in the file", not doc.level.object_by_uid(walker["uid"])["props"].has("carries"))
	doc.undo()
	check("undo puts it back", doc.level.object_by_uid(walker["uid"])["props"].get("carries", "") == "ricochet")
	doc.move_object(walker["uid"], Vector2i(15, 13))
	check("objects move", doc.level.object_by_uid(walker["uid"])["cell"] == Vector2i(15, 13))
	doc.place("bulwark", Vector2i(35, 10))
	doc.place("railrunner", Vector2i(40, 10))
	check("one boss per screen: a second replaces the first", doc.level.objects_of("bulwark").is_empty()
		and doc.level.objects_of("railrunner").size() == 1)
	doc.erase_cell(Vector2i(6, 5))
	check("erasing a cell takes the object on it first", doc.level.objects_of("hook").is_empty())


func _rooms() -> void:
	var level := EditorLevel.new()
	level.size = Vector2i(5, 2)
	for s in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]:
		level.tiles[s * EditorLevel.SCREEN + Vector2i(1, 1)] = Vector2i(0, 0)
	var rooms := level.compute_rooms()
	check("auto rooms: each row of used screens is a room", rooms.size() == 2
		and rooms[0]["cell"] == Vector2i(0, 1) and rooms[0]["screens"] == Vector2i(3, 1) and rooms[0]["kind"] == "auto"
		and rooms[1]["cell"] == Vector2i(2, 0) and rooms[1]["screens"] == Vector2i(3, 1), str(rooms))
	var doc := EditorDocument.new(level)
	# Drawing: a room across two screens replaces that part of the automatic row.
	var drawn := doc.draw_room(Rect2i(0, 1, 2, 1))
	rooms = level.compute_rooms()
	check("a drawn room snaps to the screens it covers", drawn["rect"] == Rect2i(0, 1, 2, 1) and level.rooms.size() == 1)
	check("and the rest of the row stays automatic", rooms.size() == 3
		and EditorLevel.room_of_screen(rooms, Vector2i(0, 1))["kind"] == "drawn"
		and EditorLevel.room_of_screen(rooms, Vector2i(0, 1))["screens"] == Vector2i(2, 1)
		and EditorLevel.room_of_screen(rooms, Vector2i(2, 1))["kind"] == "auto"
		and EditorLevel.room_of_screen(rooms, Vector2i(2, 1))["screens"] == Vector2i(1, 1), str(rooms))
	check("a drawn room is one undo step", doc.undo() and level.rooms.is_empty() and doc.redo() and level.rooms.size() == 1)
	# A room over empty screens: draw first, fill later.
	var empty := EditorLevel.new()
	empty.size = Vector2i(3, 1)
	var edoc := EditorDocument.new(empty)
	edoc.draw_room(Rect2i(1, 0, 1, 1))
	check("a room can be drawn over an empty screen", empty.compute_rooms().size() == 1
		and empty.compute_rooms()[0]["cell"] == Vector2i(1, 0) and empty.compute_rooms()[0]["kind"] == "drawn")
	# One way only: a drag that goes both ways keeps its longer way.
	drawn = doc.draw_room(Rect2i(3, 0, 2, 2))
	check("a room is one screen tall or one wide", drawn["rect"] == Rect2i(3, 0, 2, 1), str(drawn))
	# Drawing across another drawn room cuts it back.
	doc.draw_room(Rect2i(1, 0, 1, 2))
	var left := EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(0, 1))
	check("drawing over a drawn room trims it", left["kind"] == "drawn" and left["screens"] == Vector2i(1, 1)
		and EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(1, 1))["screens"] == Vector2i(1, 2), str(level.rooms))
	doc.draw_room(Rect2i(0, 0, 5, 1))
	var long := EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(2, 0))
	check("and through the middle of one splits it", long["screens"] == Vector2i(5, 1)
		and EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(1, 1))["screens"] == Vector2i(1, 1), str(level.rooms))
	# Splitting and joining.
	var whole := EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(0, 0))
	check("a room splits at a screen", doc.split_room(whole, Vector2i(2, 0))
		and EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(0, 0))["screens"] == Vector2i(2, 1)
		and EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(2, 0))["screens"] == Vector2i(3, 1))
	var a := EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(0, 0))
	var b := EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(2, 0))
	var below := EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(0, 1))
	check("rooms side by side join; a row and a column don't", EditorDocument.can_merge(a, b)
		and not EditorDocument.can_merge(a, below) and doc.merge_rooms(a, b)
		and EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(4, 0))["screens"] == Vector2i(5, 1))
	var auto_level := EditorLevel.new()
	auto_level.size = Vector2i(3, 1)
	for x in 3:
		auto_level.tiles[Vector2i(x * EditorLevel.SCREEN.x + 1, 1)] = Vector2i(0, 0)
	var adoc := EditorDocument.new(auto_level)
	check("splitting an automatic room makes two drawn ones", adoc.split_room(auto_level.compute_rooms()[0], Vector2i(1, 0))
		and auto_level.rooms.size() == 2 and auto_level.compute_rooms().all(func(r: Dictionary) -> bool: return r["kind"] == "drawn"))
	check("a room splits into single screens", adoc.split_room_into_screens(EditorLevel.room_of_screen(auto_level.compute_rooms(), Vector2i(2, 0)))
		and auto_level.compute_rooms().size() == 3)
	var idx := level.drawn_room_index(Vector2i(0, 1))
	check("deleting a drawn room hands its screen back to an automatic room", doc.delete_room(idx)
		and EditorLevel.room_of_screen(level.compute_rooms(), Vector2i(0, 1))["kind"] == "auto")
	# Past the edge: the level grows to fit, and everything shifts with it.
	var grow := EditorLevel.new()
	grow.size = Vector2i(2, 1)
	var gdoc := EditorDocument.new(grow)
	gdoc.place("start", Vector2i(3, 10))
	gdoc.draw_room(Rect2i(0, 0, 2, 1))
	var grew := gdoc.draw_room(Rect2i(-1, 0, 2, 1))
	check("a room drawn past the left edge grows the level", grow.size == Vector2i(3, 1) and grew["grew"] == {"left": 1}
		and grew["rect"] == Rect2i(0, 0, 2, 1), str(grew))
	check("and shifts what was there", grow.start_object()["cell"] == Vector2i(30, 10)
		and EditorLevel.room_of_screen(grow.compute_rooms(), Vector2i(2, 0))["screens"] == Vector2i(1, 1), str(grow.rooms))
	grew = gdoc.draw_room(Rect2i(2, 0, 1, 3))
	check("and past the bottom too", grow.size == Vector2i(3, 3) and grew["rect"] == Rect2i(2, 0, 1, 3))
	var big := EditorLevel.new()
	big.size = Vector2i(23, 1)
	grew = EditorDocument.new(big).draw_room(Rect2i(20, 0, 6, 1))
	check("but no further than 24 screens", big.size.x == EditorLevel.MAX_SCREENS.x and grew["rect"] == Rect2i(20, 0, 4, 1), str(grew))
	# Bosses and names.
	level.add_object("bulwark", Vector2i(4 * 27 + 10, 10))
	rooms = level.compute_rooms()
	var boss := rooms.filter(func(r: Dictionary) -> bool: return r["kind"] == "boss")
	check("a boss's screen is a room of its own, cut out of a drawn room", boss.size() == 1 and boss[0]["cell"] == Vector2i(4, 0)
		and EditorLevel.room_of_screen(rooms, Vector2i(3, 0))["screens"] == Vector2i(4, 1), str(rooms))
	check("rooms are named left to right", rooms[0]["name"] == "RoomA" and rooms[0]["cell"] == Vector2i(0, 0))
	level.rooms[level.drawn_room_index(Vector2i(0, 0))]["name"] = "RoomZ"
	rooms = level.compute_rooms()
	check("a named room keeps its name; the rest skip it", EditorLevel.room_of_screen(rooms, Vector2i(0, 0))["name"] == "RoomZ"
		and rooms.any(func(r: Dictionary) -> bool: return r["name"] == "RoomA"))
	# Version 1 files: breaks and shafts become drawn rooms, the same rooms.
	# They're on the old 8 px grid (54 x 30 tiles a screen): a 2 x 2 block in
	# each used screen, one 16 px tile once converted.
	var v1 := {"version": 1, "name": "old", "size": [5, 2], "tiles": {},
		"rooms": {"mode": "auto", "breaks": ["1,1"], "shafts": [[2, 0, 1]]}}
	for s in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]:
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			v1["tiles"]["%d,%d" % [s.x * 54 + 2 + d.x, s.y * 30 + 2 + d.y]] = [0, 0]
	var old := EditorLevel.new()
	check("a version 1 file still opens", old.from_dict(v1) == "")
	var shapes := old.compute_rooms().map(func(r: Dictionary) -> String: return "%s %s" % [r["cell"], r["screens"]])
	check("with its breaks and shafts as drawn rooms", shapes == ["(0, 1) (1, 1)", "(1, 1) (1, 1)", "(2, 0) (1, 2)", "(3, 0) (2, 1)"]
		and old.rooms.size() == 4, str(shapes))
	check("and saves as version 3", old.to_dict()["version"] == 3 and old.to_dict()["rooms"] is Array and old.converted_from_8px)


func _compiler() -> void:
	var level := sample()
	var doc := EditorDocument.new(level)
	doc.fill_rect("spikes", Rect2i(15, 11, 4, 1))
	doc.fill_rect("flame_jet", Rect2i(19, 11, 2, 1))
	doc.fill_rect("ladder", Rect2i(25, 5, 1, 7))
	doc.paint("breakable", Vector2i(35, 10))
	doc.fill_rect("bg", Rect2i(0, 0, 27, 15))
	var walker := doc.place("walker", Vector2i(10, 11))
	doc.put_item_in(walker["uid"], "health_large")
	doc.place("civilian", Vector2i(12, 11), {"display_name": "Milo", "danger_time": 12.0})
	doc.place("upgrade_cache", Vector2i(20, 10), {"upgrade": "air_dash"})
	doc.place("letter_cache", Vector2i(21, 10), {"letter": "G"})
	doc.place("bomb", Vector2i(22, 11))
	doc.place("hook", Vector2i(23, 7))
	doc.place("switch", Vector2i(30, 5), {"channel": "gate1"})
	doc.place("gate", Vector2i(32, 11), {"channel": "gate1", "height": 2})
	doc.place("platform", Vector2i(40, 10), {"travel_x": 5})
	doc.place("hopper", Vector2i(45, 11), {"paths": "D"})
	doc.place("sign", Vector2i(2, 7), {"text": "HI"})
	var compiler := LevelCompiler.new()
	var root := compiler.compile(level)
	check("the root is a Level", is_script(root, "res://src/level/level.gd") and root.get(&"stage_id") == &"test_level")
	check("with the generators' layers", root.get_node_or_null(^"Background") is TileMapLayer
		and root.get_node_or_null(^"Tiles") is TileMapLayer and root.get_node(^"Background").z_index == -10)
	var tiles: TileMapLayer = root.get_node(^"Tiles")
	check("on the shared tileset", tiles.tile_set == load(EditorCatalog.TILESET_PATH)
		and tiles.get_cell_atlas_coords(Vector2i(3, 12)) == Vector2i(1, 0)
		and tiles.get_cell_atlas_coords(Vector2i(3, 13)) == Vector2i(0, 0))
	check("on the 16 px grid", tiles.tile_set.tile_size == Vector2i(Grid.T, Grid.T) and Grid.T == 16
		and tiles.map_to_local(Vector2i(3, 12)) == Vector2(56, 200))
	check("the back wall is on the background layer", (root.get_node(^"Background") as TileMapLayer).get_used_cells().size() == 27 * 15)
	var rooms: Node = root.get_node_or_null(^"Rooms")
	check("rooms come out of the screens", rooms and rooms.get_child_count() == 1
		and rooms.get_child(0).get(&"screens") == Vector2i(2, 1))
	var spawn := root.get_node_or_null(^"PlayerSpawn") as Node2D
	check("PlayerSpawn stands on the start's floor", spawn and spawn.position == Vector2(24, 192))
	check("ladders, breakables, tracker and alert are there", root.has_node(^"Ladders") and root.has_node(^"Breakables")
		and root.has_node(^"RescueTracker") and root.has_node(^"Alert")
		and root.get_node(^"Ladders").get(&"tile_layer") == tiles)
	var hazards := root.get_children().filter(func(n: Node) -> bool: return is_script(n, "res://src/level/hazard.gd"))
	check("hazard cells merge into one strip per kind", hazards.size() == 2, str(hazards.size()))
	var spikes: Node2D = hazards.filter(func(h: Node) -> bool: return h.look == EditorCatalog.hazard_look_index("spikes"))[0]
	check("a strip covers its cells", spikes.position == Vector2(240, 176) and spikes.size == Vector2(64, 16))
	var jets: Node2D = hazards.filter(func(h: Node) -> bool: return h.look == EditorCatalog.hazard_look_index("flame_jet"))[0]
	check("a flame jet cycles", jets.on_time > 0.0 and jets.off_time > 0.0)
	var enemy := root.get_node_or_null(^"Walker1")
	check("an enemy is placed on its anchor", enemy and enemy.position == Vector2(168, 192))
	if enemy and &"carries" in enemy:
		check("and carries its item", enemy.get(&"carries") == EditorCatalog.PICKUP_KINDS["health_large"])
	else:
		print("SKIP  enemies can't carry items yet (the content kit adds 'carries')")
	var civ := root.find_child("Civilian1", false, false)
	check("a civilian has a name and a clock", civ and civ.display_name == "Milo" and civ.danger_time == 12.0)
	var cache := root.get_node_or_null(^"Cache1")
	check("a cache holds its upgrade", cache and cache.upgrade and cache.upgrade.id == &"air_dash")
	check("a letter cache its letter", root.get_node_or_null(^"Cache2") and root.get_node(^"Cache2").letter == "G")
	var can := root.get_node_or_null(^"Canister1")
	check("a canister holds its weapon", can and can.kind == EditorCatalog.SPECIAL_KIND and can.special.id == &"bomb")
	var names := root.get_children().map(func(n: Node) -> String: return n.name)
	check("a switch goes in before the machine it drives", names.find("Switch1") >= 0 and names.find("Switch1") < names.find("Gate1"))
	check("a 2-tile gate is two panels", root.has_node(^"Gate2") and not root.has_node(^"Gate3")
		and root.get_node(^"Gate1").get(&"opening") == Vector2(0, -32))
	var platform := root.get_node_or_null(^"Platform1")
	check("a platform's left end sits on its cell", platform and platform.position == Vector2(40 * 16 + 16, 163)
		and platform.get(&"travel") == Vector2(80, 0) and platform.get(&"always_on"))
	var pop := root.get_node_or_null(^"Pop_Dark")
	check("an object for dark arrivals goes into a population", pop and pop.has_node(^"Hopper1")
		and pop.get(&"on_paths") == ["D"] and not pop.get(&"on_first_visit"))
	check("a sign is a faint label", root.get_node_or_null(^"Sign1") is Label and root.get_node(^"Sign1").text == "HI")
	check("the compile had nothing to warn about", compiler.warnings.filter(func(w: String) -> bool:
		return not w.contains("carry")).is_empty(), str(compiler.warnings))
	root.free()

	# water and currents
	var wl := EditorLevel.new()
	for x in range(0, 10):
		for y in range(0, 4):
			wl.water[Vector2i(x, y)] = true
	for x in range(10, 14):
		wl.water[Vector2i(x, 0)] = true
	wl.currents[Vector2i(3, 3)] = "right"
	wl.currents[Vector2i(4, 3)] = "right"
	wl.currents[Vector2i(5, 3)] = "up"
	var rects := LevelCompiler.merge_rects(wl.water)
	check("water cells merge into rectangles", rects.size() == 2 and rects[0]["rect"] == Rect2i(0, 0, 14, 1)
		and rects[1]["rect"] == Rect2i(0, 1, 10, 3), str(rects))
	var currents := LevelCompiler.merge_rects(wl.currents)
	check("currents merge by direction", currents.size() == 2, str(currents))
	if ResourceLoader.exists(EditorCatalog.WATER_SCENE) and ResourceLoader.exists(EditorCatalog.CURRENT_SCENE):
		var wroot := LevelCompiler.new().compile(wl)
		var zones := wroot.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Water"))
		var pushes := wroot.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Current"))
		check("water zones come out sized", zones.size() == 2 and zones[0].get(&"size") == Vector2(224, 16))
		check("currents push their way", pushes.size() == 2 and pushes.any(func(n: Node) -> bool: return n.get(&"push").x > 0.0)
			and pushes.any(func(n: Node) -> bool: return n.get(&"push").y < 0.0))
		wroot.free()
	else:
		print("SKIP  water and current scenes aren't built yet")


func _boss_room() -> void:
	var level := EditorLevel.new()
	level.size = Vector2i(2, 1)
	var doc := EditorDocument.new(level)
	doc.fill_rect("ground", Rect2i(0, 12, 54, 3))
	doc.fill_rect("ground", Rect2i(27, 0, 1, 9))       # the boss room's left wall, a 3-tile doorway under it
	doc.fill_rect("ground", Rect2i(53, 0, 1, 12))
	doc.place("start", Vector2i(1, 11))
	doc.place("bulwark", Vector2i(47, 11))
	doc.place("goal", Vector2i(40, 11))
	doc.place("hook", Vector2i(35, 6))
	var compiler := LevelCompiler.new()
	var root := compiler.compile(level)
	var arena := root.get_node_or_null(^"BossArena")
	check("a boss makes a BossArena at its screen", is_script(arena, "res://src/bosses/boss_arena.gd") and arena.position == Vector2(432, 0))
	check("with the boss inside, on the arena's coordinates", arena and arena.has_node(^"Bulwark")
		and arena.get_node(^"Bulwark").position == Vector2(47 * 16 + 8 - 432, 192))
	var door := arena.get_node_or_null(^"EntryDoor") if arena else null
	check("a shutter fills the left doorway, one tile wide", is_script(door, "res://src/level/shutter_door.gd") and door.position == Vector2(0, 9 * 16)
		and door.size == Vector2(16, 48), str(door.position if door else "none"))
	var exit := arena.get_node_or_null(^"Exit") if arena else null
	check("the goal in the room becomes the hidden exit", exit and exit.position == Vector2(40 * 16 + 8 - 432, 192) and root.find_children("Goal*", "", false).is_empty())
	check("other things in the room stay in the level", root.has_node(^"Hook1"))
	var rooms: Node = root.get_node(^"Rooms")
	check("the boss room is its own room", rooms.get_child_count() == 2)
	root.free()


## The Stage panel's insides: placing a stage on a route, the checks that
## stop a broken one being written, the way a run arrives, and the outro.
func _route() -> void:
	var graph := EditorRoute.load_graph("prototype")
	check("the prototype route loads", graph != null and graph.has_stage(&"foundry"))
	var s := {"name": "MY STAGE", "from": [["transit", "N"]], "next": {"H": "power_plant", "N": "power_plant", "D": "power_plant"}, "first": false}
	var placed := EditorRoute.apply(graph.stages, graph.first_stage, &"my_stage", s)
	var stages: Dictionary = placed["stages"]
	check("placing a stage adds its entry and points the way in at it", stages.has(&"my_stage")
		and stages[&"transit"]["N"] == &"my_stage" and stages[&"my_stage"]["D"] == &"power_plant"
		and stages[&"my_stage"]["name"] == "MY STAGE" and stages.size() == graph.stages.size() + 1)
	check("and keeps every other entry", stages[&"foundry"] == graph.stages[&"foundry"] and stages[&"transit"]["H"] == &"power_plant")
	var problems := EditorRoute.check(stages, placed["first"], &"my_stage")
	check("a sound route has nothing wrong", problems.is_empty(), str(problems))
	var lonely := EditorRoute.apply(graph.stages, graph.first_stage, &"my_stage", {"name": "X", "from": [], "next": {}})
	problems = EditorRoute.check(lonely["stages"], lonely["first"], &"my_stage")
	check("a stage nothing leads to is a warning", problems.size() == 1 and problems[0]["level"] == "warning", str(problems))
	var broken := EditorRoute.apply(graph.stages, graph.first_stage, &"my_stage", {"name": "X", "from": [["foundry", "H"]], "next": {"H": "nowhere"}})
	problems = EditorRoute.check(broken["stages"], broken["first"], &"my_stage")
	check("a link to a stage that isn't there is an error", problems.any(func(p: Dictionary) -> bool: return p["level"] == "error"), str(problems))
	problems = EditorRoute.check(stages, placed["first"], &"other_stage")
	check("so is a stage with no scene", problems.any(func(p: Dictionary) -> bool: return p["level"] == "error" and String(p["text"]).contains("my_stage")), str(problems))
	# A level already on the route reads its place from the graph.
	var pp := EditorLevel.new()
	pp.id = "power_plant"
	var ps := EditorRoute.settings_for(pp)
	check("a stage's settings come from the graph", ps["name"] == "POWER PLANT" and (ps["from"] as Array).size() == 9
		and ps["next"]["H"] == "" and ps["first"] == false, str(ps))
	(ps["from"] as Array).remove_at(0)
	var cut := EditorRoute.apply(graph.stages, graph.first_stage, &"power_plant", ps)
	check("a way in taken off the list ends the run there", (cut["cut"] as Array).size() == 1
		and cut["stages"][StringName(cut["cut"][0][0])][cut["cut"][0][1]] == &"")
	# How a run arrives.
	var way := EditorRoute.path_to(graph.stages, graph.first_stage, &"power_plant", "D")
	check("a run can arrive on any path through the route", way.get("stages") == [&"foundry", &"rooftops"] and way.get("history") == ["H", "D"], str(way))
	check("the first stage is arrived at with nothing behind it", EditorRoute.path_to(graph.stages, graph.first_stage, &"foundry", "H") == {"stages": [], "history": []})
	check("and there's no way in on a path nothing leads in by", EditorRoute.path_to(stages, graph.first_stage, &"my_stage", "H").is_empty())
	check("outros are the cutscenes made as outros", EditorRoute.outro_options().any(func(o: Array) -> bool: return o[0] == "res://src/cutscenes/greybox_outro.tscn")
		and not EditorRoute.outro_options().any(func(o: Array) -> bool: return String(o[0]).ends_with("ending.tscn")))
	check("ids are checked", EditorRoute.id_problem("my_stage") == "" and EditorRoute.id_problem("My Stage") != "" and EditorRoute.id_problem("") != "")
	# Writing it: a copy of the graph, so the real one isn't touched.
	DirAccess.make_dir_recursive_absolute("user://test_editor")
	var copy := "user://test_editor/prototype_graph.tres"
	ResourceSaver.save(graph, copy)
	EditorRoute.graph_override = {"prototype": copy}
	var level := sample()
	level.id = "my_stage"
	var every_scene := func(_id: StringName) -> bool: return true
	var errors := EditorRoute.save(level, s, every_scene)
	var written := EditorRoute.load_graph("prototype")
	check("saving writes the graph with the stage on it", errors.is_empty() and written.has_stage(&"my_stage")
		and written.next_stage(&"transit", "N") == &"my_stage" and written.stages.size() == graph.stages.size() + 1, str(errors))
	var before := FileAccess.get_file_as_string(copy)
	errors = EditorRoute.save(level, {"name": "X", "from": [], "next": {"H": "nowhere"}}, every_scene)
	check("and refuses to leave it broken", not errors.is_empty() and FileAccess.get_file_as_string(copy) == before)
	check("the real graph is untouched", EditorRoute.GRAPHS["prototype"] != copy and not load(EditorRoute.GRAPHS["prototype"]).has_stage(&"my_stage"))
	EditorRoute.graph_override = {}
	# The outro goes on the stage's goals.
	level.stage = {"outro": "res://src/cutscenes/greybox_outro.tscn"}
	var root := LevelCompiler.new().compile(level)
	check("the stage's outro plays after its goal", root.get_node(^"Goal1").outro == "res://src/cutscenes/greybox_outro.tscn")
	root.free()


## The sample level that ships with the editor opens, checks clean and builds
## without a warning.
func _sample() -> void:
	var errors := []
	var level := EditorLevel.load_file("res://levels/editor/sample.json", errors)
	check("the sample level opens", level != null, str(errors))
	if level == null:
		return
	var problems := EditorValidator.check(level)
	check("and has nothing to warn about", problems.is_empty(), str(problems))
	var compiler := LevelCompiler.new()
	var root := compiler.compile(level)
	check("and builds cleanly, with its shaft and boss room", compiler.warnings.is_empty()
		and root.get_node(^"Rooms").get_child_count() == 3 and root.has_node(^"BossArena/Bulwark")
		and root.has_node(^"BossArena/EntryDoor") and root.has_node(^"Backdrop"), str(compiler.warnings))
	root.free()


# ---------------------------------------------------------------------------
func _start_play() -> void:
	var level := sample()
	var doc := EditorDocument.new(level)
	doc.place("upgrade_cache", Vector2i(15, 11), {"upgrade": "air_dash"})
	doc.place("letter_cache", Vector2i(20, 11), {"letter": "G"})
	doc.place("extra_life", Vector2i(22, 11))
	state.lives = 2
	state.letters.assign(["U"])
	state.unlocked.assign([&"charge_coil"])
	state.autosave = true
	state.save_path = "user://test_editor_progress.json"
	state.save_game()
	_before = state.snapshot()
	_before_file = FileAccess.get_file_as_string(state.save_path)
	var compiler := LevelCompiler.new()
	played = compiler.compile(level, {"playtest": true, "stage_id": &"editor_playtest",
		"script": load("res://src/editor/playtest_level.gd")})
	_editor_stub = Node.new()
	_editor_stub.name = "EditorStub"
	root.add_child(_editor_stub)
	_playtest = EditorPlaytest.new()
	root.add_child(_playtest)
	_playtest.begin(_editor_stub, played, {"infinite_lives": true})


var _before := {}
var _before_file := ""
var _editor_stub: Node
var _playtest: EditorPlaytest
var _returned := false
var _goal_seen := false
var _result := {}


func _play(f: int) -> bool:
	if f == 4:
		player = played.get_node_or_null(^"Player")
		check("the playtest is the current scene, the editor is out", current_scene == played and _editor_stub.get_parent() == null)
		check("the hero is spawned", player != null)
		goal = played.get_node_or_null(^"Goal1")
		check("the goal won't travel anywhere", goal and not goal.auto_advance)
		_playtest.finished.connect(func(r: Dictionary) -> void:
			_returned = true
			_result = r)
		return false
	if not _returned and not is_instance_valid(player):
		return true
	if f == 40:
		check("the hero lands on the floor", player.is_on_floor() and absf(player.global_position.y - 192.0) < 1.0,
			str(player.global_position))
		press(&"move_right")
		walk_started = f
	if not _returned and is_instance_valid(goal) and goal.finished and not _goal_seen:
		_goal_seen = true
		release(&"move_right")
		check("walking right reaches the goal and finishes the level", true, "%d frames" % (f - walk_started))
		check("on the way the run took a cache, a letter and a life", state.has_upgrade(&"air_dash") and state.letters.has("G")
			and state.lives == state.START_LIVES + 1, "%s %s %d" % [state.unlocked, state.letters, state.lives])
	if _returned:
		check("the result came back from the goal", _goal_seen and _result.get("reason") == "goal", str(_result))
		check("and goes back to the editor", _editor_stub.get_parent() == root and current_scene == _editor_stub)
		check("the playtest level is gone", not is_instance_valid(played) or not played.is_inside_tree())
		var now: Dictionary = state.snapshot()
		check("the save in memory is as it was", now == _before, str(now) + "\n" + str(_before))
		check("the save on disk was never written", FileAccess.get_file_as_string(state.save_path) == _before_file)
		_export()
		return true
	if f == 3 + 899:
		check("the hero reached the goal in time", false, str(player.global_position))
		return true
	return false


func _export() -> void:
	var level := sample()
	var doc := EditorDocument.new(level)
	doc.place("walker", Vector2i(15, 11))
	doc.place("bulwark", Vector2i(47, 11))
	var err := LevelCompiler.new().export_scene(level, EXPORT_PATH)
	check("export writes a stage scene", err == OK and ResourceLoader.exists(EXPORT_PATH), error_string(err))
	var packed := ResourceLoader.load(EXPORT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var scene := packed.instantiate() if packed else null
	check("it loads with the stage's parts", is_script(scene, "res://src/level/level.gd") and scene.has_node(^"Tiles") and scene.has_node(^"PlayerSpawn")
		and scene.has_node(^"Walker1") and scene.has_node(^"BossArena/Bulwark") and scene.has_node(^"BossArena/Exit")
		and (scene.get_node(^"Tiles") as TileMapLayer).get_used_cells().size() == 54 * 3)
	check("its ladders know their tile layer", scene and scene.get_node(^"Ladders").get(&"tile_layer") == scene.get_node(^"Tiles"))
	if scene:
		root.add_child(scene)
		check("and it runs as a stage", scene.get_node_or_null(^"Player") != null and scene.get_node_or_null(^"HUD") != null)
		scene.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(EXPORT_PATH))
	state.autosave = false
