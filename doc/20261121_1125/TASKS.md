# TASKS.md — 任务看板

> 更新时间：**2026-11-21**
> 状态定义：
> - **DONE** — 已完成且通过验证
> - **DOING** — 正在进行
> - **TODO** — 已确认要做，未开始
> - **BLOCKED** — 被某个未决问题卡住（必须写明卡在哪）
>
> 当前：**DOING 为空** —— 本轮处于阶段性收尾，等用户指示下一阶段。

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

### 阶段 1：公式层

| # | 任务 | 产出 | 断言 |
|---|---|---|---|
| D-101 | 闪避率公式 | `combat/evasion.gd` | 12 |
| D-102 | 命中率公式（含武器距离曲线） | `combat/hit_chance.gd` | 17 |
| D-103 | 伤害链 / 碎甲 / 护盾分摊 | `combat/damage.gd` | 10 |
| D-104 | 平衡参数集中化 | `data/combat/balance.json` | — |
| D-105 | 士气公式（撤退概率、三段损失） | `combat/will_events.gd` | 13 |
| D-106 | 护盾合并语义（8 个用例） | `combat/shield.gd` | 11 |
| D-107 | 行动轴排序 | `core/turn_order.gd` | 6 |
| D-108 | 两套距离度量 | `shared/board_metrics.gd` | 13 |
| D-109 | AP 代价模型 | `core/ap_economy.gd` | 39 |

### 阶段 2：棋盘与视线

| # | 任务 | 产出 | 断言 |
|---|---|---|---|
| D-201 | 格子类型 | `shared/cell_kind.gd` | 12 |
| D-202 | 棋盘状态唯一所有者（可序列化） | `core/grid_state.gd` | 26 |
| D-203 | Bresenham 视线 | `combat/combat_line_of_sight.gd` | 10 |
| D-204 | 可选中性与掩体加成 | `combat/targeting.gd` | 17 |

### 阶段 3：属性、Hediff、单位

| # | 任务 | 产出 | 断言 |
|---|---|---|---|
| D-301 | 三层属性 + 三种修饰聚合 | `core/attribute_set.gd` | 29 |
| D-302 | 可存档确定性 RNG | `systems/rng/deterministic_rng.gd` | 19 |
| D-303 | Hediff 定义 / 实例 / 注册表 | `combat/hediff_*.gd` | — |
| D-304 | 单位状态唯一所有者 | `core/unit_state.gd` | 51 |
| D-305 | Hediff 数据（燃烧 / 蹲伏×2） | `data/hediffs/*.json` | 17 |

### 阶段 4：武器与开火

| # | 任务 | 产出 | 断言 |
|---|---|---|---|
| D-401 | 武器定义 / 实例 / 注册表 | `combat/weapon_*.gd` | 31 |
| D-402 | 平衡参数的强类型视图 | `combat/combat_balance.gd` | — |
| D-403 | 一次开火的完整编排 | `core/attack_resolver.gd` | 40 |
| D-404 | 武器数据（弓 / 狙击 / 三连发 / 剑） | `data/weapons/*.json` | — |

### 阶段 5：回合外行动

| # | 任务 | 产出 | 断言 |
|---|---|---|---|
| D-501 | 行动基类与插入点 | `core/battle_action.gd`、`interrupt_context.gd` | — |
| D-502 | 行动栈调度器 | `core/battle_director.gd` | 19 |
| D-503 | 逐格移动行动 | `core/move_action.gd` | — |
| D-504 | 反应模块基类（三档 AP 政策） | `core/reaction_module.gd` | 13 |
| D-505 | 监视模块（真开火） | `core/overwatch_module.gd` | 19 |

### 阶段 6：回合流转与编排

| # | 任务 | 产出 | 断言 |
|---|---|---|---|
| D-601 | 大回合 / 行动轴 / AP / 等待 / 胜负 | `core/turn_manager.gd` | 44 |
| D-602 | 事件类型定义 | `core/battle_event.gd` | — |
| D-603 | 回合三阶段动作 | `turn_start_action.gd`、`unit_turn_action.gd`、`turn_end_action.gd` | — |
| D-604 | 开火行动 | `core/attack_action.gd` | — |
| D-605 | 士气目击广播 | `core/will_broadcaster.gd` | 5 |
| D-606 | 编排层（B 方案驱动器） | `core/battle_session.gd` | 42 |
| D-607 | 端到端验证（互射 + 监视插队） | `tests/test_battle_session.gd` | 42 |

### 阶段 7：架构治理

| # | 任务 | 产出 |
|---|---|---|
| D-701 | 消除 `core ↔ combat` 双向依赖 | 新建 `scripts/shared/`，移动 3 个文件 |

### 阶段 8：文档

| # | 任务 | 产出 |
|---|---|---|
| D-801 | 阶段总结 | `doc/20261121_1125/` 下 8 份文档 |

---

## DOING

*（空）*

---

## TODO

### 下一阶段（用户指定顺序）

| # | 任务 | 优先级 | 说明 |
|---|---|---|---|
| T-001 | **敌人 AI（简单规则版）** | 高 | 就近找掩体 / 打低血 / 最近射击 / 有 LoS 就开监视。只产出 `BattleAction` 交给 `submit()`。验收：headless 3v3 双方 AI 自动打完并输出战报 |
| T-002 | **战斗场景 + 棋盘可视化** | 高 | 格子/掩体/单位绘制、选中、范围高亮、目标选择、技能栏（含「结束回合 / 等待」）。表现层驱动循环 `await` |
| T-003 | **叙事系统（台词气泡）** | 中 | 订阅 `LINE_TRIGGER` / `UNIT_DOWNED` / `UNIT_DIED`；触发条件进配置 |
| T-004 | **接 `AStarGrid2D`** | 中 | `GridState` → solid 格同步；**改障碍后必须 `update()`**；必须验证「有障碍/无路径」 |

### 技术债 / 补充

| # | 任务 | 说明 |
|---|---|---|
| T-101 | `HEDIFF_TICK` / `DAMAGE_DEALT` 插入点真正产生 | 目前只有常量预留，尚未在 `TurnStartAction` / `AttackAction` 里开放 |
| T-102 | 剧情化敌人撤退 | `TurnManager` 需要 `begin_retreat` 的剧情入口 + 朝地图边缘的寻路；**不计入战功、不算击杀** |
| T-103 | 反应模块的注册方式 | 目前是代码注册；应按 A-04 改为「角色配置 JSON + 武器/装备」共同决定（a+c） |
| T-104 | 角色配置加载器 | 目前只有 `data/units/layla.json` 示例，没有 roster 管理 |
| T-105 | 战斗中存档 | 各状态所有者都已有 `to_dict`/`load_from_dict`，但**没有把它们组装成存档文件**的模块 |
| T-106 | 连击的挂起流程 | `AttackResolver` 已产出 `combo_available`，但**没有上层实现「请玩家选目标 → 再压一次 AttackAction」** |
| T-107 | 三级属性被技能修改的入口 | `AttributeSet.set_resource` 已有，但还没有「技能施加修饰」的数据通道 |
| T-108 | 治疗 / 奶血 | R-15 已确认「残血可以奶，倒地只能撤」，但**没有任何治疗实现** |
| T-109 | 护具与武器的实际加成 | `assign_equipment` 只存 id，**没有把护具的 DEF/ARMOR 折进 `AttributeSet`** |

---

## BLOCKED

| # | 任务 | 卡在什么 |
|---|---|---|
| B-001 | *（无）* | 当前没有阻塞项 |

> 说明：上一轮曾有一项「BURST 逐发原子步」待定，用户已明确
> **整次开火就是一个原子步、多发之间不插队**（R-09），因此该项**已关闭、不再需要**。
