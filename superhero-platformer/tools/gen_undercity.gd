extends SceneTree
## RETIRED. This stage now lives in levels/editor/undercity.json: open it in the
## level editor, and export it from there (Stage > Export & add to route, or
## tools/export_editor_levels.gd). Running this generator would overwrite
## levels/undercity.tscn with the old layout and lose the editor's work, so it
## refuses to run unless you ask for it:
##
##     godot --headless --path . --script tools/gen_undercity.gd -- --force
##
## Kept as the record of how the stage was first built.
##
## OBSOLETE, 8 px era: its coordinates are on the old 8 px grid (54 x 30 tiles a
## screen). The game is on 16 px tiles now (src/core/grid.gd) and LevelBuilder
## with it, so even with --force this would build a broken, double-size stage.
##
## Builds levels/undercity.tscn, the dark path's middle stage: UNDERCITY.
##
##     godot --headless --path . --script tools/gen_undercity.gd
##
## WARNING: this OVERWRITES levels/undercity.tscn. Once you start editing the
## scene in the Godot editor, stop running this or you'll lose those edits.
##
## The sewers and dead works under the city, and the way on is always down.
## It's the stage you reach by letting people die, so it reads as a city that
## has stopped expecting help (docs/three-paths.md §6): more enemies than the
## other stages, and the people left are in worse spots. Six screens, the Mega
## Man formula -- the stage, a checkpoint and a shuttered corridor with
## capsules, then the boss. Its tricks are the stage's own: drops, sludge,
## a cracked wall, ladders, a crawlway and platforms over sludge.
##
##   cols   0              1              2              3
##   row 0  [ A drain mouth ]
##   row 1  [ B  landing  ..  crawlway, sludge pool ][ C sump    ]
##   row 2                                 [ D corridor ][ E boss ]
##
##   A      sludge pits; Bram and the Bomb canister on an island between two
##          of them; a hole in the floor
##   A -> B drop down the hole
##   B      a checkpoint where you land; behind you a cracked wall hides the
##          letter R; slide through the crawlway; two platforms over a sludge
##          pool, with Sola on the island between them, on a clock
##   C      the ladder down is right there -- but Ivo is up on a gantry over
##          the sludge vat, on a clock: up the other ladder and back
##   C -> D climb down
##   D      two enemies, then the corridor: a shutter, a checkpoint, capsules
##   E      BROODMOTHER. Beat it and the exit appears
##
## Three people to save: Bram (no clock, between sludge pits), Sola (18 s, on an
## island in the sludge) and Ivo (14 s, the detour). This stage is only ever
## reached on the dark path, so it has no arrival populations.

const FA := 24         # floor row in the top screen (rows 0-29)
const F := 54          # floor row in the middle screens (rows 30-59)
const FD := 84         # floor row in the bottom screens (rows 60-89)

var b: LevelBuilder


func _initialize() -> void:
	if not "--force" in OS.get_cmdline_user_args():
		printerr("tools/gen_undercity.gd is retired: the stage lives in levels/editor/undercity.json now. Use the level editor, or add -- --force to overwrite levels/undercity.tscn anyway.")
		quit(1)
		return
	b = LevelBuilder.new("Undercity", &"undercity", "res://assets/audio/music/stage.wav")
	b.room("RoomA", Vector2i(0, 0))
	b.room("RoomB", Vector2i(0, 1), Vector2i(2, 1))
	b.room("RoomC", Vector2i(2, 1))
	b.room("RoomD", Vector2i(2, 2))
	b.room("RoomE", Vector2i(3, 2))
	b.backdrop(0, 53, 0, 29)
	b.backdrop(0, 161, 30, 59)
	b.backdrop(108, 215, 60, 89)

	_room_a()
	_room_b()
	_room_c()
	_room_d()
	_room_e()
	b.player_spawn(3, FA)
	b.save("res://levels/undercity.tscn")
	quit()


# ---------------------------------------------------------------------------
# A -- the drain mouth: three sludge pits, Bram's island, a hole in the floor
# ---------------------------------------------------------------------------
func _room_a() -> void:
	b.block(0, 0, 0, FA - 1)                  # back wall
	b.ground(0, 45, FA, 29)                   # the hole is 46..52
	b.block(53, 53, 0, 29)                    # the far wall, down to the hole

	# Sludge is spikes by another name: touch it and you're done. The first pit
	# is a walking jump.
	b.sign("SLUDGE", 12, FA - 6)
	_sludge(13, 16, FA)
	b.enemy("walker", 22, FA)

	# Then two more with an island between them, and Bram stranded on it with
	# the Bomb canister. A full walking jump overshoots the island: let go of
	# the d-pad partway to land on it.
	_sludge(27, 30, FA)
	_sludge(37, 40, FA)
	b.civilian(32, FA, {&"display_name": "Bram"})
	b.canister(35, FA, "bomb")
	b.enemy("flyer", 33, FA - 11)
	b.enemy("walker", 43, FA)

	# The way on is down.
	b.sign("DOWN", 47, FA - 8)


# ---------------------------------------------------------------------------
# B -- two screens: the landing, a cracked wall behind you, the crawlway, and
#      two platforms over a sludge pool
# ---------------------------------------------------------------------------
func _room_b() -> void:
	b.ground(0, 71, F, 59)
	b.block(53, 107, 30, 32)                  # ceiling, past the hole

	# You land facing right, with a checkpoint. Behind you is a wall of cracked
	# blocks; a charged shot or a bomb opens it, and the letter R is inside.
	b.block(0, 40, 30, F - 7)                 # the mass above the pocket
	b.block(0, 29, F - 6, F - 1)
	b.breakable(40, 40, F - 6, F - 1)
	b.cache(34, F, "", "R")
	b.pickup(31, F, Pickup.Kind.HEALTH_LARGE)
	b.checkpoint(49, F)

	# The crawlway: a pipe from the ceiling to two tiles off the floor, ten
	# tiles long. Slide in; the slide carries on until there's headroom.
	b.enemy("walker", 56, F)
	b.block(58, 67, 33, F - 3)
	b.enemy("walker", 69, F)

	# A sludge pool, too wide to walk-jump, with an island in the middle. A
	# platform runs to the island and another runs on from it; each tucks over
	# solid ground at both ends, so there's never a gap to step into. Sola is
	# on the island, on a clock.
	_sludge(72, 85, F)
	b.ground(86, 89, F, 59)                   # the island
	_sludge(90, 103, F)
	b.ground(104, 107, F, 59)
	b.platform(70, F, Vector2(14, 0), 2.6)
	b.platform(88, F, Vector2(14, 0), 2.6, 0.5)
	b.civilian(87, F, {&"display_name": "Sola", &"danger_time": 18.0})
	b.enemy("drone", 80, F - 12)
	b.enemy("flyer", 98, F - 10)


# ---------------------------------------------------------------------------
# C -- the sump: the ladder down, and Ivo up on a gantry over a sludge vat
# ---------------------------------------------------------------------------
func _room_c() -> void:
	b.block(108, 161, 30, 32)                 # ceiling
	b.ground(108, 160, F, 59)
	b.block(161, 161, 30, 59)                 # end wall

	# The way on: a ladder down through the floor, the first thing you reach.
	b.clear(113, 115, F, 59)
	b.ladder(114, F, FD - 1)
	b.sign("DOWN  CLIMB", 110, F - 8)
	b.checkpoint(118, F)

	# The detour: Ivo's on a gantry over the vat at the far end, on a clock. Up
	# the second ladder, along the gantry and back -- drop off its near end and
	# you land by the ladder down.
	b.ladder(124, 40, F - 1)
	b.block(116, 123, 40, 40)
	b.block(125, 158, 40, 40)
	_sludge(128, 160, F)
	b.civilian(155, 40, {&"display_name": "Ivo", &"danger_time": 14.0})
	b.enemy("turret", 126, F)
	b.enemy("walker", 140, 40)
	b.enemy("flyer", 146, F - 7)


# ---------------------------------------------------------------------------
# D -- the bottom of the ladder, then the boss corridor
# ---------------------------------------------------------------------------
func _room_d() -> void:
	b.ground(108, 161, FD, 89)
	b.block(108, 108, 60, FD - 1)             # back wall
	b.enemy("hopper", 124, FD)
	b.enemy("walker", 130, FD)
	b.enemy("drone", 120, FD - 11)

	# The corridor: a shutter in, a checkpoint, a large health and weapon
	# energy capsule.
	b.block(136, 161, 60, FD - 7)             # low ceiling
	b.shutter("CorridorDoor", 136, FD - 6, FD - 1)
	b.checkpoint(141, FD)
	b.pickup(150, FD, Pickup.Kind.HEALTH_LARGE)
	b.pickup(154, FD, Pickup.Kind.ENERGY_LARGE)


# ---------------------------------------------------------------------------
# E -- the boss room
# ---------------------------------------------------------------------------
func _room_e() -> void:
	b.ground(162, 215, FD, 89)
	b.block(162, 215, 60, 61)                 # ceiling
	b.block(162, 163, 62, FD - 7)             # wall over the way in
	b.block(214, 215, 62, FD - 1)             # end wall

	# A flat floor, like Bulwark's: the queen crawls it end to end, and you
	# get past it by jumping over it.
	b.arena("BossArena", Vector2i(3, 2), "res://src/bosses/broodmother.tscn", 200, FD)
	b.shutter("EntryDoor", 162, FD - 6, FD - 1)
	var goal := b.spawn("res://src/level/stage_goal.tscn", "Exit", 192, FD)
	goal.name = "Exit"
	b.leave()


## A sunken sludge pit across columns x0..x1 of a floor whose top is row
## `floor_row`: three tiles deep, with the sludge in the bottom one. The
## builder's hazard() is drawn as spikes or fire; this tints it sewer green.
func _sludge(x0: int, x1: int, floor_row: int) -> void:
	b.clear(x0, x1, floor_row, floor_row + 2)
	b.hazard(x0, x1, floor_row + 2, {&"look": Hazard.Look.ELECTRIC, &"modulate": Color(0.55, 1.0, 0.35)})
