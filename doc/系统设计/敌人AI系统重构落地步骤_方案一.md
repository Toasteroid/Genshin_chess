# 敌人 AI 系统重构 / 改造 / 升级落地步骤（方案一：分层效用 + 承诺与角色协同）

> 日期：2026-12-31  
> 状态：**实施计划（已获用户同意方案一，按本文档分期开工）**  
> 依据：[敌人AI行动规则与架构选型.md](敌人AI行动规则与架构选型.md)（含 §4.1 用户四维裁决：方案一 20/20 最优）  
> 适用范围：全部敌人单位、小队/波次级 AI；BOSS/精英沿用同一框架（保留固定循环/特殊机制，后续可叠加 HTN 计划层）  
> 硬约束：单一战斗真相、确定性对拍、存档/快照/悔棋回滚一致、GDScript 性能预算、内容数据化、无平行系统（§15）、每个行为变更先红后绿

---

## 0. 目标与验收总纲

### 0.1 目标（对应四维可感知标准）

| 用户维度 | 本计划的可验收结果 |
|---|---|
| (1) 兵种打法风格清晰可辨 | 每个兵种通过「角色/战术标签 + 数据化行为参数 + 可读意图」呈现稳定、可区分的打法：拉远/风筝、冲锋、绕侧、站桩锚点、保护高价值目标、集火等；玩家能从单位身上和行动中说出其定位 |
| (2) 同兵种在不同小队认领不同角色 | 小队协调器按队伍构成/战场态势动态分配角色槽位；同一兵种换一个编队会自然换角色（例如有脆弱炮手时当护卫、缺前排时当锚点/先锋），无需新写代码或新 JSON 特例 |
| (3) 同小队自行配合 | 共享小队黑板 + 角色槽位 + 协同原语：集火、交叉火力、掩体共享、保护脆弱高价值目标、侧翼包抄、监视封锁、不挡友军路线；同队单位无需逐个脚本即可自发协同 |
| (4) 新敌人零特例融入 | 新敌人只填一份数据（战术标签、role_fit、行为参数、既有武器/技能引用）；协调器自动给它分配角色并复用通用原语；不新增 GDScript、不新增按单位 id/config 的分支；只有全新战斗机制才在公用动作/考量库里加一次共享支持 |

### 0.2 不改的东西（红线）

- 不改伤害/命中/护盾/掩体/LoS/AP 公式；AI 仍然只读状态、只通过 BattleAction 提交，复用 AttackResolver.preview_volley 与现有动作（§12.4）。
- 不破坏确定性：固定 seed + deterministic 排序/平局（禁止随机平局）；AI 新增持久状态必须可序列化、可快照/回滚/读档、参与对拍。
- 不引入重搜索/全量模拟；单次决策/协调必须有界并纳入性能守卫。
- 不长期保留两套 AI 数据面：旧 ai_style 风格模块 / AiSquadIntent 在迁移提交中退役（§15.3 迁移即退役）；临时未接线的开发阶段不形成生产兼容分支。
- 不引入未经审核的新美术素材；角色可读性优先用文本/提示/现有图标与颜色（若后续需要专属角色图标，另走 game_material 人工审核流程）。
- BOSS 固定 action_cycle 与既有特殊机制（元帅威权时代、幽灵显形等）保留其正确性，不被通用 AI 改坏。

### 0.3 当前基线（开工前复核）

- 全量门禁基线（2026-12-31 最后一条全量）：336 套件 / 11,578 断言 / 0 失败 / wall 111.9s；ARCH_GUARD / FRESH_GUARD / COMMIT_GUARD PASS；SMOKE_EXIT=0。
- vol5 digest：3 seeds × ok=6，11.7s（重签后）；卷指纹 6 卷；20 局存档随机对拍；test_ai_eval_perf 现有预算 evaluate ≤150ms / decide ≤300ms。
- AI 现有资产：core/ai/ 下 AiBrain、TacticalAi、TacticalPosition、AiTargetScorer、AiSkillPicker、AiSkillActions、AiDriver、AiDangerMap、AiPathField、AiSquadPlanner、AiSquadIntent、AiStyleRegistry + 6 个风格模块；data/ai 下 weights.json + profiles（default + blizzard_artillery / ghost / mutant / towerguard）；敌兵 20 余种（线列军、游击兵、7th 近卫纵火狂/队长、生化兵、炮兵、指挥官、政委、幽灵、训犬师、哈士奇、气象兵、异变者、灵能兵、灵能兵元帅、塔卫、薇斯纳 Alter 等）。
- 已知暂缓项：第 2 轮 bug (2) 技能 CD 后无所事事、bug (3) 寻路连通性 & 指挥官近战；历史风险：AI 寻路调用未统一传 pass_side、近战副武器特例（政委）靠 if 分支。

---

## 1. 目标架构与模块蓝图

### 1.1 分层结构（四层 + 两个支撑）

    遇到敌人行动（或意图公示 preview）时：
      AiDriver.submit_one / EnemyIntentPresenter.preview
        ↓ 同一批只读输入
      ① AiSquadCoordinator（小队/战略层，纯计算 + 确定性缓存）
         输入：本阵营存活单位、单位战术数据、关卡/波次上下文、战场态势（威胁图/路线场）
         动作：选 Directive（指令）→ 生成角色槽位 → 分配每个单位 Role + 共享黑板
               （集火目标、保护对象、侧翼路线、锚点、掩体/监视覆盖）
        ↓ SquadPlan（只读黑板）
      ② AiActionPlanner（单位决策层 = 统一宏观动作效用评分）
         候选提供者：攻击/连击、技能、移动（候选站位）、监视、蹲伏/防守、换弹、治疗、开门
         评分：期望收益(preview_volley) + 站位/角色/协同/保护/侧翼/锚点 + 准备下回合
               - 风险/暴露/路程/惩罚 + 承诺加分（当前已承诺目标/锚点）
         输出：AiDecision（+ 结构化 explanation）
        ↓
      ③ AiTacticalState（承诺/记忆层，唯一所有者，可序列化）
         每单位/小队：指令、角色、集火/保护对象、承诺目标/锚点、上回合动作/位置、hold_until
      ④ 执行层（不变）
         AiDriver 翻译 AiDecision → BattleAction → BattleSession（单一战斗真相）
      支撑：
        AiTacticalConsiderations（通用战术原语/考量库，只写一次）
        AiRoleRegistry / AiDirectiveRegistry（数据注册表）
        AiDecisionExplainer / AiDecisionLog（可读日志 + 意图预告输入）
        AiDangerMap / AiPathField（空间查询层，统一寻路 pass_side/门/友军可穿）

### 1.2 模块清单（新增 / 升级 / 退役）

| 阶段 | 文件（game/scripts/core/ai/ 等） | 处理 | 职责 |
|---|---|---|---|
| P1 | data/ai/roles.json、data/ai/directives.json | 新增 | 角色/指令/原语注册数据（唯一数据面） |
| P1 | ai_role_registry.gd、ai_directive_registry.gd | 新增 | 加载/校验数据、按 id 查角色/指令与槽位 |
| P1 | ai_tactical_state.gd | 新增 | 承诺/角色/黑板持久状态；to_dict/from_dict、剪枝、签名/缓存失效 |
| P1 | battle_scenario.gd、battle_snapshot.gd、battle_transaction.gd | 修改 | 持有/序列化/快照/回滚 AI 状态；读单位 tactical 数据并解析 profile |
| P2 | ai_action_candidate.gd、ai_action_planner.gd | 新增 | 统一候选对象与动作评分/选择（替代 TacticalAi 优先级前置链） |
| P2 | ai_commitment_tracker.gd（或并入 AiTacticalState，确定后只留一处） | 新增 | 滞后/承诺：目标/锚点保留、切换阈值、TTL、失效释放 |
| P2 | ai_driver.gd、tactical_ai.gd、ai_brain.gd | 修改 | 接入 planner + state；AiBrain 作为兼容门面保留签名；执行层不变 |
| P2 | ai_path_field.gd、tactical_ai.gd、ai_driver.gd | 修改 | AI 寻路统一传 pass_side=actor.side，门可穿、友军可穿；移除近战副武器特例 if（改数据驱动武器候选） |
| P3 | ai_tactical_considerations.gd | 新增 | 通用原语：Kite、Charge、Flank、Anchor、Screen、Protect、FocusFire、Deny、SelfPreserve、CoverShare/Crossfire |
| P3 | ai_squad_coordinator.gd | 新增 | 每回合/每方计算 Directive、角色槽位、确定性分配、共享黑板；preview 与执行同源 |
| P3 | ai_eval_context.gd、tactical_position.gd、ai_target_scorer.gd、ai_skill_picker.gd/ai_skill_actions.gd | 修改 | 加入角色/指令/协同/保护/承诺项；技能改为候选提供者（不再前置一票决定）；动作构造复用 |
| P3 | ai_squad_planner.gd、ai_squad_intent.gd、styles/*.gd、ai_style_registry.gd | 迁移后**退役删除** | 集火逻辑并入协调器/考量；PUSH/HOLD 行为树并入 directives 规则；6 风格迁移到 behaviors+原语数据；删除 ai_style 字段/旧开关（§15 迁移即退役） |
| P3 | data/units/*.json（全部敌人）、data/ai/profiles/*.json、weights.json | 修改 | 全部敌兵补 tactical 块（tags/role_fit/behaviors/threat_priority）；权重/阈值数据化 |
| P4 | ai_decision_explainer.gd、ai_decision_log.gd；enemy_intent.gd、enemy_intent_presenter.gd、unit_view.gd | 新增/修改 | 结构化决策原因/得分分解/承诺状态；意图图标 + 角色/目标/保护关系可读预告；ui/battle 仅只读 core |
| P4 | ai_decision.gd、ai_driver.gd | 修改 | AiDecision 增加角色/指令/解释字段（kind 枚举只在末尾追加，如需要 CROUCH；全部走现有 match） |
| P5 | content_validator.gd、content_migration.gd、volume_scope.gd / volume_audit.gd、tests/test_architecture.mjs | 修改 | 校验 tactical 数据/角色/指令引用；禁止 AI 代码按单位 id/config 写特例；旧字段清理 |
| 全程 | tests/test_ai_*.gd、fixtures、doc/** | 新增/更新 | 见 §2 各阶段守卫与 §4 测试矩阵 |

### 1.3 数据模型（唯一数据面）

**A. data/ai/roles.json（角色定义 + 可读标签 + 原语绑定）**

    {
      "schema_version": 1,
      "roles": {
        "anchor": {
          "display_name": "锚点", "icon": "intent_wait", "slot_priority": 20,
          "summary": "固守关键格/掩体，少移动，监视与火力封锁",
          "enabled_primitives": ["Anchor", "Deny", "CoverShare", "FocusFire"],
          "default_weights": { "anchor_affinity": 1.0, "self_preservation": 0.4, "flank_affinity": 0.0 }
        },
        "vanguard": { "说明": "先锋：冲锋/贴脸，保护高价值时优先顶前，权衡掩体" },
        "fire_support": { "说明": "火力支援：中距射界/掩体/交叉火力/监视" },
        "flanker": { "说明": "侧翼：高机动、绕侧路线、优先打暴露/后排" },
        "artillery": { "说明": "炮兵：远距离射程带/自保/被贴脸脱战；fragile_high_value 标签" },
        "protector": { "说明": "护卫：高价值目标存活时前侧遮挡/监视/优先攻击威胁源" }
      }
    }

初始 6 角色（可数据扩展，不改代码）。角色是「槽位/职责」；行为差异由 role_fit + behaviors 参数 + enabled_primitives 共同定义。

**B. data/ai/directives.json（指令规则与槽位需求）**

    {
      "schema_version": 1,
      "directives": {
        "PUSH": { "display_name": "压上", "slot_demands": {"vanguard": 1, "fire_support": 1, "flanker": 1, "anchor": 1},
                  "weight_mul": {"approach": 1.6, "guard": 0.8, "fire": 1.1},
                  "rules": [{"when": "enemies_visible>0 and not_outnumbered", "priority": 10}] },
        "HOLD": { "说明": "受压制/残血/防守任务，收拢吃掩体" },
        "FOCUS": { "说明": "优先集火指定/低有效血量目标" },
        "FLANK": { "说明": "分配侧翼路线，绕后夹击" },
        "ESCORT": { "说明": "保护脆弱高价值目标（炮手等），protector/前侧站位" },
        "RETREAT": { "说明": "残血/被贴脸撤离" },
        "BOSS_PHASE": { "说明": "BOSS/精英阶段占位，不覆盖 action_cycle；仅影响走位/保护" }
      }
    }

规则为确定性条件表（无随机）；输入为局势快照（人数、残血数、可见敌数、是否有 fragile_high_value 存活、任务标签、波次等）。可选关卡/单位条目字段 squad_directive 固定指令（校验合法），优先级：固定 > 自动规则按 priority/固定顺序首条命中。

**C. 单位战术块（data/units/<id>.json，新字段 tactical；也允许 profile 提供默认值）**

    "tactical": {
      "tags": ["ranged", "artillery", "fragile_high_value"],
      "role_fit": { "artillery": 1.0, "fire_support": 0.65, "flanker": 0.1, "anchor": 0.1 },
      "behaviors": {
        "prefer_band": [0.55, 0.90],
        "charge_pull": 0.0,
        "flank_affinity": 0.0,
        "anchor_affinity": 0.0,
        "self_preservation": 0.9,
        "protect_priority": 0.0,
        "threat_priority": 0.6
      }
    }

解析优先级（写进文档与 ContentValidator）：关卡条目 tactical 覆盖 > 单位 JSON tactical > AI profile tactical 默认 > 系统默认值。ai_profile 仍只负责权重/资源字段；ai_style 在迁移提交中退役删除。

**D. 行为参数含义（全部通用，不按单位分支）**

- prefer_band：远程偏好射程带（占最大射程比例，[近端,远端]）；空 = 不偏好远射程带。
- charge_pull：近战冲锋/贴近倾向（距离阻尼）。
- flank_affinity：绕侧/绕后路线与侧翼射击角权重。
- anchor_affinity：原地/关键格/掩体固守权重（锚点、站桩）。
- self_preservation：残血/被贴脸/被多敌瞄准时自保/拉开/找掩体的权重。
- protect_priority：对脆弱高价值队友的保护/拦威胁权重（护卫、前线兵）。
- threat_priority：被敌方评估为高价值目标的威胁权重。
- enabled_primitives 来自角色；单位也可在 tactical 中禁用/强化个别原语（如幽灵禁用 Anchor；塔卫强化 Anchor/Deny）。

### 1.4 状态与所有权（新增持久状态设计）

**所有者：BattleScenario.ai_state（类型 AiTacticalState，新增）**。选择理由：AI 状态跨回合存在，但属于某场战斗；BattleScenario 已持有单位/武器/AI profile 解析表；BattleSnapshot 捕获 scenario、BattleTransaction 捕获 scenario/session，均可在同一提交接入；读档/失败重试/章节快照均走 BattleSnapshot。

    AiTacticalState 字段（schema_version=1，纯 JSON 基础类型）：
      squads: { side_int: { round, directive_id, slots:{role:count}, roles:{unit_id:role_id},
                            focus_target_id, protect_target_ids:[], flank_route:[[x,y]...],
                            anchor_cells:{unit_id:[x,y]}, sync_signature:String } }
      units: { unit_id: { role_id, committed_target_id, committed_cell:[x,y],
                          last_action_kind, last_cell:[x,y], last_round,
                          hold_until_round, planned_kind, planned_target_id, planned_cell:[x,y] } }
      round: int, schema_version: int
      （decision_log 最近 N 条放运行时环形缓冲 AiDecisionLog，不进快照以免快照膨胀）

- 写入入口（唯一）：AiSquadCoordinator.sync_plan（角色/黑板/签名）、AiCommitmentTracker.observe(decision)（提交成功后记录承诺/历史）、AiTacticalState.prune/clear（单位离场/死亡/章节重试）；其它模块只读。
- 缓存分离：AiDriver 的 danger_map/path_field/intent cache 仍是派生缓存（按回合+阵营键），不进存档；重建结果必须与存档一致。
- 生命周期：
  - 新战斗/章节重试：空状态，首次 sync 生成默认 squad/roles（确定性）。
  - 回合/波次变化：sync_signature 失效（round、阵营存活单位集、存活 fragile_high_value 集、危急状态变化）时重算 directive/roles/黑板；承诺不清空，除非目标/锚点失效。
  - 单位死亡/撤离/回收（discard_unit / remove）：prune 对应 unit_id、focus/protect/anchor 引用；下次 sync 重分配角色（同兵种换角色由此自然发生）。
  - 悔棋/回滚：BattleTransaction 快照含 ai_state，restore 恢复承诺/角色/黑板；不允许残留「回滚后还记着旧目标」。
  - 读档/失败重试：BattleSnapshot.capture 写 ai_state；apply 恢复；旧存档缺字段视为空状态（向后兼容，无崩溃、不报错）。
  - STATE_OWNERS.md 新增一行：AiTacticalState / 所有者 BattleScenario.ai_state / 写入口 sync_plan、observe、prune/restore / 不变量（确定性、可序列化、与单位集同步、读档/回滚一致）/ 守卫套件。

### 1.5 性能与确定性设计约束

- 协调器每次 sync 只做：O(单位数 × 角色槽数) 确定性分配（单位少，直接贪心/枚举；禁止随机、哈希未排序遍历）；缓存以 sync_signature 失效；先测量再钉守卫上限。
- 单位决策复用一次 BFS + 有界候选（TacticalPosition 现有 MAX_EVAL=320）；新增考虑项为纯算术，不增加 preview_volley 调用量级（先射程粗筛，再精确预判）。
- 不新增搜索/模拟；承诺与角色分配为常量/线性复杂度。
- 所有字典遍历排序：单位按 unit_id、角色按 roles.json 固定顺序（slot_priority/id）、目标按确定性排序（HP/距离/id）。
- 保留并扩展 test_ai_eval_perf.gd：evaluate/decide 预算 + coordinator sync + preview_inputs 同源预算；先测基线再定上限。

---

## 2. 分期落地步骤（按提交批次执行）

> 原则：每阶段先写会失败的守卫/测试（红）→ 实现 → 读回/单测（绿）→ 相关套件 → 全量门禁；行为有意变化时在独立提交重签 volume_digest / volume_fingerprints 并更新文档。每阶段结束都能独立回滚（git revert 该阶段提交）。

### 阶段 P0 — 基线测量与护栏（不改任何生产行为）

**目标**：在改 AI 前先量出现状，给后续每阶段做对比；锁死红线。

步骤：
1. 基线复核：运行全量并行套件、vol5 digest（compare 当前基线）、卷指纹、内容校验；记录当前数值到实施记录。
2. 新增 **AI 行为体检工具**（建议放 game/tools/ai_audit/ai_behavior_report.gd 或测试辅助脚本，纯离线只读、不改战斗）：
   - 在真实关卡（fairy_village_01、winter_palace_01，固定 seed）自动跑若干回合，统计：
     - 无效往返：同一敌人连续回合移动 A→B→A 次数、N 回合内重复到访格比例；
     - 空过率：AI 以 END_TURN 且未开火/未放技能/未监视/未移动（且 reason 无合理解释）的次数；
     - 行为区分度：不同兵种的移动距离 / 交火距离 / 掩体使用 / 监视 / 技能使用分布；
     - 保护/高价值指标（P3 起）：高价值目标存活回合、被近战贴脸次数、护卫单位与之距离/遮挡比例；
     - 决策确定性哈希（同 seed 两次一致）。
   - 输出报告到临时/文档，不写入基线夹具。
3. 护栏清单确认：记录现有 AI 相关套件全名单（test_tactical_ai / test_ai_style / test_ai_squad / test_ai_squad_intent / test_ai_brain / test_ai_danger / test_ai_overwatch / test_ai_path_field / test_ai_fairy_door_gradient / test_ai_door_exit / test_ai_breach / test_ai_eval_perf / test_ai_far_route_no_loop / test_vol5_psychic_ai / test_ai_ghost_commissar / test_battle_ai_3v3 等），以及 STATE_OWNERS、ARCH_GUARD、FRESH_GUARD、digest、20 局存档对拍入口。

**退出标准**：体检报告完成并归档（可复跑）；未改生产代码，现有全量基线完整记录；确认改造前指标。

### 阶段 P1 — 数据层与持久状态骨架（新模块未接线，行为不变）

**目标**：建立角色/指令/考量数据和 AI 状态所有权，为后续替换铺好唯一数据面。

步骤：
1. 新增 data/ai/roles.json、data/ai/directives.json（初始 6 角色 + 7 指令骨架；先含 schema 与基础规则，P3 调参）；校验 schema_version。
2. 新增 AiRoleRegistry、AiDirectiveRegistry（core/ai，纯加载/校验/查询；错误 push_error + validate() 返回错误列表；禁止静默失败）。
3. 扩展 ContentValidator / content_migration / volume_scope：
   - 校验 roles/directives 引用存在、权重数值范围、单位 tactical 块字段合法；
   - 旧单位缺 tactical 块时在 P1 不强制报错（迁移期），给出统一默认回退；P3/P5 迁移完成后改为必须/由迁移工具保证全覆盖；
   - 单位/关卡条目 squad_directive 合法性校验。
4. 新增 AiTacticalState（含 to_dict/from_dict/schema_version、确定性 prune、签名生成函数）；接入：
   - BattleScenario 增加 ai_state 实例/访问器；spawn_unit/discard_unit 维护；
   - BattleSnapshot.capture/apply 增加 ai_state 字段（旧快照缺字段=空状态）；
   - BattleTransaction.capture/restore 增加 ai_state；
   - STATE_OWNERS.md 登记所有权/写入口/不变量/守卫；
   - 明确不改变现有 AI 行为（新状态初始为空，不参与现有决策）。
5. 测试（红→绿）：
   - test_ai_tactics_data.gd：roles/directives 可加载、validate=0 错误；非法数据用例（未知角色/坏数值/坏指令引用）被拒且报错；
   - test_ai_tactical_state.gd：确定性、prune、to_dict/from_dict 幂等；BattleSnapshot apply 旧/新格式；BattleTransaction capture/restore；真场景读档/悔棋不崩；相同 seed 两次状态一致；
   - 现有全部 AI/存档/对拍套件保持绿，digest 不变（此阶段不改决策）。
6. 接入数据解析：BattleScenario 在装配时读单位 tactical 块（entry 覆盖 > unit > profile > 默认）并保存只读查询 tactical_of(unit_id)；测试解析优先级。

**退出标准**：新数据可加载校验；状态进快照/回滚/存档且旧格式兼容；无行为变化；全量套件与 digest 绿。

### 阶段 P2 — 反乱逛 / 反空窗 / 寻路统一（最直接的玩家体感修复）

**目标**：先把「原地乱逛 / 技能 CD 发愣 / 寻路连通与近战特例」三个暂缓/抱怨根因修掉，为角色/协同打好动作接口。本阶段不引入角色槽位。

#### P2.1 寻路与武器选择统一（先做，独立可回滚）
1. **AI 寻路统一查询**：
   - 新建/收口 AiPathQuery（或统一通过 BattlePathfinder 的显式 helper）：AI 所有 find_path / find_path_through_doors / door_route / 站位可达性 / 包抄候选，统一传 pass_side = actor.side；门规则与玩家同一实现，禁止 AI 走默认 blocked-by-allies 的旧口径。
   - 清理 AiPathField 与 TacticalPosition / TacticalAi 中各自拼装 pathfinder 的调用，全部走同一入口；补守卫：1 格宽走廊友军挡路、门关闭、多单位同道、远处路线场景。
2. **近战/副武器选择数据化**：
   - 删除 AiDriver 中「ai_style == melee 就用近战副武器」的特例 if；改为动作候选里对主/副武器的期望收益评估（近战倾向/技能需求/射程带/武器伤害由 preview_volley 统一计算；战术数据可给武器偏好权重）。
   - 回归：政委（主 heavysmg 副 longsword）、指挥官（主 heavysmg 副 longsword）、薇斯纳 Alter（lasergun/sword）等既有行为保持/更合理；真实地图 + 单测。
3. 测试：test_ai_path_allies.gd（新增，真实地图 AI 路径走友军格、不绕圈）、test_ai_weapon_choice.gd（数据驱动近战选择，旧特例删掉后仍选对）；现有 test_ai_far_route_no_loop、test_ai_breach、test_ai_fairy_door_gradient、test_ai_door_exit 保持绿；重签指纹/digest（行为有变化）。

#### P2.2 统一动作候选 + 不空窗兜底
1. 新增 AiActionCandidate（kind/target/cell/path/score/cost/ap/reason/breakdown），新增 AiActionPlanner：
   - 候选提供者（全部统一打分，不再「技能先返回就结束」）：
     - 攻击 / 连击 / 主副武器评估；
     - 技能（复用 AiSkillPicker 的目标/区域/施放判定，迁移为候选提供者；AI 技能动作构造仍走 AiSkillActions）；
     - 移动（候选站位，复用 TacticalPosition.gather/evaluate 的候选与评分）；
     - 监视（远程武器条件与现有 _submit_overwatch 同源）、蹲伏/防守（复用 CrouchAction，若目前非战斗可用则加显式条件与日志）、换弹、治疗、开门；
     - 若所有候选不可行：END_TURN，但必须带结构化 reason（不得静默「无理由空过」）。
   - 评分组合：期望收益（preview_volley/技能预判）+ 站位价值（沿用/参数化当前目标函数）+ 兜底价值（监视覆盖/蹲伏减伤/准备下回合/前进接敌）- 风险/路程；权重在 weights.json / profile，保持数据驱动。
   - 仍遵守「一次 submit_one 只提交一个 BattleAction」：需要移动+攻击/技能时，候选先选移动，并在 AiTacticalState 写 planned 意图（目标/技能/落点），下一次 submit_one 保持同一计划（除非失效/风险明显变化），避免两 AP 各自贪心导致走一半改主意。
2. 守卫（先红后绿）：
   - test_ai_no_idle.gd：真实/构造场景——敌人所有技能在 CD、射程内无目标、无法有效攻击时，必须选择有意义兜底（监视/蹲伏/换弹/移动接敌/占点/准备）而非原地 END_TURN；END_TURN 仅当穷尽且 reason 记录；全部候选来自统一评分（日志断言）。
   - test_ai_macro_action.gd：移动+攻击/技能两 AP 规划保持同一目标；候选分数排序符合预期；旧优先级链（技能一票优先）被替换的对照用例。
   - 现有技能相关套件（test_vol5_fire_support_zones、test_ai_overwatch、test_ai_style 等）按新行为更新；更新 test_ai_eval_perf 并加 AiActionPlanner 预算。
3. 现有测试更新与迁移：AiBrain.decide 保持签名作为门面（调用 AiActionPlanner），外部调用面不变；AiSkillPicker 保留必要 helper 或逐步收编（最终删除前置一票函数）；不保留旧优先级分支。

#### P2.3 承诺与滞后（反抖动）
1. 在 AiTacticalState 实现/接入承诺字段与 AiCommitmentTracker：
   - 目标承诺：当前已打/锁定的目标在下一回合仍有效且分数差距未超过切换阈值（hysteresis bonus/switch threshold 进 weights.json）时保持；目标死亡/不可达/无 LoS/严重新威胁则释放。
   - 站位/锚点承诺：上回合选定的站位锚点（含防守/准备位）在未被打破前给当前选择加分，避免 A→B→A。
   - 计划承诺：P2.2 的 planned action 由承诺层跨 AP 保持。
   - 回合/撤场清理：死亡/离场/回收 prune；读档/悔棋/快照恢复一致。
2. 守卫：
   - test_ai_commitment.gd：构造两个近似等分站位/目标，旧逻辑交替（红），新逻辑 N 回合保持（绿）；阈值边界（新选项明显更好时切换）；目标死亡释放；TTL；悔棋/读档后承诺一致；同 seed 两次决策哈希一致。
   - 真实地图体检对比：P0 工具的「无效往返/空过率」指标在 fairy_village_01 / winter_palace_01 上显著改善（记录数字，不设虚假精确阈值，但要求不退化）。
3. 文档与提交：REGRESSIONS 记录修复（对应暂缓 bug (2)(3)）、AI 决策日志初步；新行为重签指纹与 vol5 digest；全量套件绿。

**退出标准**：技能 CD 不再原地空过；远距离/掩体路径不再因友军/特例折返；近似等分不再来回横跳；真实地图体检指标改善；存档/悔棋/对拍/性能全绿。

**P2 实施结果（2026-12-31，已完成；主线程单跑，无子代理）**：
- P2.1：新增 `AiPathQuery`、`AiWeaponChoice`（数据化主/副武器 + `melee_bias`/`melee_bias_bonus`），`TacticalPosition` 同阵营可穿不可停留，删除 `charge_pull >= 0.65` 特例；守卫 `test_ai_path_allies` 14/0、`test_ai_weapon_choice` 14/0，既有 AI 路径/门/远路套件全绿。
- P2.2：新增 `AiActionCandidate`、`AiActionPlanner`，技能/攻击/移动/开门/换弹/监视/逃跑/接敌/蹲伏统一打分排序；硬边界（BOSS cycle、0 AP COMBO、权威时代 move-only、scripted_idle）保持；0 AP 技能（精确瞄准）保留；`CROUCH` 由核心层构造 `CrouchAction`；`test_ai_no_idle` 10/0、`test_ai_macro_action` 12/0；更新 `test_enemy_skills` 19/0、`test_anisya_maxim_ui_click` 39/0（真实时间等待冷却落盘）。
- P2.3：`AiTacticalState.commitments` 三槽 + 兼容读档/prune/确定性序列化；`AiCommitmentTracker` 纯逻辑；目标/站位/计划承诺接入评分与提交后记录；`[AI]` 决策日志初步；`test_ai_commitment` 35/0。
- P0 体检（seed 20261206，fairy_village_01/winter_palace_01，reproducible=true）：fairy consecutive_backtracks 1→0、revisit_ratio 0.006→0.000、decisions 192→105；winter consecutive_backtracks 10→2、revisit_ratio 0.045→0.026、end_turns_with_ap 3→1（剩余 1 为既有权威时代 move-only 硬边界）、attacks 0→18、skills 32→52；详见 [P2 修改思路与结果](../AI升级执行文档/P2_反乱逛反空窗寻路统一与承诺_修改思路.md)。
- 基线重签：volume_fingerprints / volume_digest / battle_flow_10 在验证后重签；全量 346 套件 / 11769 断言 / 0 失败，ARCH/FRESH/COMMIT=PASS，SMOKE_EXIT=0。

### 阶段 P2.5 — 自动分片/智能并行测试调度器 + 实时测试看板（用户 2026-12-31 追加，测试基础设施）

**目标**：在进入 P3 前升级测试门禁基础设施：用 Node 调度器作为唯一实现（run_all_tests.ps1 改为薄包装并保留原参数/输出契约/守卫/smoke），按系统当前负载自动确定并发数、自动识别支持 GMAT_SHARD 的套件并按历史/配置决定分片数（LPT 长尾优先），同时提供本地 HTTP+SSE 实时看板（项目一致暗色金/霜蓝中文风格 → 实时进度/ETA/负载/worker/守卫/套件表/失败日志/历史运行）。不改游戏逻辑、内容、资产、测试断言与基线；不改其它测试脚本的分片实现。

**实施步骤**（详见 [P2.5_智能并行测试调度器与实时看板_修改思路.md](../AI升级执行文档/P2.5_智能并行测试调度器与实时看板_修改思路.md)）：
1. 新增 game/tools/test_scheduler_lib.mjs（纯函数：发现/过滤/分片决策/LPT 计划/CPU+内存自适应/日志解析/分片聚合/摘要格式化）与 test_scheduler_config.json（workers 阈值、watchdog/heavy_budgets、slow_first/fallback、sharding、server、godot 路径）。
2. 新增 game/tools/test_scheduler.mjs：调度循环、单实例锁、子进程与 watchdog、实时 SSE/HTTP 服务、历史运行本地持久化、守卫/smoke 与输出契约。
3. 新增 test_dashboard.html/css/js：中文、暗色玻璃+金/霜蓝强调、项目字体、进度/ETA/负载曲线/worker/守卫/套件表/详情日志抽屉/历史运行回看；无第三方依赖/CDN。
4. run_all_tests.ps1 改为薄包装调用调度器（保留 -Concurrency/-Filter、原契约输出与退出码）。
5. 新增 game/tools/tests/test_test_scheduler.mjs 自测；单套件包装回归；带 UI 端点与截图视觉验收（并做 design_review）；全量套件通过新调度器复跑绿。

**退出标准**：Node 自测全过；run_all_tests.ps1 薄包装单套件与全量均输出旧契约且全量 339/11673/0、ARCH/FRESH/COMMIT/SMOKE 全过；实时看板可访问且视觉/交互验收通过；自动分片与自适应并发日志可追溯；只改 game/tools 与文档、仓库无运行产物、不改游戏/测试/基线。

**增补 P2.5.1（用户 2026-12-31 追加，已实施）**：系统负载栏 CPU 占用上限滑块（50–100%，步进 5，默认 100 不限制）；超限只停发新任务、运行中测试不中断、滞回 5 个百分点并逐步恢复并发；看板拖动实时 POST /api/cpu-cap 生效并持久化本地 settings.json，支持 --cpu-cap / 薄包装 -CpuCap 覆盖；历史运行记录当时上限并只读回看。实测 80% 上限全量 339/11673/0 WALL 105.7s（CPU 最高 68.4%，未触发超限）；100% 默认全量 339/11673/0 WALL 107.7s。详见 [P2.5.1_CPU占用上限滑块_修改思路.md](../AI升级执行文档/P2.5.1_CPU占用上限滑块_修改思路.md)。

**增补 P2.5.2（用户 2026-12-31 追加，已实施）**：桌面快捷方式「测试调度台」（C:\Users\DELL\Desktop\测试调度台.lnk）指向 game/tools/open_test_dashboard.cmd，双击通过 node tools/test_scheduler.mjs --open 运行默认全量测试并自动打开实时看板；调度器 --open 默认关闭，门禁/包装路径不变；不新增游戏素材。详见 [P2.5.2_桌面快捷方式_修改思路.md](../AI升级执行文档/P2.5.2_桌面快捷方式_修改思路.md)。

**增补 P2.5.4（用户 2026-12-31 追加，已实施）**：测试调度器新增实时异常警报（致命脚本/解析错误立即终止并告警，慢/输出静默分级预警，到硬预算才终止；警报走 SSE、Dashboard 横幅与列表、历史与本地 alerts.jsonl/last_alert.json、浏览器通知）；Dashboard 看板与快捷方式自动发现并挂接已有运行（active_run.json + /api/instance），无活动运行时隐藏启动默认全量；无黑框 VBS 启动 + PowerShell 托盘常驻（菜单打开看板/重新运行/退出，气泡与提示音），--keep-alive 支持后端在测试完成后继续供查看。桌面快捷方式改为 wscript.exe 运行 open_test_dashboard.vbs；旧 cmd 保留调试。调度器自测 96/0，致命错误实测 1.6s 内终止，截图 [P2.5.4 异常警报截图](../AI升级执行文档/P2.5.4_测试调度台异常警报截图.png)。详见 [P2.5.4 修改思路与结果](<../../AI升级执行文档/P2.5.4_测试调度台异常即时警报与托盘后台_修改思路.md>)。

**增补 P2.5.5（用户 2026-12-31 追加，已实施）**：修复桌面一键启动链路与托盘（VBS 原编码导致 WSH 报错 → 改 ASCII+CRLF + 真实入口测试；.cmd 转调 VBS；托盘单实例互斥、挂接已有测试/空闲后端时仍创建托盘并常驻；看板同款星形徽记作为托盘图标与网页 favicon；托盘右键菜单：打开测试看板、开始测试、重新运行全部测试、退出后台；启动气泡提示 Windows 11 ^ 隐藏图标区）。工具打开改为 `--idle` 空闲看板，不再自动跑一次测试；Dashboard 顶部新增“开始测试/重新运行”按钮（POST /api/start），测试运行中按钮禁用；已有 active_run 时自动挂接原看板（测试运行中再次打开也能打开）；finished 状态点击重新运行会在同端口交接新调度器；keep-alive 结束释放锁；空闲/运行发现文件 idle_run.json/active_run.json 分离。详见 [P2.5.5_测试调度台一键启动修复与手动开始测试_修改思路.md](../AI升级执行文档/P2.5.5_测试调度台一键启动修复与手动开始测试_修改思路.md)。

**增补 P2.5.3（调研后按用户指示放弃，准确性优先）**：>50s 套件中 save_random_parity 已有 4 片分片，唯一未分片的是单进程顺序全流程 test_vol5_full_click_flow（约 105s）。尝试章节检查点 3 片分片时，恢复后的战斗轨迹与原流程分叉（回合/可达格/评分不一致），说明现有 retry 快照无法保证中段无损续玩；为不因速度牺牲测试准确性，**不合并任何分片或测试改动**，vol5 全流程保持原始 8 项断言单进程；全量仍为 339 套件 / 11673 断言 / 0 失败。详见 [P2.5.3_50s以上套件分片_修改思路.md](../AI升级执行文档/P2.5.3_50s以上套件分片_修改思路.md)。

### 阶段 P3 — 小队协调器 + 角色分配 + 协同原语（四维核心落地）

**目标**：让每个兵种按数据扮演定位、跨队换角色、同队协同，并退役旧风格模块/旧小队意图，成为唯一 AI 数据面。

#### P3.1 角色/指令/原语数据与注册表完成
1. 完成 roles.json（6 角色）与 directives.json（7 指令 + 条件规则）；按需要扩展 weights.json/profiles（通用参数，不写单位特例）。
2. 把全部现存敌兵迁移到 tactical 数据块（初始迁移映射表，P3 提交时按实际数值调参）：

| 敌人（示例） | tactical_tags / 角色适配 | 行为重点 | 协同定位 |
|---|---|---|---|
| 线列军 fatui_line_infantry | ranged；fire_support 高、anchor 中 | 中距射界/掩体/监视/集中火力 | 火力支援/锚点 |
| 游击兵 fatui_guerrilla | ranged；flanker 中高、fire_support 中 | 侧翼/瞄准射击 | 侧翼/火力 |
| 7th 近卫纵火狂 / 队长 | ranged；fire_support / anchor 中；纵火狂 threat_priority 中高 | 区域封锁、掩体架枪 | 火力/控场 |
| 生化兵 fatui_biochemicals | ranged；fire_support | 保留滤毒/毒气逻辑 | 火力 |
| 暴风雪炮兵 fatui_blizzard_artillery | ranged+artillery+fragile_high_value；artillery=1.0 | 远射程带/自保/被贴脸脱离；队友触发护卫需求 | 高价值后排，被 protector 护卫 |
| 指挥官 fatui_commander | 近战/远程双武器；vanguard 高、支持型 | 指挥光环/军法/近战三连；由武器/技能候选数据选择 | 先锋/核心 |
| 政委 fatui_commissar | melee 数据化（不再靠 ai_style if）；vanguard 高 | 冲锋/近战副武器评估 | 先锋 |
| 幽灵 fatui_ghost | ranged+ghost；flanker 高、self_preservation 高 | 显形逃跑/拉绳/侧翼/隐身机制保持 | 侧翼/游击 |
| 训犬师 fatui_houndtrainer | ranged；fire_support | 召唤/管理哈士奇 | 火力/支援 |
| 哈士奇 fatui_husky | melee；vanguard | 冲锋/咬击 | 先锋 |
| 气象兵 fatui_meteorology | ranged+support；fire_support | 信息/火力支援技能 CD 管理 | 支援/火力 |
| 异变者 fatui_mutant | ranged；vanguard/self_preservation 视阈值 | 龟裂皮肤/弹簧火箭 | 前线/自保 |
| 灵能兵 / 元帅 fatui_psychics / marshal | ranged+control/leader；fire_support/vanguard；元帅威权时代保持 | 控制/多目标/额外回合；威权时代只移动限制保留 | 核心/指挥 |
| 塔卫 fatui_towerguard | ranged+melee；anchor/vanguard；anchor_affinity 高、flank_affinity 高按数据 | 站桩固守/绕侧/防御被动 | 锚点/侧翼 |
| 薇斯纳 Alter | BOSS；action_cycle 固定循环保留，不由通用 AI 改写出手；tactical 只影响非循环走位/护卫接口 | 阶段/循环/暴风/传送等保持 | BOSS |
| 训练假人/靶子等 | 无武器/脚本待机；不参与角色分配（无有效行动/scripted_idle） | 保持原行为 | — |

注：以上是迁移目标示例，不是代码特例；全部通过 tactical 数据 + 通用原语实现。P3 迁移提交中同时删除旧 ai_style 字段/6 风格模块/旧 AiSquadIntent/旧 squad_intent_enabled，并用数据/测试覆盖。

#### P3.2 AiSquadCoordinator（小队指令 + 角色槽位 + 共享黑板）
1. sync_plan(scenario, session, side) -> SquadPlan（或写 AiTacticalState 并返回只读副本；preview 与执行共用同一入口/同一状态）：
   - 收集 squad 存活单位与上下文（人数对比、残血、可见敌人、fragile_high_value 存活集、波次、任务标签）。
   - 选择 Directive（directives.json 条件表，确定性排序/优先级；支持关卡/单位 squad_directive 固定覆盖）。
   - 计算角色槽位需求（directive.slot_demands + 存活高价值/编制修正，如缺前排/有 fragile_high_value → protector/frontline 需求增加）。
   - 确定性分配角色：单位 role_fit × 槽位需求 + 上下文修正；角色按固定顺序；同分按 unit_id；记录每个单位 role、槽位剩余/兼任规则、角色切换原因。
   - 生成共享黑板：集火目标（沿用/升级集火规则：可击杀优先/有效血量/威胁权重，确定性平局）、保护目标（fragile_high_value 存活者）、侧翼路线（flanker 候选）、锚点/关键格、警戒/监视分配、集合点。
   - 写入 AiTacticalState.squads[side]（确定性缓存，sync_signature 变化时重算；若仅预览且状态未变化则只读同一缓存）。
2. 角色/换角色/保护语义：
   - 同一兵种在不同编队因槽位需求/上下文获得不同 role（维度 2）；单位死亡/高价值目标死亡/波次变化时自动重分配。
   - BOSS 固定循环单位仍可被分配角色但 action_cycle 仍优先走固定技能（除非技能不可用回落自由 AI）；保护/走位可由协调器提供上下文，不改固定循环游标规则。
3. 测试（红→绿）：
   - test_ai_role_assignment.gd：两种/三种编队下同一单位角色不同；确定性平局；高价值目标存在/死亡后的 protector/escort 槽位与角色切换；所有现有敌兵 tactical 数据 validate 通过；
   - test_ai_squad_directives.gd：PUSH/HOLD/FOCUS/FLANK/ESCORT/RETREAT 条件触发与覆盖优先级；BOSS_PHASE 不覆盖 action_cycle；
   - test_ai_coordination.gd：集火目标一致；保护脆弱炮手（队友前侧/附近遮挡/监视/优先威胁源，炮手自保拉开）；侧翼分配与路线；交叉火力/掩体共享/不挡友军路线；真实关卡多回合观察。

#### P3.3 统一评分接入角色/协同原语（战术原语库）
1. AiTacticalConsiderations 实现通用原语（纯函数，只用只读上下文；全部进评分与解释）：
   - Kite/SelfPreserve：残血/被贴脸/暴露 → 后撤/掩体/射程边缘；artillery/fragile 高权重；与保护者配合。
   - Charge/MeleeReach：冲锋/贴脸；vanguard/近战武器。
   - Flank：绕侧路线/侧翼角/背射/优先脆弱目标；flanker 与 flank 指令。
   - Anchor：原地/关键格/掩护固守/少移动；anchor 角色与 HOLD 指令。
   - Screen/Protect：高价值目标存活时，protector 站位在威胁与 HVT 之间/侧前/可反击；优先攻击威胁 HVT 的敌人；HVT 存活/死亡即时改变评分。
   - FocusFire：命中 squad 集火目标加分（替换旧 AiSquadPlanner.target_bonus 逻辑，集中一处）。
   - Deny/Overwatch：监视覆盖/封锁入口/保护 HVT 路径。
   - CoverShare/Crossfire：不占队友掩体/不挡队友路线，交叉火力角度/相互掩护。
2. AiEvalContext 扩展：squad_plan、role_id、directive、commitment、protect_target_ids、flank_route、anchor_cell 等只读字段；TacticalPosition/AiActionPlanner 融合旧评分与角色/协同项；权重从 weights/profile/role/tactical 数据读取；全部计算记录 breakdown。
3. 承诺与角色协同：角色/锚点/目标承诺持久化，目标失效/角色重分配时清理；同队协同项（保护/集火/侧翼）随黑板与状态变化，确保真实协同不是巧合。
4. 测试：
   - test_ai_coordination 扩展真实场景（高价值炮兵+近卫；保护者在位 vs 杀死炮手后回收角色）；
   - test_ai_tactical_style.gd：不同 unit tactical 数据 → 可观测的行为差异（线列军守掩体/炮兵拉远/哈士奇冲锋/塔卫绕侧/纵火狂架枪）；
   - test_ai_eval_perf 更新（协调+新评分预算）；test_ai_far_route_no_loop 等回归；
   - 迁移旧 6 风格测试：test_ai_style 改为数据/角色行为断言或删除旧术语；test_ai_squad/test_ai_squad_intent 改为 test_ai_role_assignment/test_ai_squad_directives 等价覆盖（保留断言语义不降级）。
5. **迁移即退役提交（单独 commit）**：
   - 删除 styles/ 6 个模块与 AiStyleRegistry；删除 AiSquadIntent、AiSquadPlanner（如已吸收）；删除 weights.json 的 squad_intent_enabled 与 unit/entry 的 ai_style 字段；import/validator/test 全量清理；
   - 更新 data/units/*.json（全部敌人 tactical 块）、profiles、weights；重签指纹与 vol5 digest；全量套件、真实流程测试（test_vol5_full_click_flow 等）通过；
   - 保留 BOSS action_cycle 的既有测试（test_vol5_boss_cycle / cursor / wind_sword / end_staging 等）全绿。

**退出标准**：四维中的 (1)(2)(3) 在真实战斗可观察；旧风格/旧小队意图/旧字段完全退役；全量套件+digest+对拍+性能绿；体检指标（风格差异、保护/集火、往返率/空过率）明显改善。

**P3 执行结果（2026-12-31，已完成）**：P3-A 数据迁移+协调器/原语库骨架提交 11d4e9c3；P3-B/C 接入评分/决策、退役旧 styles/AiStyleRegistry/AiSquadIntent/AiSquadPlanner/ai_style/squad_intent_enabled 与旧测试，新增角色分配/指令/协同/集火语义/tactical 风格 5 个测试（共 66 项）；六角色/七指令/11 原语进入数据与评分，BOSS 固定循环与 scripted_idle 硬边界保持。重签 volume_fingerprints（6 卷）、volume_digest（15 局全变、story 不变，15 分片并行复核 PASS，WALL 60.1s）、battle_flow_10（71/0）；vol5 全流程直跑 97.5s 通过。最终全量 341 套件 / 11684 断言 / 0 失败 / WALL 103.8s，ARCH/FRESH/COMMIT/SMOKE 全绿；P0 体检指标未单独做前后对比（test_ai_behavior_metrics 在全量通过）。详见 [P3 修改思路与结果](<../../AI升级执行文档/P3_小队协调器与协同原语_修改思路.md>)。

### 阶段 P4 — 可读性与意图预告（让玩家真正感知到 AI 在做什么）

**目标**：把系统内部的角色/指令/协同/承诺变成玩家可读信息，提高四维「可感知」。

步骤：
1. 结构化决策解释：
   - 扩展 AiDecision：role_id、directive_id、reason_code、score_breakdown（主要得分项列表/字典）、commitment_kept、由 AiDecisionExplainer 生成人类可读文本（不破坏现有 label/reason 兼容；kind 枚举只追加，不改旧值顺序）。
   - 新增 AiDecisionLog（core/ai 环形缓冲，固定上限，不依赖 UI；记录 round/unit/role/directive/action/target/cell/score/breakdown/commitment；同时输出 [AI] 控制台日志或接入现有战报通道）。
2. 敌人意图预告扩展（只读 core/ai 数据，ui/battle 呈现）：
   - EnemyIntent 现有图标之外增加角色/指令/目标/是否保护 HVT/集火/即将移动格或路径的只读描述（与 AiDriver.preview_inputs 同一批输入 + 同一 SquadPlan/ActionPlanner 决策，保证公示=执行）；
   - 表现层（EnemyIntentPresenter / UnitView）：敌人头顶或悬停提示显示角色中文名（如「炮兵·被护卫」「护卫」「锚点」）、意图目标/区域标记；不遮挡/不引入新素材（复用现有字体/图标/颜色；若需要角色专属图标另立 game_material 审核单）。
   - 校验现有 UI 测试与布局；真实场景截图视觉验收（手测关键场景：炮手被护卫、集火目标、冲锋/绕侧等一眼可辨）。
3. 守卫：
   - test_ai_readability.gd：决策字段/日志内容、日志上限/确定性、EnemyIntent 描述与真实执行一致（同一批输入、preview 与 submit 角色/目标一致）；
   - UI 真实场景测试：角色/意图文本存在且随角色切换/目标死亡更新；无新反向依赖（core 不引用 ui）；
   - 现有 test_enemy_intent_icon / test_ui_* 保持绿，更新必要的 HUD 文案断言；
   - doc 更新手测清单与截图记录。

**退出标准**：玩家不看代码即可从头顶/提示/意图读出每个敌人的定位与下一步；日志可逐条解释；preview 与执行一致；无新增隐藏信息。

**P4 执行结果（2026-12-31，已完成；主线程单跑，无子代理）**：
- P4.1（4e69e1e6）：AiDecision 追加角色/指令/原因码/评分项/承诺保持字段；新增 AiDecisionExplainer 与 AiDecisionLog 环形缓冲（BattleScenario 唯一所有者，AiDriver 唯一写入），中文角色/指令/动作/原因与评分项集中解释，[AI] 日志同源；test_ai_readability 扩展至 55 项。
- P4.2（62be00e2）：AiDriver preview_decision 与 submit_one 共用决策构建（含武器选择与 BOSS 固定循环，预览无副作用）；EnemyIntent Preview 扩展角色/指令/目标/保护 HVT/集火/落点/路径/评分项/承诺；EnemyIntentPresenter 保持大回合开始快照并在玩家回合内不重算；UnitView 头顶短标签（无新美术）、EnemyIntentDetailPanel 悬停/查看选中详情、HUD AI 日志按钮与 AiDebugLogPanel 可开关调试面板；评分明细默认收起可展开，新 UI 文案无点号竖线；test_ai_intent_ui 29 项。
- P4.3（2f351840）：真实场景截图已实拍并视觉复核（[P4 详情截图](../AI升级执行文档/P4_意图预告_头顶标签与详情.png)、[P4 日志面板截图](../AI升级执行文档/P4_AI决策日志面板.png)），截图工具 game/tools/showcase/p4_intent_shot.gd；STATE_OWNERS 与手测清单更新。
- 终验：全量 348 套件 / 11853 断言 / 0 失败（WALL 170.2s），ARCH/FRESH/COMMIT=PASS，SMOKE_EXIT=0；P4 不改变 AI 执行行为，volume_fingerprints 不变、battle_flow_10 compare 71/0、volume_digest 并行 compare 15/15 PASS（64.0s），无需重签基线。详见 [P4 修改思路与结果](../AI升级执行文档/P4_可读性与意图预告_修改思路.md)。

**P4 欠账清零结果（2026-12-31，不开发 P5；主线程单跑，无子代理）**：
- 提交：测量与夹具 175d6424、P4 证据 39688163、文档与台账收口=本提交。
- 保护/HVT 指标：P0 真实 vol4 训练关补测（available=true、HVT=fatui_blizzard_artillery、hvt_present_decisions=282、ally_decisions_while_hvt=261、ally_near_hvt_ratio=0.061、ally_avg_distance_to_hvt=16.755）+ test_ai_protection_metrics 15/0；报告工具复用共享 helper，当前 fairy/winter 报告与 P2 改造后逐项一致。
- P3 前后对比：pre-P3 98c2c083 临时 worktree 对当前 HEAD 同 seed/同关实测并写入 P3 §7.6（冬宫连续回折 7→2、revisit 0.054→0.026、end_turns_with_ap 2→1、attacks 0→18、技能 25→52；口径限制如实记录）。
- P4 证据：多编队真实场景 test_ai_p4_evidence 38/0（炮兵被护卫/护卫/多角色/详情/评分折叠/目标死亡口径/角色切换/preview 对 submit_one 直接对拍）+ 多编队实拍 [P4_多编队_炮兵被护卫与护卫.png](../AI升级执行文档/P4_多编队_炮兵被护卫与护卫.png)。
- 终验：全量 350 套件 / 11907 断言 / 0 失败（WALL 158.1s），ARCH/FRESH/COMMIT=PASS，SMOKE_EXIT=0；调度器自测 122/0；文档完整性 39/0；基线不变（flow compare 71/0、volume_fingerprints 通过）。详见 [P4前欠账清零_修改思路.md](../AI升级执行文档/P4前欠账清零_修改思路.md)。
### 阶段 P5 — 新敌人零特例接入流程固化 + 收尾验收

**目标**：把维度 (4) 变成可复制流程与机械守卫，完成迁移收尾与全量验收。

步骤：
1. **新敌人接入模板与流程文档**：
   - doc/系统设计/新敌人AI接入指南.md（模板：复制单位 JSON → 填 tactical 块/role_fit/behaviors + 既有武器/技能；按需选/改 ai_profile；校验/测试命令）；
   - tests/fixtures/ai_new_enemy_probe.json + test_ai_new_enemy_onboarding.gd：
     - 仅用既有武器/技能 + 新 tactical 数据，不新增任何生产 GDScript；
     - 断言 ContentValidator 接受、协调器自动分配角色、在真实场景能执行相应定位行为（例如标签+role_fit 自动当 protector/artillery/flanker）；
     - 若与既有单位组成编队，能与既有单位协同（保护/集火/侧翼）；
     - 反向守卫：人为写入非法角色引用/权重时校验报错（不静默）。
2. **机械守卫（ARCH_GUARD / architecture test）**：
   - 禁止 scripts/core/ai 出现按单位 config_id / unit_id / 单位名的分支字面量（例如 fatui_blizzard_artillery、Vesna_alter 等）；行为差异只能来自数据/角色/原语；BOSS 固定 cycle 与已登记特殊机制以数据/模块声明方式保留（不新增 if）。
   - 禁止重新引入按单位写死的风格模块/旧的 ai_style 字段；校验所有 unit tactical 块存在/合法；新数据文件进入内容校验与共享归属。
   - 运行 node tools/tests/test_architecture.mjs（ARCH_GUARD）确认新规则先红后绿（造违规→红→删违规→绿）。
3. **全量迁移清理与收尾**：
   - 删除旧 ai_style / AiStyleRegistry / AiSquadIntent / squad_intent_enabled 残留与旧测试/文档引用；更新 volume_scope/content_registry 如涉及新数据分类；
   - 更新 doc/20261130_2251/STATE_OWNERS.md、DECISIONS.md、REGRESSIONS.md、CHANGELOG.md、AI_V2_MEASUREMENTS（旧指标基线保留，新增本次指标）、doc/关卡说明/复仇者们/手测清单.md；
   - 重新生成/重签 volume_fingerprints.json、volume_digest.json（vol5 及受影响卷）；sync_editor_roster / build_map_editor / 新鲜度检查（如地图/单位数据影响）；
   - 运行完整门禁：全量并行套件、ARCH_GUARD/FRESH_GUARD/COMMIT_GUARD、SMOKE_EXIT、vol5 digest 3 seeds、20 局存档对拍、test_ai_eval_perf、test_doc_integrity、check_volumes（content + shared 涉及代码时）；
   - 用 P0 体检工具复跑并对比：无效往返/空过率下降、角色/协同指标出现、确定性与性能达标；整理真实截图/手测证据。

**退出标准（最终验收）**：
- 四维均有机械断言 + 真实战斗/手测证据（见 §3 四维验收映射）；
- 新敌人 onboarding 只需数据改动（fixture 测试证明）；
- 全文档/门禁全绿；旧体系完全退役，单一 AI 数据面+状态所有者清晰。

**P5 执行结果（2026-12-31，已完成；主线程单跑，无子代理）**：
- 提交：P5.1 2ead2f7b（接入指南 + 探针夹具 + onboarding 测试 29/0 + ContentValidator 敌方 tactical 强制 + ContentRegistry 仅测试注入钩子）、P5.2 fc2664bc（ARCH_GUARD AI 专属守卫 19→25 项，零豁免，先红后绿实测）、P5.3 本提交（样例截图 + 完整终验 + 文档与台账）。
- 新敌人接入指南：[新敌人AI接入指南.md](新敌人AI接入指南.md)；探针：tests/fixtures/ai_new_enemy_probe.json + tests/test_ai_new_enemy_onboarding.gd（新敌人 ai_probe_warden 仅数据：复用既有武器/技能/美术，tactical 仅数据；真实 BattleScene 自动分配 protector、保护既有炮兵、真实回合提交合法动作；非法角色/behavior/缺 tactical/缺 volume 均报错）。
- 机械守卫：scripts/core/ai 零单位字面量/数字 unit_id 分支；scripts/data 零旧 AI 面；敌方 tactical 必须存在且合法；合成自检 + 临时违规探针 FAIL→删除 PASS；历史文档按用户确认保留原貌。
- 样例截图：[P5_新敌人接入样例.png](../AI升级执行文档/P5_新敌人接入样例.png)（真实场景新敌人「护卫」与既有炮兵「炮兵 被护卫」、详情/评分展开，已视觉复核）。
- 终验：全量 351 套件 / 11936 断言 / 0 失败（WALL 149.1s），ARCH_GUARD（25/0）/ FRESH_GUARD / COMMIT_GUARD=PASS，SMOKE_EXIT=0；调度器自测 122/0；文档完整性 39/0；P0 体检复跑与 P2 改造后 / vol4 报告逐项一致；battle_flow_10 compare 71/0；volume_digest 并行 15/15 PASS（55.3s）；volume_fingerprints 通过；无生产 AI 行为/数值/内容改动，基线不重签。详见 [P5 修改思路与结果](../AI升级执行文档/P5_新敌人零特例接入与收尾_修改思路.md)。

---

## 3. 四维验收映射（每阶段如何证明）

| 维度 | 关键守卫/测试 | 真实场景/手测证据 |
|---|---|---|
| (1) 风格可辨 | test_ai_tactical_style（多兵种行为差异）、test_ai_weapon_choice、新角色/原语单测；旧 test_ai_style 等价替换 | 真实地图观察/截图：线列军守掩体、炮兵拉远、哈士奇冲锋、塔卫绕侧/固守、纵火狂架枪；玩家看角色提示能说出定位 |
| (2) 跨队换角色 | test_ai_role_assignment（同单位不同编队分配不同角色；高价值目标出现/死亡后槽位重分配）；确定性/无随机平局 | 同一兵种分别放入两组编队（有/无脆弱炮手、缺/不缺前排）实测角色/站位/行为随编队变化 |
| (3) 小队协同 | test_ai_coordination（集火/保护炮手/侧翼/掩体/监视/不挡路）、test_ai_squad_directives、test_ai_commitment（防乱逛） | 真实战斗观察保护者顶在炮手前/侧、集火、交叉火力、绕侧；体检工具指标改善 |
| (4) 新敌人零特例 | test_ai_new_enemy_onboarding（29/0，仅数据夹具 + 真实场景 + 反向非法数据）；ContentValidator 敌方 tactical 强制（test_content_pipeline 19/0）；ARCH_GUARD 零豁免（25/0，含合成自检与临时违规先红后绿）；旧风格模块已删除（scripts/data 零旧面） | 按 [新敌人AI接入指南](新敌人AI接入指南.md) 只加 JSON 即可上阵；样例实拍 [P5_新敌人接入样例.png](../AI升级执行文档/P5_新敌人接入样例.png)；review diff 无生产脚本特例改动 |

---

## 4. 测试矩阵与既有测试处理

新增套件（建议文件名与断言重点）：
- test_ai_tactics_data.gd：roles/directives schema、validate、单位 tactical 解析优先级、非法数据拒绝并报错。
- test_ai_tactical_state.gd：状态所有权/序列化/剪枝；BattleSnapshot 旧/新格式；BattleTransaction 悔棋恢复；确定性。
- test_ai_commitment.gd：近似分不来回横跳、阈值切换、TTL、目标失效释放、读档/悔棋保持。
- test_ai_no_idle.gd：技能全 CD/无射界/无好站位时必选有意义兜底；END_TURN 必须穷尽并记录原因；不得静默空过。
- test_ai_macro_action.gd：统一候选评分、移动+攻击/技能计划跨 AP 保持、旧优先级链不再一票决定。
- test_ai_path_allies.gd：AI 路径通过友军格、不绕圈；走廊/门/多单位真实地图。
- test_ai_weapon_choice.gd：主/副/近战武器按候选评分数据驱动选择（含政委/指挥官/薇斯纳等回归）。
- test_ai_role_assignment.gd：角色槽位/同一兵种跨队换角色/高价值目标触发 protector/死亡释放；确定性。
- test_ai_squad_directives.gd：PUSH/HOLD/FOCUS/FLANK/ESCORT/RETREAT/BOSS_PHASE 条件/覆盖/不干扰 BOSS action_cycle。
- test_ai_coordination.gd：集火、保护炮手（前后站位/目标选择）、侧翼、交叉火力/掩体共享、不挡队友。
- test_ai_tactical_style.gd：多兵种 tactical 数据 → 行为风格可区分（真实地图/固定种子）。
- test_ai_new_enemy_onboarding.gd：fixture 新敌人仅数据接入、自动角色/协同、非法数据拒绝。
- test_ai_readability.gd：决策解释字段/日志/日志环上限；EnemyIntent 预览角色/目标与执行同源。
- test_ai_determinism_save.gd（可并入 tactical_state）：同 seed 决策/状态一致；20 局存档对拍扩到含 AI 承诺/角色。
- test_ai_eval_perf.gd 扩展：coordinator sync、AiActionPlanner、decide 预算；先测再钉。

既有测试处理原则：
- 保留并全绿的回归：test_tactical_ai、test_ai_brain、test_ai_danger、test_ai_overwatch、test_ai_path_field、test_ai_fairy_door_gradient、test_ai_door_exit、test_ai_breach、test_ai_far_route_no_loop、test_vol5_psychic_ai、test_ai_ghost_commissar、test_battle_ai_3v3、test_ai_eval_perf、test_vol5_boss_cycle / cursor / wind_sword / end_staging、test_save_random_parity、test_move_single_truth 等。
- 有意变更的：test_ai_style → 数据/角色风格断言（迁移提交同步替换，不降低覆盖）；test_ai_squad → role_assignment/coordination 等价覆盖；test_ai_squad_intent → squad_directives；涉及 AI 行为的全流程/摘要对比在每阶段重新验证并重签 digest/fingerprints（单独提交说明差异）。
- 文档/门禁同步：STATE_OWNERS（AiTacticalState）、DECISIONS（方案一裁定与四维）、REGRESSIONS（暂缓 bug (2)(3) 修复、乱逛承诺、角色/协同、任何回归）、AI_V2_MEASUREMENTS（新指标）、手测清单、新敌人接入指南、CONTENT/ARCH 文档。

---

## 5. 风险与应对

| 风险 | 影响 | 应对 |
|---|---|---|
| 行为变化导致 vol5 digest / 全流程脚本失败 | 门禁红、流程卡住 | 每阶段行为提交独立、固定 seed 对比、重签 digest/fingerprint 走标准流程并记录；保持单一战斗真相与现有动作测试 |
| 新增持久 AI 状态破坏存档/悔棋/对拍 | 读档后行为漂移、回滚残留 | 状态进 BattleSnapshot/BattleTransaction；旧快照缺字段兼容空状态；test_ai_tactical_state + 20 局对拍；确定性序列化 |
| 协调器/评分变慢 | 每敌行动卡顿 | 缓存 sync_signature；有界分配；复用 BFS/射程粗筛；test_ai_eval_perf 先测后钉；不引入搜索 |
| 角色/权重难调、行为同质化 | 观感改善不明显 | 体检工具量化风格差异/无效往返/空过；每兵种先按迁移表给默认数据，再以真实场景对比迭代；数据化可调，不写死 id |
| 迁移期出现两套 AI 平行系统 | 违反 §15、行为不可预测 | 新模块先单元测试不接线；切换提交同一提交完成旧模块删除、数据迁移、旧字段清理与测试替换；ARCH_GUARD 守 |
| 保护/协同规则过于复杂或卡死 | 护卫不动/炮手无输出 | 保护原语仅加分项 + 约束边界；HVT 自保/护卫分工明确；真实场景测试 + fallback 兜底；禁止取消合法攻击机会 |
| 可读性 UI 改动破坏现有 HUD/输入 | 测试红/遮挡 | 角色/意图文字/提示优先不改点击区域；沿用现有控件与测试（mouse_filter ignore）；真机截图手测；新美术另走审核 |
| 旧存档兼容 | 读旧档缺 AI 字段 | 旧快照/存档缺 ai_state 用空状态重建；不强制迁移旧档数据；测试旧格式 apply |

---

## 6. 提交批次建议（每批一个可回滚契约）

1. P0 docs/tools：AI 行为体检工具 + 基线记录（不改生产行为）。
2. P1 data/state：roles.json/directives.json + 注册表 + 校验 + AiTacticalState + BattleScenario/Snapshot/Transaction 接入 + 测试（行为不变）。
3. P2a path/weapon：AI 寻路统一（pass_side/门/友军）+ 数据驱动武器选择 + 回归测试（重签受影响基线）。
4. P2b action/commitment：AiActionCandidate/Planner + 兜底防空窗 + planned action + 承诺/滞后 + 测试 + 文档（重签 digest/指标）。
5. P3a coordinator/roles/data migration：SquadCoordinator + 角色/指令/原语评分 + 全部敌兵 tactical 迁移 + 新测试（新代码仅测试直调、不形成生产第二路径）。
6. P3b switch/retire：切生产入口 + 删除旧 styles/AiSquadIntent/AiSquadPlanner/ai_style/squad_intent_enabled + 更新旧测试 + 重签指纹/digest + 全量/全流程通过。
7. P4 readability：AiDecision 解释字段/日志 + EnemyIntent 角色/目标预告 + UI 测试/截图 + 手测清单。
8. P5 onboarding/关账：新敌人接入指南 + fixture 测试 + ARCH_GUARD 禁止 per-unit 特例 + 数据/文档全量收尾 + 全量门禁。

> 注：P3a 与 P3b 可以合并为一个阶段提交链；若分开，P3a 的新代码只能通过测试直接调用、不得形成可切换的生产第二路径；切换提交必须同一次完成旧面退役（§15.3），禁止把 ai_style 与新 tactical 长期并存。

---

## 7. 开工前需要确认的执行细节

1. **是否按本文档直接启动 P0+P1？**（P0 只加体检工具/基线；P1 只加数据与状态骨架，不改战斗行为；风险最低。）
2. **新旧数据迁移节奏**：P3 一次性迁移全部敌兵 tactical 块 + 删除旧风格模块，是否接受行为与 digest 在该阶段整体重签？（推荐；避免两套数据面长期并存。）
3. **角色可读性呈现形式**：优先「角色中文名 + 意图目标/区域提示/日志」（无需新美术）；若需要专属角色图标，是否允许后续单独立项走 game_material 人工审核生成？
4. **BOSS 范围**：本计划保留薇斯纳 Alter / 元帅现有固定循环与特殊被动不变；HTN/阶段计划层按之前共识仅作后续可选扩展（P6），是否同意暂不在本次方案一范围内实现？

---

## 8. 关联文档

- 选型与调研：[敌人AI行动规则与架构选型.md](敌人AI行动规则与架构选型.md) §4.1 四维裁决
- 现状与历史：doc/20261130_2251/AI_V2_MEASUREMENTS.md、DECISIONS.md §十九/§二十、REGRESSIONS 四十二/第六十二~七十、第五章第2轮bug修复记录_20261230.md
- 工程规则：AGENTS.md（§8 依赖、§9 回归、§12 内容工业化、§14 状态所有权、§15 禁止平行系统）
- 登记表：doc/20261130_2251/STATE_OWNERS.md（P1 新增 AiTacticalState 行）
