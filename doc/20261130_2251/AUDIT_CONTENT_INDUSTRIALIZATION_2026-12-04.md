# 内容工业化审计（AGENTS 第 12 章）

日期：2026-12-04
范围：game/scripts、game/data、game/scenes、game/tests
基线：AGENTS.md 第 12 章；当前全量 142 套件 / 5,858 断言 / 0 失败；3v3 对拍 61/61；大地图 parity 11/11。

## 结论

P0 已清零；P1-1 内容管线已完成；P1-2 文件粒度仍待处理。

- 可以恢复内容批量生产；
- 地图/单位/技能/AI/Hediff/目标 profile 均有 schema、validator、registry；
- 全量 142/5,858；3v3 对拍 61/61。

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

## P1-1 内容管线（已完成）

已实现：

- 所有单位 JSON 增加 schema_version 与 ai_profile；
- 所有地图 JSON 增加 schema_version；
- 新增 ContentRegistry：按 ID 解析单位配置与 AI profile；
- 新增 ContentValidator：扫描单位/地图/AI profile，校验 schema、ID、技能 effect、武器引用、AI profile；
- BattleScene 启动时执行 ContentValidator，内容错误进入控制台；
- 新增 data/ai/profiles/default.json，单位 AI 权重按 profile 解析；
- BattleScenario 使用 ContentRegistry 加载单位配置，AI Driver 读取单位 profile；
- 18 个技能拆成 data/skills/*.json，单位只引用技能 ID；
- 新增 data/content_manifest.json（schema/content/category 版本）；
- 新增 ContentMigration：v0 -> v1，未来版本过高会拒绝；
- Hediff 与 target profile 补 schema_version，并纳入 ContentValidator；
- 地图装配通过 ContentRegistry.load_map_data 解析；MapData/MapLoader 负责具体格式；
- ContentValidator 当前 0 错误。

结论：P1-1 完成。后续新增内容必须具备 schema、ID、manifest 登记，并通过 ContentValidator。

## P1-2 文件粒度仍超线（继续待办）

仍超过约 300 行的核心文件：

- battle_intents.gd 679（已拆出技能施放 + 目标/武器意图；两批）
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

项目“战斗真相”已过关，P1-1 内容管线已完成，可以进入内容批量生产。

剩余 P1-2 是文件粒度债（多个脚本超过 300 行），不阻塞内容生产，但需要在下一阶段拆分。
新增内容必须走 schema + ContentRegistry + ContentValidator + manifest，并保持 10 局对拍一致。
