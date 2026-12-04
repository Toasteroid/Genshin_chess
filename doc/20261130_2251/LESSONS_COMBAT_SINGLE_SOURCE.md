# 教训：战斗系统差点被拆成两份真相

> 日期：2026-12-04
> 触发人物：用户验收时发现“靶场隔着墙也能成功开火”
> 结论：问题不是靶场少了一条判定，而是我一度把“靶场/3v3/大地图”当成了三套入口。

## 1. 事情是怎么走到危险边缘的

最初的目标很明确：

- 靶场也必须遵守 LoS；
- 主武器、副武器都不能隔墙打靶；
- 后续大地图、新地图不能各自长出一套战斗逻辑。

我一开始的修法是：

1. 在 `TargetShotIntent` 里加 LoS 判断；
2. 再在 `TargetShotAction` 里加一条 LoS；
3. 再把靶场伤害、AP、弹药写进 `CombatFireService`；
4. 再给 `AttackAction` 套一层 `CombatFireService.resolve_unit()`。

表面上看，调用都经过了一个“服务”。但用户一眼指出：

> **这不是统一入口，这是给旧入口套了一个门牌。**

因为靶场仍然有自己的 `TargetShotAction` 规则，单位仍然有 `AttackResolver` 的另一套；`CombatFireService` 只是分叉点。用户还发现了更严重的问题：

```gdscript
# battle_scene.gd 的旧默认值
scenario_path = "res://data/maps/skirmish_3v3_arena.json"
```

**生产战斗场景默认依赖了 3v3 测试场景。** 这是依赖方向错误：正式地图不应该依赖测试资产，测试也不应该成为生产回退。

## 2. 根因

### 根因 A：把“测试场景”当成“生产逻辑”

3v3 是验证战斗的测试场景，不是生产战斗的来源。它只能作为 fixture，不能成为 `BattleScene` 的默认配置，更不能被正式地图引用。

### 根因 B：用“新动作”解决“新目标”

靶子不是 `UnitState`，所以第一反应是写 `TargetShotAction`。这个动作后来变成了第二套开火规则。正确做法不是给靶子再写一条命中链，而是把“可被射击的目标”抽象成 `CombatTarget`，让单位和靶子进入同一个 `AttackResolver`。

### 根因 C：只验证“逻辑值”，没有验证真实入口

我曾在没有真实开火的情况下声称“3 次开火会落地”，用户直接指出：

> 你真的测了开火 3 次以后会自动落地吗？

这是“我认为”而不是“我验证”。测试必须走玩家真实路径：`AttackAction` / `TargetShotAction` 的真实 `step()`，不是直接改内部字段。

### 根因 D：没有先固定架构，再修 bug

正确的顺序应是：

1. 确认唯一入口；
2. 明确目标适配；
3. 再修 LoS/靶场行为；
4. 最后做地图接入。

我当时先修行为，再补架构，导致补丁一层套一层，差点无法回头。

### 根因 E：没有把 3v3 对拍作为硬门槛

项目里其实已有 `tools/godot_tools/flow_snapshot.gd` 和 10 局基准，但路径失效、没有进入日常验收。没有对拍，就无法证明重构前后 3v3 行为一致。

## 3. 最终正确的结构

```text
正式地图 / 靶场 / 测试场景
        ↓
BattleAction（AttackAction / TargetShotAction 薄适配器）
        ↓
CombatFireService（唯一开火入口）
        ↓
CombatTarget（UnitState / TargetState 统一适配）
        ↓
AttackResolver（射程 / LoS / 探身 / 掩体 / 命中 / 闪避 / 伤害）
```

规则：

- 单位和靶子都进 `AttackResolver`；
- 训练靶只是 `guaranteed_hit` profile，不是第二套命中链；
- 靶场仍必须过 LoS/射程/AP/弹药；
- 地图只提供 `GridState`，不提供战斗规则；
- 正式场景不默认测试关卡；
- 测试使用 `scenes/tests/battle_3v3.tscn` 显式加载 3v3 配置；
- 任何新目标类型都加 `CombatTarget` 适配和 profile，不新增开火入口。

## 4. 本次验收

### 大地图 / 3v3 行为对拍

新增 `tests/test_bigmap_combat_parity.gd`：

- 同一组单位、武器、相对站位；
- 3v3 使用装配网格；大地图使用 `fairy_village_01` 的实际 `GridState`；
- 开阔地：命中率、结果、伤害一致；
- 目标旁掩体：闪避/掩体加成一致；
- 中间不可通过掩体：两边同样拒绝 `no_line_of_sight`。

### 10 局流程对拍

用重构前 commit 生成基线，当前代码逐局比较：

- 10/10 局；
- 事件序列一致；
- AI 决策序列一致；
- 终态一致；
- SHA256 摘要一致；
- **61/61 检查通过**。

### 全量

**142 套件 / 5,862 断言 / 0 失败 / 24.8s**

## 5. 以后必须遵守的硬规则

1. **新增地图不新增战斗入口。** 地图只提供地图/GridState，战斗只走 `CombatFireService`。
2. **新增目标先想 `CombatTarget` 适配。** 不写第三个 `*ShotAction`。
3. **UI 不做战斗规则。** UI 只收集意图、调用动作层；LoS/命中/闪避/AP 不在 UI 判定。
4. **生产场景不默认测试资产。** 测试场景必须在 `scenes/tests/`，生产入口必须显式传 `level_id` / `map_path`。
5. **用户报障必须真实路径复现。** 点击、真实 `step()`、截图/事件，不接受“代码看起来对”。
6. **重构前先保存基线。** 3v3 对拍是硬门槛，不是可选项。
7. **先红后绿。** 新测试必须能在旧代码上失败；修复后全量通过。
8. **一个 commit 一个契约。** 单独提交“统一入口”和“行为修复”，避免补丁叠补丁。

## 6. 自检问题

以后再改战斗，先回答：

- 我是不是在新增第二个开火入口？
- 这个规则属于 `AttackResolver`、`CombatTarget`，还是地图？
- 正式场景有没有引用 `tests/` 或测试 JSON？
- 玩家真实点击路径能走到这里吗？
- 3v3 的 10 局对拍还能过吗？
- 大地图 parity 测试还能过吗？

如果有一项答不上来，就不要继续写代码。
