---
name: pixel3d-studio-pipeline
description: >-
  End-to-end Godot 4.8 + Blender 5.3 3D pixel-art game development workflow for Antigravity.
  Use when designing, building, modeling, synthesizing audio, playtesting, capturing screenshots,
  or visually auditing 3D pixel-art / voxel Godot projects in this workspace.
---

# 3D Pixel-Art Godot Studio Pipeline

## Non-Negotiable Production Gates

1. **Greybox First**: Never generate final 3D models, pixel textures, or music before the greybox playable loop passes static checks, headless gameplay unit tests, and automated playtest capture with `0` `SCRIPT ERROR`s.
2. **True 3D Pixel-Art Visual Contract**:
   - Render 3D scene into a fixed low-res `SubViewport` (`480x270`) displayed via `SubViewportContainer` (`stretch = true`, `texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST`).
   - Disable MSAA/TAA/FXAA on the pixel `SubViewport`; keep crisp silhouette contrast, stepped toon/quantized lighting, and `TEXTURE_FILTER_NEAREST` on all 3D albedo textures.
   - Grid-snap voxel/pixel models in Blender on a shared `0.125m` voxel unit (`1m = 8 voxels`), export `.glb` (`+Y Up`, applied transforms, flat/nearest shading).
3. **Zero Paid APIs Without Approval**: Use local Blender 5.3 headless Python / Blender MCP, local Pillow pixel texture generators, and local NumPy/WAV Chiptune synthesis. Ask the user with cost breakdown before calling any paid API (Scenario, Meshy, Tripo, Gemini/OpenAI image APIs).
4. **Automated Gameplay & Visual Verification Gate**:
   - Static check: `godot --path game --headless --check-only --script <script.gd>`
   - Import assets: `godot --path game --headless --import`
   - Headless logic tests: `godot --path game --headless --script res://tests/test_unit_gameplay.gd`
   - Real rendered capture & simulated playtest (macOS Metal, **never** combine `--headless` with `--write-movie`):
     `godot --path game --write-movie screenshots/run/frame.png --fixed-fps 30 --quit-after 300 res://tests/auto_playtest.tscn`
   - Inspect captured PNG keyframes via `read_file` to verify zero clipping, accurate proportions, clear lighting/shadows, readable HUD, and smooth combat/collection feedback. Iterate fixes whenever defects are found.
