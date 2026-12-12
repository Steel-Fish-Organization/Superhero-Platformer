class_name EditorDocument
extends RefCounted
## The level being edited, and every way of changing it, with undo and redo.
## The editor's tools call these; so do the tests. Nothing here knows about the
## screen.
##
## Changes are grouped into steps: begin() opens one, the edits go in, commit()
## closes it as one undo step. A paint stroke is one step however many cells it
## crosses. Calling an edit with no step open makes it a step of its own.

signal changed

const MAX_UNDO := 200
const MAX_FILL := 40000
const LAYERS: Array[String] = ["tiles", "background", "hazards", "water", "currents"]

var level: EditorLevel
## Changed since the last save.
var dirty := false

## Cells set since the last take_touched(), for drawing a stroke as it goes.
var touched := {}

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _step: Dictionary = {}
var _depth := 0


func _init(from: EditorLevel = null) -> void:
	level = from if from != null else EditorLevel.new()


# ---------------------------------------------------------------------------
# steps
# ---------------------------------------------------------------------------
func begin() -> void:
	if _depth == 0:
		_step = {"cells": {}, "objects": null, "snapshot": null}
	_depth += 1


## Closes the step. Returns true if it changed anything.
func commit() -> bool:
	_depth = maxi(_depth - 1, 0)
	if _depth > 0:
		return false
	var step := _step
	_step = {}
	# Drop cells that ended up as they started.
	var cells: Dictionary = step["cells"]
	for layer in cells.keys():
		var layer_cells: Dictionary = cells[layer]
		for cell in layer_cells.keys():
			if layer_cells[cell][0] == layer_cells[cell][1]:
				layer_cells.erase(cell)
		if layer_cells.is_empty():
			cells.erase(layer)
	if step["objects"] != null:
		step["objects_after"] = _copy_objects(level.objects)
		if _same_objects(step["objects"], step["objects_after"]):
			step["objects"] = null
	if step["snapshot"] != null:
		step["snapshot_after"] = level.to_dict()
	if cells.is_empty() and step["objects"] == null and step["snapshot"] == null:
		return false
	_undo.append(step)
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()
	dirty = true
	changed.emit()
	return true


func _open() -> bool:
	if _depth == 0:
		begin()
		return true
	return false


func _close(opened: bool) -> void:
	if opened:
		commit()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	if _undo.is_empty() or _depth > 0:
		return false
	var step: Dictionary = _undo.pop_back()
	_apply(step, 0)
	_redo.append(step)
	dirty = true
	changed.emit()
	return true


func redo() -> bool:
	if _redo.is_empty() or _depth > 0:
		return false
	var step: Dictionary = _redo.pop_back()
	_apply(step, 1)
	_undo.append(step)
	dirty = true
	changed.emit()
	return true


## which: 0 puts the "before" values back, 1 the "after" ones.
func _apply(step: Dictionary, which: int) -> void:
	if step["snapshot"] != null:
		var view := level.view
		level.from_dict(step["snapshot"] if which == 0 else step["snapshot_after"])
		level.view = view
		return
	var cells: Dictionary = step["cells"]
	for layer_name in cells:
		var layer: Dictionary = level.get(layer_name)
		for cell in cells[layer_name]:
			var value: Variant = cells[layer_name][cell][which]
			if value == null:
				layer.erase(cell)
			else:
				layer[cell] = value
	if step["objects"] != null:
		level.objects = _copy_objects(step["objects"] if which == 0 else step["objects_after"])


func clear_history() -> void:
	_undo.clear()
	_redo.clear()


func _copy_objects(objs: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for obj in objs:
		out.append({"type": obj["type"], "cell": obj["cell"], "props": (obj["props"] as Dictionary).duplicate(true), "uid": obj["uid"]})
	return out


func _same_objects(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i]["type"] != b[i]["type"] or a[i]["cell"] != b[i]["cell"] or a[i]["props"] != b[i]["props"] or a[i]["uid"] != b[i]["uid"]:
			return false
	return true


func _touch_objects() -> void:
	if _step["objects"] == null:
		_step["objects"] = _copy_objects(level.objects)


func _touch_all() -> void:
	if _step["snapshot"] == null:
		_step["snapshot"] = level.to_dict()


# ---------------------------------------------------------------------------
# cells
# ---------------------------------------------------------------------------
## Sets (or with null, clears) one cell of a layer, remembering it for undo.
func set_cell(layer_name: String, cell: Vector2i, value: Variant) -> void:
	if not level.in_bounds(cell):
		return
	var opened := _open()
	touched[cell] = true
	var layer: Dictionary = level.get(layer_name)
	var old: Variant = layer.get(cell, null)
	if old is Dictionary:
		old = (old as Dictionary).duplicate()
	var record: Dictionary = _step["cells"].get_or_add(layer_name, {})
	if not record.has(cell):
		record[cell] = [old, null]
	var stored: Variant = value
	if value is Dictionary:
		stored = (value as Dictionary).duplicate()
	if value == null:
		layer.erase(cell)
	else:
		layer[cell] = stored
	record[cell][1] = stored
	_close(opened)


## The cells changed since the last call, and forgets them.
func take_touched() -> Array:
	var out := touched.keys()
	touched.clear()
	return out


func get_cell(layer_name: String, cell: Vector2i) -> Variant:
	return (level.get(layer_name) as Dictionary).get(cell, null)


## Paints a palette entry onto a cell. `tile` overrides the [col, row] for tile
## entries (an eyedropped tile from another theme). Objects go through place().
func paint(entry_id: String, cell: Vector2i, tile := Vector2i(-1, -1)) -> void:
	paint_cells(entry_id, [cell], tile)


func paint_cells(entry_id: String, cells: Array, tile := Vector2i(-1, -1)) -> void:
	var e := EditorCatalog.entry(entry_id)
	if e.is_empty():
		return
	var opened := _open()
	var row := level.theme_row()
	match e["kind"]:
		"tile":
			var t := tile if tile.x >= 0 else Vector2i(e["col"], row)
			for cell in cells:
				if not level.in_bounds(cell):
					continue
				set_cell("tiles", cell, t)
				if level.hazards.has(cell):
					set_cell("hazards", cell, null)
			if tile.x < 0 and e.get("auto", "") != "":
				_fix_auto(cells)
		"bg":
			var t := tile if tile.x >= 0 else Vector2i(e["col"], row)
			for cell in cells:
				set_cell("background", cell, t)
		"bg_fill":
			for cell in cells:
				fill_screen_background(EditorLevel.screen_of(cell), Vector2i(e["col"], row))
		"hazard":
			var h := {"look": e["look"]}
			h.merge(EditorCatalog.HAZARD_DEFAULTS.get(e["look"], {}))
			for cell in cells:
				if not level.in_bounds(cell):
					continue
				if level.tiles.has(cell):
					set_cell("tiles", cell, null)
				set_cell("hazards", cell, h)
		"water":
			for cell in cells:
				set_cell("water", cell, true)
		"current":
			for cell in cells:
				set_cell("currents", cell, e["dir"])
	_close(opened)


## Auto tiles: ground gets its lit top edge wherever there's no solid above,
## ladders their top rung. Run over painted cells and the ones just below.
func _fix_auto(cells: Array) -> void:
	var check := {}
	var painted_set := {}
	for cell in cells:
		painted_set[cell] = true
		check[cell] = true
		check[cell + Vector2i.DOWN] = true
	for cell in check:
		if not level.tiles.has(cell):
			continue
		var t: Vector2i = level.tiles[cell]
		var above: Variant = level.tiles.get(cell + Vector2i.UP, null)
		match t.x:
			EditorCatalog.SOLID, EditorCatalog.SOLID_TOP:
				# Only the cells this stroke painted and the lit edge just under
				# them; a plain solid somewhere else is left as it was put.
				var painted: bool = painted_set.has(cell)
				if not painted and t.x != EditorCatalog.SOLID_TOP:
					continue
				var covered: bool = above != null and (above as Vector2i).x in EditorCatalog.SOLID_COLUMNS
				var want := EditorCatalog.SOLID if covered else EditorCatalog.SOLID_TOP
				if want != t.x:
					set_cell("tiles", cell, Vector2i(want, t.y))
			EditorCatalog.LADDER, EditorCatalog.LADDER_TOP:
				var under_ladder: bool = above != null and (above as Vector2i).x in [EditorCatalog.LADDER, EditorCatalog.LADDER_TOP]
				var want := EditorCatalog.LADDER if under_ladder else EditorCatalog.LADDER_TOP
				if want != t.x:
					set_cell("tiles", cell, Vector2i(want, t.y))


## What's at a cell, most visible first: an object, else the foreground (tile,
## hazard, water, current), else the back wall. `what`: "auto" for that order,
## "bg" for the back wall only, "front" for the foreground only.
func erase_cell(cell: Vector2i, what := "auto") -> bool:
	var opened := _open()
	var done := false
	if what == "auto":
		var hit := objects_at(cell)
		if not hit.is_empty():
			remove_object(hit[-1]["uid"])
			done = true
	if not done and what != "bg":
		var had_tile: Variant = level.tiles.get(cell, null)
		for layer in ["tiles", "hazards", "water", "currents"]:
			if (level.get(layer) as Dictionary).has(cell):
				set_cell(layer, cell, null)
				done = true
		if had_tile != null:
			_expose_below(cell, had_tile)
	if not done and what != "front" and level.background.has(cell):
		set_cell("background", cell, null)
		done = true
	_close(opened)
	return done


## Erasing a block over ground lights the ground's top edge; erasing the top of
## a ladder makes the rung below the new top.
func _expose_below(cell: Vector2i, removed: Vector2i) -> void:
	var below := cell + Vector2i.DOWN
	if not level.tiles.has(below):
		return
	var t: Vector2i = level.tiles[below]
	if removed.x in [EditorCatalog.SOLID, EditorCatalog.SOLID_TOP] and t.x == EditorCatalog.SOLID:
		set_cell("tiles", below, Vector2i(EditorCatalog.SOLID_TOP, t.y))
	elif removed.x in [EditorCatalog.LADDER, EditorCatalog.LADDER_TOP] and t.x == EditorCatalog.LADDER:
		set_cell("tiles", below, Vector2i(EditorCatalog.LADDER_TOP, t.y))


func rect_cells(rect: Rect2i) -> Array:
	var out := []
	var r := rect.abs().intersection(Rect2i(Vector2i.ZERO, level.size_in_tiles()))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


func fill_rect(entry_id: String, rect: Rect2i, tile := Vector2i(-1, -1)) -> void:
	var opened := _open()
	paint_cells(entry_id, rect_cells(rect), tile)
	_close(opened)


func erase_rect(rect: Rect2i, what := "front") -> void:
	var opened := _open()
	var r := rect.abs()
	for obj in level.objects.duplicate():
		if what == "auto" and r.has_point(obj["cell"]):
			remove_object(obj["uid"])
	for cell in rect_cells(rect):
		erase_cell(cell, "front" if what == "auto" else what)
		if what == "auto" and level.background.has(cell):
			set_cell("background", cell, null)
	_close(opened)


## The layer a palette entry paints on.
static func layer_of(entry_id: String) -> String:
	match EditorCatalog.entry(entry_id).get("kind", ""):
		"tile":
			return "tiles"
		"bg", "bg_fill":
			return "background"
		"hazard":
			return "hazards"
		"water":
			return "water"
		"current":
			return "currents"
	return ""


## Flood fill: every cell connected to `cell` that holds what it holds (on the
## entry's layer) gets the entry. Returns how many cells were filled.
func bucket_fill(entry_id: String, cell: Vector2i, tile := Vector2i(-1, -1)) -> int:
	var layer_name := layer_of(entry_id)
	if layer_name == "" or not level.in_bounds(cell):
		return 0
	var layer: Dictionary = level.get(layer_name)
	var target: Variant = layer.get(cell, null)
	var seen := {cell: true}
	var queue: Array[Vector2i] = [cell]
	var region := []
	while not queue.is_empty() and region.size() < MAX_FILL:
		var c: Vector2i = queue.pop_back()
		region.append(c)
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if seen.has(n) or not level.in_bounds(n):
				continue
			seen[n] = true
			if layer.get(n, null) == target:
				queue.append(n)
	var opened := _open()
	paint_cells(entry_id, region, tile)
	_close(opened)
	return region.size()


func fill_screen_background(screen: Vector2i, tile: Vector2i) -> void:
	var opened := _open()
	var origin := screen * EditorLevel.SCREEN
	for y in EditorLevel.SCREEN.y:
		for x in EditorLevel.SCREEN.x:
			var cell := origin + Vector2i(x, y)
			if not level.background.has(cell):
				set_cell("background", cell, tile)
	_close(opened)


func clear_screen_background(screen: Vector2i) -> void:
	var opened := _open()
	var origin := screen * EditorLevel.SCREEN
	for y in EditorLevel.SCREEN.y:
		for x in EditorLevel.SCREEN.x:
			var cell := origin + Vector2i(x, y)
			if level.background.has(cell):
				set_cell("background", cell, null)
	_close(opened)


## The hazard strip a cell is part of: the run of matching cells in its row.
func hazard_strip_cells(cell: Vector2i) -> Array:
	if not level.hazards.has(cell):
		return []
	var h: Dictionary = level.hazards[cell]
	var out := [cell]
	var x := cell.x - 1
	while level.hazards.get(Vector2i(x, cell.y), {}) == h:
		out.push_front(Vector2i(x, cell.y))
		x -= 1
	x = cell.x + 1
	while level.hazards.get(Vector2i(x, cell.y), {}) == h:
		out.append(Vector2i(x, cell.y))
		x += 1
	return out


## Sets cycle times / damage on a set of hazard cells. A value of null clears
## that setting back to the look's default.
func set_hazard_props(cells: Array, values: Dictionary) -> void:
	var opened := _open()
	for cell in cells:
		if not level.hazards.has(cell):
			continue
		var h: Dictionary = (level.hazards[cell] as Dictionary).duplicate()
		for k in values:
			if values[k] == null:
				h.erase(k)
			else:
				h[k] = values[k]
		set_cell("hazards", cell, h)
	_close(opened)


# ---------------------------------------------------------------------------
# objects
# ---------------------------------------------------------------------------
func objects_at(cell: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for obj in level.objects:
		if obj["cell"] == cell:
			out.append(obj)
	return out


## Puts an object down. The start is unique, so placing it moves it; a screen
## holds one boss, so a second replaces the first; the same thing twice on one
## cell is refused. Returns the object, or {}.
func place(type: String, cell: Vector2i, props := {}) -> Dictionary:
	var e := EditorCatalog.entry(type)
	if e.is_empty() or e["kind"] != "object" or not level.in_bounds(cell):
		return {}
	for obj in objects_at(cell):
		if obj["type"] == type:
			return {}
	var opened := _open()
	_touch_objects()
	if e.get("unique", false):
		for obj in level.objects_of(type):
			level.objects.erase(obj)
	if EditorCatalog.is_boss(type):
		var old := level.boss_in_screen(EditorLevel.screen_of(cell))
		if not old.is_empty():
			level.objects.erase(old)
	var obj := level.add_object(type, cell, props)
	_close(opened)
	return obj


func remove_object(uid: int) -> void:
	var obj := level.object_by_uid(uid)
	if obj.is_empty():
		return
	var opened := _open()
	_touch_objects()
	level.objects.erase(obj)
	_close(opened)


## Moves an object to another cell. A boss can't move into a screen that has
## one already.
func move_object(uid: int, cell: Vector2i) -> bool:
	var obj := level.object_by_uid(uid)
	if obj.is_empty() or not level.in_bounds(cell) or obj["cell"] == cell:
		return false
	if EditorCatalog.is_boss(obj["type"]):
		var other := level.boss_in_screen(EditorLevel.screen_of(cell))
		if not other.is_empty() and other["uid"] != uid:
			return false
	var opened := _open()
	_touch_objects()
	obj["cell"] = cell
	_close(opened)
	return true


## Sets one property. Setting it to its default removes it from the file.
func set_prop(uid: int, key: String, value: Variant) -> void:
	var obj := level.object_by_uid(uid)
	if obj.is_empty():
		return
	var opened := _open()
	_touch_objects()
	var props: Dictionary = obj["props"]
	var default: Variant = null
	for field in EditorCatalog.props_for(obj["type"]):
		if field["key"] == key:
			default = field["default"]
	if default != null and typeof(value) == typeof(default) and value == default:
		props.erase(key)
	else:
		props[key] = value
	_close(opened)


## Mario Maker style: an item dropped on an enemy goes inside it. Returns false
## if either isn't the right kind of thing.
func put_item_in(uid: int, item_type: String) -> bool:
	var obj := level.object_by_uid(uid)
	if obj.is_empty() or not EditorCatalog.is_enemy(obj["type"]) or not EditorCatalog.carriable(item_type):
		return false
	set_prop(uid, "carries", item_type)
	return true


# ---------------------------------------------------------------------------
# the level as a whole
# ---------------------------------------------------------------------------
## Name, id, music or a setting. One undo step each.
func set_meta_value(key: String, value: Variant) -> void:
	var opened := _open()
	_touch_all()
	match key:
		"name":
			level.name = String(value)
		"id":
			level.id = EditorLevel.sanitize_id(String(value))
		"music":
			level.music = String(value)
		_:
			level.settings[key] = value
	_close(opened)


## The level's route settings (EditorLevel.stage), as one undo step.
func set_stage(settings: Dictionary) -> void:
	if settings == level.stage:
		return
	var opened := _open()
	_touch_all()
	level.stage = settings.duplicate(true)
	_close(opened)


## Switches theme. Tiles on the old theme's row move to the new one; tiles put
## down from another theme on purpose stay as they are.
func set_theme(theme_name: String) -> void:
	if not theme_name in EditorCatalog.THEMES or theme_name == level.theme:
		return
	var opened := _open()
	_touch_all()
	var old_row := level.theme_row()
	level.theme = theme_name
	var new_row := level.theme_row()
	for layer in [level.tiles, level.background]:
		for cell in layer:
			var t: Vector2i = layer[cell]
			if t.y == old_row:
				layer[cell] = Vector2i(t.x, new_row)
	_close(opened)


func resize(side: String, amount: int) -> bool:
	var opened := _open()
	_touch_all()
	var ok := level.resize(side, amount)
	_close(opened)
	return ok


# ---------------------------------------------------------------------------
# rooms
# ---------------------------------------------------------------------------
## Draws a room over a rectangle of screens. It's kept one screen tall or one
## screen wide (the longer way wins). Drawn rooms it overlaps are cut back to
## what's left of them. A rectangle past the level's edge grows the level to
## fit (up to MAX_SCREENS), shifting everything when it grows left or up.
## Returns {"rect": the room as it ended up, "grew": {side: screens}}, or {}.
func draw_room(rect: Rect2i) -> Dictionary:
	var r := rect.abs()
	if r.size.x <= 0 or r.size.y <= 0:
		return {}
	if r.size.x > 1 and r.size.y > 1:
		if r.size.x >= r.size.y:
			r.size.y = 1
		else:
			r.size.x = 1
	var grow := {"left": maxi(-r.position.x, 0), "right": maxi(r.end.x - level.size.x, 0),
		"top": maxi(-r.position.y, 0), "bottom": maxi(r.end.y - level.size.y, 0)}
	var room_x := EditorLevel.MAX_SCREENS.x - level.size.x
	var room_y := EditorLevel.MAX_SCREENS.y - level.size.y
	grow["right"] = mini(grow["right"], room_x)
	grow["left"] = mini(grow["left"], room_x - grow["right"])
	grow["bottom"] = mini(grow["bottom"], room_y)
	grow["top"] = mini(grow["top"], room_y - grow["bottom"])
	var opened := _open()
	_touch_all()
	for side in grow:
		if grow[side] > 0:
			level.resize(side, grow[side])
	r.position += Vector2i(grow["left"], grow["top"])
	r = level.clip_rect(r)
	if r.size.x <= 0 or r.size.y <= 0:
		_close(opened)
		return {}
	_cut_rooms(r)
	level.rooms.append({"cell": r.position, "screens": r.size, "name": ""})
	_close(opened)
	for side in grow.keys():
		if grow[side] == 0:
			grow.erase(side)
	return {"rect": r, "grew": grow}


## Cuts a rectangle out of every drawn room it overlaps.
func _cut_rooms(r: Rect2i) -> void:
	var kept: Array[Dictionary] = []
	for room in level.rooms:
		var own := EditorLevel.room_rect(room)
		var pieces := EditorLevel.subtract(own, r)
		for i in pieces.size():
			kept.append({"cell": pieces[i].position, "screens": pieces[i].size,
				"name": String(room.get("name", "")) if i == 0 else ""})
	level.rooms = kept


## Removes a drawn room (by its index in level.rooms). Its screens go back to
## automatic rooms, if anything's in them.
func delete_room(index: int) -> bool:
	if index < 0 or index >= level.rooms.size():
		return false
	var opened := _open()
	_touch_all()
	level.rooms.remove_at(index)
	_close(opened)
	return true


## Splits a room (one of compute_rooms()) in two, the second part starting at
## screen `at`. An automatic room becomes two drawn ones.
func split_room(room: Dictionary, at: Vector2i) -> bool:
	if room.is_empty() or room["kind"] == "boss":
		return false
	var r := EditorLevel.room_rect(room)
	if not r.has_point(at) or at == r.position:
		return false
	var first: Rect2i
	var second: Rect2i
	if r.size.y == 1:
		first = Rect2i(r.position, Vector2i(at.x - r.position.x, 1))
		second = Rect2i(Vector2i(at.x, r.position.y), Vector2i(r.end.x - at.x, 1))
	else:
		first = Rect2i(r.position, Vector2i(1, at.y - r.position.y))
		second = Rect2i(Vector2i(r.position.x, at.y), Vector2i(1, r.end.y - at.y))
	var opened := _open()
	_touch_all()
	var keep_name := ""
	if room["kind"] == "drawn":
		keep_name = String(level.rooms[room["index"]].get("name", ""))
		level.rooms.remove_at(room["index"])
	_cut_rooms(r)
	level.rooms.append({"cell": first.position, "screens": first.size, "name": keep_name})
	level.rooms.append({"cell": second.position, "screens": second.size, "name": ""})
	_close(opened)
	return true


## Whether two rooms (from compute_rooms()) can be joined into one: side by
## side on one line, neither a boss room.
static func can_merge(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or a["kind"] == "boss" or b["kind"] == "boss":
		return false
	var ra := EditorLevel.room_rect(a)
	var rb := EditorLevel.room_rect(b)
	if ra == rb or ra.intersects(rb):
		return false
	var u := ra.merge(rb)
	return EditorLevel.is_line(u) and u.get_area() == ra.get_area() + rb.get_area()


## Joins two rooms into one drawn room.
func merge_rooms(a: Dictionary, b: Dictionary) -> bool:
	if not can_merge(a, b):
		return false
	var u := EditorLevel.room_rect(a).merge(EditorLevel.room_rect(b))
	var keep_name := ""
	var drop: Array[int] = []
	for room in [a, b]:
		if room["kind"] == "drawn":
			drop.append(room["index"])
			if keep_name == "":
				keep_name = String(level.rooms[room["index"]].get("name", ""))
	drop.sort()
	var opened := _open()
	_touch_all()
	for i in range(drop.size() - 1, -1, -1):
		level.rooms.remove_at(drop[i])
	_cut_rooms(u)
	level.rooms.append({"cell": u.position, "screens": u.size, "name": keep_name})
	_close(opened)
	return true


## Keeps an automatic room as a drawn one, so it stays as it is whatever is
## painted round it.
func keep_room(room: Dictionary) -> bool:
	if room.is_empty() or room["kind"] != "auto":
		return false
	var opened := _open()
	_touch_all()
	level.rooms.append({"cell": room["cell"], "screens": room["screens"], "name": ""})
	_close(opened)
	return true


## Splits a room into one-screen rooms.
func split_room_into_screens(room: Dictionary) -> bool:
	if room.is_empty() or room["kind"] == "boss" or room["screens"] == Vector2i.ONE:
		return false
	var r := EditorLevel.room_rect(room)
	var opened := _open()
	_touch_all()
	if room["kind"] == "drawn":
		level.rooms.remove_at(room["index"])
	_cut_rooms(r)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			level.rooms.append({"cell": Vector2i(x, y), "screens": Vector2i.ONE, "name": ""})
	_close(opened)
	return true


## Names a drawn room ("" to name it automatically).
func set_room_name(index: int, room_name: String) -> void:
	if index < 0 or index >= level.rooms.size():
		return
	var opened := _open()
	_touch_all()
	level.rooms[index]["name"] = room_name.strip_edges().replace(" ", "")
	_close(opened)


## Swaps in another level wholesale (new, open). Not undoable: history clears.
func replace_level(new_level: EditorLevel) -> void:
	level = new_level
	clear_history()
	dirty = false
	changed.emit()
