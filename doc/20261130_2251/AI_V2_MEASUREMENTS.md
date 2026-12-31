# AI v2 六项内容的真机度量与架构审计记录（2026-12-05）

> 口径：全部为**真机点击**（非 headless）跑妖精村完整流程，从开场一路结算到薇斯纳家里
> （`house.tscn` 尾声 `finished`）。harness = `scenes/tests/full_run_demo.tscn`
> → `scripts/testing/full_game_runner.gd`，失败即中止（`stop_on_failure`）。
> 回合数来自 harness 的 `[METRICS]` 输出。

## 1. 指标定义

| 指标 | 含义 |
|---|---|
| wave1 | 第 1 波清空时的回合号 |
| wave2 | 第 2 波清空时的回合号 |
| wave3 | 第 3 波**演出章节开始**时的回合号（该波是剧情波，不是打光） |
| 总回合 | 收尾走到薇斯纳门口（`cell_reached(1,(91,31),r=1)`）时的回合号 |

## 2. 逐条测量

| # | 内容 | 全量套件 / 断言 | 真机 | wave1 | wave2 | wave3 | 总回合 |
|---|---|---|---|---|---|---|---|
| 1 | Squad 级集火 | 152 / 6000 | 2/2 | 31 | 37 | 37 | **42** |
| 2 | Danger Map 替代逐格 guard_value | 153 / 6022 | 2/2 | 30 | 37 | 37 | **44** |
| 3 | Overwatch / 反应射击计入站位分 | 154 / 6028 | 2/2 | 30 | 37 | 37 | **43** |
| 4 | 敌人意图可见 | 155 / 6041 | 2/2 | 30 | 37 | 37 | **43** |
| 5 | 一个敌人一件事 | 155 / 6046 | 2/2 | 30 | 37 | 37 | **43** |
| 6 | 战略层 Behavior Tree（默认关） | 156 / 6061 | 2/2 | 30 | 37 | 37 | **43** |
| — | 架构债重构（行为应不变） | 156 / 6061 | — | — | — | — | — |
| — | **总测试** | **156 / 6061 / 0 失败** | **3/3** | **30** | **37** | **37** | **43** |

- 同一条内容的 2 遍度量**完全一致**（确定性 AI + 固定 seed）。
- 15 遍真机的加权平均：**wave1 30.1 / wave2 37.0 / wave3 37.0 / 三波总回合 43.0**。

## 3. 诚实结论：回合数没有下降

- 第 1 条（集火）42 回合 → 第 2 条（威胁图）44 → 之后稳定 43。
  差异主要出现在**第三波之后的走路段**（37→43），不在战斗本身。
- 这六项提升的是**决策质量与可读性**：
  不再多人打同一个残血目标（集火）、知道哪格会吃反应射击（威胁图）、
  站位会为监视价值加权、玩家能预读敌人意图、内容侧每个敌人有唯一压力标签。
- 想真正压回合数，杠杆在**数值与波次触发**（fire_bonus / band / 换弹阈值 / 刷新节奏），
  而不是继续堆感知层。
- **测量缺口（如实记录）**：第 1 条之前没有 `[METRICS]` 插桩，因此没有「v1 基线」，
  表中第 1 条即本序列的基线。

## 4. 每次全量后的架构审计

### 审计发现并修复的真实缺陷

| 缺陷 | 现象 | 根因 | 修复 + 守卫 |
|---|---|---|---|
| HUD 吃掉棋盘点击 | AI 打不到站在棋盘上边缘的目标（点击落到顶栏上） | 顶栏/行动轴/波次条是 `MOUSE_FILTER_STOP`，而相机被夹在棋盘内滚不出覆盖区 | 改 `IGNORE`；`test_ui_hud_layout` 加 5 条穿透断言 + 1 条反向守卫（技能栏必须 STOP） |
| 纵火狂一开火就断点 | 游戏卡进调试器：`Nonexistent function 'randf' in DeterministicRng` | `ignite_action.gd` 裸调 `rng.randf()`；原测试用裸 `RandomNumberGenerator` 所以测不出 | 改 `rng.roll_chance()`；测试改用生产类型 + 同种子重放一致性 |
| `ai_driver` 341 行 | 超 AGENTS §8.6 的 ~300 行红线 | 技能类行动（瞄准/防御/纵火）构造塞在 driver 里 | 抽出 `ai_skill_actions.gd`，driver 267 行 |
| `evaluate` 12 个参数 | 每加一个策略输入就要改全部调用点 | 缺一个「局面 + 策略」的只读值对象 | 新增 `ai_eval_context.gd`，签名 `evaluate(slots, ctx)` |
| 真机驱动：相机投影未收敛 | 点击落到 HUD 上（点的位置是上一帧的投影） | Camera2D 位置平滑，`focus_on` 后前几帧 transform 还在动 | 等投影稳定（连续两帧 <0.5px）再点；被挡时缩一档重试 |
| 真机驱动：给近战换弹 | 换弹教学永久等待，流程卡死 | 对无限弹药的近战友军按 R → `no_reload_needed`（不花 AP、不结束回合）→ 行动轴永远轮不到 u1 | 新增 `reload_once(unit=N)`：非目标单位**结束回合**，只让目标单位换弹 |

### 审计结论（依赖/所有权）

- `scripts/core`、`scripts/systems` 对 `scripts/ui` 的引用：**0**（grep 命中的 3 处全是注释）。
- 新增依赖边全部同层内（core/ai → core/ai），无反向依赖、无环。
- 状态所有者不变：`UnitState`/`GridState`/`BattleSession` 仍是各自唯一所有者；
  `AiEvalContext`/`AiDangerMap`/`AiIntentBoard` 全部只读、无状态（威胁图与意图按回合缓存，
  缓存持有者是 `AiDriver`/点击驱动，属于派生数据不是游戏状态）。
- 体量：`core/ai` 全部 < 300 行（最大 `tactical_position` 269 / `ai_driver` 267）。

## 5. BOSS 专用 GOAP / HTN / 学习型 AI

见 `doc/20261130_2251/DECISIONS.md` §二十（HTN 优先、GOAP 次之、学习型仅离线冻结，
以及五条硬前提与落地顺序）。`DECISIONS` §十九 记录了战略层 BT 的启用条件。


## 6. 方案一 P0–P4 度量与 P4 前欠账清零（2026-12-31）

> 工具：tools/ai_audit/ai_behavior_report.gd（离线只读，seed=20261206，repro=true），保护指标由 tools/ai_audit/ai_protection_metrics.gd 统一计算。以下为方案一各口径实测，不重签既有基线。

### 6.1 P0 保护/HVT 指标（vol4 训练关真实测量）

- 工具收口：保护指标 helper 抽出后，当前 fairy_village_01 / winter_palace_01 报告与 P2_P0体检_改造后.json 的 ok / steps / decision_digest / final_digest / protection 逐项一致，证明抽取不改变报告口径。
- 真实 vol4 训练关 fairy_village_trainground_2（[P0_保护指标体检_vol4训练关.json](../../AI升级执行文档/P0_保护指标体检_vol4训练关.json)）：steps=633、rounds=62、enemy_units=16、enemy_decisions=472；protection.available=true、hvt_config_ids=[fatui_blizzard_artillery]、hvt_present_decisions=282、ally_decisions_while_hvt=261、ally_near_hvt_count=16、ally_near_hvt_ratio=0.061、ally_avg_distance_to_hvt=16.755。
- 夹具守卫：test_ai_protection_metrics 15/0（真实配置：HVT 识别、HVT 自身不计友军、近卫≤4 与距离和、finalize 比例/均值、阵亡后不累计、无 HVT 名单保留原因）。
- 说明：fairy_village_01 / winter_palace_01 名单本身无 HVT，保护指标在两关保持 available=false；不伪造标签。

### 6.2 P3 前后对比（pre-P3 98c2c083 临时 worktree 对当前 HEAD）

| 关卡 | 指标 | pre-P3 | 当前 HEAD |
|---|---|---|---|
| fairy_village_01 | steps / rounds / enemy_decisions | 217 / 7 / 192 | 117 / 4 / 105 |
| fairy_village_01 | 连续回折 / revisit_ratio / 空过 | 0 / 0.0 / 0 | 0 / 0.0 / 0 |
| fairy_village_01 | attacks / skills | 22 / 13 | 9 / 7（更早结束） |
| winter_palace_01 | steps / rounds / enemy_decisions | 161 / 3 / 138 | 305 / 7 / 265 |
| winter_palace_01 | 连续回折 / revisit_ratio | 7 / 0.054 | 2 / 0.026 |
| winter_palace_01 | end_turns / end_turns_with_ap | 2 / 2 | 1 / 1 |
| winter_palace_01 | attacks / skills | 0 / 25 | 18 / 52 |
| winter_palace_01 | cover_adjacent_ratio / avg_nearest_enemy_distance | 0.739 / 25.507 | 0.655 / 29.415 |

- 口径限制：pre-P3 → 当前 HEAD 差异包含 P3 与随后完成的 P2（P4 与欠账清零不改变 AI 行为）；P2 单独增量见 P2_P0体检_改造前/后（fairy：连续回折 1→0、revisit 0.006→0.0、steps 214→117；winter：连续回折 10→2、cross_round 1→2、revisit 0.045→0.026、end_turns_with_ap 3→1、steps 239→305）。两关 protect 指标仍 unavailable。
- 结论：冬宫反乱逛（连续回折/重复到访）与空过（end_turns_with_ap）明确改善，攻击与技能使用更充分；并非全部指标单调（战斗更长、平均最近距离略升，fairy 因更早结束绝对次数下降），不夸大为全面改善。

### 6.3 P4 证据与终验

- test_ai_readability 55/0、test_ai_intent_ui 29/0、test_enemy_intent_icon 52/0、test_ai_p4_evidence 38/0（多编队：炮兵被护卫/护卫/5 角色/详情/评分折叠/目标死亡口径/角色切换/preview 对 submit_one 直接对拍普通与 BOSS 固定循环）。
- 实拍（1920x1080，非 headless，临时 APPDATA）：[P4_意图预告_头顶标签与详情.png](../../AI升级执行文档/P4_意图预告_头顶标签与详情.png)、[P4_AI决策日志面板.png](../../AI升级执行文档/P4_AI决策日志面板.png)、[P4_多编队_炮兵被护卫与护卫.png](../../AI升级执行文档/P4_多编队_炮兵被护卫与护卫.png)。
- 全量：SUITES=350 / TOTAL=11907 / FAILSUITES=0 / WALL=158.1s；ARCH_GUARD / FRESH_GUARD / COMMIT_GUARD=PASS；SMOKE_EXIT=0；调度器自测 122/0；文档完整性 39/0；battle_flow_10 compare 71/0；volume_fingerprints 通过；基线不重签。


## 7. P5 收尾验收：新敌人零特例接入与机械守卫（2026-12-31）

### 7.1 新敌人 onboarding 证据

- 夹具 tests/fixtures/ai_new_enemy_probe.json（内联新敌人 ai_probe_warden，仅测试注入）：test_ai_new_enemy_onboarding 29/0——合法数据 0 错误、真实 BattleScene 中协调器自动分配 protector（短标签「护卫」）并保护既有炮兵（artillery，「炮兵 被护卫」），同时出现锚点/火力支援/先锋；真实回合 preview/submit_one 成功提交合法动作；非法角色/behavior/缺 tactical/空 tactical/缺 pressure/缺 volume 均报错；玩家缺 tactical 不报错；清理后无覆盖泄漏。
- ContentValidator：test_content_pipeline 19/0；ARCH_GUARD：25/0（含 3 条合成自检；临时违规探针 FAIL→删除 PASS）。
- 样例截图：[P5_新敌人接入样例.png](../../AI升级执行文档/P5_新敌人接入样例.png)（真实 BattleScene + 仅测试注入；新敌方「护卫」与既有炮兵「炮兵 被护卫」；详情显示角色：护卫、指令：护送、护卫对象愚人众暴风雪炮手 (u4)、集火目标阿廖莎 林德贝克五世 (u2)、评分 70.6 与 3 条评分项；已视觉复核）。

### 7.2 P0 体检复跑（seed=20261206，repro=true）

- 报告：[P5_P0体检_复跑.json](../../AI升级执行文档/P5_P0体检_复跑.json)。
- fairy_village_01：steps=117、rounds=4、enemy_decisions=105；与 P2_P0体检_改造后.json 的 ok/steps/decision_digest/final_digest/protection 逐项一致。
- winter_palace_01：steps=305、rounds=7、enemy_decisions=265；与 P2 改造后逐项一致。
- fairy_village_trainground_2：steps=633、rounds=62、enemy_decisions=472；与欠账清零 vol4 报告逐项一致；protection.available=true、hvt_config_ids=[fatui_blizzard_artillery]、hvt_present_decisions=282、ally_decisions_while_hvt=261、ally_near_hvt_ratio=0.061、ally_avg_distance_to_hvt=16.755。
- 结论：P5 未改变 AI 行为/数值/内容；无效往返/空过/保护指标无回退；确定性两遍一致。

### 7.3 终验门禁

- 全量：SUITES=351 / TOTAL=11936 / FAILSUITES=0 / WALL=149.1s；ARCH_GUARD（25/0）/ FRESH_GUARD / COMMIT_GUARD=PASS；SMOKE_EXIT=0；调度器自测 122/0；文档完整性 39/0。
- 基线：battle_flow_10 compare 71/0；volume_digest 并行 15/15 PASS（55.3s）；volume_fingerprints 通过；不重签。
- 方案一 P0–P5 全部完成；P6（HTN/阶段计划层等）按原共识不在方案一范围。


## 8. P5+ 看板敌人AI可视化与自动挂接修复验收（2026-12-31）

### 8.1 Godot 只读诊断与遥测证据

- AiDecision.explain_* 只读字段 + BattleSession.telemetry_event 信号 + 遥测桥（scripts/ui/battle/telemetry/）：test_ai_dashboard_telemetry **51/0**（候选前 6 分数降序/选中一致/分差；权重/指令倍率/计划/战术/来源；固定循环 action_cycle/cursor；无监听者 end_turn 不递增序号；玩家 end_turn 去重；AI submit_one action+ai_decision 且 action_seq 关联；4 参数日志兼容；静态棋盘 rows 0..4/units/doors/overlay/JSON 安全；桥顺序队列/离线有界 300/恢复补发/battle_end/断开信号；env/CLI/发现文件/headless 默认关）。
- 既有 AI/场景守卫：test_ai_readability 55/0、test_ai_p4_evidence 38/0、test_ai_coordination 14/0、test_ai_new_enemy_onboarding 29/0、test_ui_battle_scene_flow 116/0；ARCH_GUARD 25/0；STATE_OWNERS 登记遥测信号/诊断字段/桥为只读旁路（无游戏状态迁移）。

### 8.2 看板修复与「敌人AI」分页证据

- Node：test_dashboard_follow **27/0**、test_ai_dashboard **52/0**、test_map_asset_usage **36/0**；调度器自测 **120/122**（2 项托盘附加用例为当前托盘互斥环境失败，基线同为 120/122）。
- 真浏览器 Edge headless/CDP：e2e_dashboard_follow **27/0**（A 旧 idle 页自动挂接另一端口新 running 后端并同文档实时更新；B 地图素材分页自动切回测试调度实时视图；C 历史回看自动退出回看并切到实时）；e2e_ai_dashboard **21/0**（真实 BattleScene 经桥推送 2 场真实战斗共 6 步/场；实时 SSE 到达；敌方 AI 步自然/程序解释/候选/权重/棋盘 62373 亮像素；第二场实时切换；历史回看与回到实时；每场独立 JSON）。
- 截图：[看板_敌人AI分页截图.png](../../AI升级执行文档/看板_敌人AI分页截图.png)（1600×1500，真实 Godot 第 1 回合 6 步；已视觉复核：自然语言含评分/原因/候选分差/承诺，程序语言含 role/directive/weights/candidates/selected，候选表与聚焦示意棋盘完整可见）。
- 存储/API：每场独立 JSON（静态棋盘只存一次，事件上限 2000，保留最近 20 场）；POST /api/ai/event 512KB 上限与 400/405/409/413；SSE ai_snapshot/ai_event/ai_battle/ai_battle_end；AI 遥测不写测试 state/history。

### 8.3 P0 体检复跑（seed=20261206，repro=true）

- 报告：[P5+_P0体检_看板AI可视化后.json](../../AI升级执行文档/P5+_P0体检_看板AI可视化后.json)；与 P5_P0体检_复跑.json **逐字节一致**（json 内容完全相同）。
- fairy_village_01：steps=117、rounds=4、enemy_decisions=105；winter_palace_01：steps=305、rounds=7、enemy_decisions=265；fairy_village_trainground_2：steps=633、rounds=62、enemy_decisions=472；两遍确定性一致；保护/无效往返/空过率无回退。
- 结论：只读诊断/遥测未改变 AI 行为、数值、内容、存档或基线。

### 8.4 终验门禁

- 全量：**SUITES=352 / TOTAL=11987 / FAILSUITES=0 / WALL=167.7s**；ARCH_GUARD（25/0）/ FRESH_GUARD / COMMIT_GUARD=PASS；SMOKE_EXIT=0；文档完整性 39/0。
- 基线：battle_flow_10 compare **71/0**；volume_digest 并行 **15/15 PASS（60.4s）**；volume_fingerprints 全量通过；不重签。
- 调度器自测 120/122（2 项托盘互斥环境失败已如实记录）；Node/E2E 均绿；P6（HTN/阶段计划层等）不在方案一范围。
