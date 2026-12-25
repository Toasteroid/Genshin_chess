# 继续游戏页 UI 改造：落地记录、素材清单与验收（已实施）

> 日期：2026-12-25
> 状态：**已实施并通过本轮回归**。`saves.tscn` / `saves_page.gd` / `saves_result_row.gd` 已改为三栏「斜向档案簿」；U04、U51–U54、U30/U31、U38–U41 共 11 张新素材已走 `game_material` 整图管线并接入 `ui_asset_catalog.json`；50 个槽位全部可见；左侧保留「03 / 50」。
> 范围：主页「继续游戏」与战斗暂停菜单「读取存档」共用的存档页。只改视觉、布局与交互呈现，不改存档语义、状态所有者与 `SaveSearch` 排序口径。
> 实装预览：`doc/继续游戏UI改造_实装预览.png`（实际 `saves.tscn` 的 1920×1080 真实渲染，不是线框稿）。
> 历史草稿：`doc/继续游戏UI改造_页面草稿.png`（用户批准的结构稿，保留作审计）。
> 用户口径：界面文案不使用「·」「|」分隔符，不用斜杠拼标题，不写「空槽 47」「每行 5 格」「共 50 格」这类可由画面推导的重复信息；四边复用 `ScreenFrostFrame` 结霜，底边贴屏幕最下方；左侧「03 / 50」和原来一样保留。

![继续游戏页实装预览](继续游戏UI改造_实装预览.png)

---

## 一、最终页面结构

### 1.1 入口与角色

- 主页「继续游戏」→ `res://scenes/ui/saves.tscn`；配置在 [home.json](../game/data/ui/home.json) 的 `continue_scene`，入口守卫见 [test_home_continue.gd](../game/tests/test_home_continue.gd)。
- 战斗暂停菜单「读取存档」→ 同一个 [saves.tscn](../game/scenes/ui/saves.tscn)（[battle_save_coordinator.gd](../game/scripts/ui/battle/battle_save_coordinator.gd) 的 `load_save`）。
- 本页只做浏览存档 → 读档 → 管理与返回，不新增「保存到此槽」。

### 1.2 最终节点树（运行时由 `saves_page.gd` 构建）

```
Saves
├─ Backdrop                         U04 整页背景（keep-aspect-covered）
├─ PageCenter
│  └─ Sheet                         geo.sheet 1728×920，居中 (96,80)
│     └─ SheetBody
│        ├─ TitleRail               左侧书脊：Kicker、PageTitle、Subtitle、UsedCountLabel/Value/Suffix、BackButton
│        ├─ SlotHeader              「存档槽」
│        ├─ SlotGrid                5 列 × 10 行，50 张 SavesSlotCard，全部直接铺在书页内
│        ├─ StatusDot / Status      底部状态行
│        ├─ SearchHeader            「检索与管理」
│        ├─ SearchEdit              LineEdit，套 kit.input
│        ├─ SortIcon / SortLabel / SortTimeButton / SortNameButton
│        ├─ ResultTitle             「搜索结果：N 个」
│        └─ ResultScroll
│           ├─ ResultList            VBoxContainer，行 = SavesResultRow
│           └─ ResultScrollBar       VScrollBar，轨道/滑块三态套 kit.scroll_*
└─ FrostFrame                       ScreenFrostFrame，全屏最上层，鼠标穿透
```

主要代码：
- [saves_page.gd](../game/scripts/ui/saves_page.gd)：布局、槽位重建、检索/排序、改名/删除入口、状态栏、读档。
- [saves_slot_card.gd](../game/scripts/ui/saves_slot_card.gd)：纯表现槽位卡（Button 子类）；四态皮肤走 `kit.save_slot`，文字由 Label 叠加，不烘焙进图片。
- [saves_result_row.gd](../game/scripts/ui/saves_result_row.gd)：右侧检索 ledger 行；默认显示名字、章节与时间、继续/改名/删除按钮；真实点击「改名」后进入行内输入 + 确定/取消。
- [saves.tscn](../game/scenes/ui/saves.tscn)：只保留根节点与脚本，其余由页面构建。
- [ui_style.gd](../game/scripts/ui/ui_style.gd)：新增 `kit_save_slot_style`、`apply_save_slot_button`、`kit_input_style`、`apply_kit_input`、`kit_scroll_track_style`、`kit_scroll_grabber_style`。
- [ui_asset_catalog.json](../game/data/ui/ui_asset_catalog.json)：5 个新 key、11 张新图、逐张 provenance。

### 1.3 最终版式坐标（书页内部坐标）

| 区域 | 位置 / 尺寸 | 内容 |
|---|---|---|
| 全屏背景 | 1920×1080 | U04 雪窗下的旧桌/信匣；无文字 |
| 中央书页 | 1728×920，书页内边距 56/44 | `geo.sheet`，四边叠 `ScreenFrostFrame` |
| 左书脊 | x=56，宽约 300 | `CONTINUE` 小标；标题「继续游戏」；英文副题；「已使用存档」+ 大号 `03` + `/ 50`；「返回主页」 |
| 中间：存档槽 | 左上 (396, 90)，790×712 | 5 列 × 10 行；卡 148×64；列距 10、行距 8；全部直接显示，无滚动 |
| 右侧：检索与管理 | 左 1218，宽 454 | 搜索框 454×44；排序图标/「排序」+ 两枚 geo 按钮 132×36 / 114×36；分隔线；结果标题；结果区 454×574 |
| 底部状态 | 左 396，y=830 | 共享的小菱形状态点和状态文字 |
| 四边结霜 | 全屏 | 共享 `ScreenFrostFrame`；底边与屏幕底完全重合 |

### 1.4 关键交互与语义（已实施）

1. 已用槽卡整卡点击 = 现有 `resume_slot(slot)`；有 `battle` 快照进战场，否则进选关页；`BattleRequest` 唯一入口不变。
2. 空槽卡 `disabled` 且只显示槽号与「空槽」，不产生点击；`enabled_slots()` 语义不变。
3. 搜索框文本变化即 `apply_search()`；唯一口径仍为 `SaveSearch`。搜索关键字、排序、槽位号都不改变网格的物理顺序。
4. 排序从 `OptionButton` 换成「按保存时间 / 按存档名」两枚几何按钮；选中态 primary，未选中 secondary；排序状态只属于本页；搜索和排序仍共用 `SaveSearch`。
5. 结果行默认显示 `名字`、`章节，时间` 与「继续」「改名」「删除」；点「改名」后该行进入行内输入 +「确定」「取消」。改名成功刷新槽位与结果，只改 `name`，不动 `updated_at`；空名被拒并双通道反馈。
6. 删除仍按现状**直接删除**，未新增确认弹层，保持旧交互语义。
7. 状态栏：初始提示「选择已有存档继续游戏」；改名/删除成功、空名拒绝、删除失败、搜索无结果都有页面文案；槽位读档失败也补上了状态栏反馈（原缺口已修）。
8. 焦点：槽位卡、排序按钮、行内按钮均可用 Tab 聚焦；焦点环复用 `geo.focus_ring`。
9. 已使用数由 `SaveStore.list_slots()` 的真实槽位数量计算；空查询时按时间列出全部已用存档；清空没有匹配的关键词后状态栏回初始提示。

### 1.5 明确保留 / 不改

- 公开行为：`slot_button_count()`、`enabled_slots()`、`resume_slot(slot)`、`sort_mode()`、`search_rows(query, sort_by)`、`apply_search()`、`rename_slot(slot, name)`、`delete_slot(slot)`、`status_text()`。
- 结果行测试接口改名适配为：`result_slot_at`、`result_name_edit`、`result_resume_button`、`result_rename_button`、`result_delete_button`，并新增 `result_confirm_button`、`result_cancel_button`、`result_rename_row`。
- **50 槽 continue 页保持 50**；战斗内 `SaveSlotPicker` 的 `SLOT_COUNT = 10` 不在本次范围内，未改动。两者的历史不一致在本文件与交接中已明确标注。
- 删除确认、槽位缩略图、批量管理、保存入口不在本次范围。
- 未改 `SaveService` / `SaveStore` / `SaveSearch` / 章节内容 / 战斗逻辑。

---

## 二、功能拆解与改版原则（定稿）

### 2.1 一句话核心

> 一页看清 50 个物理槽位，点一张卡继续；右侧按名字/时间检索、排序、改名、删除。

### 2.2 三栏分工

- 左书脊：身份（继续游戏）、汇总（已使用存档 03 / 50）、返回。
- 中间：固定 5×10 的物理槽位，所有人一眼看到全部 50 槽。
- 右侧：可管理的已用存档集合，可按搜索词和排序重排；名字、章节、时间、操作都在一行内。
- 可读性优先：50 槽保持水平网格，不使用斜轨/斜列；斜切只在外壳、卡面、按钮与焦点环上。

### 2.3 文案纪律

- 界面静态文案不使用「·」「|」；除「03 / 50」这个用户保留的计数格式外，不拿斜杠拼标题。
- 「搜索结果：N 个」是当前过滤结果数量；槽位总数、每行格数、空槽总数不重复写。
- 静态文案守卫由 `test_saves_page.gd` 扫描所有 Label / Button / LineEdit placeholder，动态存档名与章节除外。

---

## 三、素材清单（最终状态）

### 3.1 直接复用（未新生成）

| 素材 / Key | 用途 |
|---|---|
| `geo.sheet` | 1728×920 书页底 |
| `geo.button.primary/secondary/danger` × 4 态 | 排序按钮、返回、行内操作、确定/取消、删除 |
| `geo.focus_ring` | 槽位卡与按钮焦点 |
| `geo.row_hover` | 右侧结果行悬停背景 |
| `kit.icon.search / sort / edit / delete / back` | 搜索、排序、改名、删除、返回图标 |
| `ScreenFrostFrame` + `ice_frost_corner.png` + `ice_frost_garland.png` | 四边结霜，底边贴屏幕 |
| 思源宋体 / 思源黑体 + 全局字体 | 标题与正文 |

### 3.2 新定制（全部已接入，5 个 key / 11 张文件）

| 编号 | Key / 状态 | 最终文件 | 尺寸 / 九宫格 | 生成与审核 |
|---|---|---|---|---|
| U04 | `kit.background.saves`（path） | `ui_bg_saves.png` | 2560×1440，整图不切 | job `imy347ajb492079` 选 img-01；人工审核通过 |
| U52 | `kit.save_slot.states.normal` | `ui_save_slot_normal.png` | 592×256，固定比例整图 | job `imy34fd3h87f1b7` 选 img-01；人工审核通过（第一版 `imy34ceqdfb7ff8` 装饰过淡，两张候选保留未入库） |
| U53 | `kit.save_slot.states.hover` | `ui_save_slot_hover.png` | 592×256 | job `imy34goh454099d` 选 img-00；人工审核通过 |
| U54 | `kit.save_slot.states.pressed` | `ui_save_slot_pressed.png` | 592×256 | job `imy34itt5844e40` 选 img-00；人工审核通过 |
| U51 | `kit.save_slot.states.empty_disabled` | `ui_save_slot_empty_disabled.png` | 592×256 | job `imy34jwf6f59403` 选 img-00；人工审核通过 |
| U30 | `kit.input.states.normal` | `ui_input_normal.png` | 512×80，九宫格 48/16 | job `imy34l9uv1f31be` 选 img-00；用户授权后续自行拿主意后自动审核 |
| U31 | `kit.input.states.focus` | `ui_input_focus.png` | 512×80，九宫格 48/16 | job `imy34mnya116432` 选 img-00；自动审核 |
| U38 | `kit.scroll_track`（path） | `ui_scroll_track.png` | 24×96，九宫格 0/12/0/12 | job `imy34nfbweea565` 选 img-00；自动审核 |
| U39 | `kit.scroll_grabber.states.normal` | `ui_scroll_grabber_normal.png` | 24×64，九宫格 0/16/0/16 | job `imy34oaa38a9db1` 选 img-00；自动审核 |
| U40 | `kit.scroll_grabber.states.hover` | `ui_scroll_grabber_hover.png` | 24×64 | job `imy34p2z643592f` 选 img-00；自动审核 |
| U41 | `kit.scroll_grabber.states.pressed` | `ui_scroll_grabber_pressed.png` | 24×64 | job `imy34pwr1052344` 选 img-00；自动审核 |

- 所有候选先按 1480×640（槽位）/ 2560×400（输入）/ 512×2048（轨道）/ 600×1600（滑块）生成，再只在入库时做 alpha 预乘 Lanczos 缩放；没有手拼、拆件或二次绘制。未通过候选和第一版槽位候选保留在各自 job 目录。
- 审核口径变更：U04–U51 均按人工模式逐张展示候选并由用户选择；用户随后说「接下来您可以自己拿主意了」，U30/U31/U38–U41 改走自动审核，由本会话自行选候选。该授权与切换记入 `DECISIONS.md` 一四二。
- 清单计数：**102 key / 130 文件**（新增 5 个 key、11 张）；`test_ui_asset_catalog.gd` 17→22 项，新增来源/尺寸/状态/九宫格/sha256 与接入守卫。
- provenance 记录：`ui_asset_catalog.json` 的 5 个新 key 都带 `pipeline=game_material.image`、`sources[]`（`job_id`、`index`、`approved`、`file`、`source_size`、`final_size`、`source_sha256`、`sha256`）。

### 3.3 明确未用 / 未做

- 旧 U06 大面板、U13 标题饰板、U14/U15 弹层、U32/U33 下拉箭头、旧 kit 按钮套件、U42–U45 关卡卡、U46–U50 选人/图鉴素材：本页不需要。
- 存档页删除确认弹层未做；战斗内 `SaveSlotPicker` 视觉未改。
- 新素材只用于继续游戏页；其它页面是否复用 `kit.input` / `kit.scroll_*` 留给后续接线。

---

## 四、本轮代码与测试变更

- `saves_page.gd` 重写为三栏版面；`saves_result_row.gd` 改为行内改名状态机；新增 `saves_slot_card.gd`；`saves.tscn` 简化为根节点 + 脚本。
- `ui_style.gd` 新增上述 6 组样式/应用函数；槽位、输入、滚动条都从 catalog 取图，不直接写路径。
- 槽位读档失败现在进入状态栏（旧代码只有 `push_error` 后 return）。
- 搜索框、排序、继续、行内改名、删除按钮全部保留原业务回调；排序 UI 状态唯一入口是页面 `_sort_mode`，最终排序仍交给 `SaveSearch`。
- 状态所有权未变：存档列表、改名、删除仍由注入的 `SaveStore` / `SaveService` 唯一负责；页面只读、只转发。
- 依赖方向：UI → systems/save + systems/session（既有）；新增的 `SavesSlotCard`、`SavesResultRow` 只依赖 UI 层；没有反向依赖，没有环，没有第二份存档数据面。

### 4.1 真实点击 / 视觉守卫

- `test_saves_page.gd`（11→22 项）新增：
  - 50 槽直接铺在书页内，5 列 × 10 行，无 ScrollContainer；
  - 书页 1728×920 与槽位区边界；
  - 共享 `ScreenFrostFrame` 是最上层、全屏、底边与屏幕底重合；
  - 左侧页题「继续游戏」与 `02 / 50` 计数（测试夹具 2 份存档）；
  - 静态文案无「·」「|」、除 `03 / 50` 外无斜杠拼标题、无「每行/共/空格/关键词」废话计数；
  - U04 背景、槽位四态、输入框两态、滚动条轨道/滑块三态确实挂在页面控件上；
  - 结果标题只报数量；
  - 真实鼠标点击没有快照的槽位 3 后，SceneTree 当前场景真的切到 `level_select.tscn`（不是只断言 `resume_slot` 返回值）。
- `test_saves_manage.gd`（27→33 项）新增：
  - 真实鼠标点击排序按钮切换并检查按钮主/次贴图；
  - 真实鼠标点击「改名」→ 行内输入 → 真实点击「确定」→ 落盘且不改保存时间；
  - 真实鼠标点击「删除」→ 槽位文件消失、结果少一行、槽位变空；
  - 清空关键词后状态栏回初始提示。
- `test_ui_asset_catalog.gd`（17→22 项）新增 5 个新 key 的 provenance 完整性、11 个来源的逐字节 sha256、状态、尺寸、九宫格与标签守卫。
- 真实入口：`test_saves_page` 用真实鼠标点击没有快照的槽位 3，等场景切换后断言 `current_scene.scene_file_path == res://scenes/ui/level_select.tscn`；`test_saves_manage` 用真实鼠标点击排序、改名、确定、删除。
- 实拍：`saves.tscn` 以 1920×1080 实际渲染；已保存为 `doc/继续游戏UI改造_实装预览.png`。底边霜花贴到屏幕底，四角与四边齐全。

### 4.2 验证记录

| 套件 | 结果 |
|---|---|
| `test_saves_page.gd` | 22 项 / 0 失败 |
| `test_saves_manage.gd` | 33 项 / 0 失败 |
| `test_ui_asset_catalog.gd` | 22 项 / 0 失败 |
| `test_home_continue.gd` | 8 项 / 0 失败 |
| `test_save_service.gd` | 22 项 / 0 失败 |
| `test_pause_menu_save.gd` | 17 项 / 0 失败 |
| `test_save_ui_restore.gd` | 24 项 / 0 失败 |
| `test_save_continue.gd` | 4 项 / 0 失败 |
| `test_level_select_diagonal_scroll.gd` | 32 项 / 0 失败 |
| `test_volume_fingerprints.gd` | 23 项 / 0 失败 |
| `volume_digest compare` | 42 项 / 0 失败 |
| `test_ui_asset_catalog.gd` 清单计数 | 130 文件 / 102 key |

**指纹重签**：新共享素材与 catalog 修改后，`volume_fingerprint.gd -- save res://tests/fixtures/volume_fingerprints.json` 已重签四卷：

- shared `99625d64c0e69656b942f692fb542fa60e6687886930a93030dc7d82537d6801`
- vol1 `2fb6aabdb272af9328b65699ed1b9cb0e9295dbf5e6ef10df10e76471b67c0d5`
- vol2 `66e32d7abaa29f7b3ff345767e4cf94f9fa07bc9357c5ea5beb24597b7626077`
- vol3 `aecacc9f017e5fccac2dbe90ff5b13a02315031de633ce4fdbbaeb40adb6b544`

`volume_digest compare` 42/42 未变。

**最终门禁**：`game/tools/check_volumes.ps1 -Scope shared` **PASS（255s）**——章节隔离审计 0 违规、内容指纹 4/4、战斗+剧本 digest 42/42、战斗核心对拍 71/71、存档 20 局对拍 20/20、大地图 parity 11/11；全量 **243 套件 / 9,708 断言 / 0 失败 / WALL 114.9s**；ARCH_GUARD=PASS、COMMIT_GUARD=PASS、SMOKE_EXIT=0。文档完整性 `test_doc_integrity.mjs` 32/32。

---

## 五、已解决的原待评判问题

| 原问题 | 结论 |
|---|---|
| 50 槽还是 10 槽 | 继续游戏页保持 50 槽；战斗内保存选择器仍为 10 槽，留给后续统一，不改本次语义 |
| 结构倾向 | 水平 5×10 + 斜切外壳；不采用斜轨/斜列 |
| 50 槽密度 | 5 列 × 10 行全部可见 |
| 删除确认 | 保持直接删除，不加确认弹层 |
| 排序控件 | 两枚 geo 分段按钮，不用下拉 |
| 标题口径 | 「继续游戏」 |
| 槽位点击 | 点已用槽直接继续 |
| 共享素材复用 | 接受，复用 geo.sheet/geo.button/focus_ring/row_hover/kit.icon 与共享结霜；只新做 11 张 |
| 左侧计数 | 「已使用存档」+ 大号 `03` + `/ 50`，与批准草稿一致 |
| 生成审核 | 5 张人工通过（U04、U51–U54）；用户授权后 6 张自动审核（U30、U31、U38–U41）；全部经 `game_material` 整图管线 |

---

## 六、后续 / 未完成

- 选人、图鉴两页仍是旧 UI（设置页已在随后一轮完成，见 `doc/设置页UI改造_功能拆解与素材清单.md`）；本页只完成了继续游戏页。
- 战斗内保存选择器 `SLOT_COUNT=10` 与继续游戏页 50 槽的口径差异仍在；若要统一，需要单独立项改 `SaveSlotPicker` 与相关测试。
- 选关路线按钮 active/focus AI 状态仍沿用上一轮状态（不在本轮范围）。
- 删除确认、1024×768/2560×1440 实拍、其它页面对 `kit.input` / `kit.scroll_*` 的复用，均未在本轮做。
