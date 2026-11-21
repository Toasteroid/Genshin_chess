# ARCHITECTURE.md — 模块边界与依赖方向

> 本文档描述 `Genshin_chess` 战斗核心在 **2026-11-21** 这次阶段性开发后的架构。
> 与 `AGENTS.md` §3 / §8 的红线一一对应，任何违反都需要先改本文档再改代码。

---

## 1. 分层总览

```
┌─────────────────────────────────────────────────────────────────────┐
│  表现层（尚未实现）                                                   │
│  UI / 气泡 / 动画 / 场景                                             │
│  · 从 BattleSession.drain_events() 取事件                             │
│  · 自己 await 动画与台词气泡，逻辑层不等                              │
└───────────────────────────────┬─────────────────────────────────────┘
                                │ 只读事件 + 调 advance()/submit()
┌───────────────────────────────▼─────────────────────────────────────┐
│  逻辑层 · 编排（core）                                                │
│  BattleSession ── 只按顺序压栈，不含任何战斗规则                       │
└───┬─────────────┬─────────────┬─────────────┬───────────────────────┘
    │             │             │             │
    ▼             ▼             ▼             ▼
┌────────┐  ┌──────────┐  ┌──────────┐  ┌──────────────┐
│TurnMgr │  │Director  │  │GridState │  │UnitState × N │
│回合/AP │  │行动栈    │  │棋盘状态  │  │单位状态      │
└────────┘  └────┬─────┘  └──────────┘  └──────────────┘
                 │ poll(插入点)
                 ▼
        ┌──────────────────┐
        │ ReactionModule×N │  监视 / 借机攻击 / 矛墙反击 / 结阵…
        └────────┬─────────┘
                 │ 调用纯公式
                 ▼
┌─────────────────────────────────────────────────────────────────────┐
│  逻辑层 · 子系统（systems/combat、systems/rng）                        │
│  命中 / 闪避 / 伤害 / 护盾 / 士气 / Hediff / 武器 / 视线 / 可选中性     │
│  全部是**纯函数**或**无状态数据容器**                                  │
└───────────────────────────────┬─────────────────────────────────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────────┐
│  数据层叶子（shared）                                                 │
│  config_loader / cell_kind / board_metrics —— 零出边                  │
└─────────────────────────────────────────────────────────────────────┘
```

---

## 2. 依赖方向（硬性）

合法方向只有一个：

```
shared  ←  systems/*  ←  core
```

| 模块 | 允许依赖 | 禁止依赖 |
|---|---|---|
| `scripts/shared/` | **无**（零出边） | 任何项目内脚本 |
| `scripts/systems/rng/` | 无 | 任何项目内脚本 |
| `scripts/systems/combat/` | `shared/` | `core/`、`ui/`、`systems/narrative/` |
| `scripts/core/` | `shared/`、`systems/combat/`、`systems/rng/` | `scripts/ui/` |

### 为什么 `shared/` 必须存在

开发中途曾经出现过 **`core ↔ combat` 双向依赖**：`combat/targeting` 需要 `core/cell_kind`，
而 `core/unit_state` 需要 `combat/hediff_instance`。虽然文件级没有成环，
但模块级已经双向，后续加功能会越缠越紧。

处理方式：把「谁都要用、自己不依赖任何人」的三个模块抽到 `scripts/shared/`：

| 文件 | 原位置 | 现位置 |
|---|---|---|
| `config_loader.gd` | `core/` | `shared/` |
| `cell_kind.gd` | 曾短暂放在 `combat/` | `shared/` |
| `board_metrics.gd` | `core/` | `shared/` |

移完后 `combat → core` 的边归零，依赖图变成有向无环的 `shared ← combat ← core`。

> 因为三者在 Godot 里都用 `class_name` 全局注册，移动文件对引用**零改动**，
> 只改了 6 处 `preload` 路径（5 个测试 + 1 个加载器）。

### 当前依赖清单

```
core/attack_resolver      → systems/combat/{evasion, hit_chance, damage, targeting}
core/unit_state           → systems/combat/{damage, shield, hediff_instance}
core/will_broadcaster     → systems/combat/targeting
core/overwatch_module     → systems/combat/{weapon_state, combat_balance, targeting}
core/battle_session       → core/*（同模块）
core/turn_start_action    → systems/combat/will_events
core/attack_action        → core/attack_resolver
systems/combat/*          → shared/*
systems/combat/hediff_registry  → shared/config_loader
systems/combat/weapon_registry  → shared/config_loader
systems/combat/combat_balance   → shared/config_loader
systems/combat/targeting        → shared/cell_kind
core/grid_state           → shared/cell_kind
core/attack_action        → shared/board_metrics
```

**反向边：无。环：无。**

---

## 3. 状态所有权（AGENTS.md §8.3）

每份可变状态只有一个所有者。

| 状态 | 所有者 | 修改入口 |
|---|---|---|
| 格子类型、格子占用 | `GridState` | `set_cell_kind` / `place_unit` / `remove_unit` |
| 单位 HP / AP / WILL / 护盾 / Hediff / 倒地 / 撤离 | `UnitState` | `apply_damage` / `set_ap` / `change_will` / `apply_hediff` / `enter_downed` … |
| 属性基础值与修饰源 | `AttributeSet` | `set_base` / `set_modifier` / `remove_modifier` |
| 大回合号、行动轴、AP 刷新时机 | `TurnManager` | `begin_round` / `end_turn` / `wait` / `add_unit_late` |
| 行动栈、插入点调度 | `BattleDirector` | `push` / `register_source` |
| 战斗事件队列、回合阶段指针 | `BattleSession` | `advance` / `submit` / `drain_events` |
| 随机流 | `DeterministicRng` | `set_seed` / `roll_*` |

**`BattleSession` 明确不拥有**：棋盘、单位、回合状态 —— 它只持有「事件队列 + 阶段指针 `_phase`」。
这是它能保持「不含规则」的前提。

---

## 4. 回合外行动（反应）的模块化

这是本作与 XCOM 最大的结构差异：**有大量自身回合之外的行动，且可以发生在任何时刻**。
因此战斗流程**不是**「我方阶段 → 敌方阶段」的状态机，而是**行动栈 + 插入点**。

### 三个概念

| 概念 | 职责 |
|---|---|
| `BattleAction` | 一个**可被插队**的行动。必须拆成**原子步**，`step()` 每次只做一步，返回本步之后的插入点 |
| `InterruptContext` | 原子步结束后开放的**机会窗**，带类型（`MOVE_TILE` / `SHOT_RESOLVED` / `TURN_START` …） |
| `InterruptSource` / `ReactionModule` | **中断源**。监视、借机攻击、矛墙反击、结阵反击、连携行动……全部是它 |

### 插入点一览

| 插入点 | 何时开放 |
|---|---|
| `TURN_START` | 单位回合开始（在任何持续效果结算之前） |
| `TURN_END` | 单位回合结束（出行动轴之前） |
| `MOVE_BEGIN` | 移动第一步之前 |
| `MOVE_TILE` | 每走完 1 格 |
| `MOVE_END` | 移动完成 |
| `SHOT_RESOLVED` | 一次开火结算完毕 |
| `HEDIFF_TICK` | 单个 Hediff 结算完毕（预留） |
| `DAMAGE_DEALT` | 一次伤害结算完毕（预留） |
| `ACTION_END` | 任何行动结束 |

### 插队排序

```
中断源 priority 降序  →  MOTIVE 降序  →  局内 ID 升序
```

这就是文档里「监视按 MOTIVE 降序、同值按 ID 升序」的通用形式。

### 三道保险

1. 同一中断源在同一插入点只触发一次（由来源自己维护状态）
2. 最大嵌套深度 `DEFAULT_MAX_NESTING = 8`
3. 步数预算 `DEFAULT_MAX_STEPS = 100000`

### 为什么要「先开插入点、再弹栈」

早期实现把弹栈放在开放插入点之前，导致「已完成行动 → 插入新行动」退化为 **1:1 替换**，
**嵌套深度永远不增长，深度上限形同虚设**（实测直接撞到 10 万步预算）。
正确顺序是：`step()` → 开放插入点 → **按身份**移除已完成的行动（不能弹栈顶，因为新行动已经压在它上面）。

---

## 5. 驱动器模型（B 方案）

**逻辑层不自己往前跑，而是被表现层一步一步拨动。**

```gdscript
while session.advance() != BattleSession.State.BATTLE_OVER:
    for event in session.drain_events():
        await 播这个事件            # ← await 只出现在表现层
    等待玩家输入 → session.submit(action)
```

| | 逻辑层 | 表现层 |
|---|---|---|
| 是否含 `await` | **绝不** | 是 |
| 是否知道 UI 存在 | **不知道** | 知道逻辑层 |
| 谁决定何时停顿 | 不决定 | 决定 |
| `advance()` 之间 | — | 天然存档点 |

`BattleDirector.run_until_blocked()` 返回 `IDLE / WAITING_INPUT / RUNNING`。
阻塞判定**只看栈顶**：下层 `UnitTurnAction` 在等玩家时，玩家压上来的行动仍然先跑。

**叙事台词不占行动栈**：逻辑层只发 `BattleEvent.LINE_TRIGGER`，要不要停顿、停多久、能否点掉，全由表现层决定。

---

## 6. 场景 / 脚本职责（现状）

| 目录 | 现状 | 职责 |
|---|---|---|
| `scripts/shared/` | 3 个文件 | 零依赖叶子：配置读取、格子类型、双距离度量 |
| `scripts/systems/combat/` | 13 个文件 | 纯战斗公式 + 武器/Hediff 定义与状态 + 视线/可选中性 |
| `scripts/systems/rng/` | 1 个文件 | 可存档的确定性随机流 |
| `scripts/core/` | 21 个战斗文件 + 2 个既有文件 | 状态所有者、回合、行动栈、反应模块、编排 |
| `scripts/ui/` | 既有 | 欢迎页 / 首页 / 存档页 / 设置页（**未接入战斗**） |
| `scripts/inventory|itemization|tooltip|equipment|vendor/` | 既有（美术资源包自带） | 与战斗无关，暂未接入 |
| `tests/` | 11 个文件 | headless 断言套件 |
| `data/combat/` | `balance.json` | 全部可调战斗参数 |
| `data/hediffs/` | 4 个文件 | Hediff 定义 + 索引 |
| `data/weapons/` | 5 个文件 | 武器定义 + 索引 |
| `data/units/` | `layla.json` | 单位配置示例 |
| `scenes/` | 仅 `scenes/ui/*` | **尚无战斗场景** |

**目前没有任何 `.tscn` 引用战斗脚本** —— 战斗核心是纯逻辑，可在 headless 下完整运行。

---

## 7. Autoload

当前 `project.godot` 的 autoload 只有：

| 名称 | 用途 | 是否允许 |
|---|---|---|
| `BetterTerrain` | 第三方地形插件 | 插件自带 |
| `_mcp_game_helper` | godot_ai 插件运行时 | 插件自带 |

**项目自己尚未新增任何 Autoload。** 按 `AGENTS.md` §8.5 白名单，后续最多允许新增
`EventBus`、`GameState`、配置加载器三类，且必须在此表登记。

---

## 8. 已知缺口

| 缺口 | 影响 |
|---|---|
| 没有敌人 AI | 无法自动打完一场战斗，只能由测试逐动提交 |
| 没有战斗场景 / 棋盘可视化 | 玩家看不到任何东西 |
| 没有叙事系统 | `LINE_TRIGGER` 事件没有消费者 |
| `HEDIFF_TICK` / `DAMAGE_DEALT` 插入点未真正产生 | 目前只有预留常量 |
| BURST 逐发插队 | **已确认为不需要**，整次开火就是一个原子步 |
