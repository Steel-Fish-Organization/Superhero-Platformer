# The prototype's stages and bosses

The prototype is two stages long: **Foundry District**, then **Power Plant**,
which ends in the boss fight. Whichever way the Foundry goes (hero, neutral or
dark), the run goes on to the Power Plant, and the Power Plant decides the
ending. How you arrive changes who's there, not which stage it is (see
[Who's there depends on how you arrived](#whos-there-depends-on-how-you-arrived)).

Both stages are short and simple on purpose: each one exists to show the
mechanics off, not to be a finished level. They're built by scripts, since
tile data can't be hand-written in a scene:

```bash
godot --headless --path . --script tools/gen_foundry.gd       # levels/foundry.tscn
godot --headless --path . --script tools/gen_power_plant.gd   # levels/power_plant.tscn
```

Both overwrite their scene. Once someone edits a stage in the Godot editor,
stop running its generator, or those edits are lost. Shared helpers are in
`tools/level_builder.gd`.

`levels/greybox.tscn` is still the test level most suites run on. It's on the
full game's route (`stage_graph.tres`), but no longer on the prototype's.

## Numbers the levels are built around

| | |
| --- | --- |
| Screen | 54 × 30 tiles, 8 px each |
| Standing jump | about 8 tiles up |
| Walking jump | about 9–10 tiles across |
| Running jump (Shift) | about 19 tiles across |
| Slide | gets through a 2-tile-high gap |
| Hook to hook | **10 tiles apart** with jump held; 5–8 with a quick tap |

The hook spacing was measured, not guessed. A held jump from one hook catches
the next one at 10–11 tiles. A tapped jump catches one at 5–8. Holding is what
players do by default, so both stages space hooks 10 apart.

## Stage 1: Foundry District

`levels/foundry.tscn`, five screens. A teaching stage in the mould of Mega Man
X's intro stage and Super Mario Bros. 1-1: each new thing appears first where it
can't hurt you, then once more with a threat. A faint sign on the wall names each
one the first time.

```
            col 2                    col 3
  row 0     [ C  top of the ladder  ..  spikes, exit ]
  row 1     [ A  start  ..  2 screens ][ B ladder ]
```

| Where | What it shows |
| --- | --- |
| A, screen 1 | **Rescue** Milo, who's in no danger. **Shoot** a walker. A step, then a 4-tile pit for a walking jump. A pillar with a hopper on it. |
| A, screen 2 | The **slide** tunnel (two tiles high). A pit with two **hooks** over it. The letter G sits above the second hook: hang from it, then jump straight up. Then a checkpoint and a drone. |
| B | **Hang from ledges.** Pia is on a ledge too high to jump onto, so you jump into its underside, hang, and climb up (or step up from the lower ledge). A turret guards the **ladder**. |
| C, left | Off the ladder, look back: a **cracked wall** with the Bomb canister and the Armor Lining upgrade behind it. A charged shot opens it. |
| C, right | **Spikes** in a sunken pit, with one hook over it and the Charge Coil above that. Then a checkpoint, a walker and a flyer. Tess is on a 12-second clock. Then the exit. |

Three people to save: Milo, Pia and Tess. The Foundry's outro is the existing
comic page, `greybox_outro.tscn`.

## Stage 2: Power Plant

`levels/power_plant.tscn`, eight screens. The Mega Man stage formula: an
entrance, a drop, a mid-boss in a room of its own, one more trick, a checkpoint
in the boss corridor, then two shutters and the boss. The model is Wood Man's
stage in Mega Man 2, which puts its guard dog in a room halfway through.

```
  cols   0 .. 1        2         3          4          5         6
  row 0  [ A entrance ][ B drop ]
  row 1                [ shaft  ][ C mid-  ][ D hooks ][ E      ][ F boss ]
                                   boss       spikes    corridor
```

| Where | What happens |
| --- | --- |
| A | Walk in. A **moving platform** carries you over a pit: its ends tuck over the ground, so there's never a gap to step into. The Second Wind cache is a jump up from its far end. Gus and the **Ricochet** canister are on a raised ledge. |
| B | A **drop shaft**, two screens tall. Nell is in a nook under the ledge you walked out on. Fall straight down and you miss her; steer left as you drop and you land beside her. A running jump off the top reaches a far ledge with the Grapple Gloves. A checkpoint waits at the bottom. |
| C | **HIVE GUARD**, the mid-boss. The shutter drops behind you, and the far one opens once it's beaten. |
| D | A checkpoint, then two hooks over 20 tiles of spikes, too far for any jump. Kit is at the far end, on a clock. |
| E | The **boss corridor**: a shutter in, a checkpoint, and a large health and weapon energy capsule. |
| F | **BULWARK.** Beat it and the exit appears. |

### Who's there depends on how you arrived

| Arriving from the Foundry as | Civilians | Also |
| --- | --- | --- |
| Hero | Gus, Nell, Kit, and **Wren** on a ledge past the spikes | |
| Neutral | Gus, Nell, Kit | |
| Dark | Gus, Nell (Kit's already gone) | 2 more walkers, a turret in D, alert starts at 1 |

The alert level also speeds up both bosses (below), so a hero who spent their
time saving people meets them at their quickest.

## Boss fights

A fight runs the way Mega Man's do:

1. Walk into the room and the shutter drops behind you.
2. The music cuts, and the boss falls in while its health bar fills a unit at a
   time. You're held still for this.
3. You fight. Die partway through and the fight is called off: the boss goes
   back to waiting, and walking back in starts it over from the top.
4. Beat it and it explodes, then bursts into rings of orbs. A mid-boss unlocks
   the room's far door; the stage boss reveals the exit to the stage.

Each boss flashes for 0.4 s after a hit and ignores further hits while flashing,
as Mega Man bosses do. Holding fire doesn't work, and a charged shot is worth the
wait. A slide does at most 2 damage to a boss. The boss's bar sits beside yours
on the HUD, and the hero/neutral/dark panel hides during the fight: there's
nobody to save in a boss room, and the panel would cover the boss.

| | HIVE GUARD (mid-boss) | BULWARK (boss) |
| --- | --- | --- |
| Scene | `src/bosses/hive_guard.tscn` | `src/bosses/bulwark.tscn` |
| Health | 20 | 28 |
| Look | an outsized wasp bot, from the flyer's sprite sheet | the purple robot from the reference branch |
| Attacks | **Sting**: stops, flares, fires a fan of 3 stingers. **Dive**: rears back, dives at where you stood, climbs back. Every third attack is a dive. | **Leap** at you. **Spread**: a fan of 3 shots. **Slam**: rises, drops on you, sends a shockwave along the floor both ways. Each has a tell. |
| Enraged (below 40%) | 5 stingers, faster dives, shorter patrols | 5-shot spread, shorter waits |

**How hard they are.** A test bot that aims perfectly but only dodges by keeping
its distance and hopping beat each boss in 25–30 seconds. It lost 12 of 28 health
to Hive Guard and 22 of 28 to Bulwark. That's a starting point for playtesting,
not a final balance. The knobs are on each boss scene: `max_health`, `hit_guard`,
and the wait and tell times.

### The parts

| File | What it is |
| --- | --- |
| `src/bosses/boss.gd` | `Boss`, the base: drop-in intro, bar fill, the fight, the hit flash, the death sequence, reset. A new boss extends it and fills in `_fight(delta)`. |
| `src/bosses/boss_arena.gd` | `BossArena`: runs one fight. Starts it when the hero is inside, holds them during the intro, swaps the music, opens the way on, and calls the fight off on a death. |
| `src/level/shutter_door.gd` | `ShutterDoor`: a one-way boss shutter. `locked` keeps it shut from both sides. |
| `src/fx/death_burst.gd` | The rings of orbs. |

To add a boss fight to a stage: put a `BossArena` at the top-left of a
one-screen room, with the boss as a child. Optional children: `EntryDoor` (a
ShutterDoor in the room's first two tile columns), `ExitDoor` (kept locked until
the win) and `Exit` (a StageGoal kept hidden until the win). `tools/
gen_power_plant.gd` has both kinds. A boss isn't put back by the EnemyRespawner;
the arena owns it.

Boss music is `assets/audio/music/boss.wav`, and the door, bar-fill, explosion
and victory sounds are in `assets/audio/sfx/`. All of them came over from the
`reference/full-framework` branch.

## Tests

| Suite | Covers |
| --- | --- |
| `test_foundry` | the Foundry played piece by piece with real input: every jump, the tunnel, both hook pits, the ledge, the ladder, the cracked wall, the exit |
| `test_power_plant` | the platform ride, the shaft (Nell's ledge, the far ledge, the straight drop), the shutters, the hooks over the spikes |
| `test_bosses` | both fights: the intro and hold, the bar, attacks seen, staying in the room, damage and the slide cap, the hit flash, enraging, the win, the reset on a death |

The two stage suites share `tools/tests/route_test.gd`, which clears the enemies
and runs each obstacle as a separate segment. If a stage is regenerated and
something stops being reachable, it says which.
