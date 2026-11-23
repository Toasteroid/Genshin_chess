# CHANGELOG.md — 本次对话的阶段性变更

> **快照：2026-11-23 21:58 · 本文档位于 `doc/20261123_2158/`** · 上一轮快照 `doc/20261122_1915/`
>
> 记录范围：本次阶段性开发对话（从「浏览项目」到「战斗核心逻辑层跑通 + 阶段总结」），共 **15 轮**。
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

---
---

# 第二轮 — 方案 A：寻路 → 装配 → AI → 规则补全

> 用户指令：先把项目提交到 Gitee 建私有仓库保留可回滚版本，然后按「方案 A」执行
> （先补 AStarGrid2D 寻路，再做最小战斗装配，最后做简单 AI）。
> 每个批次都是「改完 → 跑测试 → 提交」，共 5 个提交。

## 第 17 轮 — Gitee 建仓 + 版本基线

**没有代码改动。**

- 用 Gitee API 建**私有**仓库 `toasteroid/Genshin_Chess`（`private=true, auto_init=false`）
- 根目录新增 `.gitignore`：排除 `gitee_token.txt`（含明文账号密码）与 `.godot/`
- `git init -b master`，首次提交 6203 个文件 / 224.7 MB（`.git` 压缩后 189.7 MB）
- 打基线标签 `v0.1.0-combat-core`（542 断言全绿的状态）
- 推送时把 token 拼进一次性 URL，推送后把 `origin` 换回不含凭据的干净地址

> 踩的坑：`git add -A` 在本机要 **185 秒**（6203 个文件 + 杀毒扫描），
> 第一次执行时撞上工具 120 秒上限被杀，留下 0 字节的 `.git/index.lock` 导致后续操作报
> 「Another git process seems to be running」。确认无 git 进程后删掉锁文件才恢复。

## 第 18 轮 — 接入 AStarGrid2D（`BattlePathfinder`）

**提交 `0ebdacb`。**

用户选的方案 A 明确了顺序：AI 必须能走路，而 `MoveAction` 要求调用方先算好路径，
AGENTS §3.3 又强制必须用 `AStarGrid2D`。此前全项目 `AStar` 命中 0 处。

| 新增 | 说明 |
|---|---|
| `core/battle_pathfinder.gd` | 只读 `GridState`；`rebuild/sync_cell/sync_cells` 结尾强制 `update()`；`find_path()` 返回不含起点的格子序列 |
| `tests/test_battle_pathfinder.gd` | **45 项**，含「有障碍绕行」「被围死无路径」两个 AGENTS §7 硬要求场景 |

### 两个坑

1. **类名撞车（差点重演旧事故）**：`addons/ai_search/grid_pathfinder.gd` 已占用
   `class_name GridPathfinder`。直接沿用会像当年的 `LineOfSight` 一样让整个项目解析失败。
   改名 `BattlePathfinder`，并且是**先全项目搜重名再写文件**。
2. **`update()` 顺序反了**：`rebuild()` 里原本「先写固体、最后 update()」，
   而 `update()` 会重建 points 数组、把刚写的固体全部清掉 ——
   现象是 `rebuild` 之后一个固体都没有、只有 `sync_cell` 生效。
   测试跑了 11 项失败才定位。正确顺序：**先 `update()` 初始化，再 `set_point_solid`**。

## 第 19 轮 — JSON 战斗装配（`BattleScenario`）

**提交 `8d994d0`。**

| 新增 | 说明 |
|---|---|
| `core/battle_scenario.gd` | `data/battles/*.json` → 棋盘（格子类型 + 落格）+ 单位 + **武器实例**（每单位独立）+ 随机流；`make_session/make_pathfinder/occupant_blocks/lookup` |
| `data/battles/skirmish_3v3.json` | 16×10，我方 3 人 vs 敌方 3 人，含掩体/纯障碍 |
| `tests/test_battle_scenario.gd` | **55 项**（含越界 / 未知阵营 / 未知武器 / 重复 id / 缺 config / 读不到的 JSON 六类装配错误） |

### 修的坑

- **JSON 的 `null` 直接 `str()` 会变成 `"<null>"`**，制造一个不存在的武器 id
  （`layla.json` 的 `"side": null` 正好踩中）→ 统一走 `_as_id()`
- 测试自身两处错误：把**敌方**单位当成可以「倒地」（R-15 敌人不会倒地）；
  拿 `bool` 类型的 `roll_chance` 结果当浮点比较随机流（改用 `roll_float`）

## 第 20 轮 — 行动经济补全（移动 AP / 换弹 / 删死代码）

**提交 `44f056a`。** 用户已确认三项修复。

写 AI 时必须回答「还能走几格、走完还剩几点 AP」，核对后发现：

| 编号 | 缺口 | 证据 | 修法 |
|---|---|---|---|
| G-1 | **移动 AP 从来没扣过** | `ApEconomy.move_cost()` 有公式、52 项断言覆盖，但**全项目 0 个调用点**；`MoveAction` 完全不碰 AP | `MoveAction._init` 增加可选 `p_ap_cost` + `p_spend_ap`（默认不收费，既有调用方行为不变），第一步先付清，付不出就 `abort` |
| G-2 | **换弹没有 Action** | 只有 `ApEconomy.reload_cost()` 与 `WeaponState.reload()` | 新增 `core/reload_action.gd`（1 AP、不结束回合，满匣/近战/无 AP 都拒绝且不白花 AP） |
| G-3 | `TurnManager.maybe_auto_end_turn()` 是死代码 | 0 调用点（真实逻辑在 `UnitTurnAction`） | 删除，把对应断言搬到新测试 |

`tests/test_action_costs.gd`：**41 项**（三档移动计价 / 不收费移动向后兼容 /
AP 不足整体作废 / 超过 2×SPEED 不可执行 / 换弹四类拒绝）。

> GDScript 的坑：typed `Array` 参数不能默认 `null`
> （`Cannot assign a value of type "null" as "Array"`），`ReloadAction` 第一次提交即解析失败。

## 第 21 轮 — 简单 AI v1 + 端到端 3v3

**提交 `b64e6f2`。** 用户确认「先聚焦跑起来，复杂 AI 后面递进」。

| 新增 | 说明 |
|---|---|
| `core/ai/ai_weights.gd` + `data/ai/weights.json` | 权重全进配置 |
| `core/ai/ai_decision.gd` | 决策值对象（纯值，便于断言「AI 想干什么」） |
| `core/ai/ai_target_scorer.gd` | 目标打分，**调用 `AttackResolver.preview_volley()`**，不复制公式 |
| `core/ai/ai_move_planner.gd` | 落点评分：能开火 / 掩体 / 打不到我 / 接近敌人 / 路程成本 |
| `core/ai/ai_brain.gd` | 优先级：能打就打 → 空弹匣换弹 → 移动 → 开监视 → 结束回合 |
| `core/ai/ai_driver.gd` | 决策 → `BattleAction` → `session.submit()`；一次一个行动，不写循环 |
| `core/attack_resolver.gd`（改） | 抽出 `_prepare()`（合法性与命中/伤害链的唯一真相）+ 新增纯函数 `preview_volley()` |
| `tests/test_ai_brain.gd` | **40 项** |
| `tests/test_battle_ai_3v3.gd` | **13 项**：双方全 AI 的 headless 3v3，含终止性断言并打印战报 |

**3v3 实测战报**：6 大回合、攻击 26 次、20 次伤害事件、426 HP 伤害、1 阵亡 3 倒地，
结果 defeat；双方都开过火，AI 移动 5 次、换弹 1 次。

## 第 22 轮 — 倒地倒计时真正 roll（G-4）

**提交 `98699b7`。** 3v3 实跑刷出警告后暴露的规则级漏洞，用户选方案 A。

- **G-4**：R-15「我方倒地后随机 4~8 回合死亡」在生产代码里**从未 roll 过** ——
  `enter_downed()` 只有测试在调用，实战倒地者 `_downed_turns_left` 恒为 0，
  `TurnStartAction` 每次推进都 `push_warning` 并跳过递减。
  （战报里 `[倒地 0]` 就是这个原因。）
- 修法：新增 `core/downed_timer.gd`（唯一 roll 入口，边界值来自 `balance.json` 的
  `downed.turns_min/turns_max`）；`AttackResolver` 在 `became_downed` 时**当场** roll；
  `TurnStartAction` 补上「被 Hediff 打倒」的 roll，并修正「倒地那回合不递减」。
- `tests/test_downed_timer.gd`：**28 项**。
- 修复后战报从 `[倒地 0]×3` 变成 `[倒地 1]/[倒地 5]/[倒地 4]`，警告消失。

## 第二轮状态汇总

| 项 | 数值 |
|---|---|
| 测试套件 | 11 → **17** |
| 断言总数 | 542 → **763**，全部通过 |
| 新增脚本 | 寻路 1 / 装配 1 / 倒地 1 / 换弹 1 / AI 6 / 解析器重构 1 |
| 新增测试 | 6 个套件（45 + 55 + 41 + 40 + 13 + 28 项） |
| 新增数据 | `data/ai/weights.json`、`data/battles/skirmish_3v3.json`、`balance.json` 的 `downed` 段 |
| 修掉的真实缺陷 | 4 个（G-1 移动 AP / G-2 换弹 / G-3 死代码 / G-4 倒地倒计时） |
| 主场景启动 | `--quit-after 60` → exit=0，无脚本错误 |
| 版本管理 | Gitee 私有仓库 + 5 个提交 + 基线标签 |

---
---

# 第三轮 — TileMap 手绘地形 + 战斗场景可视化（本次会话）

> 起点：用户要求「先提交到 Gitee 保留可回滚版本」，然后按方案 A 做 AI；做完 AI 后进入 T-002 战斗场景，
> 并明确要求「手绘 TileMap 这件事必须我自己做，你要指导我」。
> 结果：手绘 16×10 地图 + 材质压到 32×32 + 3v3 AI 自动演示跑通。

## 第 23 轮 — 用户手绘 TileMap（Agent 只做指导）

用户第一次接触 Godot，Agent 全程用「截图 + 中文界面定位 + 一步一验证」的方式带：

| 用户动作 | 结果 |
|---|---|
| 从 `textures/terrain/surfaces/` 复制 4 张地表图到 `game/assets/tiles/` | ✅ |
| 建 `battle_tileset.tres`（4 个 Atlas Source） | ✅ |
| 建 `scenes/battle/tilemap_lab.tscn`（TileMapLayer + Camera2D） | ✅ |
| 画出 16×10 地图：空地 112 / 可通过掩体 28 / 不可通过掩体 16 / 纯障碍 4 | ✅ |

### 这一段踩的坑（用户侧）

1. **把 `Texture Region Size` 当成「格子大小」** → 每张图被切成 32×32 = 1024 块碎片（.tres 47 KB、4096 块瓦片）。
   正确：`tile_size`（格子多大）与 `texture_region_size`（图怎么切）是两件事。
2. **油漆桶工具**误触 → 一点就灌满一大片（工具条第 5 个图标是填充，第 2 个才是画笔）。
3. **「一格里面塞了几十格」** → `pavedtile` 这张图本身就是 16×16 块砖的图案，整张塞进一格就会这样（见 R-42）。
4. **最终解法（用户提出，正确）**：把材质图片本身压到 **32×32**，与格子同尺寸，铺上去才四边无缝。

### 这一段踩的坑（Agent 侧，值得记下来）

| 失误 | 教训 |
|---|---|
| 手写 `.tres` 写死了 `uid://`，用户删掉纹理重新复制后 uid 全变 → 引用失配、报 156 个错 | 生成 `.tres` **只写路径不写 uid** |
| 编辑器开着该资源时在磁盘上改文件 → 被编辑器内存副本覆盖两次 | 改磁盘前先关标签；改完重载项目 |
| 反复用截图猜「瓦片太大/太小」，绕了很多圈 | 直接问引擎：`map_to_local` 量相邻格间距 = 32、`get_used_cells()` 数量即可定论 |
| 以为 `TileSet` 有 `get_source_id_list/get_source_name` | 4.7 没有；改用 count+id 与**贴图文件名**识别 |

## 第 24 轮 — 手绘地图接进逻辑棋盘（T-002a）

提交 `17be29a` 的一部分。

- 新增 `ui/battle/tilemap_board_builder.gd`：TileMapLayer **一次性**读成 `GridState`
  - 认地形按**贴图文件名**（pavedtile/gravel/roughhewnrock/roughstone → 四种 CellKind）
  - 负坐标地图整体平移到 (0,0)；未画格子视为 OPEN
  - 之后棋盘状态的唯一所有者仍是 `GridState`（R-43）
- 新增 `tests/test_battle_board_builder.gd`（18 项）
- 映射抽查：`(2,2)=IMPASSABLE 且不可走`、`(7,8)=BLOCKER 且不可走`、`(0,0)=OPEN 可走`

## 第 25 轮 — 3v3 可视化自动演示（T-002b）

提交 `17be29a`。

| 新增 | 说明 |
|---|---|
| `ui/battle/unit_view.gd` | 圆点 + 血条 + 监视环 + 倒地灰化 + 阵亡叉号（只读 UnitState） |
| `ui/battle/battle_flow.gd` | 表现层推进循环，**await 只在这一层**；发 `event_played/finished/failed` |
| `ui/battle/battle_3v3_scene.gd` | 地图→棋盘→部队→会话→AI→视图 的装配与事件播放 |
| `data/battles/skirmish_3v3_arena.json` | 3v3 部队（复用 layla 模板 + 不同武器，出生格贴合手绘地图） |
| `scenes/battle/battle_3v3.tscn` | Terrain(用户地图) / UnitLayer / BattleHUD / Camera2D |

**实机结果**：6 大回合打完，defeat；画面可见 6 个单位、血条、倒地灰圈、阵亡叉号、HUD 显示回合与当前单位。

**修掉的三个 API/装配坑**：
- `TileSet.get_source_id_list()` / `get_source_name()` 在 4.7 **不存在**
- `@export var x: Node 类型` 不会被场景里的 NodePath 自动解析 → 改 `@export NodePath` + `get_node_or_null`
- `BattleScenario` 新增 `adopt_grid()`：用美术地图读出来的棋盘替换自带棋盘并重新落格

## 第三轮状态汇总

| 项 | 数值 |
|---|---|
| 测试套件 | 18 个（本轮 +7 套件） |
| 断言总数 | **781 项，全部通过** |
| 新增脚本 | 逻辑 4（pathfinder/scenario/downed_timer/reload） + AI 6 + 表现层 4 |
| 新增场景 | `tilemap_lab.tscn`（用户手绘） / `battle_3v3.tscn` |
| 新增数据 | `data/ai/weights.json`、`data/battles/skirmish_3v3_arena.json`、`balance.json` 的 `downed` 段 |
| 版本管理 | Gitee 私有仓库，本轮累计 **6 个提交**（`0ebdacb` … `17be29a`） |
| 仍未做 | 玩家操作（选中/移动范围/目标选择/技能栏）、伤害飘字、行动轴条、叙事气泡 |
## 第 26~34 轮 — 战斗界面收口（UI-09 → UI-14、UI-20/21/22、UI-24）与规则修订

这一轮从「能开火」推进到「像一款战棋游戏」：界面、反馈、时序、规则口径一起收。

### 交付

| 轮次 | 内容 |
|---|---|
| UI-09 | 上方角色栏：按定位的三种头像框（菱形/方框/圆环）+ 大头照 + HP/WILL 双条（数值移到条外） |
| UI-10 | 右方信息面板：当前角色/选中目标 + 武器/装备/Hediff 折叠 + 开火预判 |
| UI-11 | 数值来源：逐项写出 闪避 = DEF/(DEF+40) + 掩体 − 穿透、距离系数、命中、伤害构成 |
| UI-12 | 伤害飘字（0 伤害不发，R-05）；+B：XCOM 式圆角荧光描边、瞄准虚线（红线 ⇔ LoS）、敌方准星；+C：准星 → 虚线 → 飘字的完整时间轴 |
| UI-13 | 左方行动轴（对齐《崩坏：星穹铁道》）：横向头部裁切头像、我方蓝框/敌方暗红框、右侧局内 UID、当前行动者金色突出 |
| UI-14 | 回合/阶段横幅：淡入 → 停留 → 淡出，不阻塞推进 |
| UI-20 | 蹲伏：全 AP + 结束回合，按主武器 `shield` 特效选 Hediff，顺手清燃烧 |
| UI-21 | 协助撤退：相邻倒地队友 → `evacuate()`（永久离场算存活） |
| UI-22 | 副武器开火：复用 `AttackAction` 的 `p_cost`，1 AP、不结束回合 |
| UI-24 | 悔棋：走完还有 AP 才可撤销（含寻路缓存同步修复） |

### 规则修订

- **R-48**：LoS 由 Bresenham 改为 **supercover** —— 「线只要有一处红，瞄准就不成立」。修掉真实地形 25440 对里 1632 对（6.4%）的「A 看得见 B、B 看不见 A」，同时让瞄准线红段与判定完全等价。
- **R-49**：悔棋条件（走完还有 AP 才能撤）。
- **R-50**：撤退单位立刻离场并在原格留 `>>` 标记。
- 行动顺序改为**完全由各角色配置的 MOTIVE 决定**（删掉 arena 里 6 处 `level1_override`）—— 之前「Vesna 主动性最高却不是先手」就是它造成的。

### 数值

- 单位配置**拆成一人一份**（`data/units/{layla,linnea,sandrone,nicole,vesna,vodyanitsa}.json`）；
- 用户把 HP 改成 **9~16**（XCOM 尺度）、DEF 6~14；
- 武器伤害重标定：弓 12→**4**、连发 8→**2**（×3）、狙击 30→**8**（`def_pen` 0.35→0.15）、剑 18→**7**。

### 踩过的坑（都写进了 CONVENTIONS）

1. 头像框白块：三种框形状不同，不能用一个圆角矩形套；
2. 「红线却打中」有两层原因：红段用矩形求交误报 + LoS 本身不对称；
3. 走位动画不等补间 → 小人瞬移（`MoveAction` 不发 `MOVED` 事件，必须每步 `_sync_unit_positions()`）；
4. 悔棋与测试摆位绕过 `MoveCommit` → 寻路 AStar 缓存过期，那格被当成有人占着；
5. 测试断言写死数据文件里的数值 → 用户一调平衡就假红，改为从 json 读；
6. `unit_view` 的监视圈画在 `hp_text()` 的 `return` 之后（死代码，一直没画出来）。

---

## 第六轮 — 文档对齐 + 技术债立项（2026-11-22 19:55，**无代码改动**）

> 本轮不动 `scripts/`，只把「文档与代码/文档自身」的 7 处冲突摆到桌面上、逐条裁决并落账。
> 所有结论已写入 `DECISIONS.md` **A-31 / A-32** 与 `TASKS.md`。

### 先做的事：不靠文档，直接跑一遍

| 检查 | 命令 | 结果 |
|---|---|---|
| 引擎版本 | `Godot --version` | `4.7.2.stable.mono.official` ✅ 与文档一致 |
| 42 套件 | `-s res://tests/test_*.gd` 全跑 | **TOTAL=1560，ALL PASS** ✅ |
| 主场景 | `--quit-after 60` | exit=0，只有既有的 `2 resources still in use` ✅ |
| 3v3 演示 | `--quit-after 2400 res://scenes/battle/battle_3v3.tscn` | **`[Battle3v3] 结束: victory, 回合 6`** |
| 正式场景 | `--quit-after 400 battle_scene_innertest.tscn` | 6 个约定节点命中 / 棋盘 16×10 / 轮到我方 u2（AP 2，可达 96 格）✅ |

### 用户裁决（3 条）

1. **`battle_3v3` 回归基线改为 `victory, 回合 6`** —— 文档里的 `defeat` 是第二/三轮的历史结果，
   经武器伤害重标定（D-959）与 MOTIVE 排序修正（D-961）后已变；A-28 及 5 处引用一并更正。
2. **UI-16 其实已经做完** —— 图集切分 / 家具 / 植物都处理过了，**真正的缺口是「地图里没有声明占格数」**
   （32×32 = 1×1、32×64 = 1×2、**32×96 = 1×3**、96×32 = 3×1、64×64 = 2×2）。
   实现方式选 **方案 B：切分**（切成 32×32 落在相邻格），不用「一张图溢出渲染」。
   落账为 **A-31** + 新任务 **UI-16b**（TASKS_BATTLE §3.4，含 3 条验收 + 1 条反例）。
3. **场景脚本拆分单独立项 TECH-01** —— `battle_scene_innertest.gd` 实测 **1169 行**，
   拆分维度定为「每张地图都要复用的通用逻辑」vs「单关剧本内容」。落账为 **A-32**。

### 修正的 7 处文档冲突

| # | 冲突 | 处置 |
|---|---|---|
| 1 | `battle_3v3` 基线 `defeat` vs 实测 `victory` | DECISIONS A-28 / TASKS / TASKS_BATTLE 共 6 处更正，历史记录保留并注明 |
| 2 | UI-16 标 BLOCKED「图集行列数未确认」，但同文档 §8 未决 1 早已解决、仓库已有 284 个 wall 文件 | 改「切分已完成」，剩余转 UI-16b |
| 3 | 技能栏终态表写「7 可用 / 3 置灰」，实际 `implemented_count()` = 10 | 改「10 可用 / 0 置灰」，保留置灰机制给 UI-23 |
| 4 | 文件计数漂移（`systems/combat` 14→16、`ui/battle` 4→31、`core` 25→28+2、`data/units` 1→6） | ARCHITECTURE §6 / PROJECT_STATE §2.2 同步实测值 |
| 5 | CONVENTIONS 仍指「20261121_1452 是最新快照」、tests「18 个套件」 | 改为 20261122_1915 / 42 套件 1560 断言 |
| 6 | AGENTS §8.6「300 行红线」vs `battle_scene_innertest.gd` 1169 行 | 立 **TECH-01**（不立即拆，排在 UI-16b 之后） |
| 7 | 652 个未跟踪素材（pawns 594 / filth 36 / scaled 18 / gas 2 / 2 个漏提交 `.import`） | 用户裁决：**现在什么都不做**（没有换机器需求）；raw 未归一化图不进 git |

### 顺带澄清（不是冲突）

- `game/assets/scaled/` 现在只剩 18 个 pawn 文件（不是 D-910 记的 189 个）：
  提交 `8eb29e5`「处理成品覆盖回原目录，移除 assets/scaled（pawns 除外）」把成品搬回了
  `equipment/` / `ui/wall` / `ui/plant` / `ui/furniture` / `ui/button`，历史记录分层叠加、逻辑自洽。
- `filth`（18 张）与 `gas`（1 张）是**素材表里没有的新类别**，未处理、无任务承接 → 登记为 TASKS_BATTLE §8 未决 7。

### 状态

- 代码零改动；套件与断言数不变（42 / 1560，全绿）；
- 下一步：**UI-16b 占地声明（含 2 格/3 格验证）→ TECH-01 拆分 → M5 剩余**。

---

## 第七轮 — 素材类型与占地声明（UI-15 + UI-16 + UI-16b 合并交付，2026-11-22 21:10）

> 起点：用户给了五条素材原则，并澄清「UI-16 的切分其实早做完了，差的是**地图里没有声明一张图占几个格子**」。
> 交付：一张声明表 + 会读表的读取层 + 旧地图的无缝迁移。**没有动 `core/` 与 `systems/`。**

### 用户五条原则（原文口径）

1. 现在导入的四个素材本质上都是**地表**（地基，不算掩体/障碍）；
2. `assets/tiles` 全都是地表；
3. `assets/ui/furniture` 全是**半身掩体**；
4. `assets/ui/wall`：`rockflecked_atlas_m`（红）= 岩浆墙 = **纯障碍**，`sandbags_atlas` = **半身掩体**，其余全是**全身掩体**；
   目录里的大图是中间产物，最终不进项目；
5. `assets/ui/plant`：32×32 花草 = **纯装饰**；64×64 树 = **全身掩体且只占 1×1**（根部占一格、向上溢出 1 格）。

### 关键判断（先报冲突再动手）

| # | 发现 | 处置 |
|---|---|---|
| 1 | 用户说的「红色岩浆墙」实际是 **`rockflecked_atlas_m`**（实测均值 (218,37,0)），`rockflecked_atlas` 是灰的 (147,147,147) | 用户确认后按 `_m` = BLOCKER、灰色 = 全身掩体 |
| 2 | 「tiles 全是地表」与现有代码（gravel=可通过掩体等）+ 手绘地图（28 格掩体靠地表贴图冒充）直接冲突 | 用户给出最佳方案：**记住掩体位置，用墙/沙袋替换上去** → 迁移后棋盘逐格不变 |
| 3 | 装饰在 CellKind 里没有对应类型 | 装饰 → **OPEN** + 表里 `category: "decor"` 标签，**不新增枚举**（避免动 shared/ 与存档校验） |

### 交付

| 项 | 内容 |
|---|---|
| 声明表 | `data/ui/asset_declarations.json`：**12 条规则覆盖 264 个素材**（tiles 35 / furniture 46 / wall 128 / plant 55），6 个 menuicon 显式排除 |
| 解析器 | `scripts/shared/asset_declarations.gd`（零出边）：`resolve` / `validate` / `audit`；占格 `auto = 图尺寸/32`，显式占格必须 ≤ 图尺寸 |
| CellKind | 新增 `from_name()`：未知名字返回 -1，**禁止静默当 OPEN** |
| 读取层 | `TileMapBoardBuilder.build_layers([terrain, props])`：后层覆盖前层、多格按锚点展开、包围盒随占格撑大；不再硬编码贴图名 |
| TileSet | `battle_tileset.tres` 4 → **35 源**（source 0..3 顺序不变）；新增 `wall_tileset.tres` **128 源** |
| 场景 | 两个战斗场景各加 `Props` 层（排在 Terrain 之后、单位之前）；`battle_scene_innertest` 18 格、`battle_3v3` 48 格 |
| 清理 | 删 `tiles/underwall.png`（实测 1×1 像素的破损图）；8 张图集原图移出项目到 `_vendor/wall_atlas/`（gitignore） |
| 测试 | 新增 `test_asset_declarations.gd`（129 项，含 4 条反例）；`test_battle_board_builder.gd` 重写（34 项，含层序反例） |

### 迁移结果（用户要的「无缝过渡」）

| 场景 | 迁移前 | 迁移后 |
|---|---|---|
| `battle_scene_innertest` | 142 空地 / 8 可通过 / 10 不可通过 / 0 纯障碍 | **完全相同**（8 格→沙袋、10 格→岩石墙） |
| `battle_3v3` | 112 / 28 / 16 / 4 | **完全相同**（28→沙袋、16→岩石墙、4→岩浆墙） |

3v3 端到端回归仍打印 `[Battle3v3] 结束: victory, 回合 6`，与迁移前一致。

### 踩的坑

1. **`ext_resource` 写 uid 而 uid 缓存失配 → 整个 `.tres` 解析失败**，且 `-s` 里 `load()` 只返回 null、
   不打印原因；真相藏在 `--import` 的输出里（`Can't load cached ext-resource id: uid://...`）。排查了三轮，
   最终回到 A-25 的老结论：**生成的 .tres 只写路径**。
2. **编辑器会把内存副本盖回磁盘**：我直接重写 `battle_tileset.tres` 后，编辑器随后把它盖回 4 个源，
   而 headless 测试读磁盘照样绿 —— 症状是「测试绿、编辑器里没有」。改用 `filesystem_manage.write_text`
   通过编辑器写，才真正生效。
3. **多格物件只放锚点格时 `get_used_rect()` 只有 1×1**：必须先按声明把包围盒撑大再写格子，
   否则 1×3 的长桌只有第一格生效（测试当场抓到）。

### 状态

- 套件 42 → **43**，断言 1560 → **1994**，全绿；
- 主场景 `--quit-after 60` exit=0；`battle_3v3` = `victory, 回合 6`；`battle_scene_innertest` 7 个约定节点全部命中、棋盘 16×10；
- 实地目视：`Props` 层与 `Terrain` 层 `map_to_local` 完全一致（无偏移），墙/沙袋画在地表之上、单位之下；
- 下一步：**TECH-01 场景脚本拆分** → UI-18 / UI-19 / UI-17 → UI-23。

---

## 第八轮 — 树/家具/植物入 TileSet + 切图 + 掩体贴图口径（2026-11-22）

> 用户追加指令：让树、家具、植物也进 TileSet 并切图；测试图里的墙/沙袋换成 `r3c0.png`
> （该图是**单格孤立掩体**专用；我上一轮用的 `r0c3` 是**十字路口**型，用于四邻都有掩体的交叉点）。

### 交付

| 项 | 内容 |
|---|---|
| 家具切图 | 46 张 → **112 块 32×32**；原生 1×1 的 10 张原样保留，其余 36 张按 `<原名>_r{行}c{列}.png` 切块；多格原图移到 `_vendor/furniture_originals/` |
| 尺寸不丢 | 声明表新增 `sliced_objects`（36 条）：`tablelong_back: [1,3]`、`doublebed_back: [2,2]` … |
| 树 | 64×64 **单 tile** + `texture_origin = (0,16)`（不切） |
| 三个物件 TileSet | `wall_tileset.tres`(128) / `furniture_tileset.tres`(112) / `plant_tileset.tres`(55) |
| 场景 | `Props` 拆成 **`PropsWall` / `PropsFurniture` / `PropsPlant`**，排在 Terrain 之后、单位之前；两个场景都加 |
| 掩体贴图 | 两个场景的墙（含岩浆墙）与沙袋**全部换成 `r3c0.png`**；棋盘类型逐格不变 |

### 为什么树不切

树的语义是「根部 1 格 + 精灵向上溢出 1 格」。用**单个 tile + `texture_origin`** 是「一次点击摆一棵」；
切成上下两块则要摆两格、且上半块所在格逻辑上是空地 —— 多一次操作、多一个出错点。

### 实测得到的两条引擎行为（写进 CONVENTIONS）

用 `SubViewport` + 读像素做了 1:1 测量（64×64 树放在 32×32 格子上）：

| 设置 | 底边相对格底 | 水平中心相对格心 |
|---|---|---|
| 不设 origin | **+14px（偏低）** | 46 vs 48（≈居中） |
| `origin=(0,16)` | **−2px（≈齐平）** | 46 vs 48（仍居中） |

结论：① **比格大的 region，Godot 默认「居中」绘制**；② `texture_origin` 的生效方式是 **draw = base − origin**
（想让精灵上移 16px 要写 `+16`，写 `-16` 反而下移 —— 我第一次就写反了，靠这个测量才纠正）。

### 状态

- 43 套件 / **2342 断言**全绿（+348：家具切块进了 `test_resource_refs` 的扫描面，断言从 379 涨到 719）；
- `battle_3v3` 仍 `victory, 回合 6`；`battle_scene_innertest` **9 个约定节点**全部命中、棋盘 16×10；主场景 exit=0；
- 实机目视：墙上/沙袋换成孤立掩体图后，棋盘上 18 个掩体各自独立、不再有十字连接感。

---

## 第九轮 — TECH-01 战斗场景脚本拆分（2026-11-22 23:10，纯重构，零新增功能）

> 起点：`battle_scene_innertest.gd` **1169 行**（AGENTS §8.6 红线 ×约 4），同时承担装配 / 输入 /
> 意图提交 / 事件播放 / 视图同步 / HUD / 悔棋 / 关卡特有内容。
> 目标：按「每张地图都要复用的通用逻辑 vs 单关剧本内容」拆开，**行为零变化**。

### 拆出的 6 个地图级通用组件

| 模块 | 行数 | 职责 |
|---|---|---|
| `battle_hud.gd` | 246 | 三栏 + 行动轴 + 横幅 + 技能栏 + 悔棋按钮的建与刷新 |
| `battle_unit_views.gd` | 183 | 单位视图创建 / 位置同步（唯一 await 入口）/ 离场与 `>>` 标记 |
| `battle_board_presenter.gd` | 137 | 选中 / 范围 / 瞄准虚线 / 探身箭头 + 红段不变量自检 |
| `battle_presenter.gd` | 269 | 推进循环 + 事件播放 + 开火时间轴（await 集中点） |
| `battle_intents.gd` | 308 | 点击 / 技能分发 / 意图→Action / 协助撤退 / 输入路由 |
| `battle_undo_controller.gd` | 106 | 悔棋（R-49） |

场景从 **1169 → 357 行**，剩下的全是：导出路径、节点绑定、装配顺序、facade 转发、参数注释。

### 两条关键设计决定

**① 组件之间不互相引用类型，跨组件动作走宿主 facade。**
需要「清选中 / 推进 / 写日志 / 改 move_range」时调 `host._clear_selection()` 之类；
组件之间零类型依赖，因此**没有解析环**（A-29 的教训）。依赖图是 DAG：
`hud / views / board / undo`（叶子）← `presenter` ← `intents` ← 场景。

**② 场景保留同名 facade，测试一条不动。**
`_on_click` / `can_undo` / `presentation_log` / `_pending_enemy_*` / `_unit_views` 都是 7 个场景测试的既有 API。
保留它们才能证明「零行为变更」：**87 项场景断言原样全绿**。

### 交付后的结构（可复用性）

- 做新地图 = 复制场景 + 换 `scenario_path` + 画图；**6 个组件一行不用改**；
- 做剧本 = 只动场景层（出口条件、演出、节奏参数）；
- 表现参数（`pacing_enabled` / `*_seconds` / `presentation_log`）都留在场景上，测试中途改立刻生效。

### 状态

- 43 套件 / **2342 断言全绿**（重构不新增断言，数量与第八轮一致 —— 这正是纯搬移的判据）；
- `battle_3v3` 仍 `victory, 回合 6`；`battle_scene_innertest` 9 个约定节点全命中、棋盘 16×10；
- 主场景 `--quit-after 60` exit=0。

### 遗留（如实记录）

目标写的是「场景 ≤250 行」，**实际 357 行**。差额来自：facade 一行一条（约 60 行）、
导出与 40 个字段的注释（约 110 行）、`_ready` 的装配顺序（约 60 行）。
要继续压只能让测试直接依赖组件（改测试属于另一个任务），本轮不做。

---

## 第十轮 — 用户实机报的两个 bug（2026-11-22）

> 用户发来一张实机截图，指出两个问题。两个都不是「文档说的」，是真机看到的。

### ① 敌方站在掩体上探身射击（规则漏洞 → **R-51**）

查证过程：写了一个临时体检脚本，逐回合审计「有没有人站在不可走的格子上」。结果是
**u12（敌方）站在半身掩体 (9,1) 上** —— 不是站在墙上（墙本来就走不上去），而是**沙袋**。

- 沙袋是 `PASSABLE_COVER`，**可通行**（R-12），所以走上去本身合法；
- 但 `CombatPeek.find_cell` 只看「射线上有掩体格 + 相邻格可通行 + 判定格有 LoS」，
  **没看本人是不是就站在掩体上** —— 于是站在沙袋上的人也能「探身」到隔壁再开火。

修法（R-51）：`find_cell` 加一条前置 —— `basis_cell` 是掩体（`is_cover`）或不可通行（防御性）→ `NO_CELL`。
攻防共用这个函数，所以监视者（R-47）站在掩体上时也不再给判定格（它本来就暴露，行为自洽）。
**不禁用「走上半身掩体格」**：那是 R-12 明写的规则。

### ② 探身后箭头不消失（TECH-01 搬移时漏搬了一行）

原 `_present_player_shot` / `_present_enemy_shot` 的第 ④ 步是**三条**：清准星、清瞄准线、**清探身箭头**。
TECH-01 搬到 `battle_presenter.gd` 时只搬了前两条 → 箭头留在棋盘上。已补回 `board.set_peek_arrow(null)`。

### 断言（都要能失败）

| 套件 | 新增 | 注掉修复后的结果 |
|---|---|---|
| `test_combat_peek` | 3 项（站沙袋不许探身 / 站墙不许探身 / **对照**：同样布局站空地仍能探身） | **2 项红**（对照项仍绿，证明不是「永远返回 NO_CELL」） |
| `test_ui_battle_enemy_shot_timeline` | 4 项（敌我各「前置挂箭头 → 结束后必须已清」） | **2 项红** |

两条修复都做过「先注掉、确认红、再恢复」的验证，不是靠「代码看起来对」。

### ③ 探身还必须与掩体「正交相邻」（**R-52**）

用户接着报：Vesna 与掩体是**斜对角**，却仍被判成探身射击。

- 原实现只校验**判定格**与掩体相邻（还允许斜邻，注释写着「肩头越过墙角」），
  **从不校验本人与掩体的关系**；
- 用「12×8 单掩体棋盘全枚举」扫出真实反例：掩体 (5,4)、本人 (4,2)（曼哈顿距离 **3**，压根不相邻），
  旧实现仍挑 (4,3) 当判定格 —— 因为 (4,3) 与掩体斜邻、又恰好与本人正交相邻；
- 修法：收集射线上掩体时同时记录「本人是否与其中一堵**正交相邻**」（曼哈顿距离 == 1），否则 `NO_CELL`；
- 判定格与掩体仍允许斜邻（那是绕过墙角的几何形态），收紧的是**本人**这一侧。

### ④ 用户第三次报：**红线却打中** = R-14 的实现错了（不是重构回退）

`CombatTargeting.can_be_targeted()` 里写着：

```gdscript
if target_is_exposed:
    return true          # ← 只要「在监视中」就直接可选中，完全没判 LoS
```

R-14 原文是「可选中 = LoS 畅通 **或**（目标探身 **且** 紧邻射线上某个不可通过掩体）」。
实现把第二个分支写成了「无条件放行」，于是**任何监视者都能被隔墙打** —— 瞄准线红成一片，子弹照样飞。

**为什么以前没暴露**：以前探身很宽松（斜角/隔格都算），监视者几乎总能拿到一个可见的判定格；
R-51/R-52 收紧后，监视者经常**没有**可用探身格，而短路仍在放行 → 症状立刻显形。

**修法**：删掉 `target_is_exposed` 参数，`can_be_targeted(攻击方, 判定位置, 格型)` 只判「能不能看到判定位置」。
探身的效果本来就体现在「调用方传进来的就是判定位置」这件事上。调用方 `attack_resolver` 传 `defender_los_cell`；
另外三处（will_broadcaster / ai_move_planner / overwatch_module）原本就传 `false`，去掉实参即可。

### ⑤ 用户第四次报：全倒地后**界面看不到 victory / defeat**（A-33）

查证结论：**逻辑层没问题**。`TurnManager.is_defeat()` / `is_victory()` 判定正确，`advance()` 会返回 `BATTLE_OVER`，
`_advance_impl` 也确实写了 `战斗结束：defeat`。问题在表现层两处：

1. 结果只写在**顶部那行小字**里，不醒目；
2. **结束后输入没冻结** —— 随后点一下棋盘，`intents.on_click` 就把 HUD 文案覆盖成「选中 u…」。
   于是玩家看到的就是「全倒地了，界面上什么都没有」。

修法（写进 **A-33** 作为表现契约）：

| 项 | 做法 |
|---|---|
| 醒目 | `BattleTurnBanner.show_result()`：常驻**不淡出**，胜利金色「胜利 · VICTORY」/ 失败红色「失败 · DEFEAT」，大字居中 |
| 不被覆盖 | `intents.on_input` / `on_click` 开头 `if session.is_over(): return` |
| 兜底 | `BATTLE_OVER` 分支同时调 `hud.show_result()` 与写 HUD 文字 |

踩到的细节：第一版只把 `tick()` 的 `_active` 保住，忘了 `_alpha_at()` 仍会走到淡出 → 横幅「还在但透明」，
断言里加 `alpha > 0.99` 才抓到，已修。

### 全盘不变量扫描（这次不是抽样）

写了个临时脚本，把**每个单位摆到棋盘上每一个可走格**、对**每一个敌人**、**监视开/关两种局面**各算一次预判，
然后检查「合法开火」的瞄准线里有没有红段：

```
合法开火=1970  其中探身=166  违规(远程合法却有红线)=0
```

即：**1970 次合法开火、166 次探身，没有一次是「红线却打中」**。扫描脚本用完即删。

### 顺带查出两个「被旧规则掩盖」的问题

1. **`test_ai_brain` 的一条对照断言一直在吃斜角探身的红利**：它把 `actor_cell` 写成了上一段场景的 (1,1)，
   而目标在 (5,3)、墙在 (3,2) —— (1,1) 根本够不到那堵墙。R-52 之后立刻红，坐标改回本段的 (2,2)。
2. **`test_grid_and_targeting` 里「探身 -> 可选中」的断言**，实际验证的是「隔墙也能选中」，与本轮修正冲突，
   已改成正确口径：「探身也不许隔墙打」+「判定格可见则可选中」。

### ⚠️ 连带影响：3v3 的 AI 对 AI 结果变了

| 条件 | 结果 |
|---|---|
| R-52 关（旧规则） | `victory, 回合 6` |
| R-52 开（新规则） | **`defeat, 回合 28`** |
| R-52 开 + **R-14 实现修正** | **`victory, 回合 25`**（最终基线） |

A/B 实测确认就是 R-52 造成的：旧成绩是被「过宽的斜角探身」抬上去的。
收紧之后 AI v1 常常找不到合法射击位、双方互相绕圈，回合数暴涨。
**这不是回归 bug，而是 AI v1 的短板暴露**（不会「为了合法射击位置而移动」，T-111），
已把新结果登记为回归基线，并在 A-28 / T-111 里写明「AI v2 补上重新站位后应恢复」。

### 状态

- 43 套件 / **2367 断言**全绿（+25）；
- 主场景 exit=0；`battle_scene_innertest` 9 个约定节点命中、棋盘 16×10；
- `battle_3v3` 基线更新为 **`victory, 回合 25`**（原因见上：探身规则变严 + R-14 修好）。

### 多格测试的调整

家具切完后项目里**没有任何多格素材**了，`test_battle_board_builder` 的「1×3 展开」用例改为
**自造一张声明表**（把 64×64 的树声明成 1×2）跑同一段代码路径 —— 保证将来加回多格物件时逻辑仍被覆盖，
同时加了一条反例：同一张图用默认表解析必须只有 1×1（证明多格是「声明说了算」，不是「图说了算」）。

- 套件 19 → **42**，断言 952 → **1560**，全绿；
- `battle_scene_innertest` 可完整手动操作；`battle_3v3` 冒烟 `victory / 回合 6`；
- 剩余：M5 素材接入（UI-15/17/18/19 可做；**UI-16 切分已完成**，只剩 UI-16b 占地声明）、UI-23 元素技能（阻塞 T-107，用户定最后做）、平衡 T-953 待裁决。

---

## 第 11 轮 — UI-18 子弹贴图 + UI-19 状态指示器图标

> 用户 2026-11-22：「现在可以继续做 UI-18 和 UI-19 了」，并说明已装 **Spine 支持模组**，
> 但那是给**小人分层精灵（UI-17）与技能特效**用的，本轮不碰。

### 先摸清素材现实（和文档写的不一样）

| 文档写的 | 实际 | 处理 |
|---|---|---|
| UI-18：projectile 18 张 **64×64**，显示 0.5× | 实际是 **32×32** | 显示 22（约 0.69×）：画满 32 会盖住整格像地块，18 又太小认不出是子弹 |
| UI-19：状态图标 **128×128**，显示 16~24px | 实际是 **36×36**（D-964 已就地缩过） | 显示 18（0.5×） |

### UI-18：子弹贴图（数据驱动，不猜）

- 弹道素材挂在**武器定义**上：`data/weapons/*.json` 新增 `"projectile"` 字段
  （`bow_01`→`arrow_small.png`、`burst_rifle`→`bullet_small.png`、`sniper_01`→`bullet_big.png`、`sword_01`→空）；
- `WeaponDefinition.projectile` → `AttackPreview.projectile_path` → 表现层，全链路只有一个来源；
- `BattleFx.Projectile`：内嵌 Node2D，自己按 `tick(delta)` 走 `from.lerp(to)` 并朝飞行方向旋转，
  **不 await**（A-05），飞完由 `BattleFx.tick` 摘除；
- 时长按距离算并夹在 `[0.06, 0.20]` 秒（贴脸不闪、远射不墨迹）；
- 发射时机放在**停留结束、收线之前**：子弹飞出 → 结算 → 飘字，视觉上连成一条；
- 近战（`sword_01` 的 `projectile` 为空）**不画弹道**，有断言守着。

### UI-19：状态指示器图标

- `UnitView.status_icon_paths()` 返回**素材路径**（纯数据，可断言），顺序固定「阵亡→倒地→撤离→眩晕」；
- 图标画在单位**右侧**一行（不跟头顶血条/血量数字抢位置），每个带一层暗底片 ——
  素材是红叉/黄叹号/灰「STUN」字样这类细字形，直接压在浅灰掩体上会糊（和 `enemy_aim` 当年一样的问题）；
- 眩晕由 **Hediff 推导**（`has_hediff("stun")`），不另立布尔状态；
- 素材缺失 → 自绘兜底（红叉 / ↓ / » / !）；**阵亡分支改成「素材优先」**：否则单位身上一个叉、旁边又一个叉。

### 验证

| 层面 | 断言 |
|---|---|
| 武器数据 | `test_attack_resolver` +6：三把远程武器都带弹道素材且**文件真实存在**，近战必须为空 |
| 表现组件 | `test_ui_battle_fx` +17：三层降级（空路径 / 素材缺失 / 正常）、飞一半的位置与朝向、飞完自动清理、时长上下限 |
| 单位视图 | `test_ui_battle_unit_view` +11：尺寸 0.5×、四素材存在、倒地/阵亡/眩晕三种映射、眩晕由 Hediff 推导、缺失走兜底 |
| **接线** | `test_ui_battle_scene_flow` +18：武器 → 预判 → `_fire_projectile` 真的打出子弹且素材一致；近战不出弹道；倒地单位视图带 pawnisdown、敌方阵亡带 pawnisdead |

断言 2367 → **2411**，43 套件全绿；主场景 exit=0；`battle_3v3` 仍 `victory, 回合 25`。
另用 SubViewport 放大渲染做了**目视验收**（浅色地面上图标清晰、阵亡只剩一个叉、子弹六种贴图尺寸合适）。

### 用户复验后立刻报的 bug：子弹竖着平移（修于同一天）

> 用户：「子弹是整个平移着飞过去的！按理来说子弹头应该指向发射方向，现在无论发射方向是什么，
> 子弹都是整个竖着平移飞过去的。」

**根因**：素材（`arrow_small` / `bullet_small` / `bullet_big` …）是**朝上**画的，
而 `Vector2.angle()` 的 0 度是**朝右**。我直接写了 `rotation = (to - from).angle()`，
等于让「朝上的弹头」永远指向上方 —— 平飞（角度≈0）时看起来就是竖着平移。

**更糟的是：我自己的断言把这个 bug 当成了正确行为** ——
原断言是「右飞时 `absf(rotation) < 0.01`」，正好就是错误实现的输出。测试是绿的，bug 是真的。

**修法**：`rotation = direction.angle() + PI * 0.5`（素材朝上 → +90°），
并加 `heading_degrees()` 让「朝向」变成可断言的量。

**新断言（把四个方向都钉住，不许只测 0 度）**：右=+90° / 下=180° / 左=−90°（270°）/ 上=0° / 右下斜=135°，
外加「零长度方向不产生 NaN」。目视验收：一张图里五枚箭分别朝右、右下、下、左下、左，弹头全部指向飞行方向。

---

## 第 12 轮 — T-111：AI 学会「为了更好的射击位置而移动」

> 用户 2026-11-22：「我选择先做 T-111，然后敌人 AI 验收完，再去做 UI-17。」

### 问题

v1 的 AI 只要有一点视线就开火：站在掩体后吃 +40% 也照打、距离拉满吃命中衰减也照打，
却不肯花 1 AP 挪到侧翼。R-14/R-51/R-52 把探身收紧之后，这个短板直接把 3v3 拖到 25 回合。

### 做法

- `AiMovePlanner.best_firing_spot()`：在 SPEED 步内枚举落点，对每个落点算**从那里开火的期望分**
  （复用 `AiTargetScorer.best()`，与真正开火同一条结算链），再扣 `travel_penalty × 步数`；
- `AiBrain._decide_reposition()`：把「走位后开火」和「原地开火」摆在一起比，
  **高出 `reposition_margin`（JSON，默认 15%）才走**；否则照旧原地打；
- 硬约束：≥2 AP、走完仍剩 ≥1 AP、必须扣路程、只用同一量纲的期望分比较（详见 A-35）。

### 为什么不会来回晃

每一步都花 AP，而走位要求 ≥2 AP；走到新位置后它本身就是候选集里的最优（搜索排除原地），
再走只会更差还要扣路程 —— **结构上**每回合最多走一两次，不需要额外的记忆/冷却。

### 验收（用户要的「敌人 AI 验收」）

| 指标 | 结果 |
|---|---|
| `battle_3v3` 回合数 | **25 → 12**（两次复跑同值） |
| 决策分布（无窗口跑整局） | `best_target` 17 / `better_position` 17 / `empty_magazine` 1 / **`reposition_to_fire` 4** |
| 同一单位连续移动最长 | 2 次（>3 才说明在晃） |
| `nothing_to_do` 空转 | 0 次（不会站着浪费回合） |
| 隔墙开火 | 0 次（既有 1970 次全盘扫描仍在守） |

### 顺带修掉一条**测试脆弱**（不是产品问题）

`test_ui_battle_scene_flow` 里「开火后攻击者 AP 归零」是挑错了代理量：
T-111 之后 AI 打得快，一枪结算完就跨了大回合，**AP 在新大回合被重置**（实测 u1: 1 → 2），
断言就红了。改成两条真正代表「这一枪提交并结算了」的断言：目标掉血/失能、HUD 报告了这一枪。

### 状态

- 43 套件 / **2430 断言**全绿（2417 → 2430，ai_brain +12、scene_flow +1）；
- 主场景 exit=0；`battle_scene_innertest` 9 个约定节点、棋盘 16×10；
- `battle_3v3` 基线：`victory, 回合 25` → **`victory, 回合 12`**。

### 用户实机复验后的图标改法（当天）

> 用户：「（1）倒地是叉叉可以直接打在小人身上。黄色感叹号则是在小人右上角显示，并且晃动
> （您可以搜索一下环世界的状态图标是什么样子的，和环世界保持一致）。（2）都不需要黑底。
> （3）一般来说，状态图标都在小人所在的本格内标出，不延伸到其他格子。」

| 改动 | 之前 | 现在 |
|---|---|---|
| 阵亡叉 | 旁边一个黑底徽章 | **打在小人身上**（先画暗掉的躯体，再居中叠叉） |
| 倒地/撤离/眩晕 | 单位右侧一行、静止 | **本格右上角**一行、`sin` 上下轻浮（幅 1.2 / 速 5.0） |
| 黑底 | 一层半透明暗圆 | **去掉** |
| 越格 | 靠肉眼 | `status_icon_rect()` 唯一摆位入口 + 断言（含所有晃动相位） |

指标：`STATUS_ICON_SIZE` 18 → **13**（右对齐、两个图标也能塞进一格）；`_process` 只在有图标时推进相位并重绘。
断言 2430 → **2440**（单位视图 21 → 31）。

---

## 第 13 轮 — UI-17 竖直切片：Layla 换成真小人

> 用户：「在 rimworld 里面小人其实是宽 0.8 格，高 1.6 格左右。您现在可以先把六个小人里面的 Layla 换成实际的小人。」

### 先摸清素材（又是一个「文档没写、得自己量」的）

Layla 的图层在 `assets/ui/pawns/`：`game_char_body/layla_Female_{south,north,east}.png`、
`game_char_hair/layla_*.png`、`game_char_headgear/laylaheadgear_*.png`，都是 **256×256 整幅画布**，
真正有像素的范围只有 **135×181**（south）。所以：**按内容包围盒缩放**，不是按画布 ——
否则不同角色会因为留白不同而忽大忽小、脚也踩不到同一高度。

### 做法

- 新模块 `scripts/ui/battle/pawn_sprite.gd`（`PawnSprite`，纯表现层）：回答「画哪几张图 + 画在哪个矩形」；
- 高 **1.6 格**、脚底在格中心下方 6 px、三层（body→hair→headgear）**共用同一个画布矩形**；
- 3 向素材 + **西向用东向翻转**；按位移自动转身（横向看东西、纵向看南北）；
- 单位配置 `data/units/layla.json` 加 `pawn` 段（三段路径）；`UnitState.pawn_layers()` 只存不解释；
- 没有 `pawn` 段 / 素材缺失 → **退回原来的自绘圆点**（其余 5 个角色目前就是这样）。

### 用户当场纠正：少了「通用身体 + 通用头部」两层

> 用户：「您做的 Layla 小人少了 preset 预设层，因此她没有脸和身体！一个小人由以下几个部分组成：
> preset/bodies 的体型（Layla 属于 naked_female）、preset/heads/female 的头部（female_average_normal）、
> game_char_body 的角色衣物、game_char_hair 的头发、game_char_headgear 的头冠（部分角色没有，合并进头发）。」

确实做错了：我第一次只接了「角色自定义」的三层（把 `game_char_body` 当成身体，其实是**衣物**），
于是小人没有脸也没有身体。现在改成 **5 层**：

```
body     preset/bodies/naked_female_{front,side,back}        128x128  通用身体
head     preset/heads/female/female_average_normal_{front..} 128x128  通用头部
apparel  game_char_body/layla_Female_{south,east,north}      256x256  角色衣物
hair     game_char_hair/layla_{south,east,north}             256x256  角色头发
headgear game_char_headgear/laylaheadgear_{south,east,north} 256x256  角色头冠（可缺）
```

两个新发现：

1. **两套素材命名完全不同**：通用层用 `front/side/back`，角色层用 `south/east/north`；
   `PawnSprite.layer_path()` 按「是不是通用层」选后缀表（south→front / north→back / east→side）。
2. **两套素材画布尺寸也不同**（128 vs 256），但表示**同一块美术空间** ——
   所以每层铺进**同一个矩形**即可自动对齐（256 画布是 2 倍分辨率，不是 2 倍大）。
   缩放与落点改由**通用身体**决定（只有它知道「人有多高、脚在哪」）：身体内容高 = 1.6 格、身体底边 = 格中心 +6px。
3. 按用户要求把 **hair 上移 5%、headgear 上移 7%**（占画布高度的比例，与画布尺寸无关），把脸露出来。

验证补强：新套件扩到 **31 项**，其中「只给身体+头部」必须画出裸体小人、「只给角色层（缺通用层）」必须退回圆点。

### 第二次纠正：太宽 / 看不见脸 / 头发贴身体 —— 都是**画法**错，不是偏移量错

> 用户：「宽度已经超过1格了，另外脸都看不见了，头发离身体太近。后面的三张小人才是正确拼合后应该有的样子。
> 您拼好后可以把这个相对偏移量记下来，因为绝大部分小人的图层间相对偏移量都是固定的。」

于是用 Python 按「同一块画布平铺」把 5 层合成出来，和用户给的三张参考图对比 —— **参考图就是平铺合成**。
也就是说：**层间相对偏移量 = 0**，不需要任何手工位移。我的渲染之所以不对，全是三个算术/画法错误：

| 错误 | 症状 | 修正 |
|---|---|---|
| 尺度按**身体**高定（1.6 格） | 整只放大 33%，**宽度到 1.44 格** | 按**整体**定，并取「宽 ≤1 格 / 高 ≤1.6 格」更紧的一条 → 实际 1.00 格宽、~1.47 格高 |
| 给 head/hair/headgear 加了 `HEAD_SCALE=1.5`（照搬 RimWorld 的 BaseHeadSize） | 兜帽被撑到 1.4 格宽，头也偏大 | 这套素材是**平面拼装**设计的，头部不放大 → `HEAD_SCALE=1.0` |
| **把整张 256 图压进它自己的内容包围盒** | 每层都被拉伸错位：兜帽只剩一半、头发糊到脸上（「脸看不见」的真凶） | 每层都把**整张画布**铺进同一个正方形 |

另外把绘制顺序改成 **body → head → hair → apparel → headgear**：Layla 的大兜帽属于 `apparel`，
必须盖在头发上面（否则头发跑到兜帽外面）。

修正后 `SubViewport` 放大渲染的三个朝向与用户给的参考图**逐像素同构**（只是缩放假不同）。
断言 31 → **33 项**（改用「整体宽 = 1 格上限 / 整体高 ≤1.6 格 / 身体宽约 0.7 格」）。

### 用户用调参器摆定层间偏移（同一轮）

> 用户导出：`order = body,head,hair,apparel,headgear`，`head/hair/headgear` 的 `dy = -0.25`，其余 `dx=dy=0, scale=1`。

固化进 `PawnSprite.LAYER_DY_RATIO`：**头部系整体上移 25% 画布高度，身体与衣物不动**。
为什么必须上移：通用头部是「身体」的一部分，平铺会让脸落在胸口位置、被 `apparel` 的兜帽整个盖住 ——
这正是「小人没有脸」的第二个真因（第一个是画法错位）。

效果：Layla 实际 **0.88 格宽 × 1.60 格高**，兜帽/头发/脸的位置与参考图一致。断言 33 → **37 项**。

**同时修了调参器一个会误导人的问题**：浏览器在 `file://` 下读不到图片像素（canvas 被污染），
包围盒退化成「整张画布」，于是它报的 `height_cells=1.25 / canvas_px=32` 是算歪的。
现在改用预生成的 `tools/layer_bbox.json`，页面上报的宽高就是真值。

### 用户：小人还是机械平移、不会转向

`UnitView.move_to()` 里算了 `advance_facing()`，但**没有 `queue_redraw()`** ——
转向改的是「画哪张图」而不是 transform：补间每帧在动 `position`，但 `_draw` 不会因此重跑，
所以画面永远保持第一次画出来的朝向。加一行「朝向变了就重绘」即可。

现在行为：**向右 → 东（侧脸朝右）· 向左 → 东向镜像（侧脸朝左）· 向上 → 北（背部）· 向下 → 南（正面）**，
斜向取主轴（|dx|≥|dy| 看东西，否则看南北），原地不动不改朝向。断言 37 → **44 项**。

---

## 第 14 轮 — Vodyanitsa：AI 生成图 → 与 Layla 同规格的图层

### 素材现状

她的 6 张图是 AI 生成的 **JPG（白底；1536² / 1088×2048）**，不能直接用。
原图已备份到 `_vendor/vodyanitsa_originals/`（gitignore），项目里的原 JPG 原样保留。

### 烘焙流水线（可复用于其他 AI 角色）

1. **去白底**：从四角/四边泛洪填充（thresh=46）再把填色区设 alpha=0 —— 只吃与边缘连通的白色，衣服内部的白色不受影响；
2. **去水印**：AI 图右下角「豆包AI生成」是独立小色块，在 1/8 尺度做连通块标记，只保留与主体连通的部分（QA：每张图碎块数 = 1）；
3. **归一化**：按图层类型套 Layla 的目标尺寸 —— 衣物内容高 **137**、底边 **238**；头发内容高 **139**、底边 **209**，水平居中；
4. **输出**：256×256 RGBA PNG，命名与 Layla 同构。

### 接进游戏时踩到的三个坑

1. **白色身体透出来**：她的 AI 衣物是「整件连衣裙」，盖不住通用裸体 → 新增单位开关 `show_body: false`；
2. **头的比例不对**：preset 头部对她太大（黑色描边从头发里冒出来）→ 新增 `head_scale`，她取 **0.6**；
3. **真 bug**：`draw_into` 只应用了 `dy`，没应用每层的 scale/dx —— 所以 `head_scale` 写多少都看不出变化（渲染出来**字节完全相同**才发现）。已修：按画布中心缩放 + 偏移。

### 调参器 v2（用户要求「能自己拉伸图层」）

- 选中图层后画布上出现**选中框 + 8 个把手**：拖把手 = 拉伸（X/Y 独立），拖框内 = 平移；
- 每层参数改为 `dx/dy/sx/sy`（画布百分比 + 拉伸比例），数字框可手输；
- 导出 JSON 增加 `bake` 段：直接给出「原始内容尺寸 × 拉伸比例 = 目标内容尺寸」，我按它反向烘图；
- 「复位当前层 / 全部复位 / 复位并按宽度 1 格」三个按钮。

### 状态

44 套件 / **2484 断言**全绿；`battle_3v3` 仍 `victory, 回合 12`。
### 两个「看起来一样」的坑

1. **染色不能写 `canvas.modulate`**：那个属性在 `_draw` 结束后才参与渲染，画完再改回白 = 完全没染。
   第一版倒地/阵亡/健康**三种状态长得一模一样**，改成 `draw_texture_rect(..., modulate)` 才对。
2. **阵亡的叉要打在身体中段**：分层小人的身体在格中心**上方**，画在原点会落到脚底；
   而且素材偏深色，纯红叉压上去看不清 —— 先描一层深色边再盖红。

### 验证

| 项 | 结果 |
|---|---|
| 新套件 `test_ui_battle_pawn_sprite` | **26 项**：素材齐全（3 向 × 3 层）、高 1.6 格、脚底在格内、头顶溢出、左右对称、三层同框、3 向 + 西向翻转、按位移转身、空配置/缺素材退圆点、Layla 拿到小人而 Linnea 仍是圆点、血条在头顶上方 |
| 全套件 | 43 → **44 套件**，断言 2440 → **2466**，全绿 |
| `battle_3v3` | 仍 `victory, 回合 12` |
| 目视 | `SubViewport` 放大 4.5×：南/东/北/西四向、健康/倒地/阵亡三态，格子参考框确认「脚在格内、头溢出上一格」 |

### 还剩（UI-17 后续）

- 另外 5 个角色（Linnea / Nicole / Sandrone / Vesna / Vodyanitsa）的 `pawn` 段 + 素材核对；
- 服装层（`preset/apparel`）、武器层；
- Spine 骨骼动画（待机呼吸 / 开火 / 倒地）—— 插件已装、**素材还没有**，先不做。

---

## 第 15 轮 — 六个小人全部组装完成 + 调参器 v3（分方向）

### 15.1 调参器从「能拖」进化到「能分方向调」

| 版本 | 关键变化 | 触发原因 |
|---|---|---|
| v1 | 5 层拖动 + 改层序 + 导出 | 用户提出「我自己摆第一个」 |
| v2 | 每层**框选 + 8 把手拉伸**（X/Y 独立）、导出反向烘图参数 | 用户要求「我能自己拉伸变形」 |
| v3 | **正面/侧面/背面各存一套**、导出三段 JSON | 用户发现「三个方向的图不一样，得分别手 k」 |

### 15.2 调参器踩过的四个坑（都修了）

1. **输入框乱跳**：`draw()` 每次都重建图层列表 DOM，正在编辑的输入框被替换；全局 keydown 不区分焦点，往缩放框里打 `3` 会顺手切成第 3 层。修：只同步数值不重建、焦点在输入框时键盘归输入框；
2. **没点把手也被拉伸 / 头像被弹飞**：把手命中框是 14×14 正方形且和内容框重叠，小图层上 8 个把手盖满整个框；拉伸没有拖动阈值，单击就把尺寸压到下限再按锚点重算中心 → 整层飞出画面。修：把手**画到框外 8px** + 圆形 6px 命中 + 3px 拖动阈值 + 尺寸/偏移夹紧 + `Ctrl+Z`；
3. **「我拉大一层，反而所有层缩小」**：全局尺度 `canvasSide` 之前每次操作后都按内容重算，内容变大 → 全局变小。修：全局尺度只由「整体尺度」框/切角色决定，其余操作一律不动它；
4. **网页和游戏整体错位 13px**：网页把画布方块摆在固定点，游戏是按「通用身体内容底边 → 格中心 +6px」反推。修：网页也用同一个锚点（数值核对三图层差 **0.000px**）。

### 15.3 游戏端新增的三个数据开关

| 开关 | 作用 | 谁在用 |
|---|---|---|
| `show_body` | 不画通用裸体层 | Vodyanitsa 的衣物自带腿 |
| `head_scale` | 只缩通用头部 | Vodyanitsa 取 0.6 |
| `layer_order` | 覆盖该角色的层序 | Vodyanitsa 头发压裙子外（Layla 相反） |
| `layer_fit` | **按朝向**的逐层 `{dx, dy, sx, sy}`，有则完全覆盖默认值 | Vodyanitsa 三方向各一套 |

### 15.4 宽度口径（用户拍板）

**正面/背面 ≤1.00 格；侧视不限宽**（侧视宽度主要由头发/披风决定，只受高度 ≤1.6 格约束）。
实现：`SIDE_MAX_WIDTH_CELLS = 3.0`，`canvas_rect()` 按朝向选上限。

### 15.5 四角色汇编（三次才做对）

| 尝试 | 做法 | 结果 |
|---|---|---|
| ① | 用 `ALL_CHARACTERS/Things/Apparel/<名字>.png` | 那是**整身预览图**（含头/头发），烘出来偏大、水平偏右 3~4px |
| ② | 改用 `<名字>_Female_{south,east,north}.png`，但**逐层归一化**到 Layla 的每层内容高 | 破坏角色自身比例：头发被压小 26%、帽子显得巨大、各层各自居中 → 仍错位 |
| ③ ✅ | **整张 512 画布等比缩到 256、位置不动** | 与用户给的正确参考图一致 |

根因认知：**512 画布与 Layla 的 256 画布是同一美术空间**（`nicole_Female_south` 内容占 40%×55%，Layla 衣物占 43%×54%）。
所以官方素材只需「减半」，**只有 AI 素材（Vodyanitsa）才需要逐层归一化**。

顺带：Vesna 的头饰其实在她的 **hair 图层**里，所以她没有 `headgear` 素材是正常的。

### 15.6 六人最终尺寸

| 角色 | 尺寸（格） | 层 |
|---|---|---|
| Layla | 0.88 × 1.60 | 5 层（含头冠） |
| Vodyanitsa | 0.95 × 1.60 | 4 层 + 三方向 `layer_fit` |
| Nicole | 1.00 × 1.60 | 5 层（贝雷帽） |
| Vesna | 0.99 × 1.60 | 4 层（头饰在头发里） |
| Linnea | 1.00 × 1.39 | 4 层 |
| Sandrone | 0.95 × 1.60 | 5 层（蕾丝帽） |

### 15.7 验证

| 项 | 结果 |
|---|---|
| `test_ui_battle_pawn_sprite` | 44 → **52 项**（新增：`layer_fit` 只作用于指定朝向 / 只改指定轴 / 未配置朝向用默认 / 旧扁平写法仍通用 / 正背 ≤1 格 / 侧面可超宽 / 侧面高度仍 ≤1.6） |
| 全套件 | 44 套件 / **2492 断言**，全绿 |
| `battle_3v3` | 仍 `victory, 回合 12` |
| 目视 | `SubViewport` 六人合影 + 三方向放大图，逐一对过用户给的参考图 |
