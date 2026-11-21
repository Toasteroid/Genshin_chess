# DECISIONS.md — 已定结论清单

> **本文档中的每一条，都是用户在本次对话中明确确认过的结论。**
> 未经用户明确要求，**不得推翻**。
> 若发现新的需求与某条冲突，必须先指出冲突、由用户裁决，再改代码与本文档。
>
> 编号规则：`R-xx` 战斗规则，`A-xx` 架构与模块设计。
> 详细数值与公式见 `RULE.md`，模块边界见 `ARCHITECTURE.md`。

---

## 一、战斗规则结论（R）

### R-01 属性分三层
一级固定 6 个（HP/SPEED/SHOOT/STRIKE/WILL/MOTIVE）；二级是可增长列表
（DEF/SHOOT_DIM/STRIKE_DIM/ARMOR/SHIELD/DMGMUL/DMGPLUS 起步）；
**三级是角色私有资源，单独一层**，装备不可改、技能可改。

### R-02 属性聚合公式
```
最终值 = 基础值 × Π连乘因子 × (1 + Σ百分比) + Σ固定值
```
**固定加算与固定减算永远最后计算，不被任何乘法增益放大。**
这是全局硬规则，`damage.gd` 的 `ATTACK×(1+DMGMUL)+DMGPLUS`、`×(1−DIM)−ARMOR` 都是它的特例。

### R-03 距离双轨制
**站位与移动用切比雪夫；视线、射程、命中衰减用欧氏 floor。** 两者绝不混用。
欧氏向下取整是为了「对原神玩家友善」——斜向 3 格算 4 格，仍在 4 格内必中区间。

### R-04 命中链是逐层放行的过滤器
```
命中 → 闪避 → 减伤率 → 护甲 → 护盾 → HP
```
前一层没通过，后面全部不生效。**DEF 只给闪避，不给减伤。**

### R-05 伤害可以为 0，但不为负
`×(1−DIM) − ARMOR` 之后 clamp 到 0。护甲/减伤吃满就是 0 伤害，且**0 伤害不算受伤事件**。

### R-06 碎甲的时序
每发命中的子弹**各自**投一次碎甲骰；成功的累加。但**整次开火全部结算完之后**才真正削甲 ——
所以第一枪永远吃满护甲。碎甲本场战斗永久，削到 0 为止，不削成负数。
碎甲率现实区间 2%~8%（专门干碎甲的武器除外）。

### R-07 护盾的合并语义
```
shield_new = max(shield_old, min(shield_old + grant, cap_max))
cap_max    = 该单位拥有的所有盾技能上限中的最高值
```
技能只能把盾**补高**，永远不压低护具盾。护具盾入场一次给满、掉完不恢复；技能盾可反复补。
**护盾不受碎甲影响**（碎甲只降 ARMOR）。

### R-08 一次开火的结构
一次开火行为 = BURST 发子弹；每发独立判定命中/闪避、独立算伤害、独立消耗 1 发弹药；
全部使用开火瞬间的**护甲快照**；整次开火**只产生 1 次受伤事件**。

### R-09 整次开火 = 一个原子步
**不允许在 BURST 多发之间插队。** 用户原话：「现实中也不可能出现别人打了两发、你插队打一发、
别人再把第三发打出去」。

### R-10 连击（combo 特效）的定义
命中后**立刻获得 1 次不耗 AP 的主武器射击机会**，玩家**手动选目标**，
消耗弹药、不结束回合、**不能循环触发**。监视射击**不触发**连击（不在自己回合内）。
弹药耗尽时不触发。
> 与「三连发」是两个独立概念：三连发是 BURST=3，连击是额外一次开火行为。

### R-11 近战无视掩体
走 Rimworld 口径：近战不要求 LoS、不吃掩体加成，只要求相邻 8 格。

### R-12 掩体是格子，不是边
- **不可通过掩体**：不可通行、阻挡 LoS；紧邻且位于射线上时，**探身**才 +40% 闪避
- **可通过掩体**：可通行、不阻挡 LoS；紧邻且位于射线上时恒定 +20% 闪避
- 多个掩体同时满足时**取最高，不叠加**

### R-13 探身的生命周期
探身 = 该单位**正处于监视状态**。所以只有监视会让单位在敌方回合暴露。
自己回合开火不产生探身。监视触发**结束的瞬间**立刻恢复「不可选中」。

### R-14 不可通过掩体的保护是「按攻击者」计算的
`可选中 = LoS 畅通 或 (目标探身 且 紧邻射线上某个不可通过掩体)`。
因此**绕侧翼可以打** —— 这是全身掩体的唯一破解方式，也是它有风险的原因。

### R-15 HP 归零后的敌我不对称
- **我方**：进入倒地，随机 4~8 回合后死亡；**倒地期间完全无敌**
- **敌方**：HP 归零立刻死亡，没有倒地

### R-16 倒地者的占用规则
仍占回合槽位（倒计时在「自己回合开始」递减）、AP=0、**不阻挡 LoS**、**可被队友穿过**、
**不可停留在其格上**。

### R-17 协助撤退
相邻 8 格内的队友可以救；消耗全部 AP；救出后**永久离场但算存活**，**不算永久死亡**。

### R-18 永久死亡的范围
只有**死亡**才算永久移除；强制撤退、协助撤退都不算。
且**跨存档不生效**——读回旧存档角色就回来了。玩家以「有角色已永久死亡」的状态结算时**必须警告**。

### R-19 WILL 的三个损失来源
- 受伤：有 LoS 且欧氏 ≤15 格的每个队友各 −1
- HP 归零：−15
- 死亡：在倒地基础上再 −15（共 −30）
**−15 与 −30 同样受 LoS + 15 格限制。** 地形切割是战术的一环。

### R-20 WILL 广播的计数粒度
一次受伤事件打到 N 个队友时，**每个目击者按「自己看得见的受伤者个数」扣**。
必须用**事件发生前的快照**统一结算，不得按遍历顺序逐个结算。目击者不算自己那个头。

### R-21 WILL 撤退概率
```
撤退概率 = 100% − (0.3 + WILL上限 × 0.01)，最低 10%
```
WILL 上限越高，撤退概率越低。WILL 30 → 40%，45 → 25%，60 → 10%。
判定时机是**该单位自己回合开始**。
**强制撤退不算阵亡，不触发倒地/死亡惩罚。**

### R-22 敌方没有 WILL
敌人不会士气崩溃、不会撤退。但**剧情战斗里可以有脚本化的敌人撤退**（转身往地图边缘跑），
接口要预留。

### R-23 Hediff 的生命周期
每个 Hediff 在自己回合开始时：**① 结算持续效果 → ② duration −1 → ③ 归零则移除**。
叠满层后重复施加**只刷新持续时间**。

### R-24 燃烧
每回合开始扣 **2 点固定伤害**，**无视护甲、减伤、护盾**（真实伤害）。
不可叠层，持续 2 回合。可把 HP 扣到 0 造成倒地。**蹲伏会立刻清除它。**

### R-25 Hediff 伤害与 WILL 的关系
Hediff 造成的伤害**不触发「受伤 −1 WILL」**，但**倒地 / 死亡的 −15 / −30 照常触发**。

### R-26 蹲伏
给自己上一个 Hediff：DEF **+40（主武器是盾牌）/ +10（其他）**，加在 DEF 数值上。
持续到自己的下一个回合开始（duration=1）。期间**不能攻击、不能监视、不能移动、不能做任何事**。
蹲伏时紧邻不可通过掩体，**掩体规则优先**（本来就不射击就不可被选中，蹲伏只剩灭火价值）。

### R-27 AP 经济
- 每**大回合**开始 AP = 2（常量，与 XCOM 一致）
- **主武器开火 / 蹲伏 / 监视 / 协助撤退**：消耗全部剩余 AP 并结束回合，**AP=1 时也可发起**
- **换弹**：消耗 1 AP，**不结束回合**
- 副武器射击 / 部分固有技能：1 AP
- 移动：0 格不消耗；`≤SPEED` 收 1 AP；`SPEED < d ≤ 2×SPEED` 收全部 AP 并结束回合；`> 2×SPEED` 不可执行
- **AP 耗尽自动结束回合**

### R-28 放弃剩余 AP 与等待
- **放弃剩余 AP**：一个特殊的无收益技能，UI 放在技能栏里让玩家手动点
- **等待**：0 AP，把自己推到本大回合行动轴的最末端。同一单位因此可以在同一大回合内被轮到多次。
  参考《战场兄弟》/《英雄无敌》

### R-29 回合模型
「大回合」= 按 MOTIVE 排出的行动轴，依次让每个单位行动一次。
**一个单位回合结束时，全场 AP 均为 0；随后进入下一个大回合并刷新 AP。**
AP 在**大回合开始时**统一刷新，**不在每个单位回合开始时刷新** —— 否则「等待」会白赚 AP。

### R-30 行动轴排序
`MOTIVE 降序 → 同值我方优先 → 同阵营同值按局内 ID 升序`。**禁止随机平局。**

### R-31 中途入场的单位
召唤物 / 增援入场时 **AP = 0，当回合不进行动轴**，下一个大回合才参与。
「在哪里召唤」由角色技能决定（暂不实现）。

### R-32 监视
- 触发于 `MOVE_TILE`：敌人走进「射程 + LoS」的那一格立刻开火
- **无命中惩罚**（鼓励玩家用监视）
- 每次监视行动只触发 1 次，触发后监视结束
- 多个监视者**各自触发**，同一次移动可以吃多枪（XCOM 2 行为）
- 目标被击倒/击杀 → 剩余移动取消
- 吃武器特效、消耗弹药；**AP 在开启监视时就已付清，触发开火时不再扣**

### R-33 胜负判定
- **胜利**：敌方全部死亡
- **失败**：我方全员无法行动（倒地 / 撤离 / 死亡）→ **立刻判负**，不等倒地倒计时走完

### R-34 随机流
**单一全局确定性流**。种子与游标一起存档（必须存成字符串，JSON 的 double 存不下 uint64）。
不允许「读档后裸重试同一枪」得到不同结果；但「先做别的战术动作再重试」允许改变结果。

### R-35 数值类型
敌我双方 **HP 都是 int + floor**。

### R-36 没有暴击系统
增伤完全由 `DMGMUL` / `DMGPLUS` 承担。

### R-37 武器数据模型
`ATTACK / DEF_PEN / ARMOR_PIERCE_RATE / ARMOR_PIERCE_SUM` 是四件套；
扩展字段 `kind(ranged|melee) / max_range / ammo_cap / burst / accuracy_profile / effects`。
`ammo_cap = 0` 视为无限（近战）。备弹**默认无限**。
狙击枪的近距离惩罚用 `accuracy_profile`（距离 → 命中侧系数表）表达。

---

## 二、架构与模块结论（A）

### A-01 战斗流程用「行动栈 + 插入点」，不用「回合阶段状态机」
理由：回合外行动数量多、时机任意。状态机会让每加一个反应技能都要加分支。

### A-02 回合外行动一律模块化
每个回合外行动 = 一个 `ReactionModule` 子类。**禁止在战斗流程里为某类反应写特例分支。**
已明确的类型包括：监视、借机攻击、长柄武器矛墙反击、结阵集体反击、与队友的连携行动等。

### A-03 反应模块的 AP 政策必须可配
三档：`NONE`（不耗 AP，如借机攻击）/ `ALL_REMAINING`（耗全部，AP≥1 可开）/
`REQUIRE_FULL`（必须满 2 AP 才能开）。**倒地 / 死亡 / 已撤离的单位不能开任何反应**，
哪怕政策是 `NONE`。

### A-04 角色技能不能用代码写死
「哪个角色拥有哪些反应」由**角色配置 JSON + 武器装备**共同决定（a+c 组合）。
**绝对不能**在代码里按角色 ID 硬编码（用户原话：「后续必然会调整角色技能」）。

### A-05 逻辑层不自己往前跑，由表现层驱动（B 方案）
逻辑层完全同步、可单步、**不含任何 `await`**；`while session.advance()` 的循环在表现层。
这样画面与逻辑永远同步，`advance()` 之间是天然存档点。
> 表现层驱动的做法是「逻辑跑赢表现」的**超集**，反过来不成立。

### A-06 台词气泡不占行动栈
逻辑层只发 `BattleEvent.LINE_TRIGGER`；要不要停顿、停多久、能否点掉，由表现层决定。
**一方崩溃不阻塞另一方。**

### A-07 逻辑层与表现层之间只有一条通道
`BattleEvent` 队列。逻辑层不知道 UI 存在，UI 只读事件 + 调 `advance()` / `submit()`。

### A-08 弹药是武器实例的状态
`WeaponState` 持有当前弹匣；`UnitState` 不存弹药。换武器 = 整体替换 `WeaponState`。

### A-09 修正以「来源」为单位登记
一个 Hediff / 一件装备 = 一个 `AttributeSet` 修饰源，过期时**整份移除并重算**，
不做减法回滚。三种修饰：`flat`（加减）/ `percent`（来源间加算）/ `multiply`（来源间连乘）。

### A-10 三级属性是独立命名空间
不参与 `base×(1+pct)+flat` 的通用结构，但**数值型三级属性可以参与聚合**，以支持技能对它做加减乘除。
非数值型（bool / 数组）原样存 Variant，聚合值为 0。

### A-11 `scripts/shared/` 是零依赖叶子层
任何被多层共用的纯工具都必须放这里。`shared` 不允许有任何项目内出边。**shared/ 里的模块必须满足“不 preload 任何非 shared 模块”**，并且定期检查 `shared/` 的 import 列表。
**目前成员**：`config_loader` / `cell_kind` / `board_metrics`。

### A-12 依赖方向固定为 `shared ← systems/* ← core`
`scripts/core/` 与 `scripts/systems/` 下的脚本**禁止**引用 `scripts/ui/`。
`systems/combat/` 不得依赖 `systems/narrative/`，反之亦然。

### A-13 公式与编排分离
**公式全部在 `scripts/systems/combat/`**，只接受具名参数、返回结果、不持有状态。
`core/attack_resolver.gd` 只是**编排**（串公式 + 调 `UnitState` 的修改入口），不含公式。
这样调平衡只改 `data/combat/balance.json`，不改代码。

### A-14 行动栈的三道保险
同一中断源在同一插入点只触发一次；最大嵌套深度 8；步数预算 100000。

### A-15 插入点粒度
移动按**格**、开火按**整次开火**（不是按发）、Hediff 按个、回合按边界。
**BURST 不发之间不插队**（见 R-09）。

### A-16 `BattleSession` 是编排层，不是万能管理器
它的方法只有：`advance` / `submit` / `end_turn` / `wait_current` / `register_reaction` /
`current_unit` / `drain_events` / `is_over`。
**不拥有**棋盘、单位、回合状态；**不含**任何战斗规则。

### A-17 状态所有权唯一
见 `ARCHITECTURE.md` §3 的表。任何新状态都必须先确定所有者再写代码。

### A-18 回合开始的三条规则归 `TurnStartAction`，不归 `TurnManager`
Hediff 结算、倒地倒计时、WILL 撤退判定原本在 `TurnManager.begin_current_turn()` 里。
搬进 `TurnStartAction` 后，它们自动获得 `TURN_START` 插入点，反应模块才能挂上去。
`TurnManager` 只剩「当前该谁」这一个纯查询（`resolve_current()`）。

### A-19 测试必须是可执行的断言
每个模块配 headless 测试，期望值尽量来自 `doc/战棋战斗机制.md` 的原文数字。
**禁止「代码看起来对」就声称完成。**

---

## 三、本次会话新增结论（2026-11-21 14:52 快照）

> 本轮完成：版本管理建仓 → 寻路 → 战斗装配 → AI v1 → 规则补全（移动 AP / 换弹 / 倒地倒计时）
> → 手绘 TileMap 地形 → 3v3 AI 自动演示跑通。以下每一条都是用户明确认可过的。

### R-38 移动 AP 的接线方式
`MoveAction` 接受**可选** `ap_cost` 与 `spend_ap` 注入；默认 null = 不收费（既有调用方行为不变）。
付费发生在**第一步**：付不出就整个移动作废（`rejected_reason = "no_ap"`，一格都不走）。
**先校验后扣减仍由状态所有者（`UnitState.spend_ap`）保证**。

### R-39 换弹是通用技能
`ReloadAction`：**1 AP、不结束回合**（R-27）。满弹匣 / 无限弹药（近战）/ AP 不足一律拒绝，且**不白花 AP**。
不是某个角色的技能（A-04），进技能栏通用位。

### R-40 倒地倒计时的 roll 时机（方案 A）
倒地**当场** roll（`AttackResolver` 在 `became_downed` 时；被 Hediff 打倒则在 `TurnStartAction` 结算后补 roll）。
时限来自 `data/combat/balance.json` 的 `downed.turns_min/turns_max`（4~8）。
**倒地那一回合不递减**；只有 `DownedTimer` 一个入口能 roll，禁止在别处再写 `4~8`。

### R-41 AI v1 的行为优先级（先跑起来版）
1. 能开火 → 打期望收益最高的目标
2. 弹匣打空 → 换弹
3. 打不到 → 移动到评分更高的落点
4. 有弹药且是远程 → 开监视
5. 否则结束回合
**同分排序必须确定**：先 HP 低者，再 unit_id 升序，禁止随机。

### R-42 地表材质像素尺寸 = 格子像素尺寸
一格瓦片 = 一张图。1024×1024 塞进 32×32 格子会出现缩放重复纹（用户说的「反复循环的图案」），
因此**把材质压到 32×32**、`region_size` 也设 32×32，铺上去才四边无缝。
（若贴图本身是「一张图里排着多块砖」的图集，则 `region` 填**单块砖尺寸**。）

### R-43 手绘地图是「作者输入」，不是运行时事实来源
TileMapLayer 只在加载时被**一次性**读成 `GridState`；之后棋盘状态唯一所有者是 `GridState`（A-17），
瓦片层退化成投影。**禁止**运行时用瓦片层判断地形。

### A-20 动作的依赖注入方式
`MoveAction` 不依赖 `UnitState`：扣费能力通过 `Callable(unit, "spend_ap")` 注入。
注入缺失时**必须 push_error**，不能静默免费移动。

### A-21 命中链「一份真相」
`AttackResolver._prepare()` 是合法性与命中/伤害链的唯一实现；
`resolve_volley()`（实战）与 `preview_volley()`（AI 预判）都复用它。
**禁止** AI 自己抄一遍命中/闪避/护甲公式。

### A-22 AI 只产出行动，不推进循环
`AiDriver.submit_one()` 一次只提交**一个** `BattleAction`；`while` 推进循环在表现层 `BattleFlow`（A-05）。
AI 只读状态、只出决策，绝不修改 `UnitState` / `GridState`。

### A-23 表现层目录 `scripts/ui/battle/`
| 文件 | 职责 |
|---|---|
| `tilemap_board_builder.gd` | TileMapLayer → GridState（认地形用**贴图文件名**，支持负坐标平移） |
| `unit_view.gd` | 单位外观（圆点/血条/监视环/倒地/阵亡），只读 `UnitState` |
| `battle_flow.gd` | 表现层驱动循环，**唯一允许 await 的地方** |
| `battle_3v3_scene.gd` | 装配与事件播放（地图→棋盘→部队→会话→AI→视图） |

依赖方向：`ui/battle → core → systems/* → shared`；`core`/`systems` **不得**引用 `ui/`。

### A-24 Godot 4.7 的两条 API 约束（踩过）
- `TileSet` **没有** `get_source_id_list()` / `get_source_name()`：
  用 `get_source_count()` + `get_source_id(index)`；认地形改用**贴图文件名**。
- `@export var x: Node 类型` 在本版本**不会**被场景里的 NodePath 自动解析：
  用 `@export var xxx_path: NodePath` + `_ready` 里 `get_node_or_null()`（仍满足 §8.4）。

### A-25 版本管理方式
Gitee 私有仓库 `toasteroid/Genshin_Chess`；**每批改动「验证通过才提交」**，一个批次一个 commit；
基线标签 `v0.1.0-combat-core`。生成 `.tres` 时**只写路径不写 uid**（纹理重新导入会换 uid）。

---

## 四、第四轮新增结论（2026-11-21 战斗界面专题开工）

> 本轮起点：用户提供 `doc/玩家操控UI.md`（战斗界面需求），要求先拆解、不要直接写代码。
> 拆解产出：`doc/战斗部分专题/TASKS_BATTLE.md`。

### A-26 三栏布局归 BattleHUD，CONVENTIONS §4.2 是唯一准绳
用户原话：「上方角色栏 / 下方技能栏 / 右方信息栏，本质上都是在 BattleHUD 这一层。
以 CONVENTIONS.md §4.2（上一轮结果）为唯一准绳，目前的需求向里面映射。」

因此：
- **不新增**并列的顶层场景结构；三栏一律是 `BattleHUD` 的子节点（`TopBar` / `SkillBar` / `InfoPanel`）。
- 上一轮已定的 `BoardView` / `UnitViewLayer` / `FxLayer` / `BubbleLayer` / `TurnOrderBar` **全部保留**，
  UI 文档没提到的（如 `TurnOrderBar`）不得因为「文档没写」而删除。
- `Terrain`（美术像素）与 `BoardView`（逻辑高亮）是两个节点，地形判定仍只读 `GridState`（R-43）。
- **行动轴（`TurnOrderBar`）在左侧、纵向排列**，宽度取右侧 `InfoPanel` 的一半（420 → 210），
  不横跨顶部；四条边栏统一避让 `TopBar`(120) 与 `SkillBar`(110)。（用户 2026-11-21 指定）

### A-27 技能栏「先摆齐、后接线」
用户确认：「先摆齐但置灰（不可用状态），留好接口，随后再补代码。」

因此：
- 技能图标**先按完整列表摆出来**，未实现的一律 `disabled`；
- **置灰点击必须打日志说明缺哪个 Action / 指向哪个任务编号**，禁止静默失败；
- 技能 → 图标 → 可用性 → 缺失原因的映射**只在一个地方声明**（`ui/battle/skill_catalog.gd`），
  禁止把技能信息硬编码进按钮节点或场景（AGENTS §8.6）。

### A-28 正式测试场景 = `battle_scene_innertest.tscn`
用户确认：「新建正式的 `battle_scene_innertest.tscn`，作为测试用场景。」

- 战斗界面的正式场景是 `scenes/battle/battle_scene_innertest.tscn`，节点形状按 **A-26** 落地：
  `Terrain` / `BoardView` / `UnitViewLayer` / `FxLayer` / `BubbleLayer` / `BattleHUD{TopBar, SkillBar,
  InfoPanel, TurnOrderBar}` + `Camera2D`。
- `scenes/battle/battle_3v3.tscn` **保留**，但降级为「AI 对 AI 的回归演示」——
  它的 `[Battle3v3] 结束: defeat, 回合 6` 是既得结果，用于每次改动后的端到端回归。
- `scenes/battle/tilemap_lab.tscn` 保留为手绘地形的实验/参考场景。
- M1~M4 的 UI 任务**一律改 `battle_scene_innertest.tscn`**，不再往演示场景里堆功能。

### A-29 ~~示例背包包的两个 Autoload 例外~~（**已撤销**）+ 用信号打断解析环（结论保留）

> **2026-11-21 后续**：该示例包（138 个文件）已整体移出 `game/` 到 `_vendor/inventory_pack/`，
> **Autoload 例外全部撤销**，项目回到「自身零 Autoload」。
> 下面的「信号打断解析环」结论**仍然有效**，作为将来做背包系统时的设计参考。

**背景**：`scripts/inventory` / `itemization` / `tooltip` / `vendor` / `equipment` 这套示例包在 Godot 4.7 下
整体编译失败（先表现为 `QuantitySelector.gd` 加载失败）。根因有两个：
① `AffixPool` 被按类名静态调用实例方法；② `InventorySystem` ↔ `ItemTooltip` 互相以类名调用，形成解析环。

**用户裁决（2026-11-21）**：
> 「把相互调用改成信号/中介（InventorySystem 发信号，由场景层转给 ItemTooltip）。
> 对于明确的上下级或兄弟关系，优先用信号反转依赖或父节点中介；
> 对于跨系统的全局通信，则升级到 AutoLoad 事件总线。同时留意不要制造出信号循环。」

**落地方式**：
1. `AffixPool` → **静态 + 懒加载**，保留 `extends Node` 与 `@export`，`affix_pool.tscn` 仍合法。
2. `InventorySystem` 新增 `signal tooltip_requested(InventoryItem)` / `signal tooltip_dismissed`，
   `on_item_hover()` 只发信号，**不再引用 `ItemTooltip`**（依赖反转）。
3. `ItemTooltip` 在 `_ready()` 里按节点路径订阅这两个信号（不是静态调用）。
4. 两者都**注册为 Autoload** —— 因为包里约 80 处调用点以类名直接调用 `InventorySystem.xxx()`，
   且这些脚本都没有 `class_name`，原设计就是全局单例。**这是白名单例外，已在 ARCHITECTURE §7 登记。**
5. 信号只走**一个方向**（`InventorySystem → 订阅者`），没有回连，**无信号环**。

**已知副作用**：headless 退出时资源未释放诊断从 2 涨到 5 / 18 实例；不影响运行，登记在 ARCHITECTURE §7.1。

**踩的坑**：`Engine.get_singleton("Xxx")` **查不到 Autoload**（它只返回引擎内建单例），
判断 Autoload 是否存在必须用 `get_node_or_null("/root/Xxx")`。

### A-30 依赖方向的五条硬规则（用户 2026-11-21 给定）+ 本轮落地情况

用户原话：
> 「局部关系优先用父节点中介或信号反转，AutoLoad 留给跨场景、全局广播；
> AutoLoad 里只放事件总线/服务入口，不要塞游戏状态；
> 连接信号时检查 is_connected，节点退出时断开；
> 用类型化信号或明确的事件名，避免总线变成“什么都能调”的上帝对象；
> 保证事件流单向，或在环路中设终止条件。」
> 「最好的解决方案是显式注入或信号解耦，让 InventoryModel 根本不需要去场景树里找 QuantitySelector。
> 咱们现在真的处在项目早期，不能给后期挖坑了。」

> **2026-11-21 后续**：执行这套设计的示例代码已随包移出 `game/`（存档补丁 `_decoupling_work.patch`），
> 因此「已落地」指的是**设计被验证过**（28 项场景断言曾全绿），而不是项目里还留着这些文件。
> **五条规则本身继续生效**，将来任何背包/UI/服务接线都按它执行。

**本轮验证过的落地**（对应 TASKS D-916，代码已随包移出）：

1. **`InventoryModel` 不再认识任何 UI**：删掉 `_quantity_selector` 字段与
   `get_tree().get_first_node_in_group("QuantitySelector")`（同时修掉 AGENTS §8.1 的反向依赖
   与 §8.4 的隐式查找）。拆堆叠 / 商店购买改为：
   `signal split_requested(item: Item)` / `signal purchase_requested(item: Item)` →
   界面层中介 → `model.resolve_quantity(q)` 回填。子类用 `_request_quantity_prompt()` /
   `_apply_quantity()` 两个钩子定制，不出现 `if 商店 then ...` 这种分支。
2. **未决请求的状态归模型所有**：原来用「选择器是否 visible」当状态位（状态存在 UI 里），
   现在模型自己记 `_pending_quantity_item`，因此**没有 UI 也能正确拒绝重复请求**。
3. **`QuantityPrompt`（界面层中介）**：实例化数量对话框、接线、回填、退出时断开；
   通过 `bind_registry(InventorySystem)` 借助 `inventory_registered/unregistered` 自动接管
   全部库存，不再逐个 id 猜、也不遍历场景树。
4. **`ItemTooltip` 撤出 Autoload**：它是界面部件（持有 `_current_item` 状态），不是服务入口。
   改由 `ExampleShowcase`（界面层父节点）实例化并订阅 `InventorySystem` 的两个信号，
   `_exit_tree()` 里断开。`ItemTooltip` 自己**不再找**任何全局单例。

**为什么 `InventorySystem` 仍留在 Autoload**：包内约 80 处调用点以全局标识符直接调用它，
且这些脚本都没有 `class_name`，原设计即全局服务。它属于「服务入口」范畴，
但**确实还持有库存/物品/手持物品等状态** → 已作为遗留问题登记在 ARCHITECTURE §7.1，
将来要改必须单独立项（80 处调用点）。

**本轮踩到的新约束（影响可测试性）**：在 `-s` 脚本模式下，Autoload 的全局标识符
**在解析期不可见**。任何引用 Autoload 标识符的模块（例如 `InventoryModel`）在 `-s` 测试里
会直接编译失败。因此这类模块只能用**场景测试**跑（见 CONVENTIONS §5.5）。
这本身也是「别把状态塞进 Autoload」的一个实证理由。
