# AGENTS / ARCHITECTURE 合规审计

日期：2026-12-04
范围：game/scripts、game/scenes、game/tests、doc/20261130_2251、项目配置与测试入口

修复状态（2026-12-04）：P0-1 / P0-2 / P0-3 已修复；P1-2 / P1-3 / P1-4 已修复。P1-1（文件超过 300 行）安排明天专门重构。

当前结论：P0 清零，P1-2/3/4 清零；仅剩 P1-1 文件粒度债，不阻塞恢复功能开发。

## 1. 通过项

- 单一开火入口：单位与靶子都经 CombatTarget → AttackResolver。
- 生产/测试场景隔离：生产 battle.tscn 无测试默认，测试显式使用 scenes/tests/battle_3v3.tscn。
- 反向依赖：未发现 core/systems 引用 ui 或 tests。
- 3v3 行为对拍：10/10 局，61/61 检查。
- 大地图/3v3 parity：11/11 检查。
- 全量：139 套件 / 5,829 断言 / 0 失败 / 24.2s。
- P0 回归：test_p0_compliance 6 项；test_splitter_ui_click 5 项（真实按钮+真实点击+大地图场景）。
- P1 回归：target LoS/AP 15 项；高 HP 配置 14 项；类型编译通过。

## 2. P0：必须修复后才能恢复功能开发

### P0-1 分裂人第二段命中公式在 UI 里计算

文件：scripts/ui/battle/battle_intents.gd:493-502

UI 直接调用 CombatEvasion、CombatHitChance 并 roll_chance，计算第二段是否命中。

违反：
- AGENTS 3.2：所有命中/伤害公式必须在 scripts/systems/combat/；
- AGENTS 8.1：UI 不得承担战斗规则；
- AGENTS 8.8：不得为了跑通保留跨层公式。

修复：把第二段命中移入 SplitterAction 或 systems/combat 的公开入口；UI 只传目标和请求。

### P0-2 靶场 LoS 上下文可以被静默省略

文件：scripts/core/combat_fire_service.gd:50-53

validate_prop 只有 cell_kind_of.is_valid() 时才检查 LoS；TargetShotAction 的上下文参数是可选的。调用方一旦忘传，LoS 检查直接跳过。

违反：
- AGENTS 8.3：规则入口不能靠调用方自觉；
- AGENTS 11：拒绝/失败不能静默；
- 单入口原则：新地图/新动作忘传上下文就会重现隔墙命中。

修复：上下文改为必填；缺失时 Reject + HUD + push_error，不能当作合法。

### P0-3 训练靶的战斗策略硬编码在 CombatTarget

文件：scripts/core/combat_target.gd:25-28

profile 直接写死 guaranteed_hit、damage 1.0、shots 1、dodge false、cover false。

违反 AGENTS 3.1：伤害/命中参数和定义必须来自数据/Resource，不能硬编码在脚本里。

修复：TargetProfile 从 data/ 读取，或由 TargetState 配置注入；CombatTarget 只承载数据。

## 3. P1：应在本轮或下一轮清理

### P1-1 文件超过 300 行（AGENTS 8.6）

- scripts/ui/battle/battle_intents.gd：829 行
- scripts/ui/battle/battle_scene.gd：753 行
- scripts/core/unit_state.gd：574 行
- scripts/ui/battle/battle_hud.gd：410 行
- scripts/core/attack_resolver.gd：406 行
- scripts/ui/battle/info_panel.gd：390 行
- scripts/ui/battle/pawn_sprite.gd：380 行
- scripts/ui/party_select_widgets.gd：371 行
- scripts/core/ai/ai_brain.gd：356 行
- scripts/core/battle_scenario.gd：339 行
- scripts/ui/party_select_page.gd：316 行
- scripts/ui/battle/unit_view.gd：302 行

这些不是本轮统一入口引入的，但 AGENTS 8.6 是硬规则，不能长期例外。

### P1-2 AttackResolver / CombatTarget 类型退化（已修复）

文件：scripts/core/attack_resolver.gd、scripts/core/combat_target.gd

为了兼容 UnitState / TargetState，defender 被改成无类型，CombatTarget 出现无类型返回和 new()。

违反 AGENTS 5：类型标注尽可能完整，也降低重构安全性。应定义明确的 CombatTarget 类型/接口，或把 unit/prop 分支锁在强类型适配器里。

### P1-3 UI 预检重复 AP/弹药（已修复）

文件：scripts/ui/battle/target_shot_intent.gd:31-44

UI 先检查 AP/弹药，动作层再校验一次。LoS 已回收到动作层，但 AP/弹药仍有两份判断，未来容易一边改一边忘。建议 UI 只做展示性预检，权威校验只留动作层。

### P1-4 测试直接改私有 HP（已修复）

文件：tests/test_bigmap_combat_parity.gd:73、tests/test_high_ground_real_fire.gd:25

测试直接写 unit._hp = 999，绕过 UnitState 的修改入口。应使用场景配置或公开测试入口。

## 4. 恢复开发的门槛（P0 已完成）

1. 修 P0-1：分裂人命中的 UI 公式移入 systems/combat；
2. 修 P0-2：LoS 上下文必填，缺失即拒绝并留痕；
3. 修 P0-3：TargetProfile 数据化；
4. 补回归：分裂人 UI 路径、无上下文靶场、TargetProfile 数据；
5. 再做 P1 文件拆分/类型收紧；
6. 最后才恢复新功能。

在此之前可以继续做只读审计、测试和文档，不建议新增地图、技能或战斗 UI。

## 5. 审计方法

- 扫描 core/systems 对 ui/tests 的引用；
- 扫描 UI 中的 CombatEvasion/CombatHitChance/roll_chance/AttackResolver；
- 统计脚本行数；
- 检查生产场景默认值；
- 运行 10 局 3v3 对拍；
- 运行大地图 parity；
- 运行全量并行套件。
