# Gameplay Loop

The NES Capcom loop around each stage: the title screen, lives, drops, weapon
energy, energy tanks, the pause screen, and enemies that come back. The morality
system that decides *where you go next* is in [three-paths.md](three-paths.md).

Everything here is covered by `tools/tests/test_loop.gd` and `test_shell.gd`.
The prototype's two stages and its boss fights are in [levels.md](levels.md).

## Title to ending

```
title -> stage 1 -> outro -> stage 2 -> ending -> ending card -> title
```

The title screen (`src/ui/title_screen.tscn`) is what the game boots to.

- **CONTINUE**, only when a run is under way: the stage after the last one you
  finished, from its start, with 3 lives. If you'd finished them all, the ending.
- **NEW GAME** starts a run at the first stage. It asks twice if that would end a
  run. Upgrades, letters and tanks belong to the save, so they carry over.
- **QUIT GAME**

The ending is a cutscene (`src/cutscenes/ending.tscn`) with a hero and a dark
script. Which one plays is worked out by `GameState.ending_code()`; the rule is in
[three-paths.md §8](three-paths.md#m4--endings--done). The card after it
(`src/ui/ending_card.tscn`) shows the route taken, and closes the run. The title
screen then counts the endings seen.

The title, game over and the ending card share `src/ui/menu_screen.gd`, which
handles keys, gamepad and mouse. A new menu only fills in `options` and
`_on_chosen()`.

## Lives and game over

| | |
| --- | --- |
| Stock | `GameState.START_LIVES` (3), capped at `MAX_LIVES` (9). Not saved: a new session or a continue starts back at 3. |
| Dying | Health to zero, a pit, or spikes. Spends a life; you reappear at the last checkpoint with full health, and **every enemy in the stage resets**. Your special and its ammo stay as they were. |
| Out of lives | `src/ui/game_over.tscn`. **CONTINUE** replays the stage from its start with 3 lives. **RESTART RUN** calls `GameState.start_new_run()` and goes back to the first stage, without a special. **TITLE SCREEN** keeps the run, to continue from there. **QUIT GAME** saves and closes. |
| Kept either way | Upgrades, letters, energy tanks, each stage's best rescue record. |

The Level decides what a death costs (`Level.on_player_died`). A scene without a
Level, like a bare test rig, just respawns.

Rescued and lost civilians stay that way when you lose a life: dying can't undo
a death on the clock. Only a CONTINUE, which restarts the stage, resets them.

## Enemies come back

`src/level/enemy_respawner.gd`, made by the Level. Every enemy placed in the
stage is noted at load: scene, position and inspector values. A killed enemy
returns once its starting point has scrolled off screen and back on — never in
front of you. Losing a life puts every enemy back at its post.

## Drops and pickups

`src/items/pickup.tscn`, one scene with a `kind`:

| Kind | Effect | Drop weight |
| --- | --- | --- |
| Health, small / large | +2 / +10 health | 40 / 12 |
| Weapon energy, small / large | +2 / +10 ammo for your special, whichever gun is out | 30 / 12 |
| 1-up | +1 life | 3 |
| Energy tank | +1 tank (max 4, saved) | placed only |
| Special canister (`SPECIAL`) | a special weapon and `special_ammo` ammo — see below | placed only |

Each enemy has a `drop_chance` (default 0.3). Drops fall to the floor and vanish
after 5 seconds, blinking for the last 1.5. Placed pickups stay until taken.
The weights live in `Pickup.DROP_WEIGHTS`.

## Weapons: the Darkwing Duck model

The hero always has the **main gun** (the Pulse Gun, with its charge shot),
which never runs out. On top of it they carry **at most one special weapon**,
picked up from canisters placed in stages. Q switches between the two.

| Picking up a canister when you hold… | Result |
| --- | --- |
| nothing | you get that special with `special_ammo` ammo, and it's equipped |
| the same special | it gets `special_ammo` more, up to 28 |
| a different special | it **replaces** the one you hold, with fresh ammo — a choice |

Ammo is scarce on purpose: it **isn't refilled when you lose a life**, only by
canisters and weapon energy capsules. The special and its ammo follow you from
stage to stage (`GameState.special_weapon` / `special_energy`). They last for the
session, like lives — they aren't saved, and RESTART RUN starts you without one.

`Weapon.energy_cost` is ammo per shot out of 28 (`Player.max_energy`). A charge
chain shares one bar, but each tier sets its own cost. An empty bar fires
nothing.

| Weapon | Kind | Cost | Shots from full |
| --- | --- | --- | --- |
| Pulse Gun | main | 0 | unlimited |
| Ricochet | special | 1 | 28 |
| Bomb | special | 2 | 14 |

In the prototype, the Foundry hides the Bomb behind a cracked wall and the Power
Plant has the Ricochet near its start, so taking the second means giving up the
first ([levels.md](levels.md)). The greybox test level has one of each too. To add a special: make
a weapon `.tres` in `src/weapons/` with an `id` and an `energy_cost`, then place
a Pickup with `kind` SPECIAL pointing at it. GameState finds it by its `id`.

The HUD shows the special's ammo beside the health bar while it's equipped, with
the lives count under them.

## Pause screen

Escape / Enter / gamepad Start. `src/ui/pause_menu.tscn`, added to every stage
by the Level. Escape no longer closes the game.

- The main gun and your special (with its ammo), or a note that you have none.
  Picking one equips it and resumes. The equipped one is marked `*`.
- ENERGY TANK ×n. Using one refills health and leaves the menu open. It's
  refused at full health, so a stray press never wastes one.
- TITLE SCREEN and QUIT GAME. Both ask for a second press first, since the stage
  in progress starts over when you come back; moving the cursor or unpausing calls
  it off. QUIT GAME saves, then closes.
- Lives, and the letters found so far.

## Hazards

`src/level/hazard.tscn`. A rectangle of `size` pixels, drawn as spikes, fire or
electricity.

- `damage` 0 kills outright, Mega Man style — except while you're still flashing
  from a hit. Any other value is ordinary damage.
- `on_time` / `off_time` / `phase` make it cycle, with a flicker warning before
  it switches on.
- `hurts_civilians` (on by default): civilians caught in it die with
  `Cause.HAZARD`, the "I left them in that room" case from three-paths §2.

## Still open

- **Balancing canisters across paths.** Like caches (three-paths §4), each
  branch of the stage graph should offer a comparable choice of specials.
- **More specials.** Two exist. Darkwing Duck had three; one that doubles as a
  movement tool would suit the hook-heavy stages.
