extends SceneTree
## Builder for levels/greybox.tscn. TileMap data can't be hand-written in a
## .tscn, which is why this exists.
##
##     godot --headless --path . --script tools/gen_level.gd
##
## WARNING: this OVERWRITES levels/greybox.tscn. Handy while the level is still
## throwaway; once you start editing greybox.tscn in the Godot editor, stop
## running this or you'll lose those edits.
##
## Five rooms on the screen grid (one screen = 27 x 15 tiles of 16 px):
##
##            col 2        col 3
##   row 0    [ C ladder ][ D gallery ]
##   row 1    [ A start .. 2 screens ][ B ][ E enemies ]
##
##   A -> B   horizontal transition
##   B -> C   vertical transition, climbed on the long ladder
##   C -> D   horizontal transition
##   B -> E   horizontal transition (D's floor seals E off from above)
##
## Laid out on the 16 px grid with the things the mechanics tests lean on where
## they always were in pixels: the floor at y 432, the one-way platforms with
## their tops at 400 and 368, the mid-air ladder's top at 352, the slide
## tunnel's 16 px opening. Rows and columns may be fractional for things placed
## between cells (a target hovering half a tile up).

const T := Grid.T
const SCREEN := Grid.SCREEN               # tiles per screen at 432x240

const SOLID := Vector2i(0, 0)
const SOLID_TOP := Vector2i(1, 0)
const LADDER := Vector2i(2, 0)
const LADDER_TOP := Vector2i(3, 0)
const ONEWAY := Vector2i(4, 0)
const BG := Vector2i(5, 0)

# row 1 rooms (A, B, E): floor near the bottom of the lower screen (y 432)
const LOW_FLOOR := 27
const LOW_BOTTOM := 29
# row 0 rooms (C, D): floor near the bottom of the upper screen (y 192)
const HIGH_FLOOR := 12
const HIGH_BOTTOM := 14

var level_root: Node2D
var tiles: TileMapLayer
var bg: TileMapLayer
var target_count := 0


func _initialize() -> void:
	var tileset: TileSet = load("res://assets/greybox/tileset.tres")

	level_root = Node2D.new()
	level_root.name = "Greybox"
	# The Level script spawns the hero, camera, HUD and pause menu at run time.
	level_root.set_script(load("res://src/level/level.gd"))

	bg = TileMapLayer.new()
	bg.name = "Background"
	bg.tile_set = tileset
	bg.z_index = -10
	bg.collision_enabled = false
	level_root.add_child(bg)

	tiles = TileMapLayer.new()
	tiles.name = "Tiles"
	tiles.tile_set = tileset
	level_root.add_child(tiles)

	_room_a()
	_room_b()
	_room_c()
	_room_d()
	_room_e()

	_populations()
	_ladders_node()
	_rooms_node()
	_rescue_nodes()
	_player_spawn(1, LOW_FLOOR)
	_caches()
	_canisters()

	_assign_owner(level_root, level_root)
	var packed := PackedScene.new()
	packed.pack(level_root)
	print("greybox.tscn: ", error_string(ResourceSaver.save(packed, "res://levels/greybox.tscn")))
	quit()


# ---------------------------------------------------------------------------
# room A -- start, 2 screens wide: run, gap, jump ruler, slide tunnel,
#           one-way platforms, and a ladder that ends in mid-air
# ---------------------------------------------------------------------------
func _room_a() -> void:
	_bg_fill(0, 53, 19, LOW_BOTTOM)
	_ground(0, 11, LOW_FLOOR, LOW_BOTTOM)
	_ground(14, 53, LOW_FLOOR, LOW_BOTTOM)      # 2-tile (32 px) gap at 12..13

	# jump-height ruler: 1, 2, 3, 4, 5 tiles (16 to 80 px). Deliberately runs
	# past what the jump can reach so it stays a measuring stick while you retune.
	for i in 5:
		var height := 1 + i
		var px := 15 + i * 3
		_slab(px, px, LOW_FLOOR - height, LOW_FLOOR - 1)

	# slide tunnel: a 1-tile (16 px) opening, so only a slide gets through
	_slab(30, 34, LOW_FLOOR - 4, LOW_FLOOR - 2)
	# someone trapped inside it: slide in, crouch, and interact. The air dash
	# cache sits on the tunnel roof above him.
	_civilian(32, LOW_FLOOR, {
		&"display_name": "Dex",
		&"danger_time": 5.0,
	})

	# one-way platforms
	_oneway(37, 39, LOW_FLOOR - 2)
	_oneway(41, 43, LOW_FLOOR - 4)

	# a hook over the gap: grab it on the way up and jump off across
	_hook(12, LOW_FLOOR - 3, 8.0)

	# a ladder ending in mid-air -- the ledge at its top is generated, not tiled
	_ladder_column(49, LOW_FLOOR - 5, LOW_FLOOR - 1)


# ---------------------------------------------------------------------------
# room B -- foot of the long ladder up to room C
# ---------------------------------------------------------------------------
func _room_b() -> void:
	_bg_fill(54, 80, 19, LOW_BOTTOM)
	_ground(54, 80, LOW_FLOOR, LOW_BOTTOM)
	# runs from just above this floor all the way to room C's floor level
	_ladder_column(65, HIGH_FLOOR, LOW_FLOOR - 1)
	_target(60, LOW_FLOOR - 0.5)
	_drone(72, LOW_FLOOR - 4)
	_checkpoint(56, LOW_FLOOR)


# ---------------------------------------------------------------------------
# room C -- top of the ladder. Its floor has a hole for the shaft.
# ---------------------------------------------------------------------------
func _room_c() -> void:
	_bg_fill(54, 80, 4, HIGH_BOTTOM)
	for x in range(54, 81):
		if x == 65:
			continue                            # the shaft the ladder climbs
		_column(x, HIGH_FLOOR, HIGH_BOTTOM)
	_oneway(70, 72, HIGH_FLOOR - 3)
	_oneway(75, 77, HIGH_FLOOR - 5)
	# three hooks in a row, spaced to be jumped between. Over open floor, clear of
	# the one-way platforms: standing on something always beats hanging, so a
	# platform underneath would just catch you mid-swing.
	for i in 3:
		_hook(56 + i * 3, HIGH_FLOOR - 5.5)
	_drone(72, HIGH_FLOOR - 6, 24.0)
	_checkpoint(58, HIGH_FLOOR)
	# the stage's named survivor, up on the high one-way platform.
	_civilian(76, HIGH_FLOOR - 5, {
		&"display_name": "Ada",
		&"danger_time": 5.0,
	})


# ---------------------------------------------------------------------------
# room D -- shooting gallery
# ---------------------------------------------------------------------------
func _room_d() -> void:
	_bg_fill(81, 107, 4, HIGH_BOTTOM)
	_ground(81, 107, HIGH_FLOOR, HIGH_BOTTOM)
	_target(87, HIGH_FLOOR - 0.5)
	_target(92, HIGH_FLOOR - 0.5)
	_target(92, HIGH_FLOOR - 1.5)
	_target(97, HIGH_FLOOR - 0.5)
	_target(97, HIGH_FLOOR - 1.5)
	_target(97, HIGH_FLOOR - 2.5)
	_drone(85, HIGH_FLOOR - 5)
	_drone(102, HIGH_FLOOR - 7, 20.0)


# ---------------------------------------------------------------------------
# room E -- one of each enemy type, walled in on the right so they stay put
# ---------------------------------------------------------------------------
func _room_e() -> void:
	_bg_fill(81, 107, 19, LOW_BOTTOM)
	_ground(81, 107, LOW_FLOOR, LOW_BOTTOM)
	_slab(107, 107, LOW_FLOOR - 7, LOW_FLOOR - 1)      # end wall
	# the way out, at the far end: touching it settles the run
	_spawn("res://src/level/stage_goal.tscn", "StageGoal", 106, HIGH_FLOOR,
		{&"outro": "res://src/cutscenes/greybox_outro.tscn"})
	_checkpoint(82, LOW_FLOOR)

	_spawn("res://src/enemies/walker.tscn", "Walker", 88, LOW_FLOOR)
	# a raised block with a walker pacing its top, turning at the edges
	_slab(92, 97, LOW_FLOOR - 2, LOW_FLOOR - 1)
	_spawn("res://src/enemies/walker.tscn", "Walker", 94, LOW_FLOOR - 2)
	_spawn("res://src/enemies/flyer.tscn", "Flyer", 90, LOW_FLOOR - 6)
	# perches to hang from and shoot down at the enemies below
	_hook(89, LOW_FLOOR - 4.5)
	_hook(98, LOW_FLOOR - 4.5)
	_spawn("res://src/enemies/hopper.tscn", "Hopper", 100, LOW_FLOOR)
	_spawn("res://src/enemies/flyer.tscn", "Flyer", 99, LOW_FLOOR - 8, {&"pattern": 2})   # swoop
	# a turret on a pedestal at the far end
	_slab(103, 104, LOW_FLOOR - 2, LOW_FLOOR - 1)
	_spawn("res://src/enemies/turret.tscn", "Turret", 103, LOW_FLOOR - 2, {&"x_offset": 8.0})
	# Juno lives in the hero/neutral population: arrive here on a dark run and
	# she's already gone. See _populations().


# ---------------------------------------------------------------------------
# tile helpers
# ---------------------------------------------------------------------------
func _column(x: int, top: int, bottom: int) -> void:
	for y in range(top, bottom + 1):
		tiles.set_cell(Vector2i(x, y), 0, SOLID_TOP if y == top else SOLID)


func _ground(x0: int, x1: int, top: int, bottom: int) -> void:
	for x in range(x0, x1 + 1):
		_column(x, top, bottom)


func _slab(x0: int, x1: int, y0: int, y1: int) -> void:
	for x in range(x0, x1 + 1):
		_column(x, y0, y1)


func _oneway(x0: int, x1: int, y: int) -> void:
	for x in range(x0, x1 + 1):
		tiles.set_cell(Vector2i(x, y), 0, ONEWAY)


## Just paints tiles -- src/ladders.gd finds them and builds the climb volume.
func _ladder_column(x: int, top: int, bottom: int) -> void:
	for y in range(top, bottom + 1):
		tiles.set_cell(Vector2i(x, y), 0, LADDER_TOP if y == top else LADDER)


func _bg_fill(x0: int, x1: int, y0: int, y1: int) -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			bg.set_cell(Vector2i(x, y), 0, BG)


# ---------------------------------------------------------------------------
# nodes
# ---------------------------------------------------------------------------
func _ladders_node() -> void:
	var node := Node2D.new()
	node.name = "Ladders"
	node.set_script(load("res://src/ladders.gd"))
	node.set(&"tile_layer", tiles)
	level_root.add_child(node)


func _rooms_node() -> void:
	var holder := Node2D.new()
	holder.name = "Rooms"
	level_root.add_child(holder)
	# name, screen-grid cell, size in screens
	_room(holder, "RoomA", Vector2i(0, 1), Vector2i(2, 1))
	_room(holder, "RoomB", Vector2i(2, 1), Vector2i(1, 1))
	_room(holder, "RoomC", Vector2i(2, 0), Vector2i(1, 1))
	_room(holder, "RoomD", Vector2i(3, 0), Vector2i(1, 1))
	_room(holder, "RoomE", Vector2i(3, 1), Vector2i(1, 1))


func _room(holder: Node2D, name_str: String, cell: Vector2i, screens: Vector2i) -> void:
	var room := Node2D.new()
	room.name = name_str
	room.set_script(load("res://src/room.gd"))
	room.position = Vector2(cell * SCREEN * T)
	room.set(&"screens", screens)
	holder.add_child(room)


func _target(x: float, y: float) -> void:
	target_count += 1
	var node := (load("res://src/target.tscn") as PackedScene).instantiate()
	node.name = "Target%d" % target_count
	node.position = Vector2(x * T + T * 0.5, y * T)
	level_root.add_child(node)


func _drone(x: float, y: float, drift := 0.0) -> void:
	_spawn("res://src/enemies/drone.tscn", "Drone", x, y, {&"drift_speed": drift})


var spawn_counts := {}


## Instances `path` centred on tile column x, standing on row y (either may be
## fractional, for half a tile). `props` are set
## on the node; the special key `x_offset` nudges it sideways in pixels.
## Everything spawned while this is set goes under that population group.
var into: Node2D = null


func _spawn(path: String, base_name: String, x: float, y: float, props := {}) -> Node2D:
	spawn_counts[base_name] = spawn_counts.get(base_name, 0) + 1
	var node := (load(path) as PackedScene).instantiate() as Node2D
	node.name = "%s%d" % [base_name, spawn_counts[base_name]]
	node.position = Vector2(x * T + T * 0.5 + props.get(&"x_offset", 0.0), y * T)
	for key in props:
		if key != &"x_offset":
			node.set(key, props[key])
	var parent: Node2D = into if into != null else level_root
	parent.add_child(node)
	return node


func _checkpoint(x: float, y: float) -> void:
	_spawn("res://src/checkpoint.tscn", "Checkpoint", x, y)


## A hook to hang from, centred on tile column x at the top edge of row y,
## nudged `x_offset` px sideways.
func _hook(x: float, y: float, x_offset := 0.0) -> void:
	_spawn("res://src/hook.tscn", "Hook", x, y, {&"x_offset": x_offset})


## Someone to rescue, standing on row y. `props` sets display_name, letter or
## danger_time -- see src/rescue/civilian.gd.
func _civilian(x: float, y: float, props := {}) -> void:
	_spawn("res://src/rescue/civilian.tscn", "Civilian", x, y, props)


## The parts of the greybox that depend on how you got here. Three ways to play
## one stage, which is what keeps the level count sane -- docs/three-paths.md §6.
func _populations() -> void:
	# Arrive as a hero and there's someone else to find, up in the gallery.
	into = _population("Pop_Hero", ["H"])
	_civilian(89, HIGH_FLOOR, {&"display_name": "Wen", &"danger_time": 5.0})

	# Juno is here unless you arrived on a dark run, in which case the clock on
	# her ran out before you did.
	into = _population("Pop_HeroNeutral", ["H", "N"], true)
	_civilian(105, LOW_FLOOR, {
		&"display_name": "Juno",
		&"danger_time": 5.0,
	})

	# A dark arrival finds the place crawling: more between you and the exit,
	# and the alert already at 1 (see alert.gd).
	into = _population("Pop_Dark", ["D"])
	_spawn("res://src/enemies/walker.tscn", "Walker", 85, LOW_FLOOR)
	_spawn("res://src/enemies/walker.tscn", "Walker", 98, LOW_FLOOR)
	_drone(93, LOW_FLOOR - 5, 24.0)
	_spawn("res://src/enemies/turret.tscn", "Turret", 82, LOW_FLOOR)
	into = null


## Nodes that only exist on some arriving paths. Everything added while `into` is
## set goes under that group instead of straight into the level.
## See src/level/population.gd.
func _population(name_str: String, paths: Array[String], first_visit := false) -> Node2D:
	var group := Node2D.new()
	group.name = name_str
	group.set_script(load("res://src/level/population.gd"))
	group.set(&"on_paths", paths)
	group.set(&"on_first_visit", first_visit)
	level_root.add_child(group)
	return group


## The rescue bookkeeping every level needs: who's been saved, and how far the
## villain's plan has got while you were saving them.
func _rescue_nodes() -> void:
	var tracker := Node.new()
	tracker.name = "RescueTracker"
	tracker.set_script(load("res://src/rescue/rescue_tracker.gd"))
	tracker.set(&"stage_id", &"greybox")
	level_root.add_child(tracker)

	var alert := Node.new()
	alert.name = "Alert"
	alert.set_script(load("res://src/rescue/alert.gd"))
	level_root.add_child(alert)


## Where the Level script puts the hero. The level itself holds no Player,
## camera or HUD -- see src/level/level.gd.
func _player_spawn(x: int, y: int) -> void:
	var spawn := Marker2D.new()
	spawn.name = "PlayerSpawn"
	spawn.position = Vector2(x * T + T * 0.5, y * T)
	level_root.add_child(spawn)


## Upgrades and the stage letter, hidden off the critical path. Each is placed
## where a jump from something nearby -- a hook, a pillar top -- just reaches it.
func _caches() -> void:
	var holder := Node2D.new()
	holder.name = "Caches"
	level_root.add_child(holder)
	var scene: PackedScene = load("res://src/items/upgrade_cache.tscn")
	var placed := [
		["CacheArmor", Vector2(208, 336), "field_medic", ""],      # over the pit, above the hook
		["CacheLetterG", Vector2(440, 296), "", "G"],              # above the tallest ruler pillar
		["CacheAirDash", Vector2(520, 368), "air_dash", ""],       # on the slide-tunnel roof
		["CacheChargeCoil", Vector2(1000, 72), "charge_coil", ""], # over the last of room C's hooks
		["CacheGrapple", Vector2(1660, 150), "hook_boost", ""],    # high in the gallery
		["CacheDoubleJump", Vector2(1432, 316), "double_jump", ""],# above room E's first hook
	]
	for entry in placed:
		var cache := scene.instantiate() as Node2D
		cache.name = entry[0]
		cache.position = entry[1]
		if entry[2] != "":
			cache.set(&"upgrade", load("res://src/rescue/upgrades/%s.tres" % entry[2]))
		cache.set(&"letter", entry[3])
		holder.add_child(cache)


func _assign_owner(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		if child.owner != null:
			continue
		child.owner = scene_root
		if child.scene_file_path == "":
			_assign_owner(child, scene_root)


## Special weapon canisters, Darkwing Duck style. Bomb first, then Ricochet
## further on: taking the second swaps out the first, so it's a choice.
func _canisters() -> void:
	var holder := Node2D.new()
	holder.name = "Canisters"
	level_root.add_child(holder)
	var scene: PackedScene = load("res://src/items/pickup.tscn")
	for entry in [["CanisterBomb", Vector2(1180, 432), "bomb"], ["CanisterRicochet", Vector2(1352, 192), "ricochet"]]:
		var canister := scene.instantiate() as Node2D
		canister.name = entry[0]
		canister.position = entry[1]
		canister.set(&"kind", Pickup.Kind.SPECIAL)
		canister.set(&"special", load("res://src/weapons/%s.tres" % entry[2]))
		holder.add_child(canister)
