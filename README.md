# 寂静的春天 / The Silent Spring

> **2D 网格战棋 · Godot 4.7 · GDScript · 单机 PC**

RimWorld 的信息密度 + X-COM 的操作节奏，配一套自研的「行动栈」战斗规则。
**两章已通**：《妖精村》（歼灭型教学关）与《贝特佳勒湖战役》（营救型：抱人 → 撤离 → 战后 4 章剧情），
都能从开场一路打到结局，随时可停可续。

> 真机截图不入库（仓库只保留文本、数据与必要素材）。

---

## 特色

- **自研战斗规则**：三层属性统一聚合；命中链 `命中 → 闪避 → 减伤率 → 护甲 → 护盾 → HP` 逐层放行；
  **掩体是格子**（全身挡视线、半身可通行），没有视线时**探身射击**。
- **行动栈 + 插入点**：监视、借机攻击这类「回合外行动」是独立模块，能插到任何时刻 —— 与 X-COM 最大的不同。
- **叙事同场景**：台词气泡、镜头锁定、演出直接跑在战场上，剧本是关卡单文件里的数据。
- **存档随时可停可续**：战斗中自动存档（约每 6 秒）、ESC 存/读；存档页 50 槽位（战斗内保存选择暂为 10 槽）；继续时**回到同一手**
  （血量/AP/站位/大回合/行动轴/波次/尸体/倒地倒计时全部还原），主页「继续游戏」可点槽位、搜索、排序、改名、删除存档。
- **敌人意图只用图标说清楚**：血条左侧四个图标 `移动 / 开火 / 待机 / 其它`，只表示**下一手**；
  大回合开始算一次、玩家回合内不变，自己行动时依次更新。
- **音乐跟着剧本走**：章节开始、开战、战后各切一首（战斗曲三选一随机）。`bgm` 是**剧本动作**，
  每章开头声明本章音乐 —— 切成两套数据面（关卡段 + 场景阶段）会在「跳过章节」时撞车，已经合并成一套。
- **关卡结束条件按关卡类型**：关卡 JSON 顶层 `clear` 段声明 `annihilation`（歼灭）/ `rescue`（营救）/
  `defense`（防御）/ `survival`（生存），外加 `gate` 决定剧本闸门何时放行判定。
  规则只有一份（`LevelClearRule`），场景不再自己判「敌人全灭 = 胜利」——那会让营救关被巡逻兵全灭误判收摊。
- **内容工业化**：地图 = 关卡单文件，角色/敌人/技能/AI 全是数据 + 内容校验器，新增内容默认不写代码。

## 守则

- [`AGENTS.md`](AGENTS.md)：所有改动都必须遵守的通用硬规则（防回归 / 等待预算 / 禁止静默失败 / 状态所有权）。
  **§15 禁止平行系统**（同一件事只许一份数据面 + 一个触发者，换模型必须当场退役旧的）；
  **§16 血泪教训**（第二关这一章的 10 起事故 / 3 条血律 / 5 句自问 —— 工程纪律就是生死线）。
- [`BUILD.md`](BUILD.md)：**项目结构地图**（依赖树 + 公用/各章私有框图 + 战斗主链路 + 新增内容改哪里），新会话先读它；
  图在 `doc/build/*.svg`（矢量图，点开可放大），由 `game/tools/gen_build_diagrams.mjs` 生成（含文字溢出自检）。
- [`DEVELOPMENT.md`](DEVELOPMENT.md)：**章节隔离与内容编辑守则** —— 新开一章怎么做、改共享底层怎么保证别的章不出事。

## 快速开始

**环境**：Godot **4.7+**（.NET / mono 版，本项目为 4.7.2）。

```bash
# 1) 用 Godot 打开 game/ 目录，F5 运行（主场景：studio_splash.tscn；启动流：Godot 启动图 → 工作室 Splash → 开场诗 → 主页）
# 2) 全量回归：默认按 CPU 自动并发 + 慢套件优先，唯一允许的全量入口
powershell -NoProfile -File game/tools/run_all_tests.ps1

# 单个套件（tests/test_*.gd 每个都是独立套件）
godot --headless --path game -s res://tests/test_save_mid_battle.gd

# 无窗口冒烟：跑 60 帧后退出（退出码 0 = 无脚本错误）
godot --headless --path game --quit-after 60
```

当前基线：**251 套件 / 10,101 断言 / 0 失败 / 约 53 秒**（默认按 CPU 自动并发（本机 24 路）+ 慢套件优先，含 ARCH_GUARD 与 20 局存档对拍；`check_volumes.ps1 -Scope shared` 全门禁 **60s PASS**）。

## 目录结构

```text
game/
├─ scenes/     主场景、战斗场景、UI 页面（装配器，只接线）
├─ scripts/    shared（零出边的常量与规则）· core（回合/网格/会话/动作栈/结束条件/AI）
│              systems（战斗公式/剧本运行时/存档/战役图/校验）· ui（战斗表现与页面）
│              testing（全流程点击驱动）
├─ data/       单位、武器、技能、地图=关卡、剧本、战役图、资产归属（JSON）
├─ assets/ shaders/    美术资源、血条等 shader
├─ tests/      249 个 headless 套件（250 套件在跑）
└─ tools/      run_all_tests.ps1、地图生成器、结构图生成器
doc/           设计文档（见下）· doc/build/ 结构图 SVG
cosplay_appreal/ textures/ musics/ fonts/ backgrounds/   外部美术/音频源目录
```

## 文档

| 文档 | 内容 |
|---|---|
| [BUILD.md](BUILD.md) | **项目结构地图**（依赖树 / 公用与各章私有 / 战斗主链路 / 新增内容改哪里，图在 `doc/build/`） |
| [AGENTS.md](AGENTS.md) | **工程硬性约定**（分层、回归纪律、内容工业化、测试预算、§15 禁止平行系统、§16 血泪教训、§0.3 素材生图管线不可擅改） |
| [doc/开幕欢迎页_Splash技术规范与素材清单.md](doc/开幕欢迎页_Splash技术规范与素材清单.md) | **当前交接**（2026-12-26）：Splash 行业规范调研、Godot 启动图设置、Lunar-Flare Studios 第二张、十四行诗开场滚动、无 BGM/旧 welcome 退役、U64/U65 素材与门禁 |
| [doc/战斗内UI改造_现状调查与交接.md](doc/战斗内UI改造_现状调查与交接.md) | **战斗内 UI 交接**（2026-12-26 调查 / 2026-12-27 解耦第 1–5 步 + 宽高比守卫）：七类划分、深浅耦合清单、可直接替换素材与尺寸契约、`BattleStyle` 唯一取图/样式入口、27+4 个战斗 key 接线与资产解析金标、BattleHud + CharacterSkillPanel + InfoPanel + 自绘型 HUD 组件 + StoryView/SaveSlotPicker 样式金标对拍、战斗内 HUD/选人/存档 4 档宽高比守卫、下一步分批计划与守卫 |
| [doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md](doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md) | **战斗内 UI 视觉规范 v1.0**（2026-12-27 已批准冻结）：晨雪玻璃 + 横平竖直 + 纤细边框/边缘装饰、§4 Token 已批准、§9 七点已确认（字体/技能图标画法/血条霜饰/聊天框·头像框霜饰/意图画布 128×128/首批先 11 技能图标/立即开始）、首批直接素材与 HUD 固定层规格、生成/审核/同名覆盖/验收流程 |
| [doc/设置页UI改造_功能拆解与素材清单.md](doc/设置页UI改造_功能拆解与素材清单.md) | 上一轮交接（2026-12-25）：设置页左书脊 + 4×2 斜向瀑布按钮（复用路线 AI 整图）、U05 背景 job/来源、按钮统一思源宋体 28px、真实点击/视觉守卫与验证 |
| [doc/继续游戏UI改造_功能拆解与素材清单.md](doc/继续游戏UI改造_功能拆解与素材清单.md) | 上一轮交接（2026-12-25）：继续游戏页 UI 落地、11 张新 AI 素材的 job/来源、50 槽与「03 / 50」、真实点击/视觉守卫与验证 |
| [doc/选关路线按钮与UI素材集中管理_交接.md](doc/选关路线按钮与UI素材集中管理_交接.md) | 路线按钮 AI 整图 normal/hover、UI 素材集中清单；设置页已复用其按钮 |
| [doc/20261130_2251/](doc/20261130_2251/README.md) | 当前阶段快照：架构 / 决策 / 约定 / 变更 / 已知坑 |
| [SAVE_SYSTEM.md](doc/20261130_2251/SAVE_SYSTEM.md) | 存档系统（槽位、快照内容、自动存档、继续/读档、对拍） |
| [doc/战棋战斗机制.md](doc/战棋战斗机制.md) | 战斗规则原始设计 |
| [doc/玩家操控UI.md](doc/玩家操控UI.md) | 操作与 HUD 口径 |
| [doc/UI_Galgame风格基准与苍星冰花设计规范.md](doc/UI_Galgame风格基准与苍星冰花设计规范.md) | Galgame 级 UI 规范、主页布局、结霜画框、斜排与字体层级 |
| [doc/UI资产盘点与冰雪主题替换清单.md](doc/UI资产盘点与冰雪主题替换清单.md) | UI 资产盘点（自动计算 vs 可替换）、P0 已完成与 P1/P2 清单、章节隔离速查 |
| [doc/Galgame中文字体替换说明.md](doc/Galgame中文字体替换说明.md) | 中文字体来源/授权、角色分工、接入方式与验证 |
| [doc/局外UI定制资产目标清单.md](doc/局外UI定制资产目标清单.md) | 选关/选人/图鉴/存档/设置的原生绘制调查、54 张核心 + 23 张可选目标；选关页多轮落地（§5.10–§5.14）；继续游戏（存档）页三栏斜向档案簿落地（§5.15）；设置页 U05 + 斜向瀑布按钮落地（§5.16）；图鉴页动态档案 + 正面矩形舞台/卷宗/技能条落地（§5.17）；选人/出击准备页晨雪玻璃 + 右上切角 + 自由选人接口落地（§5.19）；开幕 Splash + 诗篇落地（§5.18，110 key / 140 文件；2026-12-27 战斗 UI 解耦后清单 114 key / 144 文件） |
| [doc/Galgame式UI排布研究与选关页重排方向.md](doc/Galgame式UI排布研究与选关页重排方向.md) | Galgame 排布调研心得、视觉引导线/层级/几何原则、选关页 A 方案、斜向切割/斜轨滚动、三次补完与 AI 整图路线按钮四次迭代记录（§9.4） |
| [doc/怪物技能/](doc/怪物技能/) · [doc/人物技能/](doc/人物技能/) · [doc/关卡说明/妖精村/](doc/关卡说明/妖精村/) | 技能与第一章剧本 |

## 当前状态

**已完成**：

- **第一章《妖精村》**（歼灭型）：出村 → 三段教学 → 三波敌人 → 心控演出 → 尾声 → 回选关；5 名自机角色 + 3 种敌方主动技能。
- **第二章《贝特佳勒湖战役》**（营救型）：90×60 湖 + **80 名倒地幸存者**（距离死亡回合数红字）+ 6 名巡逻兵；
  抱人（0 AP、正交相邻）→ 走进撤离区 → 营救结算（3 / 6 / 9 三档评价）→ 战后 4 章剧情（搬回、村子、念书、薇斯纳）。
  金色湖面遮罩（半透明 + 向心渐变）、地图由 `tools/mapgen/` 固定种子生成并冻结（`--verify` 逐字节复现）。
- **关卡结束条件按类型**：`clear` 段声明歼灭 / 营救 / 防御 / 生存 + 剧本闸门；规则只在 `LevelClearRule` 一处。
- 存档 / 继续 / 管理全链路（战斗中每 6 秒自动存档、存档页 50 槽、战斗内保存 10 槽、20 局随机对拍 20/20；继续游戏页 2026-12-25 改版）；
  失败可重试本章；BGM 跟着剧本走；战斗 HUD（六段血条、三条量表、意图图标、行动轴）与 ESC 菜单。

**已知限制**：

- 防御型 / 生存型结束条件**只有规则与单测**，还没有真实关卡校准参数（以后加关卡时只填数据）。
- 对话进行中存档，读档会从**本章开头**重播台词（单位 / 回合状态精确还原）。
- 剧本仍是手写 JSON，编辑器侧没有时间轴；精确续到具体台词未做。

**下一步**：**战斗内界面 UI 改造**。素材解耦第 1 步已完成（2026-12-27：`BattleStyle` 唯一取图入口、27+4 个战斗 key 接入集中清单、逻辑层 `EnemyIntent` 不再持有 UI 素材路径、语义→路径资产解析金标对拍；见 [`doc/战斗内UI改造_现状调查与交接.md`](doc/战斗内UI改造_现状调查与交接.md)）。**[`doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md`](doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md) 已冻结 v1.0**（2026-12-27：§4 Token 数值通过、§9 七点经提问工具确认）：**首批 11 个通用技能图标已按规范生成并同名覆盖入库**（用户最终验收推荐候选；实拍见 `doc/战斗内UI替换_首批技能图标_3v3_我方回合_1920x1080.png`）；下一步等用户看效果后继续其余直接素材批次（四档血条框、职业头像框、对话底板、剧情头像框、敌人意图 128×128、准星/状态/护甲/悔棋）并抽 HUD 皮肤层。局外选人页换皮、选关路线按钮 active/focus 按用户指示后置。其余长期项：第三关（防御 / 生存型）内容与选关流程图扩展；剧本时间轴编辑；精确续到具体台词；音效补全。

## 最近更新

- **2026-12-27 规范 v1.0 第七批·大件（装饰面板：INFO 三张卡片）**：用户逐张选定候选（job `imy40j5micbf0d1` 候选 1 / `imy40j5mx096a01` 候选 0 / `imy40j5nde98b66` 候选 1）→ 新素材 `button.panel_info_battle/unit/preview`（512×128 / 256×256 / 512×256；整图拉伸 / 九宫格 35 / 整图拉伸；provenance `user_final_acceptance`；清单 **118 key/148 文件**）；`info_card_style(kind)` 改 `StyleBoxTexture`、`info_panel._card(kind)`；金标 `info_panel.card` 改三 kind 纹理/边距/内边距；`test_ui_asset_catalog` **35 项**、`test_battle_ui_decoupling` 133、`test_ui_battle_info_panel` 33、`test_ui_aspect` 104 全绿；重签指纹；实拍 `doc/战斗内UI替换_第七批_INFO装饰卡片_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **60s PASS**；全量 **248 套件 / 10,019 断言 / 0 失败 / WALL 43.0s**。详见 DECISIONS 一六三。
- **2026-12-27 规范 v1.0 第六批·大件（装饰面板：角色技能面板底板）**：按用户「每件单独定制生成、亲自把关」指示，`game_material` job `imy402q8q7323a8` 候选 1 经用户选定 → `button.panel_character_skill`（512×512、九宫格 70、provenance `user_final_acceptance`；清单 115 key/145 文件）；`character_panel_style()` 改 `StyleBoxTexture`；宿主放大 500×520、内边距 70/70/60/54；金标改纹理/边距；`test_ui_asset_catalog` **34 项**、`test_battle_ui_decoupling` 132、`test_character_skill_panel` 18、`test_ui_aspect` 104 全绿；实拍 `doc/战斗内UI替换_第六批_角色技能面板装饰底_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **226s PASS**；全量 **248 套件 / 9,995 断言 / 0 失败 / WALL 80.1s**；同时按用户指出修复角色技能面板 3 处禁用分隔符「·」（提示/AP·CD/原因拼接）并加守卫（decoupling 133）。详见 DECISIONS 一六一 / 一六二。
- **2026-12-27 规范 v1.0 第五批·大件（HUD 浅玻璃：INFO 面板 + Toast）**：INFO 卡片/药丸/文字/hediff 行与 Toast 按 §4 token 浅底化（强调/语义色浅底适配，BB 串同步）；info_panel.gd 不再套用局外 `UiStyleClass.TEXT_*`，新增 `INFO_TEXT_MAIN/INFO_TEXT_DIM` + `BattleStyleClass.info_pill`；金标更新 `toast`/`info_panel`；`test_battle_ui_decoupling` **132 项**（新增 InfoPanel 文字来源守卫）；`test_ui_battle_info_panel` 33、`test_hud_layout` 22、`test_invalid_fire_toast` 8 全绿；实拍 `doc/战斗内UI替换_第五批_INFO与Toast浅玻璃_3v3_我方回合_1920x1080.png`；无 data/assets 变更 → 四卷指纹不变；`check_volumes -Scope shared` **228s PASS**；全量 **248 套件 / 9,993 断言 / 0 失败 / WALL 79.9s**。用户新指示：浅玻璃面板偏素 → 用插件逐件生成「周边缠绕装饰的细边」面板（下一批）。详见 DECISIONS 一六〇。
- **2026-12-27 规范 v1.0 第四批·大件（HUD 浅玻璃）**：左下「技能▶/◀」、右侧「INFO▶/◀」、右下「掩体边界」按钮 + 底部技能条底 + 角色技能面板按规范 §4 token 浅底化（冰白玻璃底 + 深蓝墨字；仍 StyleBoxFlat，纹理/霜饰待后续素材批次）；`apply_hud_cover_button` 补三态样式；`battle_ui_skin_golden.json` 更新 4 段；`test_battle_ui_decoupling` 131 等全绿；实拍 `doc/战斗内UI替换_第四批_HUD浅玻璃_3v3_我方回合_1920x1080.png`（`battle_ui_shot.gd` 新增 `--open-panels`）；无 data/assets 变更 → 四卷指纹不变；`check_volumes -Scope shared` **210s PASS**；全量 **248 套件 / 9,992 断言 / 0 失败 / WALL 71.5s**。详见 DECISIONS 一五九。
- **2026-12-27 规范 v1.0 第三批·大件（头像框）**：职业头像框 ×3（shield 菱形 / support 方框 / strike 圆环 256×256）+ 剧情头像框（透明圆窗 227×227）走 `game_material` image 管线（用户离开授权自由行动 → 代理自动审核选优 `selection: auto_under_user_free_hand`，回归后可复核）；预乘 Lanczos 同名覆盖；旧图备份 `_rollback/battle_ui_2026-12-27/`；catalog 4 key provenance；`test_ui_asset_catalog` **33 项**；`test_ui_battle_hero_portrait` 59、`test_story_view` 23；四卷指纹重签；实拍 `doc/战斗内UI替换_第三批头像框_3v3_我方回合_1920x1080.png`（左上 HeroPortrait 新框）；chat_frame 候选 2.7:1 与 493×293 契约不符未入库（旧图保留）；`check_volumes -Scope shared` **231s PASS**；全量 **248 套件 / 9,992 断言 / 0 失败 / WALL 81.1s**。详见 DECISIONS 一五八。
- **2026-12-27 规范 v1.0 第二批：意图 ×4（统一 128×128）+ 状态 ×4 + 敌方准星 + 悔棋入库**：10 个透明方图图标走 `game_material` image 管线（每项 2 候选、自动审核 + 用户最终验收推荐候选）；预乘 Lanczos 同名覆盖（意图 128×128；状态/准星/悔棋 36×36）；旧图备份 `_rollback/battle_ui_2026-12-27/`；catalog 10 key provenance；阵亡=红 X、倒地=微金叹号、逃跑=深红叹号、眩晕=四芒星+旋转弧线（无文字）、敌方准星=通体深红、悔棋=回转箭头；`test_ui_asset_catalog` **32 项**、`test_enemy_intent_icon` **52 项**（意图统一 128×128）；四卷指纹重签；实拍 `doc/战斗内UI替换_第二批图标_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **217s PASS**；全量 **248 套件 / 9,991 断言 / 0 失败 / WALL 78.5s**。详见 DECISIONS 一五七。
- **2026-12-27 战斗 UI 皮肤层解耦第 6 步（收尾）**：`battle_style.gd` 追加暂停菜单（遮罩/标题字号/提示透明度）、结算页（标题/成绩/评价字号）、悔棋按钮（可用/置灰 modulate）三段；`pause_menu.gd`、`battle_result_layer.gd`、`undo_button.gd` 改走 BattleStyle（删除 `UNAVAILABLE_ALPHA`）；样式金标增加 `pause_menu`/`battle_result`/`undo_button`；`test_battle_ui_decoupling` **131 项**、`test_pause_menu_save` **22 项**、`test_battle_result` **29 项**、`test_ui_battle_undo` **35 项**；先红后绿（改前 127 项中 6 项红）。皮肤层边界定稿：剩余原始 `Color(` 均为语义/战术色、`HeroPortrait` 几何遮罩或 C 类单位表现（不在规范 §2 范围）。无 data/assets 变更 → 四卷指纹不变；`check_volumes.ps1 -Scope shared` **212s PASS**；全量 **248 套件 / 9,986 断言 / 0 失败 / WALL 74.4s**。详见 DECISIONS 一五六。
- **2026-12-27 规范 v1.0 首批：11 个通用技能图标入库**：move/open_door/overwatch/main_weapon_fire/sub_weapon_fire/melee_fire/squatdown/wait/emergent_medical/reload/endturn 走 `game_material` image 管线（每项 2 候选、自动审核 + 用户最终验收推荐候选、原生透明 RGBA）；1024×1024 → 36×36 预乘 Lanczos 同名覆盖（旧图备份 `_rollback/battle_ui_2026-12-27/`）；catalog 11 key 登记 provenance（job/index/前后 sha256/refs）；`test_ui_asset_catalog` **31 项**；`--import` 重导入 + 四卷指纹重签；digest/flow/存档/大地图对拍不变；实拍 `doc/战斗内UI替换_首批技能图标_3v3_我方回合_1920x1080.png`（新增 `game/tools/showcase/battle_ui_shot.gd`）；`check_volumes -Scope shared` **221s PASS**；全量 **248 套件 / 9,970 断言 / 0 失败 / WALL 78.5s**。详见 DECISIONS 一五五。
- **2026-12-27 战斗内 UI 视觉规范冻结 v1.0**：用户通过 §4 建议 Token 数值（「可以」）并经提问工具确认 §9 七点——字体沿用思源宋体 SemiBold/思源黑体；11 个通用技能图标（move/open_door/overwatch/main_weapon_fire/sub_weapon_fire/melee_fire/squatdown/wait/emergent_medical/reload/endturn）用深蓝墨线稿 + 极淡冰蓝填色；血条框细框 + 两端极小霜花（中段不装饰）；聊天框/头像框四角细霜花 + 四边双层线（霜白 + 深蓝灰）；敌人意图 4 图标统一 128×128 透明方图；首批先 11 个技能图标一组，立即开始生成。详见 DECISIONS 一五四。
- **2026-12-27 宽高比守卫补齐**：`test_ui_aspect.gd` 的 `PAGES` 追加 `party_select` / `saves`，并新增战斗内 HUD 4 档设计视口守卫（1920×1080 / 4:3 1920×1440 / 5:4 1920×1536 / 超宽 2560×1080）：HUD 建出、`hud.host` 可见 Button 与关键面板都在视口内；74→**104 项**全绿。只改测试，不动生产代码。详见 DECISIONS 一五三。
- **2026-12-27 逻辑层不再持有 UI 素材路径**：`ARCH_GUARD` 新增「systems 不引用 ui」「core/systems 不持有 UI 素材路径（assets/ui）」两条检查（10→**12** 项）；图鉴头像存在性校验从 `systems/CodexCatalog` 迁到 `ui/CodexRoster.missing_avatar_entries` + `CodexPage` 逐条 `push_error`（缺图不静默）；`test_codex_page` 46→**48 项**；先红后绿（旧代码 12 项中 1 项红）。详见 DECISIONS 一五二。
- **2026-12-27 战斗 UI 皮肤层解耦（第 5 步）**：`battle_style.gd` 追加剧本表现层段（说话人/正文/目标提示面板与「完成」三态按钮/开场标题卡的红框·遮罩·阴影/标签字号字色）与存档槽位选择段（遮罩/标题/提示）；`story_view.gd`、`save_slot_picker.gd` 的 3 处 `StyleBoxFlat` 与全部内联颜色/字号/字色覆盖改走 BattleStyle（删除 `_soft_button_box` 与 `OBJECTIVE_FONT_SIZE`，高度测量改读 `STORY_OBJECTIVE_FONT_SIZE`；删除恒等 modulate；回退改 `Color.TRANSPARENT`）；样式金标增加 `story_view`/`save_slot_picker`；`test_battle_ui_decoupling` **121 项**、`test_story_view` **23 项**、`test_pause_menu_save` **19 项**（真实场景实际样式=工厂）；先红后绿（改前 115 项中 4 项红）。无 data/assets 变更 → 四卷指纹不变；digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11 不变；`check_volumes.ps1 -Scope shared` **230s PASS**；全量 **248 套件 / 9,937 断言 / 0 失败 / WALL 79.2s**。详见 DECISIONS 一五〇。
- **2026-12-27 全量测试并发默认按 CPU 自动（本机 24 路）+ 慢套件优先**：`run_all_tests.ps1` 的 `-Concurrency` 默认 8→0（自动 `min(max(CPU,8),24)`），慢套件优先队列（save 对拍等 8 个先发），看门狗预算普通 30→45s、save 对拍 90→120s、vol3 点击 60→90s；实测 WALL **125.1s（8 路）→ 104s（16 路）→ 96s（24 路无优先）→ 79.4s（24 路 + 慢套件优先）**；门禁 **276s → 230s**。详见 DECISIONS 一五一。
- **2026-12-27 战斗 HUD 皮肤层解耦（第 4 步）**：`battle_style.gd` 追加 5 段样式：行动轴（`order_backdrop_style/order_uid_strip_style/order_portrait_tint/order_frame_style` + 颜色/圆角 token）、回合/胜负横幅 6 色、波次条 4 色、技能槽可用/置灰 modulate 与 armed 三角/锁定字色辅助函数、顶栏量表三条调色板/文字/描边；`turn_order_bar.gd`、`turn_banner.gd`、`wave_bar.gd`、`skill_slot.gd`、`vitals_bars.gd` 改走 BattleStyle（删除 VitalsBars 两个死颜色常量）；`test_ui_battle_turn_order_bar` 改引用 BattleStyle token；样式金标增加 5 段，`test_battle_ui_decoupling` 93→**111 项**（先红后绿：改前 103 项中 10 项红）；无 data/assets 变更 → 四卷指纹不变；digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11 不变；`check_volumes.ps1 -Scope shared` **276s PASS**；全量 **248 套件 / 9,922 断言 / 0 失败 / WALL 125.1s**。详见 DECISIONS 一四九。
- **2026-12-27 战斗 HUD 皮肤层解耦（第 3 步）**：`battle_style.gd` 追加角色技能面板段（`character_panel_style/character_row_style` + 6 个 label 工厂 + 禁用 modulate）与信息面板段（`info_card_style/apply_info_header_button/info_hediff_row_style/apply_info_formula` + 色板/字号/BBCode 颜色串）；`character_skill_panel.gd`、`info_panel.gd` 的 StyleBoxFlat / 内联颜色 / 字号字色覆盖全部改走工厂，删除停用自绘时代 16 个死样式常量，公式 BBCode 输出逐字一致；样式金标 `battle_ui_skin_golden.json` 增加 `character_panel`/`info_panel`；`test_battle_ui_decoupling` 71→**93 项**、`test_character_skill_panel` 16→**18 项**、`test_ui_battle_info_panel` 32→**33 项**（真实场景面板/卡片实际样式=工厂）；先红后绿（改前 75 项中 4 项红）。无 data/assets 变更 → 四卷指纹不变；digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11 不变；`check_volumes.ps1 -Scope shared` **277s PASS**；全量 **248 套件 / 9,904 断言 / 0 失败 / WALL 126.4s**。详见 DECISIONS 一四八。
- **2026-12-27 战斗 HUD 皮肤层解耦（第 2 步）**：`battle_style.gd` 扩为战斗 UI「素材 + HUD 固定层样式」唯一入口（toast/技能条黑底/角色技能与 INFO 贴边开关/ROUND 标签/掩体按钮的 token 与工厂）；`battle_hud.gd` 的 7 处 `StyleBoxFlat`、全部内联 `Color(...)`、5 处字号/字色覆盖改走工厂，并删除被 `_clear_panel_background` 覆盖的死样式（对外契约/节点名/位置/文本不变）；新增 `tests/fixtures/battle_ui_skin_golden.json` 样式金标 + `test_battle_ui_decoupling` 62→**71 项** + `test_hud_layout` 15→**22 项**（真实场景运行时样式对拍；先红后绿：改前 64 项中 2 项红）；补生成第 1 步两个新脚本的 `.gd.uid`。无 data/assets 变更 → 四卷指纹不变；digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11 不变；`check_volumes.ps1 -Scope shared` **273s PASS**；全量 **248 套件 / 9,879 断言 / 0 失败 / WALL 126.5s**。详见 DECISIONS 一四七。
- **2026-12-27 战斗内 UI 素材解耦（第 1 步）**：新增 `scripts/ui/battle/battle_style.gd` 作为战斗内 UI 素材唯一取图入口（31 个清单 key）；27 个既有战斗 key 去掉 `registered_only`、新增 4 个敌人意图图标 key（集中清单 114 key / 144 文件）；9 个战斗 UI 文件的 21 处直接路径与 `core/ai/enemy_intent.gd` 的贴图职责全部收口（`core/` 不再出现 `res://assets/ui/`）；新增 `test_battle_ui_decoupling` **62 项**（静态边界 + 清单接线 + 语义契约 + 改前改后「语义→路径/贴图/九宫格」金标对拍，`tests/fixtures/battle_ui_asset_golden.json` 35 项），`test_ui_asset_catalog` 仍 30 项；全量 **248 套件 / 9,863 断言 / 0 失败 / WALL 129.5s**，`check_volumes.ps1 -Scope shared` **284s PASS**（审计 0、指纹 4/4、digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11；四卷指纹重签）。同时产出 `doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md` 草案 v0.1（用户 2026-12-27 口径：延续晨雪玻璃、不斜切/横平竖直、边框纤细唯美可加边缘装饰；首批 HUD 固定层 + 低风险直接素材；自动审核 + 用户最终验收；同名覆盖旧文件）。详见 DECISIONS 一四六。
- **2026-12-14 飘字层 FloatTextLayer**：小人身上「会自己消失」的文字（伤害 / 治疗 / 破甲 / 破盾 / 倒地 / 阵亡 / MISS /
  OVERWATCH / 技能蓝字）收敛成一个层 + 组件目录（9 个组件），入口只有 `on_event` / `on_miss` / `on_overwatch`；
  **任何单位使用技能**都会飘蓝字「技能：【技能名】」（`BattleSession.submit` 是唯一触发点，我方点击与 AI 决策同一入口）；
  旧实现（BattleFx 的 popup / DamagePopup / UnitView 的 OVERWATCH 计时）当场退役。
  常态文字（HP 数字 / 护甲 / 倒地倒计时）与撤离留痕 `>>` 不进这个层。守卫：新套件 `test_float_text_layer` 79 项 + ARCH 禁令 2 条。
- **2026-12-13 平行系统清查与修复（本章主线）**：一次把「同一件事两份真相」全部收拢 ——
  ① BGM 改成只走剧本 `bgm` 动作（原先关卡段 + 场景阶段两套，跳过章节时会撞车）；
  ② 通关落盘收成唯一入口 `Save.mark_cleared`（写完**回读盘**校验），修掉「重启后通关记录消失」；
  ③ 关卡结束条件收成 `LevelClearRule` + 关卡 JSON `clear` 段（修掉「营救关被巡逻兵全灭误判收摊」）；
  ④ 救援计数收成 `session.rescued_count()`（原先两个计数器，读档后 HUD 会归零）；
  ⑤ 解锁判据收成 `campaign.json` 的图（顺带修掉跨卷解锁读反了、被旧 OR 掩盖的真 bug）；
  ⑥ P2/P3 收尾：暂停唯一入口、任务面板拆主文案 + 进度后缀、水面格判定进 `MapData`、剧本动作词表单一注册表、
  `/root/Save` 兜底不再静默自造。守卫：`test_architecture.mjs` 禁令表 4 条 + 5 个新套件。
- **2026-12-25 继续游戏页 UI 改版**：三栏斜向档案簿，50 槽 5×10 全部可见，左侧保留「03 / 50」，右侧检索/排序/行内改名/删除，四边结霜底边贴屏；11 张新素材全部走 `game_material` 整图管线并登记 job/index/sha256，清单 102 key / 130 文件；详见 `doc/继续游戏UI改造_功能拆解与素材清单.md`。
- **2026-12-25 设置页 UI 改版**：左书脊标题与当前分辨率，右侧 4×2 斜向瀑布按钮（7 个分辨率档位 + 返回主页），按钮复用已通过的路线按钮整图并统一思源宋体 28px；U05 雾面旧钟面雪窗背景、四边结霜底边贴屏；`DisplaySettings` 唯一链路、成功/失败提示与返回语义不变；清单 103 key / 131 文件，新增 `test_settings_page` 18 项 + 真实点击；详见 `doc/设置页UI改造_功能拆解与素材清单.md`。
- **2026-12-26 图鉴 UI 改版**：图鉴改为只读 Galgame 式档案页——左书脊三页签、750×750 正面舞台框 U61b（立绘固定 560×480）、685.7×750 正面竖长卷宗 U62、560×140 正面技能条 U63、底部 72px 圆形头像索引；技能条箭头居中并展开同宽详情抽屉，无技能显示 `NO SKILL`；敌人页签叠只作用于结霜层的血霜，立绘/模型切换为 0.28s 霜融交叉淡化；数据改为单位 JSON 的 `codex` 块 + `ContentRegistry.expand_skills()`，3 位文档 NPC 迁为正式单位，旧 `data/codex` 静态清单与内容族退役；新增 5 key / 7 文件，清单 108 key / 138 文件，`test_codex_page` 46 项、`test_ui_asset_catalog` 26 项；全量 244 套件 / 9,756 断言 / 0 失败 / 111.2s，`check_volumes.ps1 -Scope shared` 全门禁 254s PASS，四卷指纹重签、digest 42/42 不变、flow 71/71；详见 `doc/图鉴UI改造_功能拆解与素材清单.md`。
- **2026-12-26 开幕欢迎页（Splash + 开场诗）**：退役旧 `welcome.tscn` / `welcome_page.gd` / `welcome.json` / `welcome.ogg` / `welcome_bg.jpg` 与开场 BGM；启动流改为 Godot 官方默认启动图（`ui.splash.godot_boot` 原图，keep 适配窗口，最短 1500ms）→ Lunar-Flare Studios U64/U65（2.6s，停留 2.0s，可跳过）→ 黑底白字十四行诗滚动（HF-Poet 英文 / 霞鹜文楷中文，14 对 4+4+4+2，42s，SKIP）→ 主页；全程无 BGM。新增 `test_splash_flow` 21 项、`test_opening_poem` 20 项、`test_ui_aspect` 74 项、`test_ui_asset_catalog` 30 项；素材清单 110 key / 140 文件；全量 246 套件 / 9,801 断言 / 0 失败 / WALL 128.3s，`check_volumes.ps1 -Scope shared` 全门禁 **266s PASS**（四卷指纹重签、digest 42/42、flow 71/71 不变）；详见 `doc/开幕欢迎页_Splash技术规范与素材清单.md`。
- **2026-12-13 工程纪律升级**：`AGENTS.md` 新增 **§15 禁止平行系统**（判定三问 / 上位模型优先 / 迁移即退役 /
  新面必须自带守卫 / 判例登记表）与 **§16 血泪教训**（本章 10 起事故、3 条血律、交付前 5 句自问）。
  跑测门禁修掉「解析失败 = 套件 0 断言也算通过」的假绿，并修回被误抹的 UTF-8 BOM。
- **2026-12-13 结构图**：新增 `BUILD.md` + `doc/build/*.svg`，由 `game/tools/gen_build_diagrams.mjs` 生成（含溢出校验）。
- **2026-12-06 敌人意图简化**：删掉整套意图线（蓝/黄/红虚线、剪断、逐格对账），
  改成血条左侧的一个图标（移动/开火/待机/其它），只表示下一手；波次新刷出的敌人按下一轮首手预判。
- **2026-12-06 存档系统收口**：主页「继续游戏」支持搜索（名字/时间/章节）、按名或按时间排序、改名、删除；
  **20 局随机进度存档对拍 20/20 完全一致**，顺带修掉「读档技能 CD 白减一轮」。
- 更早的逐日记录见 [CHANGELOG.md](doc/20261130_2251/CHANGELOG.md) 与 `doc/文档历史/`。

## 工程约定（摘要）

数据与表现分离（数值/技能/AI/关卡一律 JSON，公式集中在 `scripts/systems/combat/`）· 单向依赖
（表现 → 逻辑 → 数据，`core/`/`systems/` 不引用 `ui/`）· 一个 commit 一个契约 · 禁止静默失败
（拒绝必留控制台 + HUD 双通道）· **先红后绿**（修 bug 先写会失败的断言）。完整条款见 [AGENTS.md](AGENTS.md)。

## 素材与许可

美术/音频素材来自项目自备资源（`cosplay_appreal/`、`textures/`、`musics/`、`fonts/`、`backgrounds/`），
盘点见 [doc/大地图部分专题/素材盘点.md](doc/大地图部分专题/素材盘点.md)。
2026-12-24 起，UI 新增字体使用 SIL OFL 1.1 开源许可：Source Han Serif CN、Source Han Sans CN、LXGW WenKai Lite；许可证全文在 `game/assets/fonts/licenses/`，来源与哈希见 [doc/Galgame中文字体替换说明.md](doc/Galgame中文字体替换说明.md)。其余素材暂未附开源许可证；如需引用请先联系作者。