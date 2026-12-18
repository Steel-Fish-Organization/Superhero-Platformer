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
and a Bulwark room, to poke at, and the five prototype stages are there too
(`foundry.json`, `rooftops.json`, `transit.json`, `undercity.json`,
`power_plant.json`): see [The stages live here](#the-stages-live-here-importing-and-re-exporting).

## The screen

| Where | What |
| --- | --- |
| Top bar | File, Undo/Redo, the seven tools, Theme, View, Level settings, **Stage** (where it goes in the game), **> Play**, **> From here**, and `?` for help |
| Left | The palette in seven categories, with a description of the current brush underneath. Every slot has a tooltip. |
| Centre | The level, drawn with the real tiles, with the grid, screen lines, camera rooms with their names, and a bubble over any enemy carrying an item |
| Right | The **inspector** for the selected thing, and **CHECKS**: problems with the level. Click one to jump to it. |
| Bottom | Cell, screen, room, zoom, and the file (`*` means unsaved) |

The editor draws at the window's full resolution. The game's 432×240 look comes
back for playtests and when you leave.

**Moving around:** middle-drag or Space+drag to pan, the wheel to zoom about the
mouse, Shift+wheel to pan sideways, arrows/WASD to pan, +/- to zoom, F to fit the
whole level, Home or H to jump to the start.

## 16 px tiles and older levels

The grid is **16 × 16 px tiles**, the size of an NES metatile. A screen is
432 × 240, so it's **27 × 15 tiles**. The hero is a tile and a half tall and a
standing jump clears 4 tiles (see [the numbers](levels.md#numbers-the-levels-are-built-around)).
The editor opens at **200%**: a tile is 32 screen pixels, easy to hit, and a
screen fills about 864 × 480 of the window. Zoom runs from 12.5% to 300%.

Levels made before the switch were on an 8 px grid (54 × 30 tiles a screen).
They still open: the editor converts them as it reads them, each 2 × 2 block of
old tiles becoming one tile.

| | How it converts |
| --- | --- |
| Ground and walls | A block with two or more old wall tiles is wall, cracked if any were cracked, lit along the top if any were. Gaps and passages whose edges fell mid-block keep their width and move half a tile. |
| Ladders, one-ways | kept, even one old tile wide; ladder tops are worked out again |
| Hazards, water, currents | hazards fill their block (one that lands in a wall moves up onto it); water and currents need two old cells of four |
| Things | go to the nearest tile for their anchor. Anything standing on the floor is put on the new floor; a hook or other free-hanging thing keeps its exact place as an `offset`. |
| Counts in tiles | platform travel, gate and shutter heights, spring power and a boss door are halved, rounding so nothing gets shorter |
| Rooms, size, view | unchanged: they're in screens and pixels |

A converted level says so: a toast when it opens, a line in the status bar, and
a warning in CHECKS, until you save it (saving writes the 16 px version). Look
over the jumps (a floor or ledge may have moved 8 px up), ladders, doors and
anything that stood on a ledge, and press Play. To convert a folder of files in
one go:

```bash
godot --headless --path . --script tools/upgrade_editor_levels.gd
```

## Tools

| Key | Tool | What it does |
| --- | --- | --- |
| B | Pencil | Paint, or place a thing. Drag straight after placing to position it. Clicking a placed thing picks it up to move it. |
| E | Erase | The right mouse button erases with any tool. A drag erases whatever kind of thing was under the first click. |
| R | Rectangle | Drag a box to fill it; right-drag erases a box. |
| G | Fill | Fills the connected area. |
| I | Pick | Eyedropper. Alt+click does the same with any tool. |
| V | Select | Edit a thing in the inspector, drag it, Delete removes it, Ctrl+D duplicates it. Clicking a hazard selects its whole strip, where you set damage, on/off times and phase. |
| M | Rooms | Draw camera rooms, split and join them, grow the level; see [Rooms](#rooms) |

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

**Enemies keep to their room:** an enemy stays in the room it's placed in and
turns back at the room's edges, wall or no wall. Walkers and drifting flyers and
drones turn before walls. Walkers turn at ledges, or with "chase" on, wait at the
edge. Hoppers only make hops they can land safely, shortening the hop or
hopping on the spot if not. Swoopers only dive when nothing blocks their line to
you, and fly home the way they came. A walker set not to stop at ledges that
walks off into a pit is out of play; it comes back like a killed one. Bosses
aren't affected; their arena holds them.

**Items into enemies:** pick an item and click an enemy. It carries the item, and
drops it when it dies: always, not by chance, and the item doesn't blink away.
Click again to swap it; clear it in the inspector. It drops once per visit, so a
respawned enemy can't be farmed.

**Paths:** every thing has **Exists for** in the inspector: Always, Hero,
Neutral, Dark, or a pair. That's how a stage gets different people and enemies
depending on how the player arrived (see [three-paths.md](three-paths.md) §6). A
first visit counts as neutral.

## Rooms

The camera works in Mega Man rooms: it scrolls inside a room, and slides to the
next one when the hero walks through the edge between them. A room is one
screen tall (it scrolls sideways) or one screen wide (it scrolls up and down),
never both. Press **M** (or **Rooms** in the top bar) to see and draw them.

In the Rooms tool every screen is drawn: **drawn rooms** are solid green
outlines, **automatic rooms** dashed blue-grey ones, **boss rooms** red, and
screens no room covers are dark and say *no room*. Each room is labelled with
its name and size. The status bar sums the tool up while it's picked.

| Do this | And |
| --- | --- |
| **Drag across screens** | draws a room over them. The drag snaps to whole screens and keeps to the way you dragged further: across makes a row, down makes a column. The orange preview shows the room as you go. |
| **Drag (or click) inside one screen** | makes a one-screen room there. A plain click on a screen that's already in a room selects that room instead. |
| **Drag over rooms you drew** | replaces the part you drew over; what's left of them stays (a room cut in the middle becomes two). |
| **Drag past the edge** | grows the level to fit (up to 24 × 12 screens). Growing left or up shifts everything, as Level settings does. |
| **Click a room** | selects it. The inspector shows its screens and kind, a name box, **Delete room**, **Split into single screens**, **Join with…** for a neighbour it lines up with, and **Keep as a drawn room** for an automatic one. |
| **Click an edge inside a room** | splits the room there (the edge lights red under the mouse). |
| **Click the edge between two rooms** | joins them, when they line up (it lights green). |
| **Right-click a room**, or **Delete** with one selected | deletes it. |
| **The + tabs** on each side of the level | add a column or row of screens on that side. |

Drawn rooms exist even over empty screens: draw the room first, then fill it.
Screens with something in them that no drawn room covers still get
**automatic rooms**: each row of used screens is one room, split wherever a
screen is empty. So a quick level needs no rooms drawn at all, and old levels
keep working.

**Boss rooms:** placing a boss makes its screen a boss room: a room of its own
(cut out of any room drawn over it), the boss fight, and a shutter in the
screen's left doorway. Leave a 2–3 tile gap in the left edge with wall above it,
for the shutter (one tile wide; three tiles high if the gap's open to the top). A goal in that screen becomes the exit that appears when the
boss is beaten; with no goal, the exit appears in the middle of the room. One
boss per screen.

**Names:** rooms are lettered RoomA, RoomB… left to right. A drawn room can be
given its own name in the inspector; the imported stages keep the names the
tests know them by.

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
a stage scene built the same way as the generated ones. To put it on a route as
well, use the Stage panel (next section). Exporting again overwrites the scene,
so keep editing the JSON in the editor rather than the exported scene.

## Putting a level in the game

A run is a route of stages: each stage's hero, neutral and dark finish leads to
another stage, or ends the run (see [three-paths.md](three-paths.md) §8). The
**Stage** button in the top bar (or File > Stage: export & add to route…) opens
the panel that puts this level on a route.

| Setting | What |
| --- | --- |
| **Route** | the prototype's (`src/core/prototype_graph.tres`, what NEW GAME plays now) or the full game's (`src/core/stage_graph.tres`) |
| **Stage id** | the scene's file name (`levels/<id>.tscn`) and the stage's name in the graph: lower case letters, digits and underscores. Under it the panel says whether it's a new stage, already on the route (exporting would replace it), or put there by this level before. |
| **Display name** | the name the game shows for it |
| **Start** | *A run starts here*: makes it the route's first stage |
| **Comes after** | the ways in: a stage and which of its outcomes leads here, e.g. *after MIDNIGHT TRANSIT on Neutral*. **+ Add a way in** adds one; **x** takes one off (that outcome then ends the run, and the checks say so). |
| **Hero / Neutral / Dark leads to** | where each finish of this stage goes: a stage on the route, or *(ends the run)*, which plays the ending |
| **Outro** | a comic page played after the stage's goal, before the next stage. Outros are the `*_outro.tscn` scenes in `src/cutscenes/`. |

On the right, **the route as it will be** with this stage in it: every stage a
box, columns by how far into a run it is, arrows for each outcome (H gold, N
grey, D red; outcomes going the same way share an arrow), END for outcomes that
end the run, and this stage outlined in gold. Under it, the checks.

**Export & add to route** (Godot-editor runs only, like File > Export) writes
`res://levels/<id>.tscn` and edits the graph `.tres` to match: this stage's
entry, and each way in pointed at it. Every other entry is kept. It refuses to
leave the route broken: an outcome leading to a stage that isn't on the route,
or a stage with no scene, stops it and nothing is written. A stage no run can
reach is only a warning. If the id is already on the route and this level
didn't put it there, it asks before replacing it.

The settings are kept in the level file (`"stage"`), so the panel remembers
them; after Export & add to route the level is saved too, if it has a file.

### Play in run

**Play in run** (in the Stage panel) starts a real run at this level, so you
see it between its neighbours: the router loads it as a stage, with the real
HUD, lives and pause menu; its goal settles hero, neutral or dark, and the
route carries on to whichever stage that leads to, and on to the ending. It
plays the level as it is in the editor (nothing needs exporting first) on the
route as the panel shows it.

**Play in run arrives** picks the path you come in on. The run is set up as if
you'd played along the route to here on that path (the panel finds a way
through the stages before it), so arrival populations (*Exists for*) and the
ending behave as they will in the game. If nothing leads here on that path,
you arrive on it anyway.

Back to the editor: **BACK TO EDITOR** on the pause menu, F5 or Tab, or the run
reaching the title screen (after the ending, or TITLE SCREEN on game over).
Like a playtest, a run never touches your save: GameState is put aside and
restored after, autosave is off, and the save path points at a scratch file
(`user://editor_run/`) while it lasts. The level is backed up first.

## The stages live here: importing and re-exporting

The five prototype stages (Foundry, Rooftops, Midnight Transit, Undercity,
Power Plant) are editor levels now: `levels/editor/<id>.json` is each stage's
**master copy**, and `levels/<id>.tscn` is what the editor exports from it.
Open one with File > Open…, change it, and Stage > Export & add to route (or
File > Export) writes the scene. Their old generators are retired (below).

**File > Import stage…** lists the scenes in `res://levels/` and turns the one
you pick into an editor level, opened unsaved; save it into `levels/editor/` to
make it that stage's master copy. (A stage that's already there says so in the
list: open the JSON instead.) The importer (`src/editor/importer.gd`) brings
across:

| From the scene | In the editor |
| --- | --- |
| Tiles and Background layers | tiles and back wall, and the theme from the tiles' row |
| Rooms | drawn rooms with their names; *automatic rooms* is turned off, so there are no others |
| Enemies (and what they carry), items, canisters, caches, checkpoints, hooks, civilians, goals, springs, fire bars, icicles and rubble, ferris wheels | the same things, with their settings |
| Moving platforms, hook switches, powered doors, shutters | machines with their travel, timing and channels; a stack of door panels that slides as one is one gate; a work cart keeps its wheels (Look: Work cart) |
| Signs (the faint labels that teach a move) | Sign, with its text and faintness |
| Pop_* groups | each thing's **Exists for** |
| Hazard strips, water and current zones | hazard, water and current cells; a hazard that spares civilians or is tinted keeps that |
| A boss arena | the boss and its exit goal; the arena's door, if it isn't where the editor would put one |
| The music, the backdrop, the goal's outro, the stage's place on the routes | the level's music and backdrop setting, and its Stage settings |

Every object keeps its **node name** (`node_name`), because the test suites
find things by name (`BossArena`, `Exit`, `Breaker1`, `Platform1`,
`CorridorDoor`…), and its exact position where it wasn't on its cell's anchor
(`offset`, in pixels). A setting the editor has no field for is kept as a
**raw** property and set again on export: Weathervane's `max_health` in
Rooftops, the Transit maintenance gate's taller opening. The inspector says
when a thing carries any of these. Anything that can't be represented at all
is listed in the import report, never dropped silently.

**Re-exporting everything:** File > Re-export all stages… (Godot-editor runs
only), or headless:

```bash
"$G" --headless --path . --script tools/export_editor_levels.gd
```

compiles every `levels/editor/*.json` that's a stage (exported before, or put
on a route) to its `levels/<id>.tscn`. Do it after changing the compiler, the
catalog, or a scene the stages are built from. `tools/tests/test_stages.gd`
fails when an exported scene is out of date with its JSON.

**The retired generators:** `tools/gen_foundry.gd`, `gen_rooftops.gd`,
`gen_transit.gd`, `gen_undercity.gd` and `gen_power_plant.gd` are kept as the
record of how the stages were first built, but they'd overwrite the scene with
the old layout and lose the editor's work, so they refuse to run without
`-- --force`. Edit the JSON in the editor instead.

## The level file

JSON, version 3: one cell per line, so a big stage stays readable in a diff.
Cells are 16 px tiles. A newer version than the editor knows is refused.
Versions 1 and 2 (the 8 px grid) still open, converted as described in
[16 px tiles and older levels](#16-px-tiles-and-older-levels); version 1's room
breaks and vertical shafts become drawn rooms too. The file is saved as
version 3 the next time.

| Key | What |
| --- | --- |
| `name`, `id`, `theme`, `music` | `music` is a res:// path |
| `size` | `[w, h]` in screens of 27×15 tiles; at most 24×12 |
| `tiles`, `background` | `{"x,y": [column, row]}` in the tileset (below) |
| `hazards` | `{"x,y": "spikes"}`, or `{"look", "on", "off", "phase", "damage"}` |
| `water`, `currents` | `["x,y"]`, `{"x,y": "right"}` |
| `objects` | `[{"type", "cell", "props"}]`. Besides the inspector's fields, props can hold `node_name` (the node's name in the stage), `offset` (`[x, y]` px from the cell's anchor), `raw` (`{property: value}` as Godot text, set on export), and on a boss `door` (`[x, top, bottom]` in tiles, `[]` for none), `door_raw` and `arena_name` |
| `rooms` | the drawn rooms: `[{"cell": [sx, sy], "screens": [w, h], "name": "RoomA"}]` (name optional) |
| `settings` | `current_speed`; `backdrop`: false leaves the far background out; `auto_rooms`: false gives uncovered screens no room |
| `stage` | where it goes in the game (the Stage panel): `graph`, `name`, `from` `[[stage, "N"]]`, `next` `{"H", "N", "D"}`, `outro`, `first`, `placed` |
| `editor` | the camera and zoom you left at |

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
| Ice floor | 0.375 s to get up to walking speed; slides about a tile and a half after you let go (about 6 from a run). Jumps aren't affected. |
| Water | Mega Man underwater: gravity × 0.6, slower fall, a standing jump goes ~7 tiles instead of ~4. Splashes and bubbles. |
| Current | pushes you while inside, in or out of water. You can always walk against it, slowly. |
| Spring | throws you `power` tiles (6 by default), 25% higher with jump held. Top only. |

Hazards hurt civilians too, as spikes always have.

## Limits

- No area selection, copy/paste or moving several things at once; Ctrl+D
  duplicates one thing.
- Hazard strips are one tile tall per row (paint several rows for a deep pool).
- Boss rooms have a shutter on the left only: no mid-boss room you walk on from,
  and boss stats aren't editable.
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
| `src/editor/route.gd` | `EditorRoute`: a level's place on a route, the checks, writing the graph, the way a run arrives |
| `src/editor/route_diagram.gd` | the Stage panel's picture of the route |
| `src/editor/importer.gd` | `EditorImporter`: a stage scene → an editor level, with a report; and `signature()` / `differences()`, which compare two stages node by node |
| `tools/export_editor_levels.gd` | re-exports every editor level that's a stage (`LevelFiles.export_all()`) |
| `src/editor/run_session.gd` | `EditorRun`: Play in run. Plays a copy of the route whose `StageGraph.scene_overrides` points this stage at the compiled level. |
| `src/editor/validator.gd`, `level_files.gd`, `icons.gd`, `level_canvas.gd` | checks, file locations, drawing |
| `src/core/grid.gd` | `Grid`: the tile size (16) and the screen in tiles (27 × 15). Everything else reads them from here. |
| `src/editor/migrate_8px.gd` | `EditorMigration`: an 8 px level file (version 1 or 2) → version 3 |
| `tools/upgrade_editor_levels.gd` | converts 8 px level files on disk, in place |
| `tools/convert_scene_16px.gd` | the same rules for a hand-made level scene with no generator (used once, on `levels/greyboxHooks.tscn`) |
| `tools/gen_theme_tiles.gd` | paints all six rows of 16 px tiles into `assets/greybox/tiles.png` and writes the tileset |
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

Tests: `test_editor` (data, the 16 px grid and converting 8 px files, painting, undo, anchors, rooms drawn, split,
joined, grown past the edge and read from version 1 files, the compiler, boss
wiring, the route: placing a stage, its checks, the way a run arrives, writing
the graph; a compiled level played to its goal with the save untouched,
export), `test_editor_ui` (the same through real mouse and keyboard input,
rooms and the Stage panel and importing included), `test_editor_run` (Play in
run: a real run through the router, populations by arrival, on to the next
stage, back to the editor with the save and the route untouched),
`test_stages` (every stage on both routes is sound; every stage's JSON
exports to the scene on disk) and `test_kit` (tiles, every hazard and
mechanic, carried items).
