# The prototype's stages and bosses

A run through the prototype is three stages, and every stage ends in a boss
fight:

```
                      hero      [ ROOFTOPS ]  WEATHERVANE
                               /             \
  [ FOUNDRY ]  HIVE GUARD  --- neutral [ MIDNIGHT TRANSIT ]  RAILRUNNER --- [ POWER PLANT ]  BULWARK
                               \             /                                 decides the ending
                      dark      [ UNDERCITY ]  BROODMOTHER
```

How the Foundry went (hero, neutral or dark) picks the second stage. All three
lead to the Power Plant, and how you finish the Power Plant picks the ending. How
you arrive at the Power Plant also changes who's there (see
[Who's there depends on how you arrived](#whos-there-depends-on-how-you-arrived)).
The route is `src/core/prototype_graph.tres`.

Every stage is short and simple on purpose: each one exists to show the
mechanics off, not to be a finished level.

**The stages live as level editor files.** Each one's master copy is
`levels/editor/<id>.json` (`foundry`, `rooftops`, `transit`, `undercity`,
`power_plant`): open it in the level editor (LEVEL EDITOR on the title screen in
a debug build, then File > Open…), change it, and export it from there (Stage >
Export & add to route, or File > Export), which writes `levels/<id>.tscn`. To
rebuild every stage scene from its JSON at once:

```bash
godot --headless --path . --script tools/export_editor_levels.gd
```

Don't edit the `.tscn` files by hand or in the Godot editor: the next export
overwrites them, and `tools/tests/test_stages.gd` fails while a scene is out of
date with its JSON. See [level-editor.md](level-editor.md#the-stages-live-here-importing-and-re-exporting).

They were first built by scripts (`tools/gen_foundry.gd`, `gen_rooftops.gd`,
`gen_transit.gd`, `gen_undercity.gd`, `gen_power_plant.gd`, with helpers in
`tools/level_builder.gd`), then imported into the editor. Those generators are
retired: they'd overwrite the editor's work with the old layout, so they refuse
to run without `-- --force`, and are kept as a record. They're on the old 8 px
grid, so they're obsolete twice over.

The stages moved to the **16 px grid** with the rest of the game: each JSON was
converted (each 2 x 2 block of old tiles one new tile, see
[level-editor.md](level-editor.md#16-px-tiles-and-older-levels)) and then gone
over by hand so every jump, door, ladder and hook still works -- and the stage
tests below prove it with real input. Tile counts in the tables below are 16 px
tiles.

Rooftops, Midnight Transit and Undercity are also the first branch of the full
game's route (`stage_graph.tres`). `levels/greybox.tscn` is still the test level
most suites run on; it's on the full game's route, but not on the prototype's.

## Numbers the levels are built around

| | |
| --- | --- |
| Screen | 27 × 15 tiles, 16 px each (432 × 240) |
| The hero | 12 × 24 px: a tile and a half tall |
| Standing jump | about 4 tiles up (67 px); a 4-tile (64 px) step is the most it'll make |
| Walking jump | about 5 tiles across |
| Running jump (Shift) | about 9–10 tiles across |
| Slide | gets through a 1-tile-high gap |
| Hook to hook | **5 tiles apart** (80 px) with jump held; 2.5–4 with a quick tap |
| Doorway | 2 tiles high at least: the hero is a tile and a half tall |

The hook spacing was measured, not guessed. A held jump from one hook catches
the next one at 80–88 px. A tapped jump catches one at 40–64. Holding is what
players do by default, so the stages space hooks 5 tiles apart.

## Stage 1: Foundry District

`levels/foundry.tscn`, six screens. A teaching stage in the mould of Mega Man
X's intro stage and Super Mario Bros. 1-1: each new thing appears first where it
can't hurt you, then once more with a threat. A faint sign on the wall names each
one the first time. Then the boss, Hive Guard: Mega Man X's intro stage ends on a
giant wasp-like machine too.

```
            col 2                    col 3         col 4
  row 0     [ C  top of the ladder  ..  spikes ][ D boss ]
  row 1     [ A  start  ..  2 screens ][ B ladder ]
```

| Where | What it shows |
| --- | --- |
| A, screen 1 | **Rescue** Milo, who's in no danger. **Shoot** a walker. A step, then a 2-tile pit for a walking jump. A pillar with a hopper on it. |
| A, screen 2 | The **slide** tunnel (one tile high). A pit with two **hooks** over it. The letter G sits above the second hook: hang from it, then jump straight up. Then a checkpoint and a drone. |
| B | **Hang from ledges.** Pia is on a ledge too high to jump onto, so you jump into its underside, hang, and climb up (or step up from the lower ledge). A turret guards the **ladder**. |
| C, left | Off the ladder, look back: a **cracked wall** with the Bomb canister and the Armor Lining upgrade behind it. A charged shot opens it. |
| C, right | **Spikes** in a sunken pit, with one hook over it and the Charge Coil above that. Then a checkpoint, a walker and a flyer. Tess is on a 12-second clock. A checkpoint and a large health capsule at the boss door. |
| D | **HIVE GUARD.** The shutter drops behind you. Beat it and the exit appears. |

Three people to save: Milo, Pia and Tess. The Foundry's outro is the existing
comic page, `greybox_outro.tscn`, played when you take the exit.

## Stage 2, hero path: Rooftops

`levels/rooftops.tscn`, six screens. A night skyline: across the roofs, up the
outside of a tower, along a corridor to the boss.

```
  cols   0 .. 1             2          3           4
  row 0                   [ B top    ][ C        ][ D boss ]
                          [  lift    ][ corridor ]
  row 1  [ A  the roofs  ][ B climb  ]
```

| Where | What happens |
| --- | --- |
| A, screen 1 | Rosa, in no danger. A walker. A 2-tile gap for a walking jump, then a hopper. A sign: **SHIFT + JUMP**. Every gap goes to the bottom, so a fall is fatal. |
| A, screen 2 | A 7-tile gap only a **running jump** clears, then a checkpoint and a drone. An 11-tile gap crossed on two **hooks** under a billboard. Ivy is on the far roof, on a 14 s clock. Walk back off that roof's edge onto a balcony for the **Air Dash** cache, then jump back up. |
| B, lower | A checkpoint and a walker. A **ladder** 5 tiles up to a landing. Theo is on a **fire-escape** grating above it, on a 16 s clock: jump into its underside, hang, climb on. |
| B, upper | A **window-washer lift**, a vertical moving platform 9 tiles up the tower face. A turret and a flyer cover the ride. Jump left off the lift near the top for the letter **U** on the water tower's catwalk. |
| C | The **boss corridor**: a shutter in, a checkpoint, a large health capsule and a large weapon energy capsule. |
| D | **WEATHERVANE.** Three high perches for it, two one-way ledges for you. Beat it and the exit appears. |

Three people to save: Rosa, Ivy and Theo.

## Stage 2, neutral path: Midnight Transit

`levels/transit.tscn`, six screens. A subway at night: down from the ticket hall
to the platform, a gate opened with a switch, a ride on a work cart over the live
rail, then the Mega Man boss run. The model is Charge Man's stage in Mega Man 5,
cut down to a single ride.

```
  cols   0          1           2            3           4
  row 0  [ A ticket hall ]
  row 1  [ B platform  ..  2 screens ][ C tunnel ][ D       ][ E engine ]
                                                   corridor    shed
```

| Where | What happens |
| --- | --- |
| A | Otis stands in the open. A walker. **Slide** under the fare gates, which hang to one tile off the floor. A hopper. Then **climb down** the ladder. |
| B, screen 1 | Partway down the ladder, a catwalk to the left is too high to reach from the floor. **Jump off the ladder** to reach it: the letter **A** and the Ricochet canister are up there. |
| B, screen 2 | A hopper, then a **hook switch**: hang on it and the **maintenance gate** lifts. Marta is behind the gate. A walker, then a checkpoint at the platform's end. |
| C | 19 tiles of **third rail** sunk in the track bed, which kills on touch. A running jump only covers 9 or 10, so ride the **work cart** over it. A drone shoots at you on the way. Lou is on the far side on an 18 s clock, which starts as you enter the tunnel. |
| D | The **boss corridor**: a shutter in, a checkpoint, and large health and weapon energy capsules. |
| E | **RAILRUNNER.** Two hooks hang 4 and a half tiles up. Beat it and the exit appears. |

Three people to save: Otis, Marta and Lou.

## Stage 2, dark path: Undercity

`levels/undercity.tscn`, six screens. Down through the sewers. It has more
enemies than any other stage (13, against the Power Plant's 11 at most), and the
people left are in worse spots.

```
  cols   0              1              2              3
  row 0  [ A drain mouth ]
  row 1  [ B  landing  ..  crawlway, sludge pool ][ C sump    ]
  row 2                                 [ D corridor ][ E boss ]
```

| Where | What happens |
| --- | --- |
| A | Three **sludge pits** (sludge kills like spikes). Bram and the Bomb canister are on an island between two of them; a full walking jump overshoots it, so you let go partway. Then a hole in the floor: **drop down**. |
| B, landing | A checkpoint where you land. Behind you is a **cracked wall**: a charged shot or a bomb opens it, and the letter **R** and a large health capsule are inside. |
| B, on | A 5-tile **crawlway** you slide through. Then a sludge pool with an island in the middle, crossed on two **moving platforms**. Sola is on the island with an 18 s clock. |
| C | The **ladder down** is the first thing you reach. Ivo is on a gantry over a sludge vat with a 14 s clock: up a second ladder, along the gantry and back. That's the detour. |
| D | The ladder lands you among three enemies. Then the boss corridor: a shutter, a checkpoint, and large health and weapon energy capsules. |
| E | **BROODMOTHER.** Beat it and the exit appears. |

Three people to save: Bram, Sola and Ivo.

## Stage 3: Power Plant

`levels/power_plant.tscn`, eight screens. The Mega Man stage formula: an
entrance, a drop, a room with a trick to it, one more trick, a checkpoint in the
boss corridor, then two shutters and the boss. Every path ends here.

```
  cols   0 .. 1        2         3          4          5         6
  row 0  [ A entrance ][ B drop ]
  row 1                [ shaft  ][ C break-][ D hooks ][ E      ][ F boss ]
                                   er         spikes    corridor
```

| Where | What happens |
| --- | --- |
| A | Walk in. A **moving platform** carries you over a pit: its ends tuck over the ground, so there's never a gap to step into. The Second Wind cache is a jump up from its far end. Gus and the **Ricochet** canister are on a raised ledge. |
| B | A **drop shaft**, two screens tall. Nell is in a nook under the ledge you walked out on. Fall straight down and you miss her; steer left as you drop and you land beside her. A running jump off the top reaches a far ledge with the Grapple Gloves. A checkpoint waits at the bottom. |
| C | **The breaker room.** The way on is a powered gate. Jump into the **breaker** (a hook switch) and your weight throws it: the gate slides up and stays up. A hopper and a drone are in the way. |
| D | A checkpoint, then two hooks over 10 tiles of spikes, too far for any jump. Kit is at the far end, on a clock. |
| E | The **boss corridor**: a shutter in, a checkpoint, and a large health and weapon energy capsule. |
| F | **BULWARK.** Beat it and the exit appears. |

### Who's there depends on how you arrived

"Arrived" is how you finished the second stage.

| Arriving as | Civilians | Also |
| --- | --- | --- |
| Hero | Gus, Nell, Kit, and **Wren** on a ledge past the spikes | |
| Neutral | Gus, Nell, Kit | |
| Dark | Gus, Nell (Kit's already gone) | 2 more walkers, a turret in D, alert starts at 1 |

The alert level also speeds up Bulwark (below), so a hero who spent their time
saving people meets it at its quickest.

## Boss fights

A fight runs the way Mega Man's do:

1. Walk into the room and the shutter drops behind you.
2. The music cuts, and the boss falls in while its health bar fills a unit at a
   time. You're held still for this.
3. You fight. Die partway through and the fight is called off: the boss goes
   back to waiting, its shots and minions are cleared, and walking back in starts
   it over from the top.
4. Beat it and it explodes, then bursts into rings of orbs, and the stage's exit
   appears.

Each boss flashes for a moment after a hit and ignores further hits while
flashing, as Mega Man bosses do. Holding fire doesn't work, and a charged shot is
worth the wait. A slide does at most 2 damage to a boss. The boss's bar sits
beside yours on the HUD, and the hero/neutral/dark debug panel hides during the
fight.

| Boss | Stage | Health | Look | Attacks | Enraged (below 40%) |
| --- | --- | --- | --- | --- | --- |
| **HIVE GUARD** `hive_guard.tscn` | Foundry | 20 | an outsized wasp bot, from the flyer's sprite sheet | **Sting**: stops, flares, fires a fan of 3 stingers. **Dive**: rears back, dives at where you stood, climbs back. Every third attack is a dive. | 5 stingers, faster dives, shorter patrols |
| **WEATHERVANE** `weathervane.tscn` | Rooftops | 24 | the drone's bee bot at 2×, pale blue, with a spinning weathervane on its head | Never touches the floor; perches on three high ledges. **Bolts**: crackles, then fires 3 bolts one at a time, each aimed where you are. **Strike**: lights its rod; a marker flashes under you for 0.8 s, then lightning fills that column. **Hop**: crouches, arcs to another perch, and its body hurts. | faster hops, shorter perches, and a double strike: the second lands where you stepped to |
| **RAILRUNNER** `railrunner.tscn` | Midnight Transit | 22 | a runaway maintenance engine: the walker box bot at 3×, with a headlamp, exhaust and wheel sparks | **Charge**: the headlamp flashes and it revs for 0.8 s, then runs wall to wall. Jump it or hang from a hook. It hits the wall and is stunned for 1.3 s: that's the window. Its plough deflects shots from the front while it revs and runs. **Sparks**: grinds its wheels, then throws 2 sparks along the floor and 1 lobbed at you, so the hooks aren't safe all fight. | shorter tells, a third spark, and a double charge: it rocks back off the wall and runs straight back |
| **BROODMOTHER** `broodmother.tscn` | Undercity | 22 | a larva-machine queen, the larva sheet at 3×, sludge green | **Crawl** at you; it turns when you jump over it. **Lay**: shudders, drops a larva that crawls at you (one hit kills it, at most 3 alive, drops nothing). **Spit**: rears up, lobs 2 sludge globs, one where you stand and one just past you. | crawls faster, spits 3 globs, lays 2 at a time, up to 4 alive |
| **BULWARK** `bulwark.tscn` | Power Plant | 28 | the purple robot from the reference branch | **Leap** at you. **Spread**: a fan of 3 shots. **Slam**: rises, drops on you, sends a shockwave along the floor both ways. Each has a tell. | 5-shot spread, shorter waits |

**How hard they are.** Each suite has a test bot that aims perfectly but only
dodges by keeping its distance and hopping. The numbers, out of 28 health:

| Boss | Time to beat | Health lost |
| --- | --- | --- |
| Hive Guard | 25–30 s | 12 |
| Weathervane | 16–18 s | 10–14 |
| Railrunner | 23 s | 22 |
| Broodmother | 14–16 s | 9–17 |
| Bulwark | 25–30 s | 22 |

That's a starting point for playtesting, not a final balance. The knobs are on
each boss scene: `max_health`, `hit_guard`, and the wait and tell times.
Weathervane and Broodmother are the quickest kills; `max_health` 26–28 would
bring them closer to the others.

### The parts

| File | What it is |
| --- | --- |
| `src/bosses/boss.gd` | `Boss`, the base: drop-in intro, bar fill, the fight, the hit flash, the death sequence, reset. A new boss extends it and fills in `_fight(delta)`. |
| `src/bosses/boss_arena.gd` | `BossArena`: runs one fight. Starts it when the hero is inside, holds them during the intro, swaps the music, opens the way on, and calls the fight off on a death. |
| `src/level/shutter_door.gd` | `ShutterDoor`: a one-way boss shutter. `locked` keeps it shut from both sides. |
| `src/fx/death_burst.gd` | The rings of orbs. |
| `src/bosses/weathervane*`, `railrunner*`, `broodmother*` | the three path bosses and their shots, strikes, sparks, larvae and globs |

To add a boss fight to a stage: put a `BossArena` at the top-left of a
one-screen room, with the boss as a child. Optional children: `EntryDoor` (a
ShutterDoor in the room's first tile column), `ExitDoor` (kept locked until
the win, for a mid-boss room you walk on from) and `Exit` (a StageGoal kept hidden
until the win). Every prototype stage uses `EntryDoor` and `Exit`. A boss isn't
put back by the EnemyRespawner; the arena owns it.

Some things a new boss has to know:

- A boss is the arena's child, so `home` is in the arena's coordinates, not the
  level's.
- Tint a boss's sprite with `self_modulate`, not `modulate`: the hit flash resets
  `modulate` to white.
- The base class doesn't clear a boss's shots on a reset. Each boss keeps track
  of what it fired and frees it in `_on_reset()` and on death.

Boss music is `assets/audio/music/boss.wav`, and the door, bar-fill, explosion
and victory sounds are in `assets/audio/sfx/`. All of them came over from the
`reference/full-framework` branch. So did `assets/audio/music/stage.wav`, which
the three second stages share. Only one of them is played in a run.

## Tests

| Suite | Covers |
| --- | --- |
| `test_foundry` | the Foundry played piece by piece with real input: every jump, the tunnel, both hook pits, the ledge, the ladder, the cracked wall, the boss door |
| `test_hive_guard` | the Foundry's fight: the intro and hold, the bar, stings and dives, staying in the room, getting back to its post after a dive, the slide cap, the hit flash, enraging, the win revealing the exit |
| `test_rooftops` | the Rooftops with real input (each gap, the fatal fall, hooks, balcony, ladder, fire escape, lift, water tower, every civilian and cache), then Weathervane: each attack after its tell, aimed bolts, strike warning time, enraging and the double strike, a death resetting the fight and clearing its fire, a balance bot, the exit |
| `test_transit` | Midnight Transit with real input (fare gates, the ladder jump to the catwalk, the gate and its switch, the cart ride, Lou's clock, the rail killing you), then Railrunner: both attacks, the hook and a jump each dodging a charge, the plough, enraging, a death clearing its sparks, a balance bot, the exit |
| `test_undercity` | the Undercity with real input (the pits, Bram's island, the drop, the cracked wall and R, the crawlway, the platforms and Sola's clock, Ivo's detour), then Broodmother: where the globs land, the brood capped and cleared, enraging, a death resetting the fight, a balance bot, the exit |
| `test_power_plant` | the platform ride, the shaft (Nell's ledge, the far ledge, the straight drop), the breaker and its gate, the hooks over the spikes, the corridor shutter |
| `test_bosses` | Bulwark: one boss in the stage, the shutters, leaps and slams, staying in the room, the slide cap, the hit flash, a death calling the fight off and walking back in restarting it, enraging, the win and the exit |
| `smoke_prototype` | plays the prototype from the title through to an ending and back, once down each branch |

The stage suites share `tools/tests/route_test.gd`, which clears the enemies and
runs each obstacle as a separate segment. If a stage is regenerated and something
stops being reachable, it says which. One thing to know when writing one: the
harness's `place()` sends the hero's `respawned` signal, which calls a boss fight
off, so a test that moves the hero mid-fight sets the position directly instead.
