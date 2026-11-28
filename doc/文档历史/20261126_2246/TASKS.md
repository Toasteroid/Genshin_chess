# TASKS.md — 任务看板

> 更新时间：**2026-11-23 21:58（UI-17 / UI-18 / UI-19 全部 DONE，只剩 UI-23）**
> 状态定义：
> - **DONE** — 已完成且通过验证
> - **DOING** — 正在进行
> - **TODO** — 已确认要做，未开始
> - **BLOCKED** — 被某个未决问题卡住（必须写明卡在哪）
>
> 当前：**DOING = 平衡校准（T-953）/ 叙事（T-003）**；UI-01~UI-19（含 16b）+ UI-20/21/22/24 + **TECH-01** 全部 DONE。
> 剩余 UI：**UI-23 元素技能**（阻塞 T-107，用户定「最后做」）。
> 拆解与验收口径见 **[doc/战斗部分专题/TASKS_BATTLE.md](../战斗部分专题/TASKS_BATTLE.md)**。
>
> **战斗界面完成度速查（详见 TASKS_BATTLE 顶部）**：
> ✅ UI-01 选中/移动范围 · UI-02 点击移动 · UI-03 回合流转 · UI-04 技能栏 · UI-05 开火预判 · UI-06 开火提交 ·
> UI-07 技能栏接线 · UI-08 技能行动 · UI-09 上方角色栏 · UI-10 右方信息面板 · UI-11 数值来源 ·
> UI-12 飘字反馈（+B/C 描边/虚线/准星）· UI-13 行动轴 · UI-14 回合横幅 · UI-15 地形 32×32 ·
> UI-16 掩体/家具/植物切分 · **UI-16b 占地与类型声明** · UI-20 蹲伏 · UI-21 协助撤退 ·
> UI-22 副武器开火 · UI-24 悔棋 · **UI-17 分层小人（六人 + 调参页）** · UI-18 子弹贴图与朝向 ·
> UI-19 RimWorld 口径状态图标。
> ❌ UI-23 元素技能（阻塞 T-107，用户定「最后做」）。
> 上游需求：[玩家操控UI.md](../玩家操控UI.md)；
> 布局准绳：[CONVENTIONS.md §4.2](CONVENTIONS.md) + **A-26**。

---

## DONE

### 阶段 0：设计澄清（无代码）

| # | 任务 | 产出 |
|---|---|---|
| D-001 | 通读项目结构与 `doc/战棋战斗机制.md` | 理解报告 |
| D-002 | 逐条澄清命中/闪避/伤害/掩体/Hediff 的模糊点 | 20+ 条结论，落入 `DECISIONS.md` |
| D-003 | 澄清属性分层（一级/二级/三级） | R-01 |
| D-004 | 澄清属性聚合顺序（固定项最后） | R-02 |
| D-005 | 澄清距离双轨制（移动切比雪夫 / 视线射程欧氏） | R-03 |
| D-006 | 澄清 AP 经济与移动计价 | R-27 |
| D-007 | 澄清回合模型（大回合 / 行动轴 / 等待 / AP 刷新时机） | R-28、R-29 |
| D-008 | 澄清回合外行动必须模块化 | A-02 |
| D-009 | 确认架构重设计（行动栈 + 插入点，舍弃阶段状态机） | A-01 |
| D-010 | 确认驱动器模型（B 方案：表现层驱动逻辑） | A-05 |

### 阶段 1~8：第一轮（战斗核心逻辑层）

| # | 任务 | 产出 | 断言 |
|---|---|---|---|
| D-101~D-109 | 公式层（闪避/命中/伤害/平衡/士气/护盾/行动轴/距离/AP） | `systems/combat/*`、`core/turn_order.gd`、`shared/board_metrics.gd` | 178 |
| D-201~D-204 | 棋盘与视线（格子类型/GridState/Bresenham/可选中性） | `shared/cell_kind.gd`、`core/grid_state.gd`、`combat_line_of_sight`、`targeting` | 109 |
| D-301~D-305 | 属性三层 / RNG / Hediff / UnitState | `core/attribute_set.gd`、`unit_state.gd`、`combat/hediff_*` | 144 |
| D-401~D-404 | 武器与一次开火 | `combat/weapon_*`、`core/attack_resolver.gd` | 102 |
| D-501~D-505 | 行动栈 / 插入点 / 反应模块 / 监视 | `core/battle_*.gd`、`move_action`、`reaction_module`、`overwatch_module` | 19 |
| D-601~D-607 | 回合流转 / 事件 / 三阶段动作 / 士气广播 / 编排层 | `core/turn_*`、`battle_event.gd`、`battle_session.gd` | 86 |
| D-701 | 消除 `core ↔ combat` 双向依赖 | 新建 `scripts/shared/`，移动 3 个文件 | — |
| D-801 | 阶段总结文档 | `doc/20261121_1125/` 下 8 份 | — |

### 阶段 9：第二轮（方案 A：寻路 → 装配 → AI → 规则补全）

| # | 任务 | 产出 | 断言 | 提交 |
|---|---|---|---|---|
| D-901 | **接入 `AStarGrid2D` 寻路**（T-004） | `core/battle_pathfinder.gd`（避让 `class_name GridPathfinder` 撞名）+ `tests/test_battle_pathfinder.gd` | 45 | `0ebdacb` |
| D-902 | **JSON 战斗装配层**（T-104 最小版） | `core/battle_scenario.gd`、`data/battles/skirmish_3v3.json`、`tests/test_battle_scenario.gd` | 55 | `8d994d0` |
| D-903 | **移动 AP 计费 + 通用技能换弹**（G-1/G-2/G-3） | `move_action.gd` 加可选 `ap_cost`、新增 `core/reload_action.gd`、删 `TurnManager.maybe_auto_end_turn`、`tests/test_action_costs.gd` | 41 | `44f056a` |
| D-904 | **AI 与实战共用命中链** | `attack_resolver.gd` 抽出 `_prepare()` + 新增纯函数 `preview_volley()` | 既有 143 项不变 | `b64e6f2` |
| D-905 | **敌人 AI v1**（T-001） | `core/ai/` 7 个文件（weights/decision/scorer/move_planner/brain/driver + `data/ai/weights.json`）、`tests/test_ai_brain.gd`、`tests/test_battle_ai_3v3.gd` | 53 | `b64e6f2` |
| D-906 | **倒地倒计时真正 roll**（G-4，用户选方案 A） | `core/downed_timer.gd`、`balance.json` 的 `downed` 段、`tests/test_downed_timer.gd` | 28 | `98699b7` |
| D-907 | 建立版本管理 | Gitee 仓库（后于 2026-11-23 改为**公开**）+ 基线标签 `v0.1.0-combat-core` | — | `3101c20` |

---

### 阶段 10：第四轮（战斗界面专题开工）

| # | 任务 | 产出 | 断言 | 状态 |
|---|---|---|---|---|
| D-908 | **UI-00 资源引用守护**（技术债） | `tests/test_resource_refs.gd`；修掉 3 处既存 uid 失配（`quantity_selector.tscn` / `health_potion.tres` / `gold_coin.tres` 改 path-only） | 171 | ✅ |
| D-909 | **正式测试场景骨架**（A-28） | `scenes/battle/battle.tscn` + `ui/battle/battle_scene.gd`：A-26 场景树落地 + 节点自检 + 棋盘读出校验 | — | ✅ |
| D-910 | **素材第一批：直接放缩** | 189 个 png → `game/assets/scaled/`（equipment 30 / projectile 18 / plant 55 / furniture 46 / game_char 9 / tiles 31），原图未动 | — | ✅ |
| D-911 | **素材第二批：家具裁边 + 定尺寸** | 46 个家具在 `scaled/` 中重做：alpha bbox 裁四周透明边 → 按用户尺寸表拉伸（32×32 / 32×64 / 64×32 / 64×64）；朝向由裁剪后宽高比决定 | — | ✅ |
| D-912 | **行动轴改左侧纵向** | `battle.tscn` 的 `TurnOrderBar`：宽 210（右侧一半）、纵向满高，避让上下栏 | — | ✅ |
> **D-913 ~ D-916 说明（2026-11-21 后续）**：这四条修的都是**素材包自带的示例工程**。
> 该工程已整体移出 `game/` 到 `_vendor/inventory_pack/`（`ARCHITECTURE §7.2`），
> 代码改动与验证结论**存档在 `_vendor/inventory_pack/_decoupling_work.patch`**，
> 不再出现在本项目里。保留记录是为了将来重做背包系统时不必重新踩坑。

| D-913 | **修复示例包在 Godot 4.7 的编译失败** | `AffixPool` 改为 static + 懒加载（3 处调用方按类名静态调用，4.7 禁止）；`scenes/quantity_selector.tscn`、`scenes/affix_pool.tscn` 现已 0 错误 | — | ✅ |
| D-914 | **打断 `InventorySystem` ↔ `ItemTooltip` 解析环**（T-113，A-29） | `InventorySystem` 改为发 `tooltip_requested`/`tooltip_dismissed` 信号、不再引用 `ItemTooltip`；`ItemTooltip` 订阅信号；`PriceSection` 补 vendor/player_inventory 空引用防护；两者按包的原意注册 Autoload（ARCHITECTURE §7.1 登记） | — | ✅ |
| D-915 | **长桌族改 3 格** | 11 个长桌基名（24 个文件）从 2 格改为 `96×32`/`32×96`；`tableshort` 保持 32×32 | — | ✅ |
| D-916 | **数量确认彻底解耦**（A-30） | `InventoryModel` 删除 `_quantity_selector` 与 group 查找，改为 `split_requested`/`purchase_requested` 信号 + `resolve_quantity()`；新增界面层中介 `QuantityPrompt`；`VendorInventory` 改用 `_request_quantity_prompt`/`_apply_quantity` 钩子（顺手修 `_quick_buy` 不复位）；`ItemTooltip` 撤出 Autoload 改由 `ExampleShowcase` 接线并 `_exit_tree` 断开；新增场景测试 `tests/inventory_quantity_flow.tscn` | 28 | ✅ |
| D-917 | **UI-01 行动来源插口** | `ui/battle/action_source.gd`（`submit_next → bool` 契约）、`ai_action_source.gd`（薄适配 `AiDriver`）、`player_action_source.gd`（`push_action`/`request_end_turn`，无意图时让出回合避免死锁）；`battle_flow.gd` 的 `ai` 字段改为 `source`，`battle_3v3_scene.gd` 改用 `AiActionSource` | 17 | ✅ |
| D-918 | **UI-02 棋盘格换算** | `ui/battle/board_interaction.gd`：`cell_center` / `cell_of` / `cell_at`（越界哨兵）/ `cell_rect` / `screen_to_world` / `world_to_screen`；`battle_3v3_scene` 的 `CELL_SIZE` 与 `cell_center()` **已删除**改为调用它（搬移不复制）；新增 `tests/test_ui_battle_board_interaction.gd` | 21 | ✅ |
| D-919 | **UI-03 选中状态** | `ui/battle/selection_state.gd`：`Mode{NONE,UNIT,ATTACK_TARGET,MOVE_TARGET}` + `pick_unit/pick_enemy/pick_reachable_cell/clear` + `can_select`（is_active）/ `can_attack`（can_be_targeted）；`clear()` 不动 `hover_cell`；新增 `tests/test_ui_battle_selection_state.gd` | 32 | ✅ |
| D-920 | **UI-04 移动范围 + 提交** | `ui/battle/move_range.gd`（可达格 + `Tier{UNREACHABLE,ONE_AP,ALL_AP}`，遍历每格问 `steps_between`）、`ui/battle/move_commit.gd`（构造 `MoveAction`，注入 `spend_ap`，落格同步寻路拓扑）；新增 `tests/test_ui_battle_move_range.gd`。**修正计划里的断言**：有墙时步数 > 切比雪夫，改为下界断言 | 25 | ✅ |
| D-921 | **UI-04b 鼠标接线** | `ui/battle/click_router.gd`（纯判定：CLEAR/SELECT_UNIT/TARGET_ENEMY/MOVE_TO）、`ui/battle/board_view.gd`（高亮画布，只画不读）；`battle_scene.gd` 重写为真战斗场景（装配 session + 单位视图 + 鼠标 + 推进到玩家回合）；新增 `tests/test_ui_battle_click_router.gd`。实测 `[Innertest] 轮到我方 u1（AP 2，可达格 69）` | 14 | ✅ |
| D-922 | **UI-05 开火预判** | `ui/battle/attack_preview.gd`：摊平 `preview_volley()` + 补 `affordable`（`preview_volley` 不管 AP）；探身推导只此一处（`is_on_overwatch`）；已接进场景（选中敌人时 HUD 显示预判并打印分项）；新增 `tests/test_ui_battle_attack_preview.gd` | 23 | ✅ |
| D-923 | **修：点格子无法移动（两处接线 bug）** | ① 我方回合的排队意图从未交给 session —— 推进循环补 `submit_next()`；② `MoveAction` 不产 `MOVED` 事件，玩家移动后视图不跟随 —— 补 `_sync_unit_positions()`。新增场景级回归 `tests/test_ui_battle_scene_flow.gd`（先复现 4 项红，再修到全绿） | 10 | ✅ |
| D-924 | **UI-06 开火提交** | `ui/battle/attack_commit.gd`：构造 `AttackAction`（rng 用 `session.rng`、`on_damage` 挂士气广播、`allow_combo=false`）；场景接线「点敌人一次选定、再点一次开火」；新增 `tests/test_ui_battle_attack_commit.gd`，并把 `test_ui_battle_scene_flow.gd` 扩到 15 项（含开火/拒绝两分支） | 26 + 5 | ✅ |
| D-925 | **修：剩 1 AP 时卡死 + 颜色语义** | ① 场景补「结束回合」临时入口（右键 / Esc → `request_end_turn()`），解决单位剩 1 AP 无路可走；② `MoveRange` 分档改为「会不会把 AP 用光」（`ends_turn or cost.ap >= 当前AP`），AP=1 时全部黄色、对齐 XCOM 口径；测试 +3（move_range）+5（scene_flow） | 8 | ✅ |
| D-926 | **UI-07 技能栏外壳** | `ui/battle/skill_catalog.gd`（10 项唯一声明 + `availability()`）、`skill_slot.gd`（**刻意不用 Button.disabled**，保证置灰点击能打日志）、`skill_bar.gd`；`tests/test_ui_battle_skill_catalog.gd`（18 项） | 18 | ✅ |
| D-927 | **UI-08 技能接线** | `ui/battle/skill_commit.gd`（监视/换弹构造器）+ 场景 `_on_skill_pressed()` 分发 7 个技能；`tests/test_ui_battle_skill_wiring.gd`（16 项）+ 场景级扩到 34 项 | 16 + 13 | ✅ |
| D-928 | **修：AP=1 时范围反而变大（R-44）+ AI 死循环** | `ApEconomy.Cost` 新增 `requires_full_ap`，冲刺档要求满 AP（2）；`MoveRange` 未改（规则在逻辑层）；连带修 `AiMovePlanner` 按**真实路径步数**过滤付不起的落点；登记 R-44 / R-45 | 6 + 3 | ✅ |
| D-929 | **探身射击判定位置（R-46/R-47）** | 新增 `systems/combat/peek.gd`（四项候选规则 + 攻防两方判定位置），接进 `AttackResolver._prepare()` 作为唯一真相；监视者判定位置恒为探身格（只影响可选中性，掩体闪避仍按真实格）；棋盘画探身箭头；修正 R-13 措辞 | 20 + 6 | ✅ |
| D-930 | **重画 innertest 地图（为测探身）** | 拆掉两道竖墙 + 4 个纯障碍、取消长条可通过掩体；改为 **10 个孤立的单格全身掩体** + 8 个可通过掩体（坐标见 TASKS_BATTLE §4.4.1）；实测 u1@(2,2)→u12 探身至 (3,3) 合法 | — | ✅ |
| D-931 | **修：被开枪后「瞬移回去」** | `UnitView.move_to()` 未 kill 旧 tween + `_sync_unit_positions()` 按当前位置比较 → 每次推进新建 tween 叠加，旧补间把单位拉回旧位置。改为保存 `_tween/_target`、`kill()` 旧补间、按 `target_position()` 判幂等，并加 `snap_to()`；新增 `test_ui_battle_unit_view.gd`（7 项） | 7 + 1 | ✅ |
| D-932 | **修：探身只准四格 + 「更近」降为优先级** | 判定格改为**四正交邻格**（斜向不允许）；「更靠近敌人」从过滤条件降为**优先级**（正对掩体时横探必然更远）；距离比较改用整数平方距离（`euclidean_tiles()` 的 floor 会把 √17≈4.12 和 4.00 抹平）；登记 R-46 二次修正 | 0（改写既有断言） | ✅ |
| D-933 | **HUD 说清「为什么打不到」** | `AttackPreview` 增加武器字段（名称/射程/是否近战/实际距离）+ `reason_text()` 中文原因 + `weapon_text()`；拒绝时显示 `不可开火：射程外（单手剑｜近战 1 格，当前 4 格）`。原因是用户实机看到英文 `out of range` 以为是 bug（其实是短剑打 4 格） | +27 | ✅ |
| D-934 | **修：再点一次敌人无反应** | `ClickRouter` 新增 `CONFIRM_TARGET`（原来第二次点击模式已是 ATTACK_TARGET，落到 CLEAR）；场景改为显式分发；并**重做开火测试**：先挪进射程再点两下，断言真的结算（实测命中 u12 90→78） | 6 + 3 | ✅ |
| D-935 | **修：伤害看不见 + 箭头残留 + 无结果反馈** | 逻辑层一直有掉血（弓 90→78 / 步枪 78→62 / 剑 90→72 实测）；缺的是可见性：① `UnitView` 加血量数字 `hp_text()`；② 新增 `_clear_selection()` 统一清选中+范围+探身箭头；③ HUD 显示「命中 X 伤害 / 打空」；断言补到玩家可见层（血条文字、箭头、HUD 文案） | +10 | ✅ |
| D-936 | **开火诊断日志** | 新增 `systems/combat/volley_report.gd`：每次开火打印「判定位置/距离/命中率/每发掷骰值/闪避来源/护甲吸收/HP 前后」；`DeterministicRng.last_roll` + `ShotResult.roll` + `VolleyResult.chain` 支撑；`AttackAction.verbose` 开关；`test_combat_volley_report.gd`（14 项）把日志本身也断言了 | 14 | ✅ |
| D-937 | **UI-09 上方角色栏** | 素材归一化（3 框 + 6 大头照 → 256×256，输出 `avatar/normalized/`，原图不动）；新增 `HeroPortrait` / `VitalsBars`；`layla.json` 与竞技场配置加 `role`/`avatar`，`BattleScenario.role_of/avatar_of` 读取；`test_ui_battle_hero_portrait.gd`（38 项）+ 场景断言 5 项 | 38 + 5 | ✅ |
| D-938 | **角色素材入库与归一化落地** | 6 张完整立绘（50.8MB）与 6 张大头照入库；大头照用烘焙版**覆盖回 `avatar_pic/`**（256×256），原图备份进 `_vendor/originals`（不入库）；`normalized/` 只保留 3 种头像框，避免两份真相；`HeroPortrait` 改为两目录读取 | 44（原 38 +6） | ✅ |
| D-954 | **真凶：红段算法误报**（上一轮 D-952 修的是另一半） | 红段旧实现用「线段与所有格子矩形求交」，会把只擦到角的格子算成阻挡；真实地形 25440 对里误报 **2398 对（9.4%）** → 「LoS 通却显示红线却打中」。改为只统计 `CombatLineOfSight.cells_between()` 经过的格子；加不变量测试 + 场景自检告警 | 26→29 | ✅ |
| D-952 | **修：「红线却打中」** | 不是逻辑 bug：R-46 探身会换判定位置。问题在表现层从**站位**画线 → 显示受阻。新增 `aim_line_origin()`：探身时从 `judgement_cell` 出发，并画探身箭头；敌我双方的「开火线条」都改用它 | +4 | ✅ |
| D-969 | **撤退单位从棋盘消失并留 `>>` 标记** | 新增 `RetreatMarker`；`_remove_gone_unit()` 一次做「棋盘登记 + 寻路缓存 + 视图 + 标记」；撤离/强制撤退事件触发，另加 `_sync_gone_units()` 兜底；innertest 与 battle_3v3 两个场景都接上 | +4 | ✅ |
| D-968 | **修：协助撤退提示误导** | 无法复现「相邻却失败」，但旧提示把「没有倒地者/不在棋盘上/不相邻」混成一句，是误导根源。拆成三种明确原因 + 控制台打印每个倒地队友的坐标与距离；断言 +4（2 格外提示、相邻成功）。顺带修 `unit_view` 监视圈死代码与 `GridPlace` 先摘后放导致单位消失的问题 | +4 | ✅ |
| D-967 | **UI-20/21/22 三技能一起上线** | 蹲伏 `CrouchAction`（全 AP+结束回合、按 `shield` 特效选 Hediff、清燃烧）、协助撤退 `AssistRetreatAction`（相邻+倒地+同阵营→`evacuate()`）、副武器开火（复用 `AttackAction` 的 `p_cost`，1 AP 不结束回合）；`SkillCatalog` 三项转正，implemented 7→**10** | +33 +5 | ✅ |
| D-966 | **测试侧一并修：格缓存一致性** | 新增 `tests/support/grid_place.gd`（落格+同步 / 一致性检查）；两个场景测试改用 `GridPlace.move_unit` 并加「0 格不一致」断言；新增 `test_battle_test_support.gd`（14 项）验证守卫**能抓到**过期缓存 | +14 | ✅ |
| D-965 | **修：悔棋后那格不可再走** | 悔棋直接改 `GridState` 未同步 `BattlePathfinder` 的 AStar 固体缓存 → 刚离开那格仍算被占。新增 `MoveCommit.build_undo()` 统一「落格 + sync_cells」；断言 +3（落点不再 solid、回到可移动范围、还能重新走过去） | +3 | ✅ |
| D-963 | **悔棋（UI-24）** | 新增 `core/undo_move_action.gd`（放回原格+还原 AP，一步完成、不开放插队）与 `ui/battle/undo_button.gd`（36×36，A-27 不用 disabled）；场景记录上一步移动、`can_undo()` 只在「同一个人 + 还有 AP + 仍站在落点」时成立 | 22 | ✅ |
| D-964 | **准星素材与尺寸** | `enemy_aim.png` 44→**36** 并改成**红色**；`undo.png` 48→**36**；棋盘准星显示 48→**31**（×0.65），按钮展示不受影响。原图备份在 `_vendor/originals/` | +1 | ✅ |
| D-962 | **UI-14 回合/阶段横幅** | `BattleTurnBanner`：`ROUND_START`→「第 N 大回合」、`TURN_START`→「我方 · X 的回合」，淡入 0.18/停留 1.05/淡出 0.45，`tick(delta)` 自驱动、不 await；挂在 CanvasLayer 下不挡点击 | 15 + 2 | ✅ |
| D-961 | **修：行动顺序看似写死** | 排序代码正确（MOTIVE 降序→我方优先→ID 升序）。真凶是 arena 里 6 个 `level1_override.MOTIVE` 把角色配置的主动性全盖掉了。删除后顺序 = u12(150)→u2(135)→u3(130)→u13(93)→u11(83)→u1(82)。顺带修 `test_battle_scenario` 里 `current_unit()` 空指针导致 5 条断言长期被跳过的假绿 | +6 | ✅ |
| D-959 | **武器伤害按 XCOM 血量重标定** | 用户把 HP 改为 9~16。弓 12→**4**、连发 8→**2**（×3）、狙击 30→**8**（`def_pen` 0.35→0.15）、剑 18→**7**。实测 TTK 1.7~4.7 轮，敌方狙击约 2.2 轮打死 16 血 | — | ✅ |
| D-960 | **把写死数值的断言改成读数据** | `test_hediff_and_unit`/`test_attack_resolver`/`test_battle_scenario`/`test_downed_timer` 里写死的 HP/ATTACK/伤害期望改为从 json 读或现算，避免用户调平衡时假红 | 0（净） | ✅ |
| D-958 | **单位配置拆成一人一份** | 原 6 个单位共用 `config: layla`。新增 `data/units/{linnea,sandrone,nicole,vesna,vodyanitsa}.json`（数值为占位、`name` 填英文名、顶部 `_todo` 等用户填中文名与数值），两份 battle json 的 `config` 指向各自文件；顺带把 info_panel 断言改成与配置名解耦 | 0（净） | ✅ |
| D-957 | **探身时瞄准虚线从探身格出发** | 用户截图：探身射击时虚线仍从站位画。新增 `_preview_for_selection()` 现算预判，`_sync_view` 用 `aim_line_origin()` 决定起点；`BoardView` 加 `aim_line_start/end()` 便于断言。场景测试 +2（真实地图摆出必须探身的站位） | +2 | ✅ |
| D-956 | **R-48：LoS 改 supercover（对齐 XCOM）** | 用户裁决「线只要有一处红，瞄准就不成立」。`CombatLineOfSight.cells_between()` 由 Bresenham 改为 supercover（线段与格子闭区间矩形相交）；不对称 **1632→0**，红段 ⇔ LoS 结构性成立；代价是单格掩体墙角绕不过去。三处依赖旧口径的测试按新局面改写 + 新增 5 项不变量断言 | +5 | ✅ |
| ~~T-955~~ | ~~待裁决：LoS 不对称~~ | **已裁决并实现**：选 B（supercover），见 D-956 / R-48 | — | ✅ |
| T-953 | **平衡待办：命中/伤害偏高** | 数据实测：DEF 3 → 闪避仅 7%；`free_range=4` → 4 格内无挂概率；狙击穿透 35% 吃掉 40% 掩体。建议从「我方 ARMOR/DEF」「敌方武器数值」「free_range」三处调，待用户裁决 | — | ⏳ |
| D-951 | **UI-13 行动轴**（参考星铁） | `TurnOrderBar`：左侧竖排、横向长方形**头部裁切**头像、我方蓝框/敌方暗红框、右侧**局内 UID**（星铁是行动值）、当前行动者放大右移金色发光；数据只读 `TurnManager.action_axis()`，`entries()` 顺序逐项相等 | 21 | ✅ |
| D-950 | **我方开火同款反馈** | 我方准星改用 `ui/button/overwatch.png`（红色十字）；`_present_player_shot()`：准星落在敌方 → 0.5s 后拉开火线条 → 停留至 1.6s → 清掉 → 提交行动 → 飘字；`BattleFx.show_player_aim()` / `last_aim_path()` 区分敌我图标 | +5 +7 | ✅ |
| D-949 | **真·修：走位视图不同步**（上一轮修错了地方） | 根因：`MoveAction` **不产出 `MOVED` 事件**（只有 `AiDriver` 发），所以 `await _move_view` 对玩家走位永不触发；视图靠 `_sync_unit_positions()` 的不等待补间更新，直到轮回到玩家才播 → 「准星/飘字先到、小人瞬移」。修：同步函数改为可 await，推进循环每步 `await _play_events()` + **`await _sync_unit_positions()`**；`UnitView` 加 `is_moving/await_move` 连在途补间一起等 | +4 | ✅ |
| D-948 | **修：走位动画与结算时序错乱** | 推进循环不等 `UnitView.move_to()` 补间 → 准星/飘字先到、小人后到（表现为瞬移）。`_play_events()` 处理 `MOVED` 时 `await _move_view()`；`pacing_enabled=false` 时改 `snap_to()`（测试同步模式）。时长加长：准星 1.6s、虚线延迟 0.5s、走位 0.22s | +2 | ✅ |
| D-947 | **修：敌方开火表现时间轴错乱** | 缺「敌方瞄准虚线」且敌方打空时不播飘字。改为显式序列：准星 → 0.35s 后拉敌方虚线 → 停留至 1s → 清掉 → 结算 → 飘字（命中播数字/打空播 MISS）→ 回我方；场景增 `presentation_log` 供断言**顺序** | +11 | ✅ |
| D-946 | **描边包住本单位格** | `BoardView.set_move_range(range, origin_cell)` 把本格并进蓝色绘制集合（仅绘制，`MoveRange` 不变）；场景断言 +2（本格在集合内、远处空格不在） | +2 | ✅ |
| D-945 | **修：描边歪扭 + 圆角错位** | `RangeOutline` 重写为「边界闭环 → 合并共线 → 整体统一内缩 → 凸角相切圆弧」，并描三遍做发光；**只圆凸角**（凹角按公式套会出小疙瘩）。用 CPU 光栅化预览图核对（`_vendor/preview_outline.png`） | 21→26 | ✅ |
| D-944 | **UI-12-B 表现层三件套** | `RangeOutline`（连通区域 + 凸角圆角描边，各区域独立）+ `AimLine`（Liang–Barsky 切阻挡段，红/蓝虚线）+ `BattleFx.show_enemy_aim`（准星带暗色阴影）；推进循环改为可等待：敌方开火**先出准星再等 1 秒结算**。core/systems 未动 | +28 +21 +5 | ✅ |
| D-943 | **UI-12 伤害飘字 + 命中反馈** | 新增 `DamagePopup`（tick 推进、上浮淡出、描边）+ `BattleFx`（消费 DAMAGE_DEALT/ARMOR_PIERCED/SHIELD_BROKEN/UNIT_DOWNED/UNIT_DIED，0 伤害不发；打空播 MISS；上限 24 条）；场景 `_play_events` 路由事件、`_try_attack` 播 MISS；`test_ui_battle_fx.gd`（23 项）+ 场景断言 2 项 | 23 + 2 | ✅ |
| D-942 | **UI-11 数值来源标注** | 已登记 core 改动（T-112）：`CombatTargeting.best_cover()` 返回掩体格+类型；`VolleyChain/VolleyPreview` 增来源原值（DEF/穿透/软化/SHOOT/必中区/掩体格/减伤）；`AttackPreview.sources_lines()` 逐项写公式；信息面板加默认收缩的「数值来源」分段。依赖边全部指向 systems/shared，无反向边 | +9 +3 | ✅ |
| D-940 | **UI-10 右方信息面板** | 新增 `BattleInfoPanel`：当前角色/选中目标两块，HP/WILL/AP/闪避/护甲，武器/装备/Hediff 三段默认收缩可点开，选中敌人时排入开火预判；`BattleScenario.name_of()`；文本由 `lines()` 产出便于断言；`test_ui_battle_info_panel.gd`（24 项）+ 场景断言 3 项 | 24 + 3 | ✅ |
| D-941 | **UI-09 尺寸放大** | 头像 96→172（+80%）、技能按钮 36→50（+40%）；TopBar 120→200、技能栏 110→124、行动轴/信息面板顶边同步 | — | ✅ |
| D-971 | **TECH-01 战斗场景脚本拆分**（2026-11-22） | `battle_scene.gd` **1169 → 357 行**；抽出 `battle_hud`(246) / `battle_unit_views`(183) / `battle_board_presenter`(137) / `battle_presenter`(269) / `battle_intents`(308) / `battle_undo_controller`(106)；场景保留同名 facade（测试一条断言没改）；依赖图 DAG 无环 | 0（净） | ✅ |
| D-972 | **UI-17 分层小人：六个角色全部组装完成 + 离线调参页**（2026-11-23） | `scripts/ui/battle/pawn_sprite.gd`（5 层拼装、3 向 + 西向翻转、按位移转身、`show_body`/`head_scale`/`layer_order`/**按朝向的 `layer_fit`**）+ `tools/pawn_tuner.html`（分方向调参、8 把手拉伸、导出三段 JSON）+ 六人 `pawn` 配置 + 素材烘焙（官方素材 512→256 等比、AI 素材逐层归一化） | 52 项断言 / 44 套件 2492 断言 | ✅ |
| D-973 | **UI-18 子弹贴图 + 朝向**（2026-11-23） | `battle_fx.gd` 的 `Projectile`：按方向旋转（素材朝上 → `angle + 90°`）、飞行时长按距离夹在 0.06~0.20s、`projectile` 字段来自武器 JSON | `test_ui_battle_fx` 增项 | ✅ |
| D-974 | **UI-19 状态图标（RimWorld 口径）**（2026-11-23） | 阵亡的叉**打在身上**、其余状态在**本格右上角 + 上下晃动**、不垫黑底、不越出本格（`status_icon_rect()` 唯一摆位入口） | 所有晃动相位下断言不越格 | ✅ |
| D-999 | **连击 0 AP 发不出去（A-49）**（2026-11-24 用户实机报） | `try_attack` 用同一份代价喂预览与构造（连击 `free_action()`）；`show_attack_preview` 同步；预览首行标「连击射击：0 AP」；`test_combo_shot` 扩到 45 项（含场景级红断言） | 3 项 | ✅ |
| D-998 | **连击上信息面板 + 全员绷带（A-48）**（2026-11-24 用户要求） | 六个单位配置全部 `gear=bandage`；`info_panel` 增加「可额外追击敌人 N 次」行（用掉/切人消失）；`UnitState.has_gear()`；断言 `test_ui_battle_info_panel` 32 项 + `test_equipment` 45 项 | 8 项 | ✅ |
| D-997 | **绷带不加血 + AP 耗尽不结束回合（A-47）**（2026-11-24 用户第四/三次报） | `play_events` 补 `HEALED` 分支（视图+飘字+顶栏+日志）；`BattleFx.handled_kinds` 让「事件被处理」可断言；连击欠账时 HUD 明确写「AP 已耗尽…点结束回合放弃」；`test_ui_battle_bandage` 40 项、`test_ui_structure` 35 项 | 5 项 | ✅ |
| D-996 | **严禁静默失败（A-46 / AGENTS §11）**（2026-11-24 用户要求） | `AGENTS.md §11`（规则 + 检查清单）；新增 `Reject.warn(scope, reason, detail)`（push_warning + print + 环形缓冲）；接入 10 个拒绝点（技能/结束回合/治疗/攻击/移动/技能不可用/治疗被拒），面向玩家的同时写 HUD；新增 `test_reject_log`（7 项）断言四类真实拒绝路径都留痕 | 7 项 | ✅ |
| D-995 | **绷带不加血（A-45）**（2026-11-24 用户第三次报） | `SkillSlot` 只发信号（不再用缓存 `_available` 拦点击）；`BattleIntents` 成为唯一判定点（`availability_of` 实时算 + HUD 文案 + 日志）；`test_ui_battle_bandage` 扩到 34 项（3 条在旧代码上红） | 7 项 | ✅ |
| D-994 | **S2-3 生产场景唯一 + 关卡由 id 启动**（2026-11-24 用户要求） | 场景/脚本改名 `battle.tscn`/`battle_scene.gd`（同步 36 处代码 + 文档引用）；新增 `level_id` 入口（读 `data/battles/<id>.json`）；`test_battle_scene_model` 扩到 15 项（唯一生产场景 / 防 fork / 只给 id 就能开战） | 15 项 | ✅ |
| D-993 | **S2-2 开火时间轴独立**（2026-11-24 用户要求） | 新增 `shot_presentation.gd`（我方/敌方/监视三条时间轴 + 弹道 + 补 MISS）；presenter 只保留推进一轮/事件播放/转发（391 → ~220 行）；`test_ui_battle_scene_flow` 的弹道调用改为公开 `fire_projectile` | 既有 32+21+106 项 | ✅ |
| D-992 | **S2-1 关卡模型边界**（2026-11-24 用户要求） | `doc/.../SCENE_MODEL.md`（公用/私有对照表 + 新关卡唯一做法）；删除 forked `battle_3v3.tscn`/`battle_3v3_scene.gd`；新增 `test_battle_scene_model`（11 项：单一战斗场景 / 关卡 JSON 可装配 / 不含规则数值） | 11 项 | ✅ |
| D-991 | **S1 单一 driver（A-43）**（2026-11-24 用户要求） | 新增 `BattleDriver`（`kick()` 唯一入口，重入只补跑）；`advance_busy` 改只读镜像；结束回合绑定 `scene.input_unit_id`；撤掉「过渡期忽略点击」与「防抖」两处补丁 | 10 + 20 项 | ✅ |
| D-990 | **S0 护栏测试**（2026-11-24 用户要求） | `test_ui_structure`（31）、`test_pacing_timing`（20）、`test_battle_driver`（10）+ AGENTS §9 回归纪律 + `REGRESSIONS.md` 账本 | 61 项 | ✅ |
| D-989 | **悔棋按钮消失（A-42）**（2026-11-24 用户实机报） | `SkillBar.build()` 改为只 `queue_free` 自己的 `SkillSlot`，并把外部挂件 `move_child(..., -1)` 保持在末尾；`test_ui_battle_undo` 新增 8 项（重建后按钮仍在/可见/在末尾/技能槽 10+1/置灰仍可刷新） | 8 项（套件共 33） | ✅ |
| D-988 | **结束回合不结算/卡住（A-41）**（2026-11-24 用户实机报） | 推进单飞（`advance_busy` 期间等完再跑，幂等）+ 过渡期间 END_TURN 点击忽略（连标志都不设）+ 结束回合丢弃 `_pending` + 停到等输入前复查排队意图；改动 `battle_intents.request_end_turn` / `battle_presenter.advance_until_player_turn` / `_advance_impl` / `player_action_source.submit_next` 四处 | 16 项 | ✅ |
| D-987 | **监视开火表现序列（A-40，6 步缺一不可）**（2026-11-24 用户指定） | `UnitView`：脚底蓝圈（画在身体之前）+ 血条上方「OVERWATCH」（`show_overwatch_callout`，带描边、时长可配）；`BattlePresenter._present_overwatch_shot()`：先 `_sync_unit_positions` 让敌人停在触发格 -> 我方准星（`overwatch.png`）-> 判定格瞄准线（含探身箭头）+ `_fire_projectile` -> 清场；场景新增 `overwatch_aim_seconds` / `overwatch_line_delay` 两个时长旋钮。表现步骤不看 pacing，步骤名进 `presentation_log` | 12 项（套件共 32） | ✅ |
| D-986 | **监视「自动取消/不开火」查明并修复（A-39）**（2026-11-24 用户实机报） | 查明真相：监视**开火了**但 3 发全打空且无任何表现。修：`OverwatchAttackAction` 触发先发 `OVERWATCH_TRIGGERED`（此前无人发）、与普通开火共用 `VolleyReport` 日志、**结算被拒时不消耗监视**（告警 + `rejected:*` 事件）；表现层新增该事件分支（准星 + 虚线 + HUD + 可配停留）；新套件 `test_overwatch_scene`（20 项端到端） | 20 项 | ✅ |
| D-985 | **治疗目标选择 + AI 用绷带**（2026-11-24 用户口径） | 玩家：`SelectionState.Mode.HEAL_TARGET`（第五模式）+ `ClickRouter.HEAL_TARGET/HEAL_INVALID` + `intents.begin_heal_target/cast_heal(target)` —— 点绷带先选目标、点谁治谁、点敌人明确拒绝；技能栏可用性改为「有人需要包扎」（自己或同阵营未满血）。AI：`AiBrain._decide_heal`（按 `kind=heal` 找技能；自己 <50% 自救，否则救 8 格内「绷带已用掉」的残血队友）+ `AiDriver._submit_heal`，阈值全在 `data/ai/weights.json` 的 `heal` 段 | 27 + 场景 27 | ✅ |
| D-984 | **T-108 场景级验收**（2026-11-24） | `tests/test_ui_battle_bandage.gd`（21 项，实例化真场景）：技能栏 11 个按钮（10 通用 + 1 授予）、满血置灰且原因来自配置、掉血后可用、经 `intents.cast_heal()` 真实结算（+2HP / -1AP / 次数归零 / 不结束回合）、用完置灰且文案精确等于「技能已耗尽：不可用」 | 21 项 | ✅ |
| D-983 | **T-108 绷带（治疗）**（2026-11-24） | `core/heal_action.gd`（先验后扣、拒绝不产生副作用、只经所有者改状态）+ 事件 `HEALED`（表现层绿色 `+N`）+ `data/equipments/bandage.json`（+2HP / 一场一次 / 1 AP / 不结束回合 / 图标）+ 技能栏「通用 + 授予」动态化（`SkillCatalog.granted_entries` / `availability_of` 次数现读）+ `battle_intents` 按 `kind` 分发；`bandage_aid.png` 入库。治疗目标 v1 = 自己（A-38） | 42 项 | ✅ |
| D-982 | **T-109 装备表 + 护具加成**（2026-11-24） | `data/equipments/{_index,armor_light_01}.json` + `systems/combat/{equipment_definition,equipment_registry}.gd` + `BattleScenario._apply_equipment()`（装配期折算）+ `UnitState.apply_equipment_modifier()`（A-09 以来源整份登记）+ 单位配置新增 `equipment.gear` | 含在 42 项内 | ✅ |
| D-981 | **边界条件验证：监视只对移动触发（R-53，2026-11-24 用户提问）** | 造场景实测：A 探身监视（暴露）、B 探身能打到 A —— B 的**开火不触发** A 的监视（没有 `MOVE_TILE` 插入点），A 的监视状态保留；同一位置改成 B「走过去」则立刻挨枪。结论登记 R-53（RULE §16），并入 `test_overwatch_peek` | 6 项 | ✅ |
| D-980 | **监视 + 探身的门禁一致性（A-37，2026-11-24 用户实机报）** | `OverwatchModule.can_trigger()` 改用 `CombatPeek.resolve_positions()`（与结算同一份判定位置：距离也按判定位置算）；`OverwatchAttackAction` 的 `defender_is_exposed` 由硬编码 `true` 改为 `mover.is_on_overwatch()`（不再给移动者凭空造探身格）；新套件 `test_overwatch_peek`（16 项）覆盖探身开火 / R-51 / R-52 / 中途暂停续走 / 双向判定 | 16 项 | ✅ |
| D-979 | **T-106 连击（R-10）**（2026-11-23） | `UnitState` 持有欠账（`grant/has/consume/clear_combo_shot`）+ 进存档；`core/combo_shot_action.gd`（0 AP、不结束回合、内层 `allow_combo=false` 不能循环、复用 `AttackAction` 结算）；`UnitTurnAction` 有欠账就不结束回合、结束回合清账；`AttackResolver` 补「**弹药耗尽时不触发**」；玩家点敌人即连击（`battle_intents`）+ 技能栏在 AP=0 但有欠账时保持可点；AI 新增 `Kind.COMBO` 并排在 AP 检查之前 | 36 + 4 | ✅ |
| D-978 | **T-106 逐发飘字**（2026-11-23，用户实机报「三连发只有一个 -4」） | `BattleEvent.Kind.SHOT_RESOLVED`（一发一条）+ `core/volley_events.gd`（两条开火路径共用**唯一**发射器：玩家/AI 的 `AttackAction` 与监视的 `OverwatchAttackAction`）+ `HEDIFF_DAMAGE`（持续伤害与武器伤害分开）；`BattleFx` 按发跳数字/打空跳 MISS、`DAMAGE_DEALT` 不再出数字；presenter 逐发 `await`（间隔 `shot_popup_seconds`，`pacing_enabled=false` 时同步）；敌方开火兜底 MISS 加「已有逐发反馈就不补」的判定。顺带补上「监视开火一条事件都不发」的老缺口 | 34 + 63 | ✅ |
| D-976 | **T-101 插入点真正产生**（2026-11-23） | `UnitState.settle_hediff_at(i)` + `hediff_id_at(i)`（Hediff 逐个结算，批量接口保留）；`TurnStartAction` 改为「TURN_START → 每个 Hediff 一步（开 `HEDIFF_TICK`，`payload` = Hediff id）→ 收尾」；`AttackAction` 多一步在伤害落定后开 `DAMAGE_DEALT`（只命中时开、只开一次）；顺带修「倒地前状态必须在结算 Hediff **之前**取」的 R-40 口径 | 27 项 | ✅ |
| D-977 | **T-103 反应模块配置化**（2026-11-23） | `data/reactions/{_index,overwatch}.json` + `core/reaction_definition.gd` + `core/reaction_registry.gd`（种类表 + 授予并集 + 错误只记不崩）+ `core/condition_facts_builder.gd`（core 组事实、systems/conditions 求值）+ `ReactionModule` 条件闸门与配置覆盖（插入点 / AP 政策）+ `UnitState.reaction_ids()` / `WeaponDefinition.reactions` / `BattleScenario.reaction_registry()`；`OverwatchAction` 不再自己 `new` 模块，未注入注册表就拒绝（A-20） | 32 项 | ✅ |
| D-975 | **条件语言底座**（P4-b，2026-11-23，ARCHITECTURE §10） | `shared/condition_facts.gd`（单位事实 21 项）+ `shared/condition_context.gd`（**self / source / target 三槽位 + 事件上下文**）+ `systems/conditions/{condition_rule,condition_eval}`（闭集 5 原语 + 可选 `target` 列）+ `tests/test_conditions.gd`。四条判定口径：**配置写错≠命中、槽位缺失≠命中、事实缺失≠命中、类型不匹配≠命中**。角色技能条件从此**写配置 = 0 行 core 代码**，跨单位条件（「某角色技能开启时」/「敌人残血」）无需改 core | 61 项 | ✅ |
| D-970 | **UI-15 + UI-16 + UI-16b 合并交付：素材类型与占地声明**（2026-11-22） | `data/ui/asset_declarations.json`（12 条规则覆盖 264 个素材）+ `shared/asset_declarations.gd` + `TileMapBoardBuilder.build_layers`（多层、占格展开）+ `wall_tileset.tres`（128 源）+ `battle_tileset.tres` 扩到 35 源 + 两个战斗场景各加 `Props` 层（旧掩体位置原样迁移，`GridState` 逐格不变）+ 删 `underwall.png` + 8 张图集原图移出项目 | 129 + 34−18 | ✅ |
| D-939 | **修：头像白板 + 双条文字看不清** | 三种框形状不同（菱形/方框/圆环），改为按定位选裁剪形状 + **先框后照**（照片裁剪后画在框之上，装饰在裁剪区外不受影响）；双条数值移到条外侧、字号 12、条高 18；用 CPU 合成三张预览图肉眼验证 | 44→59 | ✅ |

> 详细口径与验证方式见 [战斗部分专题/TASKS_BATTLE.md](../战斗部分专题/TASKS_BATTLE.md) §3.1。

## DONE（本轮新增）

| # | 任务 | 产出 | 断言 |
|---|---|---|---|
| D-980~D-989 | 地基加固 S0/S1：单一 driver、意图绑定单位、结束回合一次性 | `battle_driver.gd`、`battle_intents.gd` | `test_battle_driver` 10、`test_end_turn_flow` 18 |
| D-990~D-994 | S2：开火时间轴独立 + 生产场景唯一 + `level_id` 启动 | `shot_presentation.gd`、`battle.tscn`、`level_id` | `test_overwatch_scene` 32、`test_battle_scene_model` 15 |
| D-995 | 装备 / 绷带 / 治疗 / 全员装配 | `equipment_registry`、`heal_action`、六角色 `gear` | `test_equipment` 45、`test_heal_targeting` 27、`test_ui_battle_bandage` 40 |
| D-996 | 严禁静默失败：`Reject` 统一出口 + 10 个拒绝点接入 | `reject.gd`、`battle_intents.gd` | `test_reject_log` 7 |
| D-997~D-1000 | 绷带可见性（HEALED 处理者）、AP 0 连击代价、面板欠账行、战斗结束清欠账 | `battle_presenter.gd`、`attack_preview.gd`、`info_panel.gd` | `test_ui_structure` 35、`test_combo_shot` 45、`test_ui_battle_info_panel` 32 |
| D-1001 | 并行测试脚本（8 路；现 66 套件 / 4,570 断言 ≈ 16s） | `game/tools/run_all_tests.ps1` | 全量实跑 |
| D-1002 | 小人武器贴图层（数据驱动 + 锚定头部 + 背面压底 + 枪口） | `pawn_sprite.gd`、`data/units/*.json`、调参器 v4 | 79 项（含真渲染 CanvasProbe） |
| D-1003 | **大地图压测与可行性报告** | `doc/20261124_2255/BIGMAP_REPORT.md` | 结论：可行，但必须先改 `MoveRange`（977ms → 1.36ms） |

## DOING

| # | 任务 | 卡在哪 | 下一步 |
|---|---|---|---|
| **T-002** | **战斗场景 + 棋盘可视化** | 已完成：① 用户手绘 16×10 地图（160 格，4 种地形）② 材质压到 32×32 实现无缝 ③ `battle_3v3.tscn` 跑通「手绘地图 → GridState → AI 对 AI」自动演示 | 剩余：**玩家操作**（选中/移动范围/目标选择/技能栏含结束回合·等待·换弹）、回合轴与伤害飘字等反馈。**目标场景已定为 `battle.tscn`（A-28）**，拆解见 TASKS_BATTLE `UI-01~UI-14` |
| T-002a | 手绘地图 → 逻辑棋盘 | ✅ 完成 | `TileMapBoardBuilder`：TileMapLayer 一次性读成 GridState（贴图名映射 + 负坐标平移），`test_battle_board_builder` 18 项 |
| T-002b | 3v3 自动演示（AI vs AI） | ✅ 完成 | `scenes/battle/battle_3v3.tscn` + `data/battles/skirmish_3v3_arena.json`；实测 6 回合打完（**victory**，2026-11-22 复测；第二轮历史记录为 defeat），单位/血条/倒地/阵亡/HUD 均可见 |

---

## TODO

| # | 任务 | 优先级 | 说明 |
|---|---|---|---|
| T-003 | **叙事系统（台词气泡）** | 中 | 订阅 `LINE_TRIGGER` / `UNIT_DOWNED` / `UNIT_DIED`；触发条件进配置。开工前需定「订阅 BattleEvent 还是新增 EventBus」 |
| T-101 | `HEDIFF_TICK` / `DAMAGE_DEALT` **插入点**真正产生 | — | ✅ **已完成（D-976，2026-11-23）**：Hediff 逐个结算各开一次 `HEDIFF_TICK`（`payload` = Hediff id）；一次开火伤害落定后开一次 `DAMAGE_DEALT`。行动栈真的会拿这两个点 poll 中断源（`test_interrupt_points` 27 项） |
| T-102 | 剧情化敌人撤退 | 低 | `TurnManager` 需要 `begin_retreat` 的剧情入口 + 朝地图边缘寻路；不计战功、不算击杀 |
| T-103 | 反应模块的注册方式 | — | ✅ **已完成（D-977，2026-11-23）**：`data/reactions/*.json` 定义插入点 / AP 政策 / 条件；谁能用 = 角色 `reactions` ∪ 武器 `reactions`（A-04）。条件闸门接在 `ReactionModule.poll()` 一处（ARCHITECTURE §10/§11） |
| T-105 | 战斗中存档 | 中 | 各状态所有者都有 `to_dict`/`load_from_dict`，但**没有组装成存档文件**的模块 |
| T-106 | 连击的挂起流程 | — | ✅ **已完成（D-978 + D-979，2026-11-23）**：逐发跳字（`SHOT_RESOLVED` 一发一条）+ 连击主流程（欠账记在 `UnitState`、`ComboShotAction` 0 AP 不结束回合不循环、弹药耗尽不触发、AI 优先打）。 |
| T-107 | 三级属性被技能修改的入口 | 低 | `AttributeSet.set_resource` 已有，但还没有「技能施加修饰」的数据通道 |
| T-108 | 治疗 / 奶血 | 低 | R-15 已确认「残血可以奶，倒地只能撤」，但没有任何治疗实现 |
| T-109 | 护具与武器的实际加成 | 中 | `assign_equipment` 只存 id，没有把护具的 DEF/ARMOR 折进 `AttributeSet` |
| T-110 | **AI v2** | 中 | v1 已跑通；v2 方向：掩体偏好权重、换弹时机、副武器、连击、按角色配置装配反应模块 |
| T-111 | AI 的「移动后开火」组合 | ✅ **已完成（2026-11-22）** | `AiMovePlanner.best_firing_spot()` 给出「从该格开火」的期望分，`AiBrain._decide_reposition()` 拿它和「原地开火」比：高出 `reposition_margin`（默认 15%）才走位，且要求 ≥2 AP（走完还打得动）。3v3 的 AI 对 AI：**回合 25 → 12** |
| T-112 | **命中/伤害公式的「逐项来源标注」** | ✅ 已完成（2026-11-21，UI-11） | `CombatTargeting.best_cover()` 给出掩体格；`VolleyChain/VolleyPreview` 增来源原值；`AttackPreview.sources_lines()` 写公式；信息面板「数值来源」分段（默认收缩）。「点击数值看来源」仍未做 |
| ~~T-114~~ | **示例演示场景装配缺口** | — | **已作废（2026-11-21）**：示例工程整体移出 `game/` 到 `_vendor/inventory_pack/`（ARCHITECTURE §7.2），演示场景不再维护 |

---

## 规划（2026-11-24 第五轮结束时）

> 用户要求：为「几十个战斗场景如何复用文件」「大量插队 / 回合外技能如何编排」「大地图怎么做」做规划。
> 总原则：**能数据化的绝不写代码；能一套模板的绝不写第二套。**（A-51）

---

### 一、几十个战斗关卡：不做“场景复用”，做**数据复用**

**一句话**：一个关卡 = 一份关卡数据（JSON）+ 一张地图（`.tscn`）+ 可选一个 hook 脚本；战斗场景与全部代码**只有一份**。

| 层 | 内容 | 谁能改 |
|---|---|---|
| **公用（禁止 fork）** | `scenes/battle/battle.tscn`（唯一生产战斗场景）、`scripts/ui/battle/*`（driver / presenter / intents / hud / 技能栏 / 棋盘 / 单位视图 / 开火时间轴）、`scripts/core/*`（会话 / 回合 / 行动 / 事件 / AI）、`scripts/systems/*`（公式）、`data/balance`、`data/weapons`、`data/ai` | 只随版本演进，不随关卡变 |
| **私有关卡** | `data/battles/<level>.json`（单位 / 出生格 / 目标 / 台词 / 地图 id）、`scenes/maps/<map>.tscn`（地形 + 各类物件 TileMapLayer）、`levels/<level>_hook.gd`（可选，仅调用公用 API） | 每关可独立 |

**关卡 JSON v2（schema 草案，落地前先写 `test_level_schema`）**

```jsonc
{
  "id": "fairy_village_01",
  "name": "妖精村·入口",
  "chapter": 1,
  "map": "fairy_village",          // -> scenes/maps/fairy_village.tscn
  "grid_size": [150, 250],         // 必须与地图的 TileMapLayer 一致（装配期校验）
  "seed": 20261201,
  "units": [                        // 与现在一致：unit_id/config/side/cell/main_weapon[/gear]
  ],
  "objectives": [                   // 胜利/失败条件，先支持：消灭全部 / 存活 N 回合 / 保护目标 / 抵达区域
    { "kind": "eliminate_all", "side": "ENEMY" }
  ],
  "narrative": {
    "intro": [ { "at": "start", "lines": [ { "unit_id": 1, "text": "……" } ] } ],
    "bubbles": [ { "trigger": "on_hit", "unit_id": 1, "text": "小心！" } ]
  },
  "balance_overrides": { },        // 只放允许覆盖的数值键；其余一律走公用数据
  "hooks": { "on_start": "", "on_tick": "", "on_end": "" }  // 可选，指向 levels/<level>_hook.gd 的回调名
}
```

**新增一个关卡的固定 5 步**（每一步都有守卫）

1. 建地图 `scenes/maps/<map>.tscn`：拷贝模板结构（Terrain / PropsWall / PropsFurniture / PropsPlant 四层），只画笔刷；
2. 写 `data/battles/<level>.json`，`map` 与 `grid_size` 指向该地图；
3. 在 `data/battles/_index.json` 登记（id / 名称 / 章节 / 解锁条件）—— 选关界面只读这个文件；
4. 跑 `test_level_schema`（JSON 合法 + 装配无错 + 目标可判定）与 `test_battle_scene_model`（唯一场景 / 不许 fork）；
5. 真机用 `level_id` 启动冒烟（`--quit-after 60`）。

**复用守卫（已有 / 待建）**

| 守卫 | 现状 | 作用 |
|---|---|---|
| `test_battle_scene_model` | ✅ 已有 | 生产战斗场景**唯一**；出现第二个挂 `battle_scene.gd` 的 `.tscn` 立刻红 |
| `test_resource_refs` | ✅ 已有 | 悬空引用（改名/删文件后的坑） |
| `test_level_schema` | ⬜ 待建 | 每份关卡 JSON 必须能装配、必须有 `map`/`objectives`、`grid_size` 与地图一致 |
| `test_levels_smoke` | ⬜ 待建 | 对 `_index.json` 里**每个关卡**跑一次 headless 装配 + 推进到第一个我方回合（每关 < 1s） |

| # | 任务 | 优先级 | 产出 / 验收 |
|---|---|---|---|
| T-201 | 关卡 JSON v2 schema + 装配支持（`map` / `objectives` / `narrative` / `hooks`） | 高 | `BattleScenario` 能读通 v2；`test_level_schema` 覆盖 3 份样例 |
| T-202 | `data/battles/_index.json` + 选关数据源 | 高 | 选关界面只依赖 index；缺关卡给明确提示 |
| T-203 | 地图模板场景 + 第 1 张正式地图（妖精村 150×250） | 高 | 地图可被 `level_id` 启动；不含任何战斗代码 |
| T-204 | `levels/<level>_hook.gd` 钩子契约（只读 API + 白名单回调） | 中 | hook 只能发事件/改目标进度，不能碰推进与表现 |
| T-205 | 关卡批量 smoke（每关装配 + 到我方回合） | 中 | 30 关跑完 < 60s（并行） |

---

### 二、插队 / 回合外技能：**一套模板，四步固定**

**用户定的模型**（照抄并固化）：`插队 → 转移回合权利 → 让插队角色做事 → 转交回回合权利。`

现有基础（不要另起炉灶）：

- `BattleDirector` 的行动栈 + `InterruptContext.Point`（`TURN_START` / `SHOT_RESOLVED` / `DAMAGE_DEALT` / `TURN_END`）；
- `ReactionModule`（监视）已经跑通“插入点 → 条件 → 反应行动”的链路（D-977）；
- `UnitTurnAction.needs_external_input()` 提供“等玩家/AI 输入”的阻塞点；
- `BattleSession.submit()` 是唯一提交入口。

**模板四步（唯一实现，所有插队技能共用）**

```
① Trigger   插入点命中 + 条件成立 + 配额没用完   -> InterruptQueue（同点按 priority↓ / unit_id↑ 确定性排序）
② Handoff   暂停当前动作栈，记录 suspended_unit   -> TurnHandoff.begin()（唯一能改“谁在行动”的地方）
③ Act       插队者执行一次**受限回合**（预算内动作） -> 复用 UnitTurnAction 的输入路径（玩家或 AI）
④ Return    恢复动作栈与原单位、清理临时状态      -> TurnHandoff.end()（任何异常路径也必须走）
```

**文件规划（新目录 `scripts/core/interrupt/`）**

| 文件 | 职责 | 只读/只写 |
|---|---|---|
| `interrupt_spec.gd` | 一份插队技能的数据：插入点 / 条件 id / 优先级 / 配额 / AP 预算 / 允许动作白名单 | 数据 |
| `interrupt_trigger.gd` | 条件求值（纯函数，输入棋盘+单位+事件，输出 bool） | 只读 |
| `interrupt_queue.gd` | 同一插入点多来源的确定性排序 | 只读 |
| `turn_handoff.gd` | **唯一所有者**：`suspended_unit` / `holder` / 看门狗超时 / 强制归还 | 只写 |
| `interrupt_resolver.gd` | 在 director 的插入点被调用，串起四步 | 编排 |
| `ui/battle/interrupt_presenter.gd` | 「X 插队！」提示 + 高亮 + 镜头；不阻塞逻辑 | 表现 |
| `data/interrupts/<id>.json` | 插队技能实例（见下） | 数据 |

```jsonc
// data/interrupts/cover_fire.json
{
  "id": "cover_fire",
  "label": "掩护射击",
  "point": "SHOT_RESOLVED",            // 插入点
  "priority": 100,                       // 大的先跑
  "once_per_turn": true,
  "once_per_battle": false,
  "who": { "side": "ALLY", "filter": "has_weapon" },  // 谁能插队
  "budget": { "actions": 1, "ap": 0 },  // 受限回合：1 次行动、0 AP（免费）
  "allowed": ["MAIN_FIRE", "HEAL"],      // 白名单；空 = 只允许一个“确认”动作
  "trigger": { "kind": "enemy_fired_at_ally", "radius": 6 }
}
```

**必须固化的语义（待用户确认后写进 DECISIONS 作为 R-xx）**

1. **同一时刻只有一个插队者**；插队期间原单位被挂起，`TurnHandoff` 是唯一能改 `current_unit` 的地方；
2. **插队者只做“一次动作”**（默认 AP 预算 0，即免费），做完立刻归还；`ends_turn` 一律不生效；
3. **插队不会触发新的插队**（`allow_interrupts=false` 单层），避免无限递归；
4. **失败必须归还**：插队者死亡/撤退/没有合法动作/看门狗超时 → 强制 `end()` 并打日志（§11）；
5. **可观测**：每次插队发 `INTERRUPT_BEGIN` / `INTERRUPT_END` 事件 + `[插队] X 开始/结束` 控制台日志 + HUD 一行提示；
6. **确定性**：排序只用 `priority` 与 `unit_id`，不引入随机。

**复用证明（本阶段的验收方式）**：连续实现 3 个同构技能，**只写 `data/interrupts/*.json`，不改代码**：
「掩护射击（敌人开火后反击）」「紧急治疗（队友残血时插队奶一口）」「打断（敌人移动时抢一枪）」。
任何一个需要改代码才能实现，就说明模板不够抽象，先改模板。

| # | 任务 | 优先级 | 产出 / 验收 |
|---|---|---|---|
| T-211 | `TurnHandoff`（唯一所有者 + 看门狗 + 强制归还） | 高 | 挂起/恢复 6 条断言（含异常路径） |
| T-212 | `InterruptSpec` / `InterruptTrigger` / `InterruptQueue` + 数据加载 | 高 | 同点三来源按 priority 确定性排序 |
| T-213 | `interrupt_resolver` 接进 `BattleDirector` 插入点 | 高 | 监视（现有 ReactionModule）行为不变（对拍断言） |
| T-214 | 表现层 `interrupt_presenter`（提示 + 高亮 + 镜头） | 中 | 真机截图：插队瞬间有「X 插队！」 |
| T-215 | 三个同构技能只靠数据实现（复用证明） | 高 | 三个 JSON + 零代码改动，各 8 条断言 |
| T-216 | 插队与存档：插队中途存档的语义 | 低 | 要么禁止存档（明确提示），要么可恢复 |

---

### 三、大地图（妖精村 ≈ 150×250 = 37,500 格）

> 用户 2026-11-24 提供了生成机制说明（`doc/大地图部分专题/地图非建筑部分生成机制.md`），
> 完整拆解与阶段计划见 **`doc/大地图部分专题/大地图开发任务清单.md`**（M-01 ~ M-74）。

**现状**：网格尺寸来自地图的 TileMapLayer（代码不写死）；寻路用 `AStarGrid2D`；相机与 HUD 只按 16×10 调过；**37,500 格从未压测**。

**分阶段（先量后改，禁止一上来优化）**

| 阶段 | 做什么 | 验收指标 |
|---|---|---|
| **S1 压测（先做）** | 造 150×250 空图 + 6 单位，量：建盘、`AStarGrid2D` 初始化/更新、一次 `move_range`、单帧耗时、内存 | 建盘 < 500ms；单步推进 < 16ms；`move_range` < 8ms；内存 < 300MB |
| S2 地图分块 | TileMapLayer 分 chunk（或整图但只渲染视野内）；地形按 chunk 写入 GridState | 150×250 图 60fps（低端 30fps） |
| S3 相机 | 缩放 0.5–2.0、平滑拖动、边界限制、跟随当前单位；HUD 随缩放重排 | 拖到角落不出界、不抖动 |
| S4 视野/迷雾（可选） | 只影响**表现**；规则层仍全图可算 | 关掉迷雾结果不变（对拍） |
| S5 寻路与范围 | `AStarGrid2D.region` 局部更新、`jump` 参数、move_range 缓存与增量失效 | 单次寻路 < 5ms；范围重算 < 8ms |
| S6 存档 | 只存单位 + 地形 diff，不存 37,500 格 | 关卡存档 < 200KB |

**已知风险与对策**

| 风险 | 对策 |
|---|---|
| `move_range` 全图 BFS 爆炸 | 先把范围限制在 SPEED×2 半径内（规则层可接受），必要时分帧计算 |
| 37,500 格一次绘制掉帧 | chunk + `visible_rect` 裁剪；道具层分块 |
| 单位视图过多 | 视口外不创建 `UnitView`；按需回收 |
| 相机缩放到 0.5 时像素图糊 | 最近邻过滤 + 缩放步进 0.25；必要时按 zoom 切贴图 mip |
| 内存 | 地形用 `PackedByteArray`，单位用对象池 |

| # | 任务 | 优先级 | 产出 / 验收 |
|---|---|---|---|
| ~~T-221~~ | ~~150×250 压测探针~~ | — | ✅ **已完成（2026-11-24）**：`BIGMAP_REPORT.md`。结论：建盘 3.08ms / AStar 初始化 35.1ms / 单次寻路 0.049ms 都够用；**但 `MoveRange.compute` 实测 977.5ms** |
| ~~T-222~~ | ~~`MoveRange` 改一次 BFS~~ | — | ✅ **已完成（2026-11-24）**：150×250 **977.5ms → 2.3ms**；`test_move_range_bfs` 1,440 项等价性全绿；真机 10 局带动画对局见 `_verify_10games`（临时脚本，结果见 DECISIONS A-58） |
| T-222 | 地图分块 + 渲染裁剪 | 高 | 压测达标（60fps） |
| T-223 | 大地图相机（缩放/拖动/跟随/边界） | 高 | 真机截图 3 张（近/中/远） |
| T-224 | 寻路优化（region/jump/缓存） | 中 | 单次寻路 < 5ms |
| T-225 | 存档体积方案（地形 diff） | 低 | < 200KB |

---

### 四、三件事的执行顺序（建议）

```
T-221 压测（1 批）  ->  若达标：T-203 妖精村地图 + T-201/202 关卡数据 v2  ->  第一张正式关卡
                              \-> 若不达标：T-222 分块 / T-224 寻路（先修再画图）
T-211/212/213 插队模板（3 批）  ->  T-215 三个同构技能（复用证明）
```

> 顺序理由：大地图决定“关卡能不能做大”，插队模板决定“技能能不能批量加”；两者都必须在关卡量产前定型。

## 技术债登记（本轮发现并已修的）

| 编号 | 问题 | 状态 |
|---|---|---|
| G-1 | 移动 AP 从未扣过（`ApEconomy.move_cost` 0 调用点，单位可无限免费移动） | ✅ 已修（D-903） |
| G-2 | 换弹没有 Action（只有 `reload_cost` 与 `WeaponState.reload()`） | ✅ 已修（D-903） |
| G-3 | `TurnManager.maybe_auto_end_turn()` 是死代码 | ✅ 已删（D-903） |
| G-4 | 倒地倒计时从未 roll（`enter_downed` 只有测试在调用，倒地者永远停在倒计时 0） | ✅ 已修（D-906） |

**已立项、未修**（2026-11-22 第六轮）：

| 编号 | 问题 | 状态 |
|---|---|---|
| ~~TECH-01~~ | ~~`battle_scene.gd` 1169 行~~ | ✅ 已修（D-971：拆成 6 个组件，场景 357 行） |
| ~~UI-16b~~ | ~~多格障碍没有占地声明~~ | ✅ 已修（D-970：声明表 + 双层读取） |

---

## BLOCKED

| # | 任务 | 卡在什么 |
|---|---|---|
| B-001 | *（无）* | 当前没有阻塞项 |

---

## 2026-11-25 完成登记

| 编号 | 任务 | 结果 |
|---|---|---|
| T-222 | MoveRange 改一次 BFS | 977.5ms → 2.3ms；等价性 1,440 项；10 局带动画对局 50 项 |
| P3-M32~M36 | MapData / MapLoader / MapView / 场景接入 / 导入测试 | 旧关卡路径不变；220×180 载入 23ms |
| P5-M51 | 相机 | 缩放 0.5–2.0、右键/拖拽、边界、跟随；`test_camera` 19 项 |
| P4-M41 | 编辑器骨架 | 画布 pan/zoom、素材面板、尺寸、导出 |
| P4-M42 | 多格家具还原 | 46 件（36 件多格），composed preview |
| P4-M43 | 区域/湖笔刷 + 一键生成 | `paintToLabel` + `generateMap`，与 Node 算法同源 |
| P4-M44 | 手绘层 | 墙/草/树/碎石/污渍笔刷 + 橡皮 + 撤销 |
| P4-M45 | 导出 | 完整地图 JSON（palette + 6 层 RLE + props），Godot 直接载入 |
| P4-M48（部分） | 参数面板 | 种子/色差/抖幅/水宽/簇大小 |
| 追加 | 门页签与 32×32 烘焙、污渍页签、树单格、水体底色、拖拽工具 | 全部完成 |

| 追加（2026-11-25 晚） | 出生格与单位关联 + 地图导入/导出 | 6 个单位名册、点选放置、导出关卡 JSON、导入地图恢复 |
| 追加2（2026-11-25 晚） | P1-1 单位/技能契约、P1-2 存档契约 | 元素/3 技能元数据/阿廖莎 NPC；SaveData/SaveStore + 槽位隔离与坏档拒绝 |
| 追加3（2026-11-25 晚） | P1-3/P1-4 关卡 v2 契约 + 妖精村关卡1 三波数据 | LevelContract（地图/编队来源/必需单位/波次位阶）+ 4 个占位敌人 |

**下一步**：M-71~M-74（妖精村区域规划、生成与手修、关卡数据、总验收）。

---

## 2026-11-26 登记

| 编号 | 任务 | 状态 |
|---|---|---|
| P1-1 | 单位/技能契约（元素 + 3 技能元数据 + 阿廖莎 NPC） | 完成 |
| P1-2 | 存档契约 SaveData / SaveStore | 完成 |
| P1-3 | 关卡 v2 契约 LevelContract | 完成 |
| P1-4 | 妖精村关卡1 三波数据 + 占位敌人 | 完成 |
| P2-1 | PartyBuilder（阿廖莎自动/沃雅妮莎必选） | 完成 |
| P2-2 | 选人界面（小人网格、六栏位编辑器、立绘侧栏） | 完成 |
| P2-3 | 主页选关（流程图扩展接口 CampaignGraph） | 完成 |
| P4-1 | 波次底层 WaveDirector（start / wave_cleared / turn） | 完成 |
| P4-2 | 编辑器波次添加器 + 阵营工具 | 完成 |
| P4-3 | 波次适配器（真正刷单位） | 待做 |
| P4-4 | 妖精村手绘 + 敌方出生格 | 待做（明天） |
| P3 | 台词数据 + 气泡 UI + 触发引擎 | 待做 |

---

## 2026-11-26 深夜登记

| 编号 | 任务 | 状态 |
|---|---|---|
| P0-1 | core 精简 P1：契约/数据下沉 systems（9 文件 / 1,057 行） | 完成 |
| P0-2 | core 精简 P2：装配解释下沉 systems/assembly；attribute_set 迁 systems/combat | 完成 |
| P0-3 | 10 局 3v3 流程对拍（重构前后 SHA256/终态/决策一致） | 完成（61 项） |
| P0-4 | 架构守卫：依赖方向 + shared 零出边 + 粒度告警 + 新文件必须有测试 | 完成 |
| P4-3 | 波次适配器（真正刷单位） | 待做 |
| P4-4 | 妖精村手绘 + 敌方出生格 | 待做（明天） |
| P3 | 台词数据 + 气泡 UI + 触发引擎 | 待做 |

---

## 2026-11-27 登记

| 编号 | 任务 | 状态 |
|---|---|---|
| E-01 | 单位与出生格：六页签 + 内部滚动 | 完成 |
| E-02 | 出生格显示单位中文名 | 完成 |
| E-03 | 选中工具 + 格子对象列表 + 单项删除 | 完成 |
| E-04 | 编辑器源文件拆分（editor_src） | 暂缓（生成物不拆；模板到 ~1,500 行再拆） |

---

## 2026-11-27 晚登记

| 编号 | 任务 | 状态 |
|---|---|---|
| E-05 | 墙自动连接（同材质、alpha 边缘建 mask、擦除重算） | 完成 |
| E-06 | 黑底墙图透明化 + 可复用脚本 | 完成 |
| E-07 | 笔刷默认 1 格 | 完成 |
