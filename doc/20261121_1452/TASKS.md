# TASKS.md — 任务看板

> 更新时间：**2026-11-21（第二轮收尾）**
> 状态定义：
> - **DONE** — 已完成且通过验证
> - **DOING** — 正在进行
> - **TODO** — 已确认要做，未开始
> - **BLOCKED** — 被某个未决问题卡住（必须写明卡在哪）
>
> 当前：**DOING = T-002 收尾（玩家操作）** —— 手绘地图、地图→棋盘、3v3 自动演示均已完成；
> 下一步做「选中 / 移动范围 / 目标选择 / 技能栏」。历史记录（本轮起点）：
> [教程_TileMap入门.md](教程_TileMap入门.md)），完成后 Agent 接手正式 BattleScene。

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
| D-907 | 建立版本管理 | Gitee 私有仓库 + 基线标签 `v0.1.0-combat-core` | — | `3101c20` |

---

## DOING

| # | 任务 | 卡在哪 | 下一步 |
|---|---|---|---|
| **T-002** | **战斗场景 + 棋盘可视化** | 已完成：① 用户手绘 16×10 地图（160 格，4 种地形）② 材质压到 32×32 实现无缝 ③ `battle_3v3.tscn` 跑通「手绘地图 → GridState → AI 对 AI」自动演示 | 剩余：**玩家操作**（选中/移动范围/目标选择/技能栏含结束回合·等待·换弹）、回合轴与伤害飘字等反馈 |
| T-002a | 手绘地图 → 逻辑棋盘 | ✅ 完成 | `TileMapBoardBuilder`：TileMapLayer 一次性读成 GridState（贴图名映射 + 负坐标平移），`test_battle_board_builder` 18 项 |
| T-002b | 3v3 自动演示（AI vs AI） | ✅ 完成 | `scenes/battle/battle_3v3.tscn` + `data/battles/skirmish_3v3_arena.json`；实测 6 回合打完（defeat），单位/血条/倒地/阵亡/HUD 均可见 |

---

## TODO

| # | 任务 | 优先级 | 说明 |
|---|---|---|---|
| T-003 | **叙事系统（台词气泡）** | 中 | 订阅 `LINE_TRIGGER` / `UNIT_DOWNED` / `UNIT_DIED`；触发条件进配置。开工前需定「订阅 BattleEvent 还是新增 EventBus」 |
| T-101 | `HEDIFF_TICK` / `DAMAGE_DEALT` **插入点**真正产生 | 中 | 目前 `BattleEvent.Kind.DAMAGE_DEALT` 会发事件，但同名的 `InterruptContext.Point.*` **插入点**仍只有常量预留 |
| T-102 | 剧情化敌人撤退 | 低 | `TurnManager` 需要 `begin_retreat` 的剧情入口 + 朝地图边缘寻路；不计战功、不算击杀 |
| T-103 | 反应模块的注册方式 | 中 | 目前是代码注册；应按 A-04 改为「角色配置 JSON + 武器装备」共同决定 |
| T-105 | 战斗中存档 | 中 | 各状态所有者都有 `to_dict`/`load_from_dict`，但**没有组装成存档文件**的模块 |
| T-106 | 连击的挂起流程 | 低 | `AttackResolver` 已产出 `combo_available`，但没有「请玩家选目标 → 再压一次 AttackAction」的上层实现 |
| T-107 | 三级属性被技能修改的入口 | 低 | `AttributeSet.set_resource` 已有，但还没有「技能施加修饰」的数据通道 |
| T-108 | 治疗 / 奶血 | 低 | R-15 已确认「残血可以奶，倒地只能撤」，但没有任何治疗实现 |
| T-109 | 护具与武器的实际加成 | 中 | `assign_equipment` 只存 id，没有把护具的 DEF/ARMOR 折进 `AttributeSet` |
| T-110 | **AI v2** | 中 | v1 已跑通；v2 方向：掩体偏好权重、换弹时机、副武器、连击、按角色配置装配反应模块 |
| T-111 | AI 的「移动后开火」组合 | 低 | v1 是「能打就打、打不到才移动」，没有「为了更好的射击位置放弃当前这次射击」的评估 |

---

## 技术债登记（本轮发现并已修的）

| 编号 | 问题 | 状态 |
|---|---|---|
| G-1 | 移动 AP 从未扣过（`ApEconomy.move_cost` 0 调用点，单位可无限免费移动） | ✅ 已修（D-903） |
| G-2 | 换弹没有 Action（只有 `reload_cost` 与 `WeaponState.reload()`） | ✅ 已修（D-903） |
| G-3 | `TurnManager.maybe_auto_end_turn()` 是死代码 | ✅ 已删（D-903） |
| G-4 | 倒地倒计时从未 roll（`enter_downed` 只有测试在调用，倒地者永远停在倒计时 0） | ✅ 已修（D-906） |

---

## BLOCKED

| # | 任务 | 卡在什么 |
|---|---|---|
| B-001 | *（无）* | 当前没有阻塞项 |
