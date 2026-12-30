# Games

Indie games by **Finbone**, built with [Godot 4.8](https://godotengine.org/).

## Borrowed Moonlight

A 3D pixel-art puzzle adventure across nine moonlit islands (`borrowed-moonlight/`, v1.6.14).

The upper city bought the whole night. Push crystals, rotate the central board, and guide moonlight shadows to extinguish fires across 81 handcrafted puzzles—introducing ice slides, shadow bridges, movable courtyards, portals, echo droplets, mirrors, bombs, and lunar ice along the way. Includes a two-island public demo (18 puzzles and 3 standalone challenges) and a TapTap H5 web build.

- **Platforms:** macOS, Windows, TapTap H5
- **Docs & Media:** [Design Brief](borrowed-moonlight/docs/GAME_DESIGN_BRIEF.md) · [Level Atlas](borrowed-moonlight/docs/level_atlas.html) · [Prologue Trailer](borrowed-moonlight/media/prologue.mp4) · [Steam Setup](borrowed-moonlight/docs/STEAM_SETUP.md)

## Closing Bell

A midnight card-strategy game about rewriting a fictional candlestick tape (`closing-bell/`, v0.8.0).

Each night, a crow broker deals a chart of 3–8 candles. Play up to two cards from your three-card hand to reshape the market, choose long or short at 1x or 2x leverage, weigh optional side contracts, and ring the brass bell to settle the night. Survive 12 nights and pass audits on nights 4, 8, and 12—featuring 17 cards, 12 relics, three difficulty tiers, and a Daily Run mode.

- **Platforms:** macOS, Windows
- **Docs:** [Game README](closing-bell/README.md) · [Audio Notes](closing-bell/AUDIO.md)

## Quick Start

From the repository root, import assets once with Godot 4.8 and launch either project:

```sh
# Borrowed Moonlight
godot --headless --path borrowed-moonlight/game --import
godot --path borrowed-moonlight/game

# Closing Bell
godot --headless --path closing-bell/game --import
godot --path closing-bell/game
```

Desktop export scripts are located at [borrowed-moonlight/tools/export.py](borrowed-moonlight/tools/export.py) (plus [export_h5.py](borrowed-moonlight/tools/export_h5.py) for TapTap H5) and [closing-bell/tools/export.py](closing-bell/tools/export.py). Shared studio workflows and references are documented in [docs/STUDIO.md](docs/STUDIO.md) and [docs/UPSTREAM.md](docs/UPSTREAM.md).
