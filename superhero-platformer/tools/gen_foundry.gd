extends SceneTree
## RETIRED. This stage now lives in levels/editor/foundry.json: open it in the
## level editor, and export it from there (Stage > Export & add to route, or
## tools/export_editor_levels.gd). Running this generator would overwrite
## levels/foundry.tscn with the old layout and lose the editor's work, so it
## refuses to run unless you ask for it:
##
##     godot --headless --path . --script tools/gen_foundry.gd -- --force
##
## Kept as the record of how the stage was first built.
##
## OBSOLETE, 8 px era: its coordinates are on the old 8 px grid (54 x 30 tiles a
## screen). The game is on 16 px tiles now (src/core/grid.gd) and LevelBuilder
## with it, so even with --force this would build a broken, double-size stage.
##
## Builds levels/foundry.tscn, the first stage: FOUNDRY DISTRICT.
##
##     godot --headless --path . --script tools/gen_foundry.gd
##
## WARNING: this OVERWRITES levels/foundry.tscn. Once you start editing the
## scene in the Godot editor, stop running this or you'll lose those edits.
##
## A short teaching stage, six screens, in the mould of Mega Man X's intro
## stage and Super Mario Bros. 1-1: each new thing turns up first somewhere it
## can't hurt you, then once more with a threat. In order -- rescue, shoot,
## jump, slide, hooks, ledges, ladders, cracked walls, spikes. A faint sign on
## the wall names each the first time. Then the stage's boss, HIVE GUARD --
## Mega Man X's intro stage ends on a giant wasp-like machine too.
##
##             col 2                    col 3         col 4
##   row 0     [ C  top of the ladder  ..  spikes ][ D boss ]
##   row 1     [ A  start  ..  2 screens ][ B ladder ]
##              col 0           col 1
##
##   A -> B   walk right
##   B -> C   climb the ladder
##   C -> D   through the shutter; beat Hive Guard and the exit appears
##
## Three people to save: Milo, standing in the open; Pia, up on a ledge; and
## Tess, at the far end with a danger clock on her.

const F := 54          # floor row in the lower screens (rows 30-59)
const BOTTOM := 59
const FC := 24         # floor row in the upper screens (rows 0-29)

var b: LevelBuilder


func _initialize() -> void:
	if not "--force" in OS.get_cmdline_user_args():
		printerr("tools/gen_foundry.gd is retired: the stage lives in levels/editor/foundry.json now. Use the level editor, or add -- --force to overwrite levels/foundry.tscn anyway.")
		quit(1)
		return
	b = LevelBuilder.new("Foundry", &"foundry", "res://assets/8Bit-Sounds/Songs/Shutter ( lab level ).mp3")
	b.room("RoomA", Vector2i(0, 1), Vector2i(2, 1))
	b.room("RoomB", Vector2i(2, 1))
	b.room("RoomC", Vector2i(2, 0), Vector2i(2, 1))
	b.room("RoomD", Vector2i(4, 0))
	b.backdrop(0, 161, 30, BOTTOM)
	b.backdrop(108, 269, 0, 29)

	_room_a()
	_room_b()
	_room_c()
	_room_d()
	b.player_spawn(3, F)
	b.save("res://levels/foundry.tscn")
	quit()


# ---------------------------------------------------------------------------
# A -- two screens: rescue, shoot, a step, a small pit, a pillar, the slide
#      tunnel, and a pit you cross on hooks
# ---------------------------------------------------------------------------
func _room_a() -> void:
	b.block(0, 0, 30, F - 1)                  # back wall
	b.ground(0, 34, F, BOTTOM)
	b.ground(39, 65, F, BOTTOM)               # a 4-tile pit at 35..38
	b.ground(84, 107, F, BOTTOM)              # the hook pit at 66..83

	# Someone to save before anything can go wrong.
	b.sign("E  RESCUE", 8, F - 7)
	b.civilian(12, F, {&"display_name": "Milo"})

	# Then something to shoot, walking at you on open ground.
	b.sign("Z / CLICK  FIRE", 16, F - 9)
	b.enemy("walker", 26, F)

	# A step up, and a pit small enough to walk-jump.
	b.block(29, 31, F - 2, F - 1)

	# A pillar to jump onto, with a hopper on top.
	b.block(43, 45, F - 5, F - 1)
	b.enemy("hopper", 44, F - 5)

	# The slide tunnel: a wall from the ceiling to two tiles off the floor.
	b.sign("C  SLIDE", 40, F - 12)
	b.block(49, 54, 30, F - 3)

	# A pit too wide to walk-jump, with hooks over it -- Darkwing Duck's thing.
	# Ten tiles apart: hold right and hold jump, and one hook carries you to
	# the next.
	b.sign("JUMP INTO HOOKS", 59, F - 13)
	b.hook(69, F - 8)
	b.hook(79, F - 8)
	# The stage's letter, above the second hook: hang, then jump straight up.
	b.cache(79, F - 13, "", "G")

	b.checkpoint(88, F)
	b.enemy("drone", 97, F - 9)


# ---------------------------------------------------------------------------
# B -- ledges to hang from, a turret, and the ladder up
# ---------------------------------------------------------------------------
func _room_b() -> void:
	b.ground(108, 161, F, BOTTOM)
	b.block(160, 161, 30, F - 1)              # end wall

	# Pia's up on the high ledge, too high to jump straight onto: jump into
	# its underside, hang, and climb up -- or step up from the low one.
	b.sign("JUMP UP TO HANG FROM LEDGES", 110, F - 17)
	b.oneway(113, 118, F - 5)
	b.oneway(122, 128, F - 9)
	b.civilian(126, F - 9, {&"display_name": "Pia", &"danger_time": 20.0})

	# A turret on a pedestal, guarding the ladder.
	b.block(137, 139, F - 3, F - 1)
	b.enemy("turret", 138, F - 3)

	b.sign("UP  CLIMB", 146, F - 12)
	b.ladder(150, FC, F - 1)


# ---------------------------------------------------------------------------
# C -- two screens: a cracked wall hiding a canister, spikes under hooks,
#      Tess on a clock, and the boss door
# ---------------------------------------------------------------------------
func _room_c() -> void:
	b.block(108, 108, 0, FC - 1)              # back wall
	b.ground(108, 148, FC, 29)
	b.ground(152, 215, FC, 29)                # the ladder comes up through 149..151

	# Behind you as you come off the ladder: a room sealed by a cracked wall,
	# with the Bomb canister and an upgrade inside.
	b.sign("SHOOT CRACKED WALLS", 134, FC - 14)
	b.block(109, 140, FC - 11, FC - 8)        # its ceiling
	b.breakable(140, 140, FC - 7, FC - 1)
	b.canister(122, FC, "bomb")
	b.cache(113, FC, "field_medic")

	# Spikes in a sunken pit, with a hook over the middle. Twelve tiles: a
	# running jump makes it, a walking one doesn't.
	b.sign("SPIKES  -  USE THE HOOKS", 156, FC - 14)
	b.clear(166, 177, FC, FC + 3)
	b.hazard(166, 177, FC + 3)
	b.hook(171, FC - 8)
	b.cache(171, FC - 13, "charge_coil")

	b.checkpoint(181, FC)
	b.enemy("walker", 188, FC)
	b.enemy("flyer", 196, FC - 10)
	b.civilian(204, FC, {&"display_name": "Tess", &"danger_time": 12.0})

	# At the boss door: somewhere to come back to, and a top-up on the way in.
	b.checkpoint(209, FC)
	b.pickup(212, FC, Pickup.Kind.HEALTH_LARGE)


# ---------------------------------------------------------------------------
# D -- the boss room: HIVE GUARD
# ---------------------------------------------------------------------------
func _room_d() -> void:
	b.ground(216, 269, FC, 29)
	b.block(216, 217, 0, FC - 7)              # wall over the way in
	b.block(268, 269, 0, FC - 1)              # end wall
	# Two platforms to get out from under it.
	b.oneway(225, 230, FC - 6)
	b.oneway(255, 260, FC - 6)

	b.arena("BossArena", Vector2i(4, 0), "res://src/bosses/hive_guard.tscn", 243, FC - 13)
	b.shutter("EntryDoor", 216, FC - 6, FC - 1)
	var goal := b.spawn("res://src/level/stage_goal.tscn", "Exit", 250, FC,
		{&"outro": "res://src/cutscenes/greybox_outro.tscn"})
	goal.name = "Exit"
	b.leave()
