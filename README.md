# Games

两个独立的 Godot 4.8 桌面游戏，共用开发工具和自动化测试入口。

| 游戏 | 核心玩法 | 工程目录 |
| --- | --- | --- |
| [影子会流 · When Shadows Flow](when-shadows-flow/docs/GAME_DESIGN_BRIEF.md) | 推动水晶、转动小岛，让影子化水灭火。共 10 岛 50 关。 | [when-shadows-flow/game](when-shadows-flow/game/) |
| [像素古堡 · Voxel Keep](voxel-keep/docs/GAME_DESIGN_BRIEF.md) | 回溯后穿过传送门，与沿原路前进的残影合围敌人。 | [voxel-keep/game](voxel-keep/game/) |

## 本地运行

在 Godot 4.8 中导入对应目录的 `project.godot`，或在仓库根目录执行以下命令。运行另一款游戏时把 `when-shadows-flow` 换成 `voxel-keep`。

```sh
game=when-shadows-flow
godot --headless --path "$game/game" --import
godot --path "$game/game"
```

## 回归测试

```sh
python3 tools/studio/native_check.py
```

测试在临时副本中运行，存档与正式游戏隔离。可加 `--project when-shadows-flow` 或 `--project voxel-keep` 单独运行。资源重建、画面检查和桌面打包命令见[开发与验收文档](docs/STUDIO.md)。
