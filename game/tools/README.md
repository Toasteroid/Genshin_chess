# game/tools 目录说明

| 路径 | 内容 |
|---|---|
| `editor_src/` | 地图编辑器源：editor_template.html / styles.css / shell.html / app_*.js / editor_core.mjs / editor_render.mjs |
| `mapgen/` | 地图生成算法（mapgen.mjs）、家具清单、命令行与妖精村生成脚本 |
| `sync/` | 数据同步（素材清单、单位名册、家具清单、调参器预设、地块颜色） |
| `tests/` | 全部 Node 测试（mapgen/editor/DOM/架构/文档/单位技能/调参器） |
| `godot_tools/` | Godot headless 工具（门烘焙、地图预览、碎石切分、10 局对拍、10 局验证） |
| `asset_tools/` | 资源处理（黑底透明化）与历史几何数据 |

根目录只保留入口与生成物：

- `build_map_editor.mjs` / `watch_map_editor.mjs`（打包编辑器）
- `map_editor.html`（生成物，双击即开）
- `pawn_tuner.html`（小人调参页）
- `run_all_tests.ps1`（Godot 全量并行）

常用命令：

```bash
node game/tools/build_map_editor.mjs
node game/tools/tests/test_mapgen.mjs
node game/tools/tests/test_editor_core.mjs
node game/tools/tests/test_editor_render.mjs
node game/tools/tests/test_map_editor_dom.mjs
node game/tools/tests/test_editor_godot_e2e.mjs   # 真导出 → Godot 全链路
node game/tools/sync/sync_editor_assets.mjs
godot --headless --path game -s res://tools/godot_tools/flow_snapshot.gd -- compare res://tests/fixtures/battle_flow_10.json
```
