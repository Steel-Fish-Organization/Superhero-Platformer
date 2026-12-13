extends SceneTree
## RETIRED. This stage now lives in levels/editor/transit.json: open it in the
## level editor, and export it from there (Stage > Export & add to route, or
## tools/export_editor_levels.gd). Running this generator would overwrite
## levels/transit.tscn with the old layout and lose the editor's work, so it
## refuses to run unless you ask for it:
##
##     godot --headless --path . --script tools/gen_transit.gd -- --force
##
## Kept as the record of how the stage was first built.
##
## OBSOLETE, 8 px era: its coordinates are on the old 8 px grid (54 x 30 tiles a
## screen). The game is on 16 px tiles now (src/core/grid.gd) and LevelBuilder
## with it, so even with --force this would build a broken, double-size stage.
##
## Builds levels/transit.tscn, the neutral path's stage: MIDNIGHT TRANSIT.
##
##     godot --headless --path . --script tools/gen_transit.gd
##
## WARNING: this OVERWRITES levels/transit.tscn. Once you start editing the
## scene in the Godot editor, stop running this or you'll lose those edits.
##
## A subway at night, six screens. Down from the ticket hall to the platform, a
## maintenance gate you open with a switch, a ride on a work cart over the live
## rail, then the Mega Man boss run: a checkpoint, a shutter, capsules, and the
## engine shed. The model is Mega Man 5's Charge Man stage (a train level that
## ends with a locomotive for a boss) cut down to a single ride.
##
##   cols   0          1           2            3           4
##   row 0  [ A ticket hall ]
##   row 1  [ B platform  ..  2 screens ][ C tunnel ][ D       ][ E engine ]
##                                                     corridor    shed
##
##   A  Otis in the open; slide under the fare gates; climb down the ladder
##   B  jump off the ladder to a catwalk (the letter A); hang on the switch to
##      open the maintenance gate; Marta behind it; a checkpoint
##   C  the cart over the third rail, a drone in the tunnel; Lou on the far
##      side, on a clock
##   D  the boss corridor: a shutter in, a checkpoint, capsules
##   E  RAILRUNNER. Beat it and the exit appears
##
## Only the neutral path comes here, so there are no arrival populations: what
## you see is what everyone sees.

const FA := 24         # floor row in the upper screen (rows 0-29)
const F := 54          # floor row in the lower screens (rows 30-59)
const BOTTOM := 59

var b: LevelBuilder


func _initialize() -> void:
	if not "--force" in OS.get_cmdline_user_args():
		printerr("tools/gen_transit.gd is retired: the stage lives in levels/editor/transit.json now. Use the level editor, or add -- --force to overwrite levels/transit.tscn anyway.")
		quit(1)
		return
	b = LevelBuilder.new("Transit", &"transit", "res://assets/audio/music/stage.wav")
	b.room("RoomA", Vector2i(0, 0))
	b.room("RoomB", Vector2i(0, 1), Vector2i(2, 1))
	b.room("RoomC", Vector2i(2, 1))
	b.room("RoomD", Vector2i(3, 1))
	b.room("RoomE", Vector2i(4, 1))
	b.backdrop(0, 53, 11, FA - 1)
	b.backdrop(0, 269, 30, BOTTOM)

	_room_a()
	_room_b()
	_room_c()
	_room_d()
	_room_e()
	b.player_spawn(3, FA)
	b.save("res://levels/transit.tscn")
	quit()


# ---------------------------------------------------------------------------
# A -- the ticket hall: someone to save, the fare gates, the ladder down
# ---------------------------------------------------------------------------
func _room_a() -> void:
	b.block(0, 53, 0, 10)                     # the street above
	b.block(0, 0, 11, FA - 1)                 # back wall
	b.block(53, 53, 11, FA - 1)               # end wall
	b.ground(0, 46, FA, 29)
	b.ground(50, 53, FA, 29)                  # the ladder goes down through 47..49

	b.sign("MIDNIGHT TRANSIT", 4, 13, 0.25)
	b.civilian(10, FA, {&"display_name": "Otis"})
	b.enemy("walker", 22, FA)

	# The fare gates: a bank of them hangs from the ceiling to two tiles off the
	# floor. No way over, so slide under.
	b.block(30, 33, 11, FA - 3)
	b.enemy("hopper", 40, FA)

	b.sign("DOWN  CLIMB", 42, FA - 9)
	b.ladder(48, FA, F - 1)


# ---------------------------------------------------------------------------
# B -- the platform, two screens: a catwalk off the ladder, the switch and the
#      maintenance gate
# ---------------------------------------------------------------------------
func _room_b() -> void:
	b.block(0, 0, 30, F - 1)                  # back wall
	b.ground(0, 113, F, BOTTOM)               # the platform runs on into C
	b.block(54, 113, 30, 37)                  # past the ladder hall, a lower ceiling

	# Halfway down the ladder there's a catwalk to the left, too high to reach
	# from the floor. Jump off the ladder to it. The letter's up there, and the
	# Ricochet canister.
	b.oneway(36, 42, 41)
	b.cache(39, 41, "", "A")
	b.canister(37, 41, "ricochet")

	b.enemy("hopper", 60, F)

	# The maintenance gate across the platform: a wall from the ceiling with a
	# doorway at the bottom, and a door in it. Hang on the switch to open it.
	b.sign("HANG ON SWITCHES", 63, F - 13)
	b.spawn("res://src/machines/hook_switch.tscn", "HookSwitch", 70, F - 7, {&"channel": &"gate"})
	b.block(76, 77, 38, F - 5)
	_gate(77, F)

	# Marta was locked in behind it.
	b.civilian(83, F, {&"display_name": "Marta"})
	b.enemy("walker", 94, F)

	b.checkpoint(101, F)
	b.sign("MIND THE THIRD RAIL", 99, F - 12)


# ---------------------------------------------------------------------------
# C -- the tunnel: thirty-eight tiles of live rail, and a work cart to ride over it
# ---------------------------------------------------------------------------
func _room_c() -> void:
	b.block(108, 161, 30, 43)                 # the tunnel roof
	b.ground(114, 161, F, BOTTOM)

	# The track bed, sunk three deep, with the third rail along the bottom. Far
	# too long for any jump: thirty-eight tiles, and a running jump does nineteen.
	b.clear(114, 151, F, F + 2)
	b.hazard(114, 151, F + 2, {&"look": Hazard.Look.ELECTRIC, &"hurts_civilians": false})

	# The work cart runs the length of it and back. Its ends tuck over the
	# platform at both sides -- two tiles of it at the far end, so you can step off
	# before it turns back.
	var cart := b.platform(112, F, Vector2(38, 0), 4.5)
	cart.name = "Cart"
	_dress_cart(cart)

	# Something to shoot at while you ride.
	b.enemy("drone", 136, F - 7)

	# Lou is stuck on the far side. Her clock starts the moment you can see
	# her -- which is from the platform, while you wait for the cart.
	b.civilian(158, F, {&"display_name": "Lou", &"danger_time": 18.0})


## A maintenance gate: a door four tiles tall (the hero is three), in the
## doorway of a wall that comes down from the ceiling. `x` is the line between
## the doorway's two columns. The switch on its channel lifts it into the wall.
func _gate(x: int, floor_row: int) -> void:
	var height := 4 * LevelBuilder.T + 2
	var gate := b.spawn("res://src/machines/powered_door.tscn", "Gate", x - 0.5, floor_row, {
		&"channel": &"gate", &"opening": Vector2(0.0, -height),
	})
	gate.name = "MaintenanceGate"
	gate.position = b.local(Vector2(x * LevelBuilder.T, floor_row * LevelBuilder.T - height * 0.5))
	# The scene's door is three tiles tall: give this one its own, taller shape.
	var shape := RectangleShape2D.new()
	shape.size = Vector2(12.0, height)
	(gate.get_node(^"Shape") as CollisionShape2D).shape = shape
	var art := gate.get_node(^"Art") as ColorRect
	art.offset_top = -height * 0.5
	art.offset_bottom = height * 0.5
	art.color = Color(0.62, 0.58, 0.3)


## Wheels and a tail lamp for the cart, so it reads as a vehicle rather than a ledge.
func _dress_cart(cart: Node2D) -> void:
	var art := cart.get_node(^"Art") as ColorRect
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


# ---------------------------------------------------------------------------
# D -- the boss corridor
# ---------------------------------------------------------------------------
func _room_d() -> void:
	b.block(162, 215, 30, F - 7)              # low ceiling
	b.shutter("CorridorDoor", 162, F - 6, F - 1)
	b.ground(162, 215, F, BOTTOM)
	b.checkpoint(170, F)
	b.pickup(188, F, Pickup.Kind.HEALTH_LARGE)
	b.pickup(194, F, Pickup.Kind.ENERGY_LARGE)


# ---------------------------------------------------------------------------
# E -- the engine shed, the boss room
# ---------------------------------------------------------------------------
func _room_e() -> void:
	b.ground(216, 269, F, BOTTOM)
	b.block(216, 217, 30, F - 7)
	b.block(268, 269, 30, F - 1)              # end wall

	b.arena("BossArena", Vector2i(4, 1), "res://src/bosses/railrunner.tscn", 258, F)
	b.shutter("EntryDoor", 216, F - 6, F - 1)
	var goal := b.spawn("res://src/level/stage_goal.tscn", "Exit", 242, F)
	goal.name = "Exit"
	b.leave()

	# Two hooks to hang from while it runs underneath. Nine tiles up: high
	# enough that it clears your feet, low enough to jump to from the floor.
	b.hook(231, F - 9)
	b.hook(254, F - 9)
