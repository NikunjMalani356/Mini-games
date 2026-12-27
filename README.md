# Mini Games

30 small games in one Flutter app for Android and iOS. Everything is drawn in
code and every sound is made by a script, so there are no third-party assets
besides the Montserrat font (OFL, see `assets/fonts/OFL.txt`).

## Run

```
flutter pub get
flutter run
flutter test
```

Built and checked against Flutter 3.41.

## How it is put together

| Path | What it holds |
| --- | --- |
| `lib/core/level.dart` | Modes, level kinds and the difficulty curve |
| `lib/core/game.dart` | `MiniGame` base class, `GameDef`, grid helper |
| `lib/core/fx.dart`, `audio.dart`, `art.dart`, `draw.dart` | Particles, sound, pictures, drawing helpers |
| `lib/screens/` | Menu, difficulty picker, game host with level transitions |
| `lib/logic/` | Puzzle generators and bots in plain Dart, covered by tests |
| `lib/games/` | One file per game |
| `lib/registry.dart` | The list shown in the menu |
| `tool/make_sounds.py` | Rebuilds `assets/sfx` |

## Levels

Each game has four modes: Easy, Medium, Hard and Extra Hard. Levels never run
out. `LevelSpec.t` (0 to 1) says how tough a level is, and it moves in waves:
two warm-up levels, then hard, relax, normal, hard, relax, normal and so on.
Every third peak is a super hard level. After two losses on the same level the
game quietly gets a little easier.

## Add a game

1. Extend `MiniGame` in `lib/games/` and describe it with a `GameDef`.
2. Add the `GameDef` to `lib/registry.dart`.
