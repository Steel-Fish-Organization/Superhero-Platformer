extends SceneTree
## RETIRED. This stage now lives in levels/editor/rooftops.json: open it in the
## level editor, and export it from there (Stage > Export & add to route, or
## tools/export_editor_levels.gd). Running this generator would overwrite
## levels/rooftops.tscn with the old layout and lose the editor's work, so it
## refuses to run unless you ask for it:
##
##     godot --headless --path . --script tools/gen_rooftops.gd -- --force
##
## Kept as the record of how the stage was first built.
##
## OBSOLETE, 8 px era: its coordinates are on the old 8 px grid (54 x 30 tiles a
## screen). The game is on 16 px tiles now (src/core/grid.gd) and LevelBuilder
## with it, so even with --force this would build a broken, double-size stage.
##
## Builds levels/rooftops.tscn, the hero path's middle stage: ROOFTOPS.
##
##     godot --headless --path . --script tools/gen_rooftops.gd
##
## WARNING: this OVERWRITES levels/rooftops.tscn. Once you start editing the
## scene in the Godot editor, stop running this or you'll lose those edits.
##
## A night skyline, six screens. Across the roofs, up a building, along a
## corridor to the boss: the Mega Man formula again, short. The model is the
## rooftop run in Darkwing Duck's bridge and tower stages -- gaps between
## buildings you fall to your death through, hooks under a billboard, and a
## climb up the outside of a tower.
##
##   cols   0 .. 1             2          3           4
##   row 0                   [ B top    ][ C        ][ D boss ]
##                           [  lift    ][ corridor ]
##   row 1  [ A  the roofs  ][ B climb  ]
##
##   A  two screens of roofs: a walking jump, a gap only a running jump
##      clears, hooks under a billboard, and the Air Dash on a balcony below
##   B  up the outside of a tower: a ladder, a fire escape, then a
##      window-washer's lift; the letter U on the water tower beside it
##   C  the boss corridor: a shutter in, a checkpoint, two capsules
##   D  WEATHERVANE. Beat it and the exit appears
##
## Three people to save: Rosa, in no danger at the start; Ivy, on the far roof
## on a clock; and Theo, on the tower's fire escape on a clock.

const FA := 54         # roof row in A (rows 30-59)
const FB := 56         # ground row at the foot of the tower (B, lower half)
const FT := 24         # roof row of the tower, the corridor and the boss room
const BOTTOM := 59

var b: LevelBuilder


func _initialize() -> void:
	if not "--force" in OS.get_cmdline_user_args():
		printerr("tools/gen_rooftops.gd is retired: the stage lives in levels/editor/rooftops.json now. Use the level editor, or add -- --force to overwrite levels/rooftops.tscn anyway.")
		quit(1)
		return
	b = LevelBuilder.new("Rooftops", &"rooftops", "res://assets/audio/music/stage.wav")
	b.room("RoomA", Vector2i(0, 1), Vector2i(2, 1))
	b.room("RoomB", Vector2i(2, 0), Vector2i(1, 2))
	b.room("RoomC", Vector2i(3, 0))
	b.room("RoomD", Vector2i(4, 0))
	b.backdrop(0, 107, 30, BOTTOM)
	b.backdrop(108, 161, 0, BOTTOM)
	b.backdrop(162, 269, 0, 29)

	_room_a()
	_room_b()
	_room_c()
	_room_d()
	b.player_spawn(3, FA)
	b.save("res://levels/rooftops.tscn")
	quit()


# ---------------------------------------------------------------------------
# A -- two screens of rooftops. Every gap goes all the way down: miss a jump
#      and you're gone.
# ---------------------------------------------------------------------------
func _room_a() -> void:
	b.block(0, 0, 30, FA - 1)                 # back wall

	# The first roof. Rosa's here, in no hurry, and a walker.
	b.ground(0, 24, FA, BOTTOM)
	b.civilian(10, FA, {&"display_name": "Rosa"})
	b.enemy("walker", 19, FA)

	# A five-tile gap, up two: a walking jump.
	b.ground(30, 44, FA - 2, BOTTOM)
	b.enemy("hopper", 39, FA - 2)

	# Fifteen tiles, down two. A walking jump carries about ten, so this one
	# needs a run-up: hold Shift.
	b.sign("SHIFT + JUMP  -  RUNNING JUMP", 30, FA - 12)
	b.ground(60, 72, FA, BOTTOM)
	b.checkpoint(63, FA)
	b.enemy("drone", 68, FA - 10)

	# Twenty-two tiles: too far for any jump. Two hooks under a billboard,
	# ten apart, as everywhere else, carry you over.
	b.block(75, 89, 31, 34)                   # the billboard
	b.sign("FIZZ COLA  -  TASTES LIKE LIGHTNING", 75, 35, 0.5)
	b.hook(77, FA - 8)
	b.hook(87, FA - 8)

	# The far roof. Ivy is on a clock, which starts as you swing into view.
	b.ground(95, 107, FA, BOTTOM)
	b.civilian(103, FA, {&"display_name": "Ivy", &"danger_time": 14.0})

	# Just under its edge, a window-cleaner's balcony with the Air Dash: walk
	# back off the roof onto it, then jump back up.
	b.block(90, 94, FA + 4, FA + 4)
	b.cache(91, FA + 4, "air_dash")


# ---------------------------------------------------------------------------
# B -- two screens tall: up the outside of a tower. A ladder, a fire escape,
#      then a window-washer's lift the rest of the way.
# ---------------------------------------------------------------------------
func _room_b() -> void:
	b.ground(108, 161, FB, BOTTOM)
	b.block(108, 108, 0, FB - 12)             # left wall, above the way in
	b.checkpoint(111, FB)
	b.enemy("walker", 129, FB)

	# Ten tiles up to the first landing: more than a jump, so the ladder.
	b.sign("UP  CLIMB", 118, FB - 4)
	b.block(110, 114, FB - 10, FB - 10)
	b.block(118, 126, FB - 10, FB - 10)
	b.ladder(116, FB - 10, FB - 1)

	# Theo is out on the fire escape above the landing's left end, on a clock.
	# Jump up through the grating.
	b.oneway(110, 114, FB - 17)
	b.civilian(112, FB - 17, {&"display_name": "Theo", &"danger_time": 16.0})

	# The fire escape's next landing, up and right of the first.
	b.oneway(127, 132, FB - 17)

	# The tower itself, roof at FT.
	b.ground(137, 161, FT, FB - 1)

	# A window-washer's lift runs up the tower's face. It never stops, so each
	# end overshoots a little: at the bottom it sinks two tiles below the fire
	# escape, so you step off onto it rather than into its side, and at the top
	# it rises a tile above the roof, so you step down off it.
	b.sign("RIDE THE LIFT", 126, FB - 23)
	b.platform(133, FB - 15, Vector2(0, -(FB - 15 - (FT - 1))), 3.5)
	b.enemy("turret", 158, FT)
	b.enemy("flyer", 146, FT - 12)

	# A water tower to the left of the lift's top, with the letter U on its
	# catwalk: a jump left off the lift as it nears the top. Drop back onto the
	# lift, or jump right from the catwalk's end to the roof.
	b.block(121, 129, 7, 11)                  # the tank
	b.oneway(121, 129, FT - 4)                # its catwalk
	b.cache(123, FT - 4, "", "U")


# ---------------------------------------------------------------------------
# C -- the boss corridor
# ---------------------------------------------------------------------------
func _room_c() -> void:
	b.ground(162, 215, FT, 29)
	b.block(162, 215, 0, FT - 7)              # a low roof: a stairwell housing
	b.shutter("CorridorDoor", 162, FT - 6, FT - 1)
	b.checkpoint(170, FT)
	b.pickup(186, FT, Pickup.Kind.HEALTH_LARGE)
	b.pickup(192, FT, Pickup.Kind.ENERGY_LARGE)


# ---------------------------------------------------------------------------
# D -- the boss room: three perches up top for WEATHERVANE, two ledges below
#      them for you
# ---------------------------------------------------------------------------
func _room_d() -> void:
	b.ground(216, 269, FT, 29)
	b.block(216, 217, 0, FT - 7)              # wall over the way in
	b.block(268, 269, 0, FT - 1)              # end wall

	# Its perches: high on the left and right, higher in the middle.
	b.oneway(224, 229, FT - 14)
	b.oneway(240, 245, FT - 18)
	b.oneway(256, 261, FT - 14)
	# Yours: a jump up from the floor, and a jump short of its side perches.
	b.oneway(230, 235, FT - 7)
	b.oneway(250, 255, FT - 7)

	b.arena("BossArena", Vector2i(4, 0), "res://src/bosses/weathervane.tscn", 242.5, FT - 18)
	b.shutter("EntryDoor", 216, FT - 6, FT - 1)
	var goal := b.spawn("res://src/level/stage_goal.tscn", "Exit", 242.5, FT)
	goal.name = "Exit"
	b.leave()
