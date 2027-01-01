# Machi

A skeleton for an isometric-style 3D adventure game, made with
[Defold](https://defold.com/). It has the basic systems to build the game on,
with one test level to walk around in and a few people to talk to. The game is
set in a town with roads and buildings. "Machi" (町, "town") is a codename.

The art assets are from [KayKit](https://www.kaylousberg.com/) by Kay
Lousberg. See [Art assets](#art-assets).

![The player talking to the shop keeper at a street corner](docs/screenshot.jpg)

## Features

- A town on an irregular grid, in the style of Townscaper: the ground, roads
  and blocks bend to fit it.
- Conversations in speech bubbles, with choices that people remember.
- Dialogs written in a spreadsheet, [`dialogs.csv`](Machi/story/dialogs.csv).
- English and Japanese text. Japanese only shows correctly in the web build,
  because the project has no Japanese font.

## Play

Install Defold 1.14.2, open `Machi/game.project` and choose
**Project > Build**.

| | Keyboard and mouse | Gamepad |
|---|---|---|
| Walk | WASD, arrow keys, or click | Left stick or D-pad |
| Run | Hold Shift, or double-click | Tilt the stick fully, or hold X / Square |
| Talk | E, Space, Enter, or click a person | A / Cross |

### Web build

You need Java and `bob.jar` from the
[Defold 1.14.2 release](https://github.com/defold/defold/releases/tag/1.14.2),
saved as `tools/bob/bob-1.14.2.jar`.

```sh
java -jar tools/bob/bob-1.14.2.jar --root Machi --output build/bob-web --variant debug \
  --platform wasm-web --architectures wasm-web --bundle-output build/web build bundle
python3 -m http.server --directory build/web/Machi
```

Then open <http://localhost:8000/>. Add `?lang=ja` for Japanese, or `?lang=en`
for English.

## Development

`make test` runs the unit tests. It also needs `bob.jar`, but not Java.

[AGENTS.md](AGENTS.md) describes the code, the asset pipeline and the
conventions, for people as well as coding agents.

## How the level is built

The level isn't one big mesh. When it loads, it's built from small pieces, one
or more per cell of an irregular grid, the way Townscaper does it. The code is
in [`Machi/levels/blocks/`](Machi/levels/blocks).

1. **The grid** (`grid.lua`): it starts as a hexagon of triangles. Random pairs
   of neighboring triangles merge into quads. Then every face, quad or leftover
   triangle, is split into one quad per corner, so the grid is all quads. The
   points are relaxed until each quad is close to a square with sides of
   `cell` (3.6 m in the test level). The edge moves too, so the level's outline
   is uneven. A seed fixes the result.
2. **Ground** (`ground.lua`, `terrain.lua`): each grid point gets a kind of
   ground, such as grass, water or road, from the shapes in the level's layout.
   Near roads the grid is kept regular, and it's relaxed again so that a grid
   line runs down the middle of each road.
3. **Pieces** (`town.lua`, `roads.lua`): it's a dual grid. Ground kinds and
   blocks belong to the grid's points, and each quad gets a piece by which of
   its four corners are filled: one of five shapes (`corner`, `side`,
   `diagonal`, `notch`, `full`), turned to fit. Each kind of ground is a layer
   of its own pieces, a few millimeters above the one below, and a block gets
   one piece per floor. Roads are KayKit road tiles cut into quarters: a tile
   is centered on every other point of the road, and each cell around that
   point gets one quarter.
4. **Bending** (`blocks.script`, `block.vp`, `road.vp`): every piece is a model
   made for a unit square, with X and Y from -0.5 to 0.5 and Z up from 0.
   `blocks.script` creates it with a factory in the middle of its cell and
   passes the cell's four corners to the vertex shader, which bends the square
   to the quad and stretches Z to the piece's height.

The same pass gives the walls: water and the blocks' outlines become polygons
in `levels/walls.lua`, and the grid's edge becomes the level's edge.

The test level's seed, ground shapes and blocks are in
[`test_level_blocks.lua`](Machi/levels/test_level_blocks.lua). The block pieces
are placeholder cubes for now, and the KayKit buildings are props placed at
exact positions, not on the grid. AGENTS.md has the details, under "Ground and
blocks on an irregular grid".

## Art assets

The characters, animations, buildings, roads and props are from
[KayKit](https://www.kaylousberg.com/) asset packs by Kay Lousberg, under
[CC0](https://creativecommons.org/publicdomain/zero/1.0/). The source packs are
in [`assets/`](assets), each with its `License.txt`:

- [`assets/KayKit_Characters/`](assets/KayKit_Characters): the characters and
  their animations.
- [`assets/KayKit_City_Builder_Bits_1.0/`](assets/KayKit_City_Builder_Bits_1.0):
  KayKit City Builder Bits, for the buildings, roads and props.

The game uses versions converted from these packs, in `Machi/assets/`. The
speech bubble images aren't from KayKit; `tools/make_bubble_images.py`
generates them.

## License

The code is under the [MIT license](LICENSE). The KayKit art assets are under
CC0, as above.
