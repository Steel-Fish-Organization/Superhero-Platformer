# To-do

Things to revisit, and what's left before the prototype. How the systems work is
in [gameplay-loop.md](gameplay-loop.md); the branching design and the full-game
backlog are in [three-paths.md](three-paths.md).

## Revisit after playtesting

Working as intended for testing (Dec 2026), but may change.

- [ ] **Specials aren't saved when the game closes.** They last for the session,
      like lives. Saving them means adding `special_weapon` and `special_energy`
      to the save in `src/autoload/game_state.gd`.
- [ ] **A new special equips itself when picked up.** Topping up the one you
      hold doesn't switch weapons. `Player.give_special()` in `src/player.gd`.
- [ ] **Escape does nothing during cutscenes or on the game over screen.** Could
      skip or pause a cutscene. `src/cutscenes/cutscene.gd`, `src/ui/game_over.gd`.
- [x] **R respawns you for free**, without costing a life. Now debug builds only
      (running from the editor), so the itch.io build doesn't have it.

- [ ] **NEW GAME keeps upgrades, letters and tanks.** Good for replaying the other
      path, but a second playtester on the same machine starts powered up. Until
      there are save slots, F2 wipes progress in debug builds.
- [ ] **The ending scripts are first drafts.** Edit them in the Inspector on
      `src/cutscenes/ending.tscn`; F6 plays it, and `preview_outcome` picks which.
- [ ] **Narration captions don't wrap.** A long one runs off its panel.
      `src/cutscenes/comic_panel.tscn`.

## Check in a playtest

- [ ] **Boss difficulty.** A test bot beat each boss in 25-30 seconds, losing
      12 of 28 health to Hive Guard and 22 of 28 to Bulwark. Tune with
      `max_health`, `hit_guard` and the wait times on each boss scene.
- [ ] **Danger clocks in the new stages.** Pia 20s, Tess 12s, Nell 15s, Kit 12s.
      Is the hero path doable on a first run?
- [ ] **Nell's ledge in the drop shaft.** You have to steer left as you fall to
      reach her. Is that readable, or does everyone miss her?
- [ ] **The 5-second danger clock on every greybox civilian.** Only matters on
      the full game's route now, which still starts at the greybox.
- [ ] **Neutral in every stage gives the dark ending.** Does that feel earned, or
      harsh to a player who never let anyone die?
- [ ] **Ammo scarcity.** 28 Ricochet shots or 14 Bombs, not refilled on death.
- [ ] **Drop rate.** 30% per enemy, and enemies come back, so farming is possible.

## Before the prototype

- [x] Title screen: new game, continue, quit
- [x] Two endings, hero and dark, and the rule that picks one
- [x] A prototype stage graph that stops after the third stage
- [x] Boss framework, and one boss per stage
- [x] A first stage (Foundry District, boss Hive Guard) and a Mega Man style
      last stage (Power Plant, boss Bulwark). Every path leads to the Power
      Plant; the path you took changes who's there
- [x] Music assigned to each stage, and to the boss fights
- [x] **A second stage per path:** Rooftops (hero), Midnight Transit (neutral)
      and Undercity (dark), each with its own boss
- [ ] **The three path stages share one music track** (`stage.wav`, from the
      reference branch). Only one of them is played per run, but each could
      have its own.
- [x] **The HUD's hero/neutral/dark panel** is off by default now: a debug view,
      switched on with ROUTE PANEL in the options.
- [ ] **The earned-upgrades list** in the HUD's bottom-left sits over the floor
      once you have a few. Could move into the pause menu.
- [ ] **Escape on the web build** leaves fullscreen before the game sees it. Enter
      pauses too, and the title screen says so.
- [ ] **Saves on the web** live in the browser. A player who clears site data, or
      plays in a private window, starts over.

## Level editor

Built Dec 2026; see [level-editor.md](level-editor.md).

- [x] **Rooms are drawn:** drag across screens, split and join at edges, delete,
      grow the level with the + tabs or a drag past the edge. (Rooms used to be
      automatic only, with breaks and shafts; version 1 files still open.)
- [x] **Put a level on a route from the editor:** the Stage panel, Export & add
      to route, and Play in run.
- [x] **One source of truth for the stages:** the five prototype stages are
      `levels/editor/*.json` now; their generators are retired, and
      `test_stages` fails on a stale export.

Things it doesn't do yet:

- [ ] **Removing a stage from a route.** The Stage panel adds and replaces;
      taking a stage off a graph is still a hand edit of the `.tres`.
- [ ] **Play in run from an exported build** works, but Export & add to route
      needs the Godot editor (res:// is read-only in a build).
- [ ] **Imported quirks kept raw:** Weathervane's `max_health` in Rooftops and
      the Transit maintenance gate's taller opening have no inspector field.
      Worth deciding whether they become real settings.

- [ ] **Copy and paste.** No area selection or moving several things at once;
      Ctrl+D duplicates one thing.
- [ ] **The far background only shows in play.** The editor shows a flat colour.
- [ ] **No in-game hint that an enemy carries an item.** The editor shows it;
      Mario Maker shows it in play too.
- [ ] **Boss rooms:** shutter on the left only, no walk-on mid-boss room, boss
      stats not editable.
- [ ] **Hazard strips are one tile tall** per painted row.
- [ ] **The theme art is placeholder**, drawn by `tools/gen_theme_tiles.gd`,
      until the real tiles are made. Swapping in real art means replacing rows
      1–5 of `assets/greybox/tiles.png`, keeping the column layout.
- [ ] **In the theme gallery, the fire back wall hides most of the fire
      backdrop.** Worth checking how much back wall a fire stage wants.
