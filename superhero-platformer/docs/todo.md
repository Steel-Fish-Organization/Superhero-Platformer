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

## Check in a playtest

- [ ] **Cache and canister positions in the greybox.** Placed from jump-height
      numbers, not by playing. Is each one reachable, and worth the detour?
- [ ] **The 5-second danger clock on every greybox civilian.** Makes hero hard
      and dark easy to fall into. Is that the balance we want?
- [ ] **Ammo scarcity.** 28 Ricochet shots or 14 Bombs, not refilled on death.
- [ ] **Drop rate.** 30% per enemy, and enemies come back, so farming is possible.

## Before the prototype

- [ ] Title screen: new game, continue, quit
- [ ] Two endings, hero and dark, and the rule that picks one
- [ ] A prototype stage graph that stops after the second stage
- [ ] Boss framework and one boss
- [ ] Real stages for Rooftops (hero) and Undercity (dark)
- [ ] A short Midnight Transit stage (neutral)
- [ ] Music assigned to each stage
