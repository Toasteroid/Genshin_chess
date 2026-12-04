# 大地图 / 3v3 战斗一致性审计（2026-12-04）

## 结论先说

**战斗规则层已经完全同源，不存在两套战斗系统。**

大地图和 3v3 的差异只在“内容”和“流程”：地图几何、单位配置、波次、剧本、训练靶、HUD 布局。
它们不拥有独立的命中/伤害/LoS/探身/监视规则。

> 已修复的实际分歧：靶场 `CombatFireService.validate_prop()` 曾用
> `CombatTargeting.can_be_targeted(raw attacker_cell, target_cell)` 做直线 LoS，
> 绕开了 `AttackResolver._prepare()` 的探身判定。3v3 单位开火正常，大地图靶场被误判。
> 这正是“两套战斗系统”最危险的那类分歧。

## 1. 入口层：同一个场景

- `scenes/battle/battle.tscn`：唯一战斗场景，脚本 `battle_scene.gd`。
- `scenes/tests/battle_3v3.tscn`：不是第二个场景，只是实例化 `battle.tscn`，
  然后设置 `scenario_path = res://data/maps/skirmish_3v3_arena.json`。
- 大地图：同一个 `battle.tscn`，通过 `level_id = fairy_village_01` 解析到
  `data/maps/fairy_village_01.json`。

结论：**没有第二个 BattleScene / 第二个战斗入口**。

## 2. 规则层：同一条链

| 行为 | 入口 | 统一规则链 |
|---|---|---|
| 单位开火 | `AttackAction` | `CombatFireService.resolve_unit → AttackResolver.resolve_volley → _prepare` |
| 单位预判 | `AttackPreview` | `AttackResolver.preview_volley → _prepare` |
| 靶子开火 | `TargetShotAction` | `CombatFireService.resolve_prop → AttackResolver.resolve_target → _prepare` |
| 靶子预检 | `TargetShotAction.validate` / `TargetShotIntent.plan` | `CombatFireService.preview_prop → AttackResolver.preview_target → _prepare` |
| 监视射击 | `OverwatchAttackAction` | `CombatPeek.resolve_positions → AttackResolver.resolve_volley → _prepare` |
| AI 决策 | `AiDriver` | `AttackResolver.preview_volley → _prepare` |

`_prepare()` 统一负责：

- 探身位置（`CombatPeek.resolve_positions`）；
- 射程；
- LoS；
- 掩体加成；
- 命中/闪避/伤害链。

因此单位、靶子、AI、监视看到的是同一份探身/LoS/射程结果。

## 3. 地图层：只提供 GridState

| 项目 | 大地图 | 3v3 |
|---|---|---|
| 地图数据 | `MapLoader.load_grid(MapData)` | `TileMapBoardBuilder.build_layers(...)` |
| 表现 | `MapView` | 内置 TileMapLayer |
| 逻辑 | `GridState` | `GridState` |
| 战斗规则 | 无地图专属规则 | 无测试专属规则 |

`battle_scene.gd` 中没有任何 `if level_id == ...` / `if map_id == ...` 的战斗规则分支；
地图差异只影响“格子从哪来”，不影响“开火怎么判”。

## 4. 内容 / 流程差异（不是规则差异）

这些差异是设计上应有的，不属于“两套战斗系统”：

- 大地图有 layers / props / trees / MapView；3v3 使用内置 TileMap；
- 大地图有 3 波敌人、剧本、剧情输入门禁；
- 大地图有 8 个训练靶；3v3 没有训练靶；
- 大地图有选人/关卡元数据；3v3 是固定 6 人测试遭遇；
- 两个场景的单位配置、武器、AI profile 不同。

上述内容会改变“这一枪打谁、地图长什么样、什么时候能操作”，
但不会改变“射程/LoS/探身/掩体/命中/伤害”的判定代码。

## 5. 本次修复的根因与证据

### 根因

`CombatFireService.validate_prop()`：

```text
raw attacker_cell → target cell
```

直接调用 `CombatTargeting.can_be_targeted()`，没有先经过 `CombatPeek`。
3v3 单位开火走 `AttackResolver._prepare()`，所以有探身；
大地图靶场先走这条 raw LoS 校验，所以贴身掩体后也被拒绝。

### 修复

新增：

```text
AttackResolver.preview_target()
CombatFireService.preview_prop()
```

- `validate_prop()` 改用 `preview_prop()`；
- `TargetShotAction.preview()` 暴露同一份预判给 UI；
- 靶场瞄准线/探身箭头使用 `preview.attacker_cell`；
- 靶场射程高亮也用 `CombatPeek` 的判定位置。

### 守卫

- `test_target_shot_los`：贴身后全身掩体可以探身射击；隔墙且无可探身位置仍拒绝。
- `test_bigmap_combat_parity`：同一套单位/武器/相对站位，3v3 与大地图的开火结果一致。
- `test_invalid_fire_toast`：非法开火不播放准星/弹道、不扣资源、顶部提醒。
- `test_grid_builder_parity`：五种 CellKind 的同一组输入，`MapLoader` 与 `TileMapBoardBuilder` 逐格一致。
- `test_combat_parity_sequences`：固定 seed 下，靶子开火 / AI 决策 / 监视触发在 3v3 与妖精村网格上一致。
- `test_fire_entry_guard`：静态源码契约，任何开火入口必须走 `CombatFireService` / `AttackResolver`，禁止 raw LoS。
- `test_target_peek_preview_click`：真实点击靶场第一次瞄准，断言探身线起点是判定位置且显示探身箭头。

当前结果：

```text
全量 148 套件 / 5,924 断言 / 0 失败 / 31.1s
3v3 vs 大地图对拍 61/61
大地图战斗行为 parity 11/11
```

## 6. 仍需明说的边界

**不能宣称“内容和流程完全一样”**，那是错的，也不应该追求：

- 地图几何不同；
- 波次/剧本/选人不同；
- 训练靶只在妖精村。

能宣称且已经用测试守住的是：

**两者使用同一套战斗规则、同一个结算链、同一个探身/LoS/监视实现；
没有第二套战斗代码。**

## 7. 新增守卫的实测耗时与运行频率

| 测试 | 覆盖 | 实测（含启动） | 建议频率 |
|---|---|---:|---|
| `test_grid_builder_parity` | 两个 GridState 构造器的逐格等价性 | **0.48s** | 每次地图/格子/资产改动 + 每次全量 |
| `test_combat_parity_sequences` | 3 个固定 seed × 靶场/AI/监视 | **0.85s** | 每次战斗/AI/监视/靶场改动 + 每次全量 |
| `test_fire_entry_guard` | 开火入口静态契约 | **0.39s** | 每次提交/推送 + 每次全量 |
| `test_target_peek_preview_click` | 真实点击的靶场探身预览 | **1.51s** | 每次靶场/瞄准 UI 改动 + 每次全量 |
| 全量 | 以上全部 | **30.0s** | 每次提交前 |

三条单独都低于 1 秒，**没有必要把它们拆成低频测试**。
推荐直接作为“每次改动都会跑”的守卫，尤其是 `test_fire_entry_guard`：
它几乎是零成本，但能阻止未来再长出第二个 raw LoS 开火入口。

### 后续还可以做的更硬证明

1. 把 pair parity 从单次/3 seed 扩展到完整战斗的固定决策序列。
2. 每次新增开火入口/新技能机制都补一条 entry guard 断言。
3. 地图资产/声明表改动时，`test_grid_builder_parity` 与 `test_map_import` 必须同时跑。

