class_name EditorMigration
extends RefCounted
## Converts a level file from the 8 px grid (versions 1 and 2) to the 16 px
## grid (version 3). EditorLevel.from_dict() runs it on any older file, so
## levels made before the switch still open; saving writes version 3.
##
## The world keeps its size in pixels -- a screen is still 432 x 240 -- so each
## 2 x 2 block of old cells becomes one new cell:
##
##   tiles       ladders survive (unless the block is mostly wall); then any
##               block with two or more solid cells is solid (cracked if any
##               were cracked, lit-top if any had the lit top); then one-ways;
##               then decor. Ladder tops are worked out again afterwards.
##   background  any back-wall cell fills the block.
##   hazards     any hazard cell fills the block; one that ends up inside a
##               wall moves up onto it, or goes if it's buried.
##   water,      two or more cells fill the block.
##   currents
##   objects     their old pixel position goes to the nearest new cell for
##               their anchor; things that stand on the floor are dropped onto
##               (or lifted out of) the new ground; anything else that wasn't
##               on its new anchor keeps its exact place as an "offset".
##   props       counts in tiles (platform travel, gate and shutter heights,
##               spring power, a boss door) are halved, rounding so nothing
##               gets shorter than it was.
##
## Rooms, sizes and the view are in screens or pixels and don't change.

const OLD_T := 8
const T := Grid.T

## Tile columns (EditorCatalog).
const SOLID := 0
const SOLID_TOP := 1
const LADDER := 2
const LADDER_TOP := 3
const ONEWAY := 4
const BREAKABLE := 6
const SOLID_ALT := 7
const DECOR := 9
const SOLID_FAMILY: Array[int] = [SOLID, SOLID_TOP, BREAKABLE, SOLID_ALT]
const FLOOR_FAMILY: Array[int] = [SOLID, SOLID_TOP, BREAKABLE, SOLID_ALT, ONEWAY]


## The version 3 file for an older one. `data` isn't changed.
static func migrate(data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	out["version"] = 3
	var tiles := _tiles(data.get("tiles", {}))
	out["tiles"] = _out(tiles)
	out["background"] = _out(_any_of(data.get("background", {})))
	out["hazards"] = _hazards(data.get("hazards", {}), tiles)
	out["water"] = _water(data.get("water", []))
	out["currents"] = _currents(data.get("currents", {}))
	var objs := []
	for o in data.get("objects", []):
		if o is Dictionary and o.has("type") and o.has("cell"):
			objs.append(_object(o, tiles))
	out["objects"] = objs
	return out


# ---------------------------------------------------------------------------
# cells
# ---------------------------------------------------------------------------
static func _cell(key: Variant) -> Vector2i:
	var parts := String(key).split(",")
	if parts.size() < 2:
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


static func _key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


static func _block(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(cell.x / 2.0), floori(cell.y / 2.0))


## Old cells grouped by the new cell they fall in: new cell -> [[old cell, value]].
static func _group(layer: Variant) -> Dictionary:
	var out := {}
	if not (layer is Dictionary):
		return out
	for key in layer:
		var cell := _cell(key)
		out.get_or_add(_block(cell), []).append([cell, layer[key]])
	return out


static func _tile_of(value: Variant) -> Vector2i:
	if value is Array and (value as Array).size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i(-1, -1)


static func _out(cells: Dictionary) -> Dictionary:
	var out := {}
	for cell in cells:
		var t: Vector2i = cells[cell]
		out[_key(cell)] = [t.x, t.y]
	return out


## new cell -> Vector2i(col, row) for the Tiles layer.
static func _tiles(layer: Variant) -> Dictionary:
	var out := {}
	var groups := _group(layer)
	# Which of each block's four old cells are wall: 1 top-left, 2 top-right,
	# 4 bottom-left, 8 bottom-right.
	var masks := {}
	for block in groups:
		var m := 0
		for pair in groups[block]:
			if _tile_of(pair[1]).x in SOLID_FAMILY:
				var c: Vector2i = pair[0]
				m |= 1 << ((c.x - block.x * 2) + (c.y - block.y * 2) * 2)
		masks[block] = m
	for block in groups:
		var ladders := 0
		var solids: Array[Vector2i] = []
		var oneways: Array[Vector2i] = []
		var decor: Array[Vector2i] = []
		var rows := {}
		for pair in groups[block]:
			var t := _tile_of(pair[1])
			if t.x < 0:
				continue
			rows[t.y] = rows.get(t.y, 0) + 1
			if t.x == LADDER or t.x == LADDER_TOP:
				ladders += 1
			elif t.x in SOLID_FAMILY:
				solids.append(t)
			elif t.x == ONEWAY:
				oneways.append(t)
			elif t.x == DECOR:
				decor.append(t)
		var row := _most(rows)
		if ladders > 0 and solids.size() <= 2:
			out[block] = Vector2i(LADDER, row)
		elif solids.size() >= 2:
			out[block] = Vector2i(_solid_column(solids), row)
		elif not oneways.is_empty():
			out[block] = Vector2i(ONEWAY, row)
		elif solids.size() == 1 and decor.is_empty() and _continues(groups, block):
			# A lone wall cell, a quarter of the block: kept when it carries on
			# a wall next to it, so the ends of walls and floors don't go short.
			out[block] = Vector2i(_solid_column(solids), row)
		elif not decor.is_empty():
			out[block] = Vector2i(DECOR, row)
	_keep_gaps(out, masks)
	# Ladder tops: the top cell of each run.
	for block in out:
		var t: Vector2i = out[block]
		if t.x == LADDER or t.x == LADDER_TOP:
			var above: Variant = out.get(block + Vector2i.UP, null)
			var is_top: bool = above == null or not ((above as Vector2i).x in [LADDER, LADDER_TOP])
			out[block] = Vector2i(LADDER_TOP if is_top else LADDER, t.y)
	return out


## A gap between two walls whose edges both fall mid-block would come out a
## tile narrower (both half blocks become wall), and a 16 px passage would
## close. So where a thick wall's edge is half a block (A) and, across a run
## of empty blocks, the far wall's edge is the other half of a block (B), A is
## left open instead: the gap keeps its width and moves half a tile. Across:
## the left wall gives way. Up and down: the ceiling does, so floors stay where
## they are. A thin wall (nothing behind its half block) is always kept.
static func _keep_gaps(out: Dictionary, masks: Dictionary) -> void:
	const MAX_RUN := 16
	var drop: Array[Vector2i] = []
	for block: Vector2i in masks:
		var m: int = masks[block]
		if not out.has(block) or not ((out[block] as Vector2i).x in SOLID_FAMILY):
			continue
		# Across: wall in the left column only, thick wall to its left.
		if m == 5 and (masks.get(block + Vector2i.LEFT, 0) & 10) == 10:
			if _far_edge(masks, block, Vector2i.RIGHT, 10, MAX_RUN):
				drop.append(block)
				continue
		# Up and down: wall in the top row only, thick wall above.
		if m == 3 and (masks.get(block + Vector2i.UP, 0) & 12) == 12:
			if _far_edge(masks, block, Vector2i.DOWN, 12, MAX_RUN):
				drop.append(block)
	for block in drop:
		out.erase(block)


## Whether, going dir from block over blocks with no wall in them, the first
## block with wall has exactly mask want (its near half).
static func _far_edge(masks: Dictionary, block: Vector2i, dir: Vector2i, want: int, max_run: int) -> bool:
	for i in range(1, max_run + 2):
		var m: int = masks.get(block + dir * i, 0)
		if m == 0:
			continue
		return m == want
	return false


static func _continues(groups: Dictionary, block: Vector2i) -> bool:
	for other in [block + Vector2i.UP, block + Vector2i.DOWN, block + Vector2i.LEFT, block + Vector2i.RIGHT]:
		var n := 0
		for pair in groups.get(other, []):
			if _tile_of(pair[1]).x in SOLID_FAMILY:
				n += 1
		if n >= 2:
			return true
	return false


static func _solid_column(solids: Array[Vector2i]) -> int:
	var cols := {}
	for t in solids:
		cols[t.x] = cols.get(t.x, 0) + 1
	if cols.has(BREAKABLE):
		return BREAKABLE
	if cols.has(SOLID_TOP):
		return SOLID_TOP
	return _most(cols)


static func _most(counts: Dictionary) -> int:
	var best := 0
	var n := -1
	var keys := counts.keys()
	keys.sort()
	for k in keys:
		if counts[k] > n:
			best = k
			n = counts[k]
	return best


## Any cell fills the block; the most common value wins.
static func _any_of(layer: Variant) -> Dictionary:
	var out := {}
	var groups := _group(layer)
	for block in groups:
		var counts := {}
		var values := {}
		for pair in groups[block]:
			var t := _tile_of(pair[1])
			if t.x < 0:
				continue
			var k := t.y * 100 + t.x
			counts[k] = counts.get(k, 0) + 1
			values[k] = t
		if not counts.is_empty():
			out[block] = values[_most(counts)]
	return out


static func _hazards(layer: Variant, tiles: Dictionary) -> Dictionary:
	var out := {}
	var groups := _group(layer)
	var blocks := groups.keys()
	blocks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for block: Vector2i in blocks:
		# The most common setting in the block; the bottom row's on a tie.
		var counts := {}
		var values := {}
		for pair in groups[block]:
			var text := JSON.stringify(pair[1])
			counts[text] = counts.get(text, 0) + 1 + (0.5 if (pair[0] as Vector2i).y % 2 == 1 else 0.0)
			values[text] = pair[1]
		var best := ""
		var n := -1.0
		var texts := counts.keys()
		texts.sort()
		for text in texts:
			if counts[text] > n:
				best = text
				n = counts[text]
		var at := block
		if _solid_at(tiles, at):
			# Ended up inside a wall: onto it if there's room, else it was the
			# edge of a pit that came out as wall, and it goes.
			if _solid_at(tiles, at + Vector2i.UP):
				continue
			at += Vector2i.UP
		if not out.has(_key(at)):
			out[_key(at)] = values[best]
	return out


static func _solid_at(tiles: Dictionary, cell: Vector2i) -> bool:
	return tiles.has(cell) and (tiles[cell] as Vector2i).x in SOLID_FAMILY


static func _floor_at(tiles: Dictionary, cell: Vector2i) -> bool:
	return tiles.has(cell) and (tiles[cell] as Vector2i).x in FLOOR_FAMILY


static func _water(layer: Variant) -> Array:
	var counts := {}
	if layer is Array:
		for key in layer:
			var b := _block(_cell(key))
			counts[b] = counts.get(b, 0) + 1
	var out := []
	for b in counts:
		if counts[b] >= 2:
			out.append(_key(b))
	out.sort()
	return out


static func _currents(layer: Variant) -> Dictionary:
	var out := {}
	var groups := _group(layer)
	for block in groups:
		if (groups[block] as Array).size() < 2:
			continue
		var counts := {}
		for pair in groups[block]:
			counts[String(pair[1])] = counts.get(String(pair[1]), 0) + 1
		var best := ""
		var n := -1
		for dir in counts:
			if counts[dir] > n:
				best = dir
				n = counts[dir]
		out[_key(block)] = best
	return out


# ---------------------------------------------------------------------------
# objects
# ---------------------------------------------------------------------------
## Where an anchor puts a thing, for a cell on a grid of `t` px.
static func anchor_px(anchor: String, cell: Vector2i, t: int) -> Vector2:
	match anchor:
		"floor":
			return Vector2(cell.x * t + t * 0.5, (cell.y + 1) * t)
		"ceiling":
			return Vector2(cell.x * t + t * 0.5, cell.y * t)
		"centre":
			return Vector2(cell.x * t + t * 0.5, cell.y * t + t * 0.5)
		"platform":
			return Vector2(cell.x * t + 16, cell.y * t + 3)
	return Vector2(cell * t)


## The new cell whose anchor is nearest a pixel position.
static func cell_for(anchor: String, px: Vector2) -> Vector2i:
	match anchor:
		"floor":
			return Vector2i(floori(px.x / T), roundi(px.y / T) - 1)
		"ceiling":
			return Vector2i(floori(px.x / T), roundi(px.y / T))
		"centre":
			return Vector2i(floori(px.x / T), floori(px.y / T))
		"platform":
			return Vector2i(roundi((px.x - 16) / T), roundi((px.y - 3) / T))
	return Vector2i(roundi(px.x / T), roundi(px.y / T))


static func _object(o: Dictionary, tiles: Dictionary) -> Dictionary:
	var out := o.duplicate(true)
	var type := String(o["type"])
	var anchor: String = EditorCatalog.entry(type).get("anchor", "floor")
	var c: Array = o["cell"]
	var props: Dictionary = (o.get("props", {}) as Dictionary).duplicate(true)
	var px := anchor_px(anchor, Vector2i(int(c[0]), int(c[1])), OLD_T)
	var off: Variant = props.get("offset", null)
	if off is Array and (off as Array).size() >= 2:
		px += Vector2(float(off[0]), float(off[1]))
	props.erase("offset")
	var cell := cell_for(anchor, px)
	if anchor == "floor":
		# Out of the new ground, or down onto it if it's just below.
		var lifted := 0
		while _floor_at(tiles, cell) and lifted < 2:
			cell += Vector2i.UP
			lifted += 1
		if lifted == 0 and not _floor_at(tiles, cell + Vector2i.DOWN) and _floor_at(tiles, cell + Vector2i.DOWN * 2):
			cell += Vector2i.DOWN
	elif anchor == "ceiling" and _solid_at(tiles, cell):
		cell += Vector2i.DOWN
	if anchor != "floor":
		var rest := px - anchor_px(anchor, cell, T)
		if rest.length() > 0.01 and rest.length() < T:
			props["offset"] = [rest.x, rest.y]
	_rescale_props(type, props)
	out["cell"] = [cell.x, cell.y]
	if props.is_empty():
		out.erase("props")
	else:
		out["props"] = props
	return out


static func _half_up(value: Variant) -> int:
	return ceili(float(value) / 2.0)


static func _rescale_props(type: String, props: Dictionary) -> void:
	match type:
		"platform":
			for k in ["travel_x", "travel_y"]:
				if props.has(k):
					props[k] = roundi(float(props[k]) / 2.0)
		"gate":
			if props.has("height"):
				props["height"] = maxi(_half_up(props["height"]), 1)
		"shutter":
			if props.has("height"):
				props["height"] = maxi(_half_up(props["height"]), 2)
		"spring":
			if props.has("power"):
				props["power"] = float(props["power"]) / 2.0
	if EditorCatalog.is_boss(type) and props.get("door", null) is Array:
		var door: Array = props["door"]
		if door.size() >= 3:
			props["door"] = [floori(float(door[0]) / 2.0), floori(float(door[1]) / 2.0), ceili((float(door[2]) + 1.0) / 2.0) - 1]
