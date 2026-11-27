# SCENE_MODEL.md — 战斗关卡之间的「公用 / 私有」边界

> 起因：主线剧情会有**几十个战斗关卡**。如果每个关卡 fork 一份战斗场景，就会重演
> `battle_3v3_scene.gd` 那种"改一处漏一处"的分叉（已在 2026-11-24 删除）。
> 本文回答两件事：哪些代码跨关卡公用、哪些内容按关卡私有，以及**新关卡怎么加**。

## 一、一句话模型

**一个战斗关卡 = 一个关卡数据文件（+ 可选一个关卡钩子脚本）；战斗场景与所有代码只有一份。**

```
data/battles/<level>.json     关卡数据（私有）
scenes/maps/<map>.tscn        地图资源（私有资产：地形 + 各类物件 TileMapLayer）
scenes/battle/battle.tscn     唯一的战斗场景（公用模板；`level_id` 选关卡）
scripts/ui/battle/*           公用：流程 / 表现 / 输入 / HUD
scripts/core, scripts/systems 公用：规则 / 公式 / 条件 / 反应
levels/<level>_hook.gd        可选：关卡特有机制（小接口，不复制场景）
```

## 二、公用 / 私有对照表

| 内容 | 归属 | 为什么 |
|---|---|---|
| 回合顺序、行动经济（AP）、命中/伤害公式、护甲/闪避、Hediff 结算、反应/监视、倒地与撤退、胜负判定 | **公用**（`core/` + `systems/`） | 任何一关算错都是规则 bug；这些是"A-01..A-43"的领域 |
| 推进循环（`BattleDriver`）、表现时序（准星/瞄准线/子弹/飘字）、事件播放、输入路由、点击语义 | **公用** | 玩家在每一关的操作手感必须一致；分叉即回归 |
| HUD 结构（三栏 / 行动轴 / 横幅 / 技能栏 / 悔棋按钮）、信息面板、头像、血量条 | **公用**（参数化：路径与颜色来自配置/Theme） | 结构契约由 `test_ui_structure` 守着 |
| 技能目录、技能可用性判定、技能→行动的构造 | **公用** | 玩家在每关都能用同一套技能 |
| 平衡数值（命中/伤害/掩体/闪避等）与 AI 权重 | **公用配置**（`data/combat`、`data/ai`） | T-953 统一调；**禁止写进关卡数据** |
| 单位属性 / 武器 / 装备 / Hediff 定义 | **公用配置**（`data/units`、`data/weapons`、`data/equipments`、`data/hediffs`） | 角色是跨关卡的 |
| **参战部队**（哪几个单位、哪一方、出生格、装备/等级覆盖） | **私有**（关卡 JSON 的 `units` / `cells`） | 这是"A-09 装配"的输入 |
| **地图**（地形与物件摆放） | **私有**（`scenes/maps/<map>.tscn`，关卡 JSON 引用它） | 美术资产，不是代码 |
| **关卡目标**（歼灭/护送/守点） | **私有**（关卡 JSON 的 `objectives`，由公用判定器读） | 规则实现公用，参数私有 |
| **叙事**（战前/战中台词、触发条件） | **私有**（关卡 JSON + 叙事配置） | P2 方案 C：战中走 `BattleEvent`，场外走关卡数据 |
| **关卡特有机制**（NPC 护送 AI、定时增援、可破坏门…） | **私有但不能复制场景**：`levels/<level>_hook.gd` 实现小接口 | 通过事件与接口接入，不改公用流程 |
| 节奏/时长（pacing 秒数、镜头） | 公用默认值 + 关卡可覆盖 | 手感一致，个别关卡要"慢一点"时用覆盖 |

## 三、新关卡的唯一正确做法

1. 放一张地图：`scenes/maps/<map>.tscn`（TileMapLayer 层名固定：Terrain / PropsWall / PropsFurniture / PropsPlant）。
2. 写一个关卡数据：`data/battles/<level>.json`（`id` / `grid_size` / `seed` / `map` / `units` / `cells` / 可选 `objectives`、`narrative`、`pacing_override`）。
3. （只有需要特殊机制时）写一个 `levels/<level>_hook.gd`。
4. **禁止**新建第二个战斗 `.tscn`，**禁止**复制 `battle_scene`。

结构断言（`tests/test_battle_scene_model.gd`）会把第 4 条钉死：
- `scenes/battle/` 下只有 `battle.tscn` 一个生产战斗场景；
- 每个 `data/battles/*.json` 都能被公用装配器读通（`errors` 为空）；
- 关卡 JSON **不得**出现规则数值键（那属于 `data/combat` / `data/ai`）。

## 四、这条边界怎么影响 S2 重构

S2 的拆分目标就是让「公用」这一侧有清晰的所有者，从而让「私有」只表现为数据：

| S2 拆分 | 对应"公用"职责 |
|---|---|
| `TurnFlowDriver` | 推进/换人/胜负的唯一所有者（A-43 的 driver 演进） |
| `ShotPresentation` | 准星-瞄准线-子弹-飘字的时间轴（唯一 await 集中点） |
| `HudState` | HUD 结构与刷新的唯一所有者（技能栏/悔棋/面板） |
| `BattleScene`（瘦身） | 只做"读关卡数据 → 装配 → 交给上面三块"，43 个门面方法降到 ~12 |

验收：同 seed、同操作序列，重构前后**结果一致**；`test_ui_structure` / `test_pacing_timing` / `test_end_turn_flow` 全绿。

---

## 六、新增一个关卡的固定 5 步（2026-11-24 定稿）

| 步 | 做什么 | 守卫 |
|---|---|---|
| 1 | 建地图 `scenes/maps/<map>.tscn`（Terrain / PropsWall / PropsFurniture / PropsPlant 四层，只画笔刷） | 地图尺寸 = 关卡 `grid_size` |
| 2 | 写 `data/battles/<level>.json`（`map` / `grid_size` / `units` / `objectives` / `narrative` / 可选 `hooks`） | `test_level_schema`（⬜ 待建） |
| 3 | 在 `data/battles/_index.json` 登记（id / 名称 / 章节 / 解锁条件） | 选关只读 index（⬜ 待建） |
| 4 | 跑 `test_battle_scene_model` + `test_resource_refs` | ✅ 已有 |
| 5 | 真机 `level_id` 启动冒烟（`--quit-after 60`） | ✅ 全量并行 8s |

**禁止**：fork `battle.tscn` / `battle_scene.gd`；在 hook 里改推进循环或表现层；把关卡特例写成代码分支。

> JSON v2 schema、任务编号（T-201 起）、验收指标见 `TASKS.md` →「规划 → 一、几十个战斗关卡」。

---

## 2026-11-25 追加：大地图接入

- `battle.tscn` 新增空节点 `MapRoot`（Node2D，允许出现但可不出现；契约测试白名单）；
- `battle_scene.gd` 新增 `@export var map_path`：非空时隐藏内置 4 个手绘 TileMapLayer，
  用 `MapData` → `MapLoader` 建 GridState，并把 `MapView` 挂到 MapRoot；为空时旧路径逐字不变；
- `MapView` 自建 7 个 TileMapLayer：WaterBase / Terrain / Filth / Grass / Debris / Walls / Trees。

---

## 2026-11-26 场景新增

- scenes/ui/level_select.tscn：选关（流程图节点按 pos 摆放，主线色描边）；
- scenes/ui/party_select.tscn：选人（4 列小人网格、右侧详情、立绘覆盖层、出击）；
- battle.tscn 不变：MapRoot + 7 图层；BattleRequest 仅在存在请求时覆盖 level_id/map_path。
