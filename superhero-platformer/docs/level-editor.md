# Level editor

A Mario Maker style editor that runs inside the game. Paint terrain on a grid,
drop in enemies, items, hazards and gizmos, put items inside enemies, press Play
to test, come straight back, save, and open it again later. When a level is
ready, export it as a stage scene and put it on a route.

## Opening it

- **LEVEL EDITOR** on the title screen. It's only there in debug builds, which
  means any run from the Godot editor; the itch.io build doesn't show it.
- Or open `src/editor/level_editor.tscn` in Godot and press F6.

File > Exit (Ctrl+Q) goes back to the title. The editor reopens the last file you
had open. `levels/editor/sample.json` is a small city level with a ladder shaft
and a Bulwark room, to poke at.

## The screen

| Where | What |
| --- | --- |
| Top bar | File, Undo/Redo, the seven tools, Theme, View, Level settings, **> Play**, **> From here**, and `?` for help |
| Left | The palette in seven categories, with a description of the current brush underneath. Every slot has a tooltip. |
| Centre | The level, drawn with the real tiles, with the grid, screen lines, camera rooms with their names, and a bubble over any enemy carrying an item |
| Right | The **inspector** for the selected thing, and **CHECKS**: problems with the level. Click one to jump to it. |
| Bottom | Cell, screen, room, zoom, and the file (`*` means unsaved) |

The editor draws at the window's full resolution. The game's 432×240 look comes
back for playtests and when you leave.

**Moving around:** middle-drag or Space+drag to pan, the wheel to zoom about the
mouse, Shift+wheel to pan sideways, arrows/WASD to pan, +/- to zoom, F to fit the
whole level, Home or H to jump to the start.

## Tools

| Key | Tool | What it does |
| --- | --- | --- |
| B | Pencil | Paint, or place a thing. Drag straight after placing to position it. Clicking a placed thing picks it up to move it. |
| E | Erase | The right mouse button erases with any tool. A drag erases whatever kind of thing was under the first click. |
| R | Rectangle | Drag a box to fill it; right-drag erases a box. |
| G | Fill | Fills the connected area. |
| I | Pick | Eyedropper. Alt+click does the same with any tool. |
| V | Select | Edit a thing in the inspector, drag it, Delete removes it, Ctrl+D duplicates it. Clicking a hazard selects its whole strip, where you set damage, on/off times and phase. |
| M | Rooms | Camera rooms; see below |

| Keys | |
| --- | --- |
| 1–7 | palette category |
| [ and ] | previous / next palette item |
| Ctrl+Z, Ctrl+Y (or Ctrl+Shift+Z) | undo, redo: one step per stroke, 200 kept |
| Ctrl+S, Ctrl+Shift+S, Ctrl+O, Ctrl+N | save, save as, open, new |
| Ctrl+G | grid on/off |
| Escape | deselect |
| F5 / F6 | play from the start / from the mouse |
| F1 or ? | help |

## The palette

| Category | What's in it |
| --- | --- |
| Terrain | The theme's ground (lights its own top edge), one-way platform, ladder (sets its own top rung), cracked block, a second solid (on ice: **slippery ice**), decoration |
| Background | Back wall, a second back wall, and **Fill screen** for a whole screen's back wall |
| Hazards | Spikes, flame jet, electric, lava, ice spikes, thorns, urchin, water, currents in four directions, icicle, rubble, fire bar |
| Enemies | Walker, hopper, turret, drone, flyer |
| Items | Health and energy capsules (small and large), extra life, energy tank, Bomb and Ricochet canisters, upgrade cache (pick the upgrade), letter cache |
| Gizmos | Start, goal, checkpoint, civilian (name, danger clock), hook, moving platform, hook switch, powered door, spring, ferris wheel |
| Bosses | Hive Guard, Weathervane, Railrunner, Broodmother, Bulwark |

**Themes:** greybox, city, grassy plains, fire, ice, water. Switching theme moves
the level's tiles to the new theme; a tile you picked from another theme stays as
it is, so themes can be mixed. The theme also picks the far background drawn
behind the level in play (the editor shows a flat colour instead).

**Items into enemies:** pick an item and click an enemy. It carries the item, and
drops it when it dies: always, not by chance, and the item doesn't blink away.
Click again to swap it; clear it in the inspector. It drops once per visit, so a
respawned enemy can't be farmed.

**Paths:** every thing has **Exists for** in the inspector: Always, Hero,
Neutral, Dark, or a pair. That's how a stage gets different people and enemies
depending on how the player arrived (see [three-paths.md](three-paths.md) §6). A
first visit counts as neutral.

## Rooms

The camera works in Mega Man rooms. By default each row of screens with anything
in it is one horizontal room, split wherever a screen is empty. With the Rooms
tool:

- Click a vertical screen edge to add or remove a **room break**: the camera
  stops there and transitions.
- Drag up or down across screens to make a **vertical shaft**; click or
  right-click one to remove it.

**Boss rooms:** placing a boss makes its screen a boss room: a room of its own,
the boss fight, and a shutter in the screen's left doorway. Leave a 4–6 tile gap
in the left edge with wall above it, for the shutter. A goal in that screen
becomes the exit that appears when the boss is beaten; with no goal, the exit
appears in the middle of the room. One boss per screen.

## Playtest

- **F5 / > Play** plays from the start. **F6 / > From here** plays from the cell
  under the mouse, dropping to the floor below it.
- **Back to the editor:** F5 or Tab, BACK TO EDITOR in the pause menu, reaching
  the goal, or running out of lives. You come back exactly where you were, undo
  history included.
- **Level > PLAYTEST** options: infinite lives (on by default); arrive as a first
  visit, hero, neutral or dark; upgrades from your save, none, or all.
- **A playtest never changes your save.** The game's progress is put aside and
  restored after, autosave is off, and the debug keys are blocked.
- A backup goes to `user://level_editor_backups/` before every playtest, and when
  the window is closed with unsaved changes.

## Saving, opening, exporting

**File > Open…** lists your levels, with Open, Save as, Rename, Delete (it asks
first) and New level. New, Open and Exit ask about unsaved changes.

| Running from | Levels are saved to |
| --- | --- |
| the Godot editor | `res://levels/editor/<name>.json`, inside the project, so they can be committed |
| an exported build | `user://levels/` |

**File > Export** (Godot-editor runs only) writes `res://levels/<stage id>.tscn`,
a stage scene built the same way as the generated ones. To put it on a route, add
it to `src/core/prototype_graph.tres` (or `stage_graph.tres`):

```
&"my_stage": {
"name": "MY STAGE",
"H": &"power_plant",
"N": &"power_plant",
"D": &"power_plant"
},
```

and point another stage's outcome at `&"my_stage"`. Exporting again overwrites
the scene, so keep editing the JSON in the editor rather than the exported scene.

## The level file

JSON, version 1. A newer version than the editor knows is refused.

| Key | What |
| --- | --- |
| `name`, `id`, `theme`, `music` | `music` is a res:// path |
| `size` | `[w, h]` in screens of 54×30 tiles; at most 24×12 |
| `tiles`, `background` | `{"x,y": [column, row]}` in the tileset (below) |
| `hazards` | `{"x,y": "spikes"}`, or `{"look", "on", "off", "phase", "damage"}` |
| `water`, `currents` | `["x,y"]`, `{"x,y": "right"}` |
| `objects` | `[{"type", "cell", "props"}]` |
| `rooms` | `{"mode": "auto", "breaks": ["sx,sy"], "shafts": [[sx, top, bottom]]}` |
| `settings`, `editor` | current speed; the camera and zoom you left at |

## Themes, hazards and mechanics

| Theme | Ground / second solid / decoration | Far background |
| --- | --- | --- |
| City | brick with concrete edges / lit windows / street lamp; steel ladder, fire-escape grate | night skyline, stars, moon |
| Grassy plains | dirt with a grass top / dirt with stones / grass tuft and flower; wooden ladder and bridge | blue sky, clouds, hills |
| Fire | basalt with magma cracks / basalt columns / small flame; iron ladder and grate | red sky, glowing horizon, embers |
| Ice | frozen blocks with a snow cap / **glassy, slippery ice** / snow drift | pale sky, peaks, falling snow |
| Water | sea rock with sand / coral / seaweed; rope ladder, rock shelf | deep blue, light shafts, bubbles |

| Hazard / mechanic | What it does |
| --- | --- |
| Spikes, ice spikes, lava, urchin | kill on touch. Lava is an animated pool. |
| Flame jet | fire on an on/off cycle (set in the inspector); flickers 0.5 s before it fires |
| Electric | live wire, optionally on a cycle |
| Thorns | 4 damage, and knock you out of them |
| Fire bar | a turning chain of fireballs, 4 damage; `length` in fireballs, `speed` in degrees/s |
| Icicle / rubble | shakes when you pass under, falls, shatters, 4 damage, grows back after 3 s |
| Ice floor | 0.375 s to get up to walking speed; slides about 3 tiles after you let go (about 12 from a run). Jumps aren't affected. |
| Water | Mega Man underwater: gravity × 0.6, slower fall, a standing jump goes ~14 tiles instead of ~8. Splashes and bubbles. |
| Current | pushes you while inside, in or out of water. You can always walk against it, slowly. |
| Spring | throws you `power` tiles (12 by default), 25% higher with jump held. Top only. |

Hazards hurt civilians too, as spikes always have.

## Limits

- No area selection, copy/paste or moving several things at once; Ctrl+D
  duplicates one thing.
- Hazard strips are one tile tall per row (paint several rows for a deep pool).
- Boss rooms have a shutter on the left only: no mid-boss room you walk on from,
  and boss stats aren't editable.
- Rooms are automatic, plus breaks and vertical shafts.
- The far background only shows in play.

## How it's built

| File | What |
| --- | --- |
| `src/editor/level_editor.tscn/.gd` | the screen, tools, inspector, checks, dialogs, playtest, export |
| `src/editor/editor_document.gd` | every edit, with undo/redo |
| `src/editor/level_data.gd` | `EditorLevel`: the data, JSON, rooms, resizing |
| `src/editor/compiler.gd` | `LevelCompiler`: level data → a Level node, and export to .tscn. Lives in `src/` because `tools/` isn't in exported builds. |
| `src/editor/catalog.gd` | palette entries, anchors, property schemas. **Add a new placeable thing here.** |
| `src/editor/playtest.gd`, `playtest_level.gd` | playtests; `GameState.snapshot()` / `restore()` keep the save safe |
| `src/editor/validator.gd`, `level_files.gd`, `icons.gd`, `level_canvas.gd` | checks, file locations, drawing |
| `tools/gen_theme_tiles.gd` | draws the theme tiles into `assets/greybox/tiles.png` (row 0, the greybox, is copied unchanged) |
| `src/hazards/` | water and current zones, falling hazard, spring, fire bar |
| `src/level/backdrop.gd` | the far backgrounds (`Backdrop.Scenery`) |
| `levels/theme_gallery.tscn` | every theme, hazard and mechanic on one walk, from `tools/gen_theme_gallery.gd` |

The tileset is one atlas: row 0 greybox, then city, grass, fire, ice, water.
Columns: 0 solid, 1 solid with a lit top, 2 ladder, 3 ladder top, 4 one-way,
5 back wall, 6 cracked, 7 second solid (slippery on the ice row), 8 second back
wall, 9 decoration. Custom data: `ladder`, `breakable`, and `surface` (1 = ice).

An object placed in a cell sits on the floor below it (enemies, items, gizmos),
hangs from the top of the cell (hooks, switches, icicles), or is centred on it
(fire bar). Zones and hazard strips are rectangles from their top-left.

Tests: `test_editor` (data, painting, undo, anchors, rooms, the compiler, boss
wiring, a compiled level played to its goal with the save untouched, export),
`test_editor_ui` (the same through real mouse and keyboard input) and `test_kit`
(tiles, every hazard and mechanic, carried items).
