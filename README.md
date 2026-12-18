# Superhero-Platformer

A Godot 4.5 prototype for a Mega Man / Darkwing Duck style action platformer
where the people you save, or don't, decide which stage and ending you get.

Open `superhero-platformer/project.godot` and press **F5** to play from the title
screen. To play one level on its own, open its scene and press **F6**.

Two control layouts, both live at once:

| Action | Arrow layout | WASD layout |
| --- | --- | --- |
| move, climb ladders | Arrows | W A S D |
| jump (hold for height) | **X** or Space | **K** or Space |
| fire (hold to charge) | **Z** or left click | **J** or left click |
| crouch | hold **↓** | hold **S** |
| hang: let go / drop / climb up | **X** / **↓** / **↑** | **K** / **S** / **W** |
| slide (or crouch + jump) | **C** | **L** |
| aim | mouse | mouse |
| interact / rescue | **E** | **E** |
| next weapon | **Q** | **Q** |
| respawn (debug builds only) | **R** | **R** |
| pause (options and quitting are in there) | **Esc** or Enter | **Esc** or Enter |

In a cutscene, jump, fire, interact or **Enter** advances the page.

Gamepad, twin-stick style:

| Action | Button |
| --- | --- |
| move / crouch | left stick or D-pad |
| aim | right stick |
| jump | A or **LT** |
| fire | X or **RT** |
| slide | B or **LB** |
| interact / rescue | Y |
| next weapon | RB |

The triggers and LB are there so your right thumb can stay on the aim stick.
Any left-stick tilt past the deadzone counts as a full press — Mega Man has one
walking speed.

### Aiming

Shots go straight ahead, Mega Man style, until you pick up an aiming device:

- **Mouse / touchpad** — move it and a reticle replaces the cursor; shots fly
  at it. Touching the controller hands aiming back to the pad.
- **Right stick** — push it and the reticle appears that way; let go and you're
  back to shooting straight ahead.

While aiming, the hero turns to face the reticle, so you can back away while
shooting forward. Slides still go the way you're *moving*. Turn either device
off with `mouse_aim` / `stick_aim` on the Player.

### Hanging (Darkwing Duck style)

Jump up into the underside of a **one-way platform** and the hero grabs it.
**Hooks** (`src/hook.tscn`) catch you from any angle — rising, falling or
drifting sideways. Hanging, you can shoot in any direction with free aim.

| While hanging | |
| --- | --- |
| **jump** | let go and jump |
| **down** | drop off |
| **up** | pull up onto the platform you're under (hooks have no top, so nothing happens) |

Letting go blocks grabbing for `regrab_delay` (0.25s), and blocks *that same*
hook or platform for `same_grab_delay` (0.7s), so jumping straight up off one
doesn't snap you back onto it. Getting hit shakes you loose.

Standing on something always beats hanging, so don't put a hook just above a
platform — you'll land on the platform instead of catching the hook. Solid
ceilings can't be grabbed; only one-way tiles and hooks.

### Crouch and slide

On the ground, holding down always crouches, straight away: low hitbox, no
walking, but you can turn and shoot. Jump from a crouch **always** slides,
never jumps, and a slide ending with down still held drops straight back into
a crouch, so slides chain cleanly. A slide pressed up to `slide_buffer` (0.22s)
early — near the end of the previous one — still happens.

## What's in it

```
src/player.gd         run, jump, slide, ladders, health, firing     ~510 lines
src/enemies/enemy.gd  base for every enemy: health, contact, death  ~200
src/projectile.gd     every projectile: gravity, bounce, pierce      ~190
src/room_camera.gd    follows the player, clamped per room, scrolls  ~175
src/ladders.gd        builds climbable ladders out of tiles          ~115
src/room.gd           one room on the screen grid, editor gizmo       ~80
src/enemies/*.gd      drone, walker, hopper, turret, flyer        40-80 each
src/target.gd         block to shoot at, respawns while you test      ~55
src/ui/hud.gd         the health bar                                   ~50
src/weapon.gd         the drag-and-drop weapon resource                ~50
src/checkpoint.gd     moves your respawn point forward                 ~50
src/blast.gd          the explosion a bomb leaves behind               ~50

src/cutscenes/        comic-page outros: cutscene.gd, comic_panel.gd      ~290
src/weapons/          pulse.tres, bomb.tres, ricochet.tres  <- drag these around
src/projectiles/      the scenes those weapons fire
src/fx/               enemy death explosion
src/editor/           the in-game level editor (see docs/level-editor.md)
src/hazards/          water, currents, springs, icicles, fire bars
levels/greybox.tscn
levels/editor/        levels made in the level editor (JSON)
assets/greybox/       placeholder art + the 16x16 tileset: greybox and five themes
assets/sprites/       enemy and explosion art (from the reference branch)
tools/                art and level generators (you never need to open these)
```

Screen is **432×240**, which is exactly **27×15 tiles** on the 16×16 grid — so
rooms, walls and room boundaries all land on whole tiles. The tile size lives in
one place, `src/core/grid.gd`. (The game was on an 8×8 grid until December
2026; level editor files from then are converted when they're opened.)

## Ladders

Ladders are made of tiles. In the TileSet editor, tick the **`ladder`** custom
data flag on any tile; paint that tile anywhere and `src/ladders.gd` turns it
into a working ladder at load time. Tiles that touch vertically become one
ladder; a gap starts a new one.

Every ladder gets a **one-way ledge across its top tile**, generated for you. So:

- climbing to the top pops you up and you stand on it — even on a ladder that
  ends in mid-air with no floor around it
- holding **down** on that ledge puts you back on the ladder and you drop
  through it
- **jump** while climbing is a real jump off the ladder, at `ladder_jump_scale`
  (0.85) of a normal one, and you keep your left/right steering

Turn the ledge off per-level with `add_top_platform` on the Ladders node if your
levels always have real floor up there.

## Rooms

Levels are split into rooms on a screen grid. Add a `Room` node, set **`screens`**
(e.g. `(3,1)` for three screens wide), and drag it — it snaps to the grid and
draws its bounds in the editor.

The rule is just "which room is the player in?", so **any two rooms that touch
are connected**. Walk into a neighbour and the screen scrolls across; if there's
no room that way, nothing happens and the camera stays put. There's no adjacency
list to maintain.

A room should only be larger than one screen on one axis — that's what makes it
scroll horizontally *or* vertically but never both. The editor warns you if you
set both. Falling below a room with nothing under it counts as a pit and
respawns you.

As in Mega Man, you only scroll **up** into a room by climbing a ladder through
the ceiling — a jump that pokes above the room doesn't scroll. Turn off
`upward_needs_ladder` on the RoomCamera if a level needs jump-up transitions.

## Tuning

Every movement value is an `@export` on the Player, grouped in the inspector.
You can drag them while the game is running — open **Debug → Remote** in the
editor, pick the Player, and the changes apply instantly.

Current jump: rises **69px** (about 8.5 tiles) at full hold, **37px** if you
release straight away.

| Value | Now | Effect |
| --- | --- | --- |
| `jump_velocity` | −310 | higher number = higher jump |
| `gravity` | 720 | lower = floatier, longer hang time |
| `max_fall` | 360 | caps how fast long drops get |
| `jump_cut` | 0.45 | how much of the rise survives releasing jump |
| `run_speed` | 90 | 1.5 px/frame, matching MMX's walk |

Editing the numbers in `player.gd` works too — but if you ever tweak them in the
inspector, that saves an override into `player.tscn` which then wins over the
script.

## The greybox course

Five rooms, laid out to exercise both transition directions:

```
              col 2         col 3
  row 0    [ C  ladder ][ D  gallery ]
  row 1    [ A  start — 2 screens  ][ B ][ E  enemies ]

  A → B  walk right      (horizontal)
  B → C  climb the ladder (vertical)
  C → D  walk right      (horizontal)
  B → E  walk right      (horizontal)
```

**Room A** — flat run, 2-tile gap, jump-height ruler (pillars of 1/2/3/4/5
tiles; it deliberately runs past what the jump reaches so it stays a measuring
stick while you retune — right now you clear 4 but not 5), a 1-tile slide
tunnel with someone trapped inside it (slide in, crouch, interact), one-way
platforms to hang under, a hook over the gap, and a ladder that ends in mid-air.

**Room B** — the foot of a long ladder that climbs into room C.

**Room C** — the top of that ladder, coming up through a hole in the floor, plus
three hooks in a row to jump between. **Ada**, the named survivor, is up on the
high platform with the stage's letter.

**Room D** — shooting gallery, six targets that come back after 2 seconds.

**Room E** — one of each enemy type: two walkers (one pacing a raised block),
a hopper, a turret on a pedestal, and two flyers (weaving and swooping). Two
hooks hang above it, to perch on and shoot down from. Past them all, someone on
a **14-second danger clock** — the one rescue you can actually fail.

Checkpoints (small flag posts) sit at the entrances to rooms B, C and E.

## Weapons

Weapons are `.tres` files in `src/weapons/`. The Player has a **`weapons` array**
in the inspector — drag files in, reorder them, delete them. **Q** cycles between
them in game. Nothing in the code knows what a weapon does; it's all in the file.

Three to start with:

| Weapon | Behaviour |
| --- | --- |
| **Pulse Gun** | straight shot, three charge tiers |
| **Bomb** | lobbed on an arc, explodes into a damaging blast |
| **Ricochet** | bounces off walls and floors up to 6 times |

### Making a new one

Right-click in `src/weapons/` → New Resource → **Weapon**, then fill in:

- `projectile` — a scene from `src/projectiles/` (or a new one)
- `damage`, `speed`, `cooldown`, `max_active`
- `shot_count` / `spread_degrees` for a shotgun
- `launch_angle` to lob it upward
- `charged` — another Weapon file, if it should charge into something

**Charge tiers are a chain, not a list.** Each file is one tier and points at the
next through `charged`, so the pulse gun is
`pulse.tres → pulse_mid.tres → pulse_full.tres`. A weapon that doesn't charge
just leaves that slot empty. Holding fire walks as far up the chain as you held.

The projectile scenes are all the same `projectile.gd` script with different
exported values — `gravity_accel` makes it lob, `bounces` makes it ricochet,
`pierce` lets it pass through enemies, `impact` spawns something when it dies.

Shots of every kind fly straight through **one-way platforms**, in both
directions — shoot down through the platform you're standing on, or up at
something standing above you. Solid walls and floors still stop them (and a
ricochet still bounces off those).

## Health and damage

The player has **28 HP** (Mega Man's bar), shown on the **HUD** in the top-left
corner, with i-frames, a flicker, and knockback. Touching an enemy hurts for as
long as you overlap it, once the i-frames run out. Enemy shots fly straight
through you while you're flickering.

Running out of health (or falling in a pit, or pressing R) respawns you with full
health at the last **checkpoint** you passed — or the start of the level if you
haven't reached one. Checkpoints only move you forward. Drop `src/checkpoint.tscn`
into a level with its origin on the floor; turn off `show_flag` for an invisible
one.

## Rescuing people

Civilians (`src/rescue/civilian.tscn`) are scattered through a level. Stand next
to one and press **interact** (E, or gamepad Y) and they run clear. The HUD keeps
the count on the right.

| On a Civilian | |
| --- | --- |
| `display_name` | a **named survivor** — the one person in a stage worth remembering. Drawn with a bright collar |
| `danger_time` | seconds until they're lost, counting from when they first come **on screen**. 0 = in no immediate danger |

The clock only starts once you can see them, so you're never punished for a room
you haven't reached. A civilian you don't reach in time is **lost** for that
attempt — replay the stage to try again.

`RescueTracker` (one per level) counts everyone and writes the stage's record to
`GameState`.

### Upgrades, letters and what carries over

Upgrades and letters come from hidden **caches** (`src/items/upgrade_cache.tscn`),
not from the people you rescue. An **Upgrade** is a `.tres` in
`src/rescue/upgrades/` listing properties to set on the hero — the same
drag-and-drop idea as the weapons, and nothing in the code knows what any
particular one does:

| Upgrade | Does |
| --- | --- |
| **Air Dash** | slide button in mid-air: a flat burst forward, once per jump |
| **Charge Coil** | buster charges 1.6× faster |
| **Second Wind** | one mid-air jump |
| **Armor Lining** | +4 max health |
| **Grapple Gloves** | launch off hooks and ledges harder |
| **Guardian Protocol** | shorter stun, longer i-frames. Earned by collecting every letter |

An upgrade can set player values (`player_properties`) or grant an **ability**
(`abilities`) the player checks with `has_ability()`. The three abilities:

- **Air dash** — the slide button off the ground. Flat, no gravity, one per trip
  through the air, and you can jump or grab a hook straight out of it.
- **Second wind** — one extra jump in mid-air, with the same hold-for-height cut
  as the first. Recharges on the ground, on a ladder, and on a hook.
- **Grapple Gloves** — jumping off a hook or ledge launches you 1.6× faster and
  1.2× higher.

The letters spell **GUARDIAN**, one per stage. `GameState` (autoloaded) keeps
the letters, the upgrades and a per-stage record of who you saved, and writes
them to `user://progress.json` as plain JSON. Replaying a stage can only improve
its record, so going back for someone you missed is never a risk.

Upgrades are applied over the values in `player.tscn` and rebuilt from those each
time, so they can't stack on themselves.

### Dev keys

In debug builds only (they can't reach a player):

| Key | |
| --- | --- |
| **F1** | grant every upgrade on disk |
| **F2** | wipe progress, on disk and in memory |
| **F3** | save now |
| **F4** | print what you have to the console |
| **F6 / F7 / F8** | replay this stage as a hero / neutral / dark arrival |

Earned upgrades are listed in the bottom-left of the HUD, with a banner when one
is earned. `src/rescue/alert.gd` is the cost of
stopping to help.

### The alert level

The **alert level** climbs the longer you spend in a stage (`seconds_per_level`,
60s by default), up to `max_level`. Enemies get quicker with it — the drone
fires sooner, the turret opens sooner — because they ask the level for
`alert_scale()` rather than being told. Eventually a boss should gain a phase
for each level. So you *can* save everyone; you just meet the villain at full
strength. A level with no `Alert` node behaves as if it were always 0.

The HUD shows it as pips under the rescue count.

### Enemies

Every enemy extends `src/enemies/enemy.gd`, which handles health, the white hit
flash, contact damage, the little health pip and the death explosion. Enemies
only act while they're on screen, as in Mega Man.

| Enemy | Behaviour |
| --- | --- |
| **Drone** | hovers and bobs (or drifts), shoots at you within `sight_range` |
| **Walker** | patrols, turns at walls and ledges; can `chase` |
| **Hopper** | crouches (the tell), then leaps at you on a timer |
| **Turret** | shut and armoured — shots glance off — then opens, fires a burst, closes |
| **Flyer** | `pattern`: weave (sine), match your height, or swoop at you and return |

To add a new type, extend `Enemy` and fill in `_behaviour(delta)` — set
`velocity`, and `move_and_slide` is called for you.

## The workshop

`levels/workshop.tscn` is a bench for the two newest toys. It isn't in the stage
graph and has no exit: open it and press **F6**. Two screens — shooting on the
left, machinery on the right.

### Breakable tiles

Paint any tile with the **`breakable`** custom data flag ticked (tile 6 in the
greybox set, the pale cracked brick) and `src/level/destructible_tiles.gd` lets
shots clear it. A plain shot takes the one tile it hits; a charged shot carries a
`break_radius` and opens a hole; a bomb's blast does the same. Solid rock is
untouched, and enemy fire leaves the level alone (`breaks_tiles = false` on
`enemy_shot.tscn`).

Drop a `DestructibleTiles` node into a level beside its TileMapLayer, the way
Ladders works. Worth knowing:

| Knob | |
| --- | --- |
| `hits_to_break` | shots per tile. 1 is a Mega Man block; raise it for a wall that takes a few |
| `regrow_after` | seconds until a broken tile comes back. 0 leaves the hole for good (the workshop uses 8, so the bench resets itself) |
| `debris` | what to leave behind — any scene, placed at the tile's centre |

Levels without one of these nodes behave exactly as before: `projectile.gd` asks
the `breakables` group and gets no answer.

### Hook switches and machinery

A **hook switch** (`src/machines/hook_switch.tscn`) is a hook you hang from to
throw a switch: jump into it, your weight drags the handle down, and the hero
rides it. `momentary` decides what kind it is — a latch that stays where you left
it, or a deadman's handle that only holds while you're hanging on it.

Machines name a **`channel`**; every switch on that channel drives them. No node
paths to keep in step, so one switch can run a roomful of machines, and anything
can be copied or moved without re-linking.

| Machine | Does |
| --- | --- |
| `moving_platform.tscn` | runs a `travel` leg back and forth while powered, and carries whoever's standing on it |
| `powered_door.tscn` | slides out of the way while powered — set `inverted` for a gate that shuts instead |
| `ferris_wheel.tscn` | a ring of `cars` going round, each staying level for riding |

Every machine takes `inverted` (power stops it rather than starts it) and
`always_on` (runs with no switch at all). The workshop has one of each: channel
**A** is a latch driving a lift, a slider, a door and the wheel; channel **B** is
a deadman's handle holding a gate shut.

## Cutscenes

A stage can end with a **comic page** that tells what just happened. Each outro
holds three scripts — hero, neutral and dark — and plays whichever one the run
earned. `src/cutscenes/greybox_outro.tscn` is the worked example; hook one onto a
level by setting `outro` on its `StageGoal`.

Scripts are written the way dialogue gets drafted:

```
* Citizen, "Thank you for saving me!"
* Later that day...
```

`Name, "words"` is someone speaking and fills a panel with their portrait and a
speech bubble; anything else becomes a narration caption. The leading `*` is
optional. Faces come from the `speakers` array — a `CutsceneSpeaker` has a name
the script matches by (case doesn't matter), a portrait, a tint and a flip, so
one sprite sheet can stand in for several characters.

Each line fills the next panel. When the page runs out of panels it clears and
carries on, so a script can be any length. **Jump, fire, interact or Enter**
finishes the line being typed, then moves to the next one. `chars_per_second`
sets the typewriter speed; 0 puts each line up whole.

To write one, open the cutscene scene and press **F6** to play it on its own —
`preview_outcome` picks which of the three scripts you see.

## Charge tiers

Mega Man 4+ rules: pressing fire shoots immediately **and** starts charging;
releasing after a threshold fires that tier too.

| Tier | Hold | Damage | Notes |
| --- | --- | --- | --- |
| tap | — | 1 | max 3 on screen at once |
| mid | 0.5s | 3 | |
| full | 1.15s | 6 | pierces one target |

The hero flashes brighter as each tier is reached.

## Tests

Headless checks that drive the real game — real input, real physics, no window:

```bash
tools/tests/run_all.sh /path/to/godot      # everything, one line per suite
godot --headless --fixed-fps 60 --path . --script tools/tests/test_hanging.gd
```

| Suite | Covers |
| --- | --- |
| `test_movement` | stick handling, crouch, slide length, the tunnel, chained slides |
| `test_aiming` | straight/stick/mouse aim, facing, where shots go |
| `test_hanging` | platform and hook grabs, shooting while hung, letting go |
| `test_combat` | charge tiers, one-way shots, contact damage, armour, deaths |
| `test_camera` | room scrolls, respawn mid-scroll, up-needs-a-ladder, checkpoints |
| `test_rescue` | rescuing, danger clocks, losing someone, the alert level |
| `test_progress` | the save file, letters, upgrades reaching the hero |
| `test_abilities` | air dash, double jump and hook boost — locked *and* unlocked |
| `test_outcomes` | hero/neutral/dark runs, the stage goal, who can hurt a civilian |
| `test_graph` | where each outcome leads, and that every stage it names exists |
| `test_populations` | the same stage built three ways, one per arriving path |
| `test_animation` | which animation plays per state, and that it actually plays |
| `test_destructible` | one tile per shot, a hole per charged shot, rock that survives |
| `test_machines` | switches, platforms, doors and the wheel, on both channels |
| `test_loop` | lives, respawns, specials and ammo, drops, the pause menu, hazards |
| `test_shell` | the prototype's route, which ending a run earns, CONTINUE, the title screen |
| `test_foundry` | the first stage played piece by piece: every jump, hook, ledge and wall |
| `test_hive_guard` | the Foundry's boss, from the shutter to the win, and that a dive never strands it at a wall |
| `test_enemy_ai` | enemies keep to their rooms, turn before walls, never hop or walk into pits, and swoop only with a clear line |
| `test_rooftops` | the hero-path second stage and its boss, Weathervane |
| `test_transit` | the neutral-path second stage and its boss, Railrunner |
| `test_undercity` | the dark-path second stage and its boss, Broodmother |
| `test_power_plant` | the last stage: the platform, the drop shaft, the breaker, the spike hooks |
| `test_bosses` | Bulwark, from the shutter to the win, and a fight called off by a death |
| `test_kit` | the theme tiles, every hazard, ice, water, currents, springs, items carried by enemies |
| `test_editor` | the level editor: data, painting, undo, rooms, compiling a level and playing it, export |
| `test_editor_ui` | the level editor through real mouse and keyboard input |
| `smoke_prototype` | plays the prototype from title to title, once down each branch |
| `smoke_route` | walks a run through the full game's graph |

Each prints PASS/FAIL per check and a failure count at the end. `--fixed-fps 60`
matters: it makes one frame exactly one physics tick, so the frame numbers in a
suite mean the same thing on every machine. Suites share `harness.gd`, which
loads the level and fakes input — write new ones by extending `GameTest` and
filling in `step(frame)`.

## Regenerating

```bash
godot --headless --path . --script tools/gen_theme_tiles.gd    # the 16 px tiles + tileset
godot --headless --path . --import                             # then re-import
godot --headless --path . --script tools/gen_level.gd          # rebuilds greybox.tscn
godot --headless --path . --script tools/gen_stubs.gd          # rebuilds the 4 stub stages
godot --headless --path . --script tools/gen_workshop.gd       # rebuilds the workshop bench
godot --headless --path . --script tools/gen_theme_gallery.gd  # rebuilds the theme gallery
godot --headless --path . --script tools/export_editor_levels.gd # the five stages, from levels/editor/*.json
```

The generators **overwrite** their scenes. `greybox.tscn` is still built by
`gen_level.gd` (its outro and five-second danger clocks are in the script), so
change the script rather than the scene. The five prototype stages live in the
level editor's files (`levels/editor/*.json`): edit them there, and their old
generators (`gen_foundry.gd` and the rest) are retired. `tools/gen_greybox.py`
only matters for the sprites now; it refuses to run without `--force`, because
its 8 px tiles would overwrite the 16 px ones.

## Web build (itch.io)

The game exports to the web for itch.io. Full steps, and what's different in a
browser, are in `docs/web-build.md`. In short:

```bash
godot --headless --path . --export-release "Web" builds/web/index.html
```

then zip what's in `builds/web/` (with `index.html` at the top of the zip) and
upload it to itch.io as an HTML game. `builds/` is ignored by git and by Godot.

## Where this is going

`docs/three-paths.md` is the design for the next big piece: rescues decide
whether a stage ends **hero**, **neutral** or **dark**, and that decides which
stage you play next.

Its first four milestones are built. Reaching the exit at the far end of Room E
settles the run, and the HUD shows all three outcomes while you play, greying out
the ones you can no longer reach. Civilians can now be killed by enemy fire as
well as by their danger clocks — never by you.

That outcome then **takes you somewhere**. A run through the prototype is three
stages, each ending in a boss fight. **Foundry District** is a short teaching
stage. How you finish it picks the second stage: **Rooftops** (hero), **Midnight
Transit** (neutral) or **Undercity** (dark). All three lead to the **Power
Plant**, a Mega Man style stage, and how you finish that picks the hero or the
dark ending. Every stage and boss is described in `docs/levels.md`. The route
lives in `src/core/prototype_graph.tres`; rearranging the game is editing that
one file. The full game's longer route, through the greybox, the same three
second stages and four placeholder stages, is in `stage_graph.tres`, and
`GRAPH_PATH` in `game_state.gd` picks which one is played.

A stage also **plays differently depending on how you got there**. Arrive at the
greybox on a hero run and there's someone extra up in the gallery; arrive on a
dark one and Juno's clock has already run out, four more enemies are between you
and the exit, and the alert starts at 1. Press **F6 / F7 / F8** in a debug build
to replay the current stage as a hero, neutral or dark arrival.

`docs/gameplay-loop.md` covers everything around a stage: the title screen, lives,
drops, specials, the pause menu and hazards. `docs/todo.md` is the list of what's
left for the prototype, and §11 of `three-paths.md` is the same for the full game.

## Not built yet

Save slots, and real versions of the full game's stages beyond the prototype.

An older, much larger version of this project — save system, stage select, nine
stages, boss framework, resource-driven weapons — is on the
`reference/full-framework` branch if any of it is ever worth borrowing.
