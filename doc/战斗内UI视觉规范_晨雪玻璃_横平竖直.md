# 战斗内 UI 视觉规范（晨雪玻璃 · 横平竖直）— v1.0（2026-12-27 已批准冻结）

> 日期：2026-12-27（**v1.0 已批准冻结**；作为战斗内 UI 素材生成的唯一风格基准。§4 数值：用户答复「可以」；§9 七点答复已逐条落档）
> 依据：用户 2026-12-27 对「战斗内 UI 三问」的答复；`doc/UI_Galgame风格基准与苍星冰花设计规范.md`（B 晨雪玻璃材质、调色板、质量门槛）；`doc/战斗内UI改造_现状调查与交接.md`（七类划分、耦合契约、首批建议）。
> 相关代码入口：`game/scripts/ui/battle/battle_style.gd`（战斗 UI 素材唯一取图入口，2026-12-27 解耦建立）。

## 0. 一句话结论

**延续「晨雪玻璃」的浅冰白半透明 + 深蓝墨字 + 霜白/深蓝灰细线，但整张规范改为「横平竖直」的正交版面：不斜切、不平行四边形、不斜轨；边框纤细唯美（1–2px 细线 + 允许边缘霜花/星芒/卷草线饰），所有新插画性素材仍走 `game_material` 整图生成、自动审核 + 用户最终验收、同名覆盖并登记 provenance。**

## 1. 用户已确认口径（2026-12-27）

| 项 | 用户选择 |
|---|---|
| 风格 | **先出战斗 UI 视觉规范草案**。整体延续晨雪玻璃风格，但**不斜切（横平竖直）**；边框必须**纤细且唯美**，**可以有边缘装饰**；用规范文档固定风格 |
| 首批范围 | **HUD 固定层 + 低风险直接素材** |
| 审核模式 | **自动审核 + 用户最终验收** |
| 预算/节奏 | **每项 2 候选、失败最多重试 1 次**；首批先做一组再继续 |
| 旧素材处理 | **同名覆盖旧文件**（覆盖前留回滚点/备份，旧候选与旧图不擅自删除） |
| 等效性验收 | **现有对拍 + 新增战斗 UI 资产解析金标**（`game/tests/fixtures/battle_ui_asset_golden.json`，35 项语义→路径/贴图/九宫格）；保留 1920×1080 画面基线截图 |

> 未获用户明确通过前，**不得批量生成战斗 UI 新素材**，不得把草稿当最终风格；生成候选后贴给用户做最终验收，不自行跳过。
>
> **2026-12-27 批准记录**：用户答复 §4 建议 Token 数值「可以」，并通过提问工具逐条确认 §9 全部开放点（字体 / 技能图标画法 / 血条霜饰 / 聊天框·头像框霜饰密度 / 意图图标画布 / 首批节奏 / 立即开始），本规范冻结为 v1.0。

## 2. 范围与阶段

- **计入**：战斗内 HUD 固定层（顶栏/血条/行动轴/回合与结果横幅/波次条/信息面板/技能栏与槽位/角色技能面板/Toast/BOSS 顶栏）与直接可替换素材（通用技能图标、四档血条框、职业头像框、聊天框、剧情头像框、敌人意图图标、准星/状态/护甲/悔棋图标）。
- **同类延后（不进首批，但规范同样适用）**：结算页、失败重试、暂停菜单、战斗内存档选择、标题卡、任务面板、对话 SKIP/完成按钮等；棋盘交互高亮（范围/瞄准线/掩体/LoS/区域预警/意图阴影）保持高对比战术色语义，仅可在后续「只改画法、不改规则等价」的批次微调；技能特效序列、角色立绘/头像内容美术、小人、地图瓦片、子弹贴图**不是 UI 皮**，不在此规范范围。
- **阶段**：
  - 第 1 轮（解耦，已完成）：`BattleStyle` 唯一取图入口 + 清单接线 + 逻辑层移除 UI 素材路径 + 资产解析金标对拍。
  - 第 2 轮（本规范审批，**2026-12-27 已完成**）：用户通过 §4 建议 Token 数值并确认 §9 七点 → **冻结 v1.0**。
  - 第 3 轮（素材生成 + 验收）：按 §5.1 直接素材分组生成/覆盖 → 接入 → 截图/测试/门禁。
  - 第 4 轮（HUD 固定层皮肤）：按 §5.2 抽战斗皮肤层（颜色/字号/边距/底图/九宫格）并逐组件接线。**2026-12-27 已完成 BattleHud、CharacterSkillPanel、InfoPanel、自绘型组件（TurnOrderBar、TurnBanner、WaveBar、SkillSlot、VitalsBars）与 StoryView、SaveSlotPicker 的样式提取**（toast / 技能条黑底 / 贴边开关 / ROUND 标签 / 掩体按钮 / 角色技能面板与技能行 / 信息面板卡片·芯片·Hediff 表·标题按钮·公式 / 行动轴 / 横幅 / 波次条 / 技能槽 / 顶栏量表 / 目标提示·完成按钮·开场标题卡·说话人正文 / 存档槽位选择遮罩·标题·提示 → `BattleStyle` token 与工厂；`tests/fixtures/battle_ui_skin_golden.json` 样式金标 + 运行时/工厂对拍）；**2026-12-27 第 6 步收尾**：PauseMenu（遮罩/标题/提示透明度）、BattleResultLayer（标题/成绩/评价字号）、BattleUndoButton（可用/置灰 modulate）已提取到 `BattleStyle`（`test_battle_ui_decoupling` 131 项）；皮肤层边界定稿——剩余原始 `Color(` 均为语义/战术色、HeroPortrait 几何遮罩或 C 类单位表现（不在本规范 §2 范围）。

## 3. 硬性视觉规则（风格指纹，生成每一张都必须满足）

1. **横平竖直**：所有面板、按钮、卡片、槽位、对话框、头像框、横幅、标签一律**正交矩形/正交圆角矩形**；禁止平行四边形、梯形、切角斜边、斜向分隔线、斜轨、旋转或倾斜的装饰主体。装饰曲线只能贴边/在角部，不能改变控件轮廓的正交性。
2. **晨雪玻璃材质（浅色）延续**：
   - 底：冰白半透明，上亮下微青（`#F4FBFF` → `#D0ECFF`，透明度建议按 §4）；
   - 边：**纤细**霜白内描边（1px 视觉）+ 外侧极淡蓝灰阴影/第二道细线；
   - 字：**深蓝墨色** `#102B45`（正文）/ `#12314D` 或苍青作强调；文字由引擎叠加，**不烘进图**；
   - 禁止：写实 3D 冰晶、厚倒角、重金属、强斜面、高饱和色块、厚阴影、粗描边（>3px 视觉）。
3. **纤细唯美的边框**：主描边 1–2px 视觉宽度；允许双层细线（外深蓝灰 + 内霜白）；四角与四边可加**细线**霜花/星芒/卷草/六角雪花装饰；装饰必须细、透、留白，不能压住正文/数值/图标，不侵入内容安全区。
4. **边缘装饰规则**：母题只用「苍星（四/八芒星+星轨）」「冰花（六瓣霜花/六角雪花）」「纤细霜枝/卷草线」三类；单张素材主母题 ≤2 种；装饰放置于四角/四边；禁止把装饰铺满中心；不烘文字、不烘数字、不做多按钮拼贴。
5. **2D 平面插画风**：Galgame 级清透水彩/细线；2D 平涂优先；允许极细的冰蓝微光（面积克制）；**禁止**：3D、照片级、厚涂体积、金属/玻璃拟真反射、复杂纹理、水印、文字。
6. **透明与可读性**：透明 PNG（RGBA）；中心保留干净内容区；浅色地形/深色棋盘上都清晰可读；小尺寸（36px 图标、8px 高血条）下轮廓仍清楚；不得用「加厚边框」补偿小尺寸。
7. **状态差异**：需要多态的素材（按钮/槽位/面板）状态差异必须**明显但克制**（提亮、描边更清晰、轻微内高光/阴影），不能靠改文字；禁止不同状态共用同一张图冒充（用户已在路线按钮轮指出 normal/hover 差别过小）。
8. **素材契约不变量**（同名覆盖时保持）：尺寸/画布/内窗形状/九宫格边距/透明区语义/白色条体语义（血条由 shader 染色）不可改变；`overwatch.png` 同时是技能图标与我方准星；敌人意图图标只表示「下一手」。

## 4. Token（**2026-12-27 用户已批准**）

| Token | 建议值 | 用途 |
|---|---|---|
| 冰白玻璃底（面板/对话底板） | `#F4FBFF` ≈ 78–86% → `#D0ECFF` ≈ 62–72%（上亮下微青） | 大面板、信息栏、任务面板、结算底板 |
| 冰白玻璃底（按钮/槽位/小卡） | `#F4FBFF` ≈ 60–75% → `#D0ECFF` ≈ 48–62% | 技能槽、按钮、标签、槽位 |
| 深蓝墨字（主） | `#102B45` | 正文、标题、数值（浅底上） |
| 深蓝墨字（次） | `#12314D` / `#38536B` | 名称、强调、次说明 |
| 霜白描边 | `#F4FBFF` / 纯白，alpha 0.85–1.0，1–2px 视觉 | 内描边、装饰细线 |
| 深蓝灰细线 | `#2B4A63` / `#7A93AA`，1px 视觉 | 外轮廓、分隔、双层线的外线 |
| 苍青强调 | `#7FD4FF` / `#2F7BFF` | 选中、焦点、星芯、极淡柔光（面积 ≤10%） |
| 月银 | `#C7D8E8` | 次文字、细边框、分隔线 |
| 深红（危险/高难度/警示） | `#6E1B24` 字 / `#8E2A34` 细边 | 仅危险/高难度/删除强调，不占大面积 |
| 微金 | `#F4E5B1` | 星芯/选中微光（面积极小） |
| 标题/按钮字体 | 思源宋体 SemiBold（沿用局外） | 标题、按钮、页签、书脊 |
| 数值/说明字体 | 思源黑体 Regular（全局默认） | 数值、说明、tooltip |
| 阵营/语义色（**不改**） | 我方 HP 绿、敌方 HP 红、护盾银白、护甲银、伤害飘字红/银灰盾伤、金数字 | 只换框体/底纹，不改语义颜色与对比度 |

> 说明：战斗 HUD 浮在棋盘/地图之上，浅底 + 深蓝字的可读性依赖**外轮廓深蓝灰细线 + 极淡外阴影**；不要用重阴影或纯黑描边。
> 字体沿用局外：标题/按钮思源宋体 SemiBold，数值/说明思源黑体；不改字号层级与信息密度。

## 5. 首批素材清单与规格

### 5.1 直接替换素材（同名覆盖；key 与路径不变）

> 全部已登记在 `game/data/ui/ui_asset_catalog.json`（31 个经 `BattleStyle` 接线的 key）；改后由 `test_battle_ui_decoupling.gd` 的语义→路径金标对拍兜底（同名覆盖不改路径）。
>
> **2026-12-27 首批结果**：11 个通用技能图标已按本规范生成并同名覆盖入库（每项 2 候选、自动审核 + 用户最终验收推荐候选；job/候选/前后 sha256 见 catalog provenance 与 DECISIONS 一五五）；实拍对照 `doc/战斗内UI替换_首批技能图标_3v3_我方回合_1920x1080.png`（改前基线 `doc/战斗内UI现状_3v3_我方回合_1920x1080.png`）。
>
> **2026-12-27 第二批结果**：10 个透明方图图标已按本规范生成并同名覆盖入库（敌人意图 ×4 统一 128×128；状态 ×4、敌方准星、悔棋 36×36；用户最终验收推荐候选；job/候选/前后 sha256 见 catalog provenance 与 DECISIONS 一五七）；实拍 `doc/战斗内UI替换_第二批图标_3v3_我方回合_1920x1080.png`；其余素材（四档血条框/职业头像框/对话底板/剧情头像框/护甲）待后续批次。
>
> **2026-12-27 第三批（大件·头像框）结果**：职业头像框 ×3（shield 菱形 / support 方框 / strike 圆环 256×256）+ 剧情头像框（透明圆窗 227×227）已换新（用户离开授权自由行动 → 代理自动审核选优 `auto_under_user_free_hand`，回归后可复核；job/候选/前后 sha256 见 catalog provenance 与 DECISIONS 一五八）；实拍 `doc/战斗内UI替换_第三批头像框_3v3_我方回合_1920x1080.png`。chat_frame 候选比例 2.7:1 与 493×293 契约不符，旧图保留、待重做；三个条/行动轴/左右展开面板与按钮/底部技能横条待后续批次。

| 组 | key / 文件 | 现行尺寸 | 状态 | 覆盖时必须保持 |
|---|---|---|---|---|
| 通用技能图标 ×11 | `button.move` … `button.endturn`（`assets/ui/button/{move,open_door,overwatch,main_weapon_fire,sub_weapon_fire,melee_fire,squatdown,wait,emergent_medical,reload,endturn}.png`） | 36×36 | 单态（技能槽另有置灰/冷却/armed 叠层） | 透明方图 1:1；轮廓清晰；`overwatch.png` 双用（技能图标 + 我方准星），需两端一起验收 |
| 四档血条框 | `button.HPBar` / `HPBar_Elite` / `HPBar_Inscribe` / `HPBar_Boss`（`HPBar.png` 256×24 / `HPBar_Elite.png` 320×48 / `HPBar_Inscribe.png` 510×48 / `HPBar_Boss.png` 160×44） | 见表 | 单态 | **白色条体**（由 `hp_bar.gdshader` 染色/流光），不可烘颜色；同改头顶血条/顶栏量表/BOSS 顶栏三处渲染 |
| 职业头像框 ×3 | `button.avatar_frame_shield` / `_strike` / `_support` | 256×256 | 单态（**2026-12-27 第三批已换新**：菱形/圆环/方框晨雪玻璃框） | 内窗形状与 inset：shield=菱形 0.10、support=方框 0.10、strike=圆环 0.09；中央可透视；装饰在裁剪区外；不改 `WINDOW_BY_ROLE` |
| 对话底板 | `button.chat_frame`（`chat_frame.png`） | 493×293，九宫格 36px（来自清单） | 单态 | 九宫格安全区 36px（改边距需同步清单 + 金标）；中央大面积透明/半透明；横平竖直 |
| 剧情头像框 | `button.avatar_frame_inscene`（227×227） | 227×227 | 单态（**2026-12-27 第三批已换新**：透明圆窗圆环） | 中央透明圆窗（已校验圆心 alpha=0），圆形边框位置不变（StoryView 显示 150×150） |
| 敌人意图图标 ×4 | `button.enemy_intent_{move,shoot,wait,other}`（`assets/ui/button/enemy_intent/*.png`） | **128×128**（2026-12-27 第二批统一；原 85×67/70×70/38×53/128×128） | 单态 | 透明方图、无底板；仅四类：移动/开火/待机/其它；按原比例缩放进固定槽（条高×1.2），不拉伸 |
| 准星 ×2 | `button.enemy_aim`（enemy_aim.png）/ `button.overwatch`（overwatch.png，与技能图标同文件） | 36×36 / 36×36（enemy_aim 现文件 36×36，规范原写 44×44 为笔误，按实际契约不变） | 单态 | 敌方准星需带暗色阴影（浅色地形可见）；我方准星 = overwatch；棋盘显示边长 31（`BattleFx.ENEMY_AIM_SIZE` 不变） |
| 状态图标 ×4 | `button.pawnisdead` / `pawnisdown` / `pawnisfleeing` / `stun` | 36×36 | 单态 | 透明方图；阵亡叉打在身上（尺寸 1.9×半径），其余右上角（13px、本格内、晃动）；语义与语义色不变（阵亡=红 X、倒地=微金叹号、逃跑=深红叹号、眩晕=月银四芒星+旋转弧线，无文字） |
| 护甲图标 | `button.armor`（armor.png） | 128×128 | 单态 | 可见盾牌占宽约 52%；与护甲数字叠加；透明边距保持 |
| 悔棋图标 | `button.undo`（undo.png） | 36×36 | 单态 | 透明方图（不再带深色圆底），36×36 显示；可用/置灰仍由 modulate 表达 |

### 5.2 HUD 固定层（第 4 轮皮肤层）

| 组件 | 现状（代码） | 换皮目标 | 必须保持 |
|---|---|---|---|
| TopBar：HeroPortrait / VitalsBars / 弹药条 | `battle_hud.gd`、`hero_portrait.gd`、`vitals_bars.gd`、`stat_bar_view.gd`；头像框与量表直读素材 | 头像框用晨雪玻璃正交框 + 纤细霜线角饰；量表框体换新（白条语义不变）；字号层级保留 | `HeroPortrait` 裁剪/内窗、VitalsBars 数字口径（HpTextLayout）、位置/遮挡顺序 |
| BossHealthBars | `boss_health_bars.gd`（屏幕上方居中 520px，多条按 unit_id） | BOSS 条框体换皮肤（复用新 HP 条） | 位置/多条/死亡移除/鼠标穿透 |
| TurnOrderBar + RoundLabel | `turn_order_bar.gd`（`_draw` + 头像内容图） | 正交细框行底 + 当前行者高亮（不斜切）；头像裁剪保留 | 顺序来自 `TurnManager.action_axis()`；阵营色/当前高亮语义 |
| TurnBanner | `turn_banner.gd`（`_draw` 矩形 + 上下线 + 文字） | 正交玻璃横幅 + 细线霜饰；结果横幅同 | `tick(delta)` 非阻塞；ROUND/TURN 与结果语义；`show_result` 保留 |
| WaveBar | `wave_bar.gd`（`_draw`） | 正交小玻璃条 + 细线 | 数据来自 WaveDirector/Scene；位置/可读性 |
| InfoPanel + InfoToggle | `info_panel.gd`（StyleBoxFlat 卡片 + `_draw` 文本） | 正交玻璃卡片 + 细框；折叠/滚动保留 | 点击穿透（卡片挡、下方不挡）、滚动矩形口径、预判数值只读 |
| SkillBar / SkillSlot / UndoButton / CoverToggle | `skill_bar.gd`、`skill_slot.gd`、`undo_button.gd`、`battle_hud.gd` | 槽体正交玻璃（36→50 显示）+ 细线状态框；图标不烘字 | 不用 `Button.disabled`、点击必到 Intents、不可用必须解释、只清自己的 SkillSlot、悔棋按钮保留末尾、armed/locked 三角语义 |
| CharacterSkillPanel + toggle | `character_skill_panel.gd`（StyleBoxFlat） | 正交玻璃面板/行底 | 行数据/点击/只读展示；开关位置 |
| BattleToast | `battle_hud.gd`（StyleBoxFlat） | 正交细框玻璃提示条 | 文案/自动淡出/不挡输入 |
| 对话/任务/标题卡（延后批次） | `story_view.gd`（StyleBoxFlat；chat_frame 已接） | 正交细框红/蓝玻璃 | `title_card/title_card_hide`、任务面板主文案+进度后缀、`.say` 信号契约 |
| 结算/重试/暂停/存档（延后批次） | `battle_result_layer.gd` 等（默认控件） | 正交玻璃面板 + 统一按钮皮肤 | 唯一判定/档位来自 MissionObjectives；ESC/暂停/10 槽/信号契约 |

> **2026-12-27 第七批（大件·装饰面板：INFO 三张卡片，用户逐张把关）**：`button.panel_info_battle`（512×128，整图拉伸，内容边距 56/36/28/34）、`panel_info_unit`（256×256，九宫格 35，36/38/36/36）、`panel_info_preview`（512×256，整图拉伸，44/30/26/26）；`info_card_style(kind)` 改 `StyleBoxTexture`；金标 `info_panel.card` 改三 kind；清单 118 key/148 文件；实拍 `doc/战斗内UI替换_第七批_INFO装饰卡片_3v3_我方回合_1920x1080.png`（卡片高度因装饰边饰略增：battle ≈107、unit ≈240）。
>
> **2026-12-27 第六批（大件·装饰面板，用户亲自把关）**：第 1 件角色技能面板底板由 `game_material` 单独生成（job `imy402q8q7323a8`，参考 ui_skill_icon_frame/ui_header_plate），用户选定候选 1 → 新素材 `button.panel_character_skill`（512×512、九宫格 70、清单 115 key/145 文件）；`character_panel_style()` 改 `StyleBoxTexture`；宿主 500×520、内边距 70/70/60/54；金标改纹理/边距；实拍 `doc/战斗内UI替换_第六批_角色技能面板装饰底_3v3_我方回合_1920x1080.png`。其余大件按「每件单独生成 + 用户亲自把关」继续。
>
> **2026-12-27 第五批（大件·HUD 浅玻璃：INFO + Toast）**：INFO 卡片/药丸/文字/hediff 行与 Toast 按 §4 token 浅底化（强调/语义色浅底适配）；info_panel.gd 改用 `INFO_TEXT_MAIN/INFO_TEXT_DIM` + `BattleStyleClass.info_pill`；金标更新 `toast`/`info_panel`；`test_battle_ui_decoupling` 132 项；实拍 `doc/战斗内UI替换_第五批_INFO与Toast浅玻璃_3v3_我方回合_1920x1080.png`。**用户 2026-12-27 新指示**：纯浅玻璃 StyleBoxFlat 偏素 → 用 `game_material` 插件逐件生成「周边缠绕装饰的细边」晨雪玻璃面板并替换（角色技能面板/INFO 卡片/展开按钮/底部技能横条等；九宫格或整图，装饰带与可拉伸区分离）。
>
> **2026-12-27 第四批（大件·HUD 浅玻璃）**：左下「技能」、右侧「INFO」、右下「掩体边界」按钮 + 底部技能条底 + 角色技能面板已按 §4 token 浅底化（冰白玻璃底 + 深蓝墨字；仍 StyleBoxFlat，纹理/霜饰待后续素材批次；金标更新 skill_strip/toggle/cover_button/character_panel；实拍 `doc/战斗内UI替换_第四批_HUD浅玻璃_3v3_我方回合_1920x1080.png`）。INFO 面板卡片/信息文字、行动轴、回合横幅、波次条、目标面板、Toast、三个条与四档血条框、台词框待后续。
>
> 口径：HUD 固定层第 4 轮才抽皮肤层；**本轮先只做 §5.1 直接素材**与规范审批，避免一次改太多面。

## 6. 生成、审核、入库、回滚流程（强制）

1. **工具**：只用 `game_material` 的 image 模块（先 `guide image/workflow`）；**禁止** Pillow 手拼/拆件、禁止用旧素材裁切/拼贴/改色当新图、禁止换管线（AGENTS §0.3）。
2. **提示词**：中文，一张完整素材整图；必须写清 §3 的「横平竖直 / 晨雪玻璃 / 纤细边框 / 边缘霜饰 / 透明底 / 无文字 / 无水印 / 禁止 3D 厚倒角」；参考图用既有晨雪玻璃素材（如 `ui_button_primary_normal.png`、`ice_frost_corner.png` 等）作材质参考，但不得拼贴。
3. **模式与预算**：自动审核 + 用户最终验收；**每项 2 候选**，失败最多重试 1 次；自动审核通过的候选也要贴给用户确认后入库；未通过/未选候选取回原 job，不删除。
4. **同名覆盖（用户 2026-12-27 选择）**：
   - 覆盖前备份旧图到 `_rollback/battle_ui_<date>/`（或同次提交的 git 回滚点 + `git tag`）；旧图 sha256 记入 provenance 的 `previous_sha256`；
   - 新图写入原路径（`assets/ui/button/...`），保持文件名/画布/尺寸契约；**不改 key、不改路径**（路径金标保持绿）；
   - 在清单该 key 的 `provenance` 登记 `pipeline: "game_material.image"`、`job_id`、`index`、`approved: true`、`sha256`、`previous_sha256`、`size`、`selection`；必要时更新尺寸/九宫格（如未变则不动）；
   - 覆盖后重跑 `--import`（Godot 重新导入 PNG）；改共享资产后按流程**重签四卷指纹**并复跑 `check_volumes -Scope shared`。
5. **测试**：相关 UI 单套件 + `test_ui_asset_catalog`（新增新图 provenance/sha256 断言）+ `test_battle_ui_decoupling`（路径金标保持）+ 真实场景截图；全量并行 + 章节门禁 + doc integrity。
6. **回滚**：`git revert` 单提交 + 用备份/旧 sha256 校验；不得删除旧图与旧候选。

## 7. 验收清单

- [ ] 风格硬规则 §3 逐条满足（横平竖直、晨雪玻璃、纤细边框、边缘装饰、无文字、透明）；
- [ ] 尺寸/画布/九宫格/内窗形状/白色条体等契约不变；
- [ ] 用户最终验收截图：1920×1080 战斗画面（我方回合、敌人回合、对话/任务面板）；4:3、5:4、超宽视口无越界/压字（新增战斗内分辨率守卫，见下）；
- [ ] 对拍：`battle_ui_asset_golden.json` 语义→路径保持；既有对拍（flow 71/71、存档 20/20、大地图 parity 11/11、digest 42/42）不受影响；
- [ ] `test_ui_asset_catalog` 精确计数与 provenance/sha256 断言更新；`test_battle_ui_decoupling` 绿；
- [ ] 全量 `run_all_tests.ps1` 绿；`check_volumes.ps1 -Scope shared` PASS；`test_doc_integrity.mjs` 绿；
- [ ] 文档同步：DECISIONS/CHANGELOG/交接/本规范（状态改 v1.0）+ 计数。
- 注：战斗内 4:3/5:4/超宽守卫已于 2026-12-27 补齐：`test_ui_aspect.gd` 共 104 项（PAGES 追加 party_select/saves；`_test_battle_hud_fit` 在 1920×1080 / 1920×1440 / 1920×1536 / 2560×1080 四档设计视口断言 HUD 可见按钮与 8 个关键面板不越界）；`test_architecture.mjs` 12 项（新增 systems→ui、core/systems assets/ui 禁止）。

## 8. 禁止事项

- 禁止手拼/程序化绘制装饰性整图、拆件组装、用旧图裁切/拼贴/改色生成新素材（AGENTS §0.3）；
- 禁止未经用户最终验收就替换入库、禁止删除旧图/候选、禁止把不通过候选入库；
- 禁止斜切/平行四边形/斜轨/旋转版面（用户 2026-12-27 明确「不斜切」）；
- 禁止文字/数字/水印烘进图、禁止 3D/厚倒角/重金属/写实冰晶；
- 禁止借换皮改变尺寸契约、九宫格、点击命中、输入语义、状态刷新、文本与数值口径（行为等效由对拍 + 测试保证）；
- 禁止一次同时改战斗逻辑、棋盘几何、剧情时序与素材（分批、单独提交、可回滚）。

## 9. 开放点确认（2026-12-27，v1.0 冻结；均已由用户经提问工具确认）

1. **§4 具体数值**：用户答复「**可以**」→ 通过（冰白玻璃透明度范围、1–2px 描边、深蓝灰细线外轮廓 + 霜白内描边）。
2. **字体**：**接受**——战斗内标题/按钮沿用思源宋体 SemiBold；数值/说明延续思源黑体 Regular（与局外一致）。
3. **通用技能图标内部画法**：**深蓝墨线稿 + 极淡冰蓝填色**（统一线性风格；透明底、无文字；overwatch.png 双用两端一并验收）。
4. **血条框冰霜装饰程度**：**细框 + 两端极小霜花，中段不加装饰**（白色条体语义不变；四档同口径）。
5. **聊天框/头像框霜饰密度**：**四角细霜花 + 四边双层线（霜白 + 深蓝灰）**（横平竖直；双层线总视觉仍纤细）。
6. **敌人意图 4 图标画布**：**统一 128×128 透明方图**（语义不变、等比缩进固定槽；key/路径不变）。
7. **首批推进节奏**：**先 11 个通用技能图标一组 → 看效果再继续**（每项 2 候选、失败最多重试 1 次；自动审核 + 用户最终验收）。
8. **确认后立即开始**：**立即冻结 v1.0 并按首批开始调用 game_material 生成**（生成候选贴给用户最终验收后才入库/覆盖）。

## 10. 参考

- 用户口径与战场调查：`doc/战斗内UI改造_现状调查与交接.md`
- 材质与调色板：`doc/UI_Galgame风格基准与苍星冰花设计规范.md` §3–§4、§6
- 路线按钮与素材集中管理：`doc/选关路线按钮与UI素材集中管理_交接.md`
- 代码入口：`game/scripts/ui/battle/battle_style.gd`、`game/data/ui/ui_asset_catalog.json`、`game/tests/test_battle_ui_decoupling.gd`、`game/tests/fixtures/battle_ui_asset_golden.json`、`game/tests/fixtures/battle_ui_skin_golden.json`、`game/tests/test_hud_layout.gd`
- 1920×1080 基线截图：`doc/战斗内UI现状_3v3_我方回合_1920x1080.png`

## 2026-12-27 第 10 批（次级面板去圆角化）

- 用户口径：右侧栏圆角药丸/圆角矩形「AI 味」→ 统一成局外页面用的右上切角矩形（geo.sheet 语言）。
- 真实章节排查：vol1/vol2/vol3 真实战斗双面板并存（波次条 + INFO 卡片）、角色技能行、技能槽、悔棋、Toast 全部排查；发现 WaveBar 旧深色底未替换、INFO 药丸 r=999、Hediff 行 r=4、默认 Godot Button 灰底圆角 r=3。
- 已改：ChamferStyleBox（右上 45° 切角精确几何底板）统一接入 INFO 药丸 / Hediff 行 / 标题按钮 pressed / 波次条（浅玻璃 + 深蓝墨字）/ Toast / 角色技能行 + 图标按钮 / 技能槽 / 悔棋；金标新增 chamfer 段，decoupling 133→134。
- 仍未做：行动轴（TurnOrderBar）、回合/胜负横幅、任务面板与标题卡、台词框、BOSS 血条与三量表、四档血条框。

## 2026-12-27 第 11 阶段（地图战术 UI 定制化·苍星霜轨）

- 新增 doc/地图战术UI定制化_设计规范与交接.md；新增 tactical_overlay_style.gd（唯一皮肤入口，19 色/40 几何/5 素材 key，缺图安全回退 + prewarm）+ tactical_overlay_painter.gd（三层线/霜花角饰/星屑/瞄准线起点准星/冰晶箭头/霜枝角括号；缺图回退矢量）。
- board_view / cover_overlay / selection_marker / retreat_marker 迁移；aim_line / range_outline / presenter / 逻辑层零改动。
- 5 件新素材：board.corner_star / corner_bracket / aim_reticle / peek_arrow / sparkle（game_material.image，自主择优 auto_under_user_free_hand；清单 127 key / 157 文件）；实拍 doc/战斗内UI替换_第十一批_战术高亮_苍星霜轨_{3v3,vol1妖精村}_1920x1080.png。
- 守卫：test_tactical_overlay_style 16 项；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 45.5s。

## 2026-12-27 第 12 批（晨雪玻璃回合/胜负横幅 + 行动轴切角玻璃卡）

- 新素材 banner.turn_wing（job imy43abjs023e9a #0，512×128，透明霜枝星轨；auto_under_user_free_hand）；清单 128 key / 158 文件；BattleStyle catalog_keys 40。
- TurnBanner：深色条 → 晨雪玻璃右上切角横幅 + 两端翼饰（缺图回退纯玻璃条；_ready 持有贴图引用避免 draw 首次 load 占位块）；BANNER_* 6 色改晨雪调色。
- TurnOrderBar：order_* 工厂改 ChamferStyleBox（cut 8/4），浅玻璃底 / 我方霜蓝·敌方绯红·当前深金边框 / 深蓝墨 UID 条；turn_order_bar.gd 零改动。
- 实拍：doc/战斗内UI替换_第十二批_晨雪玻璃横幅_{回合,胜利}_3v3_1920x1080.png、…_晨雪玻璃横幅与行动轴_3v3_1920x1080.png。
- 守卫：decoupling 134（切角+dim+翼饰对拍）、catalog 37（158/128）、turn_order_bar 23；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.4s。

## 2026-12-27 第 13 批（任务面板 + 开场标题卡换皮）

- 新素材 panel.story_objective（imy43jr00f76079 #1，512×192，宽幅晨雪玻璃 + 右上切角 + 四角霜花）、panel.story_title_card（imy43iygj7ff7a4 #0，1024×256，月夜绯红玻璃 + 绯金细线）；清单 130 key / 160 文件；BattleStyle catalog_keys 42。
- StoryView：任务面板 → StyleBoxTexture 装饰底板（整图拉伸）+ 深蓝墨字；完成按钮 → ChamferStyleBox cut 8 淡玻璃三态；开场标题卡 → StyleBoxTexture 月夜绯红装饰底板（960×240，保留红色语义，title_card_border_color 走 token）。
- 实拍：doc/战斗内UI替换_第十三批_任务面板_vol1妖精村_1920x1080.png、…_开场标题卡_vol1妖精村_1920x1080.png。
- 守卫：decoupling 134、catalog 37（160/130）、story_view 23、objective_prompt 11；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 14 批（Galgame 台词框换新 + 字色/SKIP 配套）

- 新素材 dialogue.chat_frame（job imy43qixp4ebf99 #1，640×400，九宫格 68，晨雪玻璃 + 右上切角 + 四角霜花，四边中央干净）；旧 button.chat_frame 保留备用；清单 131 key / 161 文件。
- BattleStyle：CHAT_FRAME_KEY → dialogue.chat_frame；STORY_SPEAKER_COLOR 深古铜金、新增 STORY_TEXT_COLOR 深蓝墨并写入 font_color；STORY_SKIP_* + apply_story_skip_button 切角淡玻璃三态。
- StoryView：_build_skip 接入 apply_story_skip_button；底板布局与推进行为不变。
- 实拍：doc/战斗内UI替换_第十四批_晨雪玻璃台词框_vol1妖精村_1920x1080.png。
- 守卫：asset golden（路径/九宫格 68）、skin golden（speaker/text/skip）；decoupling 135、catalog 37（161/131）、story_view 23、story_skip_dialogue 8；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

---

第 11–22 批自主验收材料汇总见 doc/UI换皮自主验收清单_第十一至二十二批.md（11 个新素材、17 张实拍、验收步骤与回退方式）。

## 2026-12-27 第 16 批（结算页 / 存档槽位选择 / 暂停菜单换皮 + 布局修正）

- 新素材 panel.battle_result（job imy43wwnfa0734e #0，1024×576，晨雪玻璃 16:9 装饰底板 + 淡金霜线）；清单 132 key / 162 文件；BattleStyle catalog_keys 43。
- BattleResultLayer：result_panel_style 居中装饰底板（560×315，修 PRESET_CENTER 偏移）+ 深古铜金/深蓝墨字色 + 主次切角按钮。
- SaveSlotPicker：槽位/取消/存档名输入框切角淡玻璃；修标题与存档名行重叠（标题 560,36·800×48；名行 y98；网格 y160；信息 y540）。
- BattlePauseMenu：菜单项裸白字 → 晨雪玻璃切角五态（apply_pause_menu_item，字号 24 深蓝墨字）。
- 实拍：doc/战斗内UI替换_第十六批_{结算页,存档槽位选择,暂停菜单}_vol1妖精村_1920x1080.png。
- 守卫：skin golden 更新；decoupling 135、catalog 37（162/132）、battle_result 29、pause_menu_save 22、save_ui_restore 24、level_clear_rule 45；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 17 批（三量表晨雪底板）

- 新素材 panel.vitals_plate（job imy444wjg5cf006 #1，1024×320，晨雪玻璃横宽幅 + 右上切角 + 四角霜饰）；清单 133 key / 163 文件；BattleStyle catalog_keys 44。
- VitalsBars：_ready 预热持有底板贴图；_draw 在三条（HP/WILL/弹匣）与数值背后绘制底板（bar_width+18 × size.y+16，缺图省略）；调色板/shader 条本体/数值颜色与行为零改动。
- 实拍：doc/战斗内UI替换_第十七批_三量表晨雪底板_3v3_1920x1080.png。
- 守卫：skin golden vitals_bars 加 plate_texture；decoupling 135（底板对拍 + 源码守卫；44 key）、catalog 37（163/133）、vitals 13、hp_bar 43、shield_boss 22、ui_aspect 104；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 18 批（血条 shader 晨雪玻璃轻量化改版）

- shaders/hp_bar.gdshader：银色金属框/斜向高光/近黑损失区/灰护盾 → 霜白细框 + 深蓝灰外沿 + 深蓝墨损失区与空槽 + 冰银蓝护盾 + 霜绿/霜绯阵营色；填充/高光/内阴影/噪声收敛；uniform 与六段口径/行为零改动（无新素材，清单 133 key / 163 文件）。
- 测试守卫：test_ui_hp_bar 更新为 FRAME_FROST/FRAME_EDGE/LOST 深蓝墨（43 项），vitals 13、shield_boss 22、bandage 41、hero_portrait 59 全绿。
- 实拍：doc/战斗内UI替换_第十八批_晨雪玻璃血条_3v3_1920x1080.png。
- 全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 20 批（长文本压力实拍）

- story_ui_shot.gd 新增 --objective/--speaker/--line 参数；实拍 doc/战斗内UI替换_第二十批_长文本任务与台词_vol1妖精村_1920x1080.png：任务目标 3 行自动增高（角饰与完成按钮无遮挡）、长台词一行排下；无需改代码。
- 第 13/14 批对应「多行文本未实拍」项在 1920×1080 下关闭（>4 行台词与超宽屏仍未实拍）。

## 2026-12-27 第 21 批（有数据存档槽位溢出修复 + 未通关结算/有数据槽位实拍）

- overlay_ui_shot 新增 result_fail / picker_filled（假存档源 3 条数据）；实拍未通关结算页（仅居中「重玩」）与有数据存档槽位页。
- 长存档名撑宽 GridContainer 列 → save_slot_picker 槽位按钮加 clip_text + OVERRUN_TRIM_ELLIPSIS（长名省略、两列等宽、网格 660 内）；实拍复测通过。
- 守卫：test_pause_menu_save 24（裁切省略 + Slots 宽 ≤660）；全量 248 套件 / 10,022 断言 / 0 失败 / WALL 46.8s。

## 2026-12-27 第 22 批（BOSS 顶栏血条实拍）

- 新增 tools/showcase/boss_bar_shot.gd：真实 battle_anisya_slam_ui.tscn + 探针带盾 Normal / BOSS；PROBE 日志 shield_text=9/9 3/3、boss_bars=[912]（顶栏仅 BOSS，棋盘头顶不重复）。
- 实拍 doc/战斗内UI替换_第二十二批_BOSS顶栏与护盾血条_测试场景_1920x1080.png：霜白细框 + 红色 HP 段 + 冰银蓝护盾段 + 红/银数字清晰；无代码/素材改动。

---

下一轮目标：UI 色块过渡与场景融合（行业调研 + 「晨雪雾化玻璃」三层表面系统提案）见 doc/UI色块过渡与场景融合_行业调研与解决方案.md。

## 附：2026-12-27 深色玻璃试点补充（用户批准；仅限已迁移组件）

- 用户追问深色/渐变深色花边并选定「按角色线换色 + 全面深色协调」：沃雅妮莎线=夜渊霜蓝、薇斯纳线=暗林苔绿、奥黛塔线=暮紫星轨。
- 目前仅**技能条底板 / 任务面板**按 §8/§9/§10（`doc/局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md`）改为深色花边整图 + 深色玻璃 + 星白文字/深色按钮；其余组件在本轮仍遵循本规范 v1.0 晨雪浅玻璃，后续逐件迁移时同步准备三线素材并更新本规范 token/金标。
- 硬追加：所有花边类素材四周必须透明留边（导出 padding≥8px），文字/图标/按钮距花边内沿 ≥10px（见 §8）。
- 第二轮（用户反馈）：内部改浅烟玻璃（更轻/更浅/更透明，三线同步；约 64% 背景可见）+ 星白文字深墨描影；遮罩用补洞算法消除边缘漏填；详见方案 §11 与 DECISIONS 一八七。
