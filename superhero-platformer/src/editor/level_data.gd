class_name EditorLevel
extends RefCounted
## A level as the editor knows it: cells and objects on a grid of screens.
## Saved as JSON (see to_dict() for the format, and docs/level-editor.md);
## turned into a playable Level by LevelCompiler.
##
## Cells are Vector2i tile coordinates, 0,0 at the top-left of the first screen.
## One screen is 27 x 15 tiles of 16 px (Grid).

## 3: the 16 px grid. Files from the 8 px grid (versions 1 and 2) are converted
## when they're read (EditorMigration), and `converted_from_8px` is set so the
## editor can say so. Version 2 made rooms a list of drawn rooms; version 1
## files (room breaks and vertical shafts) are converted too.
const VERSION := 3
const SCREEN := Grid.SCREEN
const MAX_SCREENS := Vector2i(24, 12)
const LAYER_NAMES: Array[String] = ["tiles", "background", "hazards", "water", "currents"]

var name := "Untitled"
var id := "untitled"
var theme := "greybox"
var music := ""
## In screens.
var size := Vector2i(2, 1)

## Vector2i cell -> Vector2i(col, row) in the tileset's atlas.
var tiles := {}
var background := {}
## Vector2i cell -> {"look": String, and optionally "on", "off", "phase",
## "damage", "civilians" (false: doesn't hurt civilians), "tint" (an html colour)}.
var hazards := {}
## Vector2i cell -> true.
var water := {}
## Vector2i cell -> "right" / "left" / "up" / "down".
var currents := {}
## Each {"type": String, "cell": Vector2i, "props": Dictionary, "uid": int}.
## `uid` only lives in memory, so a selection survives undo; it isn't saved.
var objects: Array[Dictionary] = []
## Rooms drawn with the Rooms tool, each {"cell": Vector2i top-left screen,
## "screens": Vector2i, "name": String ("" = named automatically)}. One screen
## tall or one screen wide, never overlapping. Screens with something in them
## that no drawn room covers get automatic rooms (see compute_rooms()).
var rooms: Array[Dictionary] = []
## Level-wide settings: "current_speed" (px/s); "backdrop" false leaves the
## far background out of the compiled stage; "auto_rooms" false gives screens
## no drawn room covers no room at all (imported stages are like that).
var settings := {"current_speed": 60.0}
## Where the level sits in the game, for Export & add to route (EditorRoute):
## {"graph": "prototype" / "full", "name", "from": [[stage id, code]],
## "next": {"H", "N", "D"}, "outro": res path, "first": bool}. Empty until set.
var stage := {}
## Where the editor's view was, so reopening a level puts you back there.
var view := {}
## Set by from_dict() when the file was on the old 8 px grid and was converted:
## the level should be checked over before it's saved.
var converted_from_8px := false

var _next_uid := 1


# ---------------------------------------------------------------------------
# basics
# ---------------------------------------------------------------------------
func size_in_tiles() -> Vector2i:
	return size * SCREEN


func in_bounds(cell: Vector2i) -> bool:
	var tiles_size := size_in_tiles()
	return cell.x >= 0 and cell.y >= 0 and cell.x < tiles_size.x and cell.y < tiles_size.y


func theme_row() -> int:
	return EditorCatalog.theme_index(theme)


static func screen_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / SCREEN.x), floori(float(cell.y) / SCREEN.y))


func new_uid() -> int:
	_next_uid += 1
	return _next_uid


func add_object(type: String, cell: Vector2i, props := {}) -> Dictionary:
	var obj := {"type": type, "cell": cell, "props": props.duplicate(true), "uid": new_uid()}
	objects.append(obj)
	return obj


func object_by_uid(uid: int) -> Dictionary:
	for obj in objects:
		if obj["uid"] == uid:
			return obj
	return {}


func objects_of(type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for obj in objects:
		if obj["type"] == type:
			out.append(obj)
	return out


func start_object() -> Dictionary:
	var found := objects_of("start")
	return found[0] if not found.is_empty() else {}


func boss_in_screen(screen: Vector2i) -> Dictionary:
	for obj in objects:
		if EditorCatalog.is_boss(obj["type"]) and screen_of(obj["cell"]) == screen:
			return obj
	return {}


## Whether the tile at a cell blocks (or can be stood on, with `floors`).
func is_solid(cell: Vector2i, floors := false) -> bool:
	if not tiles.has(cell):
		return false
	var col: int = (tiles[cell] as Vector2i).x
	return col in (EditorCatalog.FLOOR_COLUMNS if floors else EditorCatalog.SOLID_COLUMNS)


# ---------------------------------------------------------------------------
# rooms
# ---------------------------------------------------------------------------
## Screens with anything in them.
func used_screens() -> Dictionary:
	var used := {}
	for layer in [tiles, background, hazards, water, currents]:
		for cell in layer:
			used[screen_of(cell)] = true
	for obj in objects:
		used[screen_of(obj["cell"])] = true
	return used


## The camera rooms. Boss screens are rooms of their own; then the drawn rooms
## (less any boss screen in them); then every row of used screens no room
## covers becomes automatic horizontal rooms, split at empty screens. Each room
## is {"cell": Vector2i screen, "screens": Vector2i, "kind": "drawn" / "auto" /
## "boss", "name": "RoomA"..., and for drawn ones "index" into `rooms`}, sorted
## left to right. Rooms keep the name they were given; the rest are lettered in
## order, skipping names that are taken.
func compute_rooms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var taken := {}
	for obj in objects:
		if EditorCatalog.is_boss(obj["type"]):
			var s := screen_of(obj["cell"])
			if taken.has(s) or not screen_in_bounds(s):
				continue
			taken[s] = true
			var room := {"cell": s, "screens": Vector2i.ONE, "kind": "boss", "name": ""}
			var i := drawn_room_index(s)
			if i >= 0 and rooms[i]["screens"] == Vector2i.ONE:
				room["name"] = String(rooms[i].get("name", ""))
			out.append(room)
	for i in rooms.size():
		var r := clip_rect(room_rect(rooms[i]))
		if r.size.x <= 0 or r.size.y <= 0:
			continue
		# A boss screen inside cuts it; the first piece keeps the room's name.
		var pieces := _pieces_without(r, taken)
		for j in pieces.size():
			var piece := pieces[j]
			for y in range(piece.position.y, piece.end.y):
				for x in range(piece.position.x, piece.end.x):
					taken[Vector2i(x, y)] = true
			out.append({"cell": piece.position, "screens": piece.size, "kind": "drawn", "index": i,
				"name": String(rooms[i].get("name", "")) if j == 0 else ""})
	var used := used_screens() if bool(settings.get("auto_rooms", true)) else {}
	for sy in size.y:
		var run_start := -1
		for sx in size.x + 1:
			var s := Vector2i(sx, sy)
			var open := sx < size.x and used.has(s) and not taken.has(s)
			if run_start >= 0 and not open:
				out.append({"cell": Vector2i(run_start, sy), "screens": Vector2i(sx - run_start, 1), "kind": "auto", "name": ""})
				run_start = -1
			if open and run_start < 0:
				run_start = sx
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: Vector2i = a["cell"]
		var cb: Vector2i = b["cell"]
		return ca.x < cb.x or (ca.x == cb.x and ca.y < cb.y))
	var names := {}
	for room in out:
		if room["name"] != "" and not names.has(room["name"]):
			names[room["name"]] = true
		else:
			room["name"] = ""
	var n := 0
	for room in out:
		if room["name"] != "":
			continue
		while names.has("Room" + _letters(n)):
			n += 1
		room["name"] = "Room" + _letters(n)
		names[room["name"]] = true
	return out


## The runs of a line of screens (one screen tall or wide) that aren't taken.
static func _pieces_without(r: Rect2i, taken: Dictionary) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var horizontal := r.size.y == 1
	var length := r.size.x if horizontal else r.size.y
	var run := -1
	for i in length + 1:
		var s := r.position + (Vector2i(i, 0) if horizontal else Vector2i(0, i))
		var free := i < length and not taken.has(s)
		if run >= 0 and not free:
			var n := i - run
			out.append(Rect2i(r.position + (Vector2i(run, 0) if horizontal else Vector2i(0, run)),
				Vector2i(n, 1) if horizontal else Vector2i(1, n)))
			run = -1
		if free and run < 0:
			run = i
	return out


static func _letters(i: int) -> String:
	var out := ""
	var n := i
	while true:
		out = char(65 + n % 26) + out
		n = floori(n / 26.0) - 1
		if n < 0:
			break
	return out


func screen_in_bounds(s: Vector2i) -> bool:
	return s.x >= 0 and s.y >= 0 and s.x < size.x and s.y < size.y


## A room's screens as a rectangle (in screens).
static func room_rect(room: Dictionary) -> Rect2i:
	return Rect2i(room["cell"], room["screens"])


## The part of a screen rectangle inside the level.
func clip_rect(r: Rect2i) -> Rect2i:
	return r.intersection(Rect2i(Vector2i.ZERO, size))


## The drawn room covering a screen, as an index into `rooms`, or -1.
func drawn_room_index(screen: Vector2i) -> int:
	for i in rooms.size():
		if room_rect(rooms[i]).has_point(screen):
			return i
	return -1


## The room (from compute_rooms) holding a pixel point, or {}.
static func room_at(list: Array[Dictionary], point: Vector2) -> Dictionary:
	for room in list:
		var rect := Rect2(Vector2(room["cell"] * SCREEN * Grid.T), Vector2(room["screens"] * SCREEN * Grid.T))
		if rect.has_point(point):
			return room
	return {}


## The room (from compute_rooms) holding a screen, or {}.
static func room_of_screen(list: Array[Dictionary], screen: Vector2i) -> Dictionary:
	for room in list:
		if room_rect(room).has_point(screen):
			return room
	return {}


## A room is one screen tall or one screen wide: the camera scrolls one way.
static func is_line(r: Rect2i) -> bool:
	return r.size.x >= 1 and r.size.y >= 1 and (r.size.x == 1 or r.size.y == 1)


## What's left of a line of screens with a rectangle taken out: at most two
## lines, before and after it.
static func subtract(r: Rect2i, cut: Rect2i) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if not r.intersects(cut):
		out.append(r)
		return out
	if r.size.y == 1:
		if cut.position.x > r.position.x:
			out.append(Rect2i(r.position, Vector2i(cut.position.x - r.position.x, 1)))
		if cut.end.x < r.end.x:
			out.append(Rect2i(Vector2i(cut.end.x, r.position.y), Vector2i(r.end.x - cut.end.x, 1)))
	else:
		if cut.position.y > r.position.y:
			out.append(Rect2i(r.position, Vector2i(1, cut.position.y - r.position.y)))
		if cut.end.y < r.end.y:
			out.append(Rect2i(Vector2i(r.position.x, cut.end.y), Vector2i(1, r.end.y - cut.end.y)))
	return out


## The rooms a version 1 file had: boss screens, its marked vertical shafts,
## then rows of used screens split at empty screens and at room breaks.
func _v1_rooms(breaks: Dictionary, shafts: Array[Vector3i]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var taken := {}
	for obj in objects:
		if EditorCatalog.is_boss(obj["type"]):
			taken[screen_of(obj["cell"])] = true
	for shaft in shafts:
		var top := maxi(shaft.y, 0)
		var bottom := mini(shaft.z, size.y - 1)
		if shaft.x < 0 or shaft.x >= size.x or bottom < top:
			continue
		for piece in _pieces_without(Rect2i(shaft.x, top, 1, bottom - top + 1), taken):
			for y in range(piece.position.y, piece.end.y):
				taken[Vector2i(shaft.x, y)] = true
			out.append({"cell": piece.position, "screens": piece.size, "name": ""})
	var used := used_screens()
	for sy in size.y:
		var run_start := -1
		for sx in size.x + 1:
			var s := Vector2i(sx, sy)
			var open := sx < size.x and used.has(s) and not taken.has(s)
			var cut := run_start >= 0 and breaks.has(s)
			if run_start >= 0 and (not open or cut):
				out.append({"cell": Vector2i(run_start, sy), "screens": Vector2i(sx - run_start, 1), "name": ""})
				run_start = -1
			if open and run_start < 0:
				run_start = sx
	return out


# ---------------------------------------------------------------------------
# resizing
# ---------------------------------------------------------------------------
## Adds (positive) or removes (negative) screens on one side. Anything that ends
## up outside is dropped. Returns false when the size would leave the limits.
func resize(side: String, amount: int) -> bool:
	var new_size := size
	var shift := Vector2i.ZERO
	match side:
		"right":
			new_size.x += amount
		"bottom":
			new_size.y += amount
		"left":
			new_size.x += amount
			shift.x = amount
		"top":
			new_size.y += amount
			shift.y = amount
	if new_size.x < 1 or new_size.y < 1 or new_size.x > MAX_SCREENS.x or new_size.y > MAX_SCREENS.y:
		return false
	size = new_size
	var cell_shift := shift * SCREEN
	if shift != Vector2i.ZERO:
		for layer_name in LAYER_NAMES:
			var moved := {}
			var layer: Dictionary = get(layer_name)
			for cell in layer:
				moved[cell + cell_shift] = layer[cell]
			set(layer_name, moved)
		for obj in objects:
			obj["cell"] = obj["cell"] + cell_shift
		for room in rooms:
			room["cell"] = room["cell"] + shift
	# Drop what's off the edge now.
	for layer_name in LAYER_NAMES:
		var layer: Dictionary = get(layer_name)
		for cell in layer.keys():
			if not in_bounds(cell):
				layer.erase(cell)
	objects = objects.filter(func(obj: Dictionary) -> bool: return in_bounds(obj["cell"]))
	var kept: Array[Dictionary] = []
	for room in rooms:
		var r := clip_rect(room_rect(room))
		if r.size.x > 0 and r.size.y > 0:
			kept.append({"cell": r.position, "screens": r.size, "name": String(room.get("name", ""))})
	rooms = kept
	return true


# ---------------------------------------------------------------------------
# saving
# ---------------------------------------------------------------------------
## The level file:
##   version, name, id, theme, music, size [w, h] in screens,
##   tiles / background {"x,y": [col, row]},
##   hazards {"x,y": "spikes"} or {"x,y": {"look": "flame_jet", "on": 1.2, "off": 1.6, "phase": 0, "damage": 0}},
##   water ["x,y"], currents {"x,y": "right"},
##   objects [{"type": "walker", "cell": [x, y], "props": {"carries": "health_large"}}],
##   rooms [{"cell": [sx, sy], "screens": [w, h], "name": "RoomA"}] (the drawn ones),
##   settings {"current_speed": 60}, stage {...} (see `stage`),
##   editor {"camera": [x, y], "zoom": 2}
func to_dict() -> Dictionary:
	var out := {
		"version": VERSION,
		"name": name, "id": id, "theme": theme, "music": music,
		"size": [size.x, size.y],
		"tiles": _cells_out(tiles), "background": _cells_out(background),
	}
	var hz := {}
	for cell in hazards:
		var h: Dictionary = hazards[cell]
		hz[_key(cell)] = h["look"] if h.size() == 1 else h.duplicate()
	out["hazards"] = hz
	var wl := []
	for cell in water:
		wl.append(_key(cell))
	wl.sort()
	out["water"] = wl
	var cu := {}
	for cell in currents:
		cu[_key(cell)] = currents[cell]
	out["currents"] = cu
	var objs := []
	for obj in objects:
		var o := {"type": obj["type"], "cell": [obj["cell"].x, obj["cell"].y]}
		if not (obj["props"] as Dictionary).is_empty():
			o["props"] = (obj["props"] as Dictionary).duplicate(true)
		objs.append(o)
	out["objects"] = objs
	var rl := []
	for room in rooms:
		var r := {"cell": [room["cell"].x, room["cell"].y], "screens": [room["screens"].x, room["screens"].y]}
		if String(room.get("name", "")) != "":
			r["name"] = String(room["name"])
		rl.append(r)
	out["rooms"] = rl
	out["settings"] = settings.duplicate(true)
	if not stage.is_empty():
		out["stage"] = stage.duplicate(true)
	if not view.is_empty():
		out["editor"] = view.duplicate(true)
	return out


## Reads a level file's contents. Unknown keys are ignored; a newer version
## than this editor knows is refused. Returns "" or what went wrong.
func from_dict(source: Dictionary) -> String:
	var data := source
	var version := int(data.get("version", 0))
	if version < 1:
		return "Not a level file (no version)."
	if version > VERSION:
		return "This level was saved by a newer editor (version %d)." % version
	converted_from_8px = version < 3
	if converted_from_8px:
		data = EditorMigration.migrate(source)
	name = String(data.get("name", "Untitled"))
	id = sanitize_id(String(data.get("id", name)))
	theme = String(data.get("theme", "greybox"))
	if not theme in EditorCatalog.THEMES:
		theme = "greybox"
	music = String(data.get("music", ""))
	var sz: Array = data.get("size", [2, 1])
	size = Vector2i(clampi(int(sz[0]), 1, MAX_SCREENS.x), clampi(int(sz[1]), 1, MAX_SCREENS.y)) if sz.size() >= 2 else Vector2i(2, 1)
	tiles = _cells_in(data.get("tiles", {}))
	background = _cells_in(data.get("background", {}))
	hazards = {}
	var hz: Dictionary = data.get("hazards", {})
	for key in hz:
		var cell := _cell(key)
		var value: Variant = hz[key]
		if value is String:
			hazards[cell] = {"look": value}
		elif value is Dictionary and (value as Dictionary).has("look"):
			var h := {"look": String(value["look"])}
			for k in ["on", "off", "phase", "damage"]:
				if (value as Dictionary).has(k):
					h[k] = float(value[k])
					if k == "damage":
						h[k] = int(value[k])
			if (value as Dictionary).has("civilians"):
				h["civilians"] = bool(value["civilians"])
			if (value as Dictionary).has("tint"):
				h["tint"] = String(value["tint"])
			hazards[cell] = h
	water = {}
	for key in data.get("water", []):
		water[_cell(key)] = true
	currents = {}
	var cu: Dictionary = data.get("currents", {})
	for key in cu:
		if String(cu[key]) in EditorCatalog.CURRENT_DIRS:
			currents[_cell(key)] = String(cu[key])
	objects.clear()
	for o in data.get("objects", []):
		if not (o is Dictionary) or not o.has("type") or not o.has("cell"):
			continue
		var c: Array = o["cell"]
		var props: Dictionary = o.get("props", {})
		add_object(String(o["type"]), Vector2i(int(c[0]), int(c[1])), _clean_props(props))
	rooms = []
	var room_data: Variant = data.get("rooms", [])
	if room_data is Array:
		for r in room_data:
			if not (r is Dictionary) or not r.has("cell") or not r.has("screens"):
				continue
			var rect := clip_rect(Rect2i(int(r["cell"][0]), int(r["cell"][1]), int(r["screens"][0]), int(r["screens"][1])))
			if is_line(rect) and rooms.all(func(o: Dictionary) -> bool: return not room_rect(o).intersects(rect)):
				rooms.append({"cell": rect.position, "screens": rect.size, "name": String(r.get("name", ""))})
	elif room_data is Dictionary:
		# Version 1: automatic rooms split by breaks, plus vertical shafts. A
		# level that used either keeps its rooms exactly, as drawn rooms.
		var breaks := {}
		for key in room_data.get("breaks", []):
			breaks[_cell(key)] = true
		var shafts: Array[Vector3i] = []
		for s in room_data.get("shafts", []):
			if s is Array and s.size() >= 3:
				shafts.append(Vector3i(int(s[0]), int(s[1]), int(s[2])))
		if not breaks.is_empty() or not shafts.is_empty():
			rooms = _v1_rooms(breaks, shafts)
	settings = {"current_speed": 60.0}
	var st: Dictionary = data.get("settings", {})
	for k in st:
		settings[k] = st[k]
	var sd: Variant = data.get("stage", {})
	stage = (sd as Dictionary).duplicate(true) if sd is Dictionary else {}
	view = data.get("editor", {})
	return ""


## JSON numbers all come back as floats; the compiler and the inspector convert
## them by the property's type, so they're kept as they are here.
static func _clean_props(props: Dictionary) -> Dictionary:
	return props.duplicate(true)


## The file's text. Cell layers get one cell a line, so a big stage stays
## readable (and diffs well) rather than five lines a tile.
func to_json() -> String:
	var data := to_dict()
	var lines: Array[String] = []
	var keys := data.keys()
	for i in keys.size():
		var key: String = keys[i]
		var value: Variant = data[key]
		var text := ""
		if key in ["tiles", "background", "hazards", "currents"] and value is Dictionary and not (value as Dictionary).is_empty():
			var rows: Array[String] = []
			# Row by row, left to right, so the file doesn't reshuffle as cells
			# are painted.
			var cells: Array = (value as Dictionary).keys()
			cells.sort_custom(func(a: String, b: String) -> bool:
				var ca := _cell(a)
				var cb := _cell(b)
				return ca.y < cb.y or (ca.y == cb.y and ca.x < cb.x))
			for k in cells:
				rows.append("\t\t%s: %s" % [JSON.stringify(k), JSON.stringify(value[k])])
			text = "{\n%s\n\t}" % ",\n".join(rows)
		elif key in ["objects", "rooms", "water"] and value is Array and not (value as Array).is_empty():
			var rows: Array[String] = []
			for v in value:
				rows.append("\t\t" + JSON.stringify(v, "", false))
			text = "[\n%s\n\t]" % ",\n".join(rows)
		else:
			text = JSON.stringify(value, "", false)
		lines.append("\t%s: %s%s" % [JSON.stringify(key), text, "," if i < keys.size() - 1 else ""])
	return "{\n%s\n}\n" % "\n".join(lines)


func save(path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_json())
	file.close()
	return OK


## Reads a level from a file. Returns null and fills `errors` when it can't.
static func load_file(path: String, errors: Array = []) -> EditorLevel:
	if not FileAccess.file_exists(path):
		errors.append("No file at %s." % path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		errors.append("%s isn't valid JSON." % path.get_file())
		return null
	var level := EditorLevel.new()
	var problem := level.from_dict(parsed)
	if problem != "":
		errors.append(problem)
		return null
	return level


func duplicate_level() -> EditorLevel:
	var copy := EditorLevel.new()
	copy.from_dict(to_dict())
	copy.converted_from_8px = converted_from_8px
	return copy


## A level id is a file name and a stage id: lower case, digits and underscores.
static func sanitize_id(text: String) -> String:
	var out := ""
	for ch in text.to_lower().strip_edges():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif ch in [" ", "_", "-", "."] and not out.ends_with("_"):
			out += "_"
	out = out.strip_edges().trim_prefix("_").trim_suffix("_")
	return out if out != "" else "untitled"


static func _key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


static func _cell(key: Variant) -> Vector2i:
	var parts := String(key).split(",")
	if parts.size() < 2:
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


static func _cells_out(layer: Dictionary) -> Dictionary:
	var out := {}
	for cell in layer:
		var t: Vector2i = layer[cell]
		out[_key(cell)] = [t.x, t.y]
	return out


static func _cells_in(data: Variant) -> Dictionary:
	var out := {}
	if not (data is Dictionary):
		return out
	for key in data:
		var t: Variant = data[key]
		if t is Array and t.size() >= 2:
			out[_cell(key)] = Vector2i(int(t[0]), int(t[1]))
	return out
