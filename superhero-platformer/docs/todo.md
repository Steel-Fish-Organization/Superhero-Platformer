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
- [ ] **R respawns you for free**, without costing a life. Handy for testing, but
      it works in exported builds too. Make it debug-only before sharing a build
      with players. The `restart` action in `src/player.gd`.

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
- [ ] **Neutral in both stages gives the dark ending.** Does that feel earned, or
      harsh to a player who never let anyone die?
- [ ] **Ammo scarcity.** 28 Ricochet shots or 14 Bombs, not refilled on death.
- [ ] **Drop rate.** 30% per enemy, and enemies come back, so farming is possible.

## Before the prototype

- [x] Title screen: new game, continue, quit
- [x] Two endings, hero and dark, and the rule that picks one
- [x] A prototype stage graph that stops after the second stage
- [x] Boss framework, a mid-boss and a stage boss
- [x] A new first stage (Foundry District) and a Mega Man style second stage
      (Power Plant). Every path leads to the Power Plant; the path you took
      changes who's there
- [x] Music assigned to each stage, and to the boss fights
- [ ] **Separate second stages per path?** The old plan had Rooftops (hero),
      Midnight Transit (neutral) and Undercity (dark). `gen_power_plant.gd` could
      build variants of the Power Plant for each if the branch should show more.
- [ ] **The HUD's hero/neutral/dark panel** covers the bottom-right of the
      screen, where it can hide spikes and enemies. It hides during boss fights
      already; it probably wants to be smaller everywhere.
