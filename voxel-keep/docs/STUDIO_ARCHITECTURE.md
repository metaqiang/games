# AI 游戏工作室架构与多 Agent 分工规范

本文档融合借鉴 `Donchitos/Claude-Code-Game-Studios` 的层级化工作室协作思想与 `htdt/godogen`、`awesome-gamedev-agent-skills` 的工程门禁，针对 **Google Antigravity** 的子代理机制（`define_subagent` / `invoke_subagent`）进行原生化精简设计。

## 1. 九大核心角色与目录权责隔离

为避免并行子代理产生文件写冲突或接口不一致，全项目实行严格的**路径所有权 + 契约先行**机制：

| 层级 | 角色 | 对应子代理 / 负责人 | 专属文件目录 | 核心交付物 |
|---|---|---|---|---|
| 决策层 | **技术总监 (Tech Director)** | 主代理（协调者） | `AGENTS.md`, `docs/`, 全局集成 | 架构定型、门禁审查、合并冲突解决、最终视觉验收 |
| 策划层 | **游戏策划 (Game Designer)** | 主代理 / 策划文档 | `docs/GAME_DESIGN_BRIEF.md` | 核心循环、数值平衡、操作手感指标、验收用例 |
| 架构层 | **技术架构师 (Tech Architect)** | `godot_gameplay_engineer` | `game/project.godot`, `game/scripts/core/` | 物理层表、Autoload/信号协议、场景树规范 |
| 研发层 | **玩法开发 (Gameplay Dev)** | `godot_gameplay_engineer` | `game/scripts/entities/`, `game/scripts/ui/` | 角色控制、冲刺、近战、AI敌人、状态机、HUD |
| 研发层 | **关卡设计师 (Level Designer)** | `godot_gameplay_engineer` | `game/scripts/level/`, `game/scenes/` | 灰盒白模地形、跳跃间距、灯光引导、圣物点位 |
| 资产层 | **3D 建模师 (3D Modeler)** | `voxel_3d_artist` | `tools/blender_models/`, `game/assets/models/` | Blender 5.3 体素建模脚本、`+Y Up` `.glb` 资产 |
| 资产层 | **像素美术师 (Pixel Artist)** | `voxel_3d_artist` | `tools/art_gen/`, `game/assets/textures/`, `game/shaders/` | 16×16/32×32 最近邻像素贴图、像素化后处理/轮廓着色器 |
| 音频层 | **音频设计师 (Audio Designer)** | `chiptune_audio_designer` | `tools/audio_gen/`, `game/assets/audio/` | 本地程序化 8-bit/16-bit Chiptune BGM 与全套 SFX |
| 保障层 | **性能与 QA 测试 (Perf & QA)** | `qa_visual_inspector` | `game/tests/`, `tools/qa/` | 静态检查、无头逻辑单测、模拟操作录帧、视觉质检报告 |

## 2. 统一接口与信号契约（避免子代理冲突）

### 2.1 模型资产导出契约（3D 建模师 -> 玩法/关卡）
所有 `.glb` 资产导出至 `game/assets/models/`，原点固定在**模型底部中心 `(0, 0, 0)`**，面向 `-Z`（Godot 正前方），`+Y Up`，体素单位 `0.125 m`：
- `hero_knight.glb`：高 ~`1.50 m`（12 voxels），宽 ~`0.75 m`，原点在脚底中心
- `enemy_slime.glb`：高 ~`0.875 m`（7 voxels），宽 ~`0.875 m`，原点在底部中心
- `relic_ember.glb`：高 ~`0.875 m`（7 voxels），原点在几何中心（便于悬浮自转）
- `pillar_ruin.glb`：高 `3.0 m`，底面 `1.0 × 1.0 m`，原点在底面中心
- `torch_brazier.glb`：高 `1.375 m`，原点在底面中心
- `shrine_portal.glb`：高 `3.5 m`，宽 `2.75 m`，原点在底面中心
- `crate_voxel.glb`：边长 `1.0 m`，原点在底面中心

### 2.2 像素贴图契约（美术 -> 关卡/渲染）
导出至 `game/assets/textures/`，均为无损 PNG，在 Godot 材质中强制启用 `TEXTURE_FILTER_NEAREST`：
- `tex_stone_tile.png` (32×32)：古堡深蓝灰石砖（可无缝平铺）
- `tex_moss_tile.png` (32×32)：苔藓石板（高台/庭院边缘）
- `tex_wall_brick.png` (32×32)：古堡城墙砖块
- `tex_lava_ember.png` (32×32)：深渊余烬纹理

### 2.3 音频契约（音频师 -> 玩法）
导出至 `game/assets/audio/`，16-bit PCM WAV（44100 Hz，单声道/立体声，无爆音、淡入淡出防咔嗒）：
- `bgm_keep_loop.wav`：无缝循环 16-bit 地下城冒险 Chiptune BGM（约 16-24 秒循环）
- `sfx_jump.wav`：上扬方波跳跃音
- `sfx_dash.wav`：短促白噪+降频冲刺音
- `sfx_slash.wav`：利落斩击挥剑音
- `sfx_hit_enemy.wav`：命中史莱姆反馈音
- `sfx_enemy_defeat.wav`：史莱姆爆裂消除音
- `sfx_relic_pickup.wav`：清脆三和弦琶音拾取音
- `sfx_player_hurt.wav`：低频受击警告音
- `sfx_shrine_unlock.wav`：圣坛激活宏大琶音
- `sfx_victory.wav`：通关胜利号角旋律

### 2.4 核心信号契约（GDScript）
- `GameState`（或 `Main` 管理器）统一协调：`score_changed(score: int)`、`relics_changed(collected: int, total: int)`、`hp_changed(hp: int, max_hp: int)`、`shrine_unlocked()`、`game_won(elapsed: float, score: int)`、`game_over()`。

## 3. 四阶段开发流水线（严格门禁）

1. **Phase 1 — 灰盒原型（Greybox）**：仅用基础几何体实现全部移动、跳跃（土狼时间+预输入）、冲刺、剑击、史莱姆巡逻与击杀、5 枚圣物收集、圣坛解锁与通关/死亡重启循环。
2. **Phase 2 — 灰盒门禁验收**：静态类型检查 + 无头逻辑单测 + 模拟玩家操作跑通全流程并截屏验证。未通过前严禁批量产出美术与音频。
3. **Phase 3 — 并行资产生产**：同时派发 `voxel_3d_artist`（Blender 5.3 批量生成 `.glb` + Pillow 像素贴图）与 `chiptune_audio_designer`（NumPy 程序化 BGM + 9 个 SFX），然后集成至 Godot 场景并接入 3D 像素化 `SubViewport` 与点光源火把氛围。
4. **Phase 4 — 自动化运行测试与视觉反馈闭环**：运行 `godot --write-movie` 模拟完整实战局（标题页 -> 移动探索 -> 战斗斩杀 -> 收集圣物 -> 圣坛激活 -> 通关画面），逐帧视觉审查穿模、浮空、比例、阴影、像素锐度与 HUD 清晰度，发现缺陷即刻修复并复测。
