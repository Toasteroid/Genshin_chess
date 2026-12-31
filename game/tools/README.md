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

## 地图素材使用频率看板（2026-12-31）

测试调度台右上角「地图素材」视图，与测试调度视图合并在同一个服务器（`test_scheduler.mjs` 默认 8787 端口）中，按多文件方式拆分为数据源、后端路由、HTML 壳、独立 CSS 与独立 JS：

- 数据源：`map_asset_usage.mjs`。读取 `data/campaign/campaign.json` 的正式关卡，解码 `terrain / grass / trees / debris / walls / filth` 各层 RLE，并把 `props[].pieces[]` 逐片计入家具；按实际出现次数排序（调色板声明但未铺设的不计）。结构错误显式抛 `MapAssetUsageError`，缺失素材进入 `missing_assets` 与 KPI。
- 后端：`test_scheduler_server.mjs` 提供 `GET /api/map-assets`、`GET /api/map-assets/stream`（SSE，`fs.watch` 监视 `data/maps`、`data/campaign`、`content_manifest.json` 与地图素材目录，变更后推送 `map_assets` 事件）、`GET /api/map-assets/image?path=res://...`（只服务扫描结果中的素材路径）。
- 多文件前端：`test_dashboard.html`（视图切换 tab + `#assetsView` 容器）、`test_dashboard.js`（视图切换与 URL hash 恢复）、`map_assets_dashboard.css`、`map_assets_dashboard.js`。沿用测试调度台的暗色金/霜蓝设计令牌，支持搜索、分类、32px 筛选、排序、TOP 8 优先级、排行表格、粘性详情、关卡覆盖与实时重连状态。
- CLI：`node game/tools/map_asset_usage.mjs` 输出 Top 20 摘要；`--json` 输出完整 JSON 快照。
- 守卫：`node game/tools/tests/test_map_asset_usage.mjs`（36 项：真实仓库排序/计数/元数据、合成地图 RLE 与缺失素材、多文件静态契约、API/缩略图/SSE 实时更新）。

## avatar_head_crop.py（2026-12-27）

头像头部自动裁切：YOLOv11n 头部检测 + YuNet 多尺度人脸兜底 + cascade/alpha 兜底 → 统一构图的 `avatar_pic`（头部落在行动轴顶部 62% 内）与 `avatar_circle`（贴脸圆头像）512/256 输出，并写入 `game/data/ui/avatar_heads.json`。

- 预览：`D:\Python\python.exe game/tools/avatar_head_crop.py`
- 应用：`D:\Python\python.exe game/tools/avatar_head_crop.py --apply`
- 需要系统 Python 的 `opencv-python`、`onnxruntime`、`numpy`、`Pillow`；模型缓存在 `_vendor/avatar_head_models/`（自动下载并校验 SHA256，不入库）。
- 详见 `doc/头像自动裁切_头部检测方案与记录.md`。

## ui_glass_mask.py / ui_glass_mask_selftest.py（2026-12-27）

局内「长方形花边包线」玻璃素材的离线处理：反向泛洪判定包线内区（含 1–2px 断点自动补全；四周虚拟 1px 透明外圈，包线可贴画布边缘；闭合失败/旧不透明底板显式报错）+ 欧氏距离变换 SDF，输出 `*_glassmask.png`（R=轮廓覆盖率、G=SDF 编码、B=补全带）与 meta JSON。配合 `doc/局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md` 的 `BattleGlass` 模块使用。

- 生成遮罩：`D:\Python\python.exe game/tools/ui_glass_mask.py <border.png> --out <mask.png> --meta <meta.json> [--preview preview.png] [--threshold 16] [--close-max 3] [--sdf-range 32]`
- 自测：`D:\Python\python.exe game/tools/ui_glass_mask_selftest.py`（8 项：闭合框 / 微缝环 / 1.6px 断口补全 / 宽断口显式失败 / 旧实心底板 / 贴边失败 / SDF 符号等）
- 依赖系统 Python 的 `Pillow`、`numpy`、`scipy`；不触碰运行时，不改素材像素本身（只读素材、写遮罩与元数据）。
- 规则：中心必须被围住；内部全透明（旧不透明素材会被识别为“无内部”而拒绝）；导出到最终显示尺寸后重新跑一次遮罩（不要缩放遮罩）；遮罩/meta 放在 `game/data/ui/glass_masks/`（不放进 `assets/ui` 美术目录，避免“所有 PNG 必须登记目录”守卫冲突）。
- 导出（候选 → 裁透明边 + **四周透明留边 --padding 8（默认，禁止 0）** + 预乘 Alpha Lanczos 缩放 + 遮罩/meta 一条命令）：`D:\Python\python.exe game/tools/ui_glass_export.py <candidate.png> --size 1024x160 --out-border <final.png> --out-mask game/data/ui/glass_masks/<name>_glassmask.png --out-meta game/data/ui/glass_masks/<key>.json`。`ui_glass_mask.py` 对触及画布边缘的包线写入 `touches_canvas_edge` 与 warnings（违反 §8 留边规则）；储备角色线素材放 `assets/ui/button/lines/<line>/` 与 `data/ui/glass_masks/lines/<line>/`。
- 填充透明度：深色花边内部使用 BattleStyle 的浅烟玻璃 token（`GLASS_PALETTES`：tint_strength 0.32 / glass_floor 0.18 / dimming 0.02，卡面 glass_floor +0.03；有效着色约 44% vs 旧 78%，约 64% 背景可见），并给星白文字加深墨描影；三线同步。
