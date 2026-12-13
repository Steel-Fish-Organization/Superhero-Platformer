class_name LevelCompiler
extends RefCounted
## Turns an EditorLevel into a Level node built the way the generators build
## stages (tools/level_builder.gd): a Level root, Background and Tiles layers on
## the shared tileset, Rooms, everything placed on its anchor, hazards merged
## into strips, water and currents merged into rectangles, boss rooms as a
## BossArena with the boss, an EntryDoor and a hidden Exit, PlayerSpawn,
## Ladders, Breakables, RescueTracker and Alert.
##
## tools/ isn't in exported builds, so this mirrors what it needs from the
## builder rather than using it.
##
##     var root := LevelCompiler.new().compile(level)           # to play
##     LevelCompiler.new().export_scene(level, "res://levels/x.tscn")

const T := Grid.T
const SCREEN := Grid.SCREEN
const LEVEL_SCRIPT := "res://src/level/level.gd"

## Problems found while compiling, for the editor to show.
var warnings: Array[String] = []

var _root: Node2D
var _counts := {}
## Node names objects ask for (their "node_name" prop), which generated names
## step round, and the names used so far.
var _reserved := {}
var _used := {}
## The name the next _spawn() gives its node, from the object being placed.
var _name_next := ""
## Every node the last _place() made (a gate's panels), for its raw settings.
var _made: Array[Node] = []
var _tiles: TileMapLayer
var _level: EditorLevel


## Builds the level. `options`:
##   playtest: bool   -- goals don't travel anywhere; stage id is unique
##   spawn: Vector2   -- put PlayerSpawn here (pixels) instead of the Start
##   stage_id: StringName
##   script: Script   -- the root's script, in place of level.gd
func compile(level: EditorLevel, options := {}) -> Node2D:
	warnings.clear()
	_counts.clear()
	_reserved.clear()
	_used.clear()
	for obj in level.objects:
		var wanted := String((obj["props"] as Dictionary).get("node_name", ""))
		if wanted != "":
			_reserved[wanted] = true
	_level = level
	var playtest: bool = options.get("playtest", false)
	_root = Node2D.new()
	_root.name = _pascal(level.id)
	var script: Script = options.get("script", load(LEVEL_SCRIPT))
	_root.set_script(script)
	if level.music != "" and ResourceLoader.exists(level.music):
		_root.set(&"music", load(level.music))
	_root.set(&"stage_id", StringName(options.get("stage_id", level.id)))

	if bool(level.settings.get("backdrop", true)):
		_add_backdrop(level)
	var tileset: TileSet = EditorCatalog.tileset()
	var bg := TileMapLayer.new()
	bg.name = "Background"
	bg.tile_set = tileset
	bg.z_index = -10
	bg.collision_enabled = false
	_root.add_child(bg)
	_tiles = TileMapLayer.new()
	_tiles.name = "Tiles"
	_tiles.tile_set = tileset
	_root.add_child(_tiles)
	var missing := {}
	for cell in level.background:
		_set_tile(bg, cell, level.background[cell], missing)
	var has_breakables := false
	for cell in level.tiles:
		var t: Vector2i = level.tiles[cell]
		_set_tile(_tiles, cell, t, missing)
		if t.x == EditorCatalog.BREAKABLE:
			has_breakables = true
	for t in missing:
		warnings.append("Tile column %d of row %d isn't in the tileset yet; drawn with the greybox one." % [t.x, t.y])

	var rooms := level.compute_rooms()
	var rooms_node := Node2D.new()
	rooms_node.name = "Rooms"
	_root.add_child(rooms_node)
	var room_script: Script = load("res://src/room.gd")
	for room in rooms:
		var node := Node2D.new()
		node.name = room["name"]
		node.set_script(room_script)
		node.position = Vector2(room["cell"] * SCREEN * T)
		node.set(&"screens", room["screens"])
		rooms_node.add_child(node)

	# Objects. Switches go in first: a machine looks for its switch when it
	# starts up. A boss screen's boss and goal go into its arena.
	var boss_screens := {}
	for obj in level.objects:
		if EditorCatalog.is_boss(obj["type"]):
			var s := EditorLevel.screen_of(obj["cell"])
			if boss_screens.has(s):
				warnings.append("Two bosses in screen %d,%d: only the first is used." % [s.x, s.y])
				continue
			boss_screens[s] = {"boss": obj, "goals": []}
	var ordered: Array[Dictionary] = []
	for obj in level.objects:
		if obj["type"] == "switch":
			ordered.append(obj)
	for obj in level.objects:
		if obj["type"] != "switch":
			ordered.append(obj)
	var populations := {}
	for obj in ordered:
		var type: String = obj["type"]
		if type == "start" or EditorCatalog.is_boss(type):
			continue
		var s := EditorLevel.screen_of(obj["cell"])
		if type == "goal" and boss_screens.has(s):
			boss_screens[s]["goals"].append(obj)
			continue
		var path_value: Variant = EditorCatalog.prop(obj, "paths")
		var paths: String = "" if path_value == null else String(path_value)
		var parent: Node2D = _root
		if paths != "":
			parent = _population(populations, paths)
		_place_named(obj, parent, playtest)

	_add_hazards(level)
	_add_zones(level)
	for s in boss_screens:
		_add_arena(s, boss_screens[s], playtest)
	for paths in populations:
		_root.move_child(populations[paths], -1)

	var spawn_point := Marker2D.new()
	spawn_point.name = "PlayerSpawn"
	var start := level.start_object()
	if options.has("spawn"):
		spawn_point.position = options["spawn"]
	elif not start.is_empty():
		spawn_point.position = EditorCatalog.object_position(start)
	else:
		warnings.append("No start: the hero starts at the top-left.")
		spawn_point.position = Vector2(T * 3, T * 3)
	_root.add_child(spawn_point)

	var ladders := Node2D.new()
	ladders.name = "Ladders"
	ladders.set_script(load("res://src/ladders.gd"))
	ladders.set(&"tile_layer", _tiles)
	_root.add_child(ladders)
	if has_breakables:
		var breaks := Node2D.new()
		breaks.name = "Breakables"
		breaks.set_script(load("res://src/level/destructible_tiles.gd"))
		breaks.set(&"tile_layer", _tiles)
		_root.add_child(breaks)
	var tracker := Node.new()
	tracker.name = "RescueTracker"
	tracker.set_script(load("res://src/rescue/rescue_tracker.gd"))
	tracker.set(&"stage_id", _root.get(&"stage_id"))
	_root.add_child(tracker)
	var alert := Node.new()
	alert.name = "Alert"
	alert.set_script(load("res://src/rescue/alert.gd"))
	_root.add_child(alert)
	return _root


## Writes the level as a stage scene, the same shape the generators save.
func export_scene(level: EditorLevel, path: String) -> Error:
	var root := compile(level)
	_own(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		err = ResourceSaver.save(packed, path)
	root.free()
	return err


# ---------------------------------------------------------------------------
# pieces
# ---------------------------------------------------------------------------
func _add_backdrop(level: EditorLevel) -> void:
	if not ResourceLoader.exists(EditorCatalog.BACKDROP_SCENE):
		return
	var packed := load(EditorCatalog.BACKDROP_SCENE) as PackedScene
	if packed == null:
		return
	var backdrop := packed.instantiate()
	backdrop.name = "Backdrop"
	if &"theme" in backdrop:
		backdrop.set(&"theme", level.theme_row())
	_root.add_child(backdrop)


func _set_tile(layer: TileMapLayer, cell: Vector2i, tile: Vector2i, missing: Dictionary) -> void:
	var real := EditorCatalog.resolve_tile(tile)
	if real != tile:
		missing[tile] = true
	if real.x >= 0:
		layer.set_cell(cell, 0, real)


func _population(populations: Dictionary, paths: String) -> Node2D:
	if populations.has(paths):
		return populations[paths]
	var names := {"H": "Hero", "N": "Neutral", "D": "Dark"}
	var group := Node2D.new()
	var label := ""
	var on: Array[String] = []
	for ch in paths:
		label += names.get(ch, ch)
		on.append(ch)
	group.name = "Pop_" + label
	group.set_script(load("res://src/level/population.gd"))
	group.set(&"on_paths", on)
	# No arriving path at all (the first stage, or a level played on its own)
	# plays like a neutral arrival.
	group.set(&"on_first_visit", paths.contains("N"))
	_root.add_child(group)
	populations[paths] = group
	return group


func _spawn(path: String, base_name: String, pos: Vector2, parent: Node, props := {}) -> Node2D:
	if not ResourceLoader.exists(path):
		warnings.append("%s isn't built yet; left out." % path)
		return null
	var node := (load(path) as PackedScene).instantiate() as Node2D
	node.name = _take_name(base_name)
	node.position = pos
	for key in props:
		if key in node:
			node.set(key, props[key])
		else:
			warnings.append("%s has no property '%s' yet." % [base_name, key])
	parent.add_child(node)
	return node


## A name for a new node: the one the object asked for if it's free, else
## base_name and the next number not taken.
func _take_name(base_name: String) -> String:
	var wanted := _name_next
	if wanted != "":
		_name_next = next_name(wanted)
		if not _used.has(wanted):
			_used[wanted] = true
			return wanted
		warnings.append("Two things are called %s; one is renamed." % wanted)
	while true:
		_counts[base_name] = _counts.get(base_name, 0) + 1
		var name := "%s%d" % [base_name, _counts[base_name]]
		if not _reserved.has(name) and not _used.has(name):
			_used[name] = true
			return name
	return base_name


## "Gate1" -> "Gate2"; "Cart" -> "Cart2". The names a gate's later panels get.
static func next_name(name: String) -> String:
	var i := name.length()
	while i > 0 and name[i - 1] >= "0" and name[i - 1] <= "9":
		i -= 1
	if i == name.length():
		return name + "2"
	return name.left(i) + str(int(name.substr(i)) + 1)


## Where a gate's panels go (their centres' y), for a gate height px tall
## standing on bottom: 26 px panels stacked up from the floor, the top one
## flush with the gate's top.
static func gate_panels(bottom: float, height: float) -> Array[float]:
	var out: Array[float] = []
	var panels := maxi(ceili(height / 26.0), 1)
	for i in panels:
		var centre_y := bottom - 13.0 - i * 26.0
		if i == panels - 1:
			centre_y = bottom - height + 13.0
		out.append(centre_y)
	return out


## Places an object under its own node name, if it has one, then sets the
## properties it keeps raw (an imported stage's, the editor has no field for).
func _place_named(obj: Dictionary, parent: Node2D, playtest: bool, origin := Vector2.ZERO) -> Node:
	var props: Dictionary = obj["props"]
	_name_next = String(props.get("node_name", ""))
	_made.clear()
	var node := _place(obj, parent, playtest, origin)
	_name_next = ""
	if node and not _made.has(node):
		_made.push_front(node)
	for made in _made:
		apply_raw(made, props.get("raw", {}), warnings)
	return node


## Sets {property: value as var_to_str text} on a node.
static func apply_raw(node: Node, raw: Variant, problems: Array[String]) -> void:
	if not (raw is Dictionary):
		return
	for key in raw:
		var value: Variant = str_to_var(String(raw[key]))
		if key in node:
			node.set(key, value)
		else:
			problems.append("%s has no property '%s'." % [node.name, key])


func _place(obj: Dictionary, parent: Node2D, playtest: bool, offset := Vector2.ZERO) -> Node:
	var type: String = obj["type"]
	var e := EditorCatalog.entry(type)
	if e.is_empty():
		warnings.append("Unknown object '%s' at %s; left out." % [type, obj["cell"]])
		return null
	var p := EditorCatalog.full_props(obj)
	var cell: Vector2i = obj["cell"]
	var pos := EditorCatalog.object_position(obj) - offset
	match e.get("group", ""):
		"enemy":
			var enemy := _spawn(e["scene"], type.capitalize(), pos, parent)
			if enemy and String(p.get("carries", "")) != "":
				_set_carries(enemy, String(p["carries"]))
			return enemy
		"item":
			if EditorCatalog.CANISTERS.has(type):
				return _spawn(e["scene"], "Canister", pos, parent, {
					&"kind": EditorCatalog.SPECIAL_KIND,
					&"special": load("%s/%s.tres" % [EditorCatalog.WEAPON_DIR, type]),
					&"special_ammo": int(p.get("ammo", 28)),
				})
			return _spawn(e["scene"], "Pickup", pos, parent, {&"kind": EditorCatalog.PICKUP_KINDS[type]})
		"cache":
			var props := {&"letter": ""}
			if type == "upgrade_cache":
				var up := "%s/%s.tres" % [EditorCatalog.UPGRADE_DIR, p.get("upgrade", "")]
				if ResourceLoader.exists(up):
					props[&"upgrade"] = load(up)
				else:
					warnings.append("The upgrade cache at %s has no upgrade." % cell)
			else:
				props[&"letter"] = String(p.get("letter", ""))
			return _spawn(e["scene"], "Cache", pos, parent, props)
	match type:
		"goal":
			var goal := _spawn(e["scene"], "Goal", pos, parent)
			if goal and playtest:
				goal.set(&"auto_advance", false)
			if goal:
				_set_outro(goal)
			return goal
		"checkpoint":
			return _spawn(e["scene"], "Checkpoint", pos, parent)
		"civilian":
			return _spawn(e["scene"], "Civilian", pos, parent, {
				&"display_name": String(p["display_name"]), &"danger_time": float(p["danger_time"])})
		"hook":
			return _spawn(e["scene"], "Hook", pos, parent)
		"platform":
			var channel := String(p["channel"])
			var props := {
				&"travel": Vector2(int(p["travel_x"]), int(p["travel_y"])) * T,
				&"seconds": float(p["seconds"]), &"phase": float(p["phase"]),
				&"always_on": channel == "",
			}
			if channel != "":
				props[&"channel"] = StringName(channel)
			var platform := _spawn(e["scene"], "Platform", pos, parent, props)
			if platform and String(p.get("look", "")) == "cart":
				_dress_cart(platform)
			return platform
		"switch":
			return _spawn(e["scene"], "Switch", pos, parent, {
				&"channel": StringName(String(p["channel"])), &"momentary": bool(p["momentary"]),
				&"starts_on": bool(p["starts_on"])})
		"gate":
			# Door panels are 12 x 26 px. Stack enough to fill `height` tiles,
			# standing on this cell's floor; they all slide up by that height.
			var height := maxi(int(p["height"]), 1) * T
			var bottom := pos.y
			var panels := maxi(ceili(height / 26.0), 1)
			var first: Node = null
			for i in panels:
				var centre_y := bottom - 13.0 - i * 26.0
				if i == panels - 1:
					centre_y = bottom - height + 13.0
				var panel := _spawn(e["scene"], "Gate", Vector2(pos.x, centre_y), parent, {
					&"channel": StringName(String(p["channel"])), &"opening": Vector2(0, -height),
					&"inverted": bool(p["inverted"]), &"starts_open": bool(p["starts_open"])})
				if first == null:
					first = panel
				if panel:
					_made.append(panel)
			return first
		"shutter":
			var h := maxi(int(p["height"]), 2)
			var top_left := Vector2(cell.x * T, (cell.y - h + 1) * T) - offset + _nudge(obj)
			return _spawn(e["scene"], "Shutter", top_left, parent, {
				&"size": Vector2(T, h * T), &"opens_from": int(p["opens_from"])})
		"ferris":
			var channel := String(p["channel"])
			var props := {&"cars": int(p["cars"]), &"radius": float(p["radius"]), &"seconds": float(p["seconds"]),
				&"always_on": channel == ""}
			if channel != "":
				props[&"channel"] = StringName(channel)
			return _spawn(e["scene"], "FerrisWheel", pos, parent, props)
		"spring":
			return _spawn(e["scene"], "Spring", pos, parent, {&"power": float(p["power"])})
		"fire_bar":
			return _spawn(e["scene"], "FireBar", pos, parent, {&"length": int(p["length"]), &"speed": float(p["speed"])})
		"icicle", "rubble":
			var node := _spawn(e["scene"], type.capitalize(), pos, parent, {
				&"damage": int(p["damage"]), &"respawn_time": float(p["respawn_time"])})
			if node and &"look" in node:
				var looks: Dictionary = (node.get_script() as Script).get_script_constant_map().get("Look", {})
				if looks.has(type.to_upper()):
					node.set(&"look", looks[type.to_upper()])
			return node
		"sign":
			var label := Label.new()
			label.name = _take_name("Sign")
			label.text = String(p["text"])
			label.position = pos
			label.modulate = Color(1, 1, 1, float(p.get("alpha", 0.32)))
			label.add_theme_font_size_override(&"font_size", 8)
			label.z_index = -5
			parent.add_child(label)
			return label
	warnings.append("Don't know how to place '%s'." % type)
	return null


## An object's "offset" prop, in pixels.
static func _nudge(obj: Dictionary) -> Vector2:
	var off: Variant = (obj.get("props", {}) as Dictionary).get("offset", null)
	if off is Array and (off as Array).size() >= 2:
		return Vector2(float(off[0]), float(off[1]))
	return Vector2.ZERO


## A moving platform dressed as a work cart: amber, two wheels and a tail lamp.
func _dress_cart(cart: Node2D) -> void:
	var art := cart.get_node_or_null(^"Art") as ColorRect
	if art:
		art.color = Color(0.85, 0.62, 0.2)
	for x in [-13.0, 7.0]:
		var wheel := ColorRect.new()
		wheel.name = "Wheel%d" % (1 if x < 0.0 else 2)
		wheel.position = Vector2(x, 3.0)
		wheel.size = Vector2(6.0, 5.0)
		wheel.color = Color(0.2, 0.2, 0.26)
		wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cart.add_child(wheel)
	var lamp := ColorRect.new()
	lamp.name = "Lamp"
	lamp.position = Vector2(12.0, -6.0)
	lamp.size = Vector2(3.0, 3.0)
	lamp.color = Color(1.0, 0.35, 0.25)
	lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cart.add_child(lamp)


## The outro the stage's route settings give its goals (EditorRoute).
func _set_outro(goal: Node) -> void:
	var outro := String(_level.stage.get("outro", ""))
	if outro == "":
		return
	if ResourceLoader.exists(outro):
		goal.set(&"outro", outro)
	else:
		warnings.append("The outro %s isn't there; the goal goes straight on." % outro)


## Contract 2: an enemy carrying a pickup drops it on death.
func _set_carries(enemy: Node, carries: String) -> void:
	if not &"carries" in enemy:
		warnings.append("%s can't carry items yet (enemy.gd has no 'carries'); it drops at random." % enemy.name)
		return
	if EditorCatalog.CANISTERS.has(carries):
		enemy.set(&"carries", EditorCatalog.SPECIAL_KIND)
		if &"carries_special" in enemy:
			enemy.set(&"carries_special", load("%s/%s.tres" % [EditorCatalog.WEAPON_DIR, carries]))
	elif EditorCatalog.PICKUP_KINDS.has(carries):
		enemy.set(&"carries", EditorCatalog.PICKUP_KINDS[carries])


# ---------------------------------------------------------------------------
# hazards, water, currents
# ---------------------------------------------------------------------------
## Hazard cells, merged into one strip per run of matching cells in a row.
func _add_hazards(level: EditorLevel) -> void:
	for strip in hazard_strips(level.hazards):
		var h: Dictionary = strip["hazard"]
		var look := EditorCatalog.hazard_look_index(h["look"])
		if look < 0:
			warnings.append("Hazard look '%s' isn't in hazard.gd yet; left out." % h["look"])
			continue
		var defaults: Dictionary = EditorCatalog.HAZARD_DEFAULTS.get(h["look"], {})
		var cell: Vector2i = strip["cell"]
		var strip_props := {
			&"size": Vector2(strip["length"] * T, T),
			&"look": look,
			&"damage": int(h.get("damage", defaults.get("damage", -1))),
			&"on_time": float(h.get("on", defaults.get("on", 0.0))),
			&"off_time": float(h.get("off", defaults.get("off", 0.0))),
			&"phase": float(h.get("phase", defaults.get("phase", 0.0))),
		}
		if h.has("civilians"):
			strip_props[&"hurts_civilians"] = bool(h["civilians"])
		if h.has("tint"):
			strip_props[&"modulate"] = Color.html(String(h["tint"]))
		_spawn(EditorCatalog.HAZARD_SCENE, "Hazard", Vector2(cell * T), _root, strip_props)


## [{"cell": leftmost Vector2i, "length": tiles, "hazard": the cells' settings}]
static func hazard_strips(hazards: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cells := hazards.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var current: Dictionary = {}
	for cell in cells:
		var h: Dictionary = hazards[cell]
		if not current.is_empty() and current["cell"].y == cell.y \
				and current["cell"].x + current["length"] == cell.x and current["hazard"] == h:
			current["length"] += 1
			continue
		current = {"cell": cell, "length": 1, "hazard": h}
		out.append(current)
	return out


## Cells merged into as few rectangles as it takes: grow each run right, then
## down while the rows below match. `same` says whether two cells' values match.
static func merge_rects(cells: Dictionary) -> Array[Dictionary]:
	var left := cells.duplicate()
	var out: Array[Dictionary] = []
	var keys := cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for cell: Vector2i in keys:
		if not left.has(cell):
			continue
		var value: Variant = left[cell]
		var w := 1
		while left.has(cell + Vector2i(w, 0)) and left[cell + Vector2i(w, 0)] == value:
			w += 1
		var h := 1
		while true:
			var row_ok := true
			for x in w:
				var c := cell + Vector2i(x, h)
				if not left.has(c) or left[c] != value:
					row_ok = false
					break
			if not row_ok:
				break
			h += 1
		for y in h:
			for x in w:
				left.erase(cell + Vector2i(x, y))
		out.append({"rect": Rect2i(cell, Vector2i(w, h)), "value": value})
	return out


func _add_zones(level: EditorLevel) -> void:
	if not level.water.is_empty():
		for r in merge_rects(level.water):
			var rect: Rect2i = r["rect"]
			_spawn(EditorCatalog.WATER_SCENE, "Water", Vector2(rect.position * T), _root, {&"size": Vector2(rect.size * T)})
	if not level.currents.is_empty():
		var speed := float(level.settings.get("current_speed", 60.0))
		for r in merge_rects(level.currents):
			var rect: Rect2i = r["rect"]
			_spawn(EditorCatalog.CURRENT_SCENE, "Current", Vector2(rect.position * T), _root, {
				&"size": Vector2(rect.size * T), &"push": EditorCatalog.CURRENT_DIRS[r["value"]] * speed})


# ---------------------------------------------------------------------------
# boss rooms
# ---------------------------------------------------------------------------
## A BossArena over the boss's screen: the boss, a shutter in the left doorway
## and the exit, hidden until the boss is beaten.
func _add_arena(screen: Vector2i, info: Dictionary, playtest: bool) -> void:
	var boss_obj: Dictionary = info["boss"]
	var e := EditorCatalog.entry(boss_obj["type"])
	if not ResourceLoader.exists(e["scene"]):
		warnings.append("%s isn't built; its room has no boss." % e["scene"])
		return
	var arena := Node2D.new()
	_counts["BossArena"] = _counts.get("BossArena", 0) + 1
	arena.name = "BossArena" if _counts["BossArena"] == 1 else "BossArena%d" % _counts["BossArena"]
	var boss_props: Dictionary = boss_obj["props"]
	if String(boss_props.get("arena_name", "")) != "":
		arena.name = String(boss_props["arena_name"])
	arena.set_script(load("res://src/bosses/boss_arena.gd"))
	var origin := Vector2(screen * SCREEN * T)
	arena.position = origin
	_root.add_child(arena)
	var packed := load(e["scene"]) as PackedScene
	var boss := packed.instantiate() as Node2D
	boss.name = packed.get_state().get_node_name(0)
	boss.position = EditorCatalog.object_position(boss_obj) - origin
	arena.add_child(boss)
	apply_raw(boss, boss_props.get("raw", {}), warnings)

	# The door: where the boss's "door" prop says ([x, top, bottom] in tiles,
	# or [] for none), else the doorway in the screen's left edge.
	var door := doorway(_level, screen)
	var spec: Variant = boss_props.get("door", null)
	if spec is Array:
		door = {} if (spec as Array).size() < 3 else {"x": int(spec[0]), "top": int(spec[1]), "bottom": int(spec[2])}
	if spec is Array and (spec as Array).is_empty():
		pass
	elif door.is_empty():
		warnings.append("The boss room at screen %d,%d has no doorway on its left, so it has no shutter." % [screen.x, screen.y])
	else:
		var shutter := (load("res://src/level/shutter_door.tscn") as PackedScene).instantiate() as Node2D
		shutter.name = "EntryDoor"
		shutter.position = Vector2(door["x"] * T, door["top"] * T) - origin
		shutter.set(&"size", Vector2(T, (door["bottom"] - door["top"] + 1) * T))
		arena.add_child(shutter)
		apply_raw(shutter, boss_props.get("door_raw", {}), warnings)
		if door.get("open_top", false):
			warnings.append("The boss room's doorway at screen %d,%d has no wall above it; the shutter only covers 3 tiles." % [screen.x, screen.y])

	var goals: Array = info["goals"]
	var exit_pos: Vector2
	if goals.is_empty():
		exit_pos = _floor_point(screen)
		warnings.append("The boss room at screen %d,%d has no goal; its exit appears in the middle." % [screen.x, screen.y])
	else:
		exit_pos = EditorCatalog.object_position(goals[0])
		if goals.size() > 1:
			warnings.append("Only one goal counts in a boss room.")
	var goal := (load("res://src/level/stage_goal.tscn") as PackedScene).instantiate() as Node2D
	goal.name = "Exit"
	goal.position = exit_pos - origin
	_set_outro(goal)
	if playtest:
		goal.set(&"auto_advance", false)
	arena.add_child(goal)


## The gap in a boss screen's left edge: {"x", "top", "bottom"} in tiles, or {}.
## It's the lowest open run in the screen's first column that has a floor under
## it. A run open to the top of the screen (or taller than 6 tiles) gets a
## 3-tile shutter: 48 px, two hero-heights.
static func doorway(level: EditorLevel, screen: Vector2i) -> Dictionary:
	var x := screen.x * SCREEN.x
	var y0 := screen.y * SCREEN.y
	var y1 := y0 + SCREEN.y - 1
	var y := y1
	# Up through the floor at the bottom (if any) to the first open cell.
	while y >= y0 and level.is_solid(Vector2i(x, y)):
		y -= 1
	if y < y0:
		return {}
	var bottom := y
	while y >= y0 and not level.is_solid(Vector2i(x, y)):
		y -= 1
	var top := y + 1
	var open_top := y < y0
	if open_top or bottom - top + 1 > 6:
		top = bottom - 2
	return {"x": x, "top": top, "bottom": bottom, "open_top": open_top}


## A spot on the floor near the middle of a screen, in pixels.
func _floor_point(screen: Vector2i) -> Vector2:
	var x := screen.x * SCREEN.x + SCREEN.x / 2
	for y in range(screen.y * SCREEN.y, (screen.y + 1) * SCREEN.y):
		if not _level.is_solid(Vector2i(x, y)) and _level.is_solid(Vector2i(x, y + 1), true):
			return EditorCatalog.anchor_position("floor", Vector2i(x, y))
	return EditorCatalog.anchor_position("floor", Vector2i(x, (screen.y + 1) * SCREEN.y - 2))


## Where the hero would stand if dropped at a cell: down to the first floor,
## or up out of a wall. Pixels, on the floor anchor.
static func standing_spot(level: EditorLevel, cell: Vector2i) -> Vector2:
	var c := Vector2i(clampi(cell.x, 0, level.size_in_tiles().x - 1), clampi(cell.y, 0, level.size_in_tiles().y - 1))
	while c.y > 0 and level.is_solid(c):
		c.y -= 1
	var bottom := level.size_in_tiles().y - 1
	var y := c.y
	while y < bottom and not level.is_solid(Vector2i(c.x, y + 1), true):
		y += 1
	if y >= bottom:
		y = c.y
	return EditorCatalog.anchor_position("floor", Vector2i(c.x, y))


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
static func _pascal(text: String) -> String:
	var out := ""
	for part in text.split("_", false):
		out += part.capitalize().replace(" ", "")
	return out if out != "" else "EditorLevel"


func _own(node: Node, root: Node) -> void:
	for child in node.get_children():
		if child.owner == null:
			child.owner = root
		_own(child, root)
