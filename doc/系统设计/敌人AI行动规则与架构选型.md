# 敌人 AI 行动规则与架构选型调研（供裁定）

> 日期：2026-12-31  
> 状态：**待用户裁定**（本文只固化调研、现状诊断与候选方案，不直接改代码）  
> 适用范围：本项目全部敌人单位与波次/小队级 AI；BOSS/精英作为同一框架下的高阶用法  
> 关联文档：DECISIONS §十九（战略层 BT 启用条件）、§二十（BOSS 专用 GOAP/HTN/学习型研判）、AI_V2_MEASUREMENTS.md、REGRESSIONS 四十二 / 第六十二~七十、第五章第2轮bug修复记录（暂缓的 AI bug 2/3）

---

## 0. 结论先行（TL;DR）

### 0.1 「传统规则式 AI 是否一定会原地乱逛、行为呆板？」

**基本是的，但原因不是「规则」本身，而是「纯优先级列表 / 单步贪心 + 无记忆、无承诺、无协同、无空间推理」这一整套典型做法。** 业内并没有用某一种「万能新架构」取代规则，而是普遍采用**分层混合架构**：

1. **战略/遭遇层（小队/波次/阶段）**：决定「这一波要干什么」——压上、固守、包抄、集火、撤退、护送、BOSS 阶段。常用**行为树/指令集/目标规划**。
2. **单位决策层**：在合法动作与落点中选「当前最优的一手」——**效用评分（Utility AI）** 是战棋/策略/战术 RPG 最主流的选择器；复杂单位/头目再用**行为树（BT）或 HTN 任务分解**约束顺序与阶段。
3. **空间感知层**：威胁图/影响力图、路线距离场、掩体与射界评估、战术站位查询（Tactical Position Selection / EQS）。
4. **承诺与可读性层**：防抖动/滞后（hysteresis / commitment）、意图预告（telegraph）、确定性规则与可解释日志——玩家觉得 AI「聪明/有性格」，很大一部分来自这里。

我们的项目**已经不是纯规则式 AI**：2026-12-05 的 v2 已把单位层升级为效用评分 + 风格模块 + 威胁图 + 路线场 + 小队集火，2026-12-30 又补了 BOSS 固定循环、幽灵拉绳、政委近战切武器等。现在观感上仍「原地乱逛 / 呆板」，**不是缺一个时髦名词，而是几个具体结构缺口**（详见 §2）：无跨回合承诺导致来回摇摆；技能 CD 空窗没有兜底动作；小队意图层默认关闭且只有 PUSH/HOLD；寻路/友军通行与部分近战特例还没统一；评分维度偏「单兵局部最优」，缺少角色分工/目标协同/可读解释。

### 0.2 对本项目的推荐（若只选一个）

**推荐方案一「分层效用 + 承诺与角色协同（Utility 2.5 / Tactical Goals）」，并按阶段吸收方案三的 HTN 计划层只服务 BOSS/精英。**

理由一句话：它最大程度复用我们已有的高效用评估/单一战斗真相/确定性对拍体系，能直接、可测地解决「乱逛/空窗/呆板/协同差」，改动风险与工期最可控；行为树或 HTN 全量重构对杂兵收益低、回归面大；搜索/学习型不适合作为本项目的全量主架构。

**按用户 2026-12-31 追加的四维裁决（兵种风格可辨识 / 同兵种跨队换角色 / 同队自主协同 / 新敌人零特例融入）：方案一同样以 20 分（满分 20）居首，方案二 17、方案三 16、增强 D 12；详见 §4.1。但方案一必须按「角色/战术原语数据模型 + 小队协调器 + 角色/意图可读化」落地，而不是只堆单兵权重。**

### 0.3 三个（+1 个增强/备选）方案一览

| 编号 | 方案 | 一句话定位 | 能否解决乱逛/呆板 | 工期/风险 | 建议 |
|---|---|---|---|---|---|
| **方案一** | **分层效用 + 承诺与角色协同（Utility 2.5 / Tactical Goals）** | 保留并统一现有评分器，补齐动作空间、跨回合承诺、角色/小队协同与可读日志 | 高：直接对症 | 中 / 中低 | **推荐主方案** |
| **方案二** | **行为树 + 黑板（Hybrid BT，Utility 作为叶节点）** | 用 BT 重构单位/小队决策流，Utility 只负责打分与选点 | 中高：结构清晰，但单独用不解决评分质量 | 中高 / 中高 | 若未来大量自创敌人/BOSS 分支、想可视化编排时选 |
| **方案三** | **HTN 分层任务规划（计划层；BOSS/精英先行）** | 阶段→目标→步骤的确定性任务分解，原语仍交给现有效用/动作层 | 高（长线计划/技能连招/BOSS 阶段最强） | 高 / 中高 | 作为主方案的阶段二/三，或单独裁定给 BOSS 用 |
| **增强 D** | **有限前瞻 / Beam Search / MCTS-lite（或 GOAP）** | 在精英/BOSS 高价值决策上模拟几步或动态组合动作 | 上限最高但成本大、可读性风险 | 高 / 高 | 只做可选增强，不作为全量主架构 |

（方案四/增强 D 为可选叠加层；另在 §3.5 说明 GOAP 与学习型/LLM 的定位与不推荐理由。）

---

## 1. 行业调研：战棋/策略/战术 RPG 的敌人 AI 普遍怎么做

### 1.1 纯规则/优先级列表的真实局限

- **抖动（dithering）与不连贯**：Halo 2 的 AI 演讲把「避免在两个动作间快速来回翻转（dithering）」列为行为架构的核心目标之一，同时强调 **Coherence（连贯性）** 与 **Transparency（可解释/可预测）**。纯规则列表在近似等价的选项间没有滞后与承诺，最容易出现原地来回走、目标反复切换。[GDC 2005: Handling Complexity in the Halo 2 AI](https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai)
- **单步贪心与无记忆**：每回合都重新选「当前分最高的动作」，没有跨回合目标/站位承诺，也没有「为下一回合做准备」的动作，容易在射程边缘/掩体/门之间来回切换。
- **规则爆炸与阈值悬崖**：用 if/优先级分支堆特例时，每加一种敌人/技能就多一条特例；阈值附近行为突变（差 1 点分数/1 格距离就完全换行为），玩家观感就是「一会儿很莽、一会儿发呆」。
- **动作空间不完整**：只优化「打谁/站哪」，没把「架枪/防御/换弹/占据有利地形/准备下回合技能」纳入同一评估时，技能冷却或打不到人时就会「无所事事」。

### 1.2 业内主流策略与代表案例

| 策略/技术 | 作用与适用 | 业内使用/佐证 | 对本项目的借鉴 |
|---|---|---|---|
| **效用评分 Utility AI** | 给所有候选动作/站位/目标打分（多考量加权/曲线），选最高分；适合每回合要在多种行动与落点间权衡的回合制游戏 | Game AI Pro《An Introduction to Utility Theory》；Dragon Age: Inquisition 的 Behavior Decision System 是典型的大规模效用评分架构（Game AI Pro 3 第 31 章）；Game AI Pro 3 另有《Choosing Effective Utility-Based Considerations》；Unreal 的 EQS 也承担空间候选评分查询 | 我们已经在这条路上（TacticalPosition/TargetScorer）；应把它从「只评站位 + 前置技能优先链」扩展成**统一宏观动作评分**，并加注意事项曲线/权重/承诺 |
| **行为树 BT / 层次状态机 HSM** | 组织行为优先级、序列与反应；商业引擎事实标准之一，便于模块化、子树复用、调试可视化 | Halo 2 行为树经典实践；Unreal Engine 内置 Behavior Trees；Godot 生态有 LimboAI（BT/HSM/Blackboard）；Game AI Pro《Behavior Tree Starter Kit》《Building Utility Decisions into Your Existing Behavior Tree》 | 适合做**小队指令/BOSS 阶段/可读流程**的外壳；但纯 BT 不替代效用评分，且全量迁移成本高 |
| **HTN 分层任务规划 / 规划层** | 把「阶段→目标→复合任务→原子动作」按前提分解；适合多回合计划、编队协同、BOSS 阶段 | Gears Tactics 就是**单位行为树 + 独立目标规划器（partial-order planning）**：关卡给出目标（占点、把敌人打出掩体、治疗/增益等），规划器拆成多单位可执行目标，并边执行边规划以保证节奏；Game AI Pro《Hierarchical Plan-Space Planning for Multi-Unit Combat Maneuvers》；本项目 DECISIONS §二十也已研判 HTN 最适合 BOSS 计划层 | 适合**BOSS/精英/特定波次**；要求任务域数据化、确定性分解、节点/时间上限与失败回退 |
| **GOAP 目标导向动作规划** | 给定世界状态与目标，用动作前提/效果反向搜索动作序列；适合涌现式道具/技能组合 | 由 F.E.A.R. 的经典 AI 实践推广（Jeff Orkin；GDC 2015《Goal-Oriented Action Planning: Ten Years Old and No Fear!》）；Game AI Pro 2《Optimizing Practical Planning for Game AI》 | 本项目 BOSS 多为固定招式/阶段，涌现组合空间小；GOAP 的配置/调试/对拍成本高于收益（与 DECISIONS §二十结论一致） |
| **空间推理：影响力图/威胁图/战术位置选择/路线场** | 把掩体、射界、监视、危险、友军间距、门与连通性变成可查询的空间分数；让局部效用「看得见全局地形」 | Game AI Pro《Tactical Position Selection: An Architecture and Query Language》《Modular Tactical Influence Maps》《Tactical Pathfinding on a NavMesh》；Game AI Pro Online 2021《Flooding the Influence Map for Chase in Dishonored 2》；Gears Tactics 也强调让玩家看清敌人从哪来、往哪走 | 我们的 AiDangerMap/AiPathField/TacticalPosition 已有雏形；应正式化为**统一战术查询层**（含友军可穿、门、掩体、监视、包抄路线） |
| **前瞻/模拟搜索（Beam Search / MCTS / Game Tree Search）** | 在少量高价值决策上向前模拟几步甚至随机对局，评估更优组合；适合确定性解谜式战棋或少量精英 | Game AI Pro 3《Combining Scripted Behavior with Game Tree Search for Stronger, More Robust Game AI》《Pitfalls and Solutions When Using Monte-Carlo Tree Search for Strategy and Tactical Games》；Into the Breach 用「完全确定、攻击意图全展示」的极简设计把策略前置，而不是靠算力堆搜索 | 一次搜索需要可复制的局面模拟/拷贝与严格时间上限；大图多单位全量搜索不现实，只适合精英/BOSS 的少量候选叠加 |
| **可读性/确定性意图预告（Telegraph）** | 让玩家看懂敌人下一步要打谁/怎么打，减少被偷袭感，让「应对敌人」成为策略核心 | Into the Breach 设计复盘：攻击预警（Telegraphed Attacks）、玩家回合完全确定、命中不 miss、直接展示攻击目标与方式，是减少随机、增加策略性的核心约束；Gears Tactics 把「Tactical Clarity」列为设计支柱（单位 BT 决策 + 目标规划 + 动画/规划交错以避免等待） | 我们已有 EnemyIntent 图标；应补「目标/区域/理由」可读预告与 AI 决策日志/调试原因，区分「真聪明」和「玩家没看懂」 |
| **机器学习 / LLM 决策** | 离线训练冻结权重或生成策略；在线学习/在线 LLM 会引入不可复现、成本与延迟 | 本项目 DECISIONS §二十：学习型只可「离线训练后冻结成查表/权重」参与对拍；不得在线学习。工业界战棋核心决策仍以可解释规则/效用/规划为主，ML 多用于离线调参、测试机器人或辅助工具 | 不作为主架构；未来可用离线对拍数据调权重（需固定为数据文件） |

### 1.3 调研结论（业内共识）

1. **没有单一「最佳 AI 算法」**。成熟商业作品几乎都是混合体：
   - **Utility** 负责「多选项权衡」（打谁、站哪、用什么技能收益高）；
   - **BT/HSM/HTN** 负责「结构、顺序、阶段、优先级与可读性」；
   - **空间推理层**（影响力图/路线场/战术位置选择）负责「地形与全局态势」；
   - **承诺/滞后与意图预告**负责「不抖动、可信、可读」。
2. **Gears Tactics 是特别贴近本项目的先行样本**：大量敌人、不同速度/出现时机、半程序化关卡；其答案是——**每个单位自己的行为树 + 关卡标记驱动的目标规划器（partially-ordered multi-unit goals）+ 边执行边规划防卡顿**，并把「Tactical Clarity」作为最高设计支柱。[How AI Helps Achieve 'Tactical Clarity' in Gears Tactics](https://www.gamedeveloper.com/design/how-ai-helps-achieve-tactical-clarity-in-gears-tactics) / [Game AI Pro 2021 第 3 章](http://www.gameaipro.com/GameAIProOnlineEdition2021/GameAIProOnlineEdition2021_Chapter03_Gearing_the_Tactics_Genre_Simultaneous_AI_Actions_in_Gears_Tactics.pdf)
3. **Into the Breach 的启示不等于「照抄固定脚本」**：它是用极简、确定、可见的敌人意图把策略前置；我们不一定要学它的固定出招，但应学「**契约清晰 + 少隐藏信息 + 让玩家能操纵敌人**」的可读性方向。[Into the Breach 设计复盘笔记](https://www.gameres.com/forum/t/905495) / [GDC Vault: 'Into the Breach' Design Postmortem](https://gdcvault.com/play/1026333/-Into-the-Breach-Design)
4. **承诺/滞后是反抖动的基本功**：Game AI Pro《An Introduction to Utility Theory》建议给当前已选动作加权重（或最短保持时间），直到新选项明显更好才换；Halo 2 也把避免 dithering 作为行为系统核心目标。我们的「原地乱逛」正是缺这一层。[Commitment / Hysteresis 摘要（引 David Rez Graham, Utility Theory §9.7）](https://teardownatlas.com/game-ai/commitment)

---

## 2. 本项目现状与问题诊断

### 2.1 现状：已有相当完整的 v2 效用/风格骨架（不是从零开始）

| 模块（game/scripts/core/ai/） | 现状职责 | 评价 |
|---|---|---|
| AiBrain / TacticalAi（333 行） | 单位回合决策主流程：连击/技能 → 换弹 → 风格站位评分 → 门/路线兜底 → 开火/监视/结束回合 | 已是效用路线，但主流程仍是**优先级前置链 + 单回合贪心**；技能与站位不在同一张分数表 |
| TacticalPosition（333 行） | 一次 BFS 找可达格 + 候选裁剪 + 完整预判打分；目标函数 = DPR + 站位（射程带/冲脸）+ 防护/监视 - 路程 | 基础很好；评分维度仍偏单兵局部；注释显示正常单位全量预判约 3–6ms，性能有守卫 |
| AiTargetScorer（69 行） | 复用 AttackResolver.preview_volley 的真实期望伤害排序（不复制公式、确定性平局） | 单一战斗真相做得好，应保持并扩展为「动作/技能结果预估」统一入口 |
| AiSkillPicker（618 行）+ AiSkillActions（245 行） | 技能先手判定与动作构造（治疗、瞄准、区域、控制、召唤等）；不可执行技能会警告 | 技能判定与站位/普通攻击分开；存在「技能 CD 后只剩普通武器/兜底不足」的问题（见暂缓 bug (2)） |
| AiDangerMap（104 行）+ AiPathField（76 行） | 威胁图（敌方射程/监视/暴露）与路线距离场（门可穿、忽略占位） | 方向正确；生产全图 BFS/友军 pass_side 等边界前科仍在，需正式化为 AI 空间查询层 |
| AiSquadPlanner（98 行）+ AiSquadIntent（72 行） | 全队一个确定性集火目标；小队级行为树只有 PUSH/HOLD 且**默认关闭**（squad_intent_enabled=false） | 协同层只做了集火；没有角色分工/包抄/固守/撤退/护送/阶段目标，且多单位目标只停留在「集火同一个人」 |
| AiStyleRegistry + styles/（6 个模块） | 按单位/武器解析风格：melee/ranged/artillery/towerguard/mutant/ghost；数据 profile 当前默认 + 4 个敌人 profile | 扩展点在，但新敌人特殊行为仍往往要写一个 GDScript 风格模块，不是纯内容数据 |
| AiDriver（352 行） | 把 AiDecision 翻成 BattleAction 提交；有同回合防左右横跳 _move_round/_move_from/_move_to；缓存威胁图/路线场/意图 | 执行边界清晰；但**防抖动只限同一回合内**，跨回合没有持久承诺/记忆；AI 状态不进入对拍/存档保护范围 |

**必须保留的工程资产**（任何方案都不能破坏）：
- **单一战斗真相**：AI 只读状态、复用 AttackResolver.preview_volley 与现有 Action；禁止在 AI 里复制伤害/命中/LoS/护盾公式（§12.4）。
- **确定性**：固定 seed + DeterministicRng；禁止随机平局；AI 决策参与 volume_digest（vol5 3 seeds）、存档随机对拍（20 局）、全量 336 套件 / 11,578 断言的门禁。
- **性能纪律**：AI 站位评估有性能守卫（test_ai_eval_perf.gd：evaluate ≤150ms、decide ≤300ms；正常单位约 3–6ms）；GDScript 不能跑重搜索/全量模拟。
- **状态所有权**：一切 AI 新增可变状态（如承诺/记忆）必须有唯一所有者、进快照/存档、可确定性恢复，并登记 STATE_OWNERS.md。
- **数据化**：权重/阈值/风格/profile 走 data/ai；不能把 if 特例散落进 TacticalAi。

### 2.2 你观感上「原地乱逛、行为呆板」的具体根因（与暂缓 bug 对应）

| # | 现象 | 代码/机制根因 | 对应证据/历史 |
|---|---|---|---|
| 1 | 远处/无好射击位时来回折返、原地磨蹭 | 单回合贪心 + 只做**同回合**回退禁止；跨回合无目标/站位承诺与滞后；门、路线、站位三套评分在边界附近可能互相打架 | 历史 REGRESSIONS 四十二（远处折返打转已修根因：路线场 max_steps 与占位），但**承诺/滞后机制**至今没有；Halo 2 的 dithering 问题同构 |
| 2 | 技能冷却后「无所事事」/发愣 | 技能判定是前置链（有技能就放、没有就回站位循环），普通攻击打不到/技能 CD 时缺少「架监视/防守/准备下回合/换位/占点」等有意义动作的显式候选与评分 | 第 2 轮报障 **bug (2) 技能 CD 后无所事事**（按用户要求暂缓，待本轮方案） |
| 3 | 寻路连通性/近战特例仍紧绷 | 友军 pass_side 在玩家侧已统一，但 AI 寻路调用/特殊近战（主远程副近战等）有历史特例，靠局部补丁维持 | 第 2 轮 **bug (3) 寻路连通性 & 指挥官近战**（暂缓）；后续 2026-12-30 bug 6 又修了政委 melee 副武器特例，说明「特例式」扩展方式仍脆弱 |
| 4 | 单位各自为战、同质化、缺少「战术」 | 大多数杂兵共享 default 权重与少量风格带（近/远/炮兵/塔卫/异变/幽灵），缺少队形/角色（先锋/火力支援/锚点/侧翼）、目标分工与多回合小队意图；AiSquadIntent 默认关闭且只有 PUSH/HOLD | AI_V2_MEASUREMENTS：六项提升后回合数没降，作者自己也说杠杆更多在「意图/波次」；squad_intent_enabled=false |
| 5 | 技能/连携不够像「会打配合」 | 技能选择先于站位评分，不会评估「移动到某处再放技能」「本回合铺场/控场为下回合翔风剑做准备」；BOSS 薇斯纳只靠固定 action_cycle 兜底，其他精英/BOSS 缺少阶段计划 | AiSkillPicker 头部注释与 DECISIONS §二十：BOSS 计划层（HTN）一直未实现；技能与站位是分离阶段 |
| 6 | 看起来「呆」也包含可读性问题 | EnemyIntent 只有意图类型图标，缺少目标/影响区域/理由的完整预告；没有 AI 决策原因日志/调试面板；玩家看不出「它在绕后/在固守/在等技能」 | Into the Breach / Gears Tactics 的共同结论：**可读性本身就是 AI 体验**；Halo 2 的 Transparency 原则 |
| 7 | 数据化不足导致扩展慢与风格漂移 | 权重/profile 已有，但新敌人特殊行为经常需要新增风格 GDScript（6 个内置模块），不是纯数据；行为无法在编辑器里被内容作者直接编排 | AiStyleRegistry 注释明确「新增特殊逻辑=写一个模块」；长期会造成规则/脚本化特例增加 |

### 2.3 因此，问题不是「该不该用规则」，而是「把哪层换成什么」

- 「站位/目标选择」已经效用化，应**加厚并统一**，而不是推倒重来。
- 「承诺/记忆/协同/长线计划」是缺失层，必须补。
- 「行为组织」目前是硬编码流程；是否值得换成行为树/HTN，取决于我们未来有多少 BOSS/精英/编队内容要编排（见 §3 选型）。

---

## 3. 方案详细设计（≥3 个方案，供裁定）

### 方案一（推荐）：分层效用 + 承诺与角色协同（Utility 2.5 / Tactical Goals）

**核心思想**：不换掉现有高效用评分器，而是在它上下各补一层，把「单回合单兵贪心」升级为「小队意图 + 统一动作评分 + 跨回合承诺」的闭环。

**架构（四层）**

    1) 战略/小队层（数据驱动的小型 BT 或指令卡）
       波次/关卡目标 + 局势快照（人数、血线、可见敌人、掩体、任务）
       → Squad Directive：PUSH / HOLD / FOCUS / FLANK / RETREAT / ESCORT / BOSS_PHASE（可配置子集）
       → 角色分配：vanguard / fire_support / anchor / flanker（每个单位在本回合的定位、约束与乘数）
       → 小队目标：集火目标优先级、关键格/掩体/侧翼路线、保护对象
    2) 单位决策层（统一宏观动作效用评分）
       候选动作：攻击（主/副/技能）、移动（到候选站位）、监视、防御/固守、换弹、治疗、道具、结束回合
       所有候选统一走 utility 评分：期望收益（复用 AttackResolver.preview_volley）
         + 站位价值（射程带/掩体/威胁/侧翼/与队友协同/角色约束）
         + 下一回合准备价值（技能 CD 就绪、占点、卡位、监视覆盖）
         - 风险/路程/暴露 - 惩罚项
       输出：最佳宏观动作（可含移动+攻击/技能的组合，与现有 AP/一步一行动协议兼容，拆成有序子步骤）
    3) 承诺/记忆层（每单位/每小队的小型黑板书）
       目标承诺、站位锚点、角色、上回合动作、防抖动滞后阈值（当前选择加分/最短保持回合）
       新选项必须**明显更好**（超过 hysteresis 阈值）才切换；进入快照/存档/对拍
    4) 执行层（不变）
       AiDriver → BattleAction → BattleSession → 单一战斗真相；新增决策原因日志与意图预告

**它如何对症解决**

| 现有问题 | 方案一的机制 |
|---|---|
| 原地乱逛/折返 | 承诺+滞后（不清空目标/锚点直到明显更差）；统一移动/站位/技能评分，避免门/路线/站位三套分数边界打架；角色锚点限制无意义漂移 |
| 技能 CD 空窗发呆 | 候选动作天生包含监视/防御/蓄势站位移/换弹/占点；任何情况下都有有意义的最高分动作，不允许「无候选→空过」静默 |
| 行为呆板/同质化 | 小队指令 + 角色分工 + 站位协同项（侧翼、交叉火力、保护、掩体共享）+ 多目标协同（不只集火）；profile/权重按单位类型分化 |
| 寻路/连通性 | 把 AiPathField / BattlePathfinder 的 pass_side、门、友军可穿统一进 AI 的路径查询层（一次修根因，不再散落特例） |
| 可读性 | 每个决策落一条结构化日志（选了哪个动作、主要得分项、因何切换/不切换），EnemyIntent 可显示目标/区域/角色意图；测试可断言 |
| 确定性/性能 | 纯函数评分 + 有界候选；不引入大搜索；承诺状态显式序列化；不复制公式；保持现有 perf/digest 门禁 |

**数据与代码变更预估**
- 新增/调整：data/ai/weights.json（动作级权重、hysteresis、角色/指令乘数）；data/ai/profiles/*.json（给各敌人配指令/角色偏好）；ai_squad_intent.gd 扩展为指令集 + 角色分配；TacticalPosition/AiTargetScorer 扩展为统一候选评分（保留现有 API 兼容层）；新增 AI 记忆/承诺模块与序列化字段；AiDriver 增加决策日志；AiSkillPicker 逐步并入统一候选或保持薄适配。
- 工作量：**中**。分 2–3 批：P0 先修暂缓 bug (2)(3) + 承诺/统一候选 + 守卫；P1 小队 directive/角色 + 数据/调参；P2 日志/意图预告完善与 BOSS 精英接口预留。
- 风险：评分维度变多可能过拟合/调参成本↑；承诺状态引入存档/快照字段与回归面（需 STATE_OWNERS + 对拍）。可控。

**最终效果预期**：杂兵不再原地折返/发愣；不同兵种有可辨识的行为（塔卫绕侧、炮兵保持距离、幽灵打了就撤、盾卫卡口）；波次能读出「压上/固守/包抄」；玩家能从意图与动作看出逻辑。对 BOSS 可无缝接方案三。

---

### 方案二：行为树 + 黑板（Hybrid BT，Utility 作为叶节点）

**核心思想**：把「单位回合要做什么」的**控制流**重写为数据化行为树（或 BT + HSM），BT 负责优先级/序列/阶段，叶子节点调用现有 Utility 评分与动作；黑板存放小队/单位共享信息；目标是让内容作者可组合、可调试，而不是只靠 GDScript 风格模块。

**架构**

    根 Selector（每回合从高优先级到兜底）
      ├─ 保命/异常（被控、残血、必须撤退/治疗）
      ├─ 技能序列（例如：破掩体 → 压制 → 推进；BOSS 阶段子树）
      ├─ 站位与攻击（Utility 叶：调用 TacticalPosition/TargetScorer 选最优动作+落点）
      ├─ 监视/防御/换弹（无更好攻击时的有意义兜底）
      └─ 移动接敌/固守（最后兜底，不允许空过）
    黑板 Blackboard：单位角色、集火目标、威胁图/路线场句柄、当前承诺、冷却/技能状态、上回合动作
    小队层：一个 Squad BT 或 Subtree，为各成员下发子目标/黑板键
    执行层不变：BT 叶只产出 AiDecision/Action，仍走 BattleSession 与单一战斗真相

**选型要点**
- 可考虑 Godot 生态现成方案（如 LimboAI 的行为树/层次状态机/黑板，[LimboAI 文档](https://limboai.readthedocs.io/en/stable/)），也可项目内实现轻量确定性 BT 解释器 + JSON 树（避免引入编辑器/插件依赖与版本风险；BT 节点必须同步、有界、可日志化，才能满足 digest 对拍）。
- **务必保留 Utility 叶**：引用 Game AI Pro《Building Utility Decisions into Your Existing Behavior Tree》——行为树给结构与优先级，效用给多维权衡；否则容易退化成硬编码优先级列表（即我们现在的问题换个写法）。
- **需配承诺/黑板记忆**：BT 本身不会自动消除 dithering；Sequence/Decorator(Cooldown/Timeout) + 黑板承诺才能防止来回切换。

**优缺点**
- 优点：行为结构清晰、可读可组合；多步/阶段行为（BOSS）易表达；黑板天然适配小队共享；调试/可视化潜力高；长期看内容制作效率高。
- 缺点：全量重写控制流，迁移与回归成本高（现有 6 风格 + 技能/连招/特殊单位都要迁）；仅换 BT 而不补统一评分/承诺/角色协同，**照样会呆板/乱走**；树结构数据化后需要新 schema/校验/测试；GDScript 自研解释器要小心性能与确定性；若用外部插件，需评估依赖与构建。
- 工作量：**中高**；适合「未来会有大量不同 AI 敌人/BOSS，想用树编排」的路线。
- 最适合：若裁定希望把行为编排从程序员手里交给内容/设计，且愿意承担一次 AI 控制流重构。

---

### 方案三：HTN 分层任务规划（BOSS/精英先行，可扩展到小队）

**核心思想**：引入一个确定性的 HTN 计划层：每个计划域（domain）由「复合任务/方法（带前提与子任务）/原子动作」组成；规划器从当前目标出发分解出可执行步骤序列，再交给现有 TacticalAi/AiDriver 执行。它强于「顺序正确性」：先做什么、后做什么、为下一回合准备什么。

**架构**

    世界状态（只读快照）：位置、掩体、HP/护盾、技能 CD/弹药、敌我可见性、目标点/波次阶段
    HTN Domain（JSON 数据 + 校验器）：
      任务：BOSS_PHASE(阶段) → 目标（压血/封锁/召唤/保命）
        method A（条件：技能就绪且玩家集中）→ [走位到覆盖位, 施放 AOE, 下回合架监视]
        method B（条件：被贴脸）→ [脱离/控制, 重新站位]
      复合任务可带条件、参数、优先级；
    规划器：深度优先分解（确定性顺序） + 节点/时间上限 + 失败回退到 Utility；
    输出：AiDecision/目标黑板（如「本回合先移动到 X 格等技能 CD，下回合放翔风剑」）+ 意图预告；
    原语执行不变：BattleAction → CombatSession → 单一真相。

**与本项目历史的衔接**：DECISIONS §二十（2026-12-05）已经给出「HTN 优先、GOAP 次之、学习型仅离线冻结；只对 BOSS/精英做计划层、不进入杂兵」的研判；当时因 vol1 三波无真正 BOSS 而未实施。现在 vol5 已有真正的多阶段/多技能 BOSS（薇斯纳 Alter、巴格拉米扬元帅），可以重新启用该路线，并把它与方案一统一：杂兵方案一走 Utility + 协同，BOSS/精英叠加 HTN。

**优缺点**
- 优点：跨回合计划/技能连携/阶段切换最强；顺序可日志化、可单测（给定状态断言计划序列）；数据化领域易于内容化；确定性可控；复用现有效用/动作层；玩家可读（可预告计划意图）。
- 缺点：规划器/域编辑器/校验/调试成本最高；任务域设计需要策划参与；全量给所有杂兵用属于杀鸡用牛刀且拖慢回合；大图/多单位下搜索空间需节点上限与缓存；若设计粗糙容易变成「写死在 JSON 里的失败脚本」。
- 工作量：**高**；建议范围限定：**BOSS + 少量精英**，每个域有守卫测试 + 性能上限；失败自动回退 Utility，不允许卡帧/空过。
- 最适合：裁定优先追求「BOSS 战表现、精英配合、跨回合准备」；或作为方案一后期阶段。

---

### 增强 D（可选叠加，不是独立主架构）：有限前瞻 / Beam Search / MCTS-lite；以及 GOAP 的位置

**D1. 有限前瞻 / 模拟搜索**
- 在方案一/二的效用候选里取 Top-K（例如 K=3~8）宏观动作，向前做 1 层（我方回合结果）或 2 层（敌方下一回合可能反应）模拟，评估「下回合是否会被反打/技能就绪是否击杀」；或只对 BOSS 大招、精英关键回合跑 Beam Search/MCTS-lite。
- 优点：决策质量上限最高，能发现「走位到掩体后 + 下回合翔风剑全中」之类组合。
- 风险：需要可复制的局面模拟（不能改真实状态）、GDScript 耗时、规则双真相风险、可解释性/预告困难；参考 Game AI Pro 3《Pitfalls and Solutions When Using MCTS for Strategy and Tactical Games》《Combining Scripted Behavior with Game Tree Search》。
- 建议：仅在方案一/三落地后，对 **BOSS/精英** 做有预算的 1-ply 或 Top-K 小搜索（节点/时间硬上限 + 降级）；不要做全量。

**D2. GOAP**
- 若未来出现「道具/弱点/环境要素可任意组合」的涌现玩法，再评估 GOAP（世界状态位掩码、动作集 ≤30、节点上限）；当前 BOSS 固定招式/阶段为主，GOAP 收益低于 HTN/Utility，配置与调试成本高（与 DECISIONS §二十一致）。
- 学习型/LLM：只允许离线训练冻结成数据（查表/权重）并参与对拍；在线学习或在线 LLM 决策与确定性/离线/成本要求冲突，不纳入本轮候选。

---

## 4. 横向对比（裁定用）

| 维度 | 方案一 Utility 2.5 + 承诺/协同 | 方案二 Hybrid BT + Utility | 方案三 HTN 计划层(BOSS/精英) | 增强 D 前瞻/搜索 |
|---|---|---|---|---|
| 消除原地乱逛/折返 | ★★★★★（承诺+统一评分+角色锚点） | ★★★★（需额外承诺；结构防乱更靠黑板） | ★★★★（计划层强，但杂兵覆盖要另配） | ★★★★（能预见坏结果，但成本高） |
| 消除技能 CD/无目的发呆 | ★★★★★（统一动作候选含监视/防守/准备） | ★★★★（BT 分支兜底，仍需设计候选） | ★★★★★（计划内安排准备动作） | ★★★★ |
| 跨回合/阶段/连携计划 | ★★★（通过角色/承诺增强，仍非真正计划） | ★★★★（Sequence/BOSS 子树可表达） | ★★★★★（强项） | ★★★★★ |
| 小队协同/角色分工 | ★★★★★（原生小队指令+角色） | ★★★★（黑板/子树） | ★★★★（多单位任务规划） | ★★★ |
| 可读性/可解释性 | ★★★★★（能输出评分+日志+意图理由） | ★★★★（树结构可读，但须防黑盒） | ★★★★★（计划步骤可展示） | ★★（搜索理由难解释，需额外工具） |
| 数据化/内容作者可维护 | ★★★★（权重+profile+指令JSON；少写脚本） | ★★★★★（BT 树可视化数据，长期最佳） | ★★★★（HTN域 JSON，需策划/校验） | ★★（调参复杂） |
| 确定性与对拍兼容 | ★★★★★（纯函数有界+状态显式序列化） | ★★★★（自研同步节点可控；插件需验证） | ★★★★★（确定性分解+节点上限） | ★★★（模拟拷贝/随机种子/耗时需严控） |
| GDScript 性能风险 | 低 | 低–中（节点开销，取决于规模） | 中（计划只在 BOSS/精英可接受） | 高（全量不可行，仅限精英） |
| 迁移成本/回归风险 | **中低**（增量，保留现有体系） | 中高（控制流重写） | 中高（新子系统+数据域） | 高 |
| 最适用对象 | 所有敌人（先解决核心痛点） | 多兵种/需要大量编排的长期内容 | BOSS/精英（可叠加方案一） | 极端高价值单回合决策 |
| 综合建议 | **首选** | 若未来走内容编排优先，可再演进 | 作为方案一的阶段二/三，或独立给BOSS | 预留，不先做 |

---

### 4.1 按用户四维裁决对照（2026-12-31 追加：四个玩家可感知维度为唯一裁决依据）

用户给出的四维裁决标准：
1. 玩家能通过每个兵种不同的打法风格（拉远、冲锋、清晰的敌人战术规划、绕侧、原地站桩、保护脆弱高价值目标如暴风雪炮手）清晰察觉每个敌人在小队中的定位；
2. 每个敌人在不同小队里能各自认领不同战术角色；
3. 同一小队的不同敌人能自行互相配合、协同作战；
4. 新类型敌人能迅速融入同一套战术体系，无需额外特例性适配与专门开发。

#### 四维评分（5=最强，1=最弱）

| 维度 | 方案一（分层效用+承诺与角色协同，按本节细化） | 方案二 Hybrid BT+黑板 | 方案三 HTN 计划层 | 增强 D 前瞻/GOAP |
|---|---|---|---|---|
| (1) 兵种打法风格可辨识（拉远/冲锋/站桩/绕侧/护高价值） | **5**：角色/战术原语（Kite/Charge/Flank/Anchor/Screen/Protect/FocusFire）+ 数据化权重/倾向，风格差异直接映射为可预告行为 | **5**：BT 子树显式编排风格，辨识度天然高；但每种风格往往要写/配树 | **4**：阶段/目标可表达战术，但杂兵单体风格区分不如效用/ BT 直接 | **3**：涌现/搜索风格不保证稳定可读，调参成本高 |
| (2) 同兵种在不同小队认领不同角色 | **5**：小队协调器按「队伍缺什么角色 + 战场上下文 + 单位角色适配度」动态分配角色槽位；同一兵种可今天当锚点、明天当护卫/侧翼 | **4**：可实现（黑板角色+分支），但每棵树都要预写多角色分支，角色逻辑分散 | **4**：多单位任务分配可换角色，但域编写/维护重，小杂兵收益低 | **3**：角色靠全局目标/搜索涌现，难保证、难解释 |
| (3) 同小队自行配合/协同 | **5**：小队指令+角色槽+共享黑板（集火/保护/交叉火力/包抄路线/掩体共享）统一进各单位的效用评分与行动；不靠逐个脚本 | **5**：黑板+小队子树协作表达力强（Gears Tactics 路线），但需要较多编排 | **5**：多单位任务规划最擅长复杂协同，但成本最高、维护重 | **3**：多智能体协调难、代价大、可读性差 |
| (4) 新敌人零特例快速融入 | **5**：新敌人 = 数据（战术标签、角色适配权重、考量参数、技能/动作引用）；协调器自动分配角色，通用原语/考量库自动生效；只有全新机制才加一次共享动作/考量，且不是为该敌人写特例 | **3**：新类型通常要新建/改 BT 子树或任务节点；即使数据化模板，也比填数据慢，容易长特例树 | **3**：通常要写 HTN 域/方法；除非方法库极全，否则融入慢 | **3**：GOAP 动作库复用较好但目标/成本/调参重；搜索型新单位需评估函数适配 |
| 综合（四维合计） | **20** | **17** | **16** | **12** |

**结论：以这四维为唯一裁决依据，方案一（分层效用 + 承诺与角色协同）是最好的；但必须按下面「角色原语 + 小队协调器 + 纯数据接入」来落地，而不是停留在单兵权重堆叠。** 如果只用原始版本的方案一（仅加权重/个性/集火），它在维度 (1)(2)(3) 上会打折。

#### 为什么方案一能同时满足四维（落地定义）

**A. 数据模型：每个兵种声明「战术身份 + 可任角色 + 考量参数」，不写 GDScript 特例**

    data/units/<enemy>.json（或 ai_profiles/<id>.json 的 tactical 段）示例字段：
      tactical_tags: ["ranged", "artillery", "fragile_high_value"]
      role_fit: { "artillery": 1.0, "fire_support": 0.7, "anchor": 0.15, "protector": 0.1 }
      behaviors: {
        "prefer_band": [0.55, 0.90],      // 拉远/射程带偏好(占射程比例)
        "charge_pull": 0.0,               // 冲锋倾向
        "self_preservation": 0.9,         // 残血/被贴脸时优先拉开
        "flank_affinity": 0.0,
        "anchor_affinity": 0.0,
        "protect_priority": 0.0
      }
      threat_priority: 0.6                // 敌人评估谁是高价值目标
      tags 与/或 role_fit、behaviors 权重可被 profile 覆盖

- 通用「战术原语/考量库」只实现一次（代码）：Kite（射程边缘+后撤/风筝）、Charge（贴脸冲锋）、Flank（绕侧/背射角）、Anchor（原地/关键格固守）、Screen（在高价值友军前侧/侧翼遮挡与监视）、Protect（高价值目标存活时围绕/掩护/反击威胁源）、FocusFire（集火）、Suppress/Deny（监视/封锁区域）、SelfPreserve（受威胁时脱战/找掩体）。它们都是加入效用评分的**考量/约束项**，不是按单位 id 的 if。
- 暴风雪炮手这类「脆弱高价值」：自身高 self_preservation/远射程带；队友数据中 protect_priority 或 squad 指令触发 Screen/Protect；协调器给它们分配「保护者」角色，玩家就能看到「炮手在后排/被保护」、「盾卫/近战顶在前面」。

**B. 小队协调器（每波/每回合、确定性、低开销）**

1. 读取本小队存活单位 + 任务/波次意图 + 战场态势（威胁图、路线场、高价值目标、掩体、侧翼路线）。
2. 生成角色槽位（按 squad 指令与构成确定需求）：Anchor / FireSupport / Flanker / Artillery / Protector / Assault；人数不足时一个单位可兼一个主角色+少量次要偏好。
3. 用确定性分配（按 role_fit × 上下文需求打分，小编制直接枚举/贪心；禁止随机平局）把每个单位放进槽位，写入小队黑板；同一兵种在不同小队中因「队伍缺什么/战场需要什么」被分到不同角色——直接满足维度 (2)。
4. 共享黑板：当前指令、集火目标/优先级、需保护的高价值单位、侧翼路线、掩体/监视覆盖分配、站位锚点；各单位效用评分加角色/黑板项（避免挡队友路、保护目标附近占位、侧翼集合等）——直接满足维度 (3)。
5. 每次决策输出结构化 [AI] 日志（单位/角色/动作/主要得分项/因何切换），EnemyIntent 加角色与目标/区域预告——让玩家真正「看见」定位与战术（维度 1/3 可感知的前提）。

**C. 新敌人接入流程（维度 4）**

新增普通敌人（使用既有武器/技能机制）只需：
1. 复制一个模板 JSON，填 tactical_tags、role_fit、behaviors 参数、技能/武器引用；
2. 用现有 ContentValidator 校验；
3. 跑自动分配/行为测试：新单位能在不同编队中自动拿到合理角色，能复用协同原语；
**不需要写新 GDScript、不需要改协调器分支、不需要为它加 if**。只有出现全新战斗机制（例如全新动作效果）时，才在公用动作/考量库里加一次通用支持（所有敌人共享），不属于特例适配。

**D. 与方案二/三的关系（为什么不是它们夺冠）**
- Gears Tactics 的 BT + 目标规划很强，但它的「Tactical Clarity」依赖大量按单位类型的 BT 子树与关卡目标标记；换成它，维度 (1)(3) 可能更强，但维度 (4) 变坏（新敌人要编树），维度 (2) 也要每棵树预写角色分支。
- HTN 在多单位协同/跨回合计划上是天花板，但给每个杂兵配 HTN 域成本高；在新敌人接入上仍要写/复用域方法，且规划器/校验/调试成本远高于效用考量库。可作为方案一的**可选高阶扩展**（仅精英/BOSS），不替代四维主裁决。
- 增强 D（搜索/GOAP）在四维表现最差：风格不稳定/不透明、角色与协同靠涌现难保证、接入与调参成本高、性能风险大。

**最终建议（按四维）：选方案一；实施时把「小队协调器 + 角色/战术原语数据模型 + 意图/角色可读化」列为三大必需件，并把现有多数风格模块逐步迁移/收编为数据化 behaviors + 通用考量（少量特殊机制保留公用考量扩展，不作为按敌人的特例）。**

---

## 5. 推荐落地路线（建议先裁定方案一；若同意可再确认后续阶段）

> 方案一已获用户同意；详细重构/改造/升级落地步骤（阶段 P0~P5、文件/数据/状态/测试/提交批次/四维验收）见：[敌人AI系统重构落地步骤_方案一.md](敌人AI系统重构落地步骤_方案一.md)。

### 阶段 P0：先摘掉「呆」的直接来源（低风险，换旧代码必红）
1. **暂缓 AI bug (2)(3) 收口**：
   - 动作空间补全：技能 CD/打不到人时，显式评估「监视/固守/换位到前方掩体/换弹/占点/准备下回合技能」，任何普通回合必须有有意义的动作；新增守卫场景：敌人技能全 CD 时不得原地反复/空过，必须选择明确兜底行为并留下日志。
   - 寻路统一：AI 所有寻路走统一 BattlePathfinder 查询（含 pass_side 同阵营可穿、门可过），删掉/收编特例；指挥官/政委近战的副武器口径回归数据驱动测试。
2. **承诺与滞后（反抖动）**：
   - 每单位/小队记录：当前目标、上回合动作、站位锚点；同分/近似分（差值 < hysteresis）维持原选择；除非新选项超过阈值或目标失效才切换。
   - 守卫：真实妖精村/冬季宫路线场景，N 回合内禁止来回折返 Cells 计数；同样局面+seed 两次运行结果逐字节一致。
3. **可读日志/调试**：
   - 每次 AI 决策输出结构化 [AI] 原因（动作/目标/落点/主要得分项/是否因承诺保持）；EnemyIntent 增加目标/区域/角色说明；不改变战斗数值。

### 阶段 P1：方案一完整化
- 统一宏观动作评分（攻击/技能/移动/监视/固守/换弹共用候选表；保留 preview_volley 单一真相）。
- 小队指令扩展（PUSH/HOLD/FOCUS/FLANK/RETREAT/ESCORT/BOSS_PHASE），角色分配与站位协同（侧翼、交叉火力、保护、掩体共享），按波次/关卡数据开启。
- AI 状态（目标/承诺/角色/锚点）显式登记 STATE_OWNERS、写入快照/存档种子与 digest 对拍；profiles/weights 数据化。
- 验收：新增 AI 行为回归套件（反乱逛/技能空窗/协同/可读日志/性能/确定性），全量门禁保持绿。

### 阶段 P2：方案三（BOSS/精英 HTN）与可选 D
- 实现确定性 HTN 计划层（域 JSON + 校验器 + 节点/时间上限 + 失败回退 Utility），先接薇斯纳 Alter / 巴格拉米扬元帅等精英/BOSS，把阶段、召唤、AOE 前置走位、下回合大招准备写进任务域；计划结果投影到意图预告。
- 如果试玩后仍觉得 BOSS 决策不足，再加 Top-K 1-ply/Beam Search 的小预算增强；不改变全量 AI 主架构。
- 每次升级都跑：全量 336+ 套件、vol5 digest 3 seeds、20 局存档对拍、test_ai_eval_perf 性能守卫、真实关卡手测指标（回合数/无效移动比例/技能使用率/玩家读意图正确率）。

### 验收标准（建议）
- **反乱逛**：真实关卡 AI 回合中「上回合走过的格再走回」比例显著下降（目标接近 0 的非必要往返）；门/掩体边界场景不再抖动。
- **反空窗**：技能 CD 期间每个敌人回合都执行有效动作（监视/移动接敌/占点/换弹/防守），无「原地 END_TURN 且无理由」。
- **协同与差异**：同一波内不同 profile 的行为可区分（站位分布、目标分配、掩体/监视使用率）；集火与侧翼出现可读的队形变化。
- **可读性**：玩家测试（至少你本人手测）能说出敌人本回合想做什么；AI 日志能逐条解释。
- **工程门禁**：单一战斗真相不变；确定性与存档对拍全绿；性能不超过现有 AI 性能守卫预算；内容由数据/profile 扩展，不新增 per-unit 战斗代码。

---

## 6. 风险与开放问题（请裁定）

1. **主方案选择**：是否采纳「方案一为主 + 方案三仅 BOSS/精英」的混合路线？还是希望直接选方案二（BT 编排优先）或方案三（HTN 做大）？
2. **AI 持久状态**：允许为「承诺/目标记忆/角色锚点」增加一份显式 AI 状态（写入存档、快照、digest）吗？这是跨回合不乱逛的关键；若不希望增加存档字段，可退化为「由当前局面+确定性历史推导」但效果与可测试性会打折。
3. **BOSS/精英范围**：HTN 是先只做薇斯纳 Alter（阶段/固定循环之外的走位与准备），还是包含元帅等？普通杂兵是否始终只走方案一？
4. **可读性投入**：是否愿意把「敌人意图更清晰（显示目标/区域/角色理由）」作为与 AI 同级的验收项？这通常比一味提高难度更能改善「呆板」观感。
5. **是否允许外部 Godot 行为树插件**：若选方案二，允许引入 LimboAI 之类插件，还是必须项目内自研轻量同步 BT 以保证确定性/零依赖？
6. **内容侧参与**：权重/角色/指令/HTN 域是否需要给策划提供表格式配置与校验器（而不是只改 JSON 手写）？

---

## 7. 来源索引（联网调研）

- GDC 2005: Handling Complexity in the Halo 2 AI（行为树、dithering、透明性/连贯性）https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai
- GDC Vault: 'Into the Breach' Design Postmortem https://gdcvault.com/play/1026333/-Into-the-Breach-Design ；中文复盘笔记（攻击预警、完全确定性、直接显示目标/方式、减少随机） https://www.gameres.com/forum/t/905495
- How AI Helps Achieve 'Tactical Clarity' in Gears Tactics（单位 BT + 关卡目标规划器/partial-order planning + 多单位目标 + 边执行边规划） https://www.gamedeveloper.com/design/how-ai-helps-achieve-tactical-clarity-in-gears-tactics
- Game AI Pro Online Edition 2021 Ch.3: Gearing the Tactics Genre — Simultaneous AI Actions in Gears Tactics http://www.gameaipro.com/GameAIProOnlineEdition2021/GameAIProOnlineEdition2021_Chapter03_Gearing_the_Tactics_Genre_Simultaneous_AI_Actions_in_Gears_Tactics.pdf
- Game AI Pro: An Introduction to Utility Theory http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter09_An_Introduction_to_Utility_Theory.pdf
- Game AI Pro: Building Utility Decisions into Your Existing Behavior Tree http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter10_Building_Utility_Decisions_into_Your_Existing_Behavior_Tree.pdf
- Game AI Pro: Tactical Position Selection — An Architecture and Query Language http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter26_Tactical_Position_Selection.pdf
- Game AI Pro: Behavior Selection Algorithms: An Overview http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter04_Behavior_Selection_Algorithms.pdf
- Game AI Pro: Hierarchical Plan-Space Planning for Multi-Unit Combat Maneuvers http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter13_Hierarchical_Plan-Space_Planning_for_Multi-unit_Combat_Maneuvers.pdf
- Game AI Pro 2: Modular Tactical Influence Maps http://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter30_Modular_Tactical_Influence_Maps.pdf
- Game AI Pro 2: Optimizing Practical Planning for Game AI http://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter13_Optimizing_Practical_Planning_for_Game_AI.pdf
- Game AI Pro 3: Behavior Decision System — Dragon Age Inquisition’s Utility Scoring Architecture http://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter31_Behavior_Decision_System_Dragon_Age_Inquisition’s_Utility_Scoring_Architecture.pdf
- Game AI Pro 3: Choosing Effective Utility-Based Considerations http://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter13_Choosing_Effective_Utility-Based_Considerations.pdf
- Game AI Pro 3: Combining Scripted Behavior with Game Tree Search for Stronger, More Robust Game AI http://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter14_Combining_Scripted_Behavior_with_Game_Tree_Search_for_Stronger_More_Robust_Game_AI.pdf
- Game AI Pro 3: Pitfalls and Solutions When Using Monte-Carlo Tree Search for Strategy and Tactical Games http://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter28_Pitfalls_and_Solutions_When_Using_Monte_Carlo_Tree_Search_for_Strategy_and_Tactical_Games.pdf
- Game AI Pro Online 2021: Template Tricks for Data-Driven Behavior Trees http://www.gameaipro.com/GameAIProOnlineEdition2021/GameAIProOnlineEdition2021_Chapter13_Template_Tricks_for_Data-Driven_Behavior_Trees.pdf
- Game AI Pro Online 2021: Flooding the Influence Map for Chase in Dishonored 2 http://www.gameaipro.com/GameAIProOnlineEdition2021/GameAIProOnlineEdition2021_Chapter06_Flooding_the_Influence_Map_for_Chase_in_Dishonored_2.pdf
- F.E.A.R. GOAP 相关：GDC 2015 — Goal-Oriented Action Planning: Ten Years Old and No Fear! https://archive.org/details/GDC2015Conway2
- Unreal Engine Behavior Trees 文档 https://dev.epicgames.com/documentation/en-us/unreal-engine/behavior-trees-in-unreal-engine ；EQS 文档 https://dev.epicgames.com/documentation/en-us/unreal-engine/environment-query-system-in-unreal-engine
- LimboAI（Godot 行为树 / 层次状态机 / 黑板）文档 https://limboai.readthedocs.io/en/stable/
- Commitment / Hysteresis（引 David Rez Graham, Utility Theory §9.7） https://teardownatlas.com/game-ai/commitment
- 本项目：DECISIONS §十九/§二十（doc/20261130_2251/DECISIONS.md）、AI_V2_MEASUREMENTS.md、REGRESSIONS 四十二/第六十二~七十、第五章第2轮bug修复记录_20261230.md
