# 选人页面 UI 改造：现状调查、功能拆解与方案预览（待审核）

> 日期：2026-12-27
> 状态：**用户已审核通过 5 项方案（2026-12-27），生产页面已按本方案重制实装，并预留自由选人接口**（详见文末「六、审核结论与实装记录」；前五章保留方案预览时的调查与预演记录，其中“生产未改动/待审核”为当时状态）。
> 预览方式：用现有晨雪玻璃 / 星序索引 / 图鉴套件素材，按图鉴、继续游戏、设置、选关页的“整页背景 + geo.sheet 1728×920 + 左标题栏 + ScreenFrostFrame”格式，预演“出击准备”页重构后的最终观感。
> 风格修订（用户本轮口径）：**所有原圆角矩形改为方角长方形并斜切右上角**（与 geo.sheet / 战斗次级面板的右上切角语言一致）；预览里自绘的卡片、选择器、页签信息片、立绘面板、空槽虚线框、旋转按钮等已全部改为 `ChamferStyleBox` 右上切角；`kit.codex_dossier` / `kit.modal_panel_danger` / `kit.warning_strip` / `kit.pill` 等既有共享素材保持原样。

## 预览（重构后预演，1920×1080）

主预览：妖精村普通关（2 人已锁定 + 1 空位；右侧角色卷宗 + 配装/技能/页签；整套右上切角矩形）

![选人重构预览 妖精村](../_vendor/glass_evidence/选人调查/选人重构预览_妖精村_1920x1080.png)

四态总览：普通关 / 高难度（警告 + 敌情简报按钮）/ 敌情简报弹窗 / 立绘预览

![选人重构预览 总览](../_vendor/glass_evidence/选人调查/选人重构预览_总览.png)

补充状态：
- [高难度：第一次军事演习·上（5 人 + 警告条 + 敌情简报）](../_vendor/glass_evidence/选人调查/选人重构预览_高难度_1920x1080.png)
- [敌情简报弹窗（light modal_panel_danger）](../_vendor/glass_evidence/选人调查/选人重构预览_敌情简报_1920x1080.png)
- [立绘预览（覆盖名单区，右侧卷宗不动）](../_vendor/glass_evidence/选人调查/选人重构预览_立绘_1920x1080.png)
- [4:3 1024×768](../_vendor/glass_evidence/选人调查/选人重构预览_4x3_1024x768.png) / [超宽 2560×1080](../_vendor/glass_evidence/选人调查/选人重构预览_超宽2560x1080.png)

现状对照（改造前，供对比）：
- [现状总览](../_vendor/glass_evidence/选人调查/选人调查_现状总览.png)
- [现状_妖精村_1920×1080](../_vendor/glass_evidence/选人调查/现状_妖精村_1920x1080.png)、[现状_高难度](../_vendor/glass_evidence/选人调查/现状_高难度_1920x1080.png)、[现状_敌情简报](../_vendor/glass_evidence/选人调查/现状_敌情简报_1920x1080.png)、[现状_立绘](../_vendor/glass_evidence/选人调查/现状_立绘_1920x1080.png)、[现状_4:3](../_vendor/glass_evidence/选人调查/现状_妖精村_4x3_1024x768.png)、[现状_超宽](../_vendor/glass_evidence/选人调查/现状_妖精村_超宽2560x1080.png)

预览脚本（仅预览；可交互操作卡片选择、旋转、配装下拉、页签、立绘、敌情简报）：

```powershell
# 交互预览（默认妖精村；--level 可切训练关；Esc/关闭窗口退出）
godot --path game --resolution 1920x1080 -s res://tools/showcase/party_select_preview.gd
# 普通关
godot --path game --resolution 1920x1080 -s res://tools/showcase/party_select_preview.gd -- --level=res://data/maps/fairy_village_01.json --mode=default
# 高难度 + 敌情简报 / 立绘 / 指定选中（sel 从 0 起）
godot --path game --resolution 1920x1080 -s res://tools/showcase/party_select_preview.gd -- --level=res://data/maps/fairy_village_trainground.json --mode=briefing
godot --path game --resolution 1920x1080 -s res://tools/showcase/party_select_preview.gd -- --level=res://data/maps/fairy_village_01.json --mode=art --sel=1
# 任一样式可加 --out=<绝对路径.png> 直接存图；--bg=saves|settings|codex|level_select 切换整页背景对比
```

---

## 一、调查方法与页面现状

### 1.1 入口与角色

- 选关页 `level_select_page.gd` 选定关卡 → 写入 `LevelPick` → 切到 `res://scenes/ui/party_select.tscn`；本页“返回主页”回 `res://scenes/ui/home.tscn`；“出击”切 `res://scenes/battle/battle.tscn`。
- **页面语义不是自由选人/编队**：本关必需名单由关卡 JSON 的 `required_units` 决定且全部锁定（`PartyBuilder.selected = required_units`，`selectable` 当前所有关卡均为空）；其中 `auto_units` 为“系统自动加入”（不能配置/无立绘按钮），其余为可配装角色。本页真正做的事是：**查看本关固定出战名单 → 查看角色档案/技能/数值 → 为每人选择主武器/副武器/护甲/小道具 → 按需查看立绘与高难度敌情简报 → 出击落盘**。
- 页面数据来自 `PartyBuilder`（只读摘要）与 `LevelContract`（标题、地形、难度、单位/出生格/默认配装覆盖）；状态写入仍是既有唯一出口：`Save.record_party(...)`（落盘）与 `BattleRequest.set_pending(...)`（一次性请求），本页不持有存档/战斗规则。

### 1.2 现有节点与版式（1920×1080 实测）

`party_select.tscn` 根节点仅挂 `party_select_page.gd`，其余全部运行时构建：

```
PartySelect (Control 1920×1080)
├─ TextureRect（GradientTexture2D：PAGE_BG_TOP #0b1219 → PAGE_BG_BOTTOM #102028）
├─ MarginContainer(margin 32) → VBox(sep 18)
│  ├─ Header HBox：[标题「{关卡名} 出击准备」34 + 副题「{关卡名} {w}×{h}」14] + spacer + 胶囊「N 人已锁定」+ 胶囊「点小人右上角旋转」
│  ├─ Body HBox(sep 24)
│  │  ├─ ScrollContainer → GridContainer(4 列, 间距 16, 从 x=32 起)
│  │  │  └─ 卡片 Button 208×248 ×N（PanelContainer 圆角 16 深底 CARD_BG #141d27 + 小人预览/元素色描边/旋转↻/英文名/中文名/role 出生格）+ 空槽 DashedFrame ×(补满 4 的倍数)
│  │  └─ DetailPanel PanelContainer(宽 560, 贴右) → 内嵌 ScrollContainer → VBox：
│  │     元素胶囊 + 中文名 24 + 英文名 + 数值 7 项 + 4 个 OptionButton 配装 + 技能列表 + TabContainer(高 150, 4 页签) + 出生位置 + 自动加入胶囊
│  ├─ DifficultyWarning Label（仅高难度，红字自动换行）
│  └─ Footer HBox：状态文字 + [敌情简报(仅高难度)] + [切换立绘(有立绘时)] + [返回] + [出击]（统一高 44）
├─ ArtOverlay PanelContainer（顶层，默认隐藏；深色圆角 18 面板，宽 0→960 向左展开盖住名单；内为立绘 + 空标签）
└─ BriefingOverlay Control（仅高难度，z=50；全屏 Dim + CenterContainer + 820 宽深红圆角面板：标题/红规线/BriefingText/关闭）
```

实测 1920×1080 关键矩形：Header y≈32–118；卡片网格 x=32、y=126、宽 880（4 列）；详情栏 x=1328、y=126、560×852（普通关）/560×810（高难度）；底栏 y≈900；立绘展开 960 宽、右缘贴详情栏左-8；简报面板 820×460 居中。

### 1.3 现状问题清单（本次调查发现）

**视觉/设计语言**
1. **整页仍是旧深色海军蓝渐变**（`PAGE_BG_TOP/BOTTOM` + 扁平圆角 StyleBoxFlat），是当前唯一没有接入晨雪玻璃/星序索引版式的页面；与图鉴/继续游戏/设置/选关页（整页雪景背景 + geo.sheet 1728×920 + 左标题栏 + ScreenFrostFrame + 深墨字）完全不统一。
2. **圆角矩形“AI 味”**：卡片圆角 16、选择器圆角 8、弹层圆角 10、立绘面板圆角 18、旋转按钮圆形等；与 geo.sheet 的方角 + 右上切角语言冲突（本轮预览已全部改为 ChamferStyleBox）。
3. **默认 Godot TabContainer 未换皮**：详情底部的「主武器/副武器/护甲/小道具」页签保留默认灰白主题与默认边框，是页面上最明显的“没做完”控件（见现状截图）。
4. **无页面主视觉**：无专用背景/书页/结霜画框；旧立绘覆盖层是纯色圆角深底，仅裁切透明边后 contain，无画框/题字版式；高难度简报是深红扁平弹窗，与其它页面的晨雪玻璃弹层语言不一致。
5. **布局空转**：名单区固定 4 列 208px，普通关（妖精村/贝特佳勒湖 1–2 人）与超宽屏下与右栏之间出现大块空白；4:3 下依赖 canvas 缩放（按钮不越界测试通过，但信息密度低、留白比例失衡）。

**文案/信息**
6. Header 标题与副题重复关卡名（「妖精村 出击准备」+「妖精村 115×90」）；右上两枚胶囊是操作提示/可推导计数（「N 人已锁定」「点小人右上角旋转」），底部状态又有「队伍 N 人 装备已就绪」；与其它重制页的“少提示、少推导信息”口径不一致。
7. 立绘覆盖层右上角/页内没有明确的关闭控件，仅靠底栏按钮文字在「切换立绘/收起立绘」间切换；覆盖层标题为空标签；且覆盖层盖住卡片后仍能透出/看不到名单选择态。

**数据/技术债（实装时需处理）**
8. 颜色/尺寸硬编码散落：页面 `PAGE_BG_*`/`CARD_BG`/`HARD_WARNING_COLOR` 及十余处 `Color("...")`、`UiStyleClass.panel_style(...)` 直接写在页面/构件里，无页面皮肤层；换皮需先抽 `PartySelectStyle`（或 UiStyle 工厂）并补金标/解耦守卫。
9. `party_select_widgets.gd` 里 `_make_weapon_row()` 是**无调用点的旧实现**（`_make_loadout_rows` 已替代）；`build_tile(show_spawn, force_avatar)` 与 `_build_avatar_fallback()`、`_make_skill_row` 的旧参数分支当前选人页用不到（历史复用预留），重写时应退役或明确归属。
10. **默认配装空值字符串**：单位 JSON 的 `equipment.armor/gear` 为 `null` 时，`PartyBuilder.default_loadout_of()` 里的 `str(equipment.get("armor",""))` 会得到字符串 `"<null>"`；旧页面因 OptionButton 选中第 0 项「无」而看不出来，若用户不手动改就出击，可能把 `"<null>"` 带入存档/请求（预览脚本里已把空值规范化为空串）。实装前应先查 `record_party` 是否已清洗，建议在 PartyBuilder 统一转空串并补守卫。
11. 立绘仅 3 个角色有（`full_pic_in_scenerio/Vodyanitsa-support.png`、`Vesna-strike.png`、`Odette.png`），且 `auto_units`（阿廖莎/马克西姆/安妮西娅）与 NPC 按现行口径隐藏立绘按钮；特训 5 人中仅薇斯纳可看立绘，贝特佳勒湖（仅阿廖沙）永远没有立绘——新设计保留该口径，不为无立绘角色伪造素材。
12. **既有契约**（`test_party_select_page` 51 项 + `test_ui_aspect` + `test_vol3_difficulty_ui` + `test_vol3_click_flow` + `test_dev_items`）绑定了一批旧节点：Footer「返回」按钮、`OptionButton` 四件套、`TabContainer` 4 页签、`_art_overlay` 宽 960/右缘贴侧栏-8、空槽补满 4 的倍数、无「·」「|」文案、3 步出击流程、简报真实点击等；实装重排后需同步更新这些契约（保留业务/交互语义，不降低守卫强度）。

---

## 二、预览方案：重构后的“出击准备”

### 2.1 总体版式（对齐其它重制页）

| 区块 | 位置/尺寸（书页 1728×920 内部坐标） | 内容 |
|---|---|---|
| 整页背景 | 1920×1080 铺满 | 复用 `kit.background.level_select`（雪湖远景；与选关页衔接；`--bg=saves` 可看另一方案） |
| 中央书页 | 1728×920 居中 | `geo.sheet`（右上切角半透明晨雪书页） |
| 四边结霜 | 全屏最上层 | `ScreenFrostFrame`（与图鉴/继续游戏/设置/选关一致，底边贴屏） |
| 左标题栏 | x=56，宽约 280 | Kicker `S O R T I E   P R E P A R A T I O N`（12 GEO_ACCENT）→ 衬线大标题「出击准备」72 KIT_INK → 英文副题 → 细线 → 「出击关卡」+ 关卡名（≤6 字 30 / 长名 22，自动裁切）+「地形 w × h」；高难度在其下显示 `kit.warning_strip` 警告条（警告图标 + 数据化文案）；底部「返回主页」geo secondary + 返回图标（y=820，高 40） |
| 出战名单 | x=368，宽 612；标题 y=50，网格 y=98 | 标题「出战名单」+ 细线；3 列 × 196×236 右上切角卡片（间距 12）；末尾按 3 列补短虚线右上切角空槽（沿用“补空槽”旧口径，列数随新网格） |
| 角色卷宗 | x=1006.29，y=48，685.71×750 | `kit.codex_dossier` 原尺寸卷宗框（与图鉴同款）；内部滚动区 560×620（同图鉴 CONTENT_POS）+ 图鉴同款自定义 VScrollBar（右侧 618,106,24×562）；不透明内容直接读数据 |
| 底部状态与按钮 | y=820，高 40 | 左：状态「装备已就绪  可以出击」；右（从右往左排列）：[出击 geo primary 156×40, 18px] ← [切换立绘 geo secondary 120×40] ← [敌情简报 geo danger 128×40 + 警告图标]（仅高难度） |
| 立绘覆盖层 | x=368，宽 622（名单区），y=48，高 750 | 浅玻璃方角 + 右上切角面板（不透出底层名单）；Kicker、角色名（衬线 30）、英文副题、立绘展示板（574×518，右上切角，立绘按透明边裁切后 contain，原图约 574×470）、底行 元素/定位/出生位置；开放时底栏按钮变「收起立绘」，右侧卷宗保持不动 |
| 敌情简报弹层 | 全屏 Dim + 居中 | `kit.modal_panel_danger` 900×482 浅色红霜弹层（内容边距 68/48/68/40）：标题「敌情简报」衬线 30 深红 + 英文小标 + 细线 + `EnemyBriefing` 文本 15px 深墨 + 「关闭」geo danger 128×40；点击关闭按钮或重开按钮以外保留真实数据文案 |

### 2.2 视觉/交互细节

- **右上切角语言**：名单卡片（常态/悬停/选中、空槽虚线）、旋转按钮、配装选择器、下拉弹层/hover、页签下信息片、立绘面板与立绘展示板全部改为方角长方形 + 右上切角（`ChamferStyleBox`）；选中卡片：GEO_ACCENT 2px 边 + 更实底 + 白色内细线；常态 1px 蓝灰边 + 淡白玻璃底。
- **卡片**：元素胶囊（`kit.pill`，冰/水/风带元素图标；其它元素无图标则纯文字，不硬凑旧图标）+ 旋转按钮「↻」（右上切角小方钮，tooltip 旋转 前/右/后/左，真实旋转小人）+ 小人预览（`PawnPreview`，高约 100）+ 英文名 9px → 中文名 15px（`codex.display_name` 优先：沃雅妮莎/薇斯纳；其余用 unit.name）→ role + 出生格 10px。
- **卷宗**：名称用 `display_name`（≤10 字 30 衬线，否则 24）；英文名 letterspace 9；元素 `kit.pill`；7 项数值沿用图鉴卷宗同款（`kit.icon.stat_*` 15px + 9px 标签 + 16px 数值，4 列网格）；`kit.divider` 分隔；装备区四个右上切角浅玻璃选择器（真实 PopupMenu 浅玻璃列表；主武器/副武器/护甲/小道具选项与 `DevMode` 可见性口径不变）；技能区保留全部描述（`kit.skill_icon_frame` 48×48 + 实际技能图标 36 + 衬线名 16 + 主动/被动/CD/AP `kit.pill` + 12px 描述自动换行）；**用“浅玻璃分段页签 + 信息片”替代默认 TabContainer**（4 项：主武器/副武器/护甲/小道具，选中深墨 + GEO_ACCENT 下划线，信息片显示 `weapon_info_text/equipment_info_text`，右上切角）；底部「出生位置」+「可配装 / 系统自动加入（锁图标）」胶囊；内容超出 620 时按图鉴同款滚动条滚动。
- **高难度**：左标题栏 `kit.warning_strip`（高难度提醒标题 + 数据化 HARD_WARNING_TEXT 自动换行），底栏「敌情简报」geo danger + 警告图标；弹层 `kit.modal_panel_danger` 浅色红霜语言与其它页统一。
- **文案调整（相对旧页，可在审核时否决）**：标题不再在副题重复关卡名（左栏独立关卡名/地形）；去掉顶部两枚操作提示/推导胶囊；返回按钮改「返回主页」置左栏底部（与其它重制页一致）；底部状态改为「装备已就绪  可以出击」（无「·」「|」、无队伍人数重复）；未使用「空位」之外的新推导统计；「空位」保留（旧用户 2026-11-25 要求补满整行）。
- **保留的业务语义**：必出名单/锁定名单不变；不提供自由换人（当前所有关卡 selectable 为空，预览不伪造该功能）；配装默认值与 dev_only 可见性来自既有数据/DevMode；出击仍走 3 步（组队→写档→请求）；立绘仅非 auto 且有 `full_pic_in_scenerio/<avatar>.png` 的角色显示（自动隐藏按钮并收起）；高难度判定仍由 `LevelContract.difficulty=hard` 驱动；敌情简报文本仍由 `EnemyBriefing.build(level)` 生成。

---

## 三、素材清单（本预览全部复用现有素材，未新生成）

### 3.1 复用的共享素材（全部已登记在 ui_asset_catalog.json）

| 用途 | 素材 key / 资源 |
|---|---|
| 整页背景 | `kit.background.level_select`（备选对比：`kit.background.saves/settings/codex`，预览脚本 `--bg=` 可切） |
| 书页底板 | `geo.sheet`（九宫格 48，右上切角） |
| 四边结霜 | `ScreenFrostFrame`（使用 `button.ice_frost_corner`、`button.ice_frost_garland`） |
| 角色卷宗框 | `kit.codex_dossier`（685.71×750，图鉴同款） |
| 弹层/警告 | `kit.modal_panel_danger`（敌情简报 900×482）、`kit.warning_strip`（左栏警告条） |
| 分隔/胶囊/技能框 | `kit.divider`、`kit.pill`、`kit.skill_icon_frame` |
| 数值/功能图标 | `kit.icon.stat_{hp,speed,shoot,strike,will,motive,def}`、`kit.icon.lock`、`kit.icon.warning`、`kit.icon.back`、`kit.icon.element_{cryo,hydro,anemo}` |
| 按钮/滚动条 | `geo.button.primary/secondary/danger`（四态 + 焦点环）、`geo.focus_ring`、`kit.scroll_track`、`kit.scroll_grabber`（normal/hover/pressed） |
| 字体 | `SourceHanSerifCN-SemiBold.otf`（标题/角色名/技能名/节标题）、`SourceHanSansCN-Regular.otf`（正文） |
| 内容图（只读） | 角色小人（`PawnPreview` + pawn 配置）、立绘 `assets/ui/avatar/full_pic_in_scenerio/*.png`（裁透明边后 contain）、技能图标（技能 JSON `icon`） |
| 几何件 | 右上切角样式复用 `scripts/ui/chamfer_style_box.gd`（唯一新代码在预览脚本内，不改共享组件） |

### 3.2 明确未使用 / 不新增

- 未使用旧 `button.select_pawns_frame`（图鉴轮已判定旧 UI 停用）、旧 `button.chat_frame`、旧圆角自绘面板。
- 未为新页面生成任何新图片；如审核后希望“出击准备”有专属整页背景（而不是复用选关页雪湖），可另走 `game_material` 生成 1 张 U 编号背景并入库；预览阶段不先斩后奏。
- 未改 `ui_asset_catalog.json`、`ui_style.gd`、`chamfer_style_box.gd`、既有场景与测试。

---

## 四、待审核事项（请您确认后我再实装）

1. **整体方案/版式**：书页 + 左标题栏 + 3 列切角卡片 + 右侧图鉴卷宗 + 底栏按钮，是否就是想要的方向？
2. **背景**：预览复用 `kit.background.level_select`（雪湖，与选关衔接）是否接受？还是希望为“出击准备”单独生成一张专属背景（不在本轮预览里，需您点头后再走管线）？
3. **立绘覆盖层**：预览为盖住名单区 622 宽（右卷宗不动）、大立绘 + 浅玻璃托板；旧版是 960 宽深色面板。是否接受新比例与样式（或改回全内容区大画框）？
4. **配装与页签**：预览把默认 TabContainer 换成浅玻璃分段页签 + 信息片，配装用切角浅玻璃选择器（下拉为真实 PopupMenu 浅玻璃）；是否接受实装时替换（需同步改 `test_party_select_page` 的页签/下拉契约断言）？
5. **文案/入口**：左栏「返回主页」、去掉顶部两枚提示/计数胶囊、底部状态改为「装备已就绪  可以出击」、标题/副题不再重复关卡名——是否有需要保留的旧文案（例如必须保留“点小人右上角旋转”提示或“队伍 N 人”）？
6. **空槽与卡片列数**：预览按 3 列补空槽（2 人→1 个空位，5 人→1 个空位）；旧版为 4 列补满。是否接受 3 列切角卡片（或保持 4 列小卡）？
7. **实装范围**：如批准，下一步将把预览方案落进 `party_select_page.gd` / `party_select_widgets.gd`，保留 `PartyBuilder/Save/BattleRequest/EnemyBriefing/DevMode` 契约，补/改守卫后跑全量；同时处理调查发现：默认配装 `<null>` 空串规范化、退役无调用旧 helper。

---

## 五、防回归清单（实装阶段预登记）

- 业务/数据：`test_party_builder`（21）、`test_party_select_page`（现 51，节点契约随新样式更新但保留：固定名单、默认详情第一人、英文名在中文名前、旋转循环、四件套配装与下拉弹层主题、技能/武器展示、出击与返回同高且 ≤48 且底栏不出屏、有立绘角色显示切换立绘/无立绘与自动加入隐藏并自动收起、立绘覆盖层与右栏不动、简报入口/关闭、3 步出击写档/请求一次性、无「·」「|」文案、默认关卡来自 campaign 数据）。
- 高难度/真实点击：`test_vol3_difficulty_ui`（警告/简报/数据化文案）、`test_vol3_click_flow`（真实像素点击敌情简报打开/关闭）、`test_dev_items`（开发者专属物品显隐）。
- 版式/多分辨率：`test_ui_aspect`（1920×1080 / 1024×768 / 1280×1024 / 2560×1080 页面铺满且可见按钮在视口内）。
- 素材/解耦：新增样式若抽层，补 `test_battle_ui_decoupling` 同级的页面源码守卫（禁止页面内硬编码配色/旧圆角）；`volume_fingerprints.json` 重签；全量门禁。


---

## 六、审核结论与实装记录（2026-12-27）

### 6.1 用户审核结论

用户逐项确认：
1. 整体方案/版式：**完全符合预期**；
2. 背景复用选关页雪湖 `kit.background.level_select`：**可以复用**；
3. 立绘覆盖名单区 622 宽 + 大立绘 + 浅玻璃托板（右侧卷宗不动）：**完全正确**；
4. 配装选择器与 4 页签改浅玻璃切角按钮 + 分段页签（替换默认 OptionButton/TabContainer）：**完全正确**；
5. 文案（左栏「返回主页」、去掉顶部提示/计数胶囊、底栏「装备已就绪  可以出击」、标题不再重复关卡名）与 3 列补空槽：**完全正确**。

追加硬性要求（本轮已落接口，默认不启用）：
> 必须留下可以自由选人的接口。可以选人的时候，底部会加提示「自由选人模式」，允许多选，多选时被选中的小人右上角带对勾图标。这一部分可以先不用实现，但必须把接口留下来。

### 6.2 实装文件（全部表现层；数据/规则/状态所有者未变）

| 文件 | 职责 |
|---|---|
| `game/scripts/ui/party_select_page.gd`（775 行） | 页面装配与流程：背景/书页/左栏/名单/卷宗框/立绘覆盖层/高难度简报；选人、配装回调、立绘开关、敌情简报、出击 3 步、自由选人接口与出击守卫 |
| `party_select_style.gd` | 重制版样式库：版式常量、字体标签助手、所有右上切角方角矩形（`ChamferStyleBox`）工厂、浅玻璃 PopupMenu 主题 |
| `party_select_widgets.gd` | 名单卡（整卡 Button + 元素胶囊 + 旋转 + 自由选人对勾位 + 小人/英文名/中文名/role）、空槽、配装数据助手（保留旧 API，退役旧深色 `fill_detail`/`_make_weapon_row` 等死代码） |
| `party_select_detail.gd` | 右侧档案卷宗内容：名字/元素/数值图标/切角选择器 + 浅玻璃 PopupMenu/技能白框行/分段页签 + 信息片/出生位置胶囊 |
| `party_select_title_rail.gd` | 左标题栏：Kicker/衬线「出击准备」/副题/关卡+地形/高难度 `kit.warning_strip`/返回主页 |
| `party_select_footer.gd` | 底栏：状态文案 + 自由选人模式提示 + 返回/立绘/敌情简报/出击按钮定位 |
| `party_select_art_overlay.gd` | 立绘覆盖层：622 宽右上切角浅玻璃面板 + 574×518 立绘托板 + 淡入淡出 |
| `party_select_briefing_overlay.gd` | 高难度简报弹层：`kit.modal_panel_danger` 900×482 浅色红霜 + BriefingText + 关闭 |
| `party_select_empty_slot.gd` | 空槽：方角 + 右上切角虚线轮廓 + 「空位」 |
| `game/scripts/systems/campaign/party_builder.gd` | `default_loadout_of / default_weapon_of` 清理 JSON `null`：不再把 `str(null)="<null>"` 当装备 id 写入请求/存档（调查项 10 根治） |

选人页本体未新增 UI 素材；当时 `ui_asset_catalog.json`（173 key / 203 文件）、`ui_style.gd`、`chamfer_style_box.gd`、所有 kit 图均未改（随后按用户报障补齐火/雷元素图标，catalog → 175 key / 205 文件，详见 §6.6）。旧 `party_select.tscn` 根节点未改。

### 6.3 自由选人接口（预留；默认关闭）

```gdscript
# 页面公开接口（party_select_page.gd）
func set_free_selection_available(available: bool, candidates: Array = [],
        max_select: int = 0, initial_selected: Array = []) -> void
func is_free_selection_available() -> bool
func is_free_selection_mode() -> bool
func free_selection_candidates() -> Array[String]
func free_selection_max() -> int
func free_selection_selected() -> Array[String]
func free_selection_hint_text() -> String   # 固定 "自由选人模式"
const FREE_MODE_HINT_TEXT = "自由选人模式"
```

行为约定：
- **默认关闭**：不调用时页面行为与审核通过的固定名单版完全一致。
- `candidates` 为空时回退 `PartyBuilder.selectable`（本关非自动加入的必出人选，例：妖精村 = `["vodyanitsa"]`）；候选必须在本关名单内，否则 `Reject.warn("选人", "自由选人候选不在本关名单", ...)` 并跳过；全部非法/空候选 → 拒绝开启 + `Reject.warn` + 底栏错误文案，不静默。
- `initial_selected` 为空默认勾选全部候选人；超过 `max_select` 时记录 `Reject.warn` 并截断到上限。`max_select=0` 表示不限。
- 开启后：底栏左侧出现切角提示 **「自由选人模式」**（`FreeModeHint`/`FreeModeHintLabel`，状态文案右移避让）；候选人卡片可多选切换（真实点击/信号均可）；被勾选的卡片右上角显示 `kit.icon.check` 对勾徽标（`FreeSelectCheck`，同时卡片 meta `free_selected=true` 并高亮）；当前查看角色可以不是已勾选角色。
- 超出上限 → 拒绝勾选，控制台 `Reject.warn("选人", "自由选人已满", ...)` + 底栏 `自由选人已满：最多可选 N 人` 双通道，不静默失败；仍会切到该角色查看档案。
- 关闭 `set_free_selection_available(false)`：隐藏提示、清空候选/已选/上限、隐藏全部对勾，恢复普通单选查看。
- **真正的自由选人队伍构建尚未接入**：`_build_party_members()` 在自由选人已开启且勾选结果与 `PartyBuilder.selected`（固定必出名单）不一致时，明确返回失败并 `Reject.warn("选人", "自由选人逻辑尚未接入，不能按当前勾选出击", ...)`；`_on_launch_pressed` 同步把原因写到底栏。后续接入时只需让队伍构建消费 `free_selection_selected()` 并放宽此守卫。
- 状态所有权：候选/已选/上限只是页面本地展示状态（所有者 = `PartySelectPage`），不写 `PartyBuilder.selected`、不落盘、不发战斗请求；登记见 `doc/20261130_2251/STATE_OWNERS.md`。

### 6.4 守卫与验收

- `test_party_select_page.gd` 51 → **81 项**：保留固定名单/默认第一人详情/英文名在中文名前/无「·」「|」文案/旋转顺序/反复切换不堆积/出击 3 步/存档与请求/默认关卡来自数据等旧语义；更新为新契约并新增：切角 Button 整卡、空槽 3 列补 1、4 切角选择器 + 浅玻璃 PopupMenu 主题 + 旧 OptionButton 退役、4 分段页签 + 旧 TabContainer 退役 + 信息片、真实像素点击卡片/页签、立绘覆盖宽 622 + 与卷宗间隙 16、默认 `null` 配装规范空串、自由选人接口全部开关/多选对勾/上限拒绝（Reject + HUD）/出击拒绝/回退 selectable/非法候选拒绝。
- `test_party_builder.gd` 21 → **23 项**：新增 JSON null 配装规范空串与默认主/副武器 id 守卫（旧 `str(null)` 代码会红）。
- `test_vol3_difficulty_ui.gd` **69 项**：更新为新标题/地形、旧提示胶囊退役、底栏状态统一、3 列补 1 空槽、底栏按钮顺序（敌情简报 < 切换立绘 < 出击，全局坐标）、警告深红 `#6e1b24`；保留高难度警告文案精确、简报自动统计/排除假人/关闭/底栏不溢出。
- `test_vol3_click_flow.gd` **23 项**：真实像素点击敌情简报打开/关闭在新页面与弹层上通过。
- `test_ui_aspect.gd` **104 项**：选人页 1920×1080 / 1024×768 / 1280×1024 / 2560×1080 页面铺满且可见按钮在视口内通过。
- 全量 `game/tools/run_all_tests.ps1`：**251 套件 / 10,101 断言 / 0 失败 / WALL 56s**；`check_volumes.ps1 -Scope shared`：**PASS**（章节审计 0 违规、四卷指纹一致、10,101 断言、WALL 53.3s）。素材/指纹未变（未重签）。
- 实装实拍（本地 `_vendor/glass_evidence/选人调查/`）：
  - `选人实装_妖精村_1920x1080.png`、`选人实装_高难度_1920x1080.png`、`选人实装_敌情简报_1920x1080.png`、`选人实装_立绘_1920x1080.png`、`选人实装_总览.png`
  - `选人实装_自由选人模式_1920x1080.png`（真实点击取消一名候选人后：底部提示「自由选人模式」+ 阿廖莎右上角对勾 + 切换查看沃雅妮莎）
  - `选人实装_配装下拉_1920x1080.png`（真实点击副武器选择器打开的浅玻璃 PopupMenu）
  - `选人实装_4x3_1024x768.png`、`选人实装_超宽2560x1080.png`
  - 方案预览与现状对照图仍保留在同一目录（`选人重构预览_*`、`现状_*`、`选人调查_现状总览.png`）。

### 6.5 未做 / 下一步

- 自由选人的**真正业务实现**（候选池数据/关卡配置、自由选人→队伍构建→存档/请求）按用户本轮口径未实现，仅留接口与守卫；外部接入点：`set_free_selection_available(...)` + `free_selection_selected()` + 放宽 `_build_party_members` 守卫。
- 未生成“出击准备”专属新背景（用户确认复用雪湖 `kit.background.level_select`）。
- 立绘仍仅 3 名角色有原图（沃雅妮莎/薇斯纳/奥黛塔）；阿廖莎/马克西姆/安妮西娅/帕拉萨提按现行口径隐藏立绘按钮，不伪造素材。
- 未改选关/图鉴/存档/设置/战斗页；未新增 Autoload/数据面/状态所有者；无反向依赖（表现层→数据/规则只读）。

### 6.6 后续修复（2026-12-27）：火/雷元素图标补齐 + 草/岩后备图标

- 用户报障：火元素角色（安妮西娅/帕拉萨提）只有「火」字没有图标。调查 5 元素（冰/水/风/火/雷）只缺 **火、雷**；用户批准「可以都做了」并选择 **自动审核**。
- `game_material.image` 生成并自动审核通过：`imy4p8ty90c95bf` #0（火）、`imy4p8tzf4e2c57` #0（雷），参考现有 cryo/hydro/anemo 三张 kit 图标；本地裁 alpha 边 + 预乘 Lanczos → 128×128（内容最大边 108，与现有图标同构图）；入库 `ui_icon_element_fire.png` / `ui_icon_element_thunder.png` + `.import`。
- `UiStyle.ELEMENT_ICON_KEYS` 补齐 fire/thunder，选人页元素胶囊 5 色都有图标；catalog 新增 2 key + provenance（selection=auto / job / 候选 / 源 sha / 入库 sha / 裁剪框）→ **175 key / 205 文件**；`test_ui_asset_catalog` 40→42；`volume_fingerprints.json` 重签（shared 新增 PNG）。
- 实拍：`_vendor/glass_evidence/选人调查/修复_火雷元素图标_1920x1080.png`、`元素图标_补齐总览.png`；全量 **251 套件 / 10,103 断言 / 0 失败 / WALL 56.9s**；`check_volumes.ps1 -Scope shared` PASS。
- 追加（同日晚些）：用户指出还缺「草」「岩」，先做后备图标。生成 `kit.icon.element_grass`（job `imy4pgsor31f8fe` #0）与 `kit.icon.element_rock`（job `imy4pgsovf15a15` #0），auto 审核；`UiStyle` 预接 `ELEMENT_COLORS/ELEMENT_NAMES/ELEMENT_ICON_KEYS`（草 #8fd36b / 岩 #e3b45f），以后角色 JSON 写 `element=grass/rock` 即直接显示；catalog **177 key / 207 文件**，7 元素图标齐全；实拍 `元素图标_七元素_总览.png`（当前无草/岩角色，未做页面实拍）；四卷指纹重签，全量 251 套件 / 10,103 断言 / 0 失败。
