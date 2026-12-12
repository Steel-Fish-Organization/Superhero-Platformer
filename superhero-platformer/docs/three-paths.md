# Three Paths

How many people you get out of a stage decides where you go next: hero, neutral
or dark, worked out at the exit, Shadow the Hedgehog style.

**Status:** M1 to M4 are built — the outcome rule, the exit, the objectives
panel, the stage graph, the router, per-path populations and the endings. The two jobs that
blocked content (the upgrade/cache split and the level contract) are done too.
The prototype's five stages, each with a boss, are built too ([levels.md](levels.md)).
What's left is content for the full game; [§11](#11-everything-still-to-do)
lists every stage and system still outstanding. The Mega Man-style loop around
all this — lives, drops, weapon energy, pause — is in
[gameplay-loop.md](gameplay-loop.md). Things to revisit and the prototype checklist
are in [todo.md](todo.md).

**Decided (Nov 2026):** hero stays strict (`saved == total`); a run stays at the
reduced four stages; the prototype gets a short neutral stage of its own;
weapons follow the Darkwing Duck model (main gun + one special from canisters,
see [gameplay-loop.md](gameplay-loop.md)); the last stage decides the ending (§8, M4).

This file is the canonical copy. There's a formatted version at
<https://claude.ai/artifact/GYPDRgz3g2tnVYUiH7xNNa> that will drift; trust this one.

---

## 1. The rule

Every civilian ends a stage in one of three states: **saved** (you reached them
and got them out), **died**, or **untouched** — alive, but you never helped them.
The outcome is read when you touch the stage exit.

| Path | Rule | What it feels like |
| --- | --- | --- |
| **Hero** | `saved == total` | Everyone out alive. The slowest route, and the one the alert level punishes. |
| **Dark** | `died >= total / 2` | Half the stage or more died while you were busy with something else. |
| **Neutral** | anything else | You went through. People you never met are still alive. |

Neutral is the default rather than something you aim at. Clearing a stage fast
*is* the neutral route: a danger clock only starts when that civilian comes on
screen, so a player who never slows down leaves a stage full of living strangers.

Worked through the greybox, which has three civilians:

| Run | Saved | Died | Outcome |
| --- | --- | --- | --- |
| Dex, Ada and Juno all out | 3 | 0 | Hero |
| Straight to the exit, nobody seen | 0 | 0 | Neutral |
| Ada saved, Juno's clock ran out | 1 | 1 | Neutral |
| Fought through Room E, Juno and Dex died | 1 | 2 | Dark |

Three civilians makes every single person a third of the outcome. Five or six per
stage gives the thresholds room to breathe.

## 2. Dark, without letting the player shoot civilians

Civilians take no damage from the hero, ever. There is no button that kills a
bystander, and a stray shot in a crowded room is not a punishment. Dark is
something you let happen, not something you aim at.

The collateral case still works, because everything *except* the hero can kill
them:

| Cause | Reads to the player as |
| --- | --- |
| A danger clock runs out | "I didn't get there in time." |
| Enemy fire and enemy explosions | "I fought next to them and they were hit." |
| Stage hazards: crushers, fire, flooding | "I left them in that room." |

The second line is the collateral case: the player who chases the villain through
a room full of people, with enemies firing at a moving target, loses them. No new
weapon behaviour is needed — enemies already fire at the hero, and their shots
already miss.

> **Decision to confirm.** This reads "civilians can't be harmed by you" as
> immune to *the hero's* attacks, not invulnerable in general. If the team wants
> them untouchable in combat entirely, dark comes down to clocks alone and the
> collateral reading goes away.

## 3. What the player sees

A branch nobody can see is a lottery. The HUD gets a third block listing all
three outcomes at once, with the one you're currently on track for marked:

```
                                        SAVED 2/3
                                        LOST  1
                                        G _ _ _ _ _ _
                                        [#][#][ ] ALERT

                                        THIS RUN
                                        | HERO     3/3      (greyed out)
                                        | NEUTRAL  <--
                                        | DARK     2 DIE
```

When an outcome becomes impossible — the first death kills the hero route — its
line greys out immediately. Knowing you've lost the hero path mid-stage is
information, and it's the moment a player decides whether to go back for the last
person or write the run off.

## 4. Two systems, not one

Rescues and upgrades are doing two different jobs, and they should be two systems
that share nothing but the `Upgrade` resource format.

| | **Upgrade caches** | **Civilians** |
| --- | --- | --- |
| Job | reward exploration | express morality |
| How | touch to collect, hidden off the critical path | interact to free, danger clock, counted |
| Gives | an ability, a stat, or a letter | nothing mechanical — the branch *is* the reward |
| Feels like | Mega Man's heart tanks | the point of the game |
| Scene | `src/items/upgrade_cache.tscn` (**built**) | `src/rescue/civilian.tscn` |

**Done.** `Civilian` has no `upgrade` or `letter` any more, and the tracker's
clean-sweep reward is gone too — it made the hero path the strong build, which
is exactly what this section argues against. A cache holds an upgrade, a letter,
or both; once everything in it is yours it doesn't appear again. The greybox's
six caches sit where the old rewards were earned, each a jump from a hook or a
pillar top. Upgrade blurbs no longer credit the civilians.

**Named survivors still matter — they just pay in story, not power.** Ada can
still be the engineer you remember; she unlocks a scene, a line of dialogue on
the stage select, an ending flag. The moment she hands over a damage upgrade,
the hero path becomes the optimal path and the moral choice stops being a choice.

### How many upgrades does that actually need?

Upgrade count is now independent of level count, because caches are placed where
you want them rather than one per rescued person. A whole-game budget:

| | Count | Notes |
| --- | --- | --- |
| Abilities | 4 | air dash, double jump, hook boost (all built), plus one more — wall cling is the obvious gap |
| Stat upgrades | 4–6 | health ×2, charge rate, i-frames, maybe weapon energy |
| Letters | 8 | G-U-A-R-D-I-A-N, together unlocking one reward |
| **Total hidden things** | **16–18** | across ~22 stages |

Not dozens. Most stages hold one cache, one letter, or nothing at all.

**The placement rule that matters:** because a run only sees part of the tree,
each *path* needs a comparable share of the caches. If the hero branch holds
every ability, the dark branch is strictly weaker and nobody picks it twice.
Count caches per branch, not per game.

## 5. The stage graph

Each stage names three successors. Three branches from every stage with no
convergence is impossible — the tree needs `(3^depth - 1) / 2` stages:

| Depth | Stages, no convergence |
| --- | --- |
| 2 | 4 |
| 3 | 13 |
| 4 | 40 |
| 5 | 121 |

So paths converge: **branch, branch, rejoin**. One act is eight stages:

```
                     [ ROOFTOPS ]  -->  [ SKY SPIRE ]
                    / hero                          \
 [ FOUNDRY ] ------>  [ TRANSIT ]  -->  [ CHANNEL ] --->  [ CITADEL ]
   opening          \ neutral                          /    everyone
                     [ UNDERCITY ] --> [ CANYON ]     /      arrives
                      dark
```

- 1 act: 8 stages
- 2 acts: 15 (the hub becomes the next act's opening)
- 3 acts: **22**

Which lands on the 20–25 you estimated. A run through three acts plays about 12
of those 22, so a player sees roughly half the game per run, and replaying is
how the rest shows up. That's the structure working, not a waste — but it means
the opening act is seen by everyone and deserves the most polish.

**Reuse cuts the real cost.** A tier-2 stage can be a *variant* of its tier-1
geometry rather than a new level: same rooms, different population and a
different route through them. That makes an act cost about 6.5 levels of work
instead of 8, so three acts is roughly 18 levels of work for 22 slots.

The graph is data, not code: one resource listing each stage and its three
successors, so the shape changes without touching a script.

## 6. The same stage, two runs

Paths also change how a stage is populated, which is what keeps the level count
sane. One scene, three populations, chosen by the path you arrived on — node
groups in the level enabled on load.

| Arriving on | Civilians | Enemies | Alert |
| --- | --- | --- | --- |
| Hero | more, further off the critical path | standard | starts at 0 |
| Neutral | standard | standard | starts at 0 |
| Dark | fewer, in worse places | denser, more turrets and crossfire | starts at 1 |

A dark run should feel like a city that has stopped expecting help. That reads
through enemy density and who's left standing around, not through a palette swap.

## 7. What gets remembered

`GameState` already saves per-stage records, letters and upgrades to
`user://progress.json`. Branching adds two fields: each stage's outcome, and the
order they happened in — `["H", "N", "N", "D"]` — which is what the ending reads.

> **A rule that has to change.** Today a replay can only improve a stage's
> record, so going back for someone you missed is never a risk. With branching,
> the *latest* run has to decide the branch, or a player who first cleared a
> stage as hero could never choose the dark route afterwards. Split the two: the
> most recent outcome drives the path, a lifetime best stays for stats and for
> letters already collected.

## 8. Build order

The shape of the work is: prove the loop in one level, prove the routing with
empty levels, then make content. Content is the long pole, and it can't start
until levels are interchangeable.

### M1 — One stage, three outcomes — **done**

No new levels, no routing. The greybox has an exit, and reaching it reports
hero, neutral or dark.

- `StageGoal`: an exit area that ends the run
- Outcome worked out from the tracker's counts
- Objectives panel on the HUD, impossible routes greyed out
- Civilians killable by enemy fire and hazards, not by the hero
- A test suite per outcome

### M2 — The graph, with stubs — **done**

Routing proven before any content exists.

- `src/core/stage_graph.tres`: stage id -> {hero, neutral, dark} successor, display name
- `SceneRouter` lifted from the `reference/full-framework` branch (fades and scene swapping)
- Outcome and path history saved and reloaded
- Seven stub levels, generated by `tools/gen_stubs.gd`
- `tools/tests/test_graph.gd` walks the graph; `tools/tests/smoke_route.gd` walks
  it for real, loading each scene

### M3 — Populations — **done**

One stage, three ways to play it, chosen by the path you walked in on.

- `src/level/population.gd`: a group of nodes that only exists on some arriving
  paths. It culls in `_enter_tree`, before its children ever enter the tree, so
  they never join the `civilians` or `enemies` groups and never reach the
  tracker's count
- `GameState.arrived_as`: the outcome that brought you here, saved with the rest
- The greybox varies: a hero arrival finds Wen in the gallery, a dark arrival
  finds Juno already gone and four more enemies in the way
- `Alert.dark_start_level`: a dark arrival opens at alert 1
- Dev keys F6 / F7 / F8 replay the current stage as a hero / neutral / dark arrival
- `tools/tests/test_populations.gd`

### M4 — Endings — **done**

Two endings, hero and dark, picked by `GameState.ending_code()`. **The last stage
decides.** A neutral finish settles nothing, so it keeps the path you came in on:

| Last stage | Ending |
| --- | --- |
| Hero | Hero, even after a dark stage |
| Dark | Dark, even after a hero stage |
| Neutral | whichever path you came in on |
| Neutral every time | Dark: you could have helped each time, and walked past |

The rule works for a run of any length. The stage graph names its ending cutscene,
so the prototype and the full game can have different ones. More than two endings
means a richer `ending_code()`, and is still open (§9).

**The prototype's route** is `src/core/prototype_graph.tres`, three stages per
run: Foundry District, then Rooftops (hero), Midnight Transit (neutral) or
Undercity (dark) depending on how the Foundry went, then the Power Plant, which
all three lead to, then the ending. Each stage ends in a boss fight. Who's at the
Power Plant also depends on how you arrived (§6, and [levels.md](levels.md)). The
full game's graph is in `stage_graph.tres`; its first branch uses the same three
stages. `GRAPH_PATH` in `src/autoload/game_state.gd` picks which one is played.

### How levels plug together

Every level is interchangeable, because the router has to be able to load any of
them the same way. The contract:

**Built** — `src/level/level.gd`. Every level now follows it.

| Every level scene has | Why |
| --- | --- |
| a `Level` root script (`src/level/level.gd`) | spawns the hero, camera, HUD and pause menu; owns lives and the reset on death |
| a `PlayerSpawn` marker | where the Level puts the hero; the scene doesn't own them |
| one or more `StageGoal` exits | ends the stage and reports the outcome |
| a `RescueTracker` and `Alert` (optional) | the Level makes default ones if they're missing, and sets the tracker's `stage_id` |
| `Pop_Hero` / `Pop_Dark` / … groups (optional) | per-path population, M3 onward |

`stage_id` defaults to the scene's file name, and the Level has an optional
`music` stream. A level that really needs a hand-placed camera or tracker can
still have one — the Level uses whatever is already there.

Levels never reference each other. A level knows its own `stage_id` and nothing
about what comes next — the graph owns that. This is what lets the team build
levels in parallel, and what lets the graph be rearranged without touching them.

The level editor builds to this contract, and its **Stage** panel edits the
graph for you: where the stage sits, which outcomes lead in, where each of its
own leads, its outro, then Export & add to route, and Play in run to try it
between its neighbours. `tools/tests/test_stages.gd` checks every stage on both
graphs keeps the contract. See [level-editor.md](level-editor.md#putting-a-level-in-the-game).

## 9. Still open

- **How many civilians per stage?** Three prototypes fine; five or six is better
  for thresholds.
- **Do untouched civilians sit right with you?** Running past everyone for a
  clean neutral is the design working as written. It should feel like
  indifference, not a loophole.
- **Do enemies ever target civilians deliberately?** Cheap to add, and it turns
  dark from neglect into something the villain does while you watch.
- **Does the dark path need a mechanical reason to exist?** Right now it's the
  fast route. Fast is a real reason, but it may not be enough.
- **How many endings?** Three is the honest minimum; Shadow shipped ten.
- **Is progress per-run or permanent?** Letters and upgrades carrying across runs
  makes replaying the tree feel like progress rather than a reset.

## 10. Where this is up to

### Built in M1

| Piece | Where |
| --- | --- |
| Hero / neutral / dark rule | `src/rescue/rescue_tracker.gd` — `outcome()`, `outcome_code()`, `hero_possible()`, `dark_possible()`, `neutral_possible()`, `deaths_for_dark()` |
| The exit | `src/level/stage_goal.gd` + `.tscn`, in the greybox at the far end of Room E |
| Objectives panel | `src/ui/hud.gd` — `_draw_objectives()`, with the cleared banner in `_draw_result()` |
| Civilians harmable by enemies only | physics layer 9 `civilian`; `src/rescue/civilian_hitbox.gd`; masks in `projectile.gd` and `blast.gd` |
| Civilian health and death cause | `src/rescue/civilian.gd` — 6 HP, `Cause.CLOCK` / `Cause.CAUGHT_IN_FIRE` |
| Outcome saved | `src/autoload/game_state.gd` — `record_outcome()`, `outcome_of()`, `outcome_sinks path_history` |
| Tests | `tools/tests/test_outcomes.gd`, 30 checks |

Numbers worth tuning by feel, all exported: `dark_share` (0.5) on the tracker,
`max_health` (6) and `danger_time` on each civilian, `hold_player` on the goal.

### Deliberately not done in M1

- **Hazards.** Civilians can be killed by enemy fire; there are no spikes or
  crushers in the greybox to kill them with yet.
- **A result screen.** Reaching the exit freezes the hero and shows a banner.
  There's nowhere to go next until M2.
- **Enemies aiming at civilians.** Still an open question in §9.

### Built in M2

| Piece | Where |
| --- | --- |
| The graph | `src/core/stage_graph.gd` + `stage_graph.tres` — eight stages, each naming three successors |
| Scene changes | `src/autoload/scene_router.gd` + `.tscn`, autoloaded as `SceneRouter` |
| The goal travels | `src/level/stage_goal.gd` — looks up `next_stage_id`, holds the result on screen for `result_time`, then routes |
| Seven stub levels | `levels/rooftops|transit|undercity|sky_spire|deep_channel|scrap_canyon|citadel.tscn`, from `tools/gen_stubs.gd` |
| Tests | `test_graph.gd` (26 checks, no scene changes) and `smoke_route.gd` (walks a real run) |

The graph as it stands: the greybox branches to rooftops / transit / undercity,
those branch again, and everything converges on the citadel. A run is four
stages. Rearranging it means editing one `.tres`.

### Deliberately not done in M2

- **The `Level` root script and `PlayerSpawn` from §8.** The stubs copy the
  greybox instead: each level embeds its own Player, camera and HUD. That works
  with `change_scene_to_file` and kept M2 small, but it means every level repeats
  that wiring. Worth doing properly before there are twenty of them.
- **Entering a stage knowing which path you came in on.** `GameState.path_history`
  has it; nothing reads it yet. M3 needs it.
- **A result screen.** The outcome shows as a HUD banner for two seconds, then
  the next stage loads.

### Built in M3

| Piece | Where |
| --- | --- |
| Per-path populations | `src/level/population.gd`, groups named `Pop_Hero` / `Pop_HeroNeutral` / `Pop_Dark` |
| The arriving path | `GameState.arrived_as`, set when the previous stage was counted, saved with the run |
| Varied greybox | `tools/gen_level.gd` — `_populations()` |
| Varied stubs | `tools/gen_stubs.gd` — a hero arrival adds a witness, a dark one adds two walkers |
| Alert head start | `src/rescue/alert.gd` — `dark_start_level` |
| Dev keys | F6 / F7 / F8 reload the stage as a hero / neutral / dark arrival |
| Tests | `tools/tests/test_populations.gd` |

The greybox, counted three ways:

| Arriving on | Civilians | Enemies | Alert |
| --- | --- | --- | --- |
| nothing (played on its own) | 3 | 10 | 0 |
| Hero | 4 (Wen is in the gallery) | 10 | 0 |
| Neutral | 3 | 10 | 0 |
| Dark | 2 (Juno's clock ran out before you got here) | 14 | 1 |

## 11. Everything still to do

### Milestones

| | What | Blocked on |
| --- | --- | --- |
| **M5** | Content: turning 7 stubs into real stages | nothing — can be built now |

### Two jobs before real content

Both **done**. The upgrade/cache split is in §4, the level contract in §8.
Every level (the greybox, the hook greybox, the workshop and all seven stubs)
was migrated, and `tools/gen_level.gd`, `gen_stubs.gd` and `gen_workshop.gd`
now generate the new layout. `levels/greyboxHooks.tscn` got the contract but no
caches: its tiles are mid-rebuild, so caches are left for whoever's rebuilding it.

### Stages

All eight exist and route correctly. The greybox and the three tier-1 stages have
content; the tier-1 stages are shared with the prototype. The prototype's own
`foundry` and `power_plant` are outside this table; see [levels.md](levels.md).

| Stage | Act | Reached by | State |
| --- | --- | --- | --- |
| `greybox` (Foundry District) | opening | start of the run | real content, no boss |
| `rooftops` | 1 | hero | **real**, with a boss ([levels.md](levels.md)) |
| `transit` (Midnight Transit) | 1 | neutral | **real**, with a boss |
| `undercity` | 1 | dark | **real**, with a boss |
| `sky_spire` (Sky Refinery) | 2 | hero-ish routes | stub |
| `deep_channel` | 2 | mixed routes | stub |
| `scrap_canyon` | 2 | darker routes | stub |
| `citadel` (Citadel Core) | hub | everyone | stub, and the run ends there |

Three acts of this shape is ~22 stages (§5). Acts 2 and 3 aren't in the graph
yet: the citadel currently ends the run, and becomes the next act's opening when
there is one.

### Systems not built at all

Ordered roughly by how much the design above depends on them.

| System | Why it matters | Notes |
| --- | --- | --- |
| **Bosses** | **built** — one per prototype stage, five in all; the alert level speeds them up | `src/bosses/`, [levels.md](levels.md) |
| **Upgrade caches** | **built** — §4 | `src/items/upgrade_cache.tscn` |
| **Hazards** | **built** — spikes, fire and electric, optionally on a cycle; they kill civilians too (`Cause.HAZARD`) | `src/level/hazard.tscn` |
| **Endings** | **built** — M4; the two scripts are first drafts | `src/cutscenes/ending.tscn` |
| **Menus, pause, game over** | **built** — [gameplay-loop.md](gameplay-loop.md) | |
| **Comic outros** | **built** — see below | `src/cutscenes/`, one script per outcome |
| **Save slots** | one save file today, no file select | reference has `save_system.gd` with three slots |
| **Lives and continues** | **built** — [gameplay-loop.md](gameplay-loop.md) | |
| **Stage select** | branching may not want one at all — the graph decides where you go | decide before building |
| **Enemies targeting civilians** | would turn dark from neglect into something the villain does | open question in §9 |
| **A result screen** | the outcome is a HUD banner for two seconds | |
| **Music** | `Level.music` plays a looped track; no stage has one assigned yet | four tracks in the audio pack |

### Added since this plan was written

**Stage outros** (`src/cutscenes/`, by HipolitoThe3rd). A comic page that plays
between stages, with a separate script for hero, neutral and dark — so the
outcome is now *told* as well as counted. `StageGoal.outro` points at one;
`SceneRouter.play_cutscene()` plays it and goes on to the next stage when it
ends. The greybox has one: the citizen thanks you on a hero run and asks where
you were on a dark one.

That answers two things this document listed as missing. The "result screen" is
now a comic page rather than a HUD banner, and **M4's endings have their
renderer already** — an ending is a cutscene the run's history picks instead of
one the outcome picks.

Worth knowing: the player's `preview_outcome` export means each script can be
checked with F6 without playing a stage to reach it.

**Animation** (same author): a `duck` animation for crouching, and a
`jump-to-fall` transition that plays before `fall`. Dashing still borrows the
slide frame.

Those arrived with a bug worth remembering: `anim_spr.animation = "x"` picks an
animation **without starting playback**, and only walking and running called
`play()`. So the sprite animated only while you were moving — ducking from a
standstill froze on frame 0, idle never moved, and a standing jump never reached
its fall animation. Every state now goes through `_animate()` (looping) or
`_animate_once()` (duck and the jump-to-fall hand-off), and
`tools/tests/test_animation.gd` checks that each one plays.

**Design change, not recorded anywhere else:** every civilian in the greybox now
has a 5-second danger clock, where before only Juno had one (14 seconds). That
makes the hero path markedly harder and dark much easier to fall into, and it's
worth a playtest pass to confirm it's the intended balance.

### Known rough edges

- Nothing shows which path you arrived on while you play it — you can only tell
  from who's there.
- `src/cutscenes/sample_stage_outro.tscn` looks like a scratch copy of the
  greybox outro; worth deleting or marking as the template.
