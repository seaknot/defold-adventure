# Machi

An isometric-style 3D adventure game made with [Defold](https://defold.com/),
set in a 1980s American town and a cyberpunk-style future world. "Machi"
(町, "town") is a codename.

It's at an early stage: there's one test level to walk around in, with a few
people to talk to.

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

## License

The code is under the [MIT license](LICENSE).

The characters, animations, buildings, roads and props are by
[Kay Lousberg (KayKit)](https://www.kaylousberg.com/), under
[CC0](https://creativecommons.org/publicdomain/zero/1.0/).
