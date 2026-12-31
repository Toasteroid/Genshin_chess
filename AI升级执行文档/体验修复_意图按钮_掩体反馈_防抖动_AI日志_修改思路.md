# 体验修复打包：敌方意图浮框、AI 日志全屏、掩体反馈、防抖动（2026-12-31）

> 用户口径（2026-12-31 提问确认）：
> 1. 敌人头顶金色角色短标签与旧右上意图块一起移除；在敌人 HP 条右侧加白色黑边尖三角按钮（向右=收起，向左=展开）；点击后复用现有半透明花边框（`dialogue.chat_frame`）在按钮右侧展开可拖动浮框，金色文字显示敌人定位，再点同一按钮收起；取消悬停自动弹出。
> 2. AI 决策日志改为全屏覆盖式看板（小棋盘、时间轴、多个候选），实时更新不暂停；背景用 game_material 出候选由用户选择——用户选定黑金战术指挥室（job `imyaxms13f64900` 候选 0）；页面标题 `Vesna's Operation Room`，标题用黑金渐变蒙版艺术字（先出蒙版/底图，再以底图填充字形区域，无需授权）。全屏时旧调试面板与其它浮框不得互相遮挡。
> 3. 掩体闪避：用户射击半掩体/全掩体后的敌人时体感不到减命中；要求瞄准时清晰显示掩体 +20/+40%、总闪避、命中率。追加口径：吃掩体惩罚时显示两次命中率 `78%(98%)`——实际命中率绿色，括号与无掩体命中率黄色。
> 4. AI 兜圈/抖动/来回移动：采用「高惩罚 + 强制例外（撤退/目标失效/无路可走可回访）」；不硬禁止回访。

## 分项设计与验收

### A. 敌方意图：三角按钮 + 可拖动花边浮框

- 去掉：`UnitView` 的 `IntentBadge`（头顶金色短标签及其字体/样式/接口）；旧悬停/查看自动弹出 `BattleScene._sync_enemy_intent_detail`。
- 按钮：`UnitView` 血条外侧右端画白色黑边尖三角（边长 = 血条高 × 1.2，同左侧意图图标；有护甲徽章时排在护甲右侧）；展开时尖端向左。显示条件：敌人存活/在场/非 scripted_idle/非 BOSS 屏幕条，且有意图快照。
- 命中：`BattleScene._unhandled_input` 在查看模式/意图层之前只读命中三角按钮矩形（`UnitView.intent_button_hit_rect`），不吞棋盘点击；正常与查看模式都可点击。
- 浮框：`EnemyIntentDetailPanel` 改为 `Control`，复用 `dialogue.chat_frame` 九宫格花边 + `BattleGlass` 动态模糊；首开在按钮右侧并夹在屏幕内；拖动用 InputEvent 相对位移（不使用全局鼠标坐标），记住位置；同敌人再点收起，点另一敌人切换内容并保持位置；`_update_enemy_intent_icon` 刷新内容，`_clear_enemy_intent_icon` / `_refresh_enemy_intent_icons` 自动收起。
- 金色文字：`title_label` = `敌人定位：<单位名>（u<id>） 位置 (x,y)`；其余角色/指令/下一步/原因/集火/护卫/评分/承诺沿用快照。
- 守卫：`test_ai_intent_ui.gd`（真实点击三角按钮展开/收起/切换/拖动/查看模式/无快照/无旧标签）；`test_ai_p4_evidence.gd`、`test_ai_new_enemy_onboarding.gd` 同步改断言。

### B. AI 决策日志全屏看板

- 背景资产：黑金战术指挥室（job `imyaxms13f64900` 候选 0，人工审核后用户选定）；第二候选军械档案库（job `imyaxmudm0dd4f5`）留档不采用。
- 标题：`Vesna's Operation Room`；黑金渐变蒙版艺术字（另出蒙版/底图，字形区域用底图填充）。
- 交互：点击「AI 日志」按钮全屏覆盖；不暂停战斗，实时刷新；旧 `ai_debug_panel` 不再与其它框重叠；可关闭返回战斗；包含小棋盘、时间轴、候选评分项；读取现有 `AiDecisionLog`/遥测数据，不新建第二份日志状态。
- 守卫：更新 `test_ai_intent_ui.gd` 的 AI 日志段与新增全屏面板守卫；资产登记 `ui_asset_catalog.json` + provenance。

### C. 掩体闪避与瞄准反馈

- 先证实：`CombatTargeting.best_cover/cover_bonus` 半掩体 +20%、全掩体在目标监视探身时 +40%；`CombatPeek.resolve_positions` 保证防守方掩体按真实格计算；补真实链测试（半掩体/全掩体 + 监视探身 + 攻击方探身）。
- 反馈：瞄准预览显示「掩体 +20/+40%、总闪避、命中率」；吃掩体时命中率显示为 `实际%(无掩体%)`，实际命中率绿色，括号与无掩体命中率黄色。无掩体时保持原单值显示（绿色）。
- 守卫：攻击预览/信息面板文本与颜色断言；真实瞄准路径。

### D. AI 反复移动高惩罚

- 权重：`weights.json` 新增可配置回访惩罚（如 `revisit_cell_penalty` / `reverse_move_penalty`，默认高值）与近 N 回合记忆窗口；`AiWeights` 往返读写、缺省回退。
- 状态：复用 `BattleScenario.ai_state` 的每单位记忆（唯一所有者 `AiTacticalState`，随快照/存档/悔棋）；记录每单位最近若干次落点；由 `AiDriver`/`AiActionPlanner` 读取，不新建第二份状态。
- 规则：候选落点命中最近访问格/原路折返时扣高惩罚；撤退（flee/leash）、目标失效、无其他合法落点等强制例外不受惩罚或按数据放宽。
- 守卫：先红后绿——合成局面 A→B→A 抖动在旧代码上红，加入惩罚后绿；真实地图固定 seed 对拍记录反复移动下降；更新必要基线并解释。
## 进度记录

### 2026-12-31 · A 敌方意图浮框（已提交 5962f9e0）

- 已实现并提交：头顶金色短标签与悬停自动弹窗退役；血条右侧白色黑边三角按钮；`dialogue.chat_frame` 花边 + BattleGlass 可拖动浮框；金色「敌人定位」；快照清空/刷新自动收起。
- 定向：test_ai_intent_ui 47/0、test_ai_p4_evidence 38/0、test_ai_new_enemy_onboarding 29/0、test_enemy_intent_icon 52/0、test_ai_readability 55/0、test_ui_battle_scene_flow 116/0、test_ui_aspect 104/0、test_battle_glass 24/0、test_ui_hp_bar 43/0、test_ui_shield_boss_bar 22/0、test_volume_fingerprints 25/0。

### 2026-12-31 · C 掩体闪避与瞄准双色命中率（本提交）

- 核实结论：掩体闪避链路生效——半掩体（目标正前方相邻且在射线上）+20%，全掩体（目标在监视探身暴露时）+40%；攻击方探身换射线可绕开掩体，属于 R-14 侧翼破解口径。用户体感不到主要因为缺少显式数值反馈；本次补齐。
- `AttackResolver`：`ranged_hit_breakdown` 用同一个 `_ranged_outcome` 计算「实际」与「不计掩体」两次，新增 `shot_chance_no_cover / evasion_multiplier_no_cover`；实际结算数值不变。
- `AttackPreview`：`hit_chance_without_cover / has_cover_penalty() / hit_chance_display()`；`describe()` 在吃掩体时写 `命中 62%(82%)`，`sources_lines()` 写明掩体加成与不计掩体命中率。
- `BoardView`：命中率牌改 `RichTextLabel`；吃掩体时 `实际%(不计掩体%)`，实际用绿色 `HIT_CHANCE_TEXT`，括号与无掩体值用黄色 `HIT_NO_COVER_TEXT`；无掩体保持单值绿色。
- `BattleTargetIntents.update_hover_hit_chance` 传入两个百分比；`InfoPanel` 公式行在有掩体惩罚时也输出绿色实际 + 黄色括号值。
- 守卫：新增 `test_cover_feedback.gd` 23/0（半掩体 62%(82%)、全掩体监视探身 42%(82%)、不计掩体值 = 无掩体对照 82%、双色 BBCode 与解析文本、无掩体单值/隐藏）；同步 test_ui_battle_scene_flow（RichTextLabel）；回归 test_ui_battle_attack_preview 66/0、test_attack_resolver 77/0、test_aim_skill_exclusive 8/0、test_tactical_overlay_style 16/0、test_ui_battle_attack_commit 26/0、test_combat_rules 30/0、test_ui_battle_scene_flow 116/0。
### 2026-12-31 · B AI 决策日志全屏（Vesna's Operation Room，本提交）

- 背景：用户从 2 张 game_material 候选中选定黑金战术指挥室（job `imyaxms13f64900` #0，2816×1584，人工审核）；第二候选军械档案库（`imyaxmudm0dd4f5`）留档不采用。
- 标题：`Vesna's Operation Room`；黑金渐变蒙版艺术字——填充底图 job `imyay5pdg1d232a` #0（2K 黑金渐变，用户授权自行出图、自动审核）；字形蒙版 `data/ui/ai_log_title_mask.png`（2048×320，Bebas Neue 按标题文本生成）；`shaders/ai_log_title_mask.gdshader` 以蒙版 alpha 裁剪填充底图。缺任一资源时回退金色文字并 push_warning。
- 面板：`AiDebugLogPanel` 从右侧 428×500 小面板重写为全屏 `Control`（`PRESET_FULL_RECT`，z_index=200，屏幕暗化 + 背景整图 cover）；三栏：左侧行动时间轴（最新在上、最多 64 条、选中高亮）、中间实时小棋盘（`AiLogMiniBoard` 局部 17×11 格：地形/掩体/门/道具/活单位/行动者金圈/目标红圈/落点绿菱/路径金线）、右侧决策详情（角色/指令/行动/原因/承诺/评分构成/候选排名卡片，含已选标记与落后分差）；右上实时监视/回合/条数/返回战场（ESC）。
- 不暂停战斗：`tick()` 每 6 帧刷新，新决策到达自动更新时间轴并跟随最新；点击旧条目可回看；小棋盘每帧按当前战场刷新。全屏期间 `BattleScene._unhandled_input` 拦截战斗输入，ESC 关闭返回；打开时自动收起敌方意图浮框，避免遮挡。旧小面板 UI 已退役（无平行系统）。
- 数据面扩展：`AiDecisionLog` 条目新增可选只读字段 `actor_cell / path / candidates / skill_label`（`append_decision` 从 decision 填充；旧写入方缺省为空；非法 candidates 显式拒绝）；`AiDriver._log_ai_decision` 记录提交前行动格。未新增第二份日志状态。
- 资源登记：`panel.ai_log_background`（手动选择 job `imyaxms13f64900` #0）与 `panel.ai_log_title_fill`（自动审核 job `imyay5pdg1d232a` #0）入 `ui_asset_catalog.json` + provenance + sha256；`test_ui_asset_catalog` 47/0（清单 212 文件/182 key）；`volume_fingerprints` 重签（新增 shared UI 资产/清单）。
- 守卫：`test_ai_intent_ui` 55/0（全屏覆盖视口、背景/标题蒙版、空态、时间轴中文摘要、详情、2 候选、小棋盘绑定、实时追加第 2 条、回看旧条目、ESC 关闭、与意图浮框互斥）；新增 `test_ai_log_overlay.gd` 12/0（真实规划候选含 4 个写入日志、actor_cell/path/candidates 落盘、深拷贝隔离、旧条目兼容、非法 candidates 拒绝、确定性）；回归 test_ai_readability 55/0、test_ai_dashboard_telemetry 51/0、test_ui_asset_catalog 47/0、test_volume_fingerprints 25/0；实拍 `tools/showcase/p4_intent_shot.gd --mode=log` 输出 1920×1080 已目检。
### 2026-12-31 · D AI 反抖动（本提交）

- 用户口径：对 AI 兜圈/抖动/来回移动给**很高惩罚**，但保留强制例外（撤退、目标失效、无路可走可回访）；不硬禁止。
- 权重（`data/ai/weights.json` + `AiWeights`）：`revisit_cell_penalty=80`、`revisit_window_rounds=3`、`revisit_memory_limit=4`，带`_revisit_comment`；缺字段回退内置默认。
- 状态所有权：复用 `BattleScenario.ai_state.units[unit_id].recent_cells`（`AiTacticalState.append_recent_cell / recent_cells_of`，条目 `[x,y,round]`，去重+上限+回合窗口，随快照/存档/悔棋）；不新建第二份状态。`AiDriver._record_commitments` 仅在实际提交成功后记录出发格与落点（`cycle_decision` 不记录）；preview/intent 不写记忆。
- 评分：`TacticalAi` 读取窗口内最近落点传入 planner；`AiEvalContext` 携带 `recent_cells / revisit_cell_penalty`；`TacticalPosition.evaluate` 在入选 finalists 前对非原地且命中最近落点的候选扣 `revisit_cell_penalty`，breakdown 记 `revisit_penalty`。强制例外：可达范围内除原地外没有任何新鲜落点时不施加；ghost 显形逃跑候选与无目标接敌 fallback 候选独立生成，不受此扣分阻断。
- 守卫：新增 `test_ai_anti_jitter.gd` 20/0（权重/往返/缺省、记忆去重/上限/窗口/快照往返/非法入参、真实场景无惩罚选 (7,5) vs 惩罚后改选 (7,6)、关罚可复现、全可达格均在记忆时强制例外与无惩罚一致）。
- 基线：weights.json 属于 shared 内容 → `volume_fingerprints` 全卷重签；AI 行为改变 → `battle_flow_10.json` 与 `volume_digest.json` 重签（逐项说明：决策序列变化来自高惩罚减少旧落点回选；不是规则/公式错误）。
- 回归：test_ai_commitment 35/0、test_ai_tactical_state 36/0、test_ai_brain 49/0、test_tactical_ai 14/0、test_battle_ai_3v3 13/0、test_ai_tactics_data 44/0、test_ai_no_idle 10/0、test_ai_far_route_no_loop 6/0、test_ai_behavior_metrics 15/0、test_ai_protection_metrics 15/0、test_ai_coordination 14/0、test_ai_squad_directives 16/0、test_ai_role_assignment 15/0、test_ai_breach 11/0、test_ai_macro_action 12/0、test_ai_door_exit 5/0、test_volume_fingerprints 25/0。
### 2026-12-31 · 收口验证（本提交仅文档/uid）

- 全量回归：**SUITES=355 / TOTAL=12071 / FAILSUITES=0 / WALL=132.5s**，ARCH_GUARD=PASS、FRESH_GUARD=PASS、COMMIT_GUARD=PASS、SMOKE_EXIT=0。
- 章节门禁：digest 并行对拍 **DIGEST_PARALLEL=PASS JOBS=15 FAILED=0 WALL=60.7s**；flow 10 局对拍 **71/0**；test_volume_baselines 27/0；test_volume_fingerprints 25/0；Node ARCH 25/0（36 既有告警）、doc integrity 39/0、fresh 3/0。
- 新增/更新守卫汇总：test_ai_intent_ui 55/0、test_cover_feedback 23/0、test_ai_log_overlay 12/0、test_ai_anti_jitter 20/0、test_ui_asset_catalog 47/0、test_battle_ui_decoupling 135/0、test_ai_readability 55/0、test_ai_dashboard_telemetry 51/0、test_ai_p4_evidence 38/0、test_ai_new_enemy_onboarding 29/0、test_enemy_intent_icon 52/0、test_ui_battle_scene_flow 116/0、test_ui_aspect 104/0、test_battle_glass 24/0、test_ui_hp_bar 43/0、test_ui_shield_boss_bar 22/0、test_ui_battle_attack_preview 66/0、test_attack_resolver 77/0、test_aim_skill_exclusive 8/0、test_tactical_overlay_style 16/0、test_ui_battle_attack_commit 26/0、test_combat_rules 30/0、AI 专项 17 套（见 D 节）。
- 实拍目检：`tools/showcase/p4_intent_shot.gd --mode=log` 真实场景 1920×1080 截图确认黑金指挥室背景、Vesna's Operation Room 蒙版艺术字、三栏布局、候选排名（5 个候选）与小棋盘。
- 已知边界：BOSS 使用屏幕顶栏血条（不在棋盘头顶画条），本次三角按钮覆盖常规棋盘血条敌人；BOSS 顶栏如需同款按钮可在后续追加。digest/flow 基线已按新 AI 行为重签并逐项验证。

### 2026-12-31 · 后续修复：第五章波次敌人主武器为空导致固守且不开枪（用户报障）

- 现象（用户实测几个回合）：winter_palace_01 中愚人众线列军被标记 HOLD(固守)，每回合只 MOVE/开门，从不开火；用户提供游戏内 AI 决策记录。
- 证据链：
  - `AppData/Local/GenshinChess/test_scheduler/ai_battles/winter_palace_01-1798685471064-8956.json`：线列军 20 条动作全为 MOVE/DOOR，无 ATTACK。
  - `AppData/Roaming/Godot/app_userdata/Genshin_chess/logs/godot.log`：r5/r6 的 u13/u15/u17 行显示 `role=`（空）`directive=HOLD(固守)`，只 MOVE/OPEN_DOOR。
  - `saves/slot_1.json`：所有敌方波次单位 `state.main_weapon=""`（玩家有 dev_rifle）；`ai_state.squads` 只有 1 个小队且 roles 仅 u18/u19（塔卫，有技能），context squad_count=2 / enemy_count=8 → outnumbered=true → HOLD。
- 根因：`game/tools/mapgen/winter_palace.mjs` 第 185 行给所有波次条目生成 `main_weapon: ''`，覆盖了单位配置的 `equipment.main`（fatui_rifle / heavysmg / Chosen_DisruptorRifle / fatui_inscribed_lasergun）；`BattleScenario._apply_units` 把显式空串当真实覆盖不回落配置；线列军没有主武器也没有角色技能，`AiSquadCoordinator.squad_units_of` 将其排除出小队 → 小队只剩 2 名塔卫 → outnumbered 误判 HOLD；线列军没有主武器，AI 没有开火候选，只能走位/开门；role 空白。旧存档 `BattleSnapshot.apply` 重新 spawn 也传空 main_weapon，同样中招。与本次反抖动/攻击权重无关，是 vol5 波次内容生成以来一直存在的 bug。
- 修复：
  1. `winter_palace.mjs`：波次条目 `main_weapon: info.main_weapon`；重新生成 `data/maps/winter_palace_01.json`，32 个波次敌人补齐主武器（diff 仅 32 行 main_weapon）。
  2. `BattleScenario._apply_units`：条目 main/side/armor/gear 为空串/null 时回落单位配置 equipment；显式非空覆盖仍优先。
  3. `BattleSnapshot.apply`：旧档回填时把 unit state 里空 main/side_weapon 同步为 scenario 实际武器（修 `main_weapon_id()` 空白，旧档继续可自动补回主武器）。
  4. 新增守卫 `test_enemy_wave_weapons.gd` 21/0：全地图静态守卫（禁止空 main_weapon 覆盖配置）、winter_palace 32 条目校验、真实 spawn 回落、旧档 BattleSnapshot 恢复、9 敌人小队统计 9 且不 outnumbered、指令非 HOLD、5 线列军均有角色、8v8 预览为开火或移动后开火、真实 1v1 连续两回合开火。
  5. 修 `test_vol5_click_flow.gd:196` 旧笔误（battle.session.unit_by_id → battle.scenario.unit_by_id，之前脚本错误截断测试，现 19/0）；`test_vol5_full_click_flow.gd` 测试专用装备改为八人全给 dev_rifle+dev_armor（否则 A2 四人在带枪的第 2 波被全灭，剧情停在 A2 无法通关）。
- 机制说明：按 R-27 主武器开火消耗全部剩余 AP 并结束回合，因此线列军每回合最多 1 次主武器开火（可先 1 AP 移动再用剩余 AP 开火）；本次修的是「根本没有主武器可开火」，不是把开火改成 2 次。
- 验证：全地图无空 main_weapon 覆盖；真实 AI 探针 winter_palace_01 seed 20261206：线列军 ATTACK 13 次 / MOVE 30 次（修复前 0 次开火），全部 6 回合结束；vol5 digest 新基线 3 seeds over=true rounds 6/6/4 steps 188/177/132；vol1-4 digest 与 battle_flow_10 未变；volume_fingerprints 重签；vol5 digest 并行 3/3 PASS；全量 356 套件 / 12,093 断言 / 0 失败；FRESH_GUARD 重建 map_editor.html 后 PASS。