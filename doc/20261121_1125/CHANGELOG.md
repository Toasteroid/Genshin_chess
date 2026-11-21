# CHANGELOG.md — 本次对话的阶段性变更

> 记录范围：本次阶段性开发对话（从「浏览项目」到「战斗核心逻辑层跑通 + 阶段总结」）。
> 每条只记**发生了什么、变了什么**；规则细节看 `RULE.md`，决策看 `DECISIONS.md`。
>
> 基调：**前 3 轮几乎全是澄清设计，之后每轮都是「澄清一批 → 落地一批 → 跑测试」。**

---

## 第 1 轮 — 摸清项目，提出 5 个疑点

**没有代码改动。**

- 通读根目录、`game/` 结构、`doc/战棋战斗机制.md`、`doc/欢迎页与首页.md`
- 确认现状：欢迎页/首页/存档页/设置页已完成；`addons/` 下有
  `grid_tactics_lite`、`better-terrain` 与十余个 `ai_*` 包；背包/装备/词条是美术资源包自带，
  与战斗无关；**`scripts/` 下没有任何战斗代码**
- 归纳战斗机制（属性分层、命中链、武器、掩体、WILL、Hediff、AP）
- **提出 5 个必须先定的疑点**：
  1. WILL 撤退概率公式与「上限越高越安全」的意图矛盾
  2. `DEF_PEN` 减的是闪避百分点还是 DEF 数值
  3. 闪避被穿透吃满时是否有下限
  4. 近战公式末尾「此处射击距离大于 4」疑似复制残留
  5. 同阵营 MOTIVE 平局用「随机」与 `AGENTS.md §3.4`「禁止随机平局」冲突

---

## 第 2 轮 — 用户补充文档，疑点大部分闭环

**没有代码改动。**

用户改了 `doc/战棋战斗机制.md`：

| 原问题 | 补充后 |
|---|---|
| WILL 公式 | 改为 `100% − (0.3 + WILL上限×0.01)`，最低 10% → **单调递减，自洽** |
| DEF_PEN | 明确标注「作用于闪避百分比」 |
| 闪避下限 | 新增「截止到 0，不增加我方命中」 |
| 近战公式残留 | 已删 |
| MOTIVE 平局 | 改为「局内 ID 从小到大」→ **红线冲突解除** |
| AP | 新增【额外补充】：AP=2、主武器开火/蹲伏耗全部、副武器 1 AP、移动分档 |

我方核对后**又提出 A/B/C 三组新问题**（数值边界、状态判定时机、系统缺口共 15 条）。

---

## 第 3 轮 — A/B/C 组全答完，提出 D/E/F/G 组

**没有代码改动。**

用户回答 A1–A4、B1–B6、C1–C7。关键结论：
- 伤害允许为 0；碎甲在**命中后**生效（第一枪永远吃满护甲）
- 狙击枪近距离**降低**命中，且「每把枪不一样」→ 需武器自带曲线
- 护甲不能削成负；`1×(1−DIM)−ARMOR` 的 `1×` 是规范写法
- 多段连击只 −1 WILL；护盾吸收不算受伤；AoE 按「每个目击者看到的个数」扣
- 倒地/撤退不触发死亡惩罚；蹲伏本质是 Hediff
- 距离：身边 8 格用切比雪夫，其他用欧氏
- 战斗中可存档；ID 全局自增；AP 恒为 2

我方据此提出 **D 组（被回答引出的全新系统：监视、换弹、蹲伏生命周期、灭火）**、
**E 组（时序与边界）**、**F 组（狙击枪表达方式）**、**G 组（系统缺口）**。

---

## 第 4 轮 — 公式层落地（39 项断言）

**首次写代码。**

| 新增 | 说明 |
|---|---|
| `scripts/systems/combat/evasion.gd` | `DEF/(DEF+40)`、掩体加算、穿透减百分点、clamp |
| `scripts/systems/combat/hit_chance.gd` | 欧氏 floor 距离、`SHOOT^(d−4)`、武器自定义曲线、近战 STRIKE |
| `scripts/systems/combat/damage.gd` | 输出端 → 减伤 → 护甲 → 0 下限、碎甲、护盾/HP 分摊 |
| `data/combat/balance.json` | 全部可调数值集中化 |
| `tests/test_combat_formulas.gd` | **39 项**，期望值全部取自文档原文 |

`8 伤害 / 25% 减伤 / 4 甲 → 2`、`SHOOT 0.98 距离 28 → 0.98²⁴ ≈ 0.6158` 等原文数字全部对上。

---

## 第 5 轮 — 规则层（30 项断言）

| 新增 | 说明 |
|---|---|
| `combat/will_events.gd` | 撤退概率 + 三段损失 |
| `combat/shield.gd` | `max(旧, min(旧+给予, 上限))`，逐条实现用户给的 8 个用例 |
| `core/turn_order.gd` | MOTIVE 降序 → 我方优先 → ID 升序 |
| `tests/test_combat_rules.gd` | **30 项** |

---

## 第 6 轮 — 距离与 AP（52 项断言）

| 新增 | 说明 |
|---|---|
| `shared/board_metrics.gd`（当时在 `core/`） | 切比雪夫 vs 欧氏 floor 双轨制 |
| `core/ap_economy.gd` | `Cost` 类 + 四档移动计价 |
| `tests/test_core_rules.gd` | **52 项** |

关键断言：斜向 3 格「切比雪夫 3 ≠ 欧氏 4」；移动作价四档边界；换弹 1 AP 且不结束回合。

---

## 第 7 轮 — 棋盘与视线（71 项断言）

| 新增 | 说明 |
|---|---|
| `shared/cell_kind.gd` | 四种格子类型的三维行为表 |
| `core/grid_state.gd` | 棋盘状态唯一所有者，全字段可序列化 |
| `systems/combat/combat_line_of_sight.gd` | Bresenham，`Callable` 注入阻挡判定 |
| `systems/combat/targeting.gd` | 可选中性 + 掩体加成 |
| `tests/test_grid_and_targeting.gd` | **71 项** |

### 本轮踩的三个坑（都写进了注释与文档）

1. **类名冲突**：`class_name LineOfSight` 与 `addons/ai_perception/line_of_sight.gd` 撞名，
   **整个项目解析失败** → 改名 `CombatLineOfSight`，文件改名 `combat_line_of_sight.gd`
2. **我自己弄坏文件**：用 PowerShell 对含中文的 UTF-8 文件做 `-replace | Set-Content` 往返，
   中文变乱码、换行被吞 → 整文件重写。
   **此后定为规矩：含中文的文件不走 shell 文本处理**
3. **假通过测试**：深拷贝用例写了越界格 `(9,9)`（棋盘 12×8），`set_cell_kind` 被拒绝但测试仍判「通过」
   → 改用界内格，并补「副本确实被修改」的前置断言

---

## 第 8 轮 — 属性三层 + 可存档 RNG（48 项断言）

| 新增 | 说明 |
|---|---|
| `core/attribute_set.gd` | 三层属性 + `flat/percent/multiply` 三种修饰 |
| `systems/rng/deterministic_rng.gd` | 单一确定性流，种子+游标可存档 |
| `tests/test_attributes_and_rng.gd` | **48 项** |

### 修的 3 个真缺陷

1. **RNG 存档丢精度**：`state` 是 uint64，JSON 数字是 double → 读档后序列全变。
   改为 **seed/state 都存字符串**
2. **`set_seed` 抹平种子**：多写了 `state = 0`，导致**所有种子产生同一条序列**
3. **浮点取整错一位**：`100×1.15+7 = 121.9999…` floor 成 121 → 取整前 snap 到 1e-6

另有 1 处是**测试自己写错**（`_check` 少了 `not`）。

---

## 第 9 轮 — Hediff 与单位状态（96 项断言）

| 新增 | 说明 |
|---|---|
| `combat/hediff_definition.gd` / `hediff_instance.gd` / `hediff_registry.gd` | Hediff 三件套 |
| `core/unit_state.gd` | 单位可变状态唯一所有者（456 行） |
| `data/hediffs/{burning, crouch_shield, crouch_other}.json` | 三个定义 |
| `data/units/layla.json` | 单位配置示例（三层属性全部显式写出） |
| `tests/test_hediff_and_unit.gd` | **96 项** |

### 修的 3 个真缺陷

1. **`HediffInstance` 持续时间没初始化**：写成 `if remaining_turns < 0`（字段初值就是 0），
   燃烧第 1 回合就消失
2. **HP=0 仍算可行动**：`_handle_zero_hp` 只设返回值、没立刻置倒地，存在一帧窗口
3. **`UnitState.setup()` 只读 level1**：配置里的 `level2`/`level3` **全是死数据**
   （测试因默认值恰好为 0 而没抓到）→ 改为接收完整配置，补了 8 条断言

---

## 第 10 轮 — 消除循环依赖 + 武器与开火（71 项断言）

### 架构治理

用户要求「循环依赖出问题到后面根本看不过来」。执行：
- 新建 `scripts/shared/`（零依赖叶子层）
- 把 `config_loader`、`cell_kind`、`board_metrics` 移进去
- 结果：`combat → core` 的反向边归零，依赖图变成 `shared ← combat ← core`

### 功能

| 新增 | 说明 |
|---|---|
| `combat/weapon_definition.gd` / `weapon_state.gd` / `weapon_registry.gd` | 武器三件套 |
| `combat/combat_balance.gd` | 平衡参数的强类型视图 |
| `core/attack_resolver.gd` | 一次开火的完整编排（含 BURST、护甲快照、碎甲延迟、连击标记） |
| `data/weapons/*.json` | 弓 / 狙击枪 / 三连发步枪 / 单手剑 |
| `tests/test_attack_resolver.gd` | **71 项** |

近战改为**无视掩体与 LoS**（Rimworld 口径）；碎甲率下调到现实的 2%~8%。

---

## 第 11 轮 — 行动栈与插入点（19 项断言）

用户指出「这个战棋和 XCOM 最大的不同，是有大量自身回合之外的行动，可以发生在任何时刻」，
要求**重新设计**。

| 新增 | 说明 |
|---|---|
| `core/battle_action.gd` | 可被插队行动的基类（原子步 + 插入点） |
| `core/interrupt_context.gd` | 9 种插入点 |
| `core/interrupt_source.gd` | 中断源最小接口 |
| `core/battle_director.gd` | 行动栈调度器 |
| `core/move_action.gd` | 逐格移动，天然支持「走进 LoS 就挨枪」 |
| `tests/test_battle_director.gd` | **19 项** |

### 修的缺陷

**弹栈时机错了**：把弹栈放在开放插入点之前，导致「行动 → 插入」退化为 **1:1 替换**，
**嵌套深度永远不增长，深度上限形同虚设**（实测撞到 10 万步预算才暴露）。

---

## 第 12 轮 — 反应模块化 + 监视（30 项断言）

用户强调「每个回合外行动都做成单独的模块插进去，保持高内聚低耦合」，
且「AP 政策也要模块化」。

| 新增 | 说明 |
|---|---|
| `core/reaction_module.gd` | 模块基类，三档 `ApPolicy`（NONE / ALL_REMAINING / REQUIRE_FULL） |
| `core/overwatch_module.gd` | 监视模块（真的调用 `AttackResolver`）+ 开启监视的 `OverwatchAction` |
| `tests/test_reaction_modules.gd` | **30 项** |

### 修的缺陷

**`ApPolicy.NONE` 没检查单位是否可行动**：倒地单位仍能发起借机攻击。
改为「倒地/死亡/已撤离一律不能开任何反应」。

---

## 第 13 轮 — 回合流转（44 项断言）

用户确认：「当前场上所有实体全部 AP 归零后，下一个回合开始」＋「等待」技能存在。

| 新增 | 说明 |
|---|---|
| `core/turn_manager.gd` | 大回合 / 行动轴 / AP 刷新 / 等待 / 中途入场 / 胜负 |
| `tests/test_turn_manager.gd` | **44 项** |

### 一个需要用户确认的判断

`doc` 说「每个单位自身的回合开始前 AP 为 2」，但「等待」让单位一回合能被轮到两次 ——
若每个单位回合都刷 AP，等待会变成**无限行动引擎**。
因此改为 **AP 在大回合开始时统一刷新**，用户已认可。

### 修的 7 处测试错误

全部是我自己的测试写法问题（`wait()` 之后又调 `end_turn()`、倒地循环次数不够等）。

---

## 第 14 轮 — 澄清驱动器模型（无代码）

用户要求用图表说明「回合如何接进行动栈」。
我方给出 A 方案（逻辑跑赢表现）与 B 方案（表现层驱动逻辑）的对比，
说明 **B 是 A 的超集**，并指出 A 会让画面与逻辑不同步、存档点模糊。

---

## 第 15 轮 — B 方案落地：端到端跑通（42 项断言）

用户选择 B 方案。

| 新增 | 说明 |
|---|---|
| `core/battle_event.gd` | 逻辑层 → 表现层的唯一出口 |
| `core/turn_start_action.gd` | 回合开始：`TURN_START` 插入点 + Hediff/倒地/撤退 |
| `core/unit_turn_action.gd` | 回合主体：**唯一的阻塞点** |
| `core/turn_end_action.gd` | 回合结束：`TURN_END` 插入点 + 出轴 |
| `core/attack_action.gd` | 开火行动 |
| `core/will_broadcaster.gd` | 士气目击广播（LoS + 15 格） |
| `core/battle_session.gd` | 编排层（不含规则） |
| `tests/test_battle_session.gd` | **42 项** |

### 重构

把 Hediff 结算、倒地倒计时、WILL 撤退判定**从 `TurnManager` 搬进 `TurnStartAction`** ——
这样它们自动获得 `TURN_START` 插入点，反应模块才能挂上去。
`TurnManager` 退化为「只回答当前是谁」的纯查询（`resolve_current()`）。

### 端到端实测

```
两人互射：命中 3/3、伤害 15、AP 自动归零、事件流含 DAMAGE / TURN_END
监视插队：A 开启监视 → 敌人移动 → 走进 LoS 那一步 A 在敌方回合内开火（弹药 6→5）
士气：A 受伤 → 有视线的 B −1 意志；视线被挡 / 超 15 格 → 不算目击者
胜利：击杀最后一名敌人 → BATTLE_OVER(victory)
```

### 修的 5 个问题

1. **`end_turn()` 顺手清掉了 `on_overwatch`** → 监视永远不触发（整块功能失效）
2. **`DOWNED` / `DIED` 事件被误缩进到 `if armor_pierced > 0` 分支** → 只有触发碎甲才报死亡
3. **`wait()` 的标志位与 `end_turn()` 抢着弹行动轴** → 改为延迟语义（`wait()` 只预约）
4. 我一次「无实质改动」的编辑把注释与 `func step_once()` 挤到同一行 → 整个函数被注释掉
5. `is_victory()` 在没有敌人时立即为真 → 只有我方单位的测试局开局就结束

---

## 第 16 轮 — 阶段总结

用户明确两条之前挂起的判断：

- **监视的 AP 付清时机 = 开启监视时**（`OverwatchAction`），触发开火不再扣 —— 已确认
- **整次开火（含多发 burst）= 一个原子步** —— 用户原话：
  「现实中也不可能出现别人打了两发、你插队打一发、别人再把第三发打出去」。
  因此「BURST 逐发插队」这一项**正式关闭、不再需要**

要求**暂停 AI 与场景开发**，产出本目录下 8 份阶段性总结文档。

---

## 最终状态汇总

| 项 | 数值 |
|---|---|
| 测试套件 | **11 个** |
| 断言 | **542 项，全部通过** |
| 主场景启动 | `--quit-after 60` → exit=0，0 个脚本错误 |
| 新建战斗脚本 | 37 个 |
| 新建测试 | 11 个（2967 行） |
| 新建数据文件 | 11 个 |
| 移动文件 | 1 个（`config_loader` → `shared/`） |
| 重命名文件 | 1 个（`line_of_sight` → `combat_line_of_sight`，避类名冲突） |
| 修掉的真实缺陷 | 15 个 |
| 修掉的测试自身错误 | 9 处 |
