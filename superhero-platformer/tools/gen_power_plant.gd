extends SceneTree
## RETIRED. This stage now lives in levels/editor/power_plant.json: open it in the
## level editor, and export it from there (Stage > Export & add to route, or
## tools/export_editor_levels.gd). Running this generator would overwrite
## levels/power_plant.tscn with the old layout and lose the editor's work, so it
## refuses to run unless you ask for it:
##
##     godot --headless --path . --script tools/gen_power_plant.gd -- --force
##
## Kept as the record of how the stage was first built.
##
## OBSOLETE, 8 px era: its coordinates are on the old 8 px grid (54 x 30 tiles a
## screen). The game is on 16 px tiles now (src/core/grid.gd) and LevelBuilder
## with it, so even with --force this would build a broken, double-size stage.
##
## Builds levels/power_plant.tscn, the second stage: POWER PLANT.
##
##     godot --headless --path . --script tools/gen_power_plant.gd
##
## WARNING: this OVERWRITES levels/power_plant.tscn. Once you start editing the
## scene in the Godot editor, stop running this or you'll lose those edits.
##
## The Mega Man stage formula, short: an entrance, a drop, a room with a trick
## to it, one more trick, a checkpoint in the boss corridor, then two shutters
## and the boss. It's the last stage of the demo, so it's the one every path
## arrives at.
##
##   cols   0 .. 1        2         3          4          5         6
##   row 0  [ A entrance ][ B drop ]
##   row 1                [ shaft  ][ C break-][ D hooks ][ E      ][ F boss ]
##                                    er         spikes    corridor
##
##   A  walk in; a moving platform over a pit; Gus and the Ricochet canister
##   B  a drop shaft; Nell on a ledge partway down, if you steer for her
##   C  the breaker room: the way on is a powered gate, and you hang from the
##      breaker switch to open it
##   D  hooks over a long spike pit; Kit at the far end, on a clock
##   E  the boss corridor: a shutter in, a checkpoint, capsules
##   F  BULWARK. Beat it and the exit opens
##
## The path you arrive on changes who's here (docs/three-paths.md §6): a hero
## arrival finds Wren in D as well, a dark one finds Kit already gone and more
## enemies in the way.

const FA := 24         # floor row in the upper screens (rows 0-29)
const F := 54          # floor row in the lower screens (rows 30-59)
const BOTTOM := 59

var b: LevelBuilder


func _initialize() -> void:
	if not "--force" in OS.get_cmdline_user_args():
		printerr("tools/gen_power_plant.gd is retired: the stage lives in levels/editor/power_plant.json now. Use the level editor, or add -- --force to overwrite levels/power_plant.tscn anyway.")
		quit(1)
		return
	b = LevelBuilder.new("PowerPlant", &"power_plant", "res://assets/8Bit-Sounds/Songs/Helpless ( underground level ).mp3")
	b.room("RoomA", Vector2i(0, 0), Vector2i(2, 1))
	b.room("RoomB", Vector2i(2, 0), Vector2i(1, 2))
	b.room("RoomC", Vector2i(3, 1))
	b.room("RoomD", Vector2i(4, 1))
	b.room("RoomE", Vector2i(5, 1))
	b.room("RoomF", Vector2i(6, 1))
	b.backdrop(0, 107, 0, 29)
	b.backdrop(108, 377, 0, BOTTOM)

	_room_a()
	_room_b()
	_room_c()
	_room_d()
	_room_e()
	_room_f()
	_populations()
	b.player_spawn(3, FA)
	b.save("res://levels/power_plant.tscn")
	quit()


# ---------------------------------------------------------------------------
# A -- the entrance, two screens
# ---------------------------------------------------------------------------
func _room_a() -> void:
	b.block(0, 0, 0, FA - 1)                  # back wall
	b.ground(0, 37, FA, 29)
	b.ground(54, 107, FA, 29)                 # the pit is 38..53

	b.enemy("walker", 16, FA)
	b.enemy("flyer", 28, FA - 9)

	# A platform runs the width of the pit and back. Its ends tuck over the
	# ground on both sides, so there's never a gap to step into: step on,
	# ride, step off.
	b.platform(36, FA, Vector2(15, 0), 3.0)
	b.cache(52, FA - 10, "double_jump")       # jump from the platform's far end

	# A raised ledge with someone on it, and the Ricochet canister.
	b.block(66, 76, FA - 4, FA - 1)
	b.civilian(70, FA - 4, {&"display_name": "Gus"})
	b.canister(74, FA - 4, "ricochet")

	b.enemy("hopper", 85, FA)
	b.enemy("walker", 97, FA)


# ---------------------------------------------------------------------------
# B -- a drop shaft, two screens tall
# ---------------------------------------------------------------------------
func _room_b() -> void:
	b.ground(108, 121, FA, 29)                # the ledge you walk out on
	b.block(108, 108, FA + 2, F - 1)          # the shaft's left wall
	b.block(161, 161, 0, F - 7)               # right wall, over C's doorway
	b.ground(108, 161, F, BOTTOM)

	b.sign("DROP DOWN", 114, FA - 6)
	# Nell is on a ledge in the nook under the one you walked out on. Fall
	# straight and you miss her; steer left as you drop and you land beside her.
	b.block(109, 120, 40, 40)
	b.civilian(112, 40, {&"display_name": "Nell", &"danger_time": 15.0})
	# A take-a-run-at-it ledge on the far side, with an upgrade.
	b.block(146, 160, 34, 34)
	b.cache(152, 34, "hook_boost")

	b.enemy("drone", 138, 46)
	b.checkpoint(114, F)


# ---------------------------------------------------------------------------
# C -- the breaker room: hang from the switch to open the gate
# ---------------------------------------------------------------------------
func _room_c() -> void:
	b.ground(162, 215, F, BOTTOM)
	b.block(162, 163, 30, F - 7)              # wall over the way in
	b.block(214, 215, 30, F - 5)              # wall over the gate

	# The breaker hangs where a standing jump reaches it. Like a hook: jump
	# into it, and your weight throws it. It stays thrown. (It goes in before
	# the gate: a machine looks for its switch when it starts up.)
	b.sign("HANG ON THE BREAKER", 170, F - 15)
	b.spawn("res://src/machines/hook_switch.tscn", "Breaker", 180, F - 7, {&"channel": &"breaker"})

	# The gate fills the four-tile gap under that wall: two door panels on one
	# channel, sliding up into it together while the breaker is thrown.
	for top in [F * LevelBuilder.T - 13, F * LevelBuilder.T - 19]:
		var gate := b.spawn("res://src/machines/powered_door.tscn", "Gate", 214, F, {
			&"channel": &"breaker", &"opening": Vector2(0, -32),
		})
		gate.position = Vector2(214 * LevelBuilder.T + 4, top)

	# Something in the way while you work it out.
	b.enemy("hopper", 194, F)
	b.enemy("drone", 204, F - 10)


# ---------------------------------------------------------------------------
# D -- hooks over a long spike pit, after a checkpoint
# ---------------------------------------------------------------------------
func _room_d() -> void:
	b.ground(216, 269, F, BOTTOM)
	b.checkpoint(219, F)
	# Twenty tiles of spikes, sunk three deep. Too far for any jump: the hooks
	# are the way over, ten tiles apart so a held jump carries you between.
	b.clear(226, 245, F, F + 2)
	b.hazard(226, 245, F + 2)
	b.hook(229, F - 8)
	b.hook(239, F - 8)
	b.enemy("walker", 256, F)


# ---------------------------------------------------------------------------
# E -- the boss corridor
# ---------------------------------------------------------------------------
func _room_e() -> void:
	b.ground(270, 323, F, BOTTOM)
	b.block(270, 323, 30, F - 7)              # low ceiling
	b.shutter("CorridorDoor", 270, F - 6, F - 1)
	b.checkpoint(278, F)
	b.pickup(294, F, Pickup.Kind.HEALTH_LARGE)
	b.pickup(300, F, Pickup.Kind.ENERGY_LARGE)


# ---------------------------------------------------------------------------
# F -- the boss room
# ---------------------------------------------------------------------------
func _room_f() -> void:
	b.ground(324, 377, F, BOTTOM)
	b.block(324, 325, 30, F - 7)
	b.block(376, 377, 30, F - 1)              # end wall

	b.arena("BossArena", Vector2i(6, 1), "res://src/bosses/bulwark.tscn", 365, F)
	b.shutter("EntryDoor", 324, F - 6, F - 1)
	var goal := b.spawn("res://src/level/stage_goal.tscn", "Exit", 350, F)
	goal.name = "Exit"
	b.leave()


## Who's here depends on how you got here.
func _populations() -> void:
	# A hero arrival: Wren, on a ledge past the spikes.
	b.population("Pop_Hero", ["H"])
	b.oneway(250, 255, F - 7)
	b.civilian(252, F - 7, {&"display_name": "Wren"})
	b.end_population()

	# Kit is here unless you arrived dark, in which case you were too late.
	b.population("Pop_HeroNeutral", ["H", "N"], true)
	b.civilian(262, F, {&"display_name": "Kit", &"danger_time": 12.0})
	b.end_population()

	# A dark arrival finds more in the way.
	b.population("Pop_Dark", ["D"])
	b.enemy("walker", 22, FA)
	b.enemy("walker", 90, FA)
	b.enemy("turret", 264, F)
	b.end_population()
