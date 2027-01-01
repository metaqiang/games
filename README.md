# Games

Indie games by **Finbone**, built with [Godot 4.8](https://godotengine.org/).

## Borrowed Moonlight

A 3D pixel-art puzzle adventure across twelve moonlit islands (`borrowed-moonlight/`, desktop v1.6.22).

The upper city bought the whole night. Push crystals, rotate the central board, and guide moonlight shadows to extinguish fires across 108 puzzles. The chart shows all twelve islands from the outset. Each island has nine lanterns. After the homecoming at puzzle 81, sail to Tidehaven, Sunken Bell Bay and Morning Star Isle. The desktop release and TapTap H5 build share the same puzzles. See the [island guide](borrowed-moonlight/docs/ISLANDS.md) and [desktop and mobile previews](borrowed-moonlight/docs/review-1.6.22/README.md).

- **Platforms:** macOS, Windows, TapTap H5
- **Docs & Media:** [Design Brief](borrowed-moonlight/docs/GAME_DESIGN_BRIEF.md) · [Level Atlas](borrowed-moonlight/docs/level_atlas.html) · [Prologue Trailer](borrowed-moonlight/media/prologue.mp4) · [Steam Setup](borrowed-moonlight/docs/STEAM_SETUP.md)

## Closing Bell

A midnight card-strategy game about rewriting a fictional candlestick tape (`closing-bell/`, desktop v1.0.1, TapTap H5 v0.10).

Each night, a crow broker deals a chart of 3–8 candles. Play up to two cards to reshape the market, choose long or short, and ring the brass bell to settle the night. Pass audits on nights 4, 8, and 12. Desktop runs use five-card hands, branching routes, and up to 4x leverage. TapTap H5 keeps the three-card rules. Both versions include a Daily Run and eight Quiet Table puzzles.

- **Platforms:** macOS, Windows, [TapTap H5](closing-bell/h5/README.md) · 12 languages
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
