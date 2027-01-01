# Machi: notes for coding agents

"Machi" is a codename. The game is an isometric-style 3D game, played with a
gamepad or keyboard, set in a 1980s American town and a cyberpunk-style
future world. Targets: desktop, web (HTML5) and consoles.

## Layout

- `Machi/`: the Defold project.
  - `assets/characters/`: KayKit character GLBs, all on the same skeleton, clip
    GLBs in `animations/`, `character.animationset` (idle, walk, run), and
    the characters' textures as separate PNGs in `textures/`
    (`make characters`).
  - `assets/props/`: static prop GLBs (`make props`) and their shared texture.
  - `player/`: `player.go` and `player.script` (movement).
  - `camera/iso_camera.script`: isometric follow camera.
  - `npc/`: non-player characters. `npc/*.go` is one game object per
    character model, sharing `npc/npc.script` (properties: `animation`,
    `texture` for another texture than the model's, `dialog`). `npc/registry.lua`
    lists the NPCs in the level, for collision and talking.
  - `dialog/`: the speech bubbles. `runner.lua` is the logic (plain Lua);
    `view.lua` turns it into plain data that both views draw:
    `dialog.gui_script` (Defold GUI, and input) and, in web builds,
    `html_view.lua`, an HTML overlay.
  - `bundle/web/hud/`: the HTML HUD's page side (`hud.js`, `hud.html`,
    `hud.css`), copied next to `index.html` in HTML5 bundles
    (`bundle_resources`).
  - `story/`: the story's parameters and dialogs (`dialogs.csv`), the code
    that reads them, and the save file.
  - `text/`: UI text by key (`en.lua`).
  - `levels/`: levels. `test_level.collection.collection` is the bootstrap
    collection. `blocks/` builds the ground and buildings on an irregular
    grid; `test_level_blocks.lua` says where they are, and the props.
    `props/` has the props: buildings, cars, trees, street furniture.
  - `playlogic/`: copy of the user's lua-playlogic library
    (github.com/torus/lua-playlogic). Lua libraries go at the project root,
    copied in, because Defold resolves `require` from the root and the
    project must build on Windows (no submodules or symlinks).
- `assets/`: source asset packs (KayKit glTF, CC0). Don't edit; convert from them.
- `tools/`: asset and build tools.

## Tools

- Defold 1.14.2.
- bob: `tools/bob/bob-1.14.2.jar` (git-ignored). It must match the editor
  version: a 1.14.0 bob failed on paths that the 1.14.1 editor generates.
  Build check:

  ```sh
  java -jar tools/bob/bob-1.14.2.jar --root Machi --output build/bob --variant debug build
  ```

- HTML5 bundle (serve `build/web/Machi/` over HTTP to play it):

  ```sh
  java -jar tools/bob/bob-1.14.2.jar --root Machi --output build/bob-web --variant debug \
    --platform wasm-web --architectures wasm-web --bundle-output build/web build bundle
  ```

- Blender 5.3 for asset conversion.
- Debug control port: debug builds listen on `127.0.0.1:7878`
  (`debug/control_port.script`, on the level's `debug` object). Inject input
  and read the player's state, e.g.

  ```sh
  printf 'teleport -9 7.5\nhold move_up 3\nhold move_right 3\nwait 3\nstate\nbye\n' | nc 127.0.0.1 7878
  ```

  Input is camera-relative (yaw −45°): up+right = +X, up+left = +Y,
  down+left = −X, down+right = −Y. Send `help` for all commands.

- Debug menu: in debug builds, Tab or a click on "Debug" (top left) opens it.
  It shows and hides the grid and the player's path. To add a switch, add it to
  `debug/options.lua` and read it where it's used.

## Asset pipeline

All assets are from KayKit packs, which are CC0. Convert them with
`tools/fbx_to_glb.py` (it takes glTF, GLB and FBX; its header explains the
options), through the `Makefile`.

- Always pass `--zup`. Characters and clips must use the same flags and scale,
  or the clips won't fit the skeleton.

### Characters (KayKit)

- `make characters` scales them by 0.78, from about 2.3 m to 1.8 m, and puts
  them and the clips on one skeleton (`Rig_Medium`). Big ones, like the giant
  robots, use `Rig_Large`, which needs clips of its own.
- To add a character: copy its `.glb` and texture PNG into
  `assets/KayKit_Characters/`, set its `TEXTURE` in the `Makefile`, run
  `make characters`, and add `npc/<name>.go` (copy another one).
- To add a clip: add it to `CHARS_CLIPS` in the `Makefile` with its `CLIP` and
  `CLIP_FILE`, and to `character.animationset`. The clip files are in the
  pack KayKit Character Animations.
- The parts of a character are joined into one mesh, `Mesh`, with the
  material `M_COSTUME`, so a model can swap meshes without changing its
  material settings. See-through parts are dropped (`--drop-material`).
- Character GLBs must embed a texture (`--texture`), even when the model
  sets another one: Defold's glTF material only samples a base color texture
  when the GLB's material has one, and renders white otherwise.

### Props (KayKit)

- KayKit City Builder Bits is miniature:
  `make props` scales it by 4.5 to meters. Other KayKit packs have other scales.
- To add a prop: copy its `.gltf` and `.bin` into
  `assets/KayKit_City_Builder_Bits_1.0/gltf/`, run `make props`, then in
  `Machi/levels/props/` add `<kind>.go` (copy another one), a factory in
  `props.go` and its footprint in `props.lua`.
- Buildings use the `building_X_withoutBase` files; the kind is `building_X`.
  Place them north of roads along X (angle 0) and east of roads along Y (-90):
  the camera sees their fronts there, and they don't hide the road.
- To place props, edit `props` in `levels/test_level_blocks.lua`. Their
  footprints are walls, at any angle.
- `prop.material` samples the shared texture, so the GLBs embed none, and
  shades by direction like `block.material`.

## World conventions

- Z is up; levels lie on the XY plane. 1 world unit = 1 m. No tilemaps.
- Characters stand at z = 0 and face −Y at zero rotation.
- Collision (`levels/collision.lua`) isn't physics: buildings, water and the
  level's edge are polygons (`levels/walls.lua`), which movers hit as circles.
  NPCs block too, as square obstacles; they're assumed not to move.
- Pathfinding (`levels/pathfinding.lua`) is A* on a 1 m search
  grid, with the same collision rules. To
  move the player along a path, send it `move_to` { position, run }; it
  replies `move_to_result` and later `move_to_done`. Player input cancels it.
- The player walks at 1.45 m/s and runs at 2.55 m/s. The clips' playback rate
  follows from the speed of their feet (`*_clip_speed` in `player.script`):
  re-measure it if the clips change, or the feet slide.
- Camera: orthographic, yaw −45°, elevation 35.264°. Movement is relative to
  the camera. `player.script` finds the camera by the id `/camera`, and
  `iso_camera.script` finds the player by `/player`.
- During a conversation the camera moves in on the two speakers
  (`talk_*` properties of `iso_camera.script`; the player sends it
  `talk_start` and `talk_end`). It looks a little above their heads, to leave
  room for the speech bubbles.
- Skinned models use `/builtins/materials/gltf_skinned.material`, with
  `skeleton` pointing at the mesh's own GLB (the material generated from the
  GLB isn't skinned).

## Ground and blocks on an irregular grid

The level uses Oskar Stalberg's (Townscaper) technique.

- `levels/blocks/grid.lua` makes the grid: a hexagon of triangles, randomly
  merged and split into quads, then relaxed. Its seed fixes the result.
  `tidy` in the layout's `grid` re-pairs triangles before the split, so fewer
  points have other than 4 lines and the lines run smoother.
- The grid's edge is relaxed too, so the level's outline is uneven and not
  convex, and differs by seed: choose one that suits the level.
- Dual grid: blocks sit on the grid's points, and each quad gets one of five
  pieces (`corner`, `side`, `diagonal`, `notch`, `full`) by which of its
  corners have a block (`town.lua`). `block.vp` bends the piece to the quad.
- Ground (`ground.lua`): each grid point has a kind (`terrain.lua`), taken from
  the `ground` shapes in the level's layout. Kinds are stacked: each layer is
  drawn over the lower ones with the `ground_*` pieces, a few mm higher, up to
  z = 0. Kinds with `blocked` (water) become walls.
- Roads (`line` shapes) reach one cell to each side: `cell` in the layout's
  `grid` sets their width (2 cells, 7.2 m) too. A road is a chain of neighboring grid points near its line, and
  the grid is relaxed again to straighten it, so a grid line runs down its
  middle. For that the grid is regular near roads (`ground.regular`): a chain
  that turned inside a cell would flatten it, or squeeze its points together.
  This works for roads along X or Y; diagonal ones will be rougher. A few
  seeds still fold a cell: `make test` checks the level's.
- Roads are KayKit tiles cut into quarters (`make roads`, `road_*` pieces).
  A tile is centered on every other point of the road, counted from the nearest
  junction, and each cell around the point gets one quarter, bent like a
  block's. `roads.lua` picks the tile (straight, bend, T, junction, and a
  crosswalk next to junctions). Where other than 4 cells meet, it picks a piece
  by the cell's own sides, fanned out around the point if neither is a road.
  Keep blocks two cells from a road's middle; `make test` checks.
- A kind of ground can have a strip around it instead (`border` in
  `terrain.lua`, `border_*` pieces), a quarter of a cell wide. None does now.
- To edit the buildings, change `blocks` (`{ x, y, floors }`) in
  `levels/test_level_blocks.lua`; each goes to the nearest grid point.
- The pieces in `levels/blocks/pieces/` are placeholder cubes made by
  `tools/make_block_pieces.py OUT_DIR`. A real piece keeps the same space: X
  and Y from -0.5 to 0.5, Z up from 0 to 1 (one floor), filled corners as in
  the script's `PIECES` (counterclockwise from -X -Y), and edges that match
  the next piece's on the cell's sides.
- `block.material` has plain colors and no texture yet; textured pieces need
  a sampler added to it.
- A model's bounding box is computed before the shader bends it, so
  `blocks.script` scales the game object to cover the cell.
- Debug builds can draw the grid's lines, on top of everything (debug menu).
- Limits in `game.project`: `[model] max_count` for all models in a level,
  pieces included, and `[collection] max_instances` for all game objects:
  pieces, and each bone of each character. Past a limit the level is only
  partly built, which `make test` can't see: check the console.

## Game logic (playlogic)

The dialog system and other game logic build on `playlogic`:

- Parameters are named values (flags, counters) kept in a `Store`. They're
  the only saved logic data: `store:save()` / `store:load()` as key-value.
- A state depends only on parameters; one parameter can feed many states.
  Its update procedure returns the new `value` and must not set parameters
  (that raises an error, to prevent loops). States aren't saved.
- Game code asks states for their values when it needs them; nothing is
  pushed to it. Visuals that react to changes compare `state.revision`.

### Dialogs

- All dialogs are in one sheet, `story/dialogs.csv`, edited as a spreadsheet.
  `story/sheet.lua` describes the rows, `story/expression.lua` the `when` and
  `set` columns. Each `when` becomes a playlogic state.
- To add one: write it in the sheet and set `dialog` to its id on an NPC
  instance in the level. `make test` reports problems by row number.
- The story is saved after each dialog and loaded at startup
  (`story/savegame.lua`; on macOS `~/Library/Application Support/machi/save`).
  Code that sets parameters outside a dialog must call `story.save()`.
  Renaming a parameter loses its saved value. The debug port's `new_game`
  erases the save; in web builds, so does `?new_game` in the URL (it's then
  removed from the URL, so a reload keeps the new story).
- Never put player-facing text in code: a Japanese translation is planned.
  UI text goes in `text/en.lua` by key (Japanese in `text/ja.lua`, which
  also translates speakers' names); dialog translations go in the `text_ja`
  column of the sheet.
- The language follows the system's at startup (`strings.detect()`); in web
  builds `?lang=ja` in the URL overrides it. The debug port's `language ja`
  switches it while running.
- Levels need an instance of `dialog/dialog.go` with the id `dialog`.

### HTML HUD (web builds)

- In web builds the speech bubbles are HTML over the canvas. Lua sends the view
  as JSON with `html5.run("machiHud.show(...)")`, only when it changes, and
  takes the page's queued mouse actions each frame with
  `machiHud.drain()`. No extension is needed.
- Keyboard and gamepad stay in Defold (the engine listens on `window`); the
  page only reports clicks and hovers.
- The page holds no player-facing text: it all comes from Lua.
- Sizes in `hud.css` use `cqh` (percent of the canvas height), so the HUD
  scales with the game.
- The bubbles' shapes are SVG paths drawn by `hud.js` around the text.

### Speech bubbles

- A line is in a bubble above its speaker's head; the player's choices are in
  a second one above the player's. A speaker is found by name among the
  level's NPCs with a dialog; a line by anyone else goes to the bottom of the
  screen, without a tail.
- Down the screen, bubbles are in the order they were said, across both
  speakers, so two are never side by side. Older ones move up: `view.lua` keeps a few past lines and
  answers from `runner:history()`. A name shows on a character's first
  bubble only.
- Each character's text color is in the `color` column of their `dialog` row
  in the sheet; the player's is white.
- The native GUI's bubble images are generated by
  `tools/make_bubble_images.py` into `assets/ui/`.
- The placement rules are in `dialog/bubble_layout.lua` (native GUI, tested)
  and repeated in `hud.js`'s `place()`: change both.
- Heads' screen positions come from `camera/projection.lua`, which
  `iso_camera.script` updates each frame; GUI scripts can't read game object
  positions, so the dialog finds NPCs in `npc/registry.lua` and the player
  sends its own position in `dialog_open`.

## Tests

`make test` runs the Lua unit tests in `tests/` with the LuaJIT
from bob.jar; modules resolve from `Machi/` as in Defold. Tests use the
busted API (`describe`, `it`, `assert.*`) via `tests/mini_busted.lua`.

## Working rules

- Agents can't see the game window or send it input; ask the user to check
  visuals and controls.
- The GitHub repository is public. Only add assets whose license allows
  sharing the files themselves, like KayKit's CC0, and include the license.
  Never add Synty or other store assets, not even converted ones.
- The code is under the MIT license (`LICENSE`); asset packs keep their own.
