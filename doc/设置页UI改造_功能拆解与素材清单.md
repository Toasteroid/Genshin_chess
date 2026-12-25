# 设置页 UI 改造：斜向瀑布按钮、U05 背景与实现记录

> 日期：2026-12-25
> 状态：**已实装并通过最终门禁**（见 §七；旧方案审核图保留作过程记录）。
> 范围：主页「设置」进入的设置页；只改视觉、布局和交互呈现，不改分辨率档位数据、默认档位、`DisplaySettings` 应用链路与状态所有权。
> 回滚点：设置页动工前已提交 git commit **`421afd1c`**（继续游戏页三栏档案簿那一轮；不包含本轮设置页改动）。
> 实装预览：`doc/设置页UI改造_实装预览.png`（1920×1080 实际引擎渲染，当前档 1920×1080；sha256 `3bd399a988df9ec7b27609dd3137c58b94b1ee42e770f7378e3b4972d359ed53`）。
> 历史方案图：`doc/设置页UI改造_方案预览.png`（斜向排布审核轮：U01 临时占位、按钮字体当时暂用无衬线；最终以实装预览为准）。

![设置页实装预览](设置页UI改造_实装预览.png)

---

## 一、用户确认与最终设计

| 议题 | 用户确认 / 最终结果 |
|---|---|
| 按钮素材 | 复用 `geo.route_button` normal / hover 整图，不追加设置专用四态；设置页与选关页路线按钮同一套「华丽平行四边形 + 六角雪花 + 冰花/曲线」 |
| 排布 | 4 行 × 2 列，共 7 个分辨率档位 + 右下「返回主页」；每行整体左移，按用户反馈改为「右上 → 左下」斜向瀑布 |
| 背景 | 用户选「雾面旧钟面与雪窗，雪庭远景点」；U05 生图后选 **候选 2（img-01）** |
| 字体 | 用户追加要求：右侧按钮字体放大，并与左侧统一为同款艺术字 → 全部按钮统一 **思源宋体 SemiBold 28px** |
| 版式预览 | 用户确认斜向排布「采用这版斜向排布，开始做」 |

### 1.1 最终版面

- 复用 `geo.sheet` 的 1728×920 半透明晨雪书页与共享 `ScreenFrostFrame`：四边结霜，底边贴屏幕；背景为 **U05**。
- 左侧书脊：`SETTINGS` 小标、宋体标题「设置」、英文副题 `DISPLAY & WINDOW`、细线、「当前分辨率」与大号当前值（如「1920 × 1080」）；4:3 / 5:4 档位的比例后缀在下方以小字显示。
- 顶部仅为「窗口分辨率」标题与提示「设计分辨率 1920 × 1080，界面按比例缩放」；点击后同一行更新为成功 / 失败文案。
- 8 枚按钮固定显示 600×150（原图 4:1，不九宫格拉伸），排布为 4 行 × 2 列：行起点 x = 420 − row×38，y = 150 + row×168，列间距 24；即从上到下每行左移 38px，形成右上到左下的斜向瀑布。顶部标题与第一行对齐 x=420。
- 界面静态文案无「·」「|」分隔符，不用斜杠拼标题，不写「每行 / 共 / 空格」等冗余计数。
- 没有新增音量、文字速度、全屏等设置类别；没有搜索、滚动、下拉、删除确认等本页不存在的功能。

### 1.2 按钮状态

| 状态 | 合成方式 |
|---|---|
| 普通档位 | `geo.route_button` normal 整图；hover 用 hover；按下暂复用 hover |
| 当前档位 | `geo.route_button` hover 整图 + `kit.icon.check` 冰蓝勾 + 左书脊当前分辨率；current 仍可点击（沿用旧行为） |
| 焦点 | 共享 `geo.focus_ring` |
| 返回主页 | 同族 normal / hover 整图 + `kit.icon.back`；位于右下格，与其他按钮等大 |

- 旧版当前档位靠按钮文字追加「　（当前）」后缀，现已改为独立勾标记 + 左侧当前值，不再出现在按钮标签里。
- 所有档位标签仍来自 `settings.json` 的 `label`，当前档位唯一来源 `DisplaySettings.get_saved_id()`。

---

## 二、保留的功能与契约

| # | 契约 | 实装状态 |
|---|---|---|
| 1 | 读取 `data/ui/settings.json` 的 7 个分辨率档位，保持顺序 | 按配置循环建按钮，`test_settings_page` 守 7 个 id 与 label 顺序 |
| 2 | 当前档位来自 `DisplaySettings.get_saved_id()`，本页不保存第二份状态 | `_refresh_current()` 每次重新读取；状态所有者未变 |
| 3 | 点击档位 → `DisplaySettings.save_choice(id)` + `DisplaySettings.apply(window, id)` | `_on_resolution_pressed()` 保持原顺序；成功后当前标记、左侧当前值与提示同步刷新 |
| 4 | 成功提示「已切换到 <id>」；超屏夹取写明原因；失败显示「切换失败：…」并走 `Reject.warn` | 保留成功/夹取/失败文案；失败由 `Reject` 双通道记录；`_report_display_result()` 为唯一提示出口 |
| 5 | 返回主页 | 读取 `home_scene` 并 `change_scene_to_file`；空地址/切场景失败写 `push_error` 与页面提示，不静默 |
| 6 | 视口自适配 | 书页 + 斜向瀑布均在 1920×1080 基准内；`test_ui_aspect` 继续覆盖 welcome/home/settings/level_select 四页 |

- 未修改 `DisplaySettings`、`SaveService`、`SaveStore`、`settings.json` 的分辨率数据。
- 未修改 `geo.route_button_normal/hover.png` 的字节；仅更新集中素材清单里它的用途与 `settings` 标签。

---

## 三、实装改动文件

| 文件 | 改动 |
|---|---|
| `game/scripts/ui/settings_page.gd` | 重写为三栏文献风页面：U05 背景、书页/左书脊、斜向瀑布按钮、当前勾标记、当前值当前摘要、共享结霜；保留 `DisplaySettings` 唯一链路 |
| `game/scenes/ui/settings.tscn` | 精简为根 Control + 脚本；节点全部由页面创建 |
| `game/assets/ui/kit/ui_bg_settings.png` | 新 U05 背景（2560×1440）与 `.import` |
| `game/data/ui/ui_asset_catalog.json` | 新增 `kit.background.settings`；`geo.route_button` 补 `settings` 标签/用途；计数 102→**103 key**、130→**131 文件** |
| `game/tests/test_settings_page.gd` | 新 18 项守卫（详见 §五） |
| `game/tests/test_ui_asset_catalog.gd` | U05 provenance/sha256/尺寸与 route button `settings` 标签守卫；22→**24 项**通过 |
| `doc/设置页UI改造_方案预览.png` | 斜向排布审核图，保留作过程记录 |
| `doc/设置页UI改造_实装预览.png` | 最终真实渲染预览 |
| 本文件 + README / BUILD / AGENTS / 目标清单 / 盘点 / 交接 / CHANGELOG / DECISIONS | 同步计数、状态与决策 |

---

## 四、U05 设置页背景与素材 provenance

| 字段 | 内容 |
|---|---|
| 编号 / key | U05 / `kit.background.settings` |
| 文件 | `res://assets/ui/kit/ui_bg_settings.png` |
| 生成 job | `imy368uhla1a093`（`U05 设置页背景整图（人工审核）`），2 候选 |
| 用户选择 | **index 1 / `out/img-01.png`**（人工审核通过）；index 0 保留在 job 中未入库 |
| 尺寸 / 格式 | 2560×1440 PNG RGBA；不透明满幅背景；无文字/人物 |
| 来源 sha256 = 入库 sha256 | `599768e18519a0aec5e8333f7b722b2c2143cfc60e6ed1eb7ee8f73df77efc66` |
| 模型 / 审核 | `doubao-seedream-5-5-261028`；manual；人工选择 #1 |
| 参考 | 已通过 U04（雪窗静室材质/色调）+ 选关 U01（雪庭远景/冷蓝色调） |
| 方向 | 雾面旧钟面与雪窗，雪庭远景点；中央半开窗、雪庭松树更清楚，右上钟面霜纹更明显 |

- U05 图片是经 `game_material` image 管线整图生成的；入库只做了原候选复制，未手拼、未本地改色或合成。
- 旧按钮 normal `sha256 36e54ac2…`、hover `sha256 bf610331…` 不变；未追加 `kit.settings_option`。
- 未通过候选与原始 job 目录按规范保留，不删除。

---

## 五、测试与验证

### 5.1 新增守卫 `test_settings_page.gd`（18 项）

1. 7 个档位按 `settings.json` 顺序生成，按钮文字直接来自 `label`，当前档不再拼「（当前）」。
2. 页面只有 7 个档位 + 返回主页共 8 枚按钮。
3. 8 枚按钮统一使用第 1.2 节状态与思源宋体 28px。
4. 4×2 斜向瀑布布局：600×150，行起点 x = 420 − row×38，y = 150 + row×168；全部在 1728×920 书页内。
5. U05 背景已实际接入 `Backdrop`（2560×1440）；共享结霜为上层、底边贴屏。
6. 初始当前 1920×1080 时唯一勾标记、左侧当前值、初始提示；静态文案无「·」「|」/斜杠与废话计数。
7. **真实鼠标点击 1280×960**：保存偏好、真实应用、唯一当前标记迁移、按钮当前态 normal 用 hover 整图、左书脊当前值更新为「1280 × 960（4:3）」、玩家可见提示以「已切换到 1280x960」开头。
8. 失败反馈：`_report_display_result()` 写「切换失败：…」并同时进 `Reject`（范围 `设置:分辨率`），验证 HUD + 日志两处都有。
9. **真实鼠标点击返回主页**（不使用假回调）后真的切到 `home.tscn`。

- 测试会先备份 `user://display.cfg` 原始字节与窗口尺寸，结束后恢复，避免污染玩家预置；U05 候选、页面预置等由后续检查独立验证。
- 面板/按钮/字体/文案/背景的真实引擎渲染已核对：`doc/设置页UI改造_实装预览.png`（1920×1080，当前档 1920×1080）。
- `test_ui_aspect` 四档视口守卫 61 项通过，继续覆盖 settings 页。
- `test_ui_asset_catalog` 24 项通过（含 U05 provenance/sha256/尺寸；route button `settings` 标签）。
- 保存/路线按钮的既有测试不因本页改动而改变；没有新增/删除存档数据面与触发者。

### 5.2 指纹

- 新素材、catalog 与测试夹具改动后**重签四卷指纹**（`volume_fingerprint.gd -- save res://tests/fixtures/volume_fingerprints.json`）：
  - shared `f240482911fa6f1ceb6dafda5df2771f798721177f643026f4f5dbd2f1865d2d`
  - vol1 `c6435dc4dd67af93e76430afc76faf827df17dcece1a51cba486333345b3e2d6`
  - vol2 `74d1c5b208eb39695c5d15ff6e8a48961d2ee580a6d10c386df06b07e52f76e9`
  - vol3 `a1b5ea42647a60d395c78e31004acb74acae2970eec9bc108e9e9eaf1bfa274e`
- `volume_digest compare` 42/42 不变。

### 5.3 最终门禁

- `check_volumes.ps1 -Scope shared` **PASS（230s）**：章节隔离审计 0 违规、内容指纹 4/4、战斗+剧本 digest 42/42、战斗核心对拍 71/71、存档 20 局对拍 20/20、大地图 parity 11/11；全量 **244 套件 / 9,728 断言 / 0 失败 / WALL 101.9s**；ARCH_GUARD=PASS、COMMIT_GUARD=PASS、SMOKE_EXIT=0。
- 文档完整性见 §七（最终记录）。

---

## 六、边界与未做

- 没有为路线按钮生成专用 current / pressed 整图；当前与按下仍复用 hover（路由页本身亦如此），本轮已由用户确认复用方案。
- 没有新增其他设置类别与控件（音量、文字速度、全屏、搜索、滚动等）。
- 没有修改选择/图鉴页面，也没有修改路线按钮 active/focus；这些仍是后续工作。
- 没有对 `DisplaySettings` 增加测试专用路径或新数据面；设置页测试通过备份/恢复真实 `user://display.cfg` 实现隔离。

---

## 七、最终验证记录

- **共享门禁** `powershell -NoProfile -File game/tools/check_volumes.ps1 -Scope shared`：**PASS（230s）**；章节隔离审计 0、内容指纹 4/4、战斗+剧本 digest 42/42、战斗核心对拍 71/71、存档 20 局对拍 20/20、大地图 parity 11/11。
- **全量套件**：**244 套件 / 9,728 断言 / 0 失败 / WALL 101.9s**；ARCH_GUARD=PASS、COMMIT_GUARD=PASS、SMOKE_EXIT=0。
- 单套/相关：`test_settings_page` 18、`test_ui_aspect` 61、`test_ui_asset_catalog` 24（均通过）；全量中的上述守卫全部绿。
- **四卷指纹**重签后与 fixture 一致（见 §五）；`volume_digest` 42/42 不变。
- 文档完整性 `node game/tools/tests/test_doc_integrity.mjs`：**33/33** 通过。
- 预览/测试资产临时件：`_tmp_settings_actual.*`、`_tmp_settings_gate.log`、`_tmp_add_settings_catalog.py` 等已清理，不入库；U05 未通过候选和原 job 保留。
