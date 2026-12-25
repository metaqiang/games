# AI Game Studio Persistent Rules (Codex / Antigravity / Godot 4.8 + Blender 5.3)

This workspace is a structured AI game development studio targeting **Godot 4.8 (GDScript, statically typed)** with **3D Pixel-Art / Voxel aesthetics**, backed by **Blender 5.3.1** (headless Python + `blender-mcp`), **Godot AI v4.6.2** (`addons/godot_ai`), and local asset validation.

---

## Project routing

- First identify the requested game. Use paths relative to its folder. Preserve user changes and saves. Never copy another game’s scene or data contract into this one.
- For **when-shadows-flow** read [its project rules](when-shadows-flow/AGENTS.md). Its native Godot scene, camera, resolution, shadow and puzzle tests supersede the Voxel Keep art, combat, physics and roguelike conventions below.
- Build When Shadows Flow from `when-shadows-flow/game/project.godot`. Use `build_sprout.py` and `build_icon.py` under `when-shadows-flow/tools/` for the 3D character and icon. Run `python3 when-shadows-flow/tools/export_macos.py` from the workspace root to package into `when-shadows-flow/build/`. The native build and checks are independent of browser tooling.
- For **voxel-keep**, keep the existing voxel, physics and balance rules.
- Codex setup, verified tool versions, failure modes and commands live in [docs/STUDIO.md](docs/STUDIO.md). Review [tools/studio/EDITOR.md](tools/studio/EDITOR.md) before editor use. The Gemini settings below only describe the other client. The Codex launcher uses its own project profile.
- Assign non-overlapping write scopes using the ten roles in tools/studio/agents. Keep one owner for each shared file. Use tools/studio/skills/<name>/SKILL.md for project additions if they are not yet available in the current client.
- Run python3 tools/studio/native_check.py --project <game> after changes. Isolate QA in disposable copies. A headless run verifies logic and coordinates. Record any missing graphics or hardware checks explicitly.

## 1. Environment & Toolchain Contract

- **Host Profile**: macOS (Apple Silicon M4, 10 cores, 16 GB Unified Memory, constrained disk check with df -h before large downloads).
- **Primary Engine**: Godot `4.8.stable` (`/opt/homebrew/bin/godot` -> `/Applications/Godot.app`). Single-engine workspace — do not install Unity or Unreal.
- **3D DCC**: Blender `5.3.1` (`/opt/homebrew/bin/blender` -> `/Applications/Blender.app`), with the local editor addon available on demand.
- **Global MCP Servers** (`~/.gemini/config/mcp_config.json`):
  - `godot-ai`: `/Users/metaqiang/.local/bin/uvx --from godot-ai==4.6.2 godot-ai attach --port 8642 --ws-port 9500`
  - `blender-mcp`: `/Users/metaqiang/.local/bin/uvx mcp-for-blender` (`BLENDER_HOST=localhost`, `BLENDER_PORT=9876`)
- **Workspace Skills** (`.agents/skills/`): Always **copy** (never symlink) skill directories inside `.agents/skills/` so Antigravity discovers them reliably.
- **Costs and audio**. Obtain the user's approval for any paid API after explaining expected charges. Use local tooling for builds, previews and model checks. Preserve authorized audio assets. Use Sound by default for new music and effects. Do not synthesize music in code or fetch protected recordings.

---

## 2. Non-Negotiable Production Gates

1. **Greybox First (No Premature Art)**:
   - Always implement and prove the complete core gameplay loop using greybox primitives first (controls, camera, physics/collisions, combat/interaction, collectibles, win/lose/restart loop, HUD).
   - **Forbidden**: Generating final 3D models, pixel textures, shaders, or music before greybox passes static type checks, headless unit tests, and automated playtest capture with zero `SCRIPT ERROR`s.
2. **Real Execution & Visual Inspection Gate**:
   - Every playable milestone MUST be run in Godot 4.8 with simulated player inputs and real Metal frame capture (`--write-movie`, **never** combined with `--headless` on macOS).
   - Inspect captured PNG screenshots directly to check for: mesh clipping, floating/sunk feet, broken scale proportions, lighting/shadow defects, pixel shimmer/blur, unreadable HUD, or collision mismatches.
   - Proactively fix every detected defect and re-capture until visually clean.

---

## 3. Studio Agent Division & Ownership Boundaries

When orchestrating parallel subagents, enforce strict directory ownership to prevent merge conflicts:

| Studio Role | Owned Paths | Primary Responsibilities |
|---|---|---|
| **Game Designer (策划)** | `docs/GAME_DESIGN_BRIEF.md` | Core loop, controls, pacing, difficulty tuning, acceptance criteria |
| **Technical Architect (技术架构)** | `AGENTS.md`, `game/project.godot`, `game/scripts/core/` | Scene architecture, autoload/signal contracts, physics layers, coding rules |
| **Gameplay Programmer (玩法开发)** | `game/scripts/entities/`, `game/scripts/ui/` | Player controller, combat, AI enemies, collectibles, state machine, HUD |
| **Level Designer (关卡设计)** | `game/scripts/level/`, `game/scenes/` | Greybox blockout, platforming spacing, sightlines, lighting & pacing |
| **3D Voxel Modeler (3D建模)** | `tools/blender_models/`, `game/assets/models/` | Blender 5.3 voxel models (`0.125m` grid, `+Y Up`, `.glb`), applied transforms |
| **Pixel Art Director (美术)** | `tools/art_gen/`, `game/assets/textures/`, `game/shaders/` | 16x16/32x32 nearest-neighbor pixel palettes/textures, 3D pixelation viewport & toon/outline shaders |
| **Audio Designer (音频)** | `tools/audio_gen/`, `game/assets/audio/` | Rights checks, island soundtracks, effects, timing, mix and mute controls |
| **Numerical Balance Designer (数值策划)** | `game/data/balance_config.json`, `tools/balance/` | Single-source JSON formulas, headless Monte Carlo simulation, curve charts & CI balance gates |
| **Performance Engineer (性能优化)** | `game/project.godot`, `game/scripts/` | Primitive colliders (never trimesh on GLBs), draw-call hygiene, 60 FPS budget |
| **QA & Visual Inspector (质量测试)** | `game/tests/`, `tools/qa/` | Headless unit tests, simulated input playtest bot, `--write-movie` capture & visual audit |

---

## 4. Unified Technical & Art Standards

### Directory & Naming Conventions
- **Files & Folders**: `snake_case` everywhere (`player_controller.gd`, `enemy_slime.tscn`, `hero_knight.glb`).
- **Node Names**: `PascalCase` (`Player`, `HitboxArea`, `PixelViewport`, `SunLight`).
- **GDScript Classes**: `PascalCase` (`class_name PlayerController`), variables/functions `snake_case`, constants `SCREAMING_SNAKE_CASE`, signals past-tense (`relic_collected`, `player_damaged`, `shrine_unlocked`).
- **Physics Layers** (canonical):
  - Layer 1 (`1`): `world` (static terrain, walls, platforms)
  - Layer 2 (`2`): `player`
  - Layer 3 (`4`): `enemy`
  - Layer 4 (`8`): `pickup_interact` (relics, shrine trigger)
  - Layer 5 (`16`): `hitbox` (sword slash, hazard zones)

### GDScript Static Typing & Godot 4.8 Safety Rules
- Statically type all variables, parameters, and return types; avoid ambiguous `:=` on untyped `load().instantiate()`, `clamp`, `lerp`, `abs` (use explicit types or `clampf`/`lerpf`/`absf`).
- Always run `godot --path game --headless --check-only --script <path>` on modified scripts.
- Because GDScript runtime `SCRIPT ERROR` exits with code `0`, ALWAYS grep test/capture logs for `SCRIPT ERROR` and `ERROR:`!
- Never set `create_trimesh_shape()` on imported `.glb` meshes; always pair `.glb` visuals with primitive `BoxShape3D`/`CapsuleShape3D`/`CylinderShape3D` colliders.
- Keep `game/screenshots/.gdignore` intact so Godot never imports capture frames as game textures.

### Voxel Keep 3D Pixel-Art Visual Contract
- **Voxel Scale**: `1 voxel = 0.125 m` (`8 voxels = 1.0 m`). Character height ~`1.5 m` (`12 voxels`).
- **Pixel Render Target**: Render 3D world into `SubViewport` at `480x270` (`msaa_3d = DISABLED`, `screen_space_aa = DISABLED`) stretched cleanly to `1280x720` via `SubViewportContainer` with `texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST`.
- **Textures, Pixel Font & Pixel UI**: All 3D albedo textures use `BaseMaterial3D.TEXTURE_FILTER_NEAREST`; ALL UI panels, buttons, icons, hearts, blessing cards, and Boss bars use 9-slice `TEXTURE_FILTER_NEAREST` pixel-art sprites (`game/assets/ui/`) paired with a true Chinese+English pixel font (`game/assets/fonts/ark_pixel_12px_zh_cn.ttf`, `FONT_ANTIALIASING_NONE`) — zero anti-aliased smooth system fonts or flat vector mixels.
- **Data-Driven Roguelike & Seed Contract**: All numerical balance parameters live in `game/data/balance_config.json` and MUST pass `python3 tools/balance/simulate_balance.py` after every change. Every Roguelike run is 100% deterministic from its Run Seed (`BalanceDB.hash_seed_string`), defaults to Simplified Chinese (`zh`) with live English toggle (`L` / Gamepad `Y` / HUD button), and supports full Keyboard+Mouse and Gamepad (`A/B/X/Y/LB/RB/Start/Select` + Stick/D-Pad + Haptics).
- **Camera**: Elevated isometric/3/4 perspective (`FOV ~28°-32°` or Ortho) with smooth follow and gentle hit-shake, guaranteeing zero floor clipping and high silhouette readability.
