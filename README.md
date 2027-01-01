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

The level is built when it loads, on an irregular grid of quads, the way
Townscaper does it. Each grid point has a kind of ground, such as grass, water
or road, and each quad gets a piece chosen by the kinds at its four corners.
Every piece is a model made for a square cell; a vertex shader bends it to its
quad, so the ground and roads follow the grid. The code is in
[`Machi/levels/blocks/`](Machi/levels/blocks), and
[AGENTS.md](AGENTS.md) explains it in detail, under "Ground and blocks on an
irregular grid".

## UI in the web build

In the web build, the speech bubbles and the talk prompt are HTML over the
game canvas, instead of the Defold GUI the other builds use. HTML brings what
the browser can do: its fonts can show Japanese, and other languages too,
without adding fonts to the game, and the UI can use vector graphics in SVG,
as the bubbles' shapes already do, so it stays sharp at any size. Lua sends
what to show with `html5.run`, and the page reports only mouse clicks and
hovers back; the keyboard and gamepad stay with the game. The canvas stretches to fill the page, and the overlay follows it,
with sizes in percent of the canvas height, so the bubbles scale with the
window. The page side is in
[`Machi/bundle/web/hud/`](Machi/bundle/web/hud) and the Lua side in
[`Machi/dialog/html_view.lua`](Machi/dialog/html_view.lua);
[AGENTS.md](AGENTS.md) explains it under "HTML HUD (web builds)".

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
