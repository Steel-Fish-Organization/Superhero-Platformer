class_name LevelBuilder
extends RefCounted
## Shared kit for the level generators (gen_theme_gallery.gd and the like).
## Tile data can't be hand-written in a .tscn, so levels are laid out in code:
## paint tiles, place things on tile coordinates, then save().
##
## Coordinates are in tiles. A thing placed at (x, y) is centred on column x
## with its feet on the top edge of row y -- so the floor row itself.
##
## Tiles are 16 px (Grid): one screen is 27 x 15 tiles. Rooms are named by
## their cell on the screen grid, Mega Man style; see src/room.gd.

const T := Grid.T
const SCREEN := Grid.SCREEN

const SOLID := Vector2i(0, 0)
const SOLID_TOP := Vector2i(1, 0)
const LADDER := Vector2i(2, 0)
const LADDER_TOP := Vector2i(3, 0)
const ONEWAY := Vector2i(4, 0)
const BG := Vector2i(5, 0)
const BREAKABLE := Vector2i(6, 0)

var root: Node2D
var tiles: TileMapLayer
var bg: TileMapLayer
var stage_id: StringName
## Everything placed while this is set goes under it -- a population group, an
## arena -- instead of straight into the level.
var into: Node2D = null

var _counts := {}
var _rooms: Node2D
var _has_breakables := false


func _init(scene_name: String, id: StringName, music_path := "") -> void:
	stage_id = id
	var tileset: TileSet = load("res://assets/greybox/tileset.tres")
	root = Node2D.new()
	root.name = scene_name
	# The Level script spawns the hero, camera, HUD and pause menu at run time.
	root.set_script(load("res://src/level/level.gd"))
	if music_path != "":
		root.set(&"music", load(music_path))

	bg = TileMapLayer.new()
	bg.name = "Background"
	bg.tile_set = tileset
	bg.z_index = -10
	bg.collision_enabled = false
	root.add_child(bg)

	tiles = TileMapLayer.new()
	tiles.name = "Tiles"
	tiles.tile_set = tileset
	root.add_child(tiles)

	_rooms = Node2D.new()
	_rooms.name = "Rooms"
	root.add_child(_rooms)


# ---------------------------------------------------------------------------
# tiles
# ---------------------------------------------------------------------------
## Solid ground from row `top` down to `bottom`, with a lit top edge.
func ground(x0: int, x1: int, top: int, bottom: int) -> void:
	for x in range(x0, x1 + 1):
		for y in range(top, bottom + 1):
			tiles.set_cell(Vector2i(x, y), 0, SOLID_TOP if y == top else SOLID)


## Same as ground(); reads better for walls, pillars and ceilings.
func block(x0: int, x1: int, y0: int, y1: int) -> void:
	ground(x0, x1, y0, y1)


func clear(x0: int, x1: int, y0: int, y1: int) -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			tiles.erase_cell(Vector2i(x, y))


## A one-way platform: stand on it, jump up through it, hang from its underside.
func oneway(x0: int, x1: int, y: int) -> void:
	for x in range(x0, x1 + 1):
		tiles.set_cell(Vector2i(x, y), 0, ONEWAY)


## Cracked blocks that shots break. A DestructibleTiles node is added on save.
func breakable(x0: int, x1: int, y0: int, y1: int) -> void:
	_has_breakables = true
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			tiles.set_cell(Vector2i(x, y), 0, BREAKABLE)


## A ladder from row `top` (its top rung, which you can stand on) to `bottom`.
func ladder(x: int, top: int, bottom: int) -> void:
	for y in range(top, bottom + 1):
		tiles.set_cell(Vector2i(x, y), 0, LADDER_TOP if y == top else LADDER)


func backdrop(x0: int, x1: int, y0: int, y1: int) -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			bg.set_cell(Vector2i(x, y), 0, BG)


# ---------------------------------------------------------------------------
# rooms
# ---------------------------------------------------------------------------
## A camera room on the screen grid. `screens` should be more than one on one
## axis at most.
func room(name: String, cell: Vector2i, screens := Vector2i(1, 1)) -> Node2D:
	var node := Node2D.new()
	node.name = name
	node.set_script(load("res://src/room.gd"))
	node.position = Vector2(cell * SCREEN * T)
	node.set(&"screens", screens)
	_rooms.add_child(node)
	return node


## Top-left tile of a screen-grid cell.
static func cell_tile(cell: Vector2i) -> Vector2i:
	return cell * SCREEN


# ---------------------------------------------------------------------------
# things
# ---------------------------------------------------------------------------
## Pixel position of tile column x's centre, on the top edge of row y.
static func at(x: float, y: float) -> Vector2:
	return Vector2(x * T + T * 0.5, y * T)


func spawn(path: String, base_name: String, x: float, y: float, props := {}) -> Node2D:
	_counts[base_name] = _counts.get(base_name, 0) + 1
	var node := (load(path) as PackedScene).instantiate() as Node2D
	node.name = "%s%d" % [base_name, _counts[base_name]]
	node.position = local(at(x, y))
	for key in props:
		node.set(key, props[key])
	(into if into != null else root).add_child(node)
	return node


func hook(x: float, y: float) -> Node2D:
	return spawn("res://src/hook.tscn", "Hook", x, y)


func checkpoint(x: float, y: float) -> Node2D:
	return spawn("res://src/checkpoint.tscn", "Checkpoint", x, y)


## Someone to rescue. `props`: display_name, danger_time -- see civilian.gd.
func civilian(x: float, y: float, props := {}) -> Node2D:
	return spawn("res://src/rescue/civilian.tscn", "Civilian", x, y, props)


func enemy(kind: String, x: float, y: float, props := {}) -> Node2D:
	return spawn("res://src/enemies/%s.tscn" % kind, kind.capitalize(), x, y, props)


## An upgrade cache. `upgrade` is a file name in src/rescue/upgrades/.
func cache(x: float, y: float, upgrade := "", letter := "") -> Node2D:
	var props := {&"letter": letter}
	if upgrade != "":
		props[&"upgrade"] = load("res://src/rescue/upgrades/%s.tres" % upgrade)
	return spawn("res://src/items/upgrade_cache.tscn", "Cache", x, y, props)


## A special weapon canister, Darkwing Duck style. `weapon` is a file name in
## src/weapons/.
func canister(x: float, y: float, weapon: String) -> Node2D:
	return spawn("res://src/items/pickup.tscn", "Canister", x, y, {
		&"kind": Pickup.Kind.SPECIAL,
		&"special": load("res://src/weapons/%s.tres" % weapon),
	})


func pickup(x: float, y: float, kind: int) -> Node2D:
	return spawn("res://src/items/pickup.tscn", "Pickup", x, y, {&"kind": kind})


## Spikes (or fire, or sparks) filling columns x0..x1 of row y.
func hazard(x0: int, x1: int, y: int, props := {}) -> Node2D:
	var node := spawn("res://src/level/hazard.tscn", "Hazard", x0, y, props)
	node.position = local(Vector2(x0 * T, y * T))
	node.set(&"size", Vector2((x1 - x0 + 1) * T, T))
	return node


## A two-tile (32 px) platform that runs on its own: its left end starts at column x
## with its top on row y, travels `travel` tiles and comes back.
func platform(x: int, y: int, travel: Vector2, seconds: float, phase := 0.0) -> Node2D:
	var node := spawn("res://src/machines/moving_platform.tscn", "Platform", x, y, {
		&"travel": travel * T, &"seconds": seconds, &"phase": phase, &"always_on": true,
	})
	node.position = local(Vector2(x * T + 16, y * T + 3))
	return node


## A boss shutter filling column x from row `top` down to `bottom`.
func shutter(name: String, x: int, top: int, bottom: int, props := {}) -> Node2D:
	var door := spawn("res://src/level/shutter_door.tscn", "Shutter", x, top, props)
	door.name = name
	door.position = local(Vector2(x * T, top * T))
	door.set(&"size", Vector2(T, (bottom - top + 1) * T))
	return door


## A hint painted faintly on the back wall.
func sign(text: String, x: float, y: float, alpha := 0.32) -> Label:
	var label := Label.new()
	_counts["Sign"] = _counts.get("Sign", 0) + 1
	label.name = "Sign%d" % _counts["Sign"]
	label.text = text
	label.position = local(Vector2(x * T, y * T))
	label.modulate = Color(1, 1, 1, alpha)
	label.add_theme_font_size_override(&"font_size", 8)
	label.z_index = -5
	(into if into != null else root).add_child(label)
	return label


## Nodes that only exist on some arriving paths ("H", "N", "D"). Everything
## placed until end_population() goes under it. See src/level/population.gd.
func population(name: String, paths: Array[String], first_visit := false) -> Node2D:
	var group := Node2D.new()
	group.name = name
	group.set_script(load("res://src/level/population.gd"))
	group.set(&"on_paths", paths)
	group.set(&"on_first_visit", first_visit)
	root.add_child(group)
	into = group
	return group


## A BossArena over a one-screen room, with its boss. Place the doors and the
## exit while it's open, then leave().
func arena(name: String, cell: Vector2i, boss_scene: String, boss_x: float, boss_y: float) -> Node2D:
	var node := Node2D.new()
	node.name = name
	node.set_script(load("res://src/bosses/boss_arena.gd"))
	node.position = Vector2(cell * SCREEN * T)
	root.add_child(node)
	into = node
	var boss := spawn(boss_scene, "Boss", boss_x, boss_y)
	boss.name = (load(boss_scene) as PackedScene).get_state().get_node_name(0)
	return node


func end_population() -> void:
	into = null


## Stops placing things inside a population group or an arena.
func leave() -> void:
	into = null


## A pixel position in the level, made relative to whatever we're placing into.
func local(world: Vector2) -> Vector2:
	return world - (into.position if into != null else Vector2.ZERO)


func player_spawn(x: float, y: float) -> void:
	var spawn_point := Marker2D.new()
	spawn_point.name = "PlayerSpawn"
	spawn_point.position = at(x, y)
	root.add_child(spawn_point)


# ---------------------------------------------------------------------------
# saving
# ---------------------------------------------------------------------------
func save(path: String) -> Error:
	var ladders := Node2D.new()
	ladders.name = "Ladders"
	ladders.set_script(load("res://src/ladders.gd"))
	ladders.set(&"tile_layer", tiles)
	root.add_child(ladders)

	if _has_breakables:
		var breaks := Node2D.new()
		breaks.name = "Breakables"
		breaks.set_script(load("res://src/level/destructible_tiles.gd"))
		breaks.set(&"tile_layer", tiles)
		root.add_child(breaks)

	var tracker := Node.new()
	tracker.name = "RescueTracker"
	tracker.set_script(load("res://src/rescue/rescue_tracker.gd"))
	tracker.set(&"stage_id", stage_id)
	root.add_child(tracker)

	var alert := Node.new()
	alert.name = "Alert"
	alert.set_script(load("res://src/rescue/alert.gd"))
	root.add_child(alert)

	_own(root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, path)
	print("%s: %s" % [path, error_string(err)])
	root.free()
	return err


func _own(node: Node) -> void:
	for child in node.get_children():
		if child.owner == null:
			child.owner = root
		# An instanced scene's own insides already have an owner; anything added
		# under it here doesn't yet.
		_own(child)
