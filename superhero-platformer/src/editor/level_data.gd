class_name EditorLevel
extends RefCounted
## A level as the editor knows it: cells and objects on a grid of screens.
## Saved as JSON (see to_dict() for the format, and docs/level-editor.md,
## Contract 3); turned into a playable Level by LevelCompiler.
##
## Cells are Vector2i tile coordinates, 0,0 at the top-left of the first screen.
## One screen is 54 x 30 tiles of 8 px.

const VERSION := 1
const SCREEN := Vector2i(54, 30)
const MAX_SCREENS := Vector2i(24, 12)

var name := "Untitled"
var id := "untitled"
var theme := "greybox"
var music := ""
## In screens.
var size := Vector2i(2, 1)

## Vector2i cell -> Vector2i(col, row) in the tileset's atlas.
var tiles := {}
var background := {}
## Vector2i cell -> {"look": String, and optionally "on", "off", "phase", "damage"}.
var hazards := {}
## Vector2i cell -> true.
var water := {}
## Vector2i cell -> "right" / "left" / "up" / "down".
var currents := {}
## Each {"type": String, "cell": Vector2i, "props": Dictionary, "uid": int}.
## `uid` only lives in memory, so a selection survives undo; it isn't saved.
var objects: Array[Dictionary] = []
## Screens (Vector2i) with a room break on their left edge.
var room_breaks := {}
## Vertical rooms the user marked, each Vector3i(screen x, top screen y, bottom screen y).
var shafts: Array[Vector3i] = []
## Level-wide numbers: "current_speed" (px/s).
var settings := {"current_speed": 60.0}
## Where the editor's view was, so reopening a level puts you back there.
var view := {}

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


## The camera rooms, worked out per Contract 3: boss screens and marked shafts
## are rooms of their own; every other row of used screens becomes horizontal
## rooms, split at empty screens and at room breaks. Each room is
## {"cell": Vector2i screen, "screens": Vector2i, "kind": "auto"/"shaft"/"boss",
## "name": "RoomA"...}, sorted left to right.
func compute_rooms() -> Array[Dictionary]:
	var rooms: Array[Dictionary] = []
	var taken := {}
	for obj in objects:
		if EditorCatalog.is_boss(obj["type"]):
			var s := screen_of(obj["cell"])
			if taken.has(s) or not _screen_in_bounds(s):
				continue
			taken[s] = true
			rooms.append({"cell": s, "screens": Vector2i.ONE, "kind": "boss"})
	for shaft in shafts:
		var top := maxi(shaft.y, 0)
		var bottom := mini(shaft.z, size.y - 1)
		if shaft.x < 0 or shaft.x >= size.x or bottom < top:
			continue
		# A shaft stops short of a boss room in it.
		var y := top
		while y <= bottom:
			if taken.has(Vector2i(shaft.x, y)):
				y += 1
				continue
			var y0 := y
			while y <= bottom and not taken.has(Vector2i(shaft.x, y)):
				taken[Vector2i(shaft.x, y)] = true
				y += 1
			rooms.append({"cell": Vector2i(shaft.x, y0), "screens": Vector2i(1, y - y0), "kind": "shaft"})
	var used := used_screens()
	for sy in size.y:
		var run_start := -1
		for sx in size.x + 1:
			var s := Vector2i(sx, sy)
			var open := sx < size.x and used.has(s) and not taken.has(s)
			var breaks := run_start >= 0 and room_breaks.has(s)
			if run_start >= 0 and (not open or breaks):
				rooms.append({"cell": Vector2i(run_start, sy), "screens": Vector2i(sx - run_start, 1), "kind": "auto"})
				run_start = -1
			if open and run_start < 0:
				run_start = sx
	rooms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: Vector2i = a["cell"]
		var cb: Vector2i = b["cell"]
		return ca.x < cb.x or (ca.x == cb.x and ca.y < cb.y))
	for i in rooms.size():
		rooms[i]["name"] = "Room" + _letters(i)
	return rooms


static func _letters(i: int) -> String:
	var out := ""
	var n := i
	while true:
		out = char(65 + n % 26) + out
		n = floori(n / 26.0) - 1
		if n < 0:
			break
	return out


func _screen_in_bounds(s: Vector2i) -> bool:
	return s.x >= 0 and s.y >= 0 and s.x < size.x and s.y < size.y


## The room (from compute_rooms) holding a pixel point, or {}.
static func room_at(rooms: Array[Dictionary], point: Vector2) -> Dictionary:
	for room in rooms:
		var rect := Rect2(Vector2(room["cell"] * SCREEN * 8), Vector2(room["screens"] * SCREEN * 8))
		if rect.has_point(point):
			return room
	return {}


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
		for layer_name in ["tiles", "background", "hazards", "water", "currents"]:
			var moved := {}
			var layer: Dictionary = get(layer_name)
			for cell in layer:
				moved[cell + cell_shift] = layer[cell]
			set(layer_name, moved)
		for obj in objects:
			obj["cell"] = obj["cell"] + cell_shift
		var breaks := {}
		for s in room_breaks:
			breaks[s + shift] = true
		room_breaks = breaks
		for i in shafts.size():
			shafts[i] = shafts[i] + Vector3i(shift.x, shift.y, shift.y)
	# Drop what's off the edge now.
	for layer_name in ["tiles", "background", "hazards", "water", "currents"]:
		var layer: Dictionary = get(layer_name)
		for cell in layer.keys():
			if not in_bounds(cell):
				layer.erase(cell)
	objects = objects.filter(func(obj: Dictionary) -> bool: return in_bounds(obj["cell"]))
	for s in room_breaks.keys():
		if not _screen_in_bounds(s):
			room_breaks.erase(s)
	shafts = shafts.filter(func(sh: Vector3i) -> bool: return sh.x >= 0 and sh.x < size.x and sh.y < size.y and sh.z >= 0)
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
##   rooms {"mode": "auto", "breaks": ["sx,sy"], "shafts": [[sx, top, bottom]]},
##   settings {"current_speed": 60}, editor {"camera": [x, y], "zoom": 2}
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
	var breaks := []
	for s in room_breaks:
		breaks.append(_key(s))
	breaks.sort()
	var sh := []
	for s in shafts:
		sh.append([s.x, s.y, s.z])
	out["rooms"] = {"mode": "auto", "breaks": breaks, "shafts": sh}
	out["settings"] = settings.duplicate(true)
	if not view.is_empty():
		out["editor"] = view.duplicate(true)
	return out


## Reads a level file's contents. Unknown keys are ignored; a newer version
## than this editor knows is refused. Returns "" or what went wrong.
func from_dict(data: Dictionary) -> String:
	var version := int(data.get("version", 0))
	if version < 1:
		return "Not a level file (no version)."
	if version > VERSION:
		return "This level was saved by a newer editor (version %d)." % version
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
	room_breaks = {}
	shafts.clear()
	var rooms: Variant = data.get("rooms", "auto")
	if rooms is Dictionary:
		for key in rooms.get("breaks", []):
			room_breaks[_cell(key)] = true
		for s in rooms.get("shafts", []):
			if s is Array and s.size() >= 3:
				shafts.append(Vector3i(int(s[0]), int(s[1]), int(s[2])))
	settings = {"current_speed": 60.0}
	var st: Dictionary = data.get("settings", {})
	for k in st:
		settings[k] = st[k]
	view = data.get("editor", {})
	return ""


## JSON numbers all come back as floats; the compiler and the inspector convert
## them by the property's type, so they're kept as they are here.
static func _clean_props(props: Dictionary) -> Dictionary:
	return props.duplicate(true)


func save(path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "\t", false))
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
