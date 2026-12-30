# 局外 UI 定制资产目标清单（不含战斗界面）

> **收尾状态（2026-12-27）：已完成 UI 部分。** 本清单涉及的局外页面（选关/选人/图鉴/存档/设置）与开幕 Splash/诗篇**全部落地**（§5.10–§5.19）；战斗 UI 三线/动态玻璃另见 `doc/局内战斗UI深色三线迁移清单.md`；元素图标 7 种齐全（2026-12-27 新增火/雷/草/岩，catalog 177 key / 207 文件）；全量 251 套件 / 10,103 断言 / 0 失败。截图已按「真机截图不入库」约定清理。历史待办表述（“选人待做/剩余”）仅作过程记录。

> 日期：2026-12-24
> 性质：调查/目标清单；选关页 2026-12-24 完成首次替换（§5.10），2026-12-25 因排版 AI 味重先重排为 **「星序索引」几何版**（§5.11），同日按用户“反横平竖直”意见二次迭代为 **斜向平行四边形 + 斜轨滚动 + 贴边结霜**（§5.12；调研与落地记录见 `doc/Galgame式UI排布研究与选关页重排方向.md`）；随后按用户追加意见第三次补完：霜花带对边镜像、栏间斜分隔线、路线平行四边形切换 Tab 与空路线空白（§5.13，调研见同文档 §9）。
> 范围：欢迎/主页之外的局外页面：**选关、选人、图鉴、存档、设置**，以及它们共用的控件/装饰。
> 用户确认口径：① 这 5 页的页面背景也纳入（现有渐变/纯色底是运行时简绘）；② 视觉统一 **B 晨雪玻璃**（浅冰白半透明面板 + 深蓝字 + 冰花/苍星，与主页一致）；③ **尾声 house 与暂停菜单随战斗 UI 延后**，不计入本轮目标；④ **大面积素材、尤其中间载有文字的组件优先做半透明**（2026-12-24 追加，见 §4.1）。
> 不在范围：战斗 HUD/技能栏/战斗对话 StoryView/暂停/结算/重试（留到最后）；尾声 house（只有背景 + 共享 StoryView，随战斗延后）；角色立绘/小人/头像/技能图标/地图/章节背景等内容美术；字体（已完成，另见 `doc/Galgame中文字体替换说明.md`）。
> 调查方式：逐一读 `game/scenes/ui/`、`game/scripts/ui/`、`game/data/ui/` 与相关测试；并在 1024×768 下实拍了 5 个页面现状（截图仅用于本机调查，未入库）。
> **范例进展（2026-12-24）**：选关页首次完整替换，实际入库 **44 张**（选关页必需 21 张 + 可选增强 23 张全部），位于 `game/assets/ui/kit/`；当时该页使用 21 张（历史规格见 §5.10）。
> **选关页重排（2026-12-25）**：用户反馈排版 AI 味重；先采用 **A · 星序索引 + 轻量几何**（§5.11），同日二次迭代为 **三块独立平行四边形面板 + 整列沿斜轨滚动 + 斜向滚动条 + 超滚回弹**，并复用“贴边结霜画框”（§5.12）；随后三次补完：**霜花带对边镜像、栏间斜分隔线、三条路线平行四边形切换 Tab、空路线保留页眉（内容空白）**（§5.13）。旧 44 张 `kit/` 全部保留；`geo/` 现 21 张；当前页面引用 = 旧背景 1 + 可选图标 4 + `geo/` 20 张（新增 `route_tab_{normal,hover,active,focus}.png` 4 张；`row_hover.png` 仍未引用）= **25 张 PNG**。

## 0. 结论速览

> **2026-12-26 进度提醒**：选关页多轮落地（§5.10–§5.14）；**继续游戏（存档）页（§5.15）、设置页（§5.16）、图鉴页（§5.17）、开幕 Splash + 开场诗（§5.18）均已完成改版**；仅选人页仍未替换。旧欢迎页 `welcome.*` 与其 BGM/背景已在 §5.18 退役（上文 §5.1–§5.9 关于欢迎页的“已定制/保留”为历史记录）。路线按钮已纠正为 AI 整图生成（§5.14）；图鉴页新增 5 key / 7 文件，Splash 轮新增 3 key / 3 文件、退役 1 key / 1 文件；AI 素材清单现为 **114 key / 144 文件**（2026-12-27 战斗 UI 解耦后；原 110 key / 140 文件）。本节 §5.1–§5.9 的 54 张目标主要作为选人页与共享件的基线，其中选关、存档、设置、图鉴、欢迎部分已被后续迭代覆盖。存档页交接见 `doc/继续游戏UI改造_功能拆解与素材清单.md`，设置页交接见 `doc/设置页UI改造_功能拆解与素材清单.md`，图鉴页交接见 `doc/图鉴UI改造_功能拆解与素材清单.md`，开幕页交接见 `doc/开幕欢迎页_Splash技术规范与素材清单.md`，路线按钮与集中素材交接见 `doc/选关路线按钮与UI素材集中管理_交接.md`。

1. **未完成的 5 个局外页面全部是“前期简易绘制”**，没有页面自己的界面外壳贴图：
   - 选关、选人、图鉴：`GradientTexture2D` 深蓝渐变底 + 全 `StyleBoxFlat`（卡片/面板/胶囊/按钮）+ 极少默认控件；
   - 存档、设置：纯色 `ColorRect` 底 + Godot 默认 `Button` / `LineEdit` / `OptionButton` / `ScrollContainer`，没有视觉外壳。
   - 欢迎页、主页已经完成定制（P0 + 字体 + 四周围绕结霜画框），不再计入本轮“待定制”；本轮再改它们属于返工。
2. 待定制核心资产 **54 张**（**含 5 张页面背景**，按“一张透明 PNG/一张背景 = 1 张”计，见 §5 逐项编号）；另有可选增强 **23 张**。
   - 5 页页面背景：5 张；
   - 通用界面皮：面板/卡片/胶囊/弹窗/提示/输入/页签/滚动条/按钮 = 36 张（其中按钮 13 张、控件 12 张、面板与装饰 11 张）；
   - 页面专属：关卡卡 4 张 + 选人/图鉴舞台与旋转按钮 5 张 + 存档槽 4 张 = 13 张；
   - **合计 5 + 36 + 13 = 54 张**。
3. 还缺的“全局皮”远少于逐个页面重画：使用一套共享 `UiKit`（9-slice 面板、按钮态、输入态、弹窗、页签、滚动条）覆盖 4 个页面，只有关卡卡、选人/图鉴小人卡舞台、存档槽需要专属图；**不要**为图鉴/选人各造一套相同卡片。
4. 现有可复用：`ice_check_on/off`（32×32 复选框）、`ice_star_flower_emblem` / `ice_frost_corner` / `ice_frost_garland`（页面标题/角落/装饰可直接复用）、`home_vignette.gdshader` / `home_ambience.gd`（雪尘、暗角效果）、已替换的 OFL 字体。已完成的 7 张主页/欢迎页 UI 图见 §4。
5. 本目标完成后，局外页面仍允许的运行时绘制只剩：文字、文字渐变/描边 shader、雪花/雪尘粒子、页面淡入/悬停 tween、模态遮罩等**全屏/氛围层**；不再用 `StyleBoxFlat` 画可见面板/按钮/输入框/页签/卡片，不再依赖默认 `Button` 表皮。
6. 统一 B 晨雪玻璃意味着**文字色也要改**：现有 5 页原本是“深色底 + 浅字”，目标应为“浅冰玻璃 + 深蓝字（`#102B45`/`#12314D`）”；危险/高难度用深红/暗红强调，但仍保留浅玻璃主体。截至 2026-12-24 选关页已按此落地；其余 4 页仍待接线。

## 1. 范围与边界

### 1.1 本轮计入的页面

| 页面 | 场景 / 主要脚本 | 当前定位 |
|---|---|---|
| 选关 | `scenes/ui/level_select.tscn` / `scripts/ui/level_select_page.gd` | 主页 → 选关 → 选人；关卡流程图 |
| 选人 | `scenes/ui/party_select.tscn` / `scripts/ui/party_select_page.gd`、`party_select_widgets.gd` | 出击准备：单位格、详情、配装、立绘；（高难度有敌情简报） |
| 图鉴 | `scenes/ui/codex.tscn` / `scripts/ui/codex_page.gd` | 角色/NPC/敌人条目；复用选人页小人卡与详情 |
| 存档 | `scenes/ui/saves.tscn` / `scripts/ui/saves_page.gd`、`saves_result_row.gd` | 继续游戏 → 50 槽位载入 + 搜索/排序/改名/删除 |
| 设置 | `scenes/ui/settings.tscn` / `scripts/ui/settings_page.gd` | 分辨率档位选择（7 项） |

### 1.2 已完成、不重复计入

| 已完成内容 | 证据 / 资产 |
|---|---|
| 欢迎页 SKIP | `ice_skip_ornate.png` 三态；背景、字幕带保持既定设计 |
| 主页菜单 6 枚 + 开发者模式复选框 | `ice_home_menu_ornate.png`、`ice_check_on/off.png` |
| 主页结霜画框/纹章/雪尘/暗角 | `ice_star_flower_emblem.png`、`ice_frost_corner.png`、`ice_frost_garland.png`、`home_frame.gd`、`home_ambience.gd`、`home_vignette.gdshader` |
| OFL 字体 | 思源宋体/思源黑体/霞鹜文楷，详见 `doc/Galgame中文字体替换说明.md` |

### 1.3 延后/排除（不计入 54 张）

- **战斗内 UI**：`BattleHud`、`CharacterSkillPanel`、`InfoPanel`、`TurnBanner`、`TurnOrderBar`、`BossHealthBars`、`BattleResultLayer`、`BattleRetryFlow`、`StoryView`（战斗对话）、`pause_menu.gd` 等；`pause_menu.gd` 使用的 `menu_bar.tscn` 没有设置 `bar_texture`，本轮也不改。
- **尾声 house**：`scenes/battle/house.tscn` 只有 `background_path`（章节内容图）+ `StoryView`；`StoryView` 与战斗共享，按用户口径随战斗 UI 延后。无独立页面外壳需要本轮定制。
- **内容美术**：角色立绘、`avatar_pic` / `avatar_circle`、小人（`PawnPreview`/`PawnSprite`）、技能图标（`assets/ui/char_skill_assets/` 等）、地图/地块、章节背景。它们是内容，不是通用 UI 皮。
- **字体**：已替换完成，不占图片张数。

## 2. 逐页现状调查

### 2.1 选关页（`level_select_page.gd`）

- 背景：`_build_background()`（93–103 行）用代码造 `GradientTexture2D`（`#0b1219 → #102028`），`TextureRect.stretch_mode=STRETCH_SCALE`；无图片路径。
- 页面结构（`_build_layout()` 112–142 行）：
  - 标题「寂静的春天」36px 粗体、副标题「选择关卡」16px 只是 Label；
  - 图例 `_make_legend()` 为若干 `StyleBoxFlat` 胶囊（`UiStyle.pill`）；
  - 3 张关卡卡 `_make_node_card()`：`PanelContainer` + `_card_panel_style()`（146–156 行）画 18px 圆角、1px 边、高难度额外红边 + 16px 阴影；内部是线标签胶囊、标题、副标题、徽标胶囊（高难度/已通关/未解锁）、后续节点数、进入按钮；
  - 「继续战斗」是动态默认 `Button`（58–74 行）；
  - 底部「返回主页」是动态默认 `Button`，加 `panel_style` 灰蓝（135–142 行）。
- 无任何界面图片；卡片 `PanelContainer.gui_input` 接点击（194–196 行），当前没有 hover 视觉状态。
- 结论：**整页都是可替换的运行时样式**，但信息结构已完整；背景 + 卡片 + 胶囊 + 按钮 + 标题饰板即可覆盖。

### 2.2 选人页（`party_select_page.gd` + `party_select_widgets.gd`）

- 背景：同样的深蓝 `GradientTexture2D`（98–108 行）。
- 顶部：标题/副标题 Label；两个胶囊 `UiStyle.pill`；高难度时额外加一条红色警告 Label（157–165 行）。
- 左侧 4 列小人卡（`build_tile`，`party_select_widgets.gd:24-89`）：
  - 卡片是 `PanelContainer` + `StyleBoxFlat`（32–34 行）；全尺寸透明 `Button` 接点击（39–48 行）；
  - 小人用内容图 `PawnPreview`；无小人时用 `avatar_circle` 头像或首字占位 Label；
  - 卡片内是英文名/中文名/定位/出生坐标 Label；
  - 右上角旋转按钮是 30×30 的 `Button`，文字 **"↻"** + `panel_style` 圆形（66–74 行），带默认 tooltip；
  - 空槽（人数不足 4 的倍数）用 `DashedFrame`（`dashed_frame.gd:10-21`）自绘虚线框 + 「空位」Label。
- 右侧详情：
  - 详情外层 `PanelContainer` + `StyleBoxFlat`（141–154 行），内部 `ScrollContainer`；
  - `fill_detail`（`party_select_widgets.gd:130-172`）生成：属性标签（元素 pill）、中英文名、7 项数值 Label 网格、4 个装备 `OptionButton`、技能行（内容技能图标 + 名称 + CD/AP 胶囊 + 描述）、4 个装备说明页签的 `TabContainer`、出生位置、系统自动加入 pill。
  - `OptionButton` / `PopupMenu` 以 `StyleBoxFlat` 逐个覆写（`_style_picker` 292–305 行）；`TabContainer` 当前**没有主题覆盖**（266–289 行，默认主题）。
- 立绘侧栏（355–458 行）：
  - `PanelContainer` + `StyleBoxFlat` 深色面板，`TextureRect` 显示内容立绘（按像素裁紧），淡入/左展 tween；底部「切换立绘/收起立绘」按钮；
  - 当前没有装饰性画框/标题。
- 底栏（237–281 行）：状态 Label、敌情简报（高难度）按钮、切换立绘、返回、出击；全部用 `StyleBoxFlat` 逐按钮手写。
- 敌情简报弹层（505–557 行）：全屏 `ColorRect` 暗幕 72% + 居中 `PanelContainer` 红边 `StyleBoxFlat` + 26px 标题 + **`ColorRect` 2px 红色分隔线** + 文本 + 「关闭」Button。
- 所有技能图标、立绘、头像均为内容图；无通用 UI 图片。
- 结论：需要背景 + 共享卡片/面板/胶囊/按钮/输入/页签 + 旋转按钮/小人舞台 + 空槽图；其他不要重复造。注意 `TabContainer`、`OptionButton`/`PopupMenu` 目前是默认皮或扁平皮，是“随手”最明显的地方之一。

### 2.3 图鉴页（`codex_page.gd`）

- 背景：同色深蓝 `GradientTexture2D`（36–46 行）。
- 版式复用 `PartySelectWidgets`：小人/头像卡、空槽、右侧详情（72–78 行 `PanelContainer` + `StyleBoxFlat`；164 行 `fill_detail(..., show_loadout=false)` 不生成装备/页签/出生相关控件）。
- 顶部 3 个页签（角色/NPC/敌人）是 132×46 的**普通 Button**，用 `panel_style` 给 active/hover/pressed 画 `StyleBoxFlat`（102–136 行）。
- 底部状态 Label + 返回 Button（197–210 行）。
- 无独立图片；与选人页共用小人卡组件与详情组件。
- 结论：图鉴除背景外不需要新造“图鉴专属”界面皮肤；建议用共享按钮的「选中=主按钮、未选中=次按钮」表现页签。

### 2.4 存档页（`saves.tscn` + `saves_page.gd` + `saves_result_row.gd`）

- 背景：`Backdrop` 为纯色 `ColorRect(0.05, 0.08, 0.11)`（`saves.tscn:12-17`）。
- 页面没有外壳面板：标题 Label、`ScrollContainer`（840×420）+ 5 列 `GridContainer`、搜索行、结果区、状态 Label、返回按钮全部直接放在纯色底上。
- 50 个槽位是**默认 `Button`**（`saves_page.gd:65-93`）：`custom_minimum_size 150×64`，多行 `text` 直接写「存档 XX / 关卡 / 章节·时间」或「（空）」；空槽按钮 `disabled=true`；无图标、无卡片皮肤。
- 搜索/排序：默认 `LineEdit`（460×40，`saves.tscn:50-55`）+ 默认 `OptionButton`（200×40，56–59 行）。
- 搜索结果：`saves_result_row.gd:27-53` 全是默认 `Button`（继续 460×40、改名 86×40、删除 86×40）+ 默认 `LineEdit` 240×40；当前未样式化。
- 两个 `ScrollContainer`（`SlotScroll`、`ResultScroll`）使用默认主题滚动条。
- 结论：这是 5 页里“原生默认控件”最重的一页；需要背景、页面大面板、专用存档槽卡、输入框、下拉箭头、滚动条和共享按钮。**50 个槽位复用同一张槽位皮**，不是 50 张。
- 当前截图里只显示约 30 个空槽（420 高滚动区），实际商店数据有 `slot_count=50`（`data/ui/saves.json`）；槽位皮必须能在 150×64 和 5 列网格里可读。

### 2.5 设置页（`settings.tscn` + `settings_page.gd`）

> **状态（2026-12-25 后续）**：本页已完成 U05 背景 + 左书脊 + 4×2 斜向瀑布按钮改版，实装见 §5.16 与 `doc/设置页UI改造_功能拆解与素材清单.md`。以下为改版前目标调查记录。

- 背景：纯色 `ColorRect(0.05, 0.08, 0.11)`（`settings.tscn:12-17`）。
- 标题 Label（40px）「设置」、提示 Label（18px）、`OptionColumn`、7 个分辨率档位的默认 `Button`（360×52，`settings_page.gd:20-35`）、返回默认 `Button`（240×46）。当前档位只靠文字后缀「（当前）」标记，未提供独立选中视觉。
- 页面没有任何外壳图/卡片/图标。
- 结论：最朴素的页面，可直接由背景 + 共享大面板 + 共享按钮 + 标题饰板覆盖；若想让当前档位有“选中态”，用共享主按钮皮即可，不需要新增图片。

### 2.6 五页共通的原生绘制清单

| 原生绘制 | 出现位置（代码证据） | 说明 | 目标替换 |
|---|---|---|---|
| `GradientTexture2D` 背景 | 选关 93–103、选人 98–108、图鉴 36–46 | 三页同一个深蓝渐变，全屏拉伸 | U01/U02/U03 |
| 纯色 `ColorRect` 背景 | 存档 `saves.tscn:12-17`、设置 `settings.tscn:12-17` | 无环境、无质感 | U04/U05 |
| `StyleBoxFlat` 面板/卡片 | `UiStyle.panel_style`、选关 `_card_panel_style`、选人/图鉴详情与小人卡、立绘面板、简报面板、存档/设置的默认主题 | 圆角、1px 边、少量阴影都是代码数字 | U06–U09、U14–U15、U42–U45、U46、U51–U54 等 |
| `StyleBoxFlat` 胶囊 | `UiStyle.pill`、图例/徽标/技能 CD/AP/元素/自动加入 | 纯色胶囊，没有任何冰花/星饰 | U11 |
| `StyleBoxFlat` 按钮皮肤 | 选关/选人/图鉴/设置/存档里所有 `add_theme_stylebox_override` | primary/secondary/danger 各自手写颜色和阴影 | U17–U29 |
| Godot 默认 `Button` | 存档 50 槽、搜索结果的继续/改名/删除、设置 7 档、图鉴/选关的「继续战斗」「返回主页」、部分页脚按钮 | 默认灰盒，`apply_global_font` 只改了字体 | U17–U29、U42–U45、U51–U54 |
| 默认 `LineEdit` | 存档搜索框、结果行改名框 | 无样式的灰白输入框 | U30、U31 |
| 默认 `OptionButton` + `PopupMenu` | 存档排序（`saves.tscn`）；选人 4 个装备槽的扁平版（`party_select_widgets.gd`） | 下拉箭头是引擎默认图标，弹层是 StyleBoxFlat 或默认 | U32、U33、U14、U15 |
| 默认 `TabContainer` | 选人详情装备说明 4 页签（`_make_loadout_tabs`） | 当前完全没有主题覆盖 | U34–U37 |
| 默认 `ScrollContainer` 滚动条 | 选人/图鉴/存档的滚动区 | 默认灰轨/滑块，无装饰 | U38–U41（不设箭头按钮） |
| `DashedFrame._draw()` | 选人/图鉴空槽（人数补 4 倍数） | 逐段 `draw_line`/`draw_arc` 画虚线圆角框 | U10 |
| `ColorRect` 分隔线 | 选人/敌情简报的 2px 横线 | 单色矩形 | U12（共享饰线） |
| 文本字符「↻」 | 选人/图鉴小人卡右上旋转按钮 | 文字当图标 | U47–U50（按钮皮肤 + 图标） |
| 全屏 `ColorRect` 暗幕 | 选人高难度敌情简报的 72% 暗幕 | 模态遮罩；无图像质感 | **保留**为运行时遮罩（允许的全屏层之一） |

## 3. 现有可复用资产

| 现有资产/效果 | 现状 | 本轮目标中的用法 |
|---|---|---|
| `assets/ui/button/ice_check_on.png`、`ice_check_off.png` | 32×32，已用于主页复选框 | 可复用到全局 `CheckBox`；不额外计数 |
| `assets/ui/button/ice_star_flower_emblem.png` | 512×512 苍星冰花纹章 | 页面标题/角落/空状态装饰；不额外计数 |
| `assets/ui/button/ice_frost_corner.png`、`ice_frost_garland.png` | 512×512 角饰、1536×177 霜花带 | 页面外框角、页眉两侧、分隔装饰；不额外计数 |
| `scripts/ui/home_vignette.gdshader` | 主页极淡冷色暗角（strength 0.30） | 新页面背景上的同款氛围层（可改参数）；非图片 |
| `scripts/ui/home_ambience.gd` | 34 雪尘 + 16 星点、固定种子、鼠标穿透 | 可复用到新页面；非图片 |
| `shaders/ice_crystal_frost.gdshader` | 目前主页菜单关闭，暂停菜单默认仍用 | 新套件不使用叠加霜层为核心皮；保留为可选动态层 |
| `assets/ui/button/ice_home_menu_ornate.png`、`ice_skip_ornate.png` | 主页/欢迎页专属 | 不用于其他页面（形状/比例专用） |
| 已完成的 7 张 UI 图 | 上面两项 + 2 张复选框 + 纹章 + 角饰 + 霜花带 | 计入“整套已入工程”的 7 张，不计入待定制 54 |
| `assets/ui/button/chat_frame.png`、`avatar_frame_*.png` | 战斗/尾声共享 StoryView 用 | 随战斗 UI 延后，本轮不列入数量 |

## 4. 目标视觉与计数规则

- 视觉：B 晨雪玻璃。面板/按钮/卡片是**半透明冰白 + 淡青**的玻璃，细线外框/角花，深蓝文字；页面背景是冷色晨雪/冬夜场景，面板区域对比低细节，保证深蓝字和玻璃可读。危险/高难度保留深红/暗红强调（用独立主色/边框，不把玻璃整体染成深色）。

### 4.1 大面积/带字素材的半透明要求（2026-12-24 用户追加）

- 适用范围：**较大面积的 UI 素材**，尤其是中间会承载文字/数值的组件：U06 大面板、U07–U09 卡片、U13 标题饰板、U14 弹层、U16 提示、U42–U45 关卡卡、U51–U54 存档槽，以及按钮/输入框/页签/胶囊等小件。
- 目标效果：中心区域为**半透明晨雪玻璃**，能看见背景的冷暖明暗变化但不过分花；文字仍保持深蓝高对比（正文 ≥ 4.5:1）；四周细线/角花/星饰可更实，中心必须通透。不得用完全不透明的纯色/厚实底遮挡背景。
- 建议不透明度（供生成与验收）：大型面板/关卡卡/标题饰板中心 **约 60%–85%**；小按钮/胶囊/输入/页签 **约 45%–85%**；边缘和角饰可更高。页面整幅背景 U01–U05 仍保持不透明（它们是场景图，不是界面皮）。
- 九宫格：保证半透明中心干净、均匀、无高对比纹理、无重复拼接痕迹；9-slice 拉伸后仍要透背景。若背景过花，优先降低背景中央细节/加轻暗角，而不是把面板做彻底不透明。
- 判定：生成完成后用 1024×768 实拍看“中间能否透出背景”；只看缩略图/只看透明通道不算通过。与文字可读性冲突时，先调背景/边框/字色，不牺牲半透明材质。

- 计数规则：
  1. 一个独立 PNG 文件 = 1 张（状态图、箭头图、图标分别计）；9-slice 图只计 1 张，不按使用次数计；
  2. 纯色变化可由主题颜色/`modulate_color` 实现的不另计；但本清单中的 primary/secondary/danger、normal/hover/pressed/disabled、选关 hard/普通、存档 filled/empty 是独立文件；
  3. 页面背景 5 张均按“每页一张”设计（2560×1440，16:9 构图，中心留 UI 安全区；4:3/5:4 用 cover 兼容，不单独多做一张 4:3）；
  4. 文字、字体、图标内嵌文字不烘焙进贴图；所有文字仍是引擎 Label（字体已替换完成）；
  5. 已完成的 7 张不重复计入；本表统一称“待定制核心 54 张”。

## 5. 目标核心包（54 张，未含可选）

### 5.1 A 页面背景（5 张）

| 编号 | 建议文件名 | 用途 / 画面要求 |
|---|---|---|
| U01 | `ui_bg_level_select.png` | 选关：冷色冬夜雪原/行军图景；左上给标题、中央给关卡流程卡、下半留白；暗角；无文字 |
| U02 | `ui_bg_party_select.png` | 选人：雪夜营地/营火远景点；左侧格网区、右侧详情区可读；无文字 |
| U03 | `ui_bg_codex.png` | 图鉴：结霜书库/星图卷册；中景低细节；无文字 |
| U04 | `ui_bg_saves.png` | 存档：雪窗下的信匣/旧书桌，体现「继续回忆」；无文字 |
| U05 | `ui_bg_settings.png` | 设置：结霜窗景/钟面或雪庭角落；安静、留白；无文字。**2026-12-25 已落地（§5.16）** |

### 5.2 B 面板 / 卡片 / 装饰（11 张）

| 编号 | 建议文件名 | 张数 | 形态 / 用途 |
|---|---|---|---|
| U06 | `ui_panel_glass.png` | 1 | 大型 9-slice 晨雪玻璃面板：选人/图鉴详情、存档/设置主面板、立绘/简报容器；深蓝字 |
| U07 | `ui_card_normal.png` | 1 | 9-slice 小人卡/通用卡（未选中）；选人/图鉴单位卡 |
| U08 | `ui_card_hover.png` | 1 | 小人卡 hover |
| U09 | `ui_card_selected.png` | 1 | 小人卡选中（冰蓝边 + 霜花角） |
| U10 | `ui_empty_slot.png` | 1 | 空位 9-slice（替换 `DashedFrame` 运行时虚线） |
| U11 | `ui_pill.png` | 1 | 9-slice 胶囊：线图例、元素、CD/AP、已通关/未解锁/高难度、自动加入等；颜色由主题/modulate 区分 |
| U12 | `ui_divider.png` | 1 | 霜线分隔（替代简报 `ColorRect` 与各段小标题分隔线） |
| U13 | `ui_header_plate.png` | 1 | 页面标题饰板/底托（选关、选人、图鉴、存档、设置共用；文字仍用 Label） |
| U14 | `ui_popup_panel.png` | 1 | 下拉弹层/菜单面板（`PopupMenu` 主题） |
| U15 | `ui_popup_hover.png` | 1 | 下拉条目 hover 高亮 9-slice |
| U16 | `ui_tooltip_panel.png` | 1 | 工具提示面板（旋转按钮等默认 tooltip 皮） |

### 5.3 C 通用按钮（13 张）

文件名前缀 `ui_button_`；全部 9-slice：

| 编号 | 资产 | 张数 | 用途 |
|---|---|---|---|
| U17–U20 | `ui_button_primary_{normal,hover,pressed,disabled}.png` | 4 | 主要动作：进入关卡/再次挑战、出击、继续战斗/当前档位、主确认 |
| U21–U24 | `ui_button_secondary_{normal,hover,pressed,disabled}.png` | 4 | 次要动作：返回、切换立绘、改名、图鉴页签未选中、设置档位未选中 |
| U25–U28 | `ui_button_danger_{normal,hover,pressed,disabled}.png` | 4 | 删除、关闭高难度简报等危险/警示动作 |
| U29 | `ui_focus_ring.png` | 1 | 键盘焦点环（Button/OptionButton 共用） |

> `Button` 默认主题、`OptionButton` 的普通/悬停/按下/禁用底皮都可复用这三套按钮；`OptionButton` 额外需要向下箭头。

### 5.4 D 输入 / 页签 / 滚动（12 张）

| 编号 | 资产 | 张数 | 用途 |
|---|---|---|---|
| U30 | `ui_input_normal.png` | 1 | `LineEdit` 普通（存档搜索、改名输入） |
| U31 | `ui_input_focus.png` | 1 | `LineEdit` 聚焦 |
| U32 | `ui_arrow_down.png` | 1 | `OptionButton` 下拉箭头（普通） |
| U33 | `ui_arrow_down_disabled.png` | 1 | 下拉箭头（禁用） |
| U34 | `ui_tab_selected.png` | 1 | `TabContainer` 选中页签 |
| U35 | `ui_tab_unselected.png` | 1 | 未选中页签 |
| U36 | `ui_tab_hover.png` | 1 | 页签 hover |
| U37 | `ui_tab_disabled.png` | 1 | 页签禁用 |
| U38 | `ui_scroll_track.png` | 1 | 滑轨（垂直滚动；不设箭头按钮） |
| U39 | `ui_scroll_grabber_normal.png` | 1 | 滑块普通 |
| U40 | `ui_scroll_grabber_hover.png` | 1 | 滑块 hover |
| U41 | `ui_scroll_grabber_pressed.png` | 1 | 滑块按下 |

> 目标滚动条是**无箭头细轨道**（在主题里把 increment/decrement 图标设为空或使用零宽样式），所以不用额外滚动箭头图；如果将来需要水平滚动或页签溢出箭头，再另计。

### 5.5 E 关卡卡（4 张，选关专属）

| 编号 | 资产 | 张数 | 用途 |
|---|---|---|---|
| U42 | `ui_level_card_normal.png` | 1 | 普通关卡卡 9-slice（430×? 大卡；内含标题/徽标装饰位） |
| U43 | `ui_level_card_hover.png` | 1 | 普通卡 hover |
| U44 | `ui_level_card_hard.png` | 1 | 高难度卡（浅冰玻璃 + 深红/暗红边框与霜花；保留高难度语义） |
| U45 | `ui_level_card_hard_hover.png` | 1 | 高难度卡 hover |

> 当前关卡卡已是 3 张、每张都有多枚胶囊和按钮；新卡只作为背景/边框，不烤字、不把其中的胶囊/按钮画死。

### 5.6 F 选人 / 图鉴专属（5 张，两页共用）

| 编号 | 资产 | 张数 | 用途 |
|---|---|---|---|
| U46 | `ui_party_stage_pedestal.png` | 1 | 小人/头像卡下的冰霜台座/聚光（替代小人直接悬在卡片上的平底） |
| U47 | `ui_rotate_button_normal.png` | 1 | 30×30 旋转按钮普通（固定小图，不走 9-slice） |
| U48 | `ui_rotate_button_hover.png` | 1 | 旋转按钮 hover |
| U49 | `ui_rotate_button_pressed.png` | 1 | 旋转按钮按下 |
| U50 | `ui_rotate_icon.png` | 1 | 旋转图标（替代文本「↻」；可独立复用于其他旋转入口） |

> 图鉴页复用同一套小人卡/详情/空槽/旋转按钮；**图鉴不需要另造卡片皮**。立绘侧栏直接用 U06 面板 + 内容立绘；`切换立绘` 用 U21–U24 次按钮；敌人简报用 U06 + U12 + U25–U28，不额外造红面板为必需。

### 5.7 G 存档槽（4 张，存档专属）

| 编号 | 资产 | 张数 | 用途 |
|---|---|---|---|
| U51 | `ui_save_slot_empty_disabled.png` | 1 | 空槽/禁用（仍显示「存档 XX /（空）」，但视觉为冰霜虚位） |
| U52 | `ui_save_slot_normal.png` | 1 | 有档槽位普通 |
| U53 | `ui_save_slot_hover.png` | 1 | 有档槽位 hover |
| U54 | `ui_save_slot_pressed.png` | 1 | 有档槽位按下 |

> 50 个槽位全部复用这 4 张；槽位 150×64 的 5 列布局不变。

### 5.8 计数核对

| 组 | 张数 |
|---|---:|
| A 页面背景 | 5 |
| B 面板/卡片/装饰 | 11 |
| C 按钮（主/次/危 ×4 + 焦点环） | 13 |
| D 输入/下拉/页签/滚动 | 12 |
| E 关卡卡 | 4 |
| F 选人/图鉴专属 | 5 |
| G 存档槽 | 4 |
| **待定制核心合计** | **54** |

### 5.9 建议生产规格（逻辑像素 1×；生成时按实际页宽微调）

| 组 | 建议源尺寸 / 九宫格 |
|---|---|
| 页面背景 | 2560×1440，不透明；中央 60% 低细节，人物/核心物件不放四角；cover 兼容 4:3/5:4/超宽 |
| 通用按钮 | 512×128；9-slice L/R 56、T/B 16；显示高度 44–56；中心干净、四角霜花 + 细双线；不烤字 |
| 焦点环 | 128×128；9-slice 32（只描边，透明底） |
| 大型面板/卡片 | 768×768；9-slice 96；中心半透明、四角冰花/星；显示最小约 560×600（详情）/420×230（关卡卡另用 E 组） |
| 通用卡（小人卡） | 512×512；9-slice 72；选中态加冰蓝/星芯 |
| 空槽 | 512×512；9-slice 64；霜虚线/冰花角；无文字 |
| 胶囊 | 256×48；9-slice 24/12；高度可覆盖 26–32px 的 pill |
| 标题饰板/分隔 | 768×128 / 512×48；各自 9-slice 96/32、32/12 |
| 弹层 | 384×384；9-slice 32；条目 hover 同源 9-slice 24 |
| 提示框 | 256×128；9-slice 24 |
| 输入框 | 512×80；9-slice 32/16 |
| 下拉箭头 | 32×32（1×；可生成 64×64 再 2× 细采，最终落盘按逻辑像素） |
| 页签 | 256×96；9-slice 32/20 |
| 滑轨/滑块 | 24×96 / 24×64；9-slice 8/8；细线透明底 |
| 关卡卡 | 1024×640；9-slice L/R 96、T/B 72 |
| 小人舞台 | 512×256 固定比例；显示在卡片上部，不拉伸小人 |
| 旋转按钮/图标 | 128×128 固定小图 / 64×64 图标 |
| 存档槽 | 384×160；9-slice 48/24 |

> 所有 9-slice 的角饰必须完全落在边距内；中心拉伸区不能有雪晶/文字/高对比纹理。全透明留边要统一，避免拼缝。**大面积/中间带字的素材（面板、卡片、标题饰板、关卡卡、弹层、存档槽、输入框等）中心必须半透明，按 §4.1 验收；只有整幅页面背景保持不透明。**

> 资产阶段的尺寸是估算。选关页实操表明：**9-slice 按钮贴图的高度要按最终逻辑显示高度落盘**（否则侧边高冰花会落在纵向拉伸区被压扁），最终采用高度 44；固定尺寸的标题饰板/关卡卡走整图 `StyleBoxTexture`，不强行 9-slice。实际参数见 §5.10。

### 5.10 选关页范例实际落地（2026-12-24）

- **实际交付 44 张**：`game/assets/ui/kit/` 44 个 PNG + 44 个 `.import`；本页实际使用 U01、U11–U13、U17–U29、U42–U45 共 21 张；V01–V23 全部 23 张已入库。
- **AI 出图**：使用安装的 `dsh-game-material-master` 图片模块（Seedream 5.5 原生透明 PNG、`keyBackdrop=transparent`），选用的参考图是已完成的 `ice_home_menu_ornate.png`、`ice_skip_ornate.png`、`ice_star_flower_emblem.png`、`ice_frost_corner.png`、`ice_frost_garland.png` 与 `index_bg.png`；审核模式为每一步人工审核，选用候选在任务中标记通过。
- **最终文件/实际规格**：

| 文件 | 实际规格 | 落地说明 |
|---|---|---|
| `ui_bg_level_select.png` | 2560×1440，不透明 | 选关背景；`TextureRect` cover，4:3/5:4/超宽均铺满 |
| `ui_header_plate.png` | 1024×204 | 整图 `StyleBoxTexture`（无九宫格），显示 620×124；中心 alpha≈0.84；标题/副标题居中 |
| `ui_divider.png` | 1024×57 | 固定比例饰线，显示 620×35；透明底只保留细线 |
| `ui_pill.png` | 173×32 | 九宫格 L/R=16、T/B=0；内容边距 12/3；中心 alpha≈0.78；底色用 `modulate_color` 上状态/线路淡色 |
| `ui_button_primary_{normal,hover,pressed,disabled}.png` | 231×44 | 九宫格 L/R=46、T/B=0；内容边距 36/6；normal 中心 alpha≈0.80；四态本地派生 |
| `ui_button_secondary_{...}.png` | 289×44 | 同上；normal 中心 alpha≈0.72（更轻） |
| `ui_button_danger_{...}.png` | 230×44 | 同上；normal 中心 alpha≈0.80，深红字 |
| `ui_focus_ring.png` | 128×128 | 九宫格 margin=20；中心透明，用于所有按钮的 focus 样式 |
| `ui_level_card_{normal,hover,hard,hard_hover}.png` | 840×460 | 整图 `StyleBoxTexture`（无九宫格），显示 460×252（比例 1.826 与源一致）；内容边距 36/34/36/22；normal 中心 alpha≈0.82；hover 由亮度/饱和度派生；hard 由 normal 的边饰重着色为深红 + 玻璃淡玫瑰；hard_hover 再派生 |
| `ui_icon_*`（19 张） | 各 128×128 | V01–V07 从 7 图标行裁切、V08–V16 从 3×3 表裁切、V17–V19 按真实 alpha 聚类裁切；透明底 |
| `ui_skill_icon_frame.png` | 256×256 | 中心透明 |
| `ui_art_gallery_frame.png` | 1024×520 | 中心透明画心 |
| `ui_modal_panel_danger.png` | 1024×547 | 中心 alpha≈0.82，深红饰边 |
| `ui_warning_strip.png` | 1024×100 | 中心 alpha≈0.80 |

- **半透明落地**：AI 原生 Alpha 主要给出外轮廓透明，玻璃内部中心仍是 alpha=1。按用户批准的“本地纯 Alpha 处理”，以“浅色玻璃/蓝细线”颜色权重只降中心 alpha（卡 0.82、按钮 0.72–0.80、饰板 0.84、胶囊 0.78、大面板 0.82、警告条 0.80），边饰保持更实；没有改颜色、纹样、构图。hover/pressed/disabled 与 hard 状态为本地轻量派生（亮度/饱和度/透明度/边饰重着色），未额外生图。
- **代码接线**：`game/scripts/ui/ui_style.gd` 新增套件入口（贴图加载、按钮四态/焦点、图标、胶囊）；`game/scripts/ui/level_select_page.gd` 改用定制背景、标题饰板、胶囊、整图卡片、四态按钮、共享焦点环、锁定/通关/高难度提示图标，并补 hover 与整卡点击的解锁守卫；不改其它页面、不改战斗逻辑、不改状态所有者。`game/tests/test_vol3_difficulty_ui.gd` 的 3 条旧 `StyleBoxFlat` 颜色/阴影断言改为新契约：高难度卡/普通卡分别使用 `ui_level_card_hard.png` / `ui_level_card_normal.png` 的 `StyleBoxTexture`。
- **验收**：目标测试 `test_level_select_page` 13、`test_ui_aspect` 61、`test_vol3_difficulty_ui` 69、`test_unlock_single_truth` 11、`test_resource_refs` 767 全绿；实拍 1024×768（默认/已通关/全通关）、1920×1080；全量门禁结果见 `DECISIONS.md` 一三三。
- **其余未做**：选人、图鉴、存档、设置四页尚余 33 张核心（U02–U10、U14–U16、U30–U41、U46–U54）及各自接线；欢迎/主页与战斗/尾声 UI 不变。

### 5.11 选关页再设计：星序索引（2026-12-25）

- **触发**：用户指出 2026-12-24 版“UI 排版 AI 味太重”，要求联网学习 Galgame 的 UI 排布，整理成文档并重写页面为富有几何美学、优美精致的排版。调研见 `doc/Galgame式UI排布研究与选关页重排方向.md`；用户选定 **方案 A · 星序索引** 和 **素材选项 1 · 布局 + 轻量几何**。
- **页面结构**：1920×1080 画布上居中一张 1728×920 半透明晨雪玻璃书页；左侧 424px 书脊（`CHAPTER SELECT`、思源宋体 72px 标题、英文小题、路线图例、底部返回），右侧章节索引（页眉进度 + 可选继续战斗、1px 标题线、三行等高章节）；每行 = 宋体大序号 + 路线轴节点 + 标题/副标题/元信息 + 右端几何按钮。旧牌匾、关卡卡、胶囊、旧三套按钮不再出现在本页；关卡仍保留 `level_id` 读模型、等高与全部原有玩法语义。
- **新增 15 张几何素材**（`game/assets/ui/geo/`，本地确定性生成，不用 AI）：`sheet.png`（512×512，九宫格 48，中心 alpha≈0.70，右上切角双细边）、`button_{primary,secondary,danger}_{normal,hover,pressed,disabled}.png`（12 张，64×40，九宫格 L/R=12，右上切角）、`focus_ring.png`（48×48，九宫格 10）、`row_hover.png`（64×40）。新素材与 `UiStyle.geo_*` 入口共用；旧 `kit_*` 入口不变。
- **保留**：`game/assets/ui/kit/` 的 44 张（原有 `.import`）全部不删；23 张可选增强全部保留。本页现在用旧背景 + 4 个可选图标 + 15 张新几何素材；`ui_header_plate / ui_divider / ui_pill / ui_level_card_* / ui_button_* / ui_focus_ring` 等旧必需资产留库待用或作历史。
- **代码**：`game/scripts/ui/level_select_page.gd` 重写版面；新增 `game/scripts/ui/level_select_route_node.gd`（矢量路线轴/节点）；`game/scripts/ui/ui_style.gd` 新增 `geo_*` 辅助；`game/tests/test_vol3_difficulty_ui.gd` 的 3 条旧卡片皮断言改为危险/次要几何按钮皮断言。不改其它页面、战斗、剧情或状态所有者。
- **验收**：目标套件（`test_level_select_page` 13、`test_ui_aspect` 61、`test_vol3_difficulty_ui` 69、`test_unlock_single_truth` 11、`test_resource_refs` 767）通过；实拍 1024×768（默认/全通关）与 1920×1080（全通关/继续战斗/悬停+焦点）；全量门禁 PASS（239s）——全量 240 套件 / 9,633 断言 / 0 失败 / WALL 97.4s，ARCH_GUARD/COMMIT_GUARD PASS，SMOKE_EXIT=0；详见 `DECISIONS.md` 一三四。
- **其余未做**：选人、图鉴、存档、设置四页尚余 33 张核心及各自接线；本次新增的几何素材只为选关页先行验证，未推广到其它页面。

### 5.12 选关页二次迭代：斜向平行四边形 + 斜轨滚动 + 贴边结霜（2026-12-25 同日）

- **用户补充**：AI 味的一大来源是“过于横平竖直”；应用斜向几何切割。经提问确认：**三块独立平行四边形面板**、**整列沿斜轨平移滚动**、**初始三关都显示但内容略高于视口**、**到底后继续超滚一段、停止输入后回弹**；文字保持水平。选关页复用主页结霜特效，主页结霜需紧贴页面边缘。
- **共享结霜**：抽出 `game/scripts/ui/screen_frost_frame.gd`（切角细线 + 贴边霜花带 + 四角角饰）；`home_frame.gd` 改为继承它并保留星花徽章/星轨；选关页最上层叠加同一画框。霜花与角饰按贴图真实 alpha 边界贴紧视口四边；主页此次仅动结霜画框（用户明确授权），背景、标题、菜单代码不变。
- **斜向面板**：`geo/slant_panel_normal.png` / `slant_panel_hover.png`（512×268，顶边右移 60px；九宫格 L/R=80、内容边距 76；中心 alpha≈0.55 / 0.70）。`UiStyle.slant_panel_style()`；`LevelSelectSlantPanel` 限制斜角命中区。删除不再使用的竖直路线轴脚本 `level_select_route_node.gd`。
- **斜轨滚动**：1728×920 书页、左书脊 392px、右章节区 1175px；滚动视口 1063×777，面板 900×268、间隔 18、初始每行左移 64px、行距 286px；`slope=60/268≈0.2239`，滚动位移 `content.position=(slope*s, -s)`。内容高 852、正常滚动 75、超滚上限 +260；停止 0.32s 后 0.38s 回弹。滚动条轨道垂直跨度 430、与内容同斜率，handle 长 72/宽 10，超滚时越出轨道末端 42px；支持滚轮、拖动/点击条列（条列只映射正常范围）。
- **新增脚本**：`level_select_scroller.gd`（`LevelSelectScroller`，滚轮/位移/超滚回弹）、`level_select_diagonal_scrollbar.gd`（`LevelSelectDiagonalScrollbar`，斜轨道/斜 handle/拖动）、`level_select_slant_panel.gd`（`LevelSelectSlantPanel`，平行四边形命中测试）；`level_select_page.gd` 改写章节区并叠加结霜，`ui_style.gd` 增加 `slant_panel_style`。旧 44 张 `kit/` 文件不删。
- **新增守卫**：`game/tests/test_level_select_diagonal_scroll.gd` 18 项（面板皮/等大/斜轨错位、初始三关可见且略高于视口、真实滚轮斜向滚动、hover 换皮、超滚/ handle 越轨、回弹、点击斜滚动条底端、复用共享结霜）；其余套件不变。
- **验收**：新增本套件 18 项 + 既有目标套件全绿；实拍覆盖主页改前/改后、选关页 1920×1080 与 1024×768 的初始/正常底部/超滚与 hover+焦点；全量门禁 `check_volumes.ps1 -Scope shared` **PASS（251s）**——全量 241 套件 / 9,651 断言 / 0 失败 / WALL 109.5s，ARCH_GUARD/COMMIT_GUARD PASS、SMOKE_EXIT=0；README/BUILD/AGENTS 计数已同步（新增 1 套件 18 断言；脚本 270 gd、ui 104）。详见 `DECISIONS.md` 一三五。
- **其余未做**：选人、图鉴、存档、设置仍为旧样式并余 33 张核心；共享结霜已可用于其它页面但尚未接入；`geo/row_hover.png` 与 `UiStyle.geo_row_style` 暂未被本页使用（留库）。

### 5.13 选关页三次补完：结霜对边镜像 + 斜分隔线 + 路线切换 Tab（2026-12-25 同日）

> **路线 Tab 部分已被 §5.14 取代**：`route_tab_*` 手拼素材已删除，现为 AI 整图 normal/hover；下文的 route_tab 资产/几何描述仅作历史记录。

- **用户反馈/确认**：结霜素材的平边须贴屏幕边缘、凸起朝内，所以上下/左右两对边要镜像相反；左栏与章节栏之间竖线改为同斜率斜线，CHAPTER INDEX 放到平行四边形上方；三条路线改为同斜率平行四边形切换按钮，切到当前无关卡的薇斯纳/奥黛塔时右侧可空白。经提问确认：斜分隔线贯穿章节区并从 CHAPTER INDEX 下方向左下斜穿左栏右侧空白（不压文字/Tab/返回；面板宽度不变）；空路线保留页眉与本路线进度 `00 / 00`，下方内容空白、滚动条隐藏。
- **结霜**：`screen_frost_frame.gd` 按贴图平边在 v=+1 修正为“上 flip_y、右 flip_y，下/左不翻；沿边方向才按块交错”；共享画框使主页和选关页同时生效；四角角饰原本已按角镜像。新增 `garland_flips()` 作为朝向守卫辅助。
- **斜分隔线**：移除 `RailDivider` 竖线与 `_make_rail_divider()`；保留 49px 留白，新增 `level_select_slant_divider.gd`（`SlantDivider` 全屏覆盖、鼠标穿透），线段从 `(内页 x=441, y=55)` 到 `(441-0.2239*777, 832)`，同面板/滚动条斜率；CHAPTER INDEX 页眉在平行四边形上方，斜线从页眉线下方开始。该线会穿过左栏右侧空白（按用户选择），不压标题/Tab/返回。
- **路线 Tab**：新增 `geo/route_tab_normal/hover/active/focus.png`（280×56，顶边右移 12.54px，与右侧同斜率）；近白玻璃底 + 路线色 blend 白后的 `modulate_color`；active 用更浓路线色与 active 贴图；焦点环同为斜切。`UiStyle.geo_route_tab_style()/geo_route_tab_focus_style()`；`level_select_route_tab.gd`（Button 子类，斜角命中）。默认选中第一条有关卡的路线（现沃雅妮莎线）；选中态仅在本页有效，不写入存档。
- **空路线与重建**：`level_select_page.gd` 新增 `_active_line_id`、`_route_tabs`、`_progress_value_label`、`_chapter_body_host`、`_rebuild_chapter_body()`、`_select_route()`；正文按当前路线重建（只清自己创建的宿主子节点），页眉/按钮不重建。无章节路线：`scroll_area/scrollbar` 为空、进度 00/00，CHAPTER INDEX 页眉与页眉线保留；切回沃雅妮莎线恢复三关、滚动条与进度 00/03。PROGRESS 改为当前路线口径（旧全库 `_cleared_count` 删除）。
- **真实点击踩坑**：重写 `_has_point()` 会替换 Control 原生矩形检查；原实现 clamp 后会接受矩形外的点，导致同列最下面的 Tab 抢走上两行点击。现已在 `LevelSelectRouteTab` 与 `LevelSelectSlantPanel` 先显式拒绝矩形外点，再由真实 `push_input` 点击守卫覆盖。
- **验证**：新增 `test_screen_frost_orientation.gd` 7 项；`test_level_select_diagonal_scroll.gd` 18→29 项（+11：三 Tab 皮肤/等大/斜率、斜分隔线跨度与斜率、真实点击薇斯纳/奥黛塔空路线与切回）。相关套件全绿；实拍 1920×1080/1024×768 的默认/空路线/聚焦/切回及主页改前改后上下/左右边带对照。全量门禁 `check_volumes.ps1 -Scope shared` **PASS（250s）**：审计 0、指纹 4/4、digest 42/42、core 71/71、存档 20/20、bigmap 11/11；全量 **242 套件 / 9,669 断言 / 0 失败 / WALL 105.5s**；ARCH_GUARD/COMMIT_GUARD PASS、SMOKE_EXIT=0。脚本 272 gd（ui 106）、测试脚本 242；`geo/` 21 PNG + 21 import（`row_hover` 仍未引用）。详见 `DECISIONS.md` 一三六。
- **未做/注意**：路线选择不跨页面持久化（进页默认沃雅妮莎）；空路线无“暂无章节”提示（按用户确认的空白口径）；斜线穿过左栏右侧空白是已确认方案；霜花带块间仍未做无缝拼接；没有改动其他局外页面/战斗/剧情/存档或背景。

### 5.14 选关页四次迭代：路线按钮改回 AI 整图 + 集中素材清单（2026-12-25 交接截点）

- **用户纠正**：路线按钮必须用提示词让 `game_material` 直接生成整张按钮，不得手拼底板/雪花/曲线，也不得弃用已跑通的生图管线；事故与硬规则见 `AGENTS.md §0.3`、`REGRESSIONS.md` 十六、`DECISIONS.md` 一三七。
- **已入库**：`geo/route_button_normal.png`、`geo/route_button_hover.png`（2048×512 透明 RGBA，4:1 整图）；normal job `imy30hlot8854c0` 的 `img-00` 已通过、`img-01`（反向）保留在 job 未入库；hover job `imy30kccaffd851` 的 `img-00` 已通过；active/focus 尚未生成。
- **页面**：3 条路线按钮 304×76、间距 20，整图显示不九宫格；选中态暂用 hover；字色按路线 `.darkened(0.60)`/提亮 8%；无独立雪花/曲线子节点；斜向面板/滚动/分隔线/空路线逻辑沿用 §9.3。
- **集中素材**：新增 `data/ui/ui_asset_catalog.json`（97 key/119 文件）、`ui_asset_catalog.gd`、`test_ui_asset_catalog.gd`；`ui_style.gd` 统一按 key 取图；home/welcome/选关/共享结霜改为 key 取图；战斗 HUD 只登记。清单对路线按钮记录 `job_id/index/approved/sha256`，测试逐字节校验。
- **当时仍待做（后续：存档 §5.15、设置 §5.16 已完成）**：active/focus AI 状态；全量门禁/计数同步；选人、图鉴、存档、设置四页的 UI 替换；反方向按钮的 hover/active。详见交接文档 §4–§7。
- **未做/范围（当时）**：未改选人/图鉴/存档/设置页面视觉，未改战斗 HUD 引用，未改背景文件。

### 5.15 存档页（继续游戏）三栏斜向档案簿落地（2026-12-25）

- **范围**：`saves.tscn` / `saves_page.gd` / `saves_result_row.gd`，新增 `saves_slot_card.gd`；主页「继续游戏」与暂停菜单「读取存档」共用；不改 `SaveService` / `SaveStore` / `SaveSearch`，不改删除直删语义与 50 槽 continue 页口径。
- **版式**：1728×920 `geo.sheet` 居中；左书脊（标题「继续游戏」+ 已使用存档 `03 / 50` + 返回主页）；中间 50 槽 5×10 全部可见；右侧检索/排序/ledger/行内改名；全屏 `ScreenFrostFrame` 底边贴屏；文案不用「·」「|」，除 03 / 50 外无斜杠拼标题和废话计数。
- **新素材**：U04 `kit.background.saves`、U51–U54 `kit.save_slot`（`normal/hover/pressed/empty_disabled`）、U30/U31 `kit.input`、U38 `kit.scroll_track`、U39–U41 `kit.scroll_grabber`，共 **5 key / 11 文件**，全部走 `game_material` 整图管线；U04–U51 人工审核，U30/U31/U38–U41 经用户「接下来您可以自己拿主意了」授权改自动审核。
- **素材计数**：集中清单 97 key/119 文件 → **102 key/130 文件**；`test_ui_asset_catalog` 17→22 项，新增逐张 provenance 与 sha256 守卫；`test_saves_page` 11→22、`test_saves_manage` 27→33；全量 **243 套件 / 9,708 断言**。
- **验证**：实拍 1920×1080 真实渲染；`test_saves_page` 22、`test_saves_manage` 33、`test_ui_asset_catalog` 22、`test_home_continue` 8、`test_pause_menu_save` 17、`test_save_ui_restore` 24 均通过；四卷指纹重签，digest 42/42 不变；L2 共享门禁与全量结果见 `doc/继续游戏UI改造_功能拆解与素材清单.md`。
- **仍待做（本轮之后）**：设置页在下一轮已完成（§5.16）；选人、图鉴两页；战斗内保存选择器仍为 10 槽；本页删除确认弹层与 1024×768 实拍未做；路线按钮 active/focus AI 状态仍未做。

### 5.16 设置页：左书脊 + 4×2 斜向瀑布按钮 + U05 背景（2026-12-25）

- **范围**：`settings.tscn` / `settings_page.gd`；不改 `settings.json` 的 7 个分辨率档位、默认档位、`DisplaySettings` 应用链路、成功/失败提示语义与返回主页行为；不新增设置类别与控件。
- **版式**：U05 `kit.background.settings`（雾面旧钟面与雪窗，雪庭远景）+ `geo.sheet` 1728×920 书页 + 共享 `ScreenFrostFrame` 四边结霜底边贴屏；左书脊为 `SETTINGS`、标题「设置」、`DISPLAY & WINDOW`、当前分辨率；右侧 4 行 × 2 列共 8 枚按钮（7 档位 + 返回主页），每行左移 38px 形成右上→左下斜向瀑布。
- **按钮**：复用 `geo.route_button` normal/hover 整图（2048×512，600×150 显示），当前档 = hover 整图 + `kit.icon.check` 冰蓝勾 + 左书脊当前值；点击后当前档与提示刷新；不再拼「（当前）」后缀；按下暂复用 hover。
- **按钮字体**：按用户追加要求放大并统一艺术字，全部使用左侧同款思源宋体 SemiBold 28px。
- **U05 素材**：`game_material` job `imy368uhla1a093` 的 index 1（人工审核选候选 2，用户选择），入库 `ui_bg_settings.png`（2560×1440，sha256 `599768e1…efc66`）；未选候选保留在 job；无手拼/改色。
- **计数与守卫**：集中清单 102 key/130 文件 → **103 key/131 文件**；`test_ui_asset_catalog` 22→24 项（U05 provenance/sha256/尺寸、route_button `settings` 标签）；新增 `test_settings_page` 18 项，含真实鼠标点击档位（1280×960 → 当前标记、4:3 小字、提示、偏好）与真实点击返回主页；`test_ui_aspect` 61 项继续通过；四卷指纹重签、digest 42/42 不变；全量 **244 套件 / 9,728 断言**。
- **验证记录**：`doc/设置页UI改造_功能拆解与素材清单.md`（含最终实装预览与门禁结果）。
- **仍待做**：选人、图鉴两页；路线按钮 active/focus 整图；本页未做专用 current/pressed 整图（用户已确认复用方案）。

### 5.17 图鉴页：动态档案 + 正面矩形舞台/卷宗/技能条（2026-12-26）

- **范围与版式**：`codex.tscn` / `codex_page.gd` 改为只读 Galgame 式档案页；左书脊三页签；舞台 U61b `kit.codex_stage` 750×750，立绘固定区 560×480；右侧卷宗 U62 `kit.codex_dossier` 685.71×750，内容 560×620；技能条 U63 `kit.codex_skill_row` 560×140；底部 72px 头像索引 `kit.codex_token` 三态；背景 U03 `kit.background.codex`；四边共享 `ScreenFrostFrame` 底边贴屏。
- **交互**：页签与头像索引真实点击；技能条箭头位于条框垂直中心 `(560-70, (140-26)/2)`，展开同宽详情抽屉（完整描述 + 长简介 + 台词，默认收拢，只开一条）；无技能单位显示 `NO SKILL`；敌人页签叠只作用于结霜层的血霜 shader（0.32s 渐变）；立绘/模型真实点击切换，0.28s 双像交叉 + 霜纹遮罩，模型层可旋转；所有立绘/模型/卷宗技能由单位 JSON 驱动。
- **动态数据**：18 个单位加 `codex` 块（角色 2、NPC 8、敌人 8）；3 位文档 NPC 迁为正式单位与 9 个技能文件；`CodexCatalog` 只扫描 `data/units`，技能由 `ContentRegistry.expand_skills()` 展开；旧 `data/codex/codex.json` / `npc_docs.json` 与 `codex` 内容族退役；`test_architecture.mjs` 新增禁令防回退；`long_description` / `lines` 仅先写入 Vodyanitsa 3 个技能，其他技能可按需补。
- **素材与守卫**：U03/U61b/U62/U63/U56–U58 入库 `assets/ui/kit/`，`5 key / 7 文件`；catalog provenance 含 job/index/approved/sha256；清单 **108 key / 138 文件**，`test_ui_asset_catalog` **26 项**，`test_codex_page` **46 项**（真实点击页签/头像/箭头/模型切换/旋转/返回），`test_ui_aspect` 覆盖 codex（70 项）；`test_architecture` 通过。
- **门禁记录**：全量 **244 套件 / 9,756 断言 / 0 失败 / 111.2s**；`check_volumes.ps1 -Scope shared` 全门禁 **254s PASS**；四卷指纹已重签，`volume_digest` 42/42 不变，flow 71/71；旧 `codex` 数据族移除后的指纹已更新；详见 `doc/图鉴UI改造_功能拆解与素材清单.md`。
- **仍待做**：敌人技能单张图标缺口（幽灵等 `icon` 为空/指向特效序列）；更多技能的长简介与台词文案；选人页仍沿用旧 UI。

### 5.18 开幕欢迎页：Godot 启动图 + Lunar-Flare Studios Splash + 十四行诗滚动（2026-12-26）

- **启动流**：`project.godot` 的 boot splash（Godot 官方默认启动图原图 `ui.splash.godot_boot`，`keep` 适配窗口、最短 1500ms、黑底）→ `studio_splash.tscn`（U64/U65，2.6s，其中停留 2.0s）→ `opening_poem.tscn`（42s 黑底白字诗篇，SKIP）→ `home.tscn`；无 BGM。
- **旧页退役**：删除 `welcome.tscn`、`welcome_page.gd`、`welcome.json`、`welcome.ogg`、`welcome_bg.jpg`（及导入 sidecar）；catalog 移除 `ui.background.welcome`。旧欢迎页 BGM 不再播放；主页/关卡既有 BGM 保留。
- **Splash 新素材**：U64 Logo（job `imy3c1yr239d0f2` #1，1024×1024 RGBA 透明底）与 U65 背景（job `imy3c1zwz02e3a9` #0，2560×1440，上下约 8% 纯黑电影黑边）均 `game_material` auto 审核；另以 Godot 4.7.2 官方默认启动图原图作首屏（800×600，非 AI、无重绘）。新增 3 key / 3 文件，catalog 最终 **110 key / 140 文件**。
- **诗篇**：HF-Poet 英文 + 霞鹜文楷中文艺术字，纯白字、纯黑底，14 对 4+4+4+2；用户原文中文第 5 行在逗号处拆为两行并与英文 5–6 行对齐，所有词句与 ■■■■■ 保留；42s 自动上滚、右下 `SKIP >>`、任意输入跳过。
- **守卫与记录**：`test_splash_flow` 21、`test_opening_poem` 20、`test_ui_aspect` 74（含两新场景）、`test_ui_asset_catalog` 30、`test_architecture` 新禁令；全量 **246 套件 / 9,801 断言 / 0 失败 / WALL 128.3s**，`check_volumes.ps1 -Scope shared` **PASS（266s）**；指纹重签、digest 42/42、flow 71/71；详见 `doc/开幕欢迎页_Splash技术规范与素材清单.md`。

### 5.19 选人/出击准备页：晨雪玻璃 + 右上切角 + 自由选人接口（2026-12-27）

- **用户审核**：先按老规矩提交现状调查与预览脚本 `game/tools/showcase/party_select_preview.gd` + 多状态实拍（待审核）；用户逐项确认版式/复用选关页雪湖背景/立绘覆盖名单区 622 宽/浅玻璃切角选择器 + 分段页签/新文案与 3 列补空槽；并追加口径「把所有圆角矩形改为方角长方形，斜切右上角」与「必须留下可以自由选人的接口（底部提示『自由选人模式』、允许多选、选中卡右上角对勾；可先不实现）」。
- **页面**：`party_select_page.gd` 重写为整页 `kit.background.level_select` + `geo.sheet` 1728×920 + 左标题栏 + `ScreenFrostFrame`；3 列 196×236 右上切角卡 + 虚线上切角空槽；右侧 `kit.codex_dossier` 685.71×750 卷宗（560×620 内滚区 + kit 滚动条）；配装切角浅玻璃选择器 + 浅玻璃 PopupMenu；4 页签改浅玻璃分段 + 信息片；立绘覆盖名单区 622 宽、大图 574×518；高难度 `kit.warning_strip` + `kit.modal_panel_danger` 900×482；名称优先 `codex.display_name`（沃雅妮莎/薇斯纳）；自绘圆角全部替换为 `ChamferStyleBox` 右上切角。拆出 `party_select_style/widgets/detail/empty_slot/title_rail/footer/art_overlay/briefing_overlay.gd`，页面 775 行。
- **自由选人接口**：`set_free_selection_available(available, candidates=[], max_select=0, initial_selected=[])` + `is_free_selection_available/is_free_selection_mode/free_selection_candidates/free_selection_max/free_selection_selected/free_selection_hint_text`；默认关闭，候选空回退 `PartyBuilder.selectable`；底部切角提示「自由选人模式」+ 候选人可多选 + 选中卡右上角 `kit.icon.check` 对勾；上限/非法候选 Reject.warn + 底栏文案；自由选人结果与固定名单不一致时 `_build_party_members` 明确拒绝并留痕（真正自由选人队伍构建未接）。
- **素材**：**零新增**；全部复用 `kit.background.level_select`、`geo.sheet`、`kit.codex_dossier`、`kit.warning_strip`、`kit.modal_panel_danger`、`kit.skill_icon_frame`、`kit.pill`、`kit.divider`、`kit.icon.*`、`geo.button.*`、`kit.scroll_*`、`ScreenFrostFrame` 与既有小人/立绘/技能图。catalog 173 key / 203 文件不变，源码/样式金标/指纹无需重签；未改 `ui_style.gd` / `chamfer_style_box.gd`。
- **数据修复**：`PartyBuilder.default_loadout_of/default_weapon_of` 清理 JSON `null` → 空串（不再产生 `"<null>"` 装备 id）；`test_party_builder` 21→23。
- **守卫**：`test_party_select_page` 51→81（含真实像素点击卡片/页签、立绘覆盖 622 + 间隙 16、切角选择器/PopupMenu 主题、4 分段页签、自由选人接口全部开关/对勾/上限拒绝/出击拒绝/非法候选/null 空串）；`test_vol3_difficulty_ui` 69、`test_vol3_click_flow` 23（真实点击简报开关）、`test_ui_aspect` 104、`test_dev_items` 15；全量 **251 套件 / 10,101 断言 / 0 失败 / WALL 56s**；`check_volumes.ps1 -Scope shared` PASS（指纹一致、未重签）。
- **实拍**：`_vendor/glass_evidence/选人调查/选人实装_*`（妖精村/高难度/敌情简报/立绘/自由选人模式/配装下拉/4:3/超宽/总览）；方案预览 `选人重构预览_*` 与现状对照保留。详见 `doc/选人页面UI改造_调查与方案预览.md` §6、DECISIONS 一九四。
- **后续修复（2026-12-27）火/雷元素图标补齐**：`kit.icon.element_fire`（job `imy4p8ty90c95bf` #0）、`kit.icon.element_thunder`（job `imy4p8tzf4e2c57` #0），game_material auto 审核 + 128×128 入库；`UiStyle.ELEMENT_ICON_KEYS` 补齐 5 元素；catalog **175 key / 205 文件**，四卷指纹重签；详见 DECISIONS 一九五。

## 6. 可选增强包（23 张；不计入 54）

| 编号 | 资产 | 张数 | 用途 |
|---|---|---:|---|
| V01–V07 | `ui_icon_stat_{hp,speed,shoot,strike,will,motive,def}.png` | 7 | 选人/图鉴详情 7 项数值的图标（当前是纯 Label，增强可读与精美度） |
| V08–V16 | `ui_icon_{back,search,sort,edit,delete,lock,check,warning,close}.png` | 9 | 按钮/输入/徽标的统一线性图标；替代文字符号或空图标位 |
| V17–V19 | `ui_icon_element_{cryo,hydro,anemo}.png` | 3 | 元素胶囊内的小图标（也可先复用现有 `UI_Icon_Element_*`） |
| V20 | `ui_skill_icon_frame.png` | 1 | 详情技能行 40×40 内容图标的冰花框 |
| V21 | `ui_art_gallery_frame.png` | 1 | 立绘侧栏专用「画框」外框（U06 的豪华替代） |
| V22 | `ui_modal_panel_danger.png` | 1 | 高难度敌情简报的专用红边大面板 |
| V23 | `ui_warning_strip.png` | 1 | 高难度警告条底托（当前只有红字 Label） |

可选合计 23 张；若全部做，**待定制 54 + 23 = 77 张**。加上已完成的 7 张，整套非战斗 UI 图片合计 **84 张**。

## 7. 后续接线影响（选关、存档、设置、图鉴、选人已落地）

> 选关页已于 2026-12-24 按本节原则完成接入（§5.10），存档页见 §5.15，设置页见 §5.16，图鉴页见 §5.17，选人/出击准备页见 §5.19（2026-12-27，全部五页已落地）；下面保留历史接线说明。

- 资产落地后的接线预计涉及：新共享 `UiKit` 样式入口（扩展现有 `UiStyle`，不要另起平行样式系统）→ 把 `UiStyle.panel_style/pill` 和选关/选人/图鉴/存档/设置中的 `StyleBoxFlat` 替换成 `StyleBoxTexture`；给存档/设置的默认 `Button`/`LineEdit`/`OptionButton`/`ScrollContainer`/`TabContainer` 建统一 `Theme`；把 5 个页面背景改为加载 U01–U05 的 `TextureRect`；保留所有现有 Label/语义/信号。
- 字体颜色需按 B 晨雪玻璃改为深蓝字（涉及 `UiStyle` 的 `TEXT_MAIN/TEXT_DIM/...` 与各页显式颜色）；高难度/删除保留深红强调。**这是后续的视觉接线，不改战斗逻辑。**
- 需要新的 hover 状态接线：选关卡（当前只有点击进入，无 hover）、小人卡（当前选中态只切边框）、存档槽/按钮等；不改变点击命中和状态所有权。
- 预计需回归：`test_level_select_page`、`test_party_select_page`、`test_codex_page`、`test_saves_page`、`test_saves_manage`、`test_ui_aspect`（目前只覆盖 welcome/home/settings/level_select，建议后续扩展 saves/party/codex 的可视范围）、`test_party_builder` 等；战斗 UI 套件不应受影响。
- 保留的运行时层：文字/渐变 shader、雪尘/星点、模态暗幕、tween；这些不是面板/控件默认皮。若将来要求 100% 贴图化，再另立“全屏覆盖/遮罩图”清单。

## 8. 开放项 / 风险

- 5 页背景是新增的整幅美术，需保证 4:3/5:4 裁切后标题/关卡卡/详情面板位置仍可读（面板布局在 expand 下已有逻辑视口；背景按 cover 自适应）。
- B 晨雪玻璃会改变这 5 页“深蓝底 + 浅字”的既有色觉；需要完整回归，避免出现深蓝字压在深色背景或低对比高难度红字上。
- 存档页的 50 个槽位与多行文本需要确认槽位皮在 1024×768 与 2560×1440 下都不截字；小字与按钮高度仍是现有逻辑。
- 可选图标 23 张已全部生成并入库 `game/assets/ui/kit/`；选关页已使用其中的返回、锁定、已通关、高难度警告 4 个图标，其余 19 张留给后续页面。
- HFPoet 授权、字体以外的素材许可不在本清单范围；字体相关见 `doc/Galgame中文字体替换说明.md`。
- 调查阶段没有生成资产，也没有改生产代码；2026-12-24 按用户批准完成了选关页范例的 44 张资产生成与接线，详见 §5.10 与 `DECISIONS.md` 一三三。临时探针均已删除，不入库。

## 9. 调查依据

- 代码：`game/scripts/ui/level_select_page.gd`、`party_select_page.gd`、`party_select_widgets.gd`、`codex_page.gd`、`saves_page.gd`、`saves_result_row.gd`、`settings_page.gd`、`ui_style.gd`、`dashed_frame.gd`、`house_scene.gd`；`game/scenes/ui/{saves,settings,level_select,party_select,codex}.tscn`、`game/scenes/battle/house.tscn`。
- 数据：`game/data/campaign/campaign.json`（3 节点/3 线）、`game/data/ui/saves.json`（50 槽/5 列）、`game/data/ui/settings.json`（7 档）、`game/data/ui/typography.json`（字体已完成）。
- 既有规范/盘点：`doc/UI_Galgame风格基准与苍星冰花设计规范.md`、`doc/UI资产盘点与冰雪主题替换清单.md`、`doc/Galgame中文字体替换说明.md`。
- 实拍：目前 5 个页面在 1024×768 下的真实窗口画面（临时目录；仅作判断，不作为仓库资产）。
