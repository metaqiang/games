# 《影子会流 · When Shadows Flow》Game Design Brief (3D Pixel-Art PC Edition)

## Overview
- **Genre**: 3D Pixel-Art Diorama Elemental Puzzle Game (Water, Fire, Moonlight Shadows, Portals, Nested Golden Courtyards, Mirrors, Bombs & Ice)
- **Engine**: Godot 4.8 (Forward+, `640×360` NEAREST 3D Pixel SubViewport) + Blender 5.3 stylized GLB models
- **Content**: 10 themed floating islands (`晴潮岛` → `霜镜岛`), 80 handcrafted puzzles, 80 optimal route solver tables (`routes.json`), 10 original island BGM tracks, 12 original SFX
- **Original Prototype**: Preserved in `../demo/demo.html`

## Key PC Enhancements Over HTML Prototype
1. **True 3D Pixel-Art Diorama**: Real directional moonlight rotating physically with `Q/E` (`LB/RB`), dark-indigo ink outlines (`ink_outline.gdshader`), custom element shaders, 10 iconic 3D island monuments, and organic fBM ocean swells.
2. **Cohesive Pixel Typography & UI**: 100% Ark Pixel 12px (`FONT_ANTIALIASING_NONE`, strict `12/24/36px` integer multiples) + 9-slice stepped-corner pixel UI sprites + HTML-faithful Floating Island Adventure Trail Level Picker (plus 80-stage miniature thumbnail grid toggle).
3. **Fair Step Counter Fix**: Rotating camera (`Q/E` / `LB/RB`) costs 1 move only on elevated puzzles (`☾ 转月 (+1)`), and is **free (0 moves)** on flat puzzles (`◎ 视角 (免费)`).
4. **Full Keyboard + Mouse + Gamepad Support**: Xbox / PlayStation / Switch auto-switching glyphs, 0-cost Right-Drag / Right-Stick free 3D look, Scroll / LT·RT zoom, hold-to-rewind undo, full Gamepad-navigable settings sliders, and tuned haptics.
5. **Live 3D Courtyard Picture-in-Picture**: Real-time 3D pixel outer-island viewport when solving inside the Golden Courtyard.
