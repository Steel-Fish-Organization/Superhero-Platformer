# Web build for itch.io

## Building it

From the `superhero-platformer` folder:

```bash
godot --headless --path . --export-release "Web" builds/web/index.html
```

That uses the **Web** preset in `export_presets.cfg`. It needs Godot 4.5.1's
export templates, which are already installed on this machine (Editor > Manage
Export Templates otherwise). From the editor it's Project > Export > Web >
Export Project.

Then zip the *contents* of `builds/web/` so that `index.html` sits at the top of
the zip, not inside a folder. `builds/` has a `.gdignore`, so Godot never imports
or exports its own output, and git ignores it.

The build comes to about 50 MB unpacked and 23 MB zipped.

## Uploading to itch.io

1. Create a new project. Kind of project: **HTML**.
2. Upload the zip and tick **This file will be played in the browser**.
3. Embed options:
   - Viewport **1296 × 720** (three times the game's 432 × 240), or 864 × 480
     for a smaller page. The game scales to whatever it gets and keeps its shape.
   - Tick **Fullscreen button**.
   - Leave **SharedArrayBuffer support** off: the build is single-threaded and
     doesn't need it.
4. Save, and view the page.

## What's different in a browser

- **Sound starts on the first click or key.** Browsers won't play anything
  before then, so the web title screen opens on "CLICK OR PRESS ANY KEY" and
  the music starts with that press. All the sound is ordinary MP3 and WAV
  files -- there's no MIDI or synthesizer to worry about -- and the build uses
  Godot's web "sample" playback, which plays them through the browser's own
  audio rather than a mixer thread, so there's no crackle.
- **No QUIT GAME.** It's hidden on the web; closing the tab is how you quit.
- **Escape leaves fullscreen** before the game gets it. Enter also pauses.
- **Saves and settings live in the browser** (IndexedDB). Clearing the site's
  data, or a private window, starts fresh.
- **Renderer.** The web build uses the Compatibility renderer (WebGL 2), set by
  `rendering_method.web` in `project.godot`; the desktop keeps Forward+.
- **R doesn't respawn.** That's a debug-build testing aid.

## How it was checked

The build was served locally and played in headless Microsoft Edge, driven over
the DevTools protocol. Checked:

- It boots on WebGL 2 with no errors from the game.
- The first key press starts the title music.
- Starting a stage, shooting and jumping all play sound.
- The title and pause menus, and the options screen, work with mouse clicks.
- QUIT GAME is absent.
- The route panel is off.
