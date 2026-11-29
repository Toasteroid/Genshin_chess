# ARCHITECTURE.md — 当前模块边界

> 更新时间：2026-11-28 22:23；本快照路径 `doc/20281128_2223/`。
> 下方为历史详细架构；当前新增模块/资产以本节为准。

## 当前依赖方向

```
ui → core → systems/* → shared
```

- `core/systems` 不引用 `scripts/ui/`；
- 跨系统信号/EventBus，不新增 Autoload；
- 状态所有者：`GridState`（格/占位/门）、`UnitState`（HP/AP/Hediff）、`BattleSession`（回合/事件）；
- `WaveDirector`（systems/campaign）纯状态机；`WaveSpawner`（ui/battle 适配器）负责找格/装配/登记；
- 地图数据：`MapData`（systems/map）只解析；`MapLoader`（core）语义/占格；`MapView`（ui）只画；
- 编辑器 JS/烘焙脚本在 `game/tools`，不进游戏包；**村庄生成器**（`tools/mapgen/village.mjs`）同理；
- 波次表现：`BattleWaveBar`（ui/battle）只被 `BattleHud.set_wave_info()` 推入数据，**不读任何状态**；
  数据源是只读接口 `WaveDirector.current_wave_id()` / `WaveSpawner.alive_in_wave()` / session 敌方存活数；
- 进入战斗流程的**唯一信号**是 `BattleScene.battle_flow_started`（第一个我方回合发一次）；
  第 1 波的 `flow_start` 触发器靠它，WAVE3 剧本以后也挂这里；
- 胜负判定唯一出口 `BattleSession._check_battle_over()`；`pending_spawns` 由场景按
  `WaveDirector.remaining_wave_count()` 上报，**>0 时不判胜**（状态所有者仍是 BattleSession）；
- 分辨率策略在 `core/display_settings.gd`（配置/窗口）与 `ui/scrolling_background.gd`（背景铺满），
  引擎侧是 `project.godot` 的 `canvas_items + expand`；UI 不写死设计分辨率。

---

# ARCHITECTURE.md — 模块边界与依赖方向

> **历史部分：2026-11-24 22:55 的模块边界**（原位于 `doc/20261124_2255/`，已随快照合并到 `doc/20281128_2223/`）
>
> 本文档描述 `Genshin_chess` 战斗核心在 **2026-11-21** 阶段性开发后的架构，已按 **2026-11-23（UI-17 分层小人收口）** 更新。
> 与 `AGENTS.md` §3 / §8 的红线一一对应，任何违反都需要先改本文档再改代码。

---

## 1. 分层总览

```
┌─────────────────────────────────────────────────────────────────────┐
│  表现层（已实现 · 入口 scripts/ui/battle/，见 §9）                     │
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
│  config_loader / cell_kind / board_metrics / asset_declarations / condition_facts —— 零出边 │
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
core/attack_resolver      → systems/combat/{evasion, hit_chance, damage, targeting, peek}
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
systems/combat/peek             → shared/{cell_kind, board_metrics} + systems/combat/line_of_sight
core/grid_state           → shared/cell_kind
core/attack_action        → shared/board_metrics

core/battle_pathfinder    → core/grid_state（同模块）+ 引擎 AStarGrid2D
core/battle_scenario      → core/{grid_state, unit_state, battle_session, battle_pathfinder}
                          → systems/combat/{weapon_registry, combat_balance}
                          → shared/config_loader
core/downed_timer         → core/unit_state + systems/combat/combat_balance + systems/rng
core/reload_action        → core/{ap_economy, battle_event} + systems/combat/weapon_state
core/attack_resolver      → core/downed_timer（新增，同模块）
core/turn_start_action    → core/downed_timer（新增，同模块）
core/ai/ai_weights        → shared/config_loader
core/ai/ai_target_scorer  → core/{unit_state, attack_resolver, ap_economy}
                          → systems/combat/{combat_targeting, combat_balance}
core/ai/ai_move_planner   → core/{unit_state, battle_pathfinder, ai_target_scorer}
                          → systems/combat/combat_targeting + shared/board_metrics
core/ai/ai_brain          → core/ai/{ai_target_scorer, ai_move_planner, ai_decision}
core/ai/ai_driver         → core/{battle_session, attack_action, move_action, reload_action, overwatch_module}
                          → core/battle_scenario + core/ai/*

systems/conditions/{condition_rule, condition_eval} → shared/condition_facts
ui/battle/*               → systems/conditions（消费端，T-103 / T-108 接入）
```

**反向边：无。环：无。**

> `systems/conditions` **不认识** `UnitState`：事实快照由 core 组装后递进来，
> 所以「条件写进配置」没有换来一条 `systems → core` 的反向边（见 §10）。

---

## 3. 状态所有权（AGENTS.md §8.3）

每份可变状态只有一个所有者。

| 状态 | 所有者 | 修改入口 |
|---|---|---|
| 格子类型、格子占用 | `GridState` | `set_cell_kind` / `place_unit` / `remove_unit` |
| 单位 HP / AP / WILL / 护盾 / Hediff / 倒地 / 撤离 | `UnitState` | `apply_damage` / `set_ap` / `change_will` / `apply_hediff` / `enter_downed` … |
| **连击欠账**（R-10：欠自己一次免费射击） | `UnitState` | `grant_combo_shot` / `consume_combo_shot` / `clear_combo_shots` |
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
| `SHOT_RESOLVED` | 一次开火结算完毕（整次开火一个点，R-09） |
| `HEDIFF_TICK` | **单个 Hediff 结算完毕**（T-101 起真正产生；`payload` = Hediff id，A-15 的粒度） |
| `DAMAGE_DEALT` | **一次伤害结算完毕**（T-101 起真正产生；只在真的命中、伤害链走过时开放） |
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
| `scripts/shared/` | 6 个文件 | 零依赖叶子：配置读取、格子类型、双距离度量、**素材声明解析**（`asset_declarations`，kind 只返回字符串）、**条件事实快照 + 上下文**（`condition_facts` / `condition_context`，见 §10） |
| `scripts/systems/combat/` | 18 个文件 | 纯战斗公式 + 武器/Hediff 定义与状态 + 视线/可选中性/探身/开火诊断 |
| `scripts/systems/rng/` | 1 个文件 | 可存档的确定性随机流 |
| `scripts/systems/conditions/` | 2 个文件 | **条件语言**：规则语法校验 + 纯函数求值（A-04 的落地；见 §10） |
| `scripts/core/` | 35 个战斗/状态文件 + 2 个既有文件（`display_settings` / `timeline_runner`），共 37 个；`core/ai/` 单独 6 个 | 状态所有者、回合、行动栈、反应模块、编排、寻路、装配、蹲伏/协助撤退/悔棋 |
| `scripts/core/ai/` | 6 个文件 | AI：权重 / 决策值对象 / 目标打分 / 落点评分 / 优先级 / 驱动器 |
| `scripts/ui/` | 页面层 14 个 + `ui/battle/` **42 个** | 既有：欢迎页 / 首页 / 存档页 / 设置页；`ui/battle/`：战斗表现层（第三轮接入，见 §9）；其中 6 个是 TECH-01 拆出的**地图级通用组件**；`pawn_sprite.gd` 是 UI-17 的分层小人绘制器 |
| ~~`scripts/inventory|itemization|tooltip|equipment|vendor/`~~ | **已移出工程** | 美术资源包自带的背包示例工程，2026-11-21 整体搬到 `_vendor/inventory_pack/`（不进 git、不进 `res://`），见 §7.2 |
| `tests/` | 76 个文件 | headless 断言套件（75 套件 / 4,750 项断言，全部是 `-s` 脚本测试）；`tests/support/` 放共享测试辅助 |
| `data/combat/` | `balance.json` | 全部可调战斗参数（含 `downed` 倒地时限） |
| `data/ai/` | `weights.json` | AI 权重（新增） |
| `data/maps/` | 单文件关卡（地图 + 单位/波次/剧本）；旧 `skirmish_3v3*`、`bigmap_demo` 也在这里 |
| `data/hediffs/` | 4 个文件 | Hediff 定义 + 索引 |
| `data/weapons/` | 5 个文件 | 武器定义 + 索引 |
| `data/units/` | 6 个文件 | 一人一份（layla / linnea / sandrone / nicole / vesna / vodyanitsa），禁止多人共用一份 config；每个文件声明 `reactions` |
| `data/equipments/` | `_index.json` + 每件装备一份 | **装备**（T-109）：`slot=armor` 折属性、`slot=gear` 授予技能；见 §12 |
| `data/reactions/` | `_index.json` + 每条反应一份 | **反应（回合外行动）定义**（T-103）：插入点 / AP 政策 / 条件；谁能用由角色配置与武器定义共同决定 |
| `scenes/` | `scenes/ui/*` + `scenes/battle/*` | 战斗场景已落地：`battle`（玩家可操作，A-28）+ `battle_3v3`（AI 回归演示）+ `tilemap_lab`（手绘实验） |
| `assets/ui/pawns/` | 运行时 666 个文件（333 png + 333 `.import`，约 2.1 MB）：`preset/` + `game_char_{body,hair,headgear}/` | 六个角色的分层小人素材。**`ALL_CHARACTERS/`（3250 个 raw 素材）与 `Assets.zip` 不入库** —— 它们是烘图用的原始素材源（与 `textures/` 同类），运行时不需要；烘焙口径见 CONVENTIONS §8.5.1 |

**战斗场景（`scenes/battle/battle_3v3.tscn`）已引用 `ui/battle/*` 脚本**，
但战斗核心本身仍是纯逻辑 —— 全部 66 个套件都能在没有窗口的 headless 下跑完。

### 6.1 第二轮新增模块（寻路 / 装配 / AI / 倒地）

| 模块 | 位置 | 职责 | 不许做什么 |
|---|---|---|---|
| `BattlePathfinder` | `core/` | 包 `AStarGrid2D`，把 `GridState` 投影成寻路拓扑；`rebuild/sync_cell/sync_cells` 结尾强制 `update()` | 不修改棋盘（`place_unit` 仍由 `GridState` 独占）；不猜「谁阻挡」，由注入的 `Callable` 决定 |
| `TargetState` / `TargetShotAction` | `core/` | 靶子（可破坏道具）的状态与射击动作；状态唯一所有者是 `TargetState`，`destroyed(cell)` 是权威信号 |
| `ScriptDefinition` / `ScriptWorld` / `StoryRunner` | `systems/script/` | 剧本数据校验、只读世界接口、章节推进；**不引用 ui**，动作由场景侧执行 |
| `BattleStoryHost` / `StoryView` / `StoryWorldAdapter` | `ui/battle/` | 剧本宿主（装配+动作表+SKIP+F 交互）、表现层（背景/对话框/要求/SKIP）、世界接口的唯一实现 |
| `StoryActionPort` | `ui/battle/` | 剧本演出级动作的执行端口（spawn/move/remove/镜头/切场景）；只调 core/systems 公开 API |
| `TargetShotIntent` / `TargetPresenter` | `ui/battle/` | 靶场射击的「计划+执行+文案」与「打掉后的表现响应」；意图层与场景只做 dispatch/接线 |
| `BattleScenario` | `core/` | 读单文件关卡（`data/maps/*.json`）→ 棋盘 + 单位 + 武器实例 + 随机流；提供 `make_session()/make_pathfinder()/occupant_blocks()/lookup()` | 不含战斗规则；装配错误只记 `errors` 不崩 |
| `DownedTimer` | `core/` | 倒地倒计时的**唯一** roll 入口（4~8 来自 `balance.json`） | 不在别处再写一遍 `4~8`；敌方不倒地（R-15） |
| `ReloadAction` | `core/` | 通用技能「换弹」：1 AP、不结束回合 | 不是某个角色的技能（A-04） |
| `AiWeights` | `core/ai/` | `data/ai/weights.json` 的强类型视图 | 不认识单位 / 棋盘 |
| `AiTargetScorer` | `core/ai/` | 目标打分，**调用 `AttackResolver.preview_volley()`** | 不复制任何公式（A-13） |
| `AiMovePlanner` | `core/ai/` | 落点评分（`BattlePathfinder` + `CombatTargeting`）；**按真实 `path.size()` 过滤付不起的落点**（R-44 之后必需） | 不移动单位、不扣 AP，只给方案；切比雪夫半径只是候选范围、**不是代价** |
| `AiBrain` | `core/ai/` | 优先级编排：打 → 换弹 → 移动 → 监视 → 结束回合 | 只产出 `AiDecision`，不改状态、不造 Action |
| `AiDriver` | `core/ai/` | 决策 → `BattleAction` → `session.submit()` | 一次只提交一个行动；**不写推进循环**（循环属于表现层，A-05） |
| `AttackResolver.preview_volley` | `core/` | 与实战共用 `_prepare()` 链路的纯预判 | 不消耗随机数 / 弹药，不改状态 |

---

## 7. Autoload

当前 `project.godot` 的 autoload：

| 名称 | 用途 | 来源 | 是否允许 |
|---|---|---|---|
| `BetterTerrain` | 第三方地形插件 | 插件自带 | ✅ |
| `_mcp_game_helper` | godot_ai 插件运行时 | 插件自带 | ✅ |

**项目自身没有任何 Autoload。**（`InventorySystem` 曾作为白名单例外注册过一轮，
随示例包整体移出 `game/` 已于 2026-11-21 撤销；详见 §7.2。）

### 7.1 ~~关于白名单的两条例外~~（已撤销，保留为记录）

`AGENTS.md` §8.5 的白名单是 `EventBus` / `GameState` / 配置加载器。
本轮为修复示例包在 Godot 4.7 下的编译失败，新增了 **2 个白名单外 Autoload**，理由如下：

1. **不是「图省事」塞进去的**：这个包的 `InventoryModel` / `EquipmentModel` / `VendorInventory` /
   `ExampleShowcase` / `ExamplePlayer` / 各 `TooltipSection` 共**约 80 处**以类名直接调用
   `InventorySystem.xxx()`。这些脚本**都没有 `class_name`** —— 说明原设计就是把这套东西做成
   Autoload 单例。不注册 Autoload，就必须改写这 80 处调用（改动面远超本次任务）。
2. **与 UI 的边已经用信号断开**（A-30 后进一步收敛）：`InventorySystem` 不再引用 `ItemTooltip`，
   改为发 `tooltip_requested` / `tooltip_dismissed`；**订阅方是界面层中介**（`ExampleShowcase`），
   不是 Autoload。剩下的单向依赖只有 `界面 → InventorySystem`（只读查询），**无环、无信号回连**。

**副作用（已知，可接受）**：headless 退出时会多报 `ObjectDB instances were leaked at exit`
与 `resources still in use`（数值从 2 涨到 5 / 18 实例），这是 Autoload 常驻对象在退出时未释放的
诊断信息，不影响运行。

### 7.2 示例背包工程已整体移出 `game/`（2026-11-21）

**决定**：素材包附带的 `example/` + `scripts/{inventory,itemization,tooltip,equipment,vendor}`
+ `scenes/` 根下 6 个 `.tscn` 共 **138 个文件 / 0.18 MB**，整体搬到 `_vendor/inventory_pack/`。

**依据（实测，不是估计）**：

| 检查 | 结果 |
|---|---|
| 游戏本体场景（`scenes/ui/*`、`scenes/battle/*`）引用 | **0 处** |
| 战斗核心（`core/`、`systems/`、`ui/battle/`、`shared/`）引用 | **0 处** |
| 包外唯一触点 | 只有我们自己加的 `project.godot` Autoload 行（已删） |

**处置**：
- `_vendor/` 已写入 `.gitignore` → **不进版本库、不进 `res://` 扫描范围**；
- 上一轮对该包的架构改造（信号解耦 + `QuantityPrompt` 中介 + 场景测试）**存档为**
  `_vendor/inventory_pack/_decoupling_work.patch`（21 KB），将来真要重做背包时可复用思路与代码；
- 3 处「过期 uid → path-only」的修复随包一起移出，资源守护测试相应地从约 170 项降到 86 项。

**结论**：这个包属于「素材来源里的示例工程」，**不是本项目的代码**，也不该有项目级全局。
将来真要做背包/装备 UI 时，按 A-30 的原则**重新设计**（服务入口 + 显式注入），
而不是把这份 demo 改造成生产代码。

后续若要清理，方向是把这类「系统级全局」收敛进一个 `EventBus` + 显式注入，
但那属于跨模块重构，必须先立项再动（AGENTS §8.8）。

---

## 8. 已知缺口

| 缺口 | 影响 | 状态 |
|---|---|---|
| ~~没有敌人 AI~~ | 无法自动打完一场战斗 | ✅ 第二轮已补 v1（`core/ai/`） |
| ~~移动不扣 AP~~ | 单位可无限免费移动 | ✅ 第二轮已补（`MoveAction` 可选 `ap_cost`） |
| ~~倒地倒计时不 roll~~ | 倒地者永远不会因倒计时死亡 | ✅ 第二轮已补（`DownedTimer`） |
| 没有战斗场景 / 棋盘可视化 | 玩家看不到任何东西 | ⏳ T-002（DOING，先做 TileMap 教学场景） |
| 没有叙事系统 | `LINE_TRIGGER` 事件没有消费者 | ⏳ T-003 |
| ~~`HEDIFF_TICK` / `DAMAGE_DEALT` 插入点未真正产生~~ | 反应模块挂不上这两个时机 | ✅ 已修（T-101：Hediff 逐个结算各开一次点、一次开火伤害落定后开一次点；断言见 `test_interrupt_points`） |
| BURST 逐发插队 | **已确认为不需要**，整次开火就是一个原子步 | ✅ 关闭 |
| ~~多格障碍没有占地声明~~（32×96 当 1×1 画） | 家具视觉与判定不一致，寻路只绕 1 格 | ✅ 已修（UI-16b / A-31：`asset_declarations.json` + `build_layers`） |
| ~~`battle_scene.gd` 1169 行~~ | 改一处牵一片，违反 AGENTS §8.6 | ✅ 已修（TECH-01 / A-32：拆成 6 个组件，场景 357 行 facade） |

---

## 9. 表现层（第三层）落地

本轮第一次把「表现层」真正接上，目录 `scripts/ui/battle/`。

### 9.1 依赖方向（合法，ui 在最上层）

```
ui/battle/*  ──►  core/*  ──►  systems/combat、systems/rng  ──►  shared/*
ui/battle/tilemap_board_builder  ──►  shared/asset_declarations（只读声明表，无反向边）
（TileMapLayer、Label 等 Node 只出现在这一层）
```

**核对结果**：`core/`、`systems/` 对 `scripts/ui/` 的引用 **0 处**；反向边 0，环 0。

### 9.2 新增模块

| 模块 | 位置 | 一句话职责 | 不许做什么 |
|---|---|---|---|
| `TileMapBoardBuilder` | `ui/battle/` | TileMapLayer → GridState：**读声明表**（类型/占格）+ 多层覆盖 + 多格按锚点展开 + 负坐标平移 | 运行时不参与地形判定；不持有棋盘状态；**不硬编码任何贴图名** |
| `UnitView` | `ui/battle/` | 画一个单位（分层小人 / 圆点 + 血条 + 监视环 + 倒地 / 阵亡 + 状态图标） | 不写 `UnitState` |
| `PawnSprite` | `ui/battle/` | **纯绘制器**：5 层拼装（body/head/hair/apparel/headgear）、3 向 + 西向翻转、按朝向的逐层几何 | 不持有任何游戏状态；只吃「层路径字典」；不认识 `UnitState` 之外的东西 |
| `BattleFlow` | `ui/battle/` | 表现层推进循环，await 只在这里 | 不含战斗规则；不直接改状态；**不认识 AiDriver**（UI-01 起只认 `BattleActionSource`） |
| `BattleActionSource` | `ui/battle/` | 行动来源插口：`submit_next(...) -> bool`（true = 已压入一个行动） | 不持有状态、不推进循环 |
| `BoardInteraction` | `ui/battle/` | 世界坐标 ↔ 棋盘格的**唯一**换算处（`cell_center` / `cell_of` / `cell_at` / `cell_rect` / `screen_to_world`） | 不读 GridState、不判断可达性；屏幕换算只收 `Transform2D` 不收 Camera2D |
| `SelectionState` | `ui/battle/` | 选中状态纯值对象 + 两条静态判定（`can_select` 用 `is_active()`、`can_attack` 用 `can_be_targeted()`） | 不读棋盘、不算可达性；`clear()` 不动 `hover_cell` |
| `MoveRange` | `ui/battle/` | 一次移动的可达格 + AP 分档（`ONE_AP` / `ALL_AP`），遍历每格问 `pathfinder.steps_between` | 不新增 core API、不扣 AP；分档只认 `ApEconomy.move_cost` |
| `MoveCommit` | `ui/battle/` | 构造可提交的 `MoveAction`（注入 `spend_ap`、落格回调同步寻路拓扑） | 不判断可达性、不自己扣 AP |
| `ClickRouter` | `ui/battle/` | 纯判定「点这一格该做什么」（`CLEAR`/`SELECT_UNIT`/`TARGET_ENEMY`/`MOVE_TO`），返回 `Result` | 不改任何状态；不模拟输入即可断言 |
| `AttackPreview` | `ui/battle/` | 一次开火的预判视图：摊平 `preview_volley()` + 补 AP 是否付得起；**探身推导只在这里写一次**（R-13） | 不复制任何公式（A-21）；不改状态、不消耗随机数/弹药 |
| `AttackCommit` | `ui/battle/` | 构造可提交的 `AttackAction`（rng 用 `session.rng`、代价走 `ApEconomy`、`on_damage` 挂士气广播） | 不算公式；本轮 `allow_combo=false`（T-106 未做） |
| `RetreatMarker` | `ui/battle/` | 单位成功撤退后留在原格的 `>>` 标记（纯表现，不参与判定） | 由场景在移除单位时创建 |
| `BattleUndoButton` | `ui/battle/` | 悔棋按钮（UI-24）：`undo.png` 36×36，置灰仍可点并说明原因（A-27） | 点按钮 → 场景压 `UndoMoveAction` |
| `CrouchAction` | `core/` | 蹲伏：全 AP + 结束回合；按主武器 `shield` 特效选 Hediff；清燃烧 | 数值在 data/hediffs；状态由 UnitState 持有 |
| `AssistRetreatAction` | `core/` | 协助撤退：相邻 8 格内同阵营倒地者 → `evacuate()`（永久离场算存活） | 只调 UnitState；与 R-18 区分 |
| `UndoMoveAction` | `core/` | 撤销上一步移动：放回原格 + 还原 AP；一步完成、不开放插队点 | 不依赖 ui；状态仍由 GridState/UnitState 持有 |
| `BattleTurnBanner` | `ui/battle/` | 回合/阶段横幅（UI-14）：`ROUND_START`/`TURN_START` 弹条带后淡出；`tick(delta)` 自驱动，不阻塞推进 | 不 await；全屏 MouseIgnore |
| `TurnOrderBar` | `ui/battle/` | 左方行动轴（UI-13）：横向头部裁切头像 + 阵营边框（蓝/暗红）+ 右侧局内 UID + 当前行动者高亮 | 只读 `TurnManager.action_axis()`；不滚动 |
| `BattleFx` | `ui/battle/` | 战斗反馈（UI-12）：消费 `BattleEvent` 播飘字。**伤害数字按发**（`SHOT_RESOLVED` 一发一条，T-106），打空跳 MISS，持续伤害走 `HEDIFF_DAMAGE`；`DAMAGE_DEALT` 只作逻辑事件、**不再出数字**（避免「三发 + 一个总数」） | 不 await（tick 推进）；0 伤害不发数字（R-05）；只读事件不改状态；不猜武器 |
| `BattleInfoPanel` | `ui/battle/` | 右方信息面板（UI-10）：当前角色/选中目标两块 + 武器/装备/Hediff 可折叠 + 开火预判；`lines()` 产出文本供断言 | 只读 `UnitState`/`AttackPreview`；折叠状态不持久化 |
| `HeroPortrait` | `ui/battle/` | 当前操控角色头像（UI-09）：按「定位 + 头像名」选 256×256 素材，内部按 256 逻辑坐标绘制后整体缩放 | 只认路径不认角色；素材缺失时安静降级 |
| `VitalsBars` | `ui/battle/` | HP/WILL 双条（UI-09）：只读 `UnitState`，导出比例与文字供断言 | 不改状态；WILL 上限读 `UnitState.get_will_max()`（每角色不同） |
| `SkillCatalog` | `ui/battle/` | 技能栏的**唯一**声明处（10 项：id/图标/是否已实现/缺哪个任务）+ 纯判定 `availability()` | 不做行动、不改状态；未实现项必须带任务号 |
| `SkillSlot` | `ui/battle/` | 一个技能按钮：36×36 图标 + 视觉置灰 | **不用 `Button.disabled`**（那样点击不触发，无法满足「置灰点击要打日志」A-27） |
| `SkillBar` | `ui/battle/` | 按 `SkillCatalog` 摆 10 个按钮、按当前单位刷新可用性、转发 `skill_pressed` | 不认识任何战斗规则 |
| `SkillCommit` | `ui/battle/` | 监视 / 换弹的行动构造器（`OverwatchAction`、`ReloadAction`） | 不判断可用性（那是 SkillCatalog）、不算公式 |
| `BattleBoardView` | `ui/battle/` | 高亮画布（可达格两色 + 悬停/选中/目标描边） | 只画不读：状态全部由场景 `set_*` 推入 |
| `AiActionSource` | `ui/battle/` | 薄适配器，包 `AiDriver`；`END_TURN` 映射成 false | 不含任何决策逻辑（A-22） |
| `PlayerActionSource` | `ui/battle/` | 玩家意图队列：`push_action` / `request_end_turn` | 无待提交意图时返回 false（避免无 UI 时死锁），不猜 UI 存在 |
| `BattleHud` | `ui/battle/` | **地图级通用**：三栏 + 行动轴 + 横幅 + 技能栏 + 悔棋按钮的建与刷新 | 不认识规则、不改状态、不 await（TECH-01 抽出） |
| `BattleUnitViews` | `ui/battle/` | **地图级通用**：单位视图创建 / 位置同步（唯一 await 入口）/ 离场与 `>>` 标记 | 不改逻辑状态；视图表由宿主持有（TECH-01 抽出） |
| `BattleBoardPresenter` | `ui/battle/` | **地图级通用**：选中 / 范围 / 瞄准虚线 / 探身箭头 + 「红段 ⇔ 不合法」不变量自检 | 不算公式、不改状态（TECH-01 抽出） |
| `BattleDriver` | `ui/battle/` | **唯一推进者（S1 / A-43）**：`kick()` 单飞，已在跑只登记补跑；`is_running()` 是对外只读真值 | 不含规则、不改状态；`advance_busy` 只是它的只读镜像 |
| `BattlePresenter` | `ui/battle/` | **地图级通用**：推进一轮（`advance_once`）+ 事件播放 + 开火时间轴（**全项目 await 集中点**） | 不决策、不改状态；不自己做并行保护（那是 driver 的职责） |
| `BattleIntents` | `ui/battle/` | **地图级通用**：点击 / 技能分发 / 意图→`BattleAction` / 协助撤退 / 输入路由 | 不算公式、不直接改状态（TECH-01 抽出） |
| `BattleUndoController` | `ui/battle/` | **地图级通用**：悔棋（只留一步、位置与 AP 一起还原） | 不直接改 GridState（走 `MoveCommit.build_undo`）（TECH-01 抽出） |

### 9.3 场景树现状（`scenes/battle/`）

```
battle_3v3 (Node2D, battle_3v3_scene.gd)
├── Terrain      (TileMapLayer，用户手绘 16×10 地图)
├── UnitLayer    (Node2D，运行时挂 UnitView)
├── BattleHUD    (CanvasLayer → Info: Label)
├── Camera2D     (position 256,160 / zoom 2)
└── BattleFlow   (运行时 add_child，逻辑层驱动者)
```

```
tilemap_lab (Node2D)   ← 用户手绘 + 试画的实验场景，保留作用法参考
├── Ground  (TileMapLayer)
└── Camera2D
```

### 9.4 数据流（单向）

```
JSON 部队配置 ──BattleScenario──► UnitState / WeaponState
手绘 TileMapLayer ──TileMapBoardBuilder──► GridState（棋盘唯一所有者）
                                    │
                        TurnManager / BattleSession / AiDriver
                                    │ BattleEvent 队列
                                    ▼
                        BattleFlow（表现层 await）──► UnitView / HUD
```

### 9.5 状态所有权（未变）

本轮**没有**新增可变状态的所有者：棋盘仍是 `GridState`，单位仍是 `UnitState`，
回合仍是 `TurnManager`，行动栈仍是 `BattleDirector`，事件队列仍是 `BattleSession`。
新增的 `UnitView` / `BattleFlow` **只读**这些状态。

---

## 10. 条件语言（角色技能 / 触发条件 / 台词共用的判定层）

> 2026-11-23 用户定案（方案 C 的分层组合 + 用户补强「跨单位事实」）。要解决的问题：角色技能的
> 触发条件五花八门（「血量低于 X%」「士气低于 X」「某角色技能开启时」「受击时」…），若每条都写成
> core 里的 `if`，20 个角色就会散出 60~100 个分支。改成「**条件写配置、代码只有一份求值器**」。

### 10.1 三层与依赖边（无反向边）

```
data/（角色 / 装备 / 台词的条件都写在这里）
   ↓ 读取
systems/conditions/{condition_rule, condition_eval}   纯函数：规则校验 + 求值
   ↑ 上下文（三个角色槽位 + 事件上下文）
shared/condition_context.gd                            self / source / target + 事件
shared/condition_facts.gd                             单个单位的事实快照（零出边）
   ↑ 由 core 组装
core/condition_facts_builder.gd        （**待 T-103 接入**）UnitState/GridState/InterruptContext → 快照
                                      现状：只有测试在手工组快照，core 还没有消费点
```

- `systems/conditions` **不认识** `UnitState`（事实由 core 递进来），所以「条件写进配置」没有换来
  一条 `systems → core` 的反向边；
- `ui` 可以自己组上下文（`ui → core` 合法），因此「技能按钮能不能点」这类判定**不需要 core 参与**。

### 10.2 闭集 5 原语 + 一个可选的 target 列

| 原语 | 写法 |
|---|---|
| 比较 | `{"fact":"hp_ratio","op":"<=","value":0.30}` |
| 跨单位比较 | `{"fact":"hp_ratio","target":"target","op":"<=","value":0.30}` |
| 存在 | `{"hediff":"burning"}` |
| 与 / 或 / 非 | `{"all":[…]}` / `{"any":[…]}` / `{"not":{…}}` |

没有循环、没有变量、不能调用函数。**新增一种条件 = 改 JSON（0 行代码）**；
只有新增一种「事实」才需要动代码（词表一行 + `value_of` 一行），增长是线性的、可枚举的。

**target 是词表的一列，不是新原语**（2026-11-23 用户补强）：条件经常同时在说两个单位，
所以事实快照按槽位分开，规则用可选字段指名看谁，缺省 `self`：

| 槽位 | 含义 | 典型写法 |
|---|---|---|
| `self`（默认） | 这条规则/技能/台词的**主人** | `{"fact":"hp_ratio","op":"<","value":0.3}` |
| `source` | 事件的**施动者**（谁开的技能、谁打的人） | `{"fact":"on_overwatch","target":"source","op":"==","value":true}` |
| `target` | 事件的**对象**（被打的人、技能的目标） | `{"fact":"hp_ratio","target":"target","op":"<=","value":0.3}` |

「某角色技能开启时」的完整写法（事件类 fact 不带 target，单位类带 target）：

```json
{"all": [
  {"fact": "event_kind", "op": "==", "value": "ACTION"},
  {"fact": "skill_id",   "op": "==", "value": "overwatch"},
  {"fact": "on_overwatch", "target": "source", "op": "==", "value": true}
]}
```

槽位可以缺失（`null`）：引用缺失槽位的规则判 `false`，不会误触发。

### 10.3 事实词表（唯一真相 = 两个常量）

**单位事实**（`ConditionFacts.VOCABULARY`，21 项，**可带 target**）：

| 组 | fact |
|---|---|
| 生命 | `hp` `hp_max` `hp_ratio` `hp_missing` |
| 士气/资源 | `will` `will_max` `will_ratio` `ap` `ap_max` `ap_ratio` `shield` `armor` `def` |
| 状态 | `is_active` `is_downed` `is_dead` `is_crouched` `on_overwatch` `is_retreating` `is_self` `is_ally` |

**事件事实**（`ConditionContext.EVENT_VOCABULARY`，5 项，**不接受 target**）：

| fact | 说明 |
|---|---|
| `event_kind` | 取值 = `BattleEvent.kind_name()`（DAMAGE / DOWNED / DIED / ACTION / LINE …） |
| `damage` | 本次事件的伤害量 |
| `is_kill` | 本次事件是否导致死亡 |
| `skill_id` | 本次行动/技能 id（"某角色技能开启时"用它） |
| `hediff_id` | 本次结算的 Hediff id |
| `interrupt_point` | 本次判定的插入点名（`InterruptContext.point_name()`，如 `MOVE_TILE`）。**与 `event_kind` 分开**：一个是插入点、一个是战斗事件 |

比例类是**派生值**（`hp/hp_max`，clamp 到 [0,1]，分母为 0 → 0），不另存字段（避免两份真相）。
`is_self` / `is_ally` 是**相对 `self`** 填好的标记，跨单位条件不用自己算阵营。

### 10.4 四条刻意的判定口径

1. **配置写错 ≠ 命中**：规则非法 → `push_error` 且返回 `false`（不静默通过，A-27 的同一条口径）；
2. **槽位缺失 ≠ 命中**：规则指向的 target 槽位为 `null` → `false`
   （「敌人的血量低于 30%」在只有自己的上下文里不会误触发）；
3. **事实缺失 ≠ 命中**：没有事件上下文时事件类 fact 视为缺失 → `false`
   （「受击时触发」的技能不会在「按钮能不能点」的判定里误触发）；
4. **类型不匹配 ≠ 命中**：布尔拿去做大小比较 → `false`（校验期也会报错）。

### 10.5 三个消费点与接线成本

| 消费点 | 判定位置 | core 改动 |
|---|---|---|
| 主动技能按钮可用性 | `ui/battle/skill_catalog` 组上下文（`ConditionContext.single()`）→ `ConditionEval.matches` | **零** |
| 事件驱动技能（受击/技能开启/回合开始） | `ReactionModule.poll()` 的闸门链里那条 `conditions_met()`（**已落地，T-103**） | **一处**（已完成） |
| 叙事台词（T-003） | `battle_presenter` 组上下文 → 同一个求值器 | **零** |

### 10.6 验收

`tests/test_conditions.gd`（61 项）：两张词表各自自洽（每一项都取得到值）、6 个比较 op、
派生比例与边界、布尔/字符串、`all/any/not` 嵌套、**13 种非法配置**（含未知 target、
事件 fact 带 target、hediff 带 target）、事件上下文缺失/存在、**跨单位三种槽位**
（默认 self / source 开监视 / target 残血 / 槽位缺失不命中）、一条真实技能条件
（HP ≤ 30% 且未蹲伏）以及「哪一条没满足」的文案。

---

## 11. 反应（回合外行动）的配置化 —— T-103 落地

以前「谁能有监视」写在代码里（`OverwatchAction` 里直接 `new` 一个模块）。现在：

| 问题 | 现在的答案 |
|---|---|
| 谁能有某种反应？ | `data/units/*.json` 的 `reactions` 列表 **∪** `data/weapons/*.json` 的 `reactions`（A-04「角色配置 + 装备」） |
| 关心哪个插入点、AP 政策？ | `data/reactions/<id>.json` 的 `points` / `ap_policy`（A-03 政策必须可配） |
| 什么局面下才生效？ | 同一份文件的 `condition`，走 §10 的条件语言（条件闸门在 `ReactionModule.poll()`，**一处**） |
| 新增一种反应类型？ | 在 `ReactionRegistry._kind_builders` 登记一次构造器 + 写数据；不碰战斗流程（A-02） |
| 配置写错？ | 只记进 `errors` / `push_error`，不崩、也不静默放行 |

依赖边：`core/reaction_registry` → `core/overwatch_module` + `systems/combat`（武器）+ `systems/conditions`（条件校验）+ `shared`。
状态所有者不变：模块仍是「数据 + 判据」，棋盘/单位/回合的所有者没动。

验收：`tests/test_reaction_registry.gd`（32 项）——定义表、授予并集（角色/武器各测一次）、
未授予时 `can_use` 为 false 且不产出模块、条件闸门（健康不触发 / 掉血触发 / 无条件恒开）、
AP 政策与插入点可被配置覆盖、未知 id 只记错误不崩、以及从 `skirmish_3v3.json` 装配后的端到端授予。

---

## 12. 装备与「授予技能」（T-109 / T-108）

| 问题 | 现在的答案 |
|---|---|
| 装备怎么定义？ | `data/equipments/<id>.json`：`slot` = `armor`（护具）或 `gear`（特殊装备） |
| 护具怎么生效？ | 装配期 `BattleScenario._apply_equipment()` 调 `UnitState.apply_equipment_modifier(source_id, flat, percent, multiply)` —— 以**来源**整份登记（A-09），属性所有者仍是 `AttributeSet` |
| 特殊装备怎么生效？ | 同一处调 `UnitState.grant_skill(skill_id, grants)`：场次次数记在单位上（「这场还能不能用绷带」是它自己的资源） |
| 技能栏怎么知道多了一个技能？ | `SkillCatalog.granted_entries(unit, registry)` 从**单位身上**的 grants 现读；`SkillBar.refresh()` 发现授予集合变了就重建 |
| 「用了一次就变灰」怎么保证？ | **次数只有 UnitState 一个真相**：`availability_of()` 每次现读 `skill_uses_left()`，不用建按钮时的快照 |
| 点下去干什么？ | 按 `Entry.kind` 分发（当前只有 `heal`），**不按技能名写死**（A-04） |
| 治疗打谁？ | **玩家**：点绷带进入 `HEAL_TARGET` 模式，**点谁治谁**（友方或自己；点敌人无效并给出提示）。**AI**：见 `data/ai/weights.json` 的 `heal` 段（自己 <50% 自救；否则救 8 格内「救不了自己」的残血队友） |
| 数值在哪调？ | 全部在 `data/equipments/*.json`（治疗量 / 次数 / AP / 护具加减）；代码只读不写死 |

依赖边：`core/battle_scenario → systems/combat/{equipment_registry, equipment_definition} → shared`；
`ui/battle/skill_catalog → core/unit_state`（只读次数）。反向边 0，环 0。
状态所有者：护具修正归 `AttributeSet`，技能次数归 `UnitState`，装备 id 归 `UnitState`。

验收：`tests/test_equipment.gd`（42 项）—— 装备表、护具折算与来源登记、授予与次数、
技能栏可用性（满血拒绝 / 用完变灰「技能已耗尽：不可用」）、HealAction（+2 夹上限 / 1 AP 不结束回合 /
拒绝不产生副作用 / 倒地目标不能奶）、次数与装备的存档往返。

---

## 13. 回合外行为的可观测性（A-39）

回合外行动（监视是这个机制的唯一实现，以后还会有借机攻击、矛墙反击、结阵…）**不能静默生效**：

| 层 | 必须做的事 |
|---|---|
| 逻辑层 | 触发时发 `OVERWATCH_TRIGGERED`（先）→ 结算 → 逐发 `SHOT_RESOLVED`；用同一个 `VolleyReport` 打日志；**结算被拒时不吃掉资源**，而是 `push_warning` + 发 `rejected:*` 事件 |
| 表现层 | 准星（按施放者阵营选图标）+ 瞄准虚线 + 逐发飘字 + HUD 文字；停留时长可配 |
| 测试 | 端到端断言「按钮 -> 生效 -> 别的单位回合不清 -> 触发 -> 真的耗弹/结算 -> 清空 -> 事件齐全」 |

### 13.1 监视开火的表现序列（A-40，六步缺一不可）

| # | 表现 | 实现 |
|---|---|---|
| ① | 我方开监视 -> **脚底蓝圈** | `UnitView._draw_overwatch_ring()`（画在身体之前） |
| ② | 敌人走到**有 LoS** 的格子 -> **停下** | `MOVE_TILE` 插入点 + 表现层先 `_sync_unit_positions()` |
| ③ | 敌人身上出现**我方准星**（与我方开火同款） | `BattleFx.show_player_aim()`（`overwatch.png`） |
| ④ | 我方**瞄准线** + **子弹飞出** | `AttackPreview` 判定格 -> `set_aim_line()` -> `_fire_projectile()` |
| ⑤ | 我方**头顶血条上方**「OVERWATCH」 | `UnitView.show_overwatch_callout()`（带描边、时长可配） |
| ⑥ | 敌人**扣血 / MISS** | 逐发 `SHOT_RESOLVED` -> 飘字 |
| ⑦ | 敌人**继续行动** | 被中断的 `MoveAction` 自动续跑 |

表现步骤**不看 `pacing_enabled`**（只有时长看），并把步骤名写进 `presentation_log` 供按序断言。
时长旋钮：`battle.overwatch_aim_seconds`（默认 1.0）/ `overwatch_line_delay`（0.35）。

为什么写死这条：**监视是回合外机制的第一个实现**。它「看起来没生效」时，如果开发者也查不出来，
后面每一种反应技能都会重复同一个坑（用户原话：「这个如果做不好，以后的技能根本没法做」）。

验收：`tests/test_overwatch_scene.gd`（20 项）。

---

## 14. 推进循环的唯一性（A-41）

`BattlePresenter.advance_until_player_turn()` 是**全项目唯一**驱动战斗前进的入口，规则只有三条：

| 规则 | 为什么 |
|---|---|
| **单飞**：`advance_busy` 期间再进来的调用等它跑完，再自己跑一轮（幂等） | 两个循环并行会互相抢 `session.advance()`，症状是「点了没反应、再点一次才好」，双击还会吃掉下一个队友的回合 |
| **停到等输入之前复查一次**排队意图 | 走位动画那几帧里玩家点的技能/结束回合不能丢 |
| **结束回合是一次性意图**：过渡期间的点击忽略，且丢弃已排队的行动 | 双击不能连吃两个回合；结束回合不能把这一发留给下一个单位 |

验收：`tests/test_end_turn_flow.gd`（16 项）。

---

## 15. 推进层结构（A-43，S1 落地）

```
玩家点击 / 技能 / 结束回合 / 场景进场 / AI 行动
        │  （只改状态：PlayerActionSource / AiDriver）
        ▼
   BattleDriver.kick()             ← 唯一入口（单飞；已在跑就登记补跑）
        │
        ▼
   BattlePresenter.advance_once()  ← 只负责「跑一轮：跑到等输入为止」
        │  session.advance() / play_events() / begin_player_turn()
        ▼
   等待输入（scene.input_unit_id = 谁在等）
```

| 规则 | 说明 |
|---|---|
| 单一入口 | 任何代码不得直接 `await` 推进；只能 `kick()` / `kick_and_wait()` |
| 只读镜像 | `scene.advance_busy` 只读；写用 `driver.force_busy_for_test()` |
| 请求归属 | 玩家意图绑定到「界面正在等输入的单位」，不绑 `session.current_unit()` |
| 冻结期 | S0/S1 期间禁止新功能；行为不变（同 seed 同结果） |

S0 护栏：`test_ui_structure`（31 项，UI 结构不变量）、`test_pacing_timing`（20 项，真实节奏）、`test_battle_driver`（10 项）。

---

## 16. 表现层的最终结构（S2 完成，A-44）

```
输入/意图（BattleIntents）      ──► 只改状态（选中 / 排队行动 / 结束回合请求）
                                        │
                              BattleDriver.kick()          ← 唯一推进入口（A-43）
                                        ▼
                     BattlePresenter.advance_once()       ← 跑一轮：跑到等输入为止
                        │  事件播放（play_events）
                        ▼
                     ShotPresentation                      ← 开火时间轴（我方/敌方/监视）
                        │  准星 → 瞄准线（判定格 + 探身箭头）→ 子弹 → 飘字
                        ▼
                     BattleHud / BattleFx / BattleUnitViews ← 只被调用，不参与决策
```

| 文件 | 职责 | 断言 |
|---|---|---|
| `battle_scene.gd`（`scenes/battle/battle.tscn`） | 唯一战斗场景：读关卡（`level_id`）→ 装配 → 交给三件套 | `test_battle_scene_model`（15）|
| `battle_driver.gd` | 唯一推进者（单飞） | `test_battle_driver`（10）|
| `battle_presenter.gd` | 跑一轮 + 事件播放 + 转发 | `test_pacing_timing`（21）|
| `shot_presentation.gd` | 开火时间轴（唯一 await 密集处） | `test_overwatch_scene`（32）、`test_pacing_timing` |
| `battle_hud.gd` + 组件 | HUD 结构与刷新的所有者 | `test_ui_structure`（31）|

关卡入口：`battle.tscn` 的 `level_id`（生产）或 `scenario_path`（调试）。
150×250 的妖精村：网格尺寸由地图决定，关卡 JSON 的 `grid_size` 必须一致；性能压测待做。

---

## 17. 关卡数据化：几十个战斗关卡只允许一份代码

**结论（A-51；细节见 `TASKS.md` 规划一、`SCENE_MODEL.md`）**：

- 战斗场景 `scenes/battle/battle.tscn` **唯一**，通过 `level_id` 决定打哪一关；
- 每关私有：`data/maps/<id>.json`（地图 + 单位/波次/剧本，单文件关卡）、可选 `levels/<level>_hook.gd`；
- 公用：`scripts/ui/battle/*`、`scripts/core/*`、`scripts/systems/*`、`data/balance|weapons|ai`；
- 守卫：`test_battle_scene_model`（不许 fork 场景）、待建 `test_level_schema` / `test_levels_smoke`。

新增关卡的流程固定为「地图 → 关卡 JSON → `_index.json` 登记 → 跑守卫 → `level_id` 冒烟」，五步见 TASKS T-201~T-203。

## 18. 插队 / 回合外技能：一套四步模板

**用户定的模型**：`插队 → 转移回合权 → 让插队角色做事 → 转交回回合权`。

架构位置：

```
BattleDirector 插入点(InterruptContext.Point)
        │  InterruptQueue（同点按 priority↓ / unit_id↑ 确定性排序）
        ▼
interrupt_resolver  ──① Trigger 条件求值（纯函数）
        │            ──② TurnHandoff.begin()  暂停动作栈、记录 suspended_unit（唯一能改“谁在行动”的地方）
        │            ──③ 插队者受限回合（复用 UnitTurnAction 输入路径，玩家或 AI，预算内 1 个动作）
        └────────── ④ TurnHandoff.end() 归还（异常/超时也必须走）
```

约束：同一时刻只有一个插队者；插队不触发新的插队（单层）；插队者的 `ends_turn` 不生效；每次插队发 `INTERRUPT_BEGIN/END` 事件 + 控制台日志 + HUD 一行提示。

目标：**三个同构技能只写 `data/interrupts/*.json`**，不改代码（T-215 作为复用证明）。

## 19. 大地图（150×250）：先量后改

| 阶段 | 目标 | 验收 |
|---|---|---|
| S1 压测 | 建盘 / `AStarGrid2D` / `move_range` / 单帧 / 内存 | 建盘 < 500ms、单步 < 16ms、范围 < 8ms |
| S2 分块 | TileMapLayer chunk + 视野裁剪 | 60fps |
| S3 相机 | 缩放 0.5–2.0 / 拖动 / 跟随 / 边界 | 角落不越界、不抖动 |
| S4 迷雾（可选） | 只影响表现，规则层仍全图可算 | 关掉迷雾结果不变 |
| S5 寻路 | `region` 局部更新 / `jump` / move_range 缓存 | 寻路 < 5ms |
| S6 存档 | 只存单位 + 地形 diff | < 200KB |

禁止在压测之前做优化（先把数字量出来）。**实测报告：`BIGMAP_REPORT.md`** —— 150×250 上：
建盘 3.08ms / AStar 初始化 35.1ms / 单次寻路 0.049ms 都可接受，但 `MoveRange.compute` **977.5ms/次**（每格一次 A*），
必须改成一次 BFS（原型 1.36ms）。

---

## 20. 小人武器层（表现层，2026-11-24）

```
UnitState.pawn_layers()            ← data/units/<id>.json 的 pawn（body/head/hair/apparel/headgear）
        + weapon  ← BattleScenario 装配主武器时写入（来自 WeaponDefinition.sprite）
        ▼
PawnSprite.setup(layers)  →  active_layers() = 5 层 + weapon（最上层）
        ▼
draw_into(): 逐层画「整张画布」→ 最后画武器：draw_set_transform(武器中心, rot, 镜像)
```

约束（A-52）：武器锚点是**头部内容框下巴中点 + 相对偏移**，与衣物/头发/头冠无关；武器不参与 1.6 格尺度；
单一贴图不分方向。调参器 `game/tools/pawn_tuner.html` v4 是唯一调参入口。

---

## 21. 大地图（规划中，2026-11-24 口径确认）

```
编辑器（tools/map_editor.html + mapgen.js）   ← 唯一生成实现（C-4）
      │ 导出 map.json（palette + 6 层 RLE）
      ▼
data/maps/<id>.json
      ▼
core/map_data.gd → core/map_loader.gd → GridState（纯逻辑）
      ▼
ui/battle/map_view.gd（铺 TileMapLayer / 分块裁剪）→ battle_scene（有 map 才走新路径）
```

关键口径（A-59）：树逻辑 1 格、树根对格心；湖必须画出来、湖心可以是浅/深；色差阈值 60（可调）；
密度表可调。完整任务表：`doc/大地图部分专题/大地图开发任务清单.md`。

---

## 22. 地图编辑器（2026-11-25）

```
tools/map_editor_template.html + editor_core.mjs + mapgen.mjs + furniture_catalog.mjs
        │ build_map_editor.mjs 打包（file:// 不能用 ES module）
        ▼
tools/map_editor.html（生成物，双击可开）
        │ 导出
        ▼
data/maps/*.json 或 data/mapgen/*.json（palette + RLE + props）
        ▼
core/map_data.gd → core/map_loader.gd → GridState
        ▼
ui/battle/map_view.gd（7 图层）→ battle.tscn（MapRoot）
```

依赖方向仍是 `ui → core → shared`；生成算法只有 JS 一份，Godot 只校验。

## 23. MapView 图层顺序与相機

绘画顺序（下→上）：水体底色 → 地表 → 污渍 → 草 → 碎石 → 墙 → 树（64×64，偏移 -16 使贴图中心落在格心）。
相机：`BattleCameraController`，zoom ∈ [0.5, 2.0]，中键/右键/拖拽工具平移，镜头中心钳制在棋盘内。

---

## 24. 2026-11-26 新增分层

- 契约层（core）：SaveData/SaveStore、LevelContract、PartyBuilder、WaveDirector、CampaignGraph、BattleRequest/LevelPick；
- UI 层（ui）：选人页 + 构件 + 小人预览 + 样式工具、选关页、虚线框、卡片式信息栏；
- 编辑器（tools）：map_editor 单文件（底图预置、单位名册、六栏位、阵营、波次、导入导出）；
- 依赖方向保持 ui → core → 数据；core 不引用 ui（WaveDirector 用信号解耦，适配器将来放 ui/battle）。

新增计数（LF 全行）：业务代码 137 文件 / 18,550 行；测试 76 / 14,990；工具 50 / 22,372。

## 25. 2026-11-26 深夜 core 精简

- 契约/数据下沉：`systems/save`、`systems/campaign`、`systems/map`、`systems/session`；
- 装配解释下沉：`systems/assembly`（scenario_reader / unit_config_reader）；`attribute_set` 迁 `systems/combat`；
- `volley_report` 移回 core（依赖 AttackResolver/UnitState，避免 systems→core 反向边）；
- 守卫 `tools/test_architecture.mjs`：依赖方向 + shared 零出边 + core 粒度告警（>400 / >5000）+ 新文件必须有测试。
