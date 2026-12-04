# 内容工业化审计（AGENTS 第 12 章）

日期：2026-12-04
范围：game/scripts、game/data、game/scenes、game/tests
基线：AGENTS.md 第 12 章；当前全量 139 套件 / 5,832 断言 / 0 失败；3v3 对拍 61/61；大地图 parity 11/11。

## 结论

P0 已清零；P1 内容管线与文件粒度仍待处理。

- 可以恢复普通功能开发/测试；
- 仍不建议按“新地图/新角色批量生产”的节奏扩张，直到 P1-1 内容管线完成；
- 本次 P0 修复后全量 139/5,832；3v3 对拍 61/61。

## P0-1 监视射击绕过唯一开火入口（已修复）

文件：scripts/core/overwatch_module.gd:149

OverwatchAttackAction 直接调用：

    AttackResolver.resolve_volley(...)

而不是：

    CombatFireService.resolve_unit(...)

这违反 AGENTS 12.4：所有战斗行为必须经过 CombatFireService；Overwatch 是第二条开火入口。

影响：

- 新的战斗上下文（目标类型、策略、飞行/靶子规则、日志/拒绝路径）不会自动覆盖监视；
- 监视与普通开火未来可能再次分叉；
- 现有 3v3 对拍不能证明未来新增开火行为一致。

修复：

- OverwatchAttackAction 改调 CombatFireService.resolve_unit；
- 保留现有事件/日志/拒绝逻辑；
- 增加监视射击经过 service 的守卫测试；
- 重跑 3v3 对拍与全量。

**已修复**：OverwatchAttackAction 已改调 CombatFireService.resolve_unit；test_overwatch_peek 22 项通过；3v3 对拍 61/61。

## P0-2 战斗数值仍硬编码在代码（已修复）

以下参数在技能 JSON 里已有，但动作层仍写死：

- scripts/systems/combat/splitter_formula.gd：PER_SEGMENT = 6，而 data/units/visage.json 已写 per_segment = 6；
- scripts/core/high_ground_action.gd：shots 默认 3，battle_intents 也传 3；技能 JSON 没有把该参数作为唯一来源；
- scripts/core/terrain_tactic_action.gd：MAX_TILES = 6、DAMAGE_PER_TILE = 2；
- scripts/systems/combat/passive_skills.gd：双翼的 15 盾 / ARMOR +3 写死在代码。

这违反 AGENTS 3.1 和 12.1/12.3：数值属于内容数据，不应与执行逻辑绑定。

影响：

- 调整 JSON 不会改变实际行为；
- 同一技能存在两份参数；
- 新角色/新技能会继续复制魔法数字；
- 对拍无法证明“只改数据不改变代码行为”。

修复：

- CharacterSkill 解析 segments/per_segment/max_tiles/damage_per_tile/shots 等字段；
- SplitterAction / HighGroundAction / TerrainTacticAction / PassiveSkills 改为从技能配置取值；
- 保留默认值只用于兼容，不允许覆盖配置；
- 增加“改 JSON 参数，结果改变；旧代码不变”的先红后绿测试。

**已修复**：CharacterSkill 新增 max_tiles / damage_per_tile / shots / shield / armor 字段；alyosha / prasatige 数据已补齐；SplitterFormula、SplitterAction、HighGroundAction、TerrainTacticAction、PassiveSkills 均改为读配置；相关技能测试与全量通过。

## P1-1 内容管线缺失（第 12.5 章，待办）

当前有 MapData.schema_version（且只对带 layers 的地图生效），但：

- data/units/*.json 没有 schema_version；
- 旧地图（bigmap_demo、skirmish_3v3 等）没有 schema_version；
- 没有统一的 ContentValidator；
- 没有 ContentRegistry；
- BattleScenario.from_json 直接读路径，ID/引用/资源没有统一校验层；
- 没有 per-unit / per-enemy AI profile，AiWeights 仍是全局配置。

结论：现在还做不到“新内容只加数据、校验器自动挡住引用错误”。

修复顺序：

1. UnitDefinition / SkillDefinition schema_version；
2. ContentValidator：地图、单位、技能、武器、Hediff、AI profile 的引用检查；
3. ContentRegistry：按 id 解析，不在场景里拼路径；
4. AI profile 数据化，先支持敌人差异化；
5. 再谈地图/角色批量生产。

## P1-2 文件粒度仍超线（P1-1 旧债）

仍超过约 300 行的核心文件：

- battle_intents.gd 829
- battle_scene.gd 753
- unit_state.gd 574
- battle_hud.gd 410
- attack_resolver.gd 406
- info_panel.gd 390
- pawn_sprite.gd 380
- party_select_widgets.gd 371
- ai_brain.gd 356
- battle_scenario.gd 339
- party_select_page.gd 316
- unit_view.gd 302

这些不是本次新增，但仍违反 8.6；明天按运行时拆分。

## 已通过项

- 单位与靶子统一经 CombatFireService → CombatTarget → AttackResolver；
- 训练靶 profile 已数据化；
- 靶场 LoS 上下文缺失会拒绝；
- UI 不再计算分裂人命中；
- 生产场景不默认测试场景；
- 无 core/systems 反向引用 ui/tests；
- 全量、3v3 对拍、大地图 parity 通过。

## 审计结论

项目“战斗真相”已经过关，但“内容工业化”还没有过关。

在修完 P0-1（Overwatch 绕过 service）和 P0-2（战斗数值硬编码）之前，不应按工业管线批量新增地图/角色/敌人/NPC。
P1-1 内容管线与 P1-2 文件拆分随后做。
