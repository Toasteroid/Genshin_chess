# 看板「敌人AI可视化」与自动挂接/自动切换修复 修改思路

> 日期：2026-12-31
> 范围：P2 测试看板新增「敌人AI」分页（Godot 实时遥测 + 公式/权重解释 + 示意图棋盘）；修复看板两个现存问题（新测试不自动挂接/不自动切换；需重启才能看到最新结果）。
> 状态：开工前文档；实现、验证与截图完成后回填 §9。
> 执行方式：主线程单跑，不派子代理；先做一个独立基线提交（现有地图素材分页 94b2dfdc），再按 4 个功能提交推进。

## 1. 用户确认方向

1. **现有地图素材分页改动**：先单独提交为基线提交（94b2dfdc），保留作者工作，再在其上开发。
2. **Godot 与看板连接**：Godot 运行时通过本机 HTTP 推送到看板后端（新增 /api/ai/*，前端 SSE 实时刷新）；玩家程序（非 headless）自动发现本机看板；headless/测试默认关闭；可用环境变量或命令行覆盖；找不到看板时静默不阻塞、不影响游戏与战斗。
3. **解释深度**（二次说明后确认）：完整决策解剖 + 精简只读棋盘快照——选中动作、候选前 N 名实际分数与评分项、生效 AiWeights、指令倍率、角色/指令/承诺/计划、自然语言解释、程序语言伪代码/公式；Godot 权威下发紧凑棋盘快照，前端只读示意，不回写不推断。
4. **行动范围与存储**：所有成功提交的敌方 AI 决策与玩家行动；每场独立 JSON 文件（事件 + 解释 + 必要棋盘关键帧；初始棋盘只存一次、每步存紧凑单位状态/路径/目标/落点），保留最近 N 场，可在看板切换回看。
5. **分页呈现**：双栏 + 示意棋盘（只读无动画、不加载原版美术）：格子底色区分地形/墙/掩体/门，单位用阵营色圆点 + 短名，行动高亮、移动路径折线与动作目标/落点/范围框；点击单位只看该步。
6. **自动切换**：出现新测试运行时，无论当前在历史回看、地图素材、敌人AI 还是测试分页，都自动切回「测试调度」实时视图并跟踪；跨后端/跨端口的新运行实例也自动挂接。
7. **验证**：完整验证——Node 调度器/看板自测 + 真实浏览器（Edge headless/CDP）验证自动挂接、自动切换、新分页实时推送 + Godot 单测/真实场景 + 全量门禁/flow/digest/P0 复跑 + 新分页实拍截图。
8. **提交**：主线程单跑 + 4 个功能提交：① 看板自动挂接/自动切换/实时更新修复；② Godot 决策诊断与 HTTP 遥测桥；③ 看板「敌人AI」分页前后端；④ 文档/截图/终验。此前已有基线提交 94b2dfdc。

## 2. 现状与问题根因分析

- 现有 P2.5 看板（game/tools/test_scheduler.mjs + test_scheduler_server.mjs + test_dashboard.html/js/css）已有「测试调度」「地图素材」两个视图，由顶部切换条控制；地图素材分页基线已提交。
- **问题 1：新测试不自动切入/跟踪**：
  - 看板进程可能处于 --idle 或 --keep-alive 完成态（旧后端，端口 8787），而新测试可能由托盘「重新运行全部测试」/外部命令以新进程启动（端口扫描到 8788，并写入 active_run.json）。旧看板后端只广播自己的 stateRef，不知道另一个 active 后端存在；旧页面一直停在旧运行/空闲状态。
  - 即便同一后端新 run 开始，前端在 archivedRunId（历史回看）时忽略实时状态更新；当前在「地图素材」或即将新增的「敌人AI」分页时也不会自动切回测试调度；historySelect 继续停留在旧选择。
  - 服务端 historyStore.list() 使用内存缓存 summaries，其它进程新写入的历史记录不会出现在旧看板，直到重启。
- **问题 2：需要重启才能看到最新结果**：
  - 跨进程/跨端口运行时，打开的看板页不会自动发现并挂接到新后端（active_run.json 的新 URL），只能重启托盘/看板重新打开正确 URL；旧页面的 SSE 也仍连着旧后端。
  - 旧后端的历史列表缓存不随文件系统更新；运行交接期间前端在 status != running 时停止轮询，EventSource 重连虽会恢复，但缺少跨后端发现和自动跳转。
  - 修复需要同时做：后端发现新的 active/idle 后端并广播挂接目标；历史列表按文件刷新；前端自动跳转/自动切回实时测试并清理历史回看状态。

## 3. 提交 1：看板自动挂接、自动切换与实时更新修复

### 3.1 后端：新运行实例发现与挂接通知

- 新增发现模块（game/tools/dashboard_discovery.mjs 或 test_scheduler_lib.mjs 导出）：
  - describeRunCandidate(fileData, kind, selfPid, selfUrl, selfRunId, selfStartedAt)：过滤自身 pid/url、无 url/pid、pid 不存活、startedAt/updatedAt 不新于自身的候选；返回排序偏好候选（先 running，再 active 优先、再新→旧）。
  - discoverFollowBackend({ dataDir, selfPid, selfUrl, selfRunId, selfStartedAt, healthCheck })：读 active_run.json / idle_run.json；对候选做进程存活检查 + 轻量 /api/instance 探活（可注入 healthCheck 便于测试），返回 { url, kind, pid, runId, state, startedAt } 或 null。
- test_scheduler_server.mjs：
  - 接收 dataDir 选项（来自 scheduler 的 runtimeDataDir）；无 dataDir 时跳过发现。
  - 新增周期发现（默认 700ms，可配 discovery_poll_ms）：发现 follow 目标或目标变化时更新 followBackend 并向所有 SSE clients 广播 backend 事件 { followUrl, kind, pid, runId, state, startedAt }；无目标时广播 null。
  - 新增 GET /api/discover：返回当前 followBackend（实时重新计算一次）；/api/instance 附加 followUrl、followRunId、followState 字段（保持既有字段兼容）。
  - 自身正在运行（pid 与 active_run 一致）时不 follow 自己；旧 idle/finished 后端发现另一个新 running 后端后优先 follow 新 running 后端，其次 attach 更新的 active 结果后端；若自身正在跑当前 run 不跳转。
  - 关闭时清理发现定时器。
- 历史列表刷新：scheduler 的 historyStore.list() 每次从 runs 目录重建摘要（或按目录 mtime 刷新缓存），新进程写入的历史记录对旧后端/刷新后的页面立即可见；historyStore.get(runId) 继续按需读文件。
- 启停/交接：同一进程 finished 后 rerun 仍保留既有同端口重跑逻辑；跨端口由发现机制负责。

### 3.2 前端：自动挂接与自动切到运行中测试

- 初始化/事件：
  - 启动时 fetch /api/discover（或 /api/instance）若返回 followUrl 且与当前 origin 不同：location.replace(followUrl) 自动挂到新后端。
  - SSE 新增 backend 事件：若 followUrl 与当前 origin 不同则自动跳转；相同或空则忽略。
  - favicon/路由/地图素材分页静态资源保持兼容；top view switch 扩展为 3 个 tab（测试调度/地图素材/敌人AI，提交 3 加 AI tab；本提交先保持现有两个并预留数组结构）。
- 自动切回运行中测试（同后端/新 run 到达）：
  - 记录 lastObservedRunId 与首次快照标记；在后续 snapshot/state 中若出现新的 runId（与上次不同）且为 running/starting 或刚结束（passed/failed/error），并且不是首次加载：
    - 若当前在历史回看（archivedRunId 非空）→ 清除归档状态、重置 selectedSuite/selectedTaskId/drawer/logCache，goLive()；
    - 若当前视图不是测试调度（地图素材/敌人AI）→ applyView('test')；
    - 清空/重置警示去重 seq、历史选择器回到 live；可显示一个短暂的“检测到新测试，已切换到实时运行”提示（非阻塞、可断言）。
  - 新 run 开始时自动刷新历史列表；结束（status != running）刷新历史；新 run 处于 running 时保持实时渲染。
  - 断线/交接兜底：SSE 断开或 status != running 时保留轻量轮询 /api/state 与 /api/discover（如 2s），发现新 run/新后端后自动切回；EventSource 重连继续保持。
  - 历史回看/手动切换到地图素材/AI 分页仍可正常使用；只有“新 run 出现”才自动切回，不因普通状态更新打断用户。

### 3.3 提交 1 测试

- Node 自测（新增 test_dashboard_follow.mjs 或并入 test_test_scheduler.mjs）：
  - describeRunCandidate/discoverFollowBackend 纯函数与真实临时文件 + 假健康检查（self 过滤、running 优先、active finished 更新、无效/死 pid 过滤）。
  - 真实 server 集成：旧 server A（idle/临时 dataDir）启动；在 dataDir 写 active_run.json 指向起点为 running 的假 B server → A 的 /api/discover 返回 B，SSE 收到 backend 事件；删除/停止 B 后恢复 null；historyStore 新写入 run 文件后旧 server /api/history 立即看到；既有 API 不回归。
  - 前端静态/逻辑守卫：新增 auto-switch/discover 函数、SSE backend 事件、archived 清理等关键字断言，既有 122 项自测保持（当前环境托盘互斥失败的 2 项按既有说明记录）。
- 真实浏览器验证（Edge headless/CDP）：
  - 场景 A：先开旧 idle 看板页，再启动另一个后端 running（真实 scheduler 或带真实 state 的假 server），验证页面自动跳转到新后端并实时显示运行中状态与进度。
  - 场景 B：同后端新 run 开始时，页面处于历史回看/地图素材分页，验证自动切回测试调度实时视图并跟随最新状态；结束后无需刷新即可看到最新结果。
- 地图素材分页回归：test_map_asset_usage.mjs 保持 36/0；三 tab 切换不破坏地图素材。

## 4. 提交 2：Godot 决策诊断与 HTTP 遥测桥

### 4.1 只读诊断字段（不改变 AI 行为）

- AiDecision 追加只读诊断字段（默认空、不参与任何评分/执行/存档/快照序列化；既有字段/顺序不变）：
  - explain_weights：生效 AiWeights 全量 to_dict()（含 profile 覆盖后的实战权重）。
  - explain_directive_mul：本回合指令倍率（Coord.multipliers_of_plan）。
  - explain_plan：directive、role_id/role_display、focus_target_id、protect_target_ids、flank_target_id、slot_demands、player primitives、planned_hint 等（只读摘要）。
  - explain_tactical：角色/指令/行为/标签摘要（tags、role_fit、behaviors、threat_priority）。
  - explain_candidates：AiActionPlanner 候选按分数降序前 N（默认 6）摘要：provider、kind/kind_name、action_text、target_unit_id、dest_cell、path_len、skill_id/skill_label、score、reason、chosen、score_items（中文标签+带符号值）、formula_terms（数值型 breakdown 键值）。选中候选的得分构成同时保留既有 score_breakdown。
  - explain_source：planner / authority_era_move / fixed_cycle / heal / combo 等来源。
  - explain_gap：选中候选与下一候选分差（无第二候选为 0）。
- 采集位置：
  - TacticalAi.decide：在 planner 返回后读取 result.candidates（已有完整 Candidate 列表）复制摘要到 decision；填入 weights/intent_mult/plan/tactical/commitment/explain_source="planner"、gap；不修改任何评分或选择。
  - TacticalAi 早退分支（heal/combo/authority_era_move）：补基础诊断（weights/plan/role、explain_source 对应来源、无候选）。
  - AiDriver._build_decision：统一补全所有决策（含 BOSS fixed_cycle）的 role/directive/plan 摘要、explain_weights、explain_directive_mul、explain_tactical、explain_source（fixed_cycle 写入 action_cycle 游标与技能列表）；不改变决策结果。
  - Explainer 追加只读辅助：score_items_from_breakdown(breakdown, limit)、telemetry_decision(decision, actor, scenario)（导出自然语言字段 action_text/reason_text/role_display/directive_display/score_items/commitment/planned_action 等；不生成网络/UI 副作用）。
- 行为不变验证：既有 test_ai_readability/test_ai_p4_evidence/test_ai_behavior_metrics/P0 体检/flow/digest/P0 复跑逐项一致；新增 diagnostics 单测断言候选排序与选中一致、字段确定、决策 kind/target/dest/skill/score 与未加诊断时一致（同状态多次决定一致）。

### 4.2 行动与 AI 决策事件钩子（BattleSession 通用遥测 sink）

- BattleSession 追加（默认 invalid Callable，无副作用）：
  - var telemetry_sink: Callable = Callable() + set_telemetry_sink(callable)（仅供看板桥/测试观察者）。
  - var _telemetry_seq: int = 0、func last_action_seq() -> int。
  - submit(action)：在 action 被接受（director.push 后）时，递增 seq，记录 last_action_seq，回调 {type:"action", seq, round, actor_id}（附 action 对象，由桥提取摘要；核心不感知 JSON/网络）。AI 与玩家统一入口都经过 submit。
  - end_turn()：当当前单位是 PLAYER、轮次未结束且非重复请求时，回调一次 {type:"action", seq, round, actor_id, synthetic:"END_TURN"}（玩家结束回合行动）；AI 结束回合由 AI 决策事件记录，不重复。
  - AiDriver.submit_one：提交成功后记录 action_seq；_log_ai_decision(..., action_seq=-1) 回调 {type:"ai_decision", round, actor_id, decision, submitted:last_submitted, action_seq}（AI 决策事件，包括 END_TURN/未提交）；既有 _log_ai_decision 4 参数调用兼容。
  - 无 sink 时零额外逻辑、零日志/状态变化；不改存档/悔棋/快照/决策。
- 遥测事件与数据：
  - 玩家/敌方动作 action 事件：actor（id/config/name/side）、action（kind、label、skill_id、skill_label、target_unit_id、target_cells、dest_cell、path、centers/radius 等可用字段）、overlay（actor_cell、path 折线、dest、target cells、area cells）、紧凑棋盘快照（units 全量、doors、overlay）。
  - AI 决策 ai_decision 事件：decision 遥测包（上面诊断字段 + action_text/reason_text/score_items/commitment_kept/planned_action + origin/natural 字段）；action_seq 关联对应 action；无 action（END_TURN/未提交）时自带棋盘快照。
  - 事件顺序：action 事件在 submit 内同步发出，ai_decision 在 submit_one 尾部发出（按队列顺序发送，后端按 action_seq 合并到同一步）。

### 4.3 棋盘快照契约（精简只读）

- 静态棋盘关键帧（battle_start 时发送一次，若地形/门型变化时更新）：{ width, height, rows: [每行格类型字符串 0..4], doors: [[x,y,closed_kind,open]], props?: [[x,y]] }；格类型编码沿用 CellKind：0 OPEN、1 PASSABLE_COVER、2 IMPASSABLE_COVER、3 BLOCKER、4 DEEP_WATER。
- 每步紧凑快照：units: [{id, config, name, side, cell:[x,y], hp, max_hp, status:"active|downed|dead|gone", role_id?}]（仅 active/downed 或含状态，最多战场单位）+ doors: [[x,y,open]]（当前门状态）+ overlay；不重复发送全量格子。
- overlay：{actor_cell, path:[[x,y]...]（含起点到终点折线）, dest_cell, target_cells, target_unit_ids, area_cells/centers+radius（可用时）, direction, skill_id}；AI 决策从 decision.path/dest/target/skill_target_ids 生成；玩家动作从 action 对象可用属性提取（MoveAction.path、target/defender、centers/radius 等，缺失则给已有字段）。
- 前端只读展示、不回写不推断；坐标统一 [x,y]。

### 4.4 Godot 遥测桥（ai_dashboard_bridge.gd）

- 位置与生命周期：scripts/systems/telemetry/ai_dashboard_bridge.gd（Node；不进入 core/ai，不反向依赖 UI）；BattleScene 装配完 session/scenario 后创建并加入为子节点；场景退出/销毁时移除 sink、发送 battle_end、关闭请求。
- 事件生成：battle_start（battle_id = scenario.id + session 实例单调标识/时间戳，level/scenario 名称、静态棋盘、初始单位）；action/ai_decision（由 sink 回调生成，提取 action/decision 字段、overlay、units/doors，必要时带静态棋盘 hash 更新）；battle_end（session over 或退出，结果文本）。
- 开关与发现：
  - 默认仅在非 headless 玩家程序自动启用；headless/测试默认关闭。
  - URL 来源优先级：GMAT_AI_DASHBOARD_URL 环境变量 / 命令行 --ai-dashboard-url=...（显式指定时允许在 headless/测试启用，用于集成验证与截图）→ scheduler 运行文件（GMAT_SCHEDULER_DATA_DIR 或 %LOCALAPPDATA%/GenshinChess/test_scheduler 的 active_run.json / idle_run.json 的 url）→ 默认端口探测 8787..8796；GMAT_AI_DASHBOARD=0 可彻底关闭；GMAT_AI_DASHBOARD=1 在 headless 下强制尝试发现。
  - 找不到看板：静默（不阻塞、不刷屏；仅首次连接/恢复时打印一条 [AI-TELEMETRY] 日志）；后台离线时事件进有界队列（如 200 条），恢复后补发；不重试打扰游戏。
- 传输：Node 内使用 HTTPRequest 顺序队列 POST 到 <base>/api/ai/event（一次一个，不阻塞主线程/战斗；请求超时短）；只在调试诊断侧，失败不影响游戏；测试可注入 send_fn/传输回调以单测队列与载荷。
- 事件构建器做成纯函数/静态工具（如 AiDashboardPayload）：便于 Godot 单测断言 board 快照/overlay/decision 遥测/action 摘要/字段精简与确定性，不依赖真实 HTTP。

### 4.5 提交 2 测试

- Godot 新测试 test_ai_dashboard_telemetry.gd：
  - 诊断字段：真实场景/构造场景下 TacticalAi 决策带候选前 N（分数降序、选中 chosen、候选分数与决策 score 一致、gap 正确）、weights/directive_mul/plan/tactical/source；固定循环候选为空但带 action_cycle 信息；多次同状态决定字段确定；既有 kind/target/dest/score 不变。
  - sink 钩子：无 sink 时行为不变；安装 sink 后玩家 submit 产生 action 事件、玩家 end_turn 产生一次 END_TURN（重复请求不重复）、AI submit_one 产生 action + ai_decision 且 action_seq 对应；事件顺序；既有 _log_ai_decision 4 参数兼容。
  - 桥载荷：battle_start 静态棋盘 RLE 与 CellKind 编码、units/doors/props；每步 units/doors/overlay 不重复静态棋盘；地形 hash 变化才重发；AI 路径/落点/目标/技能 overlay；玩家动作摘要（移动 path、攻击 target）正确；离线队列有界/恢复补发/headless 默认关闭/环境变量与命令行覆盖。
- 既有 AI 套件与基线：test_ai_readability / test_ai_p4_evidence / test_ai_coordination / test_ai_behavior_metrics / P0 报告 / flow / digest 逐项一致（只读字段不改变行为）。

## 5. 提交 3：看板「敌人AI」分页前后端

### 5.1 后端存储与 API（game/tools/ai_dashboard_store.mjs + ai_dashboard_explain.mjs）

- createAiDashboardStore({ dataDir, maxBattles=20, maxEvents=2000, explain })：
  - 目录：<dataDir>/ai_battles/；每场独立 JSON 文件 <battleId>.json：{schema_version, battleId, title, levelId, startedAt, endedAt, board:{width,height,rows,doors,props}, events:[...]}；保留最近 maxBattles 场（按 startedAt/文件名清理最旧）。
  - AI 内存态：当前 battle（最新）事件列表、历史场次列表；启动时从 ai_battles 目录加载最近文件（最多 maxBattles）。
  - 事件处理：
    - battle_start：校验 battleId/board（rows 数量/长度合法）创建/替换当前场次，写入/落盘（原子写 tmp→rename，后续事件更新同一文件；每次事件同步写小文件并 cap）。
    - action：校验 seq/actor/action；追加 action 条目（entry id = a<seq>），保存 units/doors/overlay；落盘；SSE ai_event。
    - ai_decision：若 action_seq 匹配现有 action 条目 → 附加 explanation 到该条目（合并成一步，含自然/程序解释），SSE ai_event（更新条目）；否则新建独立条目（END_TURN/未提交），保存自带 units/doors/overlay；落盘。
    - battle_end：记录 endedAt/result；落盘；SSE ai_battle。
    - 非法 JSON/缺字段/battleId 非法/超限 → HTTP 400/413 + JSON error，不静默；不影响当前已有数据。
  - 每场事件上限 maxEvents；超限保留最新或拒绝并记录标记；文件大小合理。
- ai_dashboard_explain.mjs 纯函数：
  - buildNaturalExplanation(entry)：中文自然语言（角色/指令、动作文本、原因、评分与得分项、与下一候选差距、承诺保持/固定循环/玩家操作；复用 Godot 传来的中文 action_text/reason_text/score_items；缺失时用 kind/数值回退）。
  - buildProgramExplanation(entry)：程序语言伪代码/公式文本（directive 与 weight_mul、role、plan、active_weights 全量、候选数组前 N 带 score/formula_terms、selected=candidates[0]/gap、commitment_kept、fixed_cycle、overlay 坐标摘要；玩家操作显示 action/actor/overlay 与“无 AI 决策”说明）。
  - 输出字符串数组/文本行，供前端代码块展示与 Node 单测断言公式数字。
- Server（test_scheduler_server.mjs）：
  - 选项新增 aiStore/dataDir；路由：GET /api/ai/health、GET /api/ai/state、GET /api/ai/battles、GET /api/ai/battles/:id、POST /api/ai/event（body 上限如 512KB）、GET /api/ai/stream（SSE，先发 ai_snapshot，再推 ai_event/ai_battle；心跳 ping 同现有 heartbeat）。
  - 静态文件：/assets/ai-dashboard.css、/assets/ai-dashboard.js。
  - 与测试调度 SSE 互不干扰；AI 事件不写入 test state/alerts/history。

### 5.2 前端「敌人AI」分页（ai_dashboard.js/css + test_dashboard.html/js 顶部三 tab）

- 顶部切换条新增第三个 tab「敌人AI」（data-view="ai"）；扩展 viewFromLocation/applyView/setupViewTabs 支持 test/assets/ai 三视图；标题与 URL hash（#ai）；body.view-ai 时隐藏 data-test-only 测试控件；地图素材分页原有行为回归绿。
- 分页布局（沿用现有看板深色玻璃样式变量，不新增图片/美术素材）：
  - 顶部工具栏：实时连接状态、当前场次/历史场次选择器（GET /api/ai/battles 列表 + 历史只读）、跟随最新开关、回合筛选、阵营/类型筛选（全部/敌方AI/玩家/其他）、计数；新分页在实时 SSE 下自动刷新。
  - 左栏：行动时间线列表（默认最新在底部并自动滚动）：回合、阵营徽标、单位名(uID)、动作摘要、评分/玩家操作、是否含 AI 解释；点击选择步骤；选中高亮；新事件在跟随最新时自动选中最新；手动选旧步骤暂停跟随并提供“回到最新”。
  - 右栏：步骤详情：
    - 标题（第 N 回合、单位、动作）+ 阵营/来源标记；
    - 自然语言解释卡片：entry.explanation.natural（多行）；
    - 程序语言解释代码块：entry.explanation.program（等宽 pre，语法着色轻量）；
    - 候选排名表（若有）：候选动作、分数、分差、选中标记；权重/指令倍率折叠；
    - 示意棋盘 canvas：只读无动画；格子按 CellKind 着色 + 门/道具；单位圆点/短名（敌方红/玩家蓝）；当前 actor 高亮、路径折线+落点、目标/范围框；默认取单位+路径包围盒放大显示（可切全图）；点击单位选中该单位最近一步并过滤高亮；canvas 尺寸响应式，DPR 适配；
    - 原始 JSON 折叠（entry 完整数据）。
  - 历史回看：选择历史场次时通过 /api/ai/battles/:id 加载完整 battle（静态棋盘 + events），只读不跟随；切回实时恢复 SSE 当前场次。
  - 无数据/离线/错误：空态“暂无行动记录，运行战斗后自动出现”；SSE 断线重连状态；错误有文本提示（不静默）。
- 样式：复用 test_dashboard.css 的颜色变量/字体/玻璃面板风格；新增 ai_dashboard.css 独立文件；响应式（窄屏上下堆叠）；不引入外部库/CDN/新图片。

### 5.3 提交 3 测试

- Node 新测试 test_ai_dashboard.mjs：
  - explain pure functions（自然/程序解释含权重/公式/候选/差值的精确数字；玩家动作/固定循环/END_TURN/无候选回退）。
  - store：事件接收/合并 action_seq/独立 END_TURN/每场独立文件/保留最近 N 场清理/重启加载/非法载荷 400/413/超限；历史列表与按 id 读取。
  - 真实 HTTP server 集成：POST /api/ai/event → GET /api/ai/state / api/ai/battles / api/ai/battles/:id / SSE ai_snapshot + ai_event 实时推送；不污染 /api/state、/api/history。
  - 静态/结构守卫：三 tab、/assets/ai-dashboard.js/css 路由、无外部 CDN、无点号竖线等文案约束。
- 浏览器 E2E（Edge headless/CDP）：打开看板切到「敌人AI」，注入真实遥测事件（经真实 Godot 或 HTTP）验证时间线/自然语言/程序代码块/候选/示意棋盘绘制（canvas 非空像素）、自动跟随最新、历史场次切换、无数据空态；截图。

## 6. 提交 4：文档、截图、终验与台账

- 真实端到端验证与截图：真实 Godot BattleScene（遥测桥启用）推送真实行动 + Node 看板接收 + Edge headless 浏览器实时展示；截图保存 AI升级执行文档/看板_敌人AI分页截图.png 并视觉复核。
- 文档：本文件 §9 回填；更新 game/tools/README.md（新分页、API、Godot 遥测开关、两个看板问题修复说明）；手测清单/开发文档如涉及；DECISIONS/REGRESSIONS/CHANGELOG/AI_V2_MEASUREMENTS 追加；STATE_OWNERS 登记遥测 sink/桥状态归属（如为诊断只读旁路不进入游戏状态表，需说明）。
- 全量门禁：run_all_tests.ps1（ARCH/FRESH/COMMIT/SMOKE 一并）、flow compare、volume_digest 并行、P0 体检复跑对比（确认 AI 行为无变化）、调度器自测（当前环境托盘互斥项按实际记录）、文档完整性、Node 新测试、真实浏览器 E2E。
- 基线：只读诊断/遥测不得改变 AI 行为与内容，预期基线不变、不重签；若变化先定位修复。

## 7. 接口契约

| 模块 | 接口/数据 | 错误与边界 | 状态/时序 |
|---|---|---|---|
| 发现挂接（server/lib） | describeRunCandidate / discoverFollowBackend；/api/discover、/api/instance.followUrl、SSE backend 事件 | 死 pid/无 url/自身被过滤；健康探活超时跳过；非法 JSON 忽略；不跳自身 | 周期 700ms；仅 SSE clients 存在时广播；关闭清理 |
| 前端自动切换 | snapshot/state/backend 事件处理；lastObservedRunId；autoSwitchToLiveRun() | 首次加载不误切；新 run 出现才切；用户手动回看/切 tab 后下一新 run 再切；不静默失败 | 收到新 run 立即 goLive+applyView('test')；跨后端 location.replace |
| 历史刷新 | historyStore.list() 目录刷新 | 损坏文件忽略；旧缓存不返回；get 按 id 读文件 | 每次 /api/history 或刷新后即时 |
| AiDecision diagnostics | explain_weights / explain_directive_mul / explain_plan / explain_tactical / explain_candidates / explain_source / explain_gap | 默认空；只读复制；不改决策/存档/快照；候选上限 6，数值确定性 | TacticalAi/AiDriver 决策时填充；无 sink 零影响 |
| BattleSession telemetry | telemetry_sink Callable；action seq/last_action_seq；submit/end_turn/AI decision 事件 | sink invalid 时零逻辑；玩家 end_turn 去重；AI end_turn 由 ai_decision 记录；不改状态 | submit 内同步回调；ai_decision 在 submit_one 尾部；action_seq 关联 |
| 棋盘快照 | board rows/doors/props 静态关键帧；units/doors/overlay 每步；overlay 含 actor/path/dest/target/area/skill | 未知格类型回退 0 并留痕；坐标非法省略；无单位空数组；尺寸字段必填 | 静态只发一次/变更重发；每步紧凑快照；前端只读 |
| 遥测桥 | Godot HTTP POST /api/ai/event 顺序队列；battle_start/action/ai_decision/battle_end；环境变量/命令行/发现文件/端口探测 | 找不到看板静默不阻塞；离线有界队列；同事件不阻塞；headless 默认关；显式 URL 可启用测试 | BattleScene 装配后创建、退出清理 sink；battle_start 先于事件；battle_end 最后 |
| AI 存储/API | /api/ai/health/state/battles/battles/:id/event/stream；ai_battles/<battleId>.json；maxBattles=20/maxEvents=2000 | body>512KB 413；非法字段 400 JSON error；非法 battleId 拒绝；损坏历史文件跳过并记录；超限裁剪最旧 | 内存当前场次+磁盘历史；事件落盘/广播；心跳 ping |
| 解释生成 | buildNaturalExplanation / buildProgramExplanation | 缺字段中文回退，不拼 undefined；所有前端文本无点号竖线（数据净化）；公式数字来自真实 payload | 入库时生成并存 entry.explanation；历史加载可直接重算/读取 |
| 前端 AI 分页 | 三 tab（test/assets/ai）；时间线/详情/自然/程序/候选/示意棋盘/原始 JSON；跟随/历史/筛选 | SSE 断线重连；空态/错误可见；历史只读；点击单位只看该步；不加载原版美术 | 实时事件追加并跟随；选择历史暂停跟随；新场次自动切当前 |

## 8. 风险与回滚

- 不让诊断改变 AI 行为：所有 diagnostics 字段只复制决策/权重/候选；不进入评分、承诺、存档、悔棋、快照；P0/flow/digest 复跑对比逐项一致，否则回滚诊断采集。
- 看板修复不破坏现有测试/地图素材页：三 tab 按现有 applyView 扩展；地图素材测试 36/0、调度器自测既有通过项保持；新增发现轮询只在 dataDir 存在且 SSE 客户端时工作，关闭清理。
- 跨端口自动跳转防循环：服务端按 pid/url/runId 过滤自身；前端只在不同 origin 时跳转；发现目标消失后不保留死跳转。
- 遥测性能与离线：HTTP 队列顺序发送、有界、失败不阻塞/不刷屏；headless 测试默认关；仅显式 URL 时启用，避免影响全量门禁和 P0 报告。
- 历史文件大小：静态棋盘只存一次；每步只存 units/doors/overlay；maxEvents/maxBattles 限制；原子写避免半文件；损坏文件跳过并留痕。
- 前端范围：示意棋盘只读无动画、不加载原版美术；不引入外部库/CDN；新 CSS/JS 独立文件便于回滚；不覆盖用户已有地图素材代码。
- 提交顺序：基线 94b2dfdc → ① 自动挂接/切换修复 → ② Godot 诊断/遥测 → ③ 看板 AI 分页 → ④ 文档/截图/终验；每批独立验证与可回滚。

## 9. 执行结果（2026-12-31，已完成）

**提交清单：**

- 基线提交（现有地图素材分页工作区改动入库）= 94b2dfdc
- 提交 1 看板自动挂接/自动切换/实时更新修复 = e7d393be
- 提交 2 Godot 只读决策诊断与 HTTP 遥测桥 = 04453349
- 提交 3 看板「敌人AI」分页前后端 = 939a480d
- 提交 4 文档/截图/终验 = 本提交（设计文档 §9、README、截图、台账与门禁结果入库）

**实现偏差说明（按架构守卫与安全边界调整）：**

- BattleSession 遥测观察者最终采用只读 Godot 信号 telemetry_event(payload: Dictionary)（无监听者时零额外状态变化），替代最初设想的 Callable sink；AiDriver/Bridge 通过信号收发，符合「跨系统只通过信号或事件总线」的架构约定。
- 遥测脚本因 ARCH_GUARD「systems 不引用 core」规则，从原计划的 scripts/systems/telemetry/ 调整到 scripts/ui/battle/telemetry/（ai_dashboard_payload.gd、ai_dashboard_bridge.gd），仍是只读观察者，不写游戏状态、不反向依赖游戏规则。
- 看板 AI 服务端在早期 405 守卫中为 POST /api/ai/event 增加例外；AI 事件不写测试调度 stateRef/history/alerts。

**1. 看板自动挂接、自动切换与实时更新（e7d393be）**

- 新增 dashboard_discovery.mjs：读取 active_run.json/idle_run.json + 进程存活 + /api/instance 探活，过滤自身 pid/URL，running 优先，idle 可挂接 active 结果后端，finished 只挂更新的 active；dashboard_discovery 纯逻辑覆盖。
- test_scheduler_server.mjs：dataDir 周期发现（默认 700ms），新增 GET /api/discover，/api/instance 附加 followUrl/followState/follow，SSE 广播 backend 事件并在新连接快照后补发 follow 目标；关闭清理定时器。
- test_scheduler.mjs：historyStore.list() 每次从 runs 目录重建摘要并刷新 bySuite；get() 优先读盘；向看板传入 dataDir。旧看板无需重启即可看到其它进程新写入的历史。
- test_dashboard.js：启动/SSE backend/轮询周期发现跨端口后端并 location.replace 自动挂接；新 run（新 runId、idle→running、startedAt 变化）出现时自动退出历史回看、清理选择/抽屉/日志缓存并切回测试调度实时视图，显示 5 秒非阻塞提示；SSE 断开时持续轮询重连；visibilitychange/focus 恢复刷新；首次加载不误切。
- 验证：test_dashboard_follow.mjs **27/0**；真实浏览器 Edge headless/CDP e2e_dashboard_follow.mjs **27/0**（A 旧 idle 页自动跳转挂接另一端口新 running 后端并同文档实时更新到最新结果；B 地图素材分页时新测试开始自动切回测试调度实时视图；C 历史回看时新测试开始自动退出回看并切到实时）；test_map_asset_usage.mjs **36/0**；调度器自测 **120/122**（2 项托盘附加用例为当前托盘单实例互斥环境失败，与基线一致）。

**2. Godot 只读决策诊断与 HTTP 遥测桥（04453349）**

- AiDecision 新增 explain_weights/explain_directive_mul/explain_plan/explain_tactical/explain_candidates/explain_source/explain_gap（默认空，只读，不参与评分/执行/存档/快照）。
- AiDecisionExplainer 新增 score_items_from_breakdown、attach_diagnostics、fill_missing_diagnostics、telemetry_decision 与 JSON 安全转换；既有 score_items/enrich/action_text/reason_text 行为不变。
- TacticalAi：planner 决策复制候选前 6 名（真实分数、选中标记、中文动作、formula_terms、score_items）、权重、指令倍率、计划、战术、分差；authority_era_move/combo/planner_error/inactive 分支补来源与基础诊断；AiDriver 统一补全固定循环（action_cycle/cursor）与所有决策；submit_one 捕获 action_seq；_log_ai_decision 保持 4 参数兼容。
- BattleSession 新增只读信号 telemetry_event；submit 发出 action 事件；玩家 end_turn 发出一次去重 synthetic END_TURN；无监听者时 last_action_seq 不变、零额外逻辑。
- 新增 scripts/ui/battle/telemetry/ai_dashboard_payload.gd：静态棋盘（rows 0..4/门/道具）、紧凑 units/doors/overlay、玩家与 AI 动作摘要、JSON 安全；新增 ai_dashboard_bridge.gd：BattleScene 装配后创建，battle_start/action/ai_decision/battle_end 顺序队列 POST /api/ai/event；URL 优先级 env/CLI → 调度器发现文件 → 默认 8787 端口；GMAT_AI_DASHBOARD=0 关闭、显式 URL 可在 headless/测试启用；headless/测试默认关闭；找不到看板静默有界队列（300），退出断开信号。
- 验证：test_ai_dashboard_telemetry.gd **51/0**；test_ai_readability **55/0**、test_ai_p4_evidence **38/0**、test_ai_coordination **14/0**、test_ai_new_enemy_onboarding **29/0**、test_ui_battle_scene_flow **116/0**；ARCH_GUARD **25/0**；STATE_OWNERS 登记遥测信号/只读诊断字段/桥为只读旁路（非游戏状态）。

**3. 看板「敌人AI」分页前后端（939a480d）**

- 新增 ai_dashboard_explain.mjs：自然语言解释（回合/阵营/角色/指令/动作/评分构成/原因/下一候选与分差/承诺/固定循环/玩家操作）与程序语言伪代码（directive_mul/plan/weights/score_items/candidates/selected= candidates[0]/gap/commitment_kept/fixed_cycle）；缺字段中文回退，全文净化点号/竖线。
- 新增 ai_dashboard_store.mjs：每场独立 JSON 文件 <dataDir>/ai_battles/<battleId>.json；静态棋盘只存一次、每步紧凑 units/doors/overlay/解释；action 与 ai_decision 按 action_seq 合并，无 action_seq 的决策（END_TURN 等）独立成步；幂等重放；保留最近 20 场、事件上限 2000、原子写、重启加载与损坏文件跳过记录；严格校验 battleId/board/actor/action/seq。
- test_scheduler_server.mjs：GET /api/ai/health、/api/ai/state、/api/ai/battles、/api/ai/battles/:id、SSE /api/ai/stream（ai_snapshot/ai_event/ai_battle/ai_battle_end）、POST /api/ai/event（512KB 上限，400/405/409/413 错误）；静态 /assets/ai-dashboard.css/js；心跳覆盖 AI 客户端；AI 遥测不写测试 state/history。
- test_dashboard.html/js：顶部三视图 tab（测试调度/地图素材/敌人AI），applyView/hash/body class/标题支持 ai；保留地图素材并支持新测试自动切回测试调度。
- 新增 ai_dashboard.js/css：沿用暗色金/霜蓝玻璃令牌；工具栏实时状态/场次选择/历史回看/回合与阵营筛选/跟随最新/回到实时/刷新；左侧行动时间线；右侧自然语言解释卡片、程序语言代码块、候选排名表、生效权重与指令倍率、原始 JSON；canvas 只读示意棋盘（地块/门/道具、阵营圆点与短名、当前 actor、路径折线/箭头/落点、目标/范围框、默认聚焦行动区域并可切全图、点击单位定位最近一步）；SSE 实时更新/历史只读/空态/错误可见；不引入外部库/CDN/游戏美术。
- 验证：test_ai_dashboard.mjs **52/0**（解释纯函数、存储合并/幂等/保留/重启/校验、HTTP/SSE、静态守卫）；真实 Godot + Edge 端到端 e2e_ai_dashboard.mjs **21/0**：真实 BattleScene（battle_p4_readability_ui.tscn）经遥测桥推送 2 场真实战斗，Edge headless 实时接收 6 步、选中敌方 AI 步骤验证自然/程序/候选/权重/棋盘像素（62373 个亮像素）、第二场实时切换、历史回看与回到实时、每场独立 JSON 落盘。
- 实拍截图：[看板_敌人AI分页截图.png](看板_敌人AI分页截图.png)（1600×1500，真实 Godot 第 1 回合 6 步：敌方 AI 技能/移动/玩家结束回合；自然语言、程序语言、候选排名与聚焦示意棋盘完整可见；已用 read_image 视觉复核）。

**4. 完整终验（本提交前实跑）**

- 全量并行 run_all_tests.ps1：**SUITES=352 TOTAL=11987 FAILSUITES=0 WALL=167.7s**；**ARCH_GUARD=PASS**（25/0）、**FRESH_GUARD=PASS**、**COMMIT_GUARD=PASS**、**SMOKE_EXIT=0**（新增 test_ai_dashboard_telemetry.gd 计入 352 套件）。
- 文档完整性：test_doc_integrity.mjs **39/0**（文档追加后复跑）。
- Node 测试：test_ai_dashboard **52/0**、test_dashboard_follow **27/0**、test_map_asset_usage **36/0**、test_test_scheduler **120/122**（2 项托盘互斥环境失败，与基线一致，不掩盖、不杀用户托盘进程）；浏览器端到端 e2e_dashboard_follow **27/0**、e2e_ai_dashboard **21/0**。
- P0 体检复跑（AI升级执行文档/P5+_P0体检_看板AI可视化后.json，seed=20261206，repro=true）：fairy_village_01 steps=117/rounds=4/decisions=105；winter_palace_01 steps=305/rounds=7/decisions=265；fairy_village_trainground_2 steps=633/rounds=62/decisions=472；整份报告与 P5_P0体检_复跑.json **逐字节一致**（确定性两遍一致、保护/无效往返/空过率无回退）。
- 基线对比：battle_flow_10 compare **71/0**；volume_digest 并行 **DIGEST_PARALLEL=PASS JOBS=15 FAILED=0 WALL=60.4s**；volume_fingerprints 全量通过；AI 行为/数值/内容不变，**不重签基线**。

**5. 文档与台账（本提交）**

- 回填本设计文档 §9；game/tools/README.md 新增「敌人AI看板与自动挂接修复（2026-12-31）」；STATE_OWNERS 已登记遥测只读旁路；DECISIONS 二〇一、REGRESSIONS 八十一、CHANGELOG、AI_V2_MEASUREMENTS §8 追加记录；截图与 P0 复跑报告入库。
- 未验证项：无功能未验证项。调度器自测 2 项托盘附加用例因当前托盘进程互斥环境无法在不动用户进程的前提下通过（与基线一致，属于既知环境干扰）；P6（HTN/阶段计划层等）按原共识不在方案一范围；AI 服务端事件 413 上限已在 readRequestBody(512KB) 实现；Node 测试覆盖非法 JSON(400)、未开始场次(409)、方法(405)、历史不存在(404)与非法 id(400)；未单独发送超大请求断言 413 或做浏览器压测。
